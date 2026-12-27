function Invoke-WPFSelectedCheckboxesUpdate ($type, $checkboxName) {
    # Config membership decides the list, not the name's prefix: the crysisconfig boxes named
    # WPFInstall* belong to selectedCrysisConfigs, and a Type Toggle entry to selectedToggles.
    # Anything that is not a selection (metadata such as _meta, buttons) is ignored.
    $resolved = Resolve-WinUtilSelectionKey -Key $checkboxName
    $listName = $resolved.List
    $normalizedKey = $resolved.Key

    if (-not $listName -or -not $sync.ContainsKey($listName) -or $null -eq $sync[$listName]) {
        return
    }

    $list = $sync[$listName]
    $selectionChanged = $false
    if ($type -eq "Add") {
        if (-not $list.Contains($normalizedKey)) {
            $list.Add($normalizedKey)
            $selectionChanged = $true
        }
    } else {
        # Remove every spelling of the entry, including one added before keys were canonical
        $keyOf = (Get-WinUtilSelectionIndex).KeyOf
        for ($i = $list.Count - 1; $i -ge 0; $i--) {
            $entry = [string]$list[$i]
            $entryKey = $null
            if (-not $keyOf.TryGetValue($entry, [ref]$entryKey)) {
                $entryKey = $entry
            }
            if ([string]::Equals($entryKey, $normalizedKey, [System.StringComparison]::OrdinalIgnoreCase)) {
                $list.RemoveAt($i)
                $selectionChanged = $true
            }
        }
    }

    # The counter and the popup are built with the Install tab and do not exist before it
    if ($listName -eq "selectedApps" -and $selectionChanged -and $sync.WPFselectedAppsButton -and $sync.selectedAppsstackPanel) {
        $sync.WPFselectedAppsButton.Content = "Seçili Uygulamalar: $($sync.selectedApps.Count)"
        $sync.selectedAppsstackPanel.Children.Clear()
        $sync.selectedApps | Sort-Object | ForEach-Object {
            $appEntry = if ($sync.configs.applicationsHashtable.ContainsKey($_)) { $sync.configs.applicationsHashtable[$_] } else { $sync.configs.applicationsHashtable[($_ -replace '^WPFInstall', '')] }
            if ($appEntry) {
                Add-SelectedAppsMenuItem -name $appEntry.Content -key $_
            }
        }
    } elseif ($listName -eq "selectedTweaks" -and $sync.ContainsKey("WPFTweaksSelectedCount") -and $null -ne $sync["WPFTweaksSelectedCount"]) {
        $sync["WPFTweaksSelectedCount"].Text = "$($sync.selectedTweaks.Count) ayar seçili"
    } elseif ($listName -eq "selectedAppx" -and $sync.ContainsKey("WPFAppxSelectedCount") -and $null -ne $sync["WPFAppxSelectedCount"]) {
        $sync["WPFAppxSelectedCount"].Text = "$($sync.selectedAppx.Count) paket seçili"
    } elseif ($listName -eq "selectedFeatures" -and $sync.ContainsKey("WPFFeaturesSelectedCount") -and $null -ne $sync["WPFFeaturesSelectedCount"]) {
        $sync["WPFFeaturesSelectedCount"].Text = "$($sync.selectedFeatures.Count) özellik seçili"
    }
}
