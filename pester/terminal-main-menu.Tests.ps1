#===========================================================================
# Tests - the -Terminal / -TUI main menu and the menus it reaches
#===========================================================================
# -Terminal used to open only the dashboard, so the other console menus were unreachable and
# [0] there ended the session. Every sub-menu and console read is mocked: nothing touches the
# machine and no key is waited for.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Show-KaanMainMenu.ps1")

    function Show-KaanBanner { param([string]$SubTitle) }
    function Write-WinUtilErrorRecord { param($ErrorRecord, $Component, $Context, [switch]$DetailOnly) }
    function Set-KaanLanguage { param([string]$Language, [switch]$DryRun) $true }

    $script:subMenus = @(
        'Show-KaanDashboard', 'Show-KaanTweaksMenu', 'Show-KaanSecurityMenu', 'Show-KaanDnsMenu',
        'Show-KaanAppsMenu', 'Show-KaanAppxMenu', 'Show-KaanCliToolsMenu', 'Show-KaanFeaturesMenu',
        'Show-KaanPresetsMenu', 'Show-KaanCustomBatchMenu', 'Show-KaanRollbackMenu', 'Show-KaanDiagnosticsMenu')
    foreach ($name in $script:subMenus) {
        New-Item -Path "function:global:$name" -Value { } -Force | Out-Null
    }

    # Feeds Read-Host one answer per call, in order
    function Set-MenuInput {
        param([string[]]$Answers)
        $script:menuInput = [System.Collections.Generic.Queue[string]]::new([string[]]$Answers)
        Mock Read-Host { $script:menuInput.Dequeue() }
    }

    $script:previousLanguage = $global:KaanCurrentLanguage
}

AfterAll {
    foreach ($name in $script:subMenus) { Remove-Item -Path "function:global:$name" -ErrorAction SilentlyContinue }
    $global:KaanCurrentLanguage = $script:previousLanguage
}

Describe "Show-KaanMainMenu" {
    BeforeEach {
        Mock Write-Host { }
        Mock Start-Sleep { }
        $global:KaanCurrentLanguage = 'tr-TR'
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
        $global:KaanCurrentLanguage = $From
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
}

Describe "Security menu Stealer Sentry V2 entry" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanSecurityMenu.ps1")
        function Write-KaanUiLog { param($Level, $Component, $Message) }
        function Get-KaanSysmonStatus { [pscustomobject]@{ Running = $false; Installed = $false } }
        function Invoke-KaanStealerSentryV2 { param([switch]$DryRun) }
        function Invoke-KaanStealerSentry { param([switch]$DryRun) }
        if (-not (Get-Command -Name Get-MpPreference -ErrorAction SilentlyContinue)) {
            function Get-MpPreference { param([Parameter(ValueFromRemainingArguments = $true)]$Rest) }
        }
        $script:previousSync = $global:sync
    }

    AfterAll { $global:sync = $script:previousSync }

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
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $DryRun })
        Set-MenuInput -Answers @('26', '', '0')

        Show-KaanSecurityMenu

        Should -Invoke Invoke-KaanStealerSentryV2 -Times 1 -Exactly -ParameterFilter { [bool]$DryRun -eq $global:sync.DryRun }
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
        function Write-KaanUiLog { param($Level, $Component, $Message) }
        function Get-KaanSecurityDashboard { [pscustomobject]@{ SecurityScore = 50 } }
        function Get-KaanCpuParkingStatus { [pscustomobject]@{ ParkingDisabled = $false } }
        function Get-KaanMsiDeviceList { param([switch]$ShowAll) @() }
        function Restore-KaanMsiMode { param([switch]$DryRun) }
        function Restore-KaanCpuParking { param([switch]$DryRun) }
        function Disable-KaanMsiMode { param([string[]]$Categories, [string[]]$DeviceIds, [switch]$DryRun) }
        if (-not (Get-Command -Name Get-NetTCPConnection -ErrorAction SilentlyContinue)) {
            function Get-NetTCPConnection { param([Parameter(ValueFromRemainingArguments = $true)]$Rest) }
        }
        $script:previousSync = $global:sync
    }

    AfterAll { $global:sync = $script:previousSync }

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
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $DryRun })
        Set-MenuInput -Answers @($Choice, '', '0')

        Show-KaanDashboard

        Should -Invoke $Command -Times 1 -Exactly -ParameterFilter { [bool]$DryRun -eq $global:sync.DryRun }
        # Writing 0 on every device is not an undo of [3]
        Should -Invoke Disable-KaanMsiMode -Times 0 -Exactly
    }

    It "says the undo failed when there is no backup to restore" {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false })
        Mock Restore-KaanMsiMode { $false }
        Set-MenuInput -Answers @('5', '', '0')

        Show-KaanDashboard

        Should -Invoke Write-Host -ParameterFilter { "$Object" -like '*Geri alınamadı*' } -Times 1 -Exactly
        Should -Invoke Write-Host -ParameterFilter { "$Object" -like '*geri yüklendi*' } -Times 0 -Exactly
    }

    It "does not claim a restore under DryRun" {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $true })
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
        function Set-KaanTimerResolutionNt { param([double]$DesiredResolutionMs = 0.5, [bool]$SetResolution = $true, [switch]$DryRun) }
        function Get-KaanVbsHvciStatus { param([switch]$Quiet) }
        $script:previousSync = $global:sync
    }

    AfterAll { $global:sync = $script:previousSync }

    BeforeEach {
        Mock Write-Host { }
        Mock Set-KaanTimerResolutionNt { [pscustomobject]@{ Success = $true; Changed = $true; Message = 'reverted' } }
    }

    It "releases the lock on [16] with the session's DryRun (<DryRun>)" -TestCases @(@{ DryRun = $true }, @{ DryRun = $false }) {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $DryRun })
        Set-MenuInput -Answers @('16', '', '0')

        Show-KaanDiagnosticsMenu

        Should -Invoke Set-KaanTimerResolutionNt -Times 1 -Exactly -ParameterFilter { $SetResolution -eq $false -and [bool]$DryRun -eq $global:sync.DryRun }
    }

    It "shows a failed release in red" {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false })
        Mock Set-KaanTimerResolutionNt { [pscustomobject]@{ Success = $false; Changed = $false; Message = 'NTSTATUS 1' } }
        Set-MenuInput -Answers @('16', '', '0')

        Show-KaanDiagnosticsMenu

        Should -Invoke Write-Host -Times 1 -Exactly -ParameterFilter { "$Object" -like '*NTSTATUS 1*' -and $ForegroundColor -eq 'Red' }
    }

    It "shows the read-only VBS / HVCI panel on [17]" {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false })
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
        function Set-KaanGamingQoS { param([switch]$Enable, [switch]$Remove, [switch]$ListPolicies, [switch]$DryRun) }
        $script:previousSync = $global:sync
    }

    AfterAll { $global:sync = $script:previousSync }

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
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $DryRun })
        $script:mode = $Mode
        Set-MenuInput -Answers @($Choice, '', '0')

        Show-KaanTweaksMenu

        Should -Invoke Set-KaanGamingQoS -Times 1 -Exactly -ParameterFilter {
            [bool]$DryRun -eq $global:sync.DryRun -and
            [bool]$Enable -eq ($script:mode -eq 'Enable') -and [bool]$Remove -eq ($script:mode -eq 'Remove')
        }
    }
}
