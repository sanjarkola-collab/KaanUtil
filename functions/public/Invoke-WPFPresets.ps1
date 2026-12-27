function Invoke-WPFPresets {
    <#

    .SYNOPSIS
        Sets the checkboxes in winutil to the given preset

    .DESCRIPTION
        config/preset.json is the only preset source. A preset may mix tweaks, CrysisTweaks,
        CrysisConfig, feature, AppX and app keys; each goes to its own selection list.

        Every key is checked before anything changes. A key this version does not know stops the
        preset with a message naming it, and the current selection is left as it was.

        The preset replaces the list of the family it was started from (the filter pattern) and
        every list it has entries for; other lists are kept. Toggles are never cleared: a toggle
        the preset names is switched on, which applies it the same way a click would; in DryRun
        it is only logged (see Reset-WPFCheckBoxes).

    .PARAMETER preset
        The preset name from preset.json, or the keys themselves when -imported is $true

    .PARAMETER imported
        If the preset is imported from a file, defaults to false

    .PARAMETER checkboxfilterpattern
        The Pattern to use when filtering through CheckBoxes, defaults to "**"

    #>

    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param (
        [Parameter(position=0)]
        [Array]$preset = $null,

        [Parameter(position=1)]
        [bool]$imported = $false,

        [Parameter(position=2)]
        [string]$checkboxfilterpattern = "**"
    )

    $messageTitle = "KaanUtil - Hazir Ayar"

    if ($imported -eq $true) {
        $presetLabel = "secim"
        $keysToSelect = @($preset | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
    } else {
        $presetLabel = ([string](@($preset) | Select-Object -First 1)).Trim()
        $keysToSelect = @()
        if ($presetLabel) {
            $presetProperty = if ($null -ne $sync.configs.preset) { $sync.configs.preset.PSObject.Properties[$presetLabel] } else { $null }
            if ($null -eq $presetProperty) {
                Show-WinUtilMessage -Message "'$presetLabel' adli hazir ayar preset.json icinde yok. Mevcut secim degistirilmedi." -Title $messageTitle -Button "OK" -Icon "Warning" | Out-Null
                throw "There is no preset called '$presetLabel'."
            }
            $presetLabel = $presetProperty.Name
            $keysToSelect = @($presetProperty.Value | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
        }
    }

    # Validate everything first, so a bad key names every problem at once and clears nothing
    $unknownKeys = [System.Collections.Generic.List[string]]::new()
    $touchedLists = [System.Collections.Generic.List[string]]::new()
    $toggleKeys = [System.Collections.Generic.List[string]]::new()
    foreach ($key in $keysToSelect) {
        $resolved = Resolve-WinUtilSelectionKey -Key $key
        if (-not $resolved.List) {
            $unknownKeys.Add($key)
        } elseif ($resolved.List -eq 'selectedToggles') {
            $toggleKeys.Add($resolved.Key)
        } elseif (-not $touchedLists.Contains($resolved.List)) {
            $touchedLists.Add($resolved.List)
        }
    }

    if ($unknownKeys.Count -gt 0) {
        $shownKeys = @($unknownKeys | Select-Object -First 10) -join ", "
        if ($unknownKeys.Count -gt 10) {
            $shownKeys += " ... (+$($unknownKeys.Count - 10))"
        }
        $subject = if ($imported -eq $true) { "Secim" } else { "'$presetLabel' hazir ayari" }
        Show-WinUtilMessage -Message "$subject bu surumde olmayan $($unknownKeys.Count) oge iceriyor:`n`n$shownKeys`n`nHicbir secim degistirilmedi." -Title $messageTitle -Button "OK" -Icon "Warning" | Out-Null
        throw "Preset '$presetLabel' names entries this version does not have: $($unknownKeys -join ', ')."
    }

    # Applying a preset replaces the family it was started from rather than merging with it
    $familyList = switch ($checkboxfilterpattern) {
        "WPFTweak*" { 'selectedTweaks' }
        "WPFTweaks*" { 'selectedTweaks' }
        "WPFInstall*" { 'selectedApps' }
        "WPFAppx*" { 'selectedAppx' }
        "WPFFeature*" { 'selectedFeatures' }
        default { $null }
    }

    $replaceLists = [System.Collections.Generic.List[string]]::new()
    if ($familyList) { $replaceLists.Add($familyList) }
    foreach ($listName in $touchedLists) {
        if (-not $replaceLists.Contains($listName)) { $replaceLists.Add($listName) }
    }

    Update-WinUtilSelections -flatJson $keysToSelect -ReplaceLists $replaceLists.ToArray()

    # The filter keeps the reset fast, but it only covers the family's own boxes. A preset that
    # also names CrysisTweaks or CrysisConfig entries has to reach those boxes too.
    $resetPattern = $checkboxfilterpattern
    foreach ($listName in $touchedLists) {
        if ($listName -ne $familyList) {
            $resetPattern = "**"
        }
    }

    Write-WinUtilLog -Component "Presets" -Message "'$presetLabel': $(@($keysToSelect).Count) oge secildi ($($replaceLists -join ', '))."

    Reset-WPFCheckBoxes -doToggles ($toggleKeys.Count -gt 0) -checkboxfilterpattern $resetPattern -ToggleKeys $toggleKeys.ToArray()
}
