function Reset-WPFCheckBoxes {
    <#

    .SYNOPSIS
        Set WinUtil checkboxes to match $sync.selected values.
        Should only need to be run if $sync.selected updated outside of UI (i.e. presets or import)

    .DESCRIPTION
        Only selection checkboxes are touched: apps, tweaks, features, AppX and the CrysisTweaks /
        CrysisConfig boxes, found by config membership. Other checkboxes (for example the
        Win11 ISO options) keep what the user set.

        Toggles are never set from the selection lists. A toggle shows the live state of the
        machine and switching it applies or undoes the tweak, so which controls count as toggles
        comes from the config Type (WPFTweaksDisableLockscreen is one) and not from the name.

    .PARAMETER doToggles
        Allows toggles to be switched on. They are only switched when -ToggleKeys names them, so
        the call a tab build makes never changes a toggle and never changes the system.

    .PARAMETER checkboxfilterpattern
        The Pattern to use when filtering through CheckBoxes, defaults to "**"
        Used to make reset blazingly fast.

    .PARAMETER ToggleKeys
        Toggles an import or a preset asked for. Each one that is off is switched on, which
        applies it through the toggle's own handler exactly as a click would. Toggles not named
        are left alone; their state already reflects the machine. In DryRun nothing is switched:
        each toggle that would have been switched on is logged as '[DryRun]' instead.
    #>

    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param (
        [Parameter(position=0)]
        [bool]$doToggles = $false,

        [Parameter(position=1)]
        [string]$checkboxfilterpattern = "**",

        [string[]]$ToggleKeys = @()
    )

    $sync = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    if ($null -eq $sync) {
        return
    }

    # -------------------------------------------------------------------------
    # UI Thread Dispatcher & STA Cross-Thread Marshaling Safety
    # -------------------------------------------------------------------------
    $syncRef = $sync
    $form = if ($syncRef -is [System.Collections.IDictionary]) { $syncRef['Form'] } elseif ($null -ne $syncRef.PSObject.Properties['Form']) { $syncRef.Form } else { $null }
    $dispatcherObjectType = 'System.Windows.Threading.DispatcherObject' -as [type]
    $dispatcherType = 'System.Windows.Threading.Dispatcher' -as [type]
    $isRealWpfForm = ($null -ne $dispatcherObjectType -and $form -is $dispatcherObjectType)
    $dispatcher = if ($null -ne $form -and $null -ne $form.PSObject.Properties['Dispatcher']) { $form.Dispatcher } else { $null }
    if ($isRealWpfForm -and $null -ne $dispatcherType -and ($dispatcher -is $dispatcherType)) {
        if (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) {
            if (-not (Test-WinUtilUIAlive)) {
                return
            }
        }
        if ($dispatcher.HasShutdownStarted -or $dispatcher.HasShutdownFinished) {
            return
        }

        # Verify whether the current thread is the STA UI thread that owns the controls
        if (-not $dispatcher.CheckAccess()) {
            if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
                Invoke-WPFUIThread -Parameters @{
                    doToggles             = $doToggles
                    checkboxfilterpattern = $checkboxfilterpattern
                    ToggleKeys            = $ToggleKeys
                } -ScriptBlock {
                    param($doToggles, $checkboxfilterpattern, $ToggleKeys)
                    Reset-WPFCheckBoxes -doToggles $doToggles -checkboxfilterpattern $checkboxfilterpattern -ToggleKeys $ToggleKeys
                }
                return
            }
            try {
                $dispatcher.Invoke([Action]{
                    Reset-WPFCheckBoxes -doToggles $doToggles -checkboxfilterpattern $checkboxfilterpattern -ToggleKeys $ToggleKeys
                })
            }
            catch [System.OperationCanceledException] {
                return
            }
            catch [System.InvalidOperationException] {
                return
            }
            return
        }
    }

    # Keys are compared in their canonical spelling, so an entry added as WPFInstallWPFInstallX
    # or with different casing still matches its control
    $index = Get-WinUtilSelectionIndex
    $ordinal = [System.StringComparison]::OrdinalIgnoreCase

    $selectedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($listName in @('selectedApps', 'selectedTweaks', 'selectedFeatures', 'selectedAppx', 'selectedCrysisTweaks', 'selectedCrysisConfigs')) {
        foreach ($selectedKey in @($sync[$listName])) {
            if ([string]::IsNullOrWhiteSpace($selectedKey)) {
                continue
            }
            $canonical = $null
            if (-not $index.KeyOf.TryGetValue([string]$selectedKey, [ref]$canonical)) {
                $canonical = [string]$selectedKey
            }
            [void]$selectedSet.Add($canonical)
        }
    }

    $namePattern = [System.Management.Automation.WildcardPattern]::new(
        $checkboxfilterpattern,
        [System.Management.Automation.WildcardOptions]::IgnoreCase -bor [System.Management.Automation.WildcardOptions]::CultureInvariant
    )

    # A synchronized Hashtable protects individual operations, not enumeration. Materialize the
    # snapshot under its lock, then release it before handlers run and mutate $sync.
    [System.Threading.Monitor]::Enter($sync.SyncRoot)
    try {
        $syncEntries = @($sync.GetEnumerator())
    } finally {
        [System.Threading.Monitor]::Exit($sync.SyncRoot)
    }
    foreach ($syncEntry in $syncEntries) {
        if ($null -eq $syncEntry.Value -or $syncEntry.Value.GetType().FullName -ne 'System.Windows.Controls.CheckBox') {
            continue
        }

        $checkboxName = [string]$syncEntry.Key
        if (-not $namePattern.IsMatch($checkboxName)) {
            continue
        }

        $listName = $null
        if ($index.ListOf.TryGetValue($checkboxName, [ref]$listName)) {
            if ($listName -eq 'selectedToggles') {
                continue
            }
        } elseif ($checkboxName.StartsWith('WPFToggle', $ordinal)) {
            continue
        } else {
            # Not in any config. Only a name from a selection family is still treated as one;
            # anything else is not a selection checkbox and keeps its state.
            $isSelectionFamily = $false
            foreach ($family in @('WPFInstall', 'WPFTweaks', 'WPFFeature', 'WPFAppx', 'WPFCrysis', 'WPFKaan')) {
                if ($checkboxName.StartsWith($family, $ordinal)) {
                    $isSelectionFamily = $true
                    break
                }
            }
            if (-not $isSelectionFamily) {
                continue
            }
        }

        $canonical = $null
        if (-not $index.KeyOf.TryGetValue($checkboxName, [ref]$canonical)) {
            $canonical = $checkboxName
        }
        $shouldBeChecked = $selectedSet.Contains($canonical)
        if ($syncEntry.Value.IsChecked -ne $shouldBeChecked) {
            $syncEntry.Value.IsChecked = $shouldBeChecked
        }
    }

    # Update Installs tab UI values. These are built with the Install tab, and this runs for
    # whichever tab is built first: offline starts on Tweaks, so they are not there yet.
    $syncRef = $sync
    $selectedAppsstackPanel = if ($syncRef -is [System.Collections.IDictionary]) { $syncRef['selectedAppsstackPanel'] } elseif ($null -ne $syncRef.PSObject.Properties['selectedAppsstackPanel']) { $syncRef.selectedAppsstackPanel } else { $null }
    $selectedAppsButton = if ($syncRef -is [System.Collections.IDictionary]) { $syncRef['WPFselectedAppsButton'] } elseif ($null -ne $syncRef.PSObject.Properties['WPFselectedAppsButton']) { $syncRef.WPFselectedAppsButton } else { $null }
    if ($selectedAppsstackPanel -and $selectedAppsButton) {
        $selectedApps = if ($syncRef -is [System.Collections.IDictionary]) { $syncRef['selectedApps'] } elseif ($null -ne $syncRef.PSObject.Properties['selectedApps']) { $syncRef.selectedApps } else { $null }
        $count = @($selectedApps).Count
        $selectedAppsButton.Content = "Seçili Uygulamalar: $count"
        # On every change, remove all entries inside the Popup Menu. This is done, so we can keep the alphabetical order even if elements are selected in a random way
        $selectedAppsstackPanel.Children.Clear()
        $sortedApps = [System.Collections.Generic.List[string]]::new()
        if ($selectedApps) {
            foreach ($appKey in $selectedApps) {
                if (-not [string]::IsNullOrWhiteSpace($appKey)) {
                    [void]$sortedApps.Add([string]$appKey)
                }
            }
        }
        $sortedApps.Sort([System.StringComparer]::OrdinalIgnoreCase)
        $configs = if ($syncRef -is [System.Collections.IDictionary]) { $syncRef['configs'] } elseif ($null -ne $syncRef.PSObject.Properties['configs']) { $syncRef.configs } else { $null }
        $appHash = if ($null -ne $configs -and ($configs -is [System.Collections.IDictionary])) { $configs['applicationsHashtable'] } elseif ($null -ne $configs -and $null -ne $configs.PSObject.Properties['applicationsHashtable']) { $configs.applicationsHashtable } else { $null }
        foreach ($appKey in $sortedApps) {
            $appEntry = if ($null -ne $appHash -and ($appHash -is [System.Collections.IDictionary])) { $appHash[$appKey] } elseif ($null -ne $appHash -and $null -ne $appHash.PSObject.Properties[$appKey]) { $appHash.$appKey } else { $null }
            $appName = if ($null -ne $appEntry -and $null -ne $appEntry.PSObject.Properties['Content'] -and -not [string]::IsNullOrWhiteSpace([string]$appEntry.Content)) { [string]$appEntry.Content } else { $appKey }
            Add-SelectedAppsMenuItem -name $appName -key $appKey
        }
    }

    if ($doToggles -and @($ToggleKeys).Count -gt 0) {
        # Switching a toggle on runs its Checked handler, which applies the tweak to the machine
        # at once, so DryRun leaves the switch off and only says what it would have done
        $syncDryRun = if ($syncRef -is [System.Collections.IDictionary]) {
            $syncRef['DryRun']
        } elseif ($null -ne $syncRef.PSObject.Properties['DryRun']) {
            $syncRef.DryRun
        } else {
            $null
        }
        $isDryRun = ($syncDryRun -eq $true)
        foreach ($toggleKey in @($ToggleKeys)) {
            if ([string]::IsNullOrWhiteSpace($toggleKey)) {
                continue
            }

            $listName = $null
            $isToggle = if ($index.ListOf.TryGetValue($toggleKey, [ref]$listName)) { $listName -eq 'selectedToggles' } else { $toggleKey.StartsWith('WPFToggle', $ordinal) }
            if (-not $isToggle) {
                continue
            }

            $canonical = $null
            if (-not $index.KeyOf.TryGetValue($toggleKey, [ref]$canonical)) {
                $canonical = $toggleKey
            }
            $toggle = if ($syncRef -is [System.Collections.IDictionary]) { $syncRef[$canonical] } elseif ($null -ne $syncRef.PSObject.Properties[$canonical]) { $syncRef.$canonical } else { $null }
            if ($null -ne $toggle -and $toggle.GetType().FullName -match 'CheckBox' -and $toggle.IsChecked -ne $true) {
                if ($isDryRun) {
                    Write-WinUtilLog -Component "Toggles" -Message "[DryRun] Anahtar acilacakti: $canonical"
                    continue
                }
                $toggle.IsChecked = $true
            }
        }
    }

    if ($syncRef -is [System.Collections.IDictionary]) {
        $hasSummaryFn = [bool](Get-Command -Name "Format-WinUtilSelectionSummary" -ErrorAction SilentlyContinue)
        $cfgMap = if ($syncRef.Contains('configs')) { $syncRef['configs'] } else { $null }
        $counterSpecs = @(
            @{ Ctrl = 'WPFTweaksSelectedCount';   List = 'selectedTweaks';   CfgKey = 'tweaks';  Unit = 'ayar' }
            @{ Ctrl = 'WPFAppxSelectedCount';     List = 'selectedAppx';     CfgKey = 'appx';    Unit = 'paket' }
            @{ Ctrl = 'WPFFeaturesSelectedCount'; List = 'selectedFeatures'; CfgKey = 'feature'; Unit = 'özellik' }
        )
        foreach ($spec in $counterSpecs) {
            $countCtrl = $syncRef[$spec.Ctrl]
            if ($null -eq $countCtrl -or $null -eq $countCtrl.PSObject.Properties['Text']) { continue }
            $keys = @($syncRef[$spec.List])
            if ($hasSummaryFn) {
                $cfgSrc = if ($null -ne $cfgMap -and $cfgMap -is [System.Collections.IDictionary]) { $cfgMap[$spec.CfgKey] } elseif ($null -ne $cfgMap -and $null -ne $cfgMap.PSObject.Properties[$spec.CfgKey]) { $cfgMap.PSObject.Properties[$spec.CfgKey].Value } else { $null }
                $summary = Format-WinUtilSelectionSummary -Keys $keys -ConfigSource $cfgSrc -UnitLabel $spec.Unit
                $countCtrl.Text = $summary.Text
                if ($null -ne $countCtrl.PSObject.Properties['ToolTip']) { $countCtrl.ToolTip = $summary.ToolTip }
            } else {
                $countCtrl.Text = "$($keys.Count) $($spec.Unit) seçili"
            }
        }
    }

    if (Get-Command Update-KaanCrysisSelectionCount -ErrorAction SilentlyContinue) {
        Update-KaanCrysisSelectionCount -TabName "KaanConfig"
        Update-KaanCrysisSelectionCount -TabName "KaanTweaks"
    }
}
