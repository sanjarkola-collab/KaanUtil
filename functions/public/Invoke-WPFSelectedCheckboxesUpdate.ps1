function Invoke-WPFSelectedCheckboxesUpdate ($type, $checkboxName) {
    $normalizedKey = $checkboxName
    $listName = switch -Regex ($checkboxName) {
        '^WPFInstall' { 'selectedApps' }
        '^WPFToggle'  { 'selectedToggles' }
        '^WPFFeature' { 'selectedFeatures' }
        '^WPFAppx'    { 'selectedAppx' }
        default {
            if ($sync.configs.crysistweaks -and $sync.configs.crysistweaks.$checkboxName) {
                'selectedCrysisTweaks'
            } elseif ($sync.configs.crysisconfig -and $sync.configs.crysisconfig.$checkboxName) {
                'selectedCrysisConfigs'
            } elseif ($checkboxName -match '^WPFTweaks') {
                'selectedTweaks'
            } elseif ($sync.configs.applicationsHashtable -and ($sync.configs.applicationsHashtable.ContainsKey($checkboxName) -or $sync.configs.applicationsHashtable.ContainsKey("WPFInstall$checkboxName"))) {
                $normalizedKey = if ($checkboxName -match '^WPFInstall') { $checkboxName } else { "WPFInstall$checkboxName" }
                'selectedApps'
            }
        }
    }

    if (-not $listName -or -not $sync.ContainsKey($listName) -or $null -eq $sync.$listName) {
        return
    }

    $selectionChanged = $false
    if ($type -eq "Add") {
        if (-not $sync.$listName.Contains($normalizedKey)) {
            $sync.$listName.Add($normalizedKey)
            $selectionChanged = $true
        }
    } else {
        $selectionChanged = $sync.$listName.Remove($normalizedKey) -or $sync.$listName.Remove($checkboxName)
    }

    if ($listName -eq "selectedApps" -and $selectionChanged) {
        $sync.WPFselectedAppsButton.Content = "Selected Apps: $($sync.selectedApps.Count)"
        $sync.selectedAppsstackPanel.Children.Clear()
        $sync.selectedApps | Sort-Object | ForEach-Object {
            $appEntry = if ($sync.configs.applicationsHashtable.ContainsKey($_)) { $sync.configs.applicationsHashtable[$_] } else { $sync.configs.applicationsHashtable[($_ -replace '^WPFInstall', '')] }
            if ($appEntry) {
                Add-SelectedAppsMenuItem -name $appEntry.Content -key $_
            }
        }
    }
}
