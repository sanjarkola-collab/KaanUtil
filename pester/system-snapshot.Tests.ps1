#===========================================================================
# Tests - New-KaanSystemSnapshot records the build version from $sync
#===========================================================================
# DryRun only: nothing is written, and the adapter, QoS and CIM reads are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    . (Join-Path $script:repoRoot "functions\private\Get-KaanCachedCimInstance.ps1")

    # Rebuilt from its text like the interface and job runspaces do, so $PSScriptRoot is empty
    $source = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\New-KaanSystemSnapshot.ps1") -Raw
    . ([scriptblock]::Create($source))
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "New-KaanSystemSnapshot version" {
    BeforeEach {
        Mock Get-NetAdapter { }
        Mock Get-NetQosPolicy { }
        Mock Get-CimInstance { }
        Mock Write-Host { }
        $script:outPath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '.json')
    }

    It "takes the compiled version from `$sync.version" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $true; version = '26.10.01' }))

        $result = New-KaanSystemSnapshot -OutputPath $script:outPath

        $result.Snapshot.KaanUtilVersion | Should -Be '26.10.01'
        Test-Path -LiteralPath $script:outPath | Should -BeFalse
    }

    It "reports unknown for the uncompiled placeholder" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $true; version = '#{replaceme}' }))

        (New-KaanSystemSnapshot -OutputPath $script:outPath).Snapshot.KaanUtilVersion | Should -Be 'unknown'
    }

    It "creates no snapshot directory in DryRun" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $savedProgramData = $env:ProgramData
        $env:ProgramData = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        try {
            $result = New-KaanSystemSnapshot -DryRun

            $result.Sha256 | Should -Be 'DryRun'
            Test-Path -LiteralPath (Join-Path $env:ProgramData 'KaanToolbox') | Should -BeFalse
        } finally {
            $env:ProgramData = $savedProgramData
        }
    }
}

# A value that did not exist when the snapshot was taken is recorded as '__ABSENT__'; $null is
# kept for "could not be read". Without the marker, Nagle values Optimize-KaanNetworkLatency
# creates (absent by default) could never be removed by a restore.
Describe "New-KaanSystemSnapshot absent values" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $true; version = '26.10.01' }))
        $script:interfaceRoot = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
        Mock Get-NetAdapter { }
        Mock Get-NetQosPolicy { }
        Mock Get-CimInstance { }
        Mock Write-Host { }
        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like 'HKLM:\*' }
        # Only Win32PrioritySeparation exists; every other value the snapshot reads is absent
        Mock Get-ItemProperty { [pscustomobject]@{ Win32PrioritySeparation = 38 } }
        Mock Get-ChildItem {
            [pscustomobject]@{ PSChildName = '{11111111-2222-3333-4444-555555555555}'; PSPath = "$script:interfaceRoot\{11111111-2222-3333-4444-555555555555}" }
        } -ParameterFilter { $LiteralPath -eq $script:interfaceRoot }
    }

    It "records a missing value as __ABSENT__ and an existing one as its value" {
        $keys = (New-KaanSystemSnapshot -OutputPath (Join-Path $TestDrive 'absent.json')).Snapshot.RegistryKeys

        $keys.Win32PrioritySeparation | Should -Be 38
        $keys.NetworkThrottlingIndex | Should -Be '__ABSENT__'
        @($keys.NagleInterfaces).Count | Should -Be 1
        $keys.NagleInterfaces[0].TcpAckFrequency | Should -Be '__ABSENT__'
        $keys.NagleInterfaces[0].TCPNoDelay | Should -Be '__ABSENT__'
    }

    It "records a value it could not read as null, not as absent" {
        Mock Get-ItemProperty { throw [System.UnauthorizedAccessException]::new('denied') }

        $keys = (New-KaanSystemSnapshot -OutputPath (Join-Path $TestDrive 'unreadable.json')).Snapshot.RegistryKeys

        $keys.NetworkThrottlingIndex | Should -BeNullOrEmpty
        @($keys.NagleInterfaces).Count | Should -Be 0
    }

    It "records QoS as unknown, not as none, when the policies cannot be read" {
        Mock Get-NetQosPolicy { throw 'QoS unavailable' }

        $snapshot = (New-KaanSystemSnapshot -OutputPath (Join-Path $TestDrive 'qos.json')).Snapshot

        $snapshot.Contains('QosPolicies') | Should -BeTrue
        $null -eq $snapshot.QosPolicies | Should -BeTrue
    }
}

Describe "Restore-KaanSystemSnapshotV2 absent values and QoS" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Restore-KaanSystemSnapshotV2.ps1")
        . (Join-Path $script:repoRoot "functions\private\New-KaanResult.ps1")
        . (Join-Path $script:repoRoot "functions\private\New-KaanSnapshotDocument.ps1")
        foreach ($name in @('Get-NetQosPolicy', 'Remove-NetQosPolicy', 'New-NetQosPolicy')) {
            New-Item -Path "function:script:$name" -Value ([scriptblock]::Create('[CmdletBinding(SupportsShouldProcess)] param($Name, $DSCPValue, $NetworkProfile, $AppPathNameMatchCondition, $IPProtocolMatchCondition)')) -Force | Out-Null
        }
        foreach ($name in @('Get-NetAdapter', 'Get-NetAdapterAdvancedProperty', 'Set-NetAdapterAdvancedProperty')) {
            New-Item -Path "function:script:$name" -Value ([scriptblock]::Create('[CmdletBinding()] param($Name, $RegistryKeyword, $RegistryValue)')) -Force | Out-Null
        }

        # The file New-KaanSystemSnapshot writes, with the hash Restore-KaanSystemSnapshotV2 checks
        function script:Write-TestSnapshot {
            param([System.Collections.IDictionary]$State, [string]$Path)
            $stateObject = ($State | ConvertTo-Json -Depth 8) | ConvertFrom-Json
            $bytes = [System.Text.Encoding]::UTF8.GetBytes(($stateObject | ConvertTo-Json -Depth 8))
            $hash = [BitConverter]::ToString([System.Security.Cryptography.SHA256]::Create().ComputeHash($bytes)).Replace('-', '')
            $payload = [ordered]@{ Header = [ordered]@{ Format = 'KaanUtil-SystemSnapshot-v3'; Sha256 = $hash }; State = $stateObject }
            [System.IO.File]::WriteAllText($Path, ($payload | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($true))
        }

        function script:New-TestState {
            param($NetworkThrottlingIndex, $Nagle, $QosPolicies)
            [ordered]@{
                RegistryKeys = [ordered]@{
                    Win32PrioritySeparation = $null; MMCSS_SystemResponsiveness = $null; MMCSS_Games_GpuPriority = $null
                    MMCSS_Games_Priority = $null; MMCSS_Games_SchedulingCategory = $null; MMCSS_Games_SFIOPriority = $null
                    NetworkThrottlingIndex = $NetworkThrottlingIndex; NagleInterfaces = @($Nagle)
                    DisablePagingExecutive = $null; LargeSystemCache = $null
                }
                BcdSettings = [ordered]@{ BcdReadable = $false }
                NetworkAdapterProps = @()
                ServiceStates = [ordered]@{}
                PowerPlan = [ordered]@{ ActiveGuid = $null }
                QosPolicies = $QosPolicies
            }
        }
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:snapshotPath = Join-Path $TestDrive "Snapshot_$([guid]::NewGuid().ToString('N')).json"
        $script:guid = '{11111111-2222-3333-4444-555555555555}'
        $script:profilePath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
        $script:ifPath = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$script:guid"
        # What the tweaks left behind: values that did not exist before, and a later QoS policy
        $script:registry = @{
            "$script:profilePath|NetworkThrottlingIndex" = 4294967295
            "$script:ifPath|TcpAckFrequency" = 1
            "$script:ifPath|TCPNoDelay" = 1
        }
        $script:livePolicies = [System.Collections.Generic.List[string]]::new()
        $script:livePolicies.Add('KaanQoS-Game')
        $script:livePolicies.Add('Corporate-Voice')

        Mock Write-Host { }
        Mock Write-KaanUiLog { }
        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like 'HKLM:\*' }
        Mock Get-ItemProperty {
            # -Name binds as string[]
            $valueName = [string]@($Name)[0]
            $key = "$LiteralPath|$valueName"
            if (-not $script:registry.ContainsKey($key)) { throw "Property $valueName does not exist at path $LiteralPath." }
            [pscustomobject]@{ $valueName = $script:registry[$key] }
        }
        Mock Set-ItemProperty { $script:registry["$LiteralPath|$Name"] = $Value }
        Mock Remove-ItemProperty { $script:registry.Remove("$LiteralPath|$Name") }
        Mock New-Item { }
        Mock Get-NetQosPolicy {
            foreach ($policy in $script:livePolicies) {
                if (-not $Name -or $policy -eq $Name) { [pscustomobject]@{ Name = $policy } }
            }
        }
        Mock Remove-NetQosPolicy { [void]$script:livePolicies.Remove($Name) }
        Mock New-NetQosPolicy { $script:livePolicies.Add($Name) }
    }

    It "removes values that were absent and KaanQoS policies created after the snapshot" {
        $nagle = [ordered]@{ InterfaceGuid = $script:guid; TcpAckFrequency = '__ABSENT__'; TCPNoDelay = '__ABSENT__' }
        Write-TestSnapshot -Path $script:snapshotPath -State (New-TestState -NetworkThrottlingIndex '__ABSENT__' -Nagle $nagle -QosPolicies @())

        $result = Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath

        $result.Success | Should -BeTrue
        $result.Changed | Should -BeTrue
        $script:registry.Count | Should -Be 0
        @($script:livePolicies) | Should -Be @('Corporate-Voice')
        Should -Invoke Set-ItemProperty -Times 0 -Exactly
        Should -Invoke New-Item -Times 0 -Exactly
    }

    It "restores when only the Nagle values differ" {
        $script:registry.Remove("$script:profilePath|NetworkThrottlingIndex")
        $nagle = [ordered]@{ InterfaceGuid = $script:guid; TcpAckFrequency = '__ABSENT__'; TCPNoDelay = '__ABSENT__' }
        Write-TestSnapshot -Path $script:snapshotPath -State (New-TestState -NetworkThrottlingIndex '__ABSENT__' -Nagle $nagle -QosPolicies $null)

        (Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath).Changed | Should -BeTrue

        $script:registry.Count | Should -Be 0
    }

    It "leaves alone what an older snapshot recorded as null, and QoS it could not read" {
        $nagle = [ordered]@{ InterfaceGuid = $script:guid; TcpAckFrequency = 1; TCPNoDelay = $null }
        Write-TestSnapshot -Path $script:snapshotPath -State (New-TestState -NetworkThrottlingIndex $null -Nagle $nagle -QosPolicies $null)

        $result = Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath

        $result.Success | Should -BeTrue
        $result.Changed | Should -BeFalse
        $script:registry.Count | Should -Be 3
        @($script:livePolicies) | Should -Be @('KaanQoS-Game', 'Corporate-Voice')
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        Should -Invoke Remove-NetQosPolicy -Times 0 -Exactly
    }

    It "still refuses a snapshot whose state was edited after it was written" {
        Write-TestSnapshot -Path $script:snapshotPath -State (New-TestState -NetworkThrottlingIndex '__ABSENT__' -Nagle @() -QosPolicies @())
        $text = [System.IO.File]::ReadAllText($script:snapshotPath) -replace '"__ABSENT__"', '0'
        [System.IO.File]::WriteAllText($script:snapshotPath, $text, [System.Text.UTF8Encoding]::new($true))

        (Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath).Success | Should -BeFalse

        $script:registry.Count | Should -Be 3
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
    }

    It "restores a snapshot in the current format, whose hash covers StateJson" {
        $nagle = [ordered]@{ InterfaceGuid = $script:guid; TcpAckFrequency = '__ABSENT__'; TCPNoDelay = '__ABSENT__' }
        $document = New-KaanSnapshotDocument -State (New-TestState -NetworkThrottlingIndex '__ABSENT__' -Nagle $nagle -QosPolicies @()) -Format 'KaanUtil-SystemSnapshot-v4' -Depth 8
        [System.IO.File]::WriteAllText($script:snapshotPath, $document.Text, [System.Text.UTF8Encoding]::new($true))

        $result = Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath

        $result.Success | Should -BeTrue
        $script:registry.Count | Should -Be 0
        @($script:livePolicies) | Should -Be @('Corporate-Voice')
    }

    It "refuses a current-format snapshot whose StateJson was edited" {
        $document = New-KaanSnapshotDocument -State (New-TestState -NetworkThrottlingIndex '__ABSENT__' -Nagle @() -QosPolicies @()) -Format 'KaanUtil-SystemSnapshot-v4' -Depth 8
        $edited = $document.Text.Replace('\"__ABSENT__\"', '0')
        $edited | Should -Not -Be $document.Text
        [System.IO.File]::WriteAllText($script:snapshotPath, $edited, [System.Text.UTF8Encoding]::new($true))

        (Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath).Success | Should -BeFalse

        $script:registry.Count | Should -Be 3
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
    }

    Context "network adapter properties" {
        BeforeEach {
            # Nothing but one recorded NIC property to compare: registry values unread, QoS unknown
            $state = New-TestState -NetworkThrottlingIndex $null -Nagle @() -QosPolicies $null
            $state.NetworkAdapterProps = @([ordered]@{
                    AdapterName = 'Ethernet'
                    Properties  = @([ordered]@{ DisplayName = 'Flow Control'; RegistryKeyword = '*FlowControl'; DisplayValue = 'Disabled'; RegistryValue = @('0') })
                })
            Write-TestSnapshot -Path $script:snapshotPath -State $state
            $script:liveFlowControl = '0'
            Mock Get-NetAdapter { [pscustomobject]@{ Name = $Name } } -ParameterFilter { $Name -eq 'Ethernet' }
            Mock Get-NetAdapterAdvancedProperty {
                [pscustomobject]@{ RegistryValue = @($script:liveFlowControl); DisplayValue = $(if ($script:liveFlowControl -eq '0') { 'Disabled' } else { 'Rx & Tx Enabled' }) }
            } -ParameterFilter { $RegistryKeyword -eq '*FlowControl' }
            Mock Set-NetAdapterAdvancedProperty { $script:liveFlowControl = [string]@($RegistryValue)[0] }
        }

        It "previews nothing when the property still has its snapshot value" {
            $result = Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath -DryRun

            $result.Changed | Should -BeFalse
            $result.Message | Should -Be 'Sistem zaten snapshot durumunda.'
            Should -Invoke Write-Host -Times 0 -Exactly -ParameterFilter { "$Object" -like '*`[NIC`]*' }
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 0 -Exactly
        }

        It "previews a changed property and the restore sets it back" {
            $script:liveFlowControl = '3'

            (Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath -DryRun).Message | Should -BeLike '*1 degisiklik*'
            Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object" -eq "  [NIC] Ethernet/Flow Control: 'Rx & Tx Enabled' -> 'Disabled'" }
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 0 -Exactly

            (Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath).Changed | Should -BeTrue
            Should -Invoke Set-NetAdapterAdvancedProperty -Times 1 -Exactly -ParameterFilter { $RegistryKeyword -eq '*FlowControl' -and [string]@($RegistryValue)[0] -eq '0' }
            $script:liveFlowControl | Should -Be '0'
        }

        It "previews nothing for an adapter that is gone, which the restore skips" {
            Mock Get-NetAdapter { } -ParameterFilter { $Name -eq 'Ethernet' }

            (Restore-KaanSystemSnapshotV2 -SnapshotPath $script:snapshotPath -DryRun).Message | Should -Be 'Sistem zaten snapshot durumunda.'
            Should -Invoke Get-NetAdapterAdvancedProperty -Times 0 -Exactly
        }
    }
}

# The snapshot is taken by whichever edition runs it: the interface runs on Windows PowerShell 5.1,
# the profile's snapshot/rollback on PowerShell 7 as well. The state below is what a Turkish machine
# records: powercfg's "GUID'si", a path with & < >, and a time whose last tick digit is 0.
Describe "Snapshot integrity across PowerShell editions" {
    BeforeDiscovery {
        $script:bothEditions = [bool](Get-Command pwsh.exe -ErrorAction SilentlyContinue) -and [bool](Get-Command powershell.exe -ErrorAction SilentlyContinue)
    }

    BeforeAll {
        $script:helper = Join-Path $script:repoRoot 'functions\private\New-KaanSnapshotDocument.ps1'
        $script:writerScript = Join-Path $TestDrive 'write-snapshot.ps1'
        $script:readerScript = Join-Path $TestDrive 'read-snapshot.ps1'
        $stateCode = @'
$state = [ordered]@{
    TimestampUtc = [DateTime]::new(2026, 10, 13, 1, 2, 3, [DateTimeKind]::Utc).AddTicks(1234500).ToString('o')
    PowerPlan    = 'G' + [char]0xFC + [char]0xE7 + ' D' + [char]0xFC + "zeni GUID'si: 381b4222-f694-41f0-9685-ff5bb260df2e  (Dengeli)"
    RegistryKeys = @([ordered]@{ Path = 'HKLM:\SOFTWARE\A & B <x>'; Value = 1 }, [ordered]@{ Path = 'HKCU:\Y'; Value = '__ABSENT__' })
}
'@
        Set-Content -LiteralPath $script:writerScript -Encoding ASCII -Value (@'
param([string]$Helper, [string]$Path, [switch]$Legacy)
. $Helper
'@ + "`r`n" + $stateCode + "`r`n" + @'
if ($Legacy) {
    # The format before StateJson: the hash covered State written out by this edition
    $header = [ordered]@{ Format = 'KaanUtil-SystemSnapshot-v3'; Sha256 = (Get-KaanSnapshotTextHash -Text ($state | ConvertTo-Json -Depth 8)) }
    $text = [ordered]@{ Header = $header; State = $state } | ConvertTo-Json -Depth 10
} else {
    $text = (New-KaanSnapshotDocument -State $state -Format 'KaanUtil-SystemSnapshot-v4' -Depth 8).Text
}
[IO.File]::WriteAllText($Path, $text, [Text.UTF8Encoding]::new($true))
'@)
        Set-Content -LiteralPath $script:readerScript -Encoding ASCII -Value (@'
param([string]$Helper, [string]$Path)
. $Helper
'@ + "`r`n" + $stateCode + "`r`n" + @'
$read = Read-KaanSnapshotDocument -Text ([IO.File]::ReadAllText($Path)) -LegacyDepth 8
$same = $read.Valid -and $read.State.PowerPlan -ceq $state.PowerPlan -and $read.State.RegistryKeys[0].Path -ceq $state.RegistryKeys[0].Path
"$($read.Valid)|$($read.Legacy)|$same"
'@)
    }

    It "a snapshot written by <Writer> verifies in <Reader> and gives the same state" -Skip:(-not $script:bothEditions) -TestCases @(
        @{ Writer = 'powershell.exe'; Reader = 'pwsh.exe' }
        @{ Writer = 'pwsh.exe'; Reader = 'powershell.exe' }
    ) {
        $snapshot = Join-Path $TestDrive "current-$Writer.json"
        & $Writer -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:writerScript -Helper $script:helper -Path $snapshot

        & $Reader -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:readerScript -Helper $script:helper -Path $snapshot | Should -Be 'True|False|True'
    }

    It "an old-format snapshot written by <Writer> is still refused in <Reader>, as legacy" -Skip:(-not $script:bothEditions) -TestCases @(
        @{ Writer = 'powershell.exe'; Reader = 'pwsh.exe' }
        @{ Writer = 'pwsh.exe'; Reader = 'powershell.exe' }
    ) {
        $snapshot = Join-Path $TestDrive "legacy-$Writer.json"
        & $Writer -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:writerScript -Helper $script:helper -Path $snapshot -Legacy

        & $Reader -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:readerScript -Helper $script:helper -Path $snapshot | Should -Be 'False|True|False'
    }

    It "an old-format snapshot written by <Edition> verifies in <Edition>, given ConvertFrom-Json -DateKind" -Skip:(-not $script:bothEditions) -TestCases @(
        @{ Edition = 'powershell.exe' }
        @{ Edition = 'pwsh.exe' }
    ) {
        $snapshot = Join-Path $TestDrive "legacy-same-$Edition.json"
        & $Edition -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:writerScript -Helper $script:helper -Path $snapshot -Legacy
        # 5.1 keeps ISO strings as strings; PowerShell 7 needs -DateKind String (7.5+) to write the time as it was
        $reproducible = $Edition -eq 'powershell.exe' -or
            (& $Edition -NoProfile -NonInteractive -Command "(Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')") -eq 'True'
        $expected = if ($reproducible) { 'True|True|True' } else { 'False|True|False' }

        & $Edition -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $script:readerScript -Helper $script:helper -Path $snapshot | Should -Be $expected
    }
}
