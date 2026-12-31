#===========================================================================
# Tests - Crysis apply jobs, selection plans, DryRun switch and UI dispatch
#
# Nothing here changes the machine: every Crysis handler is a stub, the job layer's runspace is
# replaced by running its body inline, and log lines go to a file under %TEMP%.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase

    # Each file loads what it uses, so it passes on its own and in any order
    foreach ($relative in @(
        "functions\private\Write-WinUtilLog.ps1",
        "functions\private\Write-KaanUiLog.ps1",
        "functions\private\Write-WinUtilErrorRecord.ps1",
        "functions\private\Measure-WinUtilStep.ps1",
        "functions\private\Start-WinUtilJob.ps1",
        "functions\private\Set-KaanRegistryGuard.ps1",
        "functions\private\Update-KaanDryRunIndicator.ps1",
        "functions\public\Invoke-WPFUIThread.ps1",
        "functions\private\Test-KaanDryRunBlocked.ps1",
        "functions\private\Test-KaanActionFailed.ps1",
        "functions\public\Invoke-WPFButton.ps1"
    )) {
        . (Join-Path $script:repoRoot $relative)
    }

    function Invoke-WPFRunspace { param($ScriptBlock, $ArgumentList, $ParameterList) $null = $ScriptBlock, $ArgumentList, $ParameterList  }
    function Write-WinUtilJobBanner { param([string]$Message, [string]$Level) $null = $Message, $Level  }
    function Step-WinUtilJob { param([string]$Status, [int]$Percent = -1, [string]$State, [string]$Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
    function Invoke-KaanCrysisTweak { param([string]$TweakKey, [switch]$Undo, [switch]$DryRun) $null = $TweakKey, $Undo, $DryRun  }
    function Invoke-KaanCrysisConfigAction { param([string]$ActionKey, [object]$ToggleState, [switch]$Undo, [switch]$DryRun) $null = $ActionKey, $ToggleState, $Undo, $DryRun  }
    function Invoke-WPFPresets { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param($preset, $imported, $checkboxfilterpattern) $null = $preset, $imported, $checkboxfilterpattern  }

    function script:Read-KaanConfig {
        param([string]$Name)
        $path = Join-Path $script:repoRoot "config\$Name.json"
        if (-not (Test-Path -LiteralPath $path)) {
            if ($Name -eq 'crysisconfig') { $path = Join-Path $script:repoRoot "config\kaanconfig.json" }
            elseif ($Name -eq 'crysistweaks') { $path = Join-Path $script:repoRoot "config\kaantweaks.json" }
        }
        Get-Content -Path $path -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    $script:realConfigs = @{
        crysisconfig = Read-KaanConfig -Name "crysisconfig"
        crysistweaks = Read-KaanConfig -Name "crysistweaks"
        tweaks       = Read-KaanConfig -Name "tweaks"
        preset       = Read-KaanConfig -Name "preset"
    }

    function script:New-KaanTestSync {
        param([hashtable]$Configs = $script:realConfigs)
        $logRoot = Join-Path ([System.IO.Path]::GetTempPath()) "kaan-jobs-$([guid]::NewGuid())"
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            configs = $Configs
            logPath = Join-Path $logRoot "logs\winutil_test.log"
            LoggedErrors = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
            ActiveJob = $null
            DryRun = $false
            selectedCrysisTweaks = [System.Collections.Generic.List[string]]::new()
            selectedCrysisConfigs = [System.Collections.Generic.List[string]]::new()
        }))
        $script:logRoot = $logRoot
    }

    # The job layer hands its worker body to Invoke-WPFRunspace; running that body here is the
    # worker, including its error counting and its finish reporting
    function script:Invoke-CapturedJob {
        $jobArgs = $script:capturedRunspaceArgs
        & $script:capturedRunspaceBody `
            -JobName $jobArgs["JobName"] `
            -JobLabel $jobArgs["JobLabel"] `
            -JobBody $jobArgs["JobBody"] `
            -JobParameters $jobArgs["JobParameters"] `
            -JobRestoresAppList $false `
            -JobToken $jobArgs["JobToken"] `
            -TimingStartIndex 0
    }
}

AfterAll {
    Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
}

Describe "Start-KaanCrysisApplyJob" {
    BeforeEach {
        New-KaanTestSync
        $script:capturedRunspaceBody = $null
        $script:capturedRunspaceArgs = $null
        $script:handlerCalls = [System.Collections.Generic.List[object]]::new()

        Mock Write-Host { }
        Mock Write-WinUtilJobBanner { }
        Mock Step-WinUtilJob { }
        Mock Invoke-WPFUIThread { }
        Mock Invoke-WPFRunspace {
            $script:capturedRunspaceBody = $ScriptBlock
            $script:capturedRunspaceArgs = @{}
            foreach ($parameter in $ParameterList) {
                $script:capturedRunspaceArgs[$parameter[0]] = $parameter[1]
            }
            [pscustomobject]@{ MockHandle = $true }
        }
        Mock Invoke-KaanCrysisTweak {
            $script:handlerCalls.Add([pscustomobject]@{ Key = $TweakKey; DryRun = [bool]$DryRun })
            switch ($TweakKey) {
                "Throws"        { throw "handler blew up" }
                "SelfReported"  { Write-KaanUiLog -Level "ERROR" -Component "Test" -Message "self reported"; return $false }
                "SilentFalse"   { return $false }
                default         { return $true }
            }
        }
    }

    AfterEach {
        Remove-Item -Path $script:logRoot -Recurse -Force -ErrorAction SilentlyContinue
        Set-Variable -Name 'WinUtilIsJobWorker' -Scope Global -Value ($false)
        Set-Variable -Name 'WinUtilJobErrorCount' -Scope Global -Value (0)
    }

    It "runs every entry after one throws and counts each failure once" {
        Start-KaanCrysisApplyJob -Kind "Tweaks" -Keys @("First", "Throws", "SelfReported", "SilentFalse", "Last") -Name "CrysisTweaks"
        Invoke-CapturedJob

        @($script:handlerCalls | ForEach-Object { $_.Key }) | Should -Be @("First", "Throws", "SelfReported", "SilentFalse", "Last")
        $sync.LastJobResult.Errors | Should -Be 3
        Should -Invoke Step-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Status -eq "CrysisTweaks basarisiz" -and $State -eq "Error"
        }
        Should -Invoke Step-WinUtilJob -Times 0 -Exactly -ParameterFilter { $Overlay -eq "checkmark" }
        Should -Invoke Write-WinUtilJobBanner -Times 1 -Exactly -ParameterFilter {
            $Level -eq "ERROR" -and $Message -like "*3/5 oge basarisiz: Throws, SelfReported, SilentFalse*"
        }
        $sync.ActiveJob | Should -BeNullOrEmpty
    }

    It "counts a result object with Success = `$false as a failure" {
        Mock Invoke-KaanCrysisConfigAction {
            $script:handlerCalls.Add([pscustomobject]@{ Key = $ActionKey })
            if ($ActionKey -eq "WPFCreateRestorePoint") {
                return [pscustomobject]@{ Success = $false; Message = "restore point failed" }
            }
            return [pscustomobject]@{ Success = $true }
        }

        Start-KaanCrysisApplyJob -Kind "Configs" -Keys @("WPFCreateRestorePoint", "Other") -Name "CrysisConfig"
        Invoke-CapturedJob

        $script:handlerCalls.Count | Should -Be 2
        $sync.LastJobResult.Errors | Should -Be 1
        Should -Invoke Step-WinUtilJob -Times 0 -Exactly -ParameterFilter { $Overlay -eq "checkmark" }
        Should -Invoke Write-WinUtilJobBanner -Times 1 -Exactly -ParameterFilter {
            $Level -eq "ERROR" -and $Message -like "*1/2 oge basarisiz: WPFCreateRestorePoint*"
        }
    }

    It "finishes with a checkmark when every entry succeeds" {
        Start-KaanCrysisApplyJob -Kind "Tweaks" -Keys @("One", "Two") -Name "CrysisTweaks"
        Invoke-CapturedJob

        $sync.LastJobResult.Errors | Should -Be 0
        Should -Invoke Step-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Status -eq "CrysisTweaks tamamlandi" -and $Overlay -eq "checkmark"
        }
    }

    It "re-reads the <Tab> cards' applied badges after a real run" -TestCases @(
        @{ Kind = "Tweaks"; Tab = "CrysisTweaks" }
        @{ Kind = "Configs"; Tab = "CrysisConfig" }
    ) {
        Mock Invoke-KaanCrysisConfigAction { $true }

        Start-KaanCrysisApplyJob -Kind $Kind -Keys @("One", "Throws") -Name $Tab
        Invoke-CapturedJob

        Should -Invoke Invoke-WPFUIThread -Times 1 -Exactly -ParameterFilter {
            $null -ne $Parameters -and $Parameters.TabName -eq $Tab -and "$ScriptBlock" -cmatch 'Update-KaanCrysisStatusBadges'
        }
    }

    It "leaves the badges alone in DryRun, where nothing changed" {
        $sync.DryRun = $true

        Start-KaanCrysisApplyJob -Kind "Tweaks" -Keys @("One") -Name "CrysisTweaks"
        Invoke-CapturedJob

        Should -Invoke Invoke-WPFUIThread -Times 0 -Exactly -ParameterFilter { "$ScriptBlock" -cmatch 'Update-KaanCrysisStatusBadges' }
    }

    It "hands every handler the DryRun state read when the job started" {
        $sync.DryRun = $true
        Start-KaanCrysisApplyJob -Kind "Tweaks" -Keys @("One", "Two") -Name "CrysisTweaks"
        # A change after the start must not reach a job that is already running
        $sync.DryRun = $false
        Invoke-CapturedJob

        @($script:handlerCalls | Where-Object { -not $_.DryRun }).Count | Should -Be 0
        $script:handlerCalls.Count | Should -Be 2
    }

    It "passes a switch's new state and puts the switch back when the action fails" {
        Mock Invoke-KaanCrysisConfigAction {
            $script:handlerCalls.Add([pscustomobject]@{ Key = $ActionKey; ToggleState = $ToggleState })
            return $false
        }

        Start-KaanCrysisApplyJob -Kind "Configs" -Keys @("WPFKaanVpnGuardToggle") -Name "VPN Guard" -ToggleStates @{ WPFKaanVpnGuardToggle = $true }
        Invoke-CapturedJob

        $script:handlerCalls[0].ToggleState | Should -BeTrue
        Should -Invoke Invoke-WPFUIThread -Times 1 -Exactly -ParameterFilter {
            $Async -and $Parameters.ControlName -eq "WPFKaanVpnGuardToggle" -and $Parameters.State -eq $false
        }
    }

    It "leaves a switch where it is when its action succeeded for real" {
        Mock Invoke-KaanCrysisConfigAction { return $true }

        Start-KaanCrysisApplyJob -Kind "Configs" -Keys @("WPFKaanVpnGuardToggle") -Name "VPN Guard" -ToggleStates @{ WPFKaanVpnGuardToggle = $false }
        Invoke-CapturedJob

        # The only interface call left is the badge refresh; none puts the switch back
        Should -Invoke Invoke-WPFUIThread -Times 0 -Exactly -ParameterFilter { $null -ne $Parameters -and $Parameters.ContainsKey('ControlName') }
    }
}

Describe "Invoke-WPFCrysisApply" {
    BeforeEach {
        # No shipped crysistweaks entry is irreversible any more, so the confirmation flow is driven by
        # a synthetic one. It goes onto a copy of the config object: the real (shared) one stays as loaded.
        $tweaksCopy = [pscustomobject]@{}
        foreach ($property in $script:realConfigs.crysistweaks.PSObject.Properties) {
            Add-Member -InputObject $tweaksCopy -NotePropertyName $property.Name -NotePropertyValue $property.Value
        }
        $cfgCopy = [pscustomobject]@{}
        foreach ($property in $script:realConfigs.crysisconfig.PSObject.Properties) {
            Add-Member -InputObject $cfgCopy -NotePropertyName $property.Name -NotePropertyValue $property.Value
        }
        $copyConfigs = @{}
        foreach ($configName in $script:realConfigs.Keys) { $copyConfigs[$configName] = $script:realConfigs[$configName] }
        $copyConfigs["crysistweaks"] = $tweaksCopy
        $copyConfigs["crysisconfig"] = $cfgCopy
        New-KaanTestSync -Configs $copyConfigs
        foreach ($synth in @(
            @{ Name = 'WPFCrysisNextDnsDoH'; Group = 'DNS Yapilandirmasi'; Type = 'Checkbox'; Tags = @('DNS') },
            @{ Name = 'WPFCrysisNextDnsStrict'; Group = 'DNS Yapilandirmasi'; Type = 'Checkbox'; Tags = @('DNS') },
            @{ Name = 'WPFCrysisPurgeNonNextDns'; Group = $null; Type = 'Checkbox'; Tags = @('DNS') },
            @{ Name = 'WPFDpiTurkTelekom'; Group = 'DPI'; Type = 'Checkbox'; Tags = @('DPI') }
        )) {
            $props = [ordered]@{
                Content = $synth.Name; Description = 'Synthetic test entry.'; Icon = 'T'; Chip = 'network'
                Tags = $synth.Tags; Risk = 'safe'; Source = 'pester/kaan-jobs.Tests.ps1'
                Panel = '0'; function = 'Invoke-KaanCrysisConfigAction'; Type = $synth.Type; Order = '90'; Category = '99__Test'
            }
            if ($synth.Group) { $props['ExclusiveGroup'] = $synth.Group }
            Add-Member -InputObject $sync.configs.crysisconfig -NotePropertyName $synth.Name -NotePropertyValue ([pscustomobject]$props)
        }
        Add-Member -InputObject $sync.configs.crysistweaks -NotePropertyName "WPFTweaksTestIrreversible" -NotePropertyValue ([pscustomobject]@{
            Content     = "Test"
            Description = "Synthetic irreversible entry for the confirmation flow."
            Icon        = "T"
            Chip        = "tweak"
            Tags        = @("Irreversible")
            Risk        = "irreversible"
            Source      = "pester/kaan-jobs.Tests.ps1"
            Panel       = "0"
            function    = "Invoke-KaanCrysisTweak"
            Type        = "Checkbox"
            Order       = "99"
            Category    = "99__Test"
        })
        $script:startedKeys = $null
        Mock Write-Host { }
        Mock Show-WinUtilMessage { "OK" }
        Mock Start-KaanCrysisApplyJob { $script:startedKeys = @($Keys) }
    }

    AfterEach {
        Remove-Item -Path $script:logRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "refuses two entries of one ExclusiveGroup and starts nothing" {
        $sync.selectedCrysisConfigs.Add("WPFCrysisNextDnsDoH")
        $sync.selectedCrysisConfigs.Add("WPFCrysisNextDnsStrict")

        Invoke-WPFCrysisApply -Kind "Configs"

        Should -Invoke Start-KaanCrysisApplyJob -Times 0 -Exactly
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Icon -eq "Warning" -and $Message -like "*DNS Yapilandirmasi*" }
        # The selection is the user's; a refused run does not edit it
        $sync.selectedCrysisConfigs.Count | Should -Be 2
    }

    It "runs DNS before GoodbyeDPI and keeps the selection order otherwise" {
        foreach ($key in @("WPFTweaksHardenSmbAndGuest", "WPFDpiTurkTelekom", "WPFCrysisPurgeNonNextDns", "WPFCrysisNextDnsDoH")) {
            $sync.selectedCrysisConfigs.Add($key)
        }

        Invoke-WPFCrysisApply -Kind "Configs"

        $script:startedKeys | Should -Be @("WPFCrysisPurgeNonNextDns", "WPFCrysisNextDnsDoH", "WPFDpiTurkTelekom", "WPFTweaksHardenSmbAndGuest")
    }

    It "asks before an irreversible entry and runs the rest when the answer is No" {
        Mock Show-WinUtilMessage { "No" }
        $sync.selectedCrysisTweaks.Add("WPFTweaksDisableCpuParking")
        $sync.selectedCrysisTweaks.Add("WPFTweaksTestIrreversible")

        Invoke-WPFCrysisApply -Kind "Tweaks"

        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Button -eq "YesNoCancel" }
        $script:startedKeys | Should -Be @("WPFTweaksDisableCpuParking")
    }

    It "runs an irreversible entry only after Yes" {
        Mock Show-WinUtilMessage { [System.Windows.MessageBoxResult]::Yes }
        $sync.selectedCrysisTweaks.Add("WPFTweaksTestIrreversible")
        $sync.selectedCrysisTweaks.Add("WPFTweaksDisableCpuParking")

        Invoke-WPFCrysisApply -Kind "Tweaks"

        $script:startedKeys | Should -Be @("WPFTweaksTestIrreversible", "WPFTweaksDisableCpuParking")
    }

    It "starts nothing when the irreversible prompt is cancelled" {
        Mock Show-WinUtilMessage { "Cancel" }
        $sync.selectedCrysisTweaks.Add("WPFTweaksTestIrreversible")

        Invoke-WPFCrysisApply -Kind "Tweaks"

        Should -Invoke Start-KaanCrysisApplyJob -Times 0 -Exactly
    }

    It "does not ask in DryRun, where nothing irreversible can happen" {
        $sync.DryRun = $true
        $sync.selectedCrysisTweaks.Add("WPFTweaksTestIrreversible")

        Invoke-WPFCrysisApply -Kind "Tweaks"

        Should -Invoke Show-WinUtilMessage -Times 0 -Exactly
        $script:startedKeys | Should -Be @("WPFTweaksTestIrreversible")
    }

    It "tells the user when nothing is selected" {
        Invoke-WPFCrysisApply -Kind "Configs"

        Should -Invoke Start-KaanCrysisApplyJob -Times 0 -Exactly
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly
    }
}

Describe "Crysis buttons and switches" {
    BeforeEach {
        $cfgCopy = [pscustomobject]@{}
        foreach ($property in $script:realConfigs.crysisconfig.PSObject.Properties) {
            Add-Member -InputObject $cfgCopy -NotePropertyName $property.Name -NotePropertyValue $property.Value
        }
        $copyConfigs = @{}
        foreach ($configName in $script:realConfigs.Keys) { $copyConfigs[$configName] = $script:realConfigs[$configName] }
        $copyConfigs["crysisconfig"] = $cfgCopy
        New-KaanTestSync -Configs $copyConfigs
        Add-Member -InputObject $sync.configs.crysisconfig -NotePropertyName "WPFKaanVpnGuardToggle" -NotePropertyValue ([pscustomobject]@{
            Content = @("VPN Guard: AKT$([char]0x0130)F", "VPN Guard: PAS$([char]0x0130)F"); Type = "ToggleButton"; function = "Invoke-KaanCrysisConfigAction"
        })
        Add-Member -InputObject $sync.configs.crysisconfig -NotePropertyName "WPFRunDriverManager" -NotePropertyValue ([pscustomobject]@{
            Content = "Driver Manager"; Type = "Button"; function = "Invoke-KaanCrysisConfigAction"
        })
        Mock Write-Host { }
        Mock Show-WinUtilMessage { "OK" }
        Mock Step-WinUtilJob { }
        Mock Start-KaanCrysisApplyJob { }
        $toggle = New-Object System.Windows.Controls.Primitives.ToggleButton
        $toggle.IsChecked = $true
        $sync["WPFKaanVpnGuardToggle"] = $toggle
    }

    AfterEach {
        Remove-Item -Path $script:logRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "runs a switch as a job with the state it was switched to" {
        Invoke-WPFButton -Button "WPFKaanVpnGuardToggle"

        Should -Invoke Start-KaanCrysisApplyJob -Times 1 -Exactly -ParameterFilter {
            $Kind -eq "Configs" -and (@($Keys) -join ",") -eq "WPFKaanVpnGuardToggle" -and $ToggleStates["WPFKaanVpnGuardToggle"] -eq $true -and $Name -eq "VPN Guard: AKT$([regex]::Unescape('\u0130'))F"
        }
    }

    It "puts a switch back when another job is running" {
        $sync.ActiveJob = "Install"

        Invoke-WPFButton -Button "WPFKaanVpnGuardToggle"

        Should -Invoke Start-KaanCrysisApplyJob -Times 0 -Exactly
        $sync["WPFKaanVpnGuardToggle"].IsChecked | Should -BeFalse
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Message -like "Install hala calisiyor*" }
    }

    It "runs a CrysisConfig button through the same failure-counting job" {
        Invoke-WPFButton -Button "WPFRunDriverManager"

        Should -Invoke Start-KaanCrysisApplyJob -Times 1 -Exactly -ParameterFilter {
            $Kind -eq "Configs" -and (@($Keys) -join ",") -eq "WPFRunDriverManager" -and $ToggleStates.Count -eq 0
        }
    }
}

Describe "DryRun switch" {
    BeforeEach {
        New-KaanTestSync
        Mock Write-Host { }
        Mock Show-WinUtilMessage { "OK" }
        Mock Step-WinUtilJob { }

        $dispatcher = [pscustomobject]@{ HasShutdownStarted = $false }
        $dispatcher | Add-Member -MemberType ScriptMethod -Name CheckAccess -Value { $true }
        $sync.Form = [pscustomobject]@{ Dispatcher = $dispatcher }

        $script:toggle = New-Object System.Windows.Controls.Primitives.ToggleButton
        $script:banner = New-Object System.Windows.Controls.TextBlock
        $script:banner.Visibility = [System.Windows.Visibility]::Collapsed
        $sync["WPFToggleDryRun"] = $script:toggle
        $sync["WPFDryRunBanner"] = $script:banner
    }

    AfterEach {
        Remove-Item -Path $script:logRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "turns DryRun on from the switch and shows the banner" {
        $script:toggle.IsChecked = $true

        Invoke-WPFButton -Button "WPFToggleDryRun"

        $sync.DryRun | Should -BeTrue
        $script:banner.Visibility | Should -Be ([System.Windows.Visibility]::Visible)
    }

    It "turns DryRun off again and hides the banner" {
        $sync.DryRun = $true
        $script:banner.Visibility = [System.Windows.Visibility]::Visible
        $script:toggle.IsChecked = $false

        Invoke-WPFButton -Button "WPFToggleDryRun"

        $sync.DryRun | Should -BeFalse
        $script:banner.Visibility | Should -Be ([System.Windows.Visibility]::Collapsed)
    }

    It "refuses to change DryRun under a running job and puts the switch back" {
        $sync.ActiveJob = "CrysisTweaks"
        $script:toggle.IsChecked = $true

        Invoke-WPFButton -Button "WPFToggleDryRun"

        $sync.DryRun | Should -BeFalse
        $script:toggle.IsChecked | Should -BeFalse
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Message -like "*CrysisTweaks*" }
    }

    It "does nothing without a window or without the controls" {
        $sync.Form = $null
        $sync.DryRun = $true
        { Update-KaanDryRunIndicator } | Should -Not -Throw
        $script:banner.Visibility | Should -Be ([System.Windows.Visibility]::Collapsed)

        $dispatcher = [pscustomobject]@{ HasShutdownStarted = $false }
        $dispatcher | Add-Member -MemberType ScriptMethod -Name CheckAccess -Value { $true }
        $sync.Form = [pscustomobject]@{ Dispatcher = $dispatcher }
        $sync.Remove("WPFToggleDryRun")
        $sync.Remove("WPFDryRunBanner")
        { Update-KaanDryRunIndicator } | Should -Not -Throw
    }
}

Describe "Selection plan" {
    BeforeEach {
        Mock Write-Host { }
    }

    AfterEach {
        Remove-Item -Path $script:logRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "does not count two entries writing the same value as a conflict" {
        $configs = @{
            tweaks = [pscustomobject]@{
                WPFTweaksA = [pscustomobject]@{ registry = @([pscustomobject]@{ Path = "HKLM:\SOFTWARE\Test"; Name = "Value"; Type = "DWord"; Value = "0" }) }
                WPFTweaksB = [pscustomobject]@{ registry = @([pscustomobject]@{ Path = "hklm:\software\test"; Name = "value"; Type = "DWord"; Value = "0" }) }
                WPFTweaksC = [pscustomobject]@{ registry = @([pscustomobject]@{ Path = "HKLM:\SOFTWARE\Test"; Name = "Value"; Type = "DWord"; Value = "1" }) }
            }
        }
        New-KaanTestSync -Configs $configs

        $map = Get-KaanDeclaredTweakConflicts

        $map["WPFTweaksA"].ContainsKey("WPFTweaksB") | Should -BeFalse
        $map["WPFTweaksA"]["WPFTweaksC"] | Should -Be "Registry"
        $map["WPFTweaksB"]["WPFTweaksC"] | Should -Be "Registry"
    }

    It "leaves entries of one ExclusiveGroup to the group check and keeps declared conflicts informational" {
        $configs = @{
            crysisconfig = [pscustomobject]@{
                WPFSetX   = [pscustomobject]@{ ExclusiveGroup = "X"; registry = @([pscustomobject]@{ Path = "HKCU:\T"; Name = "N"; Value = "1" }) }
                WPFResetX = [pscustomobject]@{ ExclusiveGroup = "X"; registry = @([pscustomobject]@{ Path = "HKCU:\T"; Name = "N"; Value = "0" }) }
                WPFOther  = [pscustomobject]@{ Conflicts = @("WPFSetX") }
            }
        }
        New-KaanTestSync -Configs $configs

        $map = Get-KaanDeclaredTweakConflicts
        $map["WPFSetX"]["WPFOther"] | Should -Be "Declared"
        $map["WPFSetX"].ContainsKey("WPFResetX") | Should -BeFalse

        $plan = Get-KaanSelectionPlan -SelectedKeys @("WPFSetX", "WPFOther", "WPFResetX")
        @($plan.Exclusive).Count | Should -Be 1
        $plan.Exclusive[0].Group | Should -Be "X"
        @($plan.Dropped).Count | Should -Be 0
    }

    It "drops the later of two entries writing different values without touching the selection" {
        $configs = @{
            tweaks = [pscustomobject]@{
                WPFTweaksA = [pscustomobject]@{ registry = @([pscustomobject]@{ Path = "HKLM:\SOFTWARE\Test"; Name = "Value"; Value = "0" }) }
                WPFTweaksC = [pscustomobject]@{ registry = @([pscustomobject]@{ Path = "HKLM:\SOFTWARE\Test"; Name = "Value"; Value = "1" }) }
            }
        }
        New-KaanTestSync -Configs $configs
        $sync.selectedTweaks = [System.Collections.Generic.List[string]]::new([string[]]@("WPFTweaksA", "WPFTweaksC"))

        $plan = Get-KaanSelectionPlan -SelectedKeys @("WPFTweaksA", "WPFTweaksC", "WPFTweaksA")

        $plan.Ordered | Should -Be @("WPFTweaksA")
        $plan.Dropped | Should -Be @("WPFTweaksC")
        $sync.selectedTweaks.Count | Should -Be 2
    }

    It "accepts every preset in preset.json as it is" {
        New-KaanTestSync
        foreach ($preset in $script:realConfigs.preset.PSObject.Properties) {
            $plan = Get-KaanSelectionPlan -SelectedKeys ([string[]]@($preset.Value))
            @($plan.Exclusive).Count | Should -Be 0 -Because "preset '$($preset.Name)' must not pick two entries of one group"
            @($plan.Dropped).Count | Should -Be 0 -Because "preset '$($preset.Name)' must not need entries dropped"
        }
    }

    It "flags every Risk 'irreversible' entry and nothing else" {
        New-KaanTestSync
        $allTweaks = @($script:realConfigs.crysistweaks.PSObject.Properties | Where-Object { $_.Name -notlike '_*' } | ForEach-Object { $_.Name })

        $plan = Get-KaanSelectionPlan -SelectedKeys $allTweaks

        $expected = @($script:realConfigs.crysistweaks.PSObject.Properties | Where-Object { [string]$_.Value.Risk -eq 'irreversible' } | ForEach-Object { $_.Name })
        @($plan.Irreversible) | Should -Be $expected
        $plan.Ordered | Should -Be $allTweaks
    }
}
