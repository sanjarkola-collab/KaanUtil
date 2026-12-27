#===========================================================================
# Tests - Windows Update Profiles
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFUpdatesdisable.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFUpdatesdefault.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFUpdatessecurity.ps1")

    function Write-WinUtilLog {
        param($Message, $Level, $Component) $null = $Message, $Level, $Component
    }
    function Show-WinUtilMessage {
        param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon
    }
    function Get-ScheduledTask {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($TaskPath, $ErrorAction) $null = $TaskPath, $ErrorAction
    }
    function Disable-ScheduledTask {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param(
            [Parameter(ValueFromPipeline = $true)]
            $InputObject,
            $ErrorAction
        )
        process { $null = $InputObject, $ErrorAction;  }
    }
    function Enable-ScheduledTask {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param(
            [Parameter(ValueFromPipeline = $true)]
            $InputObject,
            $ErrorAction
        )
        process { $null = $InputObject, $ErrorAction;  }
    }
    function secedit {
        param(
            [Parameter(ValueFromRemainingArguments = $true)]
            $Arguments
        ) $null = $Arguments
    }

    # The service and task helpers the profiles go through; each test mocks them
    function Set-KaanWindowsUpdateService { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $StartupType, [switch]$Stop, [switch]$Start, [switch]$DryRun); $null = $Name, $StartupType, $Stop, $Start, $DryRun;  $true }
    function Save-KaanUpdateTaskState { param([string[]]$TaskPaths, [switch]$DryRun); $null = $TaskPaths, $DryRun;  $true }
    function Restore-KaanUpdateTaskState { param([string[]]$TaskPaths, [switch]$DryRun); $null = $TaskPaths, $DryRun;  $true }

    $script:updateTaskPaths = @(
        '\Microsoft\Windows\InstallService\*',
        '\Microsoft\Windows\UpdateOrchestrator\*',
        '\Microsoft\Windows\UpdateAssistant\*',
        '\Microsoft\Windows\WaaSMedic\*',
        '\Microsoft\Windows\WindowsUpdate\*',
        '\Microsoft\WindowsUpdate\*'
    )
}

Describe "Invoke-WPFUpdatesdisable" {
    BeforeEach {
        Mock Write-Host { }
        Mock Write-WinUtilLog { }
        Mock Show-WinUtilMessage { "Yes" }
        Mock New-Item { }
        Mock Set-ItemProperty { }
        Mock Set-KaanWindowsUpdateService { $true }
        Mock Save-KaanUpdateTaskState { $true }
        Mock Remove-Item { }
        Mock Get-ScheduledTask {
            [pscustomobject]@{
                TaskPath = $TaskPath
            }
        }
        Mock Disable-ScheduledTask { }
    }

    It "sets update disable registry policy values" {
        Invoke-WPFUpdatesdisable

        Should -Invoke -CommandName New-Item -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -and $Force -eq $true
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -and
                $Name -eq "NoAutoUpdate" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -and
                $Name -eq "AUOptions" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config" -and
                $Name -eq "DODownloadMode" -and
                $Type -eq "DWord" -and
                $Value -eq 0
        }
    }

    It "stops and disables the update services, Medic included, and clears the SoftwareDistribution folder" {
        Invoke-WPFUpdatesdisable

        foreach ($expectedServiceName in @("BITS", "wuauserv", "UsoSvc", "WaaSMedicSvc")) {
            $expected = $expectedServiceName
            Should -Invoke -CommandName Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter {
                $Name -eq $expected -and $StartupType -eq "Disabled" -and $Stop
            }
        }
        Should -Invoke -CommandName Remove-Item -Times 1 -Exactly -ParameterFilter {
            $Path -eq "C:\Windows\SoftwareDistribution\*" -and
                $Recurse -eq $true -and
                $Force -eq $true
        }
    }

    It "disables update scheduled task paths" {
        Invoke-WPFUpdatesdisable

        foreach ($expectedTaskPath in $script:updateTaskPaths) {
            $expected = $expectedTaskPath
            Should -Invoke -CommandName Get-ScheduledTask -Times 1 -Exactly -ParameterFilter {
                $TaskPath -eq $expected
            }
        }
        Should -Invoke -CommandName Disable-ScheduledTask -Times $script:updateTaskPaths.Count -Exactly
    }

    It "requires confirmation before disabling updates" {
        Mock Show-WinUtilMessage { "No" }

        Invoke-WPFUpdatesdisable

        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter {
            $Title -eq "Disable Windows Update?" -and
                $Button -eq "YesNo" -and
                $Icon -eq "Warning"
        }
        Should -Not -Invoke Set-ItemProperty
        Should -Not -Invoke Set-KaanWindowsUpdateService
        Should -Not -Invoke Remove-Item
    }

    It "records the scheduled tasks' state before anything changes" {
        Invoke-WPFUpdatesdisable

        Should -Invoke Save-KaanUpdateTaskState -Times 1 -Exactly -ParameterFilter { @($TaskPaths).Count -eq $script:updateTaskPaths.Count }
    }

    It "changes nothing when the task state cannot be recorded" {
        Mock Save-KaanUpdateTaskState { $false }

        { Invoke-WPFUpdatesdisable } | Should -Throw '*kaydedilemedi*'

        Should -Not -Invoke Set-ItemProperty
        Should -Not -Invoke Set-KaanWindowsUpdateService
        Should -Not -Invoke Disable-ScheduledTask
    }

    It "reports a service it could not disable instead of 'completed'" {
        Mock Set-KaanWindowsUpdateService { $Name -ne 'WaaSMedicSvc' }

        { Invoke-WPFUpdatesdisable } | Should -Throw '*WaaSMedicSvc*'
    }

    It "warns instead of claiming success when SoftwareDistribution removal fails" {
        Mock Write-Warning { }
        Mock Remove-Item { Write-Error 'File locked in SoftwareDistribution' }

        Invoke-WPFUpdatesdisable

        Should -Invoke -CommandName Write-WinUtilLog -Times 1 -Exactly -ParameterFilter {
            $Level -eq 'WARN' -and $Message -like '*SoftwareDistribution*'
        }
        Should -Not -Invoke -CommandName Write-WinUtilLog -ParameterFilter {
            $Message -eq 'Cleared SoftwareDistribution folder.'
        }
    }
}

Describe "Invoke-WPFUpdatesdefault" {
    BeforeEach {
        Mock Write-Host { }
        Mock Write-WinUtilLog { }
        Mock Remove-Item { }
        Mock Remove-ItemProperty { }
        Mock Get-ItemProperty {
            [pscustomobject]@{
                SettingsPageVisibility = "hide:windowsupdate"
            }
        }
        Mock Set-KaanWindowsUpdateService { $true }
        Mock Restore-KaanUpdateTaskState { $true }
        Mock Get-ScheduledTask {
            [pscustomobject]@{
                TaskPath = $TaskPath
            }
        }
        Mock Enable-ScheduledTask { }
        Mock secedit { }
    }

    It "removes only registry values managed by WinUtil" {
        Invoke-WPFUpdatesdefault

        $expectedRegistryValues = @(
            @("HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU", "NoAutoUpdate", "AUOptions", "NoAutoRebootWithLoggedOnUsers", "AUPowerManagement"),
            @("HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate", "ExcludeWUDriversInQualityUpdate", "DeferFeatureUpdates", "DeferFeatureUpdatesPeriodInDays", "DeferQualityUpdates", "DeferQualityUpdatesPeriodInDays"),
            @("HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings", "BranchReadinessLevel", "DeferFeatureUpdatesPeriodInDays", "DeferQualityUpdatesPeriodInDays"),
            @("HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata", "PreventDeviceMetadataFromNetwork"),
            @("HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching", "DontPromptForWindowsUpdate", "DontSearchWindowsUpdate", "DriverUpdateWizardWuSearchEnabled"),
            @("HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config", "DODownloadMode")
        )

        foreach ($expectedEntry in $expectedRegistryValues) {
            $expectedPath = $expectedEntry[0]
            foreach ($expectedName in $expectedEntry[1..($expectedEntry.Count - 1)]) {
                $valueName = $expectedName
                Should -Invoke -CommandName Remove-ItemProperty -Times 1 -Exactly -ParameterFilter {
                    $Path -eq $expectedPath -and $Name -eq $valueName
                }
            }
        }
        Should -Not -Invoke Remove-Item
        Should -Invoke -CommandName Remove-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" -and
                $Name -eq "SettingsPageVisibility"
        }
    }

    It "preserves unrelated Settings page visibility policy" {
        Mock Get-ItemProperty {
            [pscustomobject]@{
                SettingsPageVisibility = "hide:privacy"
            }
        }

        Invoke-WPFUpdatesdefault

        Should -Not -Invoke Remove-ItemProperty -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" -and
                $Name -eq "SettingsPageVisibility"
        }
    }

    It "restores the Windows default startup type of each update service, Medic included" {
        Invoke-WPFUpdatesdefault

        Should -Invoke Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter { $Name -eq "BITS" -and $StartupType -eq "Manual" }
        Should -Invoke Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter { $Name -eq "wuauserv" -and $StartupType -eq "Manual" }
        Should -Invoke Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter { $Name -eq "UsoSvc" -and $StartupType -eq "Automatic" -and $Start }
        Should -Invoke Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter { $Name -eq "WaaSMedicSvc" -and $StartupType -eq "Manual" }
    }

    It "enables only the recorded tasks, not every task under the update paths" {
        Invoke-WPFUpdatesdefault

        Should -Invoke Restore-KaanUpdateTaskState -Times 1 -Exactly -ParameterFilter { @($TaskPaths).Count -eq $script:updateTaskPaths.Count }
        Should -Not -Invoke Enable-ScheduledTask
        Should -Not -Invoke secedit
    }

    It "reports a service or task it could not restore" {
        Mock Restore-KaanUpdateTaskState { $false }

        { Invoke-WPFUpdatesdefault } | Should -Throw '*zamanlanmis gorevler*'
    }
}

Describe "Invoke-WPFUpdatessecurity" {
    BeforeEach {
        Mock Write-Host { }
        Mock Write-WinUtilLog { }
        Mock New-Item { }
        Mock Set-ItemProperty { }
        Mock Remove-ItemProperty { }
        Mock Set-KaanWindowsUpdateService { $true }
        Mock Restore-KaanUpdateTaskState { $true }
        Mock Get-ScheduledTask {
            [pscustomobject]@{
                TaskPath = $TaskPath
            }
        }
        Mock Enable-ScheduledTask { }
    }

    It "restores update availability before applying recommended settings" {
        Invoke-WPFUpdatessecurity

        Should -Invoke -CommandName Remove-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -and
                $Name -eq "NoAutoUpdate"
        }
        Should -Invoke -CommandName Remove-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config" -and
                $Name -eq "DODownloadMode"
        }
        Should -Invoke Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter { $Name -eq "BITS" -and $StartupType -eq "Manual" }
        Should -Invoke Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter { $Name -eq "wuauserv" -and $StartupType -eq "Manual" }
        Should -Invoke Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter { $Name -eq "UsoSvc" -and $StartupType -eq "Automatic" -and $Start }
        Should -Invoke Set-KaanWindowsUpdateService -Times 1 -Exactly -ParameterFilter { $Name -eq "WaaSMedicSvc" -and $StartupType -eq "Manual" }
        # Only the recorded tasks come back; enabling every task also turned on those Windows ships disabled
        Should -Invoke Restore-KaanUpdateTaskState -Times 1 -Exactly -ParameterFilter { @($TaskPaths).Count -eq $script:updateTaskPaths.Count }
        Should -Not -Invoke Enable-ScheduledTask
    }

    It "disables driver metadata and Windows Update driver search" {
        Invoke-WPFUpdatessecurity

        Should -Invoke -CommandName New-Item -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata" -and $Force -eq $true
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata" -and
                $Name -eq "PreventDeviceMetadataFromNetwork" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching" -and
                $Name -eq "DontPromptForWindowsUpdate" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching" -and
                $Name -eq "DontSearchWindowsUpdate" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching" -and
                $Name -eq "DriverUpdateWizardWuSearchEnabled" -and
                $Type -eq "DWord" -and
                $Value -eq 0
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -and
                $Name -eq "ExcludeWUDriversInQualityUpdate" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
    }

    It "sets recommended update deferral and auto-reboot policy values" {
        Invoke-WPFUpdatessecurity

        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -and
                $Name -eq "DeferFeatureUpdates" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -and
                $Name -eq "DeferFeatureUpdatesPeriodInDays" -and
                $Type -eq "DWord" -and
                $Value -eq 365
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -and
                $Name -eq "DeferQualityUpdates" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" -and
                $Name -eq "DeferQualityUpdatesPeriodInDays" -and
                $Type -eq "DWord" -and
                $Value -eq 4
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -and
                $Name -eq "AUOptions" -and
                $Type -eq "DWord" -and
                $Value -eq 4
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -and
                $Name -eq "NoAutoRebootWithLoggedOnUsers" -and
                $Type -eq "DWord" -and
                $Value -eq 1
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -and
                $Name -eq "AUPowerManagement" -and
                $Type -eq "DWord" -and
                $Value -eq 0
        }
    }

    It "removes legacy WinUtil deferral values from the unsupported UX settings path" {
        Invoke-WPFUpdatessecurity

        foreach ($expectedValueName in @("BranchReadinessLevel", "DeferFeatureUpdatesPeriodInDays", "DeferQualityUpdatesPeriodInDays")) {
            $expected = $expectedValueName
            Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter {
                $Path -eq "HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings" -and
                    $Name -eq $expected
            }
        }
    }
}

Describe "Update task state record" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Set-KaanUpdateTaskState.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
        function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
        function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:recordPath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\update-scheduled-tasks.json')
        Mock Get-KaanUpdateTaskStatePath { $script:recordPath }
        Mock Write-WinUtilLog { }
        Mock Get-ScheduledTask { [pscustomobject]@{ TaskPath = '\Microsoft\Windows\InstallService\'; TaskName = 'ScanForUpdates'; State = 'Disabled' } }
    }

    It "keeps the first record when 'Devre disi' runs again" {
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $script:recordPath) -Force
        $first = '{ "Tasks": [ { "TaskPath": "\Microsoft\Windows\InstallService\\", "TaskName": "ScanForUpdates", "State": "Ready" } ] }'
        Set-Content -LiteralPath $script:recordPath -Value $first -Encoding UTF8 -NoNewline

        Save-KaanUpdateTaskState -TaskPaths @('\Microsoft\Windows\InstallService\*') | Should -BeTrue

        Get-Content -LiteralPath $script:recordPath -Raw | Should -Be $first
        Should -Invoke Get-ScheduledTask -Times 0 -Exactly
    }

    It "refuses a record whose owner is not trusted" {
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $script:recordPath) -Force
        Set-Content -LiteralPath $script:recordPath -Value '{ "Tasks": [] }' -Encoding UTF8
        Mock Test-KaanTrustedStateFile { $false }

        Save-KaanUpdateTaskState -TaskPaths @('\Microsoft\Windows\InstallService\*') | Should -BeFalse
        Restore-KaanUpdateTaskState -TaskPaths @('\Microsoft\Windows\InstallService\*') | Should -BeFalse
    }

    It "keeps the record when a task cannot be enabled again" {
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $script:recordPath) -Force
        Set-Content -LiteralPath $script:recordPath -Value '{ "Tasks": [ { "TaskPath": "\Microsoft\Windows\InstallService\\", "TaskName": "ScanForUpdates", "State": "Ready" } ] }' -Encoding UTF8
        Mock Enable-ScheduledTask { throw 'Access is denied' }

        Restore-KaanUpdateTaskState -TaskPaths @('\Microsoft\Windows\InstallService\*') | Should -BeFalse

        Test-Path -LiteralPath $script:recordPath | Should -BeTrue
    }
}
