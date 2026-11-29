function Get-WinUtilTweaksStateReport {
    <#
    .SYNOPSIS
        Groups every config/tweaks.json entry's live applied state by category, reusing the same
        detection Invoke-WPFGetInstalled uses to check the "Get Installed Tweaks" checkboxes.
    #>

    # tweaks.json names its categories in Turkish; the English upstream names stay so an older or
    # imported config still lands in the same report fields. A category missing here drops all of
    # its tweaks from the report, so every name the config uses must be listed.
    $categoryFieldNames = [ordered]@{
        "Temel Ince Ayarlar"                  = "essentialTweaks"
        "Temel İnce Ayarlar"                  = "essentialTweaks"
        "Essential Tweaks"                    = "essentialTweaks"
        "Kisisellestirme Tercihleri"          = "customizePreferences"
        "Kişiselleştirme Tercihleri"          = "customizePreferences"
        "Customize Preferences"               = "customizePreferences"
        "z__Gelişmiş Ayarlar - DİKKAT"        = "advancedTweaks"
        "z__Advanced Tweaks - CAUTION"        = "advancedTweaks"
        "Gelişmiş İnce Ayarlar"               = "advancedTweaks"
        "Gelismis Ince Ayarlar"               = "advancedTweaks"
        "Performans Planları - DİZÜSTÜ İÇİN DEĞİL" = "performancePlans"
        "Performance Plans - NOT FOR LAPTOPS" = "performancePlans"
    }

    $grouped = [ordered]@{}
    foreach ($fieldName in @($categoryFieldNames.Values | Select-Object -Unique)) {
        $grouped[$fieldName] = [ordered]@{}
    }
    $notEvaluable = [System.Collections.Generic.List[string]]::new()
    $collectionStatus = "collected"

    try {
        $appliedTweaks = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]@(Invoke-WinUtilCurrentSystem -CheckBox "tweaks" `
                -BypassToggleStatusCache -StopOnReadError)
        )

        foreach ($property in $sync.configs.tweaks.PSObject.Properties) {
            $tweakKey = $property.Name
            $entry = $property.Value
            $fieldName = $categoryFieldNames[[string]$entry.category]

            # Buttons embedded in the tweaks panel (e.g. the OOSU/Ultimate Performance launchers)
            # are actions, not stateful tweaks, so they're outside this report's scope entirely.
            if (-not $fieldName -or $entry.Type -eq "Button") {
                continue
            }

            # Combobox tweaks and script-only tweaks with no registry/service schema have no
            # detectable current state. List them so the report doesn't silently drop them.
            if ($entry.Type -eq "Combobox" -or (-not $entry.registry -and -not $entry.service)) {
                $notEvaluable.Add($tweakKey)
                continue
            }

            $grouped[$fieldName][$tweakKey] = $appliedTweaks.Contains($tweakKey)
        }
    } catch {
        Write-WinUtilLog -Component "EnvironmentReport" -Level "WARN" -Message "Failed to collect tweaks/toggle state: $($_.Exception.Message)"
        $collectionStatus = "unavailable"
    }

    # Empty groups from a failed collection would otherwise be indistinguishable in the JSON from a
    # successful scan that found nothing notable, so record whether collection actually ran.
    $result = [ordered]@{ collectionStatus = $collectionStatus }
    foreach ($fieldName in $grouped.Keys) {
        $result[$fieldName] = [pscustomobject]$grouped[$fieldName]
    }
    $result.notEvaluable = @($notEvaluable)

    return [pscustomobject]$result
}
