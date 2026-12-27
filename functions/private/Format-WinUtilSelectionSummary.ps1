function Format-WinUtilSelectionSummary {
    <#
    .SYNOPSIS
        Builds concise live selection counter text and detailed hover tooltip for KaanUtil tabs.
    .DESCRIPTION
        Always begins the returned Text with "<count> <unit> seçili" so layout and tests stay
        predictable, appending reboot and high-risk badges when selected items carry those traits.
        Safely supports both PSCustomObject and IDictionary config sources/entries under StrictMode.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$Keys = @(),

        [AllowNull()]
        $ConfigSource = $null,

        [AllowNull()]
        [string]$UnitLabel = "öğe"
    )

    $unit = if ([string]::IsNullOrWhiteSpace($UnitLabel)) { "öğe" } else { $UnitLabel.Trim() }

    $getObjectValue = {
        param($Target, [string[]]$CandidateNames)
        if ($null -eq $Target) { return $null }
        if ($Target -is [System.Collections.IDictionary]) {
            foreach ($name in $CandidateNames) {
                if ($Target.Contains($name)) { return $Target[$name] }
            }
            foreach ($dictKey in $Target.Keys) {
                foreach ($name in $CandidateNames) {
                    if ([string]::Equals([string]$dictKey, $name, [System.StringComparison]::OrdinalIgnoreCase)) {
                        return $Target[$dictKey]
                    }
                }
            }
            return $null
        }
        foreach ($name in $CandidateNames) {
            $prop = $Target.PSObject.Properties[$name]
            if ($null -ne $prop) { return $prop.Value }
        }
        return $null
    }

    $items = @($Keys | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    $count = $items.Count
    if ($count -eq 0) {
        return [pscustomobject]@{
            Count         = 0
            SafeCount     = 0
            ModerateCount = 0
            RebootCount   = 0
            RiskyCount    = 0
            Text          = "0 $unit seçili"
            ToolTip       = "Henüz seçili $unit yok."
        }
    }

    $rebootCount = 0
    $safeCount = 0
    $moderateCount = 0
    $riskyCount = 0
    $titles = [System.Collections.Generic.List[string]]::new()

    foreach ($key in $items) {
        $entry = & $getObjectValue $ConfigSource @($key)
        if ($null -eq $entry) {
            $titles.Add($key)
            continue
        }

        $title = $key
        $rawContent = & $getObjectValue $entry @("Content", "content")
        if ($null -ne $rawContent -and -not [string]::IsNullOrWhiteSpace([string]$rawContent)) {
            $title = ([string]$rawContent).Trim()
        }
        $titles.Add($title)

        $needsReboot = $false
        $rawReboot = & $getObjectValue $entry @("RequiresReboot", "requiresReboot")
        if ($null -ne $rawReboot -and $rawReboot -eq $true) {
            $needsReboot = $true
        } else {
            $rawTags = & $getObjectValue $entry @("Tags", "tags")
            if ($null -ne $rawTags) {
                foreach ($tagVal in @($rawTags)) {
                    if ([string]::Equals([string]$tagVal, "Reboot", [System.StringComparison]::OrdinalIgnoreCase)) {
                        $needsReboot = $true
                        break
                    }
                }
            }
        }
        if ($needsReboot) { $rebootCount++ }

        $rawRisk = ""
        $riskVal = & $getObjectValue $entry @("RiskLevel", "riskLevel", "Risk", "risk")
        if ($null -ne $riskVal -and -not [string]::IsNullOrWhiteSpace([string]$riskVal)) {
            $rawRisk = ([string]$riskVal).Trim().Replace([char]0x0130, 'i').ToLowerInvariant()
        }

        switch ($rawRisk) {
            { $_ -in @("risky", "advanced", "irreversible", "high", "critical", "danger", "riskli", "yuksek", "yüksek") } { $riskyCount++ }
            { $_ -in @("caution", "moderate", "medium", "dikkat", "orta") }                                                 { $moderateCount++ }
            { $_ -in @("safe", "low", "guvenli", "güvenli", "dusuk", "düşük") }                                             { $safeCount++ }
        }
    }

    $parts = [System.Collections.Generic.List[string]]::new()
    $parts.Add("$count $unit seçili")
    if ($rebootCount -gt 0) { $parts.Add("$rebootCount yeniden başlatma") }
    if ($riskyCount -gt 0)  { $parts.Add("$riskyCount riskli") }

    $tipLines = [System.Collections.Generic.List[string]]::new()
    $tipLines.Add("Seçili: $count $unit")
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
        Count         = $count
        SafeCount     = $safeCount
        ModerateCount = $moderateCount
        RebootCount   = $rebootCount
        RiskyCount    = $riskyCount
        Text          = ($parts -join " · ")
        ToolTip       = ($tipLines -join "`n")
    }
}
