if ($PSScriptRoot -and [string]::Equals((Split-Path -Leaf $PSScriptRoot), 'public', [System.StringComparison]::OrdinalIgnoreCase)) {
    $bhPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'private\Invoke-KaanButtonHelpers.ps1'
    if (Test-Path -LiteralPath $bhPath -PathType Leaf) { . $bhPath }
}

function Invoke-WPFButton {

    <#

    .SYNOPSIS
        Routes a button press, deciding whether it is interface work or a job

    .DESCRIPTION
        This is the one place that classifies a button. Anything that changes the system runs
        through Start-WinUtilJob, which means it gets the busy flag, the progress bar, the
        taskbar item, the console banner and the log lines without each workflow arranging that
        for itself. Anything that only changes what the interface is showing runs here and now,
        because pushing it onto a worker would just make it slower.

        CrysisConfig buttons and switches run through Start-KaanCrysisApplyJob, so a handler
        that reports $false or throws ends its job as failed instead of with a checkmark.

    .PARAMETER Button
        The name of the button that was clicked

    #>

    Param ([string]$Button)

    # Clear the progress left behind by the previous job, but never while one is running
    if (-not $sync.ActiveJob) {
        Step-WinUtilJob -Hide
    }

    if ((Get-Command -Name 'Invoke-KaanFluentUiButton' -ErrorAction SilentlyContinue) -and (Invoke-KaanFluentUiButton -Button $Button)) {
        return
    }

    # Switch-driven buttons that change the system. Anything in feature.json counts too. The
    # WPFPanel* entries are the exception only when they hand off to a Windows applet, which is
    # what a missing function means; the two that carry one change the system themselves and
    # would otherwise run their waits on the interface thread with nothing reporting them.
    #
    # This is a whitelist on purpose: window chrome and popup toggles also reach here, because
    # every Button in $sync gets wired to this function, and they must not become jobs.
    $workButtons = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]@(
            "WPFInstallUpgrade", "WPFAddUltPerf", "WPFRemoveUltPerf",
            "WPFUpdatesdefault", "WPFUpdatesdisable", "WPFUpdatessecurity",
            "WPFGetInstalledAppx", "WPFClearPackageCache"
        ),
        [System.StringComparer]::OrdinalIgnoreCase
    )

    $featureEntry = if ($sync.configs -and $sync.configs.feature) { $sync.configs.feature.$Button } else { $null }
    $crysisEntry = if ($sync.configs -and $sync.configs.crysisconfig) { $sync.configs.crysisconfig.$Button } else { $null }
    # Feature installation owns its selection validation and snapshots the selection before it
    # starts a job. Wrapping it here would turn its "nothing selected" return into job success.
    $isConfigWork = $null -ne $featureEntry -and -not [string]::Equals($Button, "WPFFeatureInstall", [System.StringComparison]::OrdinalIgnoreCase) -and
        (-not $Button.StartsWith("WPFPanel", [System.StringComparison]::OrdinalIgnoreCase) -or $featureEntry.function)
    $isCrysisWork = $null -ne $crysisEntry -and ($crysisEntry.Type -eq "Button" -or $crysisEntry.Type -eq "ToggleButton")

    # A CrysisConfig button or switch, or a button elsewhere that runs one of its actions. The
    # action has one owner, the CrysisConfig entry. Static DPI/DNS card buttons in WPFTab7 also
    # route through Invoke-WPFCrysisButton so their jobs/DryRun/logging stay uniform.
    $staticCrysisActionButtons = @(
        "WPFRunCensorshipLayerScan", "WPFDpiStop", "WPFConfigureNextDnsApi",
        "WPFRunSpeedTest", "WPFRunDnsLeakTest", "WPFDriverRepairNow", "WPFKaanRefreshTelemetry"
    )
    $crysisActionKey = switch ($Button) {
        "WPFDriverRepairNow"        { "WPFRunDriverRepair" }
        "WPFKaanRefreshTelemetry"   { "WPFKaanRefreshTelemetry" }
        default { if ($isCrysisWork -or ($Button -in $staticCrysisActionButtons)) { $Button } }
    }

    if ($crysisActionKey) {
        try {
            Invoke-WPFCrysisButton -Button $Button -ActionKey $crysisActionKey
        } catch {
            Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Button '$Button'"
        }
        return
    }

    # Upstream WinUtil workflows with no DryRun of their own. Keep -CaseSensitive switch with
    # canonical XAML spellings for AST contract checks, plus OrdinalIgnoreCase fallback so
    # casing variants or Turkish tr-TR 'I'/'i' never bypass the DryRun guard.
    $dryRunPlan = switch -CaseSensitive ($Button) {
        "WPFInstall"             { "kurulacak uygulamalar: " + (@($sync.selectedApps) -join ", ") }
        "WPFUninstall"           { "kaldirilacak uygulamalar: " + (@($sync.selectedApps) -join ", ") }
        "WPFInstallUpgrade"      { "yuklu tum paketler guncellenecek ($($sync.preferences.packagemanager))" }
        "WPFTweaksbutton"        { "uygulanacak ayarlar: " + (@($sync.selectedTweaks) -join ", ") }
        "WPFUndoall"             { "geri alinacak ayarlar: " + (@($sync.selectedTweaks) -join ", ") }
        "WPFRestoreTweakBackup"  { "son ayar yedegi geri yuklenecek" }
        "WPFAddUltPerf"          { "Nihai Performans guc plani eklenecek" }
        "WPFRemoveUltPerf"       { "Nihai Performans oncesindeki guc planina donulecek" }
        "WPFUpdatesdefault"      { "Windows Update varsayilanlari geri yuklenecek" }
        "WPFUpdatesdisable"      { "Windows Update kapatilacak" }
        "WPFUpdatessecurity"     { "onerilen Windows Update ayarlari uygulanacak" }
        "WPFInstallSelectedAppx" { "kurulacak AppX paketleri: " + (@($sync.selectedAppx) -join ", ") }
        "WPFRemoveSelectedAppx"  { "kaldirilacak AppX paketleri: " + (@($sync.selectedAppx) -join ", ") }
    }
    if ($null -eq $dryRunPlan) {
        $dryRunPlans = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $dryRunPlans["WPFInstall"] = "kurulacak uygulamalar: " + (@($sync.selectedApps) -join ", ")
        $dryRunPlans["WPFUninstall"] = "kaldirilacak uygulamalar: " + (@($sync.selectedApps) -join ", ")
        $dryRunPlans["WPFInstallUpgrade"] = "yuklu tum paketler guncellenecek ($($sync.preferences.packagemanager))"
        $dryRunPlans["WPFTweaksbutton"] = "uygulanacak ayarlar: " + (@($sync.selectedTweaks) -join ", ")
        $dryRunPlans["WPFUndoall"] = "geri alinacak ayarlar: " + (@($sync.selectedTweaks) -join ", ")
        $dryRunPlans["WPFRestoreTweakBackup"] = "son ayar yedegi geri yuklenecek"
        $dryRunPlans["WPFAddUltPerf"] = "Nihai Performans guc plani eklenecek"
        $dryRunPlans["WPFRemoveUltPerf"] = "Nihai Performans oncesindeki guc planina donulecek"
        $dryRunPlans["WPFUpdatesdefault"] = "Windows Update varsayilanlari geri yuklenecek"
        $dryRunPlans["WPFUpdatesdisable"] = "Windows Update kapatilacak"
        $dryRunPlans["WPFUpdatessecurity"] = "onerilen Windows Update ayarlari uygulanacak"
        $dryRunPlans["WPFInstallSelectedAppx"] = "kurulacak AppX paketleri: " + (@($sync.selectedAppx) -join ", ")
        $dryRunPlans["WPFRemoveSelectedAppx"] = "kaldirilacak AppX paketleri: " + (@($sync.selectedAppx) -join ", ")
        $null = $dryRunPlans.TryGetValue($Button, [ref]$dryRunPlan)
    }
    if ($null -ne $dryRunPlan -and (Test-KaanDryRunBlocked -Action (Get-WinUtilButtonLabel -Button $Button) -Detail $dryRunPlan)) {
        return
    }

    if ($isConfigWork -or $workButtons.Contains($Button)) {
        $updatesDisableConfirmed = $false
        if ([string]::Equals($Button, "WPFUpdatesdisable", [System.StringComparison]::OrdinalIgnoreCase)) {
            $updatesDisableConfirmed = Confirm-WPFUpdatesdisable
            if (-not $updatesDisableConfirmed) {
                return
            }
        }
        # The Windows Update reset deletes update policy values and resets the network stack; it is
        # asked once before the job starts. DryRun changes nothing, so it is not asked there.
        if ([string]::Equals($Button, "WPFFixesUpdate", [System.StringComparison]::OrdinalIgnoreCase) -and -not ($sync.DryRun -eq $true) -and -not (Confirm-WPFFixesUpdate)) {
            return
        }
        # Asked here, on the interface thread, before the job holds the busy flag for minutes
        if ($Button -eq "WPFInstallUpgrade" -and -not ($sync.DryRun -eq $true) -and (Test-WinUtilOfflineBlocked -Action "Paket guncelleme")) {
            return
        }

        Start-WinUtilJob -Name (Get-WinUtilButtonLabel -Button $Button) -Parameters @{
            Button = $Button
            UpdatesDisableConfirmed = $updatesDisableConfirmed
        } -ScriptBlock {
            param($Button, $UpdatesDisableConfirmed)

            Invoke-WPFButtonAction -Button $Button -UpdatesDisableConfirmed:$UpdatesDisableConfirmed
        }
        return
    }

    # A handler that throws on the interface thread would otherwise reach the user as a bare
    # message with no indication of which control produced it
    try {
        Invoke-WPFButtonAction -Button $Button
    } catch {
        Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Button '$Button'"
    }
}

function Get-WinUtilButtonLabel {
    <#
    .SYNOPSIS
        Returns the name a button's job should be reported under.

    .DESCRIPTION
        Whatever the button says is what the progress bar, the banner and the log say, so the
        wording never drifts from the interface and there is no second list to maintain. Falls
        back to the button name when there is nothing to read.

        A switch (ToggleButton) carries two captions, on and off; the one for the state it was
        just switched to is used.
    #>
    param([string]$Button)

    $content = if ($sync.configs.feature.$Button) {
        $sync.configs.feature.$Button.Content
    } elseif ($sync.configs.crysisconfig -and $sync.configs.crysisconfig.$Button) {
        $sync.configs.crysisconfig.$Button.Content
    } else {
        $null
    }

    $captions = @($content | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    if ($captions.Count -gt 1) {
        $control = $sync[$Button]
        $isOff = $null -ne $control -and $null -ne $control.PSObject.Properties['IsChecked'] -and $control.IsChecked -ne $true
        $content = if ($isOff) { $captions[1] } else { $captions[0] }
    } elseif ($captions.Count -eq 1) {
        $content = $captions[0]
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$content)) {
        return ([string]$content).Trim()
    }

    $control = $sync.$Button
    if ($control -and $control.Content) {
        $text = if ($control.Content -is [string]) { $control.Content } else { $control.Content.Text }
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            return ([string]$text).Trim()
        }
    }

    $fallback = ($Button -replace '^WPF', '')
    if ([string]::IsNullOrWhiteSpace($fallback)) {
        return "KaanUtil"
    }
    return $fallback
}

function Invoke-WPFButtonAction {

    <#

    .SYNOPSIS
        Invokes the function associated with the clicked button

    .DESCRIPTION
        The work itself. Called by Invoke-WPFButton, either directly or from inside a job, so it
        must not concern itself with progress, busy state or banners.

        Names are matched exactly, never as wildcards: a wildcard compares with the current
        culture, and on Turkish Windows 'I' and 'i' are different letters.

    .PARAMETER Button
        The name of the button that was clicked

    #>

    Param (
        [string]$Button,
        [switch]$UpdatesDisableConfirmed
    )

    # Check if button is defined in feature config with function or InvokeScript
    if ($sync.configs.feature.$Button) {
        $buttonConfig = $sync.configs.feature.$Button

        # DRYRUN GUARD. These Config tab entries come from upstream WinUtil, which has no DryRun:
        # with the switch on, "Ag Yigitini Sifirla" still ran 'netsh winsock reset', the NTP fix
        # ran w32tm, the WinGet repair reinstalled WinGet. A function that declares -DryRun gets
        # it; an applet shortcut (WPFPanel*, it only opens a window) runs as usual; anything else
        # is not run and says so.
        if ($sync.DryRun -eq $true) {
            $functionCommand = if ($buttonConfig.function) { Get-Command $buttonConfig.function -ErrorAction SilentlyContinue } else { $null }
            if ($null -ne $functionCommand -and $functionCommand.Parameters.ContainsKey('DryRun')) {
                & $functionCommand -DryRun
                return
            }
            $isAppletShortcut = $Button.StartsWith("WPFPanel", [System.StringComparison]::OrdinalIgnoreCase) -and -not $buttonConfig.function
            if (-not $isAppletShortcut) {
                $dryRunLabel = if ($buttonConfig.Content) { [string]$buttonConfig.Content } else { $Button }
                Write-WinUtilLog -Component "DryRun" -Message "[DryRun] '$dryRunLabel' calistirilmadi: bu islem deneme kipini desteklemiyor ve sistemi degistirir."
                return
            }
        }

        # If button has a function defined, call it
        if ($buttonConfig.function) {
            $functionName = $buttonConfig.function
            if (Get-Command $functionName -ErrorAction SilentlyContinue) {
                & $functionName
                return
            }
        }

        # If button has InvokeScript defined, execute the scripts
        if ($buttonConfig.InvokeScript -and $buttonConfig.InvokeScript.Count -gt 0) {
            foreach ($script in $buttonConfig.InvokeScript) {
                if (-not [string]::IsNullOrWhiteSpace($script)) {
                    Invoke-Command -ScriptBlock ([scriptblock]::Create($script)) -ErrorAction Stop
                }
            }
            return
        }
    }

    # Tab headers are the only family matched by shape rather than by name
    if ($Button.StartsWith("WPFTab", [System.StringComparison]::OrdinalIgnoreCase) -and
        $Button.EndsWith("BT", [System.StringComparison]::OrdinalIgnoreCase)) {
        if ($sync.ContainsKey($Button) -and $null -ne $sync[$Button] -and $null -ne $sync[$Button].PSObject.Properties["IsEnabled"] -and $sync[$Button].IsEnabled -eq $false) {
            return
        }
        Invoke-WPFTab $Button
        return
    }

    # Normalize legacy Crysis* button aliases to canonical WPFKaan* names
    $legacyButtonMap = @{
        "WPFCrysisConfigClear"           = "WPFKaanConfigClear"
        "WPFCrysisConfigApplySelected"   = "WPFKaanConfigApplySelected"
        "WPFCrysisConfigUndoSelected"    = "WPFKaanConfigUndoSelected"
        "WPFCrysisConfigPresetStandard"  = "WPFKaanConfigPresetStandard"
        "WPFCrysisConfigPresetMinimal"   = "WPFKaanConfigPresetMinimal"
        "WPFCrysisConfigPresetAdvanced"  = "WPFKaanConfigPresetAdvanced"
        "WPFCrysisConfigSelectAll"       = "WPFKaanConfigSelectAll"
        "WPFCrysisTweaksClear"           = "WPFKaanTweaksClear"
        "WPFCrysisTweaksApplySelected"   = "WPFKaanTweaksApplySelected"
        "WPFCrysisTweaksUndoSelected"    = "WPFKaanTweaksUndoSelected"
        "WPFCrysisTweaksPresetStandard"  = "WPFKaanTweaksPresetStandard"
        "WPFCrysisTweaksPresetMinimal"   = "WPFKaanTweaksPresetMinimal"
        "WPFCrysisTweaksPresetAdvanced"  = "WPFKaanTweaksPresetAdvanced"
        "WPFCrysisTweaksSelectAll"       = "WPFKaanTweaksSelectAll"
    }
    if ($legacyButtonMap.ContainsKey($Button)) {
        $Button = $legacyButtonMap[$Button]
    }

    # Fallback to hard-coded switch for buttons not in feature.json
    Switch ($Button) {
        "WPFKaanConfigClear" {
            if ($sync.selectedCrysisConfigs) {
                $sync.selectedCrysisConfigs.ToArray() | ForEach-Object {
                    if ($sync.ContainsKey($_) -and $sync.$_) { $sync.$_.IsChecked = $false }
                }
                $sync.selectedCrysisConfigs.Clear()
            }
            if (Get-Command Update-KaanCrysisSelectionCount -ErrorAction SilentlyContinue) {
                Update-KaanCrysisSelectionCount -TabName "KaanConfig"
            }
        }
        "WPFKaanConfigApplySelected" {Invoke-WPFCrysisApply -Kind "Configs"}
        "WPFKaanConfigUndoSelected" {Invoke-WPFCrysisApply -Kind "Configs" -Undo}
        "WPFKaanTweaksClear" {
            if ($sync.selectedCrysisTweaks) {
                $sync.selectedCrysisTweaks.ToArray() | ForEach-Object {
                    if ($sync.ContainsKey($_) -and $sync.$_) { $sync.$_.IsChecked = $false }
                }
                $sync.selectedCrysisTweaks.Clear()
            }
            if (Get-Command Update-KaanCrysisSelectionCount -ErrorAction SilentlyContinue) {
                Update-KaanCrysisSelectionCount -TabName "KaanTweaks"
            }
        }
        "WPFKaanConfigPresetStandard" {Invoke-WPFCrysisPreset -Kind "Configs" -Preset "Standard"}
        "WPFKaanConfigPresetMinimal" {Invoke-WPFCrysisPreset -Kind "Configs" -Preset "Minimal"}
        "WPFKaanConfigPresetAdvanced" {Invoke-WPFCrysisPreset -Kind "Configs" -Preset "Advanced"}
        "WPFKaanConfigSelectAll" {Invoke-WPFCrysisSelectAll -Kind "Configs"}
        "WPFKaanTweaksPresetStandard" {Invoke-WPFCrysisPreset -Kind "Tweaks" -Preset "Standard"}
        "WPFKaanTweaksPresetMinimal" {Invoke-WPFCrysisPreset -Kind "Tweaks" -Preset "Minimal"}
        "WPFKaanTweaksPresetAdvanced" {Invoke-WPFCrysisPreset -Kind "Tweaks" -Preset "Advanced"}
        "WPFKaanTweaksSelectAll" {Invoke-WPFCrysisSelectAll -Kind "Tweaks"}
        "WPFKaanTweaksApplySelected" {Invoke-WPFCrysisApply -Kind "Tweaks"}
        "WPFKaanTweaksUndoSelected" {Invoke-WPFCrysisApply -Kind "Tweaks" -Undo}
        "WPFToggleDryRun" {Switch-KaanDryRun}
        "WPFDriverStatusRefresh" {Update-KaanDriverStatusPanel -Force}
        "WPFInstall" {Invoke-WPFInstall}
        "WPFUninstall" {Invoke-WPFUnInstall}
        "WPFInstallUpgrade" {Invoke-WPFInstallUpgrade}
        "WPFCollapseAllCategories" {Invoke-WPFToggleAllCategories -Action "Collapse"}
        "WPFExpandAllCategories" {Invoke-WPFToggleAllCategories -Action "Expand"}
        "WPFstandard" {Invoke-WPFPresets "Standard" -checkboxfilterpattern "WPFTweak*"}
        "WPFminimal" {Invoke-WPFPresets "Minimal" -checkboxfilterpattern "WPFTweak*"}
        "WPFAdvanced" {Invoke-WPFPresets "Advanced" -checkboxfilterpattern "WPFTweak*"}
        "WPFPreviewTweaks" {Invoke-WPFPreviewTweaks}
        "WPFRestoreTweakBackup" {Invoke-WPFRestoreTweakBackup}
        "WPFClearTweaksSelection" {Invoke-WPFPresets -imported $true -checkboxfilterpattern "WPFTweak*"}
        "WPFClearInstallSelection" {Invoke-WPFPresets -imported $true -checkboxfilterpattern "WPFInstall*"}
        "WPFKaanAppsSelect" {Invoke-WPFKaanAppsSelect}
        # The bundle lists live in preset.json, where the configs tests check every key
        "WPFBundleDeveloper" {Invoke-WPFPresets "KaanDeveloper" -checkboxfilterpattern "WPFInstall*"}
        "WPFBundleGamer" {Invoke-WPFPresets "KaanGamer" -checkboxfilterpattern "WPFInstall*"}
        "WPFBundleSecurity" {Invoke-WPFPresets "KaanSecurity" -checkboxfilterpattern "WPFInstall*"}
        "WPFBundleOffice" {Invoke-WPFPresets "KaanOffice" -checkboxfilterpattern "WPFInstall*"}
        "WPFClearPackageCache" {
            $isDryRun = $sync.DryRun -eq $true
            if (Get-Command Clear-KaanPackageCache -ErrorAction SilentlyContinue) {
                # Reports its own outcome, and an ERROR it logs counts against this job
                $null = Clear-KaanPackageCache -DryRun:$isDryRun
            } else {
                Write-WinUtilLog -Level "WARN" -Component "Cache" -Message "Paket onbellegi temizleyicisi (Clear-KaanPackageCache) bu surumde yok; hicbir sey silinmedi."
            }
        }
        "WPFTweaksbutton" {Invoke-WPFtweaksbutton}
        "WPFAddUltPerf" {
            $ultBlocked = $false
            if (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) {
                $ultEntry = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks -and $sync.configs.tweaks.PSObject.Properties['WPFAddUltPerf']) {
                    $sync.configs.tweaks.WPFAddUltPerf
                } else {
                    [pscustomobject]@{ RequiredChassis = @('Desktop'); ExcludedCpuTraits = @('AmdX3dDualCcd') }
                }
                $compat = Test-KaanTweakOsCompatibility -TweakEntry $ultEntry -TweakKey 'WPFAddUltPerf'
                if ($null -ne $compat -and ($compat.IsConditionBlocked -eq $true -or $compat.IsCompatible -eq $false)) {
                    $ultBlocked = $true
                    Write-WinUtilLog -Level "WARN" -Component "Power" -Message "WPFAddUltPerf engellendi: $($compat.Reason)"
                    Show-WinUtilMessage -Message "Nihai Performans guc plani bu sistemde engellendi:`n$($compat.Reason)" -Title "Donanim Uyumluluk Korumasi" -Button "OK" -Icon "Warning"
                }
            }
            if (-not $ultBlocked) { Invoke-WPFUltimatePerformance -Enable }
        }
        "WPFRemoveUltPerf" {Invoke-WPFUltimatePerformance}
        "WPFUndoall" {Invoke-WPFundoall}
        "WPFUpdatesdefault" {Invoke-WPFUpdatesdefault}
        "WPFUpdatesdisable" {Invoke-WPFUpdatesdisable -Confirmed:$UpdatesDisableConfirmed}
        "WPFUpdatessecurity" {Invoke-WPFUpdatessecurity}
        "WPFGetInstalled" {Invoke-WPFGetInstalled -CheckBox "winget"}
        "WPFGetInstalledTweaks" {Invoke-WPFGetInstalled -CheckBox "tweaks"}
        "WPFAppxRemoval" {Invoke-WPFTab "WPFTab6BT"}
        "WPFNavAppxShortcut" {Invoke-WPFTab "WPFTab6BT"}
        "WPFBackToTweaks" {Invoke-WPFTab "WPFTab2BT"}
        "WPFSmartOptimize" {
            if (-not (Get-Command -Name 'Invoke-KaanSmartOptimizer' -ErrorAction SilentlyContinue)) {
                Show-WinUtilMessage -Message "Akıllı Optimizasyon motoru (Invoke-KaanSmartOptimizer) yüklü değil." -Title "KaanUtil - Akıllı Analiz" -Button "OK" -Icon "Warning" | Out-Null
                return
            }

            $applySmartPlanToUi = {
                param($Analysis)
                if ($null -eq $Analysis) { return }

                $allRawKeys = [System.Collections.Generic.List[string]]::new()
                foreach ($recKey in @($Analysis.RecommendedTweaks)) {
                    if (-not [string]::IsNullOrWhiteSpace([string]$recKey)) {
                        [void]$allRawKeys.Add([string]$recKey)
                    }
                }
                foreach ($extraKey in @('WPFTweaksConsumerFeatures', 'WPFTweaksStorageSense', 'WPFTweaksDisableExplorerAutoDiscovery')) {
                    [void]$allRawKeys.Add($extraKey)
                }
                if ($Analysis.IsWin11) {
                    [void]$allRawKeys.Add('WPFTweaksEndTaskOnTaskbar')
                }

                $resolvedTargets = [System.Collections.Generic.List[string]]::new()
                $seenTargets = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                $hasResolver = $null -ne (Get-Command -Name 'Resolve-KaanTweakId' -ErrorAction SilentlyContinue)
                foreach ($rawKey in $allRawKeys) {
                    $resolved = if ($hasResolver) { @(Resolve-KaanTweakId -TweakId $rawKey) } else { @() }
                    $targets = @($resolved | Where-Object { $null -ne $_ -and $null -ne $_.PSObject.Properties['Key'] -and -not [string]::IsNullOrWhiteSpace([string]$_.Key) } | ForEach-Object { [string]$_.Key })
                    if ($targets.Count -eq 0) {
                        $targets = @($rawKey)
                    }
                    foreach ($targetKey in $targets) {
                        if (-not [string]::IsNullOrWhiteSpace($targetKey) -and $seenTargets.Add($targetKey)) {
                            [void]$resolvedTargets.Add($targetKey)
                        }
                    }
                }

                $prevImport = $sync.ImportInProgress
                $sync.ImportInProgress = $true
                try {
                    if (Get-Command -Name 'Update-WinUtilSelections' -ErrorAction SilentlyContinue) {
                        $null = Update-WinUtilSelections -flatJson $resolvedTargets.ToArray() -SkipUnknown
                    } else {
                        foreach ($targetKey in $resolvedTargets) {
                            if ($sync.ContainsKey($targetKey) -and $null -ne $sync[$targetKey] -and $sync[$targetKey] -is [System.Windows.Controls.CheckBox]) {
                                $sync[$targetKey].IsChecked = $true
                            }
                        }
                    }
                    if (Get-Command -Name 'Reset-WPFCheckBoxes' -ErrorAction SilentlyContinue) {
                        Reset-WPFCheckBoxes -doToggles $false
                    }
                } finally {
                    $sync.ImportInProgress = $prevImport
                }

                $tab2Count = 0
                $tab7Count = 0
                $tab8Count = 0
                if (Get-Command -Name 'Resolve-WinUtilSelectionKey' -ErrorAction SilentlyContinue) {
                    foreach ($tKey in $resolvedTargets) {
                        $sel = Resolve-WinUtilSelectionKey -Key $tKey
                        switch ($sel.List) {
                            'selectedTweaks'       { $tab2Count++ }
                            'selectedCrysisConfigs' { $tab7Count++ }
                            'selectedCrysisTweaks'  { $tab8Count++ }
                        }
                    }
                } else {
                    $tab8Count = $resolvedTargets.Count
                }

                $reasonsText = if ($Analysis.OptimizationReasons -and $Analysis.OptimizationReasons.Count -gt 0) {
                    ($Analysis.OptimizationReasons | ForEach-Object { "• $_" }) -join "`n"
                } else {
                    "Sistem profiline uygun güvenli ince ayarlar seçildi."
                }
                $msg = "<b>Donanım ve Sistem Profili</b>`n" +
                       "• İşletim Sistemi: $($Analysis.OSName) (Build $($Analysis.OSBuild))`n" +
                       "• İşlemci: $($Analysis.CpuName) ($($Analysis.CpuCores) çekirdek / $($Analysis.CpuLogical) mantıksal)`n" +
                       "• Kasa Tipi: $($Analysis.ChassisKind) | GPU: $(@($Analysis.GpuVendors) -join ', ')`n`n" +
                       "<b>Sekmelere Göre İşaretlenen Öneriler (Toplam $($resolvedTargets.Count) ayar)</b>`n" +
                       "• Optimizasyon (Alt+O): $tab2Count ayar`n" +
                       "• İleri Optimizasyon (Alt+C): $tab8Count ayar`n" +
                       "• Ağ &amp; Güvenlik (Alt+D): $tab7Count ayar`n`n" +
                       "<b>Analiz Gerekçeleri</b>`n" +
                       "$reasonsText`n`n" +
                       "Henüz hiçbir sistem değişikliği yapılmadı. Önizleme yapabilir veya ilgili sekmelerde 'Seçilenleri Uygula' / 'Tweakleri Uygula' ile onaylayabilirsiniz."
                if (Get-Command -Name 'Show-KaanCustomDialog' -ErrorAction SilentlyContinue) {
                    Show-KaanCustomDialog -Title "KaanUtil - Akıllı Donanım Analizi" -Message $msg -Width 660 -Height 480 -EnableScroll $true | Out-Null
                } else {
                    Show-WinUtilMessage -Message $msg -Title "KaanUtil - Akıllı Donanım Analizi" -Button "OK" -Icon "Information" | Out-Null
                }
            }

            $isLiveUi = ($null -ne $sync -and $sync['Form'] -is [System.Windows.Window] -and $sync['Form'].IsVisible -and (Get-Command -Name 'Start-WinUtilJob' -ErrorAction SilentlyContinue))
            if ($isLiveUi) {
                Start-WinUtilJob -Name "Akıllı Donanım Analizi" -Description "Donanım ve sistem profili taranıyor" -Parameters @{
                    UiApplyScript = $applySmartPlanToUi.ToString()
                } -ScriptBlock {
                    param($UiApplyScript)
                    Step-WinUtilJob -Status "Donanım profili analiz ediliyor..." -Percent 30
                    $analysis = Invoke-KaanSmartOptimizer
                    Step-WinUtilJob -Status "Önerilen ayarlar seçiliyor..." -Percent 90
                    if ($null -ne $analysis) {
                        Invoke-WPFUIThread -Parameters @{
                            Analysis      = $analysis
                            UiApplyScript = $UiApplyScript
                        } -ScriptBlock {
                            param($Analysis, $UiApplyScript)
                            $cb = [scriptblock]::Create($UiApplyScript)
                            & $cb $Analysis
                        }
                    }
                    Step-WinUtilJob -Status "Akıllı analiz tamamlandı" -Percent 100
                }
            } else {
                $analysis = Invoke-KaanSmartOptimizer
                & $applySmartPlanToUi $analysis
            }
        }
        "WPFInstallSelectedAppx" {Invoke-WPFAppxInstall}
        "WPFRemoveSelectedAppx" {Invoke-WPFAppxRemoval}
        "WPFDefaultAppxSelection" {Invoke-WPFPresets "AppxDefault" -checkboxfilterpattern "WPFAppx*"}
        "WPFSelectSafeAppx" {
            $hasProtectCheck = $null -ne (Get-Command -Name 'Test-KaanAppxProtected' -ErrorAction SilentlyContinue)
            foreach ($appxKey in $sync.configs.appxHashtable.Keys) {
                if ($sync.ContainsKey($appxKey) -and $null -ne $sync[$appxKey]) {
                    $isProtected = if ($hasProtectCheck) {
                        Test-KaanAppxProtected -PackageIdOrKey $appxKey
                    } else {
                        $entry = $sync.configs.appxHashtable[$appxKey]
                        -not ($null -ne $entry -and $entry.SafeToRemove -eq $true)
                    }
                    $sync[$appxKey].IsChecked = (-not $isProtected)
                }
            }
        }
        "WPFSelectAllAppx" {
            $sync.configs.appxHashtable.Keys | ForEach-Object {
                if ($sync.ContainsKey($_) -and $null -ne $sync[$_]) { $sync.$_.IsChecked = $true }
            }
        }
        "WPFClearAppxSelection" {
            $sync.configs.appxHashtable.Keys | ForEach-Object {
                if ($sync.ContainsKey($_) -and $null -ne $sync[$_]) { $sync.$_.IsChecked = $false }
            }
        }
        "WPFGetInstalledAppx" {
            $installedAppxPackages = Get-WinUtilInstalledAPPX
            Invoke-WPFUIThread -Parameters @{ Installed = $installedAppxPackages } -ScriptBlock {
                param($Installed)
                foreach ($appx in $sync.configs.appxHashtable.GetEnumerator()) {
                    if ($appx.Value.PackageId -in $Installed) {
                        if ($sync.ContainsKey($appx.Key) -and $null -ne $sync[$appx.Key]) {
                            $sync[$appx.Key].IsChecked = $true
                        }
                    }
                }
            }
        }
        # Closing may be declined, or leave a job running that outlives the window, so the
        # goodbye belongs at the point the process actually ends rather than here
        "WPFCloseButton" {$sync.Form.Close()}
        "WPFTab9BT" { Invoke-WPFTab "WPFTab9BT" }
        "WPFMinimizeButton" {[Windows.SystemCommands]::MinimizeWindow($sync.Form)}
        "WPFMaximizeButton" {
            if ($sync.Form.WindowState -eq [Windows.WindowState]::Normal) {
                [Windows.SystemCommands]::MaximizeWindow($sync.Form)
            } else {
                [Windows.SystemCommands]::RestoreWindow($sync.Form)
            }
        }
        "WPFselectedAppsButton" { if ($null -ne $sync.selectedAppsPopup) { $sync.selectedAppsPopup.IsOpen = -not $sync.selectedAppsPopup.IsOpen } }
    }
}

function Switch-KaanDryRun {
    <#
    .SYNOPSIS
        Turns the DryRun mode on or off from its switch in the window.

    .DESCRIPTION
        The switch has already moved when this runs, so its state is the one asked for. A job
        reads DryRun while it runs, so the mode is not changed under one: the switch is put back
        and the user is told why.
    #>
    param()

    $toggle = $sync["WPFToggleDryRun"]
    $requested = if ($null -ne $toggle -and $null -ne $toggle.PSObject.Properties['IsChecked']) {
        $toggle.IsChecked -eq $true
    } else {
        -not ($sync.DryRun -eq $true)
    }

    if ($sync.ActiveJob) {
        Update-KaanDryRunIndicator
        Show-WinUtilMessage -Message "'$($sync.ActiveJob)' calisirken deneme kipi (DryRun) degistirilemez. Islem bitince tekrar deneyin." -Title "KaanUtil - DryRun" -Button "OK" -Icon "Warning" | Out-Null
        return
    }

    $sync.DryRun = [bool]$requested
    Update-KaanDryRunIndicator
    if ($sync.DryRun) {
        Write-WinUtilLog -Level "WARN" -Component "DryRun" -Message "Deneme kipi ACIK: dugmeler sistemi degistirmez, yalniz ne yapacaklarini gunluge '[DryRun]' ile yazar."
    } else {
        Write-WinUtilLog -Component "DryRun" -Message "Deneme kipi KAPALI: dugmeler sistemi gercekten degistirir."
    }
}
