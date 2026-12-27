function Format-WinUtilSelectionSummary {
    <#
    .SYNOPSIS
        Builds concise live selection counter text and detailed hover tooltip for KaanUtil tabs.
    .DESCRIPTION
        Always begins the returned Text with "<count> <unit> seçili" so layout and tests stay
        predictable, appending reboot and high-risk badges when selected items carry those traits.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$Keys = @(),

        [AllowNull()]
        $ConfigSource = $null,

        [string]$UnitLabel = "öğe"
    )

    $items = @($Keys | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $count = $items.Count
    if ($count -eq 0) {
        return [pscustomobject]@{
            Count       = 0
            RebootCount = 0
            RiskyCount  = 0
            Text        = "0 $UnitLabel seçili"
            ToolTip     = "Henüz seçili $UnitLabel yok."
        }
    }

    $rebootCount = 0
    $safeCount = 0
    $moderateCount = 0
    $riskyCount = 0
    $titles = [System.Collections.Generic.List[string]]::new()

    foreach ($key in $items) {
        $entry = $null
        if ($null -ne $ConfigSource) {
            if ($ConfigSource -is [System.Collections.IDictionary]) {
                if ($ConfigSource.Contains($key)) { $entry = $ConfigSource[$key] }
            } else {
                $prop = $ConfigSource.PSObject.Properties[$key]
                if ($null -ne $prop) { $entry = $prop.Value }
            }
        }

        if ($null -eq $entry) {
            $titles.Add($key)
            continue
        }

        $title = $key
        $contentProp = $entry.PSObject.Properties["Content"]
        if ($null -eq $contentProp) { $contentProp = $entry.PSObject.Properties["content"] }
        if ($null -ne $contentProp -and -not [string]::IsNullOrWhiteSpace([string]$contentProp.Value)) {
            $title = ([string]$contentProp.Value).Trim()
        }
        $titles.Add($title)

        $needsReboot = $false
        $rebootProp = $entry.PSObject.Properties["RequiresReboot"]
        if ($null -ne $rebootProp -and $rebootProp.Value -eq $true) {
            $needsReboot = $true
        } else {
            $tagsProp = $entry.PSObject.Properties["Tags"]
            if ($null -ne $tagsProp -and $null -ne $tagsProp.Value) {
                foreach ($tagVal in @($tagsProp.Value)) {
                    if ([string]::Equals([string]$tagVal, "Reboot", [System.StringComparison]::OrdinalIgnoreCase)) {
                        $needsReboot = $true
                        break
                    }
                }
            }
        }
        if ($needsReboot) { $rebootCount++ }

        $rawRisk = ""
        $riskLevelProp = $entry.PSObject.Properties["RiskLevel"]
        $riskProp = $entry.PSObject.Properties["Risk"]
        if ($null -ne $riskLevelProp -and -not [string]::IsNullOrWhiteSpace([string]$riskLevelProp.Value)) {
            $rawRisk = ([string]$riskLevelProp.Value).Trim().ToLowerInvariant()
        } elseif ($null -ne $riskProp -and -not [string]::IsNullOrWhiteSpace([string]$riskProp.Value)) {
            $rawRisk = ([string]$riskProp.Value).Trim().ToLowerInvariant()
        }

        switch ($rawRisk) {
            { $_ -in @("risky", "advanced", "irreversible", "high") } { $riskyCount++ }
            { $_ -in @("moderate", "medium", "orta") }                { $moderateCount++ }
            { $_ -in @("safe", "low", "guvenli") }                     { $safeCount++ }
        }
    }

    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add("$count $UnitLabel seçili")
    if ($rebootCount -gt 0) { $parts.Add("$rebootCount yeniden başlatma") }
    if ($riskyCount -gt 0)  { $parts.Add("$riskyCount riskli") }

    $tipLines = [System.Collections.Generic.List[string]]::new()
    $tipLines.Add("Seçili: $count $UnitLabel")
    $riskSummary = [System.Collections.Generic.List[string]]::new()
    if ($safeCount -gt 0)     { $riskSummary.Add("Güvenli: $safeCount") }
    if ($moderateCount -gt 0) { $riskSummary.Add("Orta: $moderateCount") }
    if ($riskyCount -gt 0)    { $riskSummary.Add("Riskli: $riskyCount") }
    if ($riskSummary.Count -gt 0) {
        $tipLines.Add("Risk dağılımı: " + ($riskSummary -join " · "))
    }
    if ($rebootCount -gt 0) {
        $tipLines.Add("Yeniden başlatma gerektiren: $rebootCount")
    }
    $previewLimit = 8
    $shown = @($titles | Select-Object -First $previewLimit)
    if ($shown.Count -gt 0) {
        $tipLines.Add("")
        foreach ($itemTitle in $shown) {
            $tipLines.Add("• $itemTitle")
        }
        if ($titles.Count -gt $previewLimit) {
            $tipLines.Add("... (+$($titles.Count - $previewLimit) diğer)")
        }
    }

    return [pscustomobject]@{
        Count       = $count
        RebootCount = $rebootCount
        RiskyCount  = $riskyCount
        Text        = ($parts -join " · ")
        ToolTip     = ($tipLines -join "`n")
    }
}
