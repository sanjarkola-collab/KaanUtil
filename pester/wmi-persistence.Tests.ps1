#===========================================================================
# Tests - WMI event subscription persistence (T1546.003): Get-KaanWmiPersistence and its two scanners
#===========================================================================
# root\subscription is never read here: Get-CimInstance returns stand-ins shaped like CIM instances.
# Invoke-KaanPersistenceScan used to report Windows' own SCM Event Log binding (its Name is empty) as a
# high-risk backdoor on every machine where it ran as administrator.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanWmiPersistence.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanPersistenceScan.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanStealerSentryV2.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    # The SCM trio as Windows ships it. Binding references read as CIM text: 'Class (Name = "x")'
    $script:scmFilter = [pscustomobject]@{ Name = 'SCM Event Log Filter'; Query = 'select * from MSFT_SCMEventLogEvent' }
    $script:scmConsumer = [pscustomobject]@{ Name = 'SCM Event Log Consumer'; SourceName = 'Service Control Manager' }
    $script:scmBinding = [pscustomobject]@{ Filter = '__EventFilter (Name = "SCM Event Log Filter")'; Consumer = 'NTEventLogEventConsumer (Name = "SCM Event Log Consumer")' }

    function script:Set-WmiStandIns {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
        param([object[]]$Filters = @(), [hashtable]$Consumers = @{}, [object[]]$Bindings = @())
        $script:standIn = @{ '__EventFilter' = $Filters; '__FilterToConsumerBinding' = $Bindings }
        foreach ($class in 'CommandLineEventConsumer', 'ActiveScriptEventConsumer', 'NTEventLogEventConsumer', 'LogFileEventConsumer', 'SMTPEventConsumer') {
            $script:standIn[$class] = if ($Consumers.ContainsKey($class)) { @($Consumers[$class]) } else { @() }
        }
        Mock Get-CimInstance { $script:standIn[$ClassName] } -ParameterFilter { $Namespace -eq 'root\subscription' }
    }
}

Describe "Get-KaanWmiPersistence" {
    It "does not report Windows' own SCM Event Log subscription" {
        Set-WmiStandIns -Filters $script:scmFilter -Consumers @{ NTEventLogEventConsumer = $script:scmConsumer } -Bindings $script:scmBinding
        @(Get-KaanWmiPersistence) | Should -BeNullOrEmpty
        $info = @(Get-KaanWmiPersistence -IncludeInfo)
        $info.Count | Should -Be 1
        $info[0].RiskLevel | Should -Be 'Info'
        $info[0].Filter | Should -Be 'SCM Event Log Filter'
        $info[0].ConsumerClass | Should -Be 'NTEventLogEventConsumer'
    }

    It "marks a command-line consumer bound to a filter Critical, with its query and command" {
        Set-WmiStandIns -Filters ([pscustomobject]@{ Name = 'Updater'; Query = "SELECT * FROM __InstanceModificationEvent WITHIN 60 WHERE TargetInstance ISA 'Win32_PerfFormattedData_PerfOS_System'" }) `
            -Consumers @{ CommandLineEventConsumer = [pscustomobject]@{ Name = 'UpdaterRun'; CommandLineTemplate = 'powershell.exe -nop -w hidden -enc SQBFAFgA' } } `
            -Bindings ([pscustomobject]@{ Filter = '__EventFilter (Name = "Updater")'; Consumer = 'CommandLineEventConsumer (Name = "UpdaterRun")' })
        $finding = @(Get-KaanWmiPersistence)
        $finding.Count | Should -Be 1
        $finding[0].RiskLevel | Should -Be 'Critical'
        $finding[0].Kind | Should -Be 'Binding'
        $finding[0].Action | Should -Be 'powershell.exe -nop -w hidden -enc SQBFAFgA'
        $finding[0].Query | Should -Match 'Win32_PerfFormattedData'
    }

    It "resolves a reference given as a CIM instance (CimClass and Name) as well as CIM text" {
        $consumerRef = [pscustomobject]@{ Name = 'Logger'; CimClass = [pscustomobject]@{ CimClassName = 'LogFileEventConsumer' } }
        Set-WmiStandIns -Consumers @{ LogFileEventConsumer = [pscustomobject]@{ Name = 'Logger'; Filename = 'C:\ProgramData\x.log' } } `
            -Bindings ([pscustomobject]@{ Filter = [pscustomobject]@{ Name = 'Any'; CimClass = [pscustomobject]@{ CimClassName = '__EventFilter' } }; Consumer = $consumerRef })
        $finding = @(Get-KaanWmiPersistence)
        $finding[0].ConsumerClass | Should -Be 'LogFileEventConsumer'
        $finding[0].RiskLevel | Should -Be 'Suspicious'
        $finding[0].Action | Should -Be 'C:\ProgramData\x.log'
    }

    It "reports an executable consumer that nothing binds as Suspicious" {
        Set-WmiStandIns -Consumers @{ ActiveScriptEventConsumer = [pscustomobject]@{ Name = 'Staged'; ScriptText = 'CreateObject("WScript.Shell").Run "calc"' } }
        $finding = @(Get-KaanWmiPersistence)
        $finding.Count | Should -Be 1
        $finding[0].Kind | Should -Be 'UnboundConsumer'
        $finding[0].RiskLevel | Should -Be 'Suspicious'
    }

    It "returns nothing and does not throw when root\subscription is denied" {
        Mock Get-CimInstance { throw [System.UnauthorizedAccessException]::new('Access denied') } -ParameterFilter { $Namespace -eq 'root\subscription' }
        { @(Get-KaanWmiPersistence) } | Should -Not -Throw
        @(Get-KaanWmiPersistence) | Should -BeNullOrEmpty
    }
}

Describe "Scanners using Get-KaanWmiPersistence" {
    BeforeEach {
        Mock Write-Host { }
        # Everything else the scanners read is empty: only the WMI tier speaks
        Mock Get-ItemProperty { $null }
        Mock Get-ChildItem { @() }
        Mock Get-ScheduledTask { @() }
        Mock Get-CimInstance { @() } -ParameterFilter { $Namespace -ne 'root\subscription' }
    }

    It "Invoke-KaanPersistenceScan no longer reports the built-in SCM binding as high risk" {
        Set-WmiStandIns -Filters $script:scmFilter -Consumers @{ NTEventLogEventConsumer = $script:scmConsumer } -Bindings $script:scmBinding
        @(Invoke-KaanPersistenceScan | Where-Object { $_.Technique -like 'WMI*' -and $_.Risk -eq 'high' }) | Should -BeNullOrEmpty
    }

    It "Invoke-KaanPersistenceScan reports a bound command-line consumer as high, with filter, consumer and command" {
        Set-WmiStandIns -Filters ([pscustomobject]@{ Name = 'F'; Query = 'SELECT * FROM __InstanceCreationEvent' }) `
            -Consumers @{ CommandLineEventConsumer = [pscustomobject]@{ Name = 'C'; CommandLineTemplate = 'cmd.exe /c evil' } } `
            -Bindings ([pscustomobject]@{ Filter = '__EventFilter (Name = "F")'; Consumer = 'CommandLineEventConsumer (Name = "C")' })
        $wmi = @(Invoke-KaanPersistenceScan | Where-Object { $_.Technique -like 'WMI*' })
        $wmi.Count | Should -Be 1
        $wmi[0].Risk | Should -Be 'high'
        $wmi[0].Name | Should -Be 'F -> C'
        $wmi[0].Value | Should -Match 'cmd\.exe /c evil'
    }

    It "Invoke-KaanPersistenceScan lists a shared IFEO key once and reads a systray.exe debugger as a block, not a backdoor" {
        Set-WmiStandIns
        $native = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
        $wow = 'HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -in @($native, $wow) }
        Mock Get-ChildItem {
            foreach ($exe in 'ai.exe', 'evil.exe') { [pscustomobject]@{ PSPath = "$LiteralPath\$exe"; PSChildName = $exe } }
        } -ParameterFilter { $LiteralPath -in @($native, $wow) }
        Mock Get-ItemProperty {
            $debugger = if ($LiteralPath -like '*\ai.exe') { 'systray.exe' } else { 'C:\Users\Public\systray.exe' }
            [pscustomobject]@{ Debugger = $debugger }
        } -ParameterFilter { $Name -eq 'Debugger' }
        $ifeo = @(Invoke-KaanPersistenceScan | Where-Object { $_.Technique -like 'IFEO*' })
        $ifeo.Count | Should -Be 2
        ($ifeo | Where-Object Name -eq 'ai.exe').Risk | Should -Be 'review'
        # A systray.exe outside System32 is a lookalike: still high
        ($ifeo | Where-Object Name -eq 'evil.exe').Risk | Should -Be 'high'
    }

    It "Invoke-KaanStealerSentryV2 adds a WMI tier to its report and summary" {
        Set-WmiStandIns -Filters ([pscustomobject]@{ Name = 'F'; Query = 'q' }) `
            -Consumers @{ CommandLineEventConsumer = [pscustomobject]@{ Name = 'C'; CommandLineTemplate = 'cmd.exe /c evil' } } `
            -Bindings ([pscustomobject]@{ Filter = '__EventFilter (Name = "F")'; Consumer = 'CommandLineEventConsumer (Name = "C")' })
        $report = Invoke-KaanStealerSentryV2 -DryRun
        $report.WmiPersistence.Count | Should -Be 1
        $report.Summary.WmiFindings | Should -Be 1
        $report.Summary.CriticalCount | Should -BeGreaterOrEqual 1
        $report.Summary.TotalFindings | Should -BeGreaterOrEqual 1
    }

    It "Invoke-KaanStealerSentryV2 reports a readable, empty root\subscription as clean (it used to say 'not scanned' to every non-admin)" {
        Set-WmiStandIns
        Mock Write-KaanUiLog { }
        $null = Invoke-KaanStealerSentryV2 -DryRun
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Message -like '*WMI-Kalicilik*Supheli WMI olay aboneligi yok*' }
        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Message -like '*WMI-Kalicilik*taranamadi*' }
    }

    It "Invoke-KaanStealerSentryV2 says it could not scan when root\subscription cannot be read" {
        Mock Get-CimInstance { throw [System.UnauthorizedAccessException]::new('Access denied') } -ParameterFilter { $Namespace -eq 'root\subscription' }
        Mock Write-KaanUiLog { }
        $null = Invoke-KaanStealerSentryV2 -DryRun
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Message -like '*WMI-Kalicilik*okunamadi*' }
    }
}
