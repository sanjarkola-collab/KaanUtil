#===========================================================================
# Tests - the -Terminal / -TUI main menu and the menus it reaches
#===========================================================================
# -Terminal used to open only the dashboard, so the other console menus were unreachable and
# [0] there ended the session. Every sub-menu and console read is mocked: nothing touches the
# machine and no key is waited for.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Show-KaanMainMenu.ps1")

    function Show-KaanBanner { param([string]$SubTitle) $null = $SubTitle  }
    function Write-WinUtilErrorRecord { param($ErrorRecord, $Component, $Context, [switch]$DetailOnly) $null = $ErrorRecord, $Component, $Context, $DetailOnly  }
    function Set-KaanLanguage { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Language, [switch]$DryRun); $null = $Language, $DryRun;  $true }

    $script:subMenus = @(
        'Show-KaanDashboard', 'Show-KaanTweaksMenu', 'Show-KaanSecurityMenu', 'Show-KaanDnsMenu',
        'Show-KaanAppsMenu', 'Show-KaanAppxMenu', 'Show-KaanCliToolsMenu', 'Show-KaanFeaturesMenu',
        'Show-KaanPresetsMenu', 'Show-KaanCustomBatchMenu', 'Show-KaanRollbackMenu', 'Show-KaanDiagnosticsMenu')
    foreach ($name in $script:subMenus) {
        New-Item -Path "function:global:$name" -Value { } -Force | Out-Null
    }

    # Feeds Read-Host one answer per call, in order
    function Set-MenuInput {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param([string[]]$Answers)
        $script:menuInput = [System.Collections.Generic.Queue[string]]::new([string[]]$Answers)
        Mock Read-Host { $script:menuInput.Dequeue() }
    }

    $script:previousLanguage = (Get-Variable -Name 'KaanCurrentLanguage' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll {
    foreach ($name in $script:subMenus) { Remove-Item -Path "function:global:$name" -ErrorAction SilentlyContinue }
    Set-Variable -Name 'KaanCurrentLanguage' -Scope Global -Value ($script:previousLanguage)
}

Describe "Show-KaanMainMenu" {
    BeforeEach {
        Mock Write-Host { }
        Mock Start-Sleep { }
        Set-Variable -Name 'KaanCurrentLanguage' -Scope Global -Value ('tr-TR')
    }

    It "opens menu <Choice> as <Command> and comes back to the main menu" -TestCases @(
        @{ Choice = '1'; Command = 'Show-KaanDashboard' }
        @{ Choice = '2'; Command = 'Show-KaanTweaksMenu' }
        @{ Choice = '3'; Command = 'Show-KaanSecurityMenu' }
        @{ Choice = '4'; Command = 'Show-KaanDnsMenu' }
        @{ Choice = '5'; Command = 'Show-KaanAppsMenu' }
        @{ Choice = '6'; Command = 'Show-KaanAppxMenu' }
        @{ Choice = '7'; Command = 'Show-KaanCliToolsMenu' }
        @{ Choice = '8'; Command = 'Show-KaanFeaturesMenu' }
        @{ Choice = '9'; Command = 'Show-KaanPresetsMenu' }
        @{ Choice = '10'; Command = 'Show-KaanCustomBatchMenu' }
        @{ Choice = '11'; Command = 'Show-KaanRollbackMenu' }
        @{ Choice = '12'; Command = 'Show-KaanDiagnosticsMenu' }
    ) {
        Mock $Command { }
        # The sub-menu returning ([0] inside it) lands here again; the second visit proves the loop went on
        Set-MenuInput -Answers @($Choice, $Choice, '0')

        Show-KaanMainMenu

        Should -Invoke $Command -Times 2 -Exactly
        $script:menuInput.Count | Should -Be 0
    }

    It "ends on <Answer>" -TestCases @(@{ Answer = '0' }, @{ Answer = 'q' }, @{ Answer = 'Q' }, @{ Answer = ' 0 ' }) {
        Set-MenuInput -Answers @($Answer)

        { Show-KaanMainMenu } | Should -Not -Throw
        Should -Invoke Read-Host -Times 1 -Exactly
    }

    It "keeps the session when a sub-menu throws" {
        Mock Show-KaanSecurityMenu { throw "menu failed" }
        Mock Write-WinUtilErrorRecord { }
        Set-MenuInput -Answers @('3', '', '1', '0')
        Mock Show-KaanDashboard { }

        { Show-KaanMainMenu } | Should -Not -Throw

        Should -Invoke Write-WinUtilErrorRecord -Times 1 -Exactly -ParameterFilter { $Context -eq 'Show-KaanSecurityMenu' }
        Should -Invoke Show-KaanDashboard -Times 1 -Exactly
    }

    It "ends when the console input is closed instead of looping on it" {
        # Read-Host returns $null, every time and at once, once stdin is redirected and exhausted
        # More than one read means the loop went round again; stop it rather than hang the run
        $script:closedReads = 0
        Mock Read-Host { $script:closedReads++; if ($script:closedReads -gt 3) { throw 'looped on closed input' }; $null }
        Mock Show-KaanDashboard { }

        { Show-KaanMainMenu } | Should -Not -Throw

        Should -Invoke Read-Host -Times 1 -Exactly
        Should -Invoke Show-KaanDashboard -Times 0 -Exactly
    }

    It "has every console menu leave when its choice read returns `$null (closed input)" {
        # A sub-menu that only leaves on "0" looped forever on it, and the main menu never got control back
        $offenders = foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "functions\public") -Filter "Show-Kaan*.ps1") {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $hasReadHost = $null -ne $ast.Find({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Read-Host' }, $true)
            if ($file.Name -like '*Dialog.ps1' -and -not $hasReadHost) { continue }
            $loop = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.WhileStatementAst] -and $node.Condition.Extent.Text -eq '$true' }, $true)
            $statements = @($loop.Body.Statements)
            $readIndex = -1
            for ($i = 0; $i -lt $statements.Count; $i++) {
                if ($statements[$i] -is [System.Management.Automation.Language.AssignmentStatementAst] -and $statements[$i].Right.Extent.Text -match '^\s*Read-Host\b') { $readIndex = $i; break }
            }
            $variable = if ($readIndex -ge 0) { $statements[$readIndex].Left.VariablePath.UserPath } else { $null }
            $guard = if ($readIndex -ge 0 -and $readIndex + 1 -lt $statements.Count) { $statements[$readIndex + 1] } else { $null }
            $isGuarded = $guard -is [System.Management.Automation.Language.IfStatementAst] -and
                $guard.Clauses[0].Item1.Extent.Text -match ('\$null -eq \${0}\b|IsNullOrWhiteSpace\(\${0}\)' -f [regex]::Escape([string]$variable)) -and
                $guard.Clauses[0].Item2.Extent.Text -match '\b(return|break)\b'
            if (-not $isGuarded) { $file.Name }
        }
        $offenders | Should -BeNullOrEmpty
    }

    It "ignores an unknown choice without opening anything" {
        Mock Show-KaanDashboard { }
        Set-MenuInput -Answers @('99', 'x', '0')

        Show-KaanMainMenu

        Should -Invoke Show-KaanDashboard -Times 0 -Exactly
        $script:menuInput.Count | Should -Be 0
    }

    It "toggles the language from <From> to <To> on L" -TestCases @(
        @{ From = 'tr-TR'; To = 'en-US' }
        @{ From = 'en-US'; To = 'tr-TR' }
    ) {
        Set-Variable -Name 'KaanCurrentLanguage' -Scope Global -Value ($From)
        Mock Set-KaanLanguage { $true }
        Set-MenuInput -Answers @('L', '0')

        Show-KaanMainMenu

        Should -Invoke Set-KaanLanguage -Times 1 -Exactly -ParameterFilter { $Language -eq $To }
    }
}

Describe "Terminal entry point" {
    It "starts the main menu, not the dashboard alone" {
        $main = Get-Content -LiteralPath (Join-Path $script:repoRoot "scripts\main.ps1") -Raw -Encoding UTF8
        $terminalBlock = $main.Substring($main.IndexOf('if ($kaanRunMode -eq "Terminal")'))
        $terminalBlock = $terminalBlock.Substring(0, $terminalBlock.IndexOf('finally'))

        $terminalBlock | Should -Match '\bShow-KaanMainMenu\b'
        $terminalBlock | Should -Not -Match '\bShow-KaanDashboard\b'
    }

    It "has a source file for every sub-menu it routes to" {
        foreach ($name in $script:subMenus) {
            Join-Path $script:repoRoot "functions\public\$name.ps1" | Should -Exist
        }
    }

    It "never ends the console session from a sub-menu" {
        $offenders = foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "functions\public") -Filter "Show-Kaan*.ps1") {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            $exits = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ExitStatementAst] }, $true)
            foreach ($exitStatement in $exits) { "$($file.Name):$($exitStatement.Extent.StartLineNumber)" }
        }
        $offenders | Should -BeNullOrEmpty
    }

    It "keeps every headless action clause on a line of its own" {
        $main = Get-Content -LiteralPath (Join-Path $script:repoRoot "scripts\main.ps1") -Raw -Encoding UTF8
        $main | Should -Not -Match '(?m)^\s*\}[ \t]+"[A-Za-z]+"\s*\{'
    }
}

Describe "Security menu Stealer Sentry V2 entry" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanSecurityMenu.ps1")
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
        function Get-KaanSysmonStatus { [pscustomobject]@{ Running = $false; Installed = $false } }
        function Invoke-KaanStealerSentryV2 { param([switch]$DryRun) $null = $DryRun  }
        function Invoke-KaanStealerSentry { param([switch]$DryRun) $null = $DryRun  }
        if (-not (Get-Command -Name Get-MpPreference -ErrorAction SilentlyContinue)) {
            function Get-MpPreference { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([Parameter(ValueFromRemainingArguments = $true)]$Rest) $null = $Rest  }
        }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Mock Write-Host { }
        Mock Get-ItemProperty { $null }
        Mock Get-MpPreference { $null }
        Mock Invoke-KaanStealerSentryV2 { [pscustomobject]@{ Summary = $null } }
        Mock Invoke-KaanStealerSentry { }
    }

    It "runs V2 on [26] with the session's DryRun (<DryRun>) and leaves V1 alone" -TestCases @(
        @{ DryRun = $true }, @{ DryRun = $false }
    ) {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $DryRun }))
        Set-MenuInput -Answers @('26', '', '0')

        Show-KaanSecurityMenu

        Should -Invoke Invoke-KaanStealerSentryV2 -Times 1 -Exactly -ParameterFilter { [bool]$DryRun -eq (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun }
        Should -Invoke Invoke-KaanStealerSentry -Times 0 -Exactly
    }

    It "lists [26] and asks for a choice up to 26" {
        $menu = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Show-KaanSecurityMenu.ps1") -Raw -Encoding UTF8
        $menu | Should -Match '\[26\] Stealer Sentry V2'
        $menu | Should -Match 'seçiniz \[0-26\]'
    }
}

Describe "Dashboard undo for MSI mode and CPU core parking" {
    # [3] and [4] could be applied from the console with no way back from it
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanDashboard.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
        function Get-KaanSecurityDashboard { [pscustomobject]@{ SecurityScore = 50 } }
        function Get-KaanCpuParkingStatus { [pscustomobject]@{ ParkingDisabled = $false } }
        function Get-KaanMsiDeviceList { param([switch]$ShowAll); $null = $ShowAll;  @() }
        function Restore-KaanMsiMode { param([switch]$DryRun) $null = $DryRun  }
        function Restore-KaanCpuParking { param([switch]$DryRun) $null = $DryRun  }
        function Disable-KaanMsiMode { param([string[]]$Categories, [string[]]$DeviceIds, [switch]$DryRun) $null = $Categories, $DeviceIds, $DryRun  }
        if (-not (Get-Command -Name Get-NetTCPConnection -ErrorAction SilentlyContinue)) {
            function Get-NetTCPConnection { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([Parameter(ValueFromRemainingArguments = $true)]$Rest) $null = $Rest  }
        }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Mock Write-Host { }
        Mock Get-NetTCPConnection { }
        # No ping leaves the machine
        Mock New-Object { throw 'offline' } -ParameterFilter { $TypeName -like '*Ping' }
        Mock Restore-KaanMsiMode { $true }
        Mock Restore-KaanCpuParking { $true }
        Mock Disable-KaanMsiMode { $true }
    }

    It "restores <Command> from its backup on [<Choice>] with the session's DryRun (<DryRun>)" -TestCases @(
        @{ Choice = '5'; Command = 'Restore-KaanMsiMode'; DryRun = $true }
        @{ Choice = '5'; Command = 'Restore-KaanMsiMode'; DryRun = $false }
        @{ Choice = '6'; Command = 'Restore-KaanCpuParking'; DryRun = $true }
        @{ Choice = '6'; Command = 'Restore-KaanCpuParking'; DryRun = $false }
    ) {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $DryRun }))
        Set-MenuInput -Answers @($Choice, '', '0')

        Show-KaanDashboard

        Should -Invoke $Command -Times 1 -Exactly -ParameterFilter { [bool]$DryRun -eq (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun }
        # Writing 0 on every device is not an undo of [3]
        Should -Invoke Disable-KaanMsiMode -Times 0 -Exactly
    }

    It "says the undo failed when there is no backup to restore" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Restore-KaanMsiMode { $false }
        Set-MenuInput -Answers @('5', '', '0')

        Show-KaanDashboard

        Should -Invoke Write-Host -ParameterFilter { "$Object" -like '*Geri alınamadı*' } -Times 1 -Exactly
        Should -Invoke Write-Host -ParameterFilter { "$Object" -like '*geri yüklendi*' } -Times 0 -Exactly
    }

    It "does not claim a restore under DryRun" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $true }))
        Set-MenuInput -Answers @('6', '', '0')

        Show-KaanDashboard

        Should -Invoke Write-Host -ParameterFilter { "$Object" -like '*simüle edildi*' } -Times 1 -Exactly
        Should -Invoke Write-Host -ParameterFilter { "$Object" -like '*geri yüklendi*' } -Times 0 -Exactly
    }
}

Describe "Diagnostics undo for the ntdll timer lock" {
    # [12] locks the timer at 0.5 ms for this process; its undo was reachable from nowhere
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanDiagnosticsMenu.ps1")
        . (Join-Path $script:repoRoot "functions\public\Restore-KaanTimerResolutionNt.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        function Set-KaanTimerResolutionNt { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([double]$DesiredResolutionMs = 0.5, [bool]$SetResolution = $true, [switch]$DryRun) $null = $DesiredResolutionMs, $SetResolution, $DryRun  }
        function Get-KaanVbsHvciStatus { param([switch]$Quiet) $null = $Quiet  }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Mock Write-Host { }
        Mock Set-KaanTimerResolutionNt { [pscustomobject]@{ Success = $true; Changed = $true; Message = 'reverted' } }
    }

    It "releases the lock on [16] with the session's DryRun (<DryRun>)" -TestCases @(@{ DryRun = $true }, @{ DryRun = $false }) {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $DryRun }))
        Set-MenuInput -Answers @('16', '', '0')

        Show-KaanDiagnosticsMenu

        Should -Invoke Set-KaanTimerResolutionNt -Times 1 -Exactly -ParameterFilter { $SetResolution -eq $false -and [bool]$DryRun -eq (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun }
    }

    It "shows a failed release in red" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Set-KaanTimerResolutionNt { [pscustomobject]@{ Success = $false; Changed = $false; Message = 'NTSTATUS 1' } }
        Set-MenuInput -Answers @('16', '', '0')

        Show-KaanDiagnosticsMenu

        Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object" -like '*NTSTATUS 1*' -and $ForegroundColor -eq 'Red' }
    }

    It "shows the read-only VBS / HVCI panel on [17]" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Get-KaanVbsHvciStatus { [pscustomobject]@{ VbsRunning = $false } }
        Set-MenuInput -Answers @('17', '', '0')

        Show-KaanDiagnosticsMenu

        Should -Invoke Get-KaanVbsHvciStatus -Times 1 -Exactly -ParameterFilter { -not $Quiet }
    }
}

Describe "Tweaks menu gaming QoS" {
    # Set-KaanGamingQoS was reachable from no menu, button or config entry
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanTweaksMenu.ps1")
        function Set-KaanGamingQoS { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Enable, [switch]$Remove, [switch]$ListPolicies, [switch]$DryRun) $null = $Enable, $Remove, $ListPolicies, $DryRun  }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Mock Write-Host { }
        Mock Out-Host { }
        Mock Set-KaanGamingQoS { }
    }

    It "runs <Mode> on [<Choice>] with the session's DryRun (<DryRun>)" -TestCases @(
        @{ Choice = '17'; Mode = 'Enable'; DryRun = $true }
        @{ Choice = '17'; Mode = 'Enable'; DryRun = $false }
        @{ Choice = '18'; Mode = 'Remove'; DryRun = $true }
        @{ Choice = '18'; Mode = 'Remove'; DryRun = $false }
    ) {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $DryRun }))
        $script:mode = $Mode
        Set-MenuInput -Answers @($Choice, '', '0')

        Show-KaanTweaksMenu

        Should -Invoke Set-KaanGamingQoS -Times 1 -Exactly -ParameterFilter {
            [bool]$DryRun -eq (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun -and
            [bool]$Enable -eq ($script:mode -eq 'Enable') -and [bool]$Remove -eq ($script:mode -eq 'Remove')
        }
    }
}

Describe "Rollback menu full system snapshot" {
    # New-KaanSystemSnapshot and Restore-KaanSystemSnapshotV2 were reachable from nowhere
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanRollbackMenu.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        function New-KaanSystemSnapshot { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$OutputPath, [switch]$DryRun) $null = $OutputPath, $DryRun  }
        function Restore-KaanSystemSnapshotV2 { param([string]$SnapshotPath, [switch]$DryRun) $null = $SnapshotPath, $DryRun  }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Mock Write-Host { }
        Mock New-KaanSystemSnapshot { [pscustomobject]@{ Success = $true; Path = 'C:\ProgramData\KaanToolbox\Snapshots\Snapshot_1.json' } }
        Mock Restore-KaanSystemSnapshotV2 { [pscustomobject]@{ Success = $true; Changed = $true; Message = 'restored' } }
    }

    It "takes a snapshot on [8] with the session's DryRun (<DryRun>)" -TestCases @(@{ DryRun = $true }, @{ DryRun = $false }) {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $DryRun }))
        Set-MenuInput -Answers @('8', '', '0')

        Show-KaanRollbackMenu

        Should -Invoke New-KaanSystemSnapshot -Times 1 -Exactly -ParameterFilter { [bool]$DryRun -eq (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun }
    }

    It "reports a snapshot that could not be written" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock New-KaanSystemSnapshot { [pscustomobject]@{ Success = $false; Path = 'x' } }
        Set-MenuInput -Answers @('8', '', '0')

        Show-KaanRollbackMenu

        Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object" -like '*alınamadı*' -and $ForegroundColor -eq 'Red' }
    }

    It "restores on [9] only after a yes, with the session's DryRun (<DryRun>)" -TestCases @(@{ DryRun = $true }, @{ DryRun = $false }) {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $DryRun }))
        Set-MenuInput -Answers @('9', 'E', '', '0')

        Show-KaanRollbackMenu

        Should -Invoke Restore-KaanSystemSnapshotV2 -Times 1 -Exactly -ParameterFilter { [bool]$DryRun -eq (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun }
    }

    It "restores nothing on [9] when the answer is <Answer>" -TestCases @(@{ Answer = 'H' }, @{ Answer = '' }, @{ Answer = 'evet' }) {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Set-MenuInput -Answers @('9', $Answer, '', '0')

        Show-KaanRollbackMenu

        Should -Invoke Restore-KaanSystemSnapshotV2 -Times 0 -Exactly
    }

    It "shows a failed restore in red" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Restore-KaanSystemSnapshotV2 { [pscustomobject]@{ Success = $false; Changed = $false; Message = 'Snapshot dosyasi bulunamadi.' } }
        Set-MenuInput -Answers @('9', 'E', '', '0')

        Show-KaanRollbackMenu

        Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object" -like '*bulunamadi*' -and $ForegroundColor -eq 'Red' }
    }
}

Describe "Install-KaanRuntimes summary" {
    # It said every runtime was installed whatever winget returned
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Install-KaanRuntimes.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        function Install-KaanApplication { param([string]$PackageId, [switch]$DryRun) $null = $PackageId, $DryRun  }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Write-Host { }
    }

    It "returns `$true and says so when every package installs" {
        Mock Install-KaanApplication { $true }

        Install-KaanRuntimes | Should -BeTrue

        Should -Invoke Install-KaanApplication -Times 6 -Exactly
        Should -Invoke Write-Host -Times 0 -Exactly -ParameterFilter { $ForegroundColor -eq 'Red' }
    }

    It "returns `$false and names the package that failed" {
        Mock Install-KaanApplication { $PackageId -ne 'Microsoft.DirectX' }

        Install-KaanRuntimes | Should -BeFalse

        Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object" -like '*1/6*Microsoft.DirectX*' -and $ForegroundColor -eq 'Red' }
        Should -Invoke Write-Host -Times 0 -Exactly -ParameterFilter { "$Object" -like '*kuruldu veya*' }
    }

    It "passes DryRun to every install and says it only simulated" {
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun = $true
        Mock Install-KaanApplication { $true }

        Install-KaanRuntimes | Should -BeTrue

        Should -Invoke Install-KaanApplication -Times 6 -Exactly -ParameterFilter { $DryRun }
        Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object" -like '*simule*' }
    }

    It "is offered as [R] in the apps menu" {
        $menu = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Show-KaanAppsMenu.ps1") -Raw -Encoding UTF8
        $menu | Should -Match '\[R\] Oyun Calisma Zamanlari'
        $menu | Should -Match '(?s)-imatch "\^R\$"\) \{\s+Install-KaanRuntimes -DryRun:\$sync\.DryRun'
    }
}

Describe "Set-KaanGamingQoS -Enable parameter handling" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Set-KaanGamingQoS.ps1")
        if (-not (Get-Command -Name Write-KaanUiLog -ErrorAction SilentlyContinue)) {
            function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
        }
        if (-not (Get-Command -Name Get-NetQosPolicy -ErrorAction SilentlyContinue)) {
            function Get-NetQosPolicy { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([Parameter(ValueFromRemainingArguments = $true)]$Rest); $null = $Rest;  @() }
        }
        if (-not (Get-Command -Name New-NetQosPolicy -ErrorAction SilentlyContinue)) {
            function New-NetQosPolicy { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([Parameter(ValueFromRemainingArguments = $true)]$Rest) $null = $Rest  }
        }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Write-Host { }
        Mock Write-KaanUiLog { }
        Mock Get-NetQosPolicy { @() }
        Mock New-NetQosPolicy { }
    }

    It "does not enter Enable mode when -Enable:`$false is explicitly passed with -DryRun" {
        $res = @(Set-KaanGamingQoS -Enable:$false -DryRun)
        $res.Count | Should -Be 0
        Should -Invoke New-NetQosPolicy -Times 0 -Exactly
    }

    It "enters Enable mode with -Enable -DryRun and default -DryRun" {
        $resExplicit = @(Set-KaanGamingQoS -Enable -DryRun)
        $resExplicit.Count | Should -Be 7
        @($resExplicit | Where-Object { $_.Action -eq 'Create' -and $_.Status -eq 'DryRun' }).Count | Should -Be 7

        $resDefault = @(Set-KaanGamingQoS -DryRun)
        $resDefault.Count | Should -Be 7
        @($resDefault | Where-Object { $_.Action -eq 'Create' -and $_.Status -eq 'DryRun' }).Count | Should -Be 7
    }
}
