function Resolve-KaanTweakId {
    <#
    .SYNOPSIS
        Resolves a CLI/TUI/preset tweak ID (short ID, legacy key or config key) to config entries.
    .DESCRIPTION
        Shared by Invoke-KaanTweak, Undo-KaanTweak and Show-KaanPresetsMenu, so every direction
        resolves an ID the same way. Short IDs (DisableTelemetry, ...) are CLI conveniences and
        live here; renamed, merged and split keys come from Get-KaanLegacyKeyMap, the table the
        GUI selection layer reads as well. Looks in tweaks, crysistweaks, crysisconfig, feature
        and appx, in that order.

        Every lookup is OrdinalIgnoreCase: the default @{} comparer follows the current culture,
        and on Turkish Windows 'I' and 'i' are different letters.
    .OUTPUTS
        Zero or more [pscustomobject] with Key, ConfigName, Entry, State and UndoState: one for a
        plain key, one per owner for a key that was split (WPFTweaksRemoveStoreBloat), and none
        when the ID or any of its owners is unknown.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$TweakId
    )

    if ([string]::IsNullOrWhiteSpace($TweakId)) { return }
    if ($null -eq $sync -or $null -eq $sync.configs) { return }
    $id = $TweakId.Trim()

    # Short IDs used by the TUI menus, ApplyAll/UndoAll, the CrysisDayi batch and older presets
    $shortIds = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($pair in @(
            @("DisableTelemetry", "WPFTweaksTelemetry"),
            @("DisableWin11Ads", "WPFTweaksConsumerFeatures"),
            @("DisableConsumerFeatures", "WPFTweaksConsumerFeatures"),
            @("DisableBingSearch", "WPFToggleBingSearch"),
            @("DisableWidgets", "WPFTweaksWidget"),
            @("ClassicContextMenu", "WPFTweaksClassicContextMenu"),
            @("ExplorerTweaks", "WPFTweaksDisableExplorerAutoDiscovery"),
            @("DisableDeliveryOptimization", "WPFTweaksDeliveryOptimization"),
            @("DisableNicPowerSaving", "WPFTweaksDisableNicPowerSaving"),
            @("DisableGameDvr", "WPFTweaksGameDVR"),
            @("EnableGameMode", "WPFToggleGameMode"),
            @("CleanTempFiles", "WPFTweaksDeleteTempFiles"),
            @("NextDnsDoH", "WPFCrysisNextDnsDoH"),
            @("NextDnsStrict", "WPFCrysisNextDnsStrict"),
            @("CloudflareDoH", "WPFCrysisPurgeNonNextDns"),
            @("InstallSysmon", "WPFCrysisSysmonModular"),
            @("Sysmon", "WPFCrysisSysmonModular"),
            @("CanaryDecoys", "WPFDeployCanarySentry"),
            @("GoodbyeDpi", "WPFAutoSelectDpi"),
            @("DevPortsPreserve", "WPFRunDevPortAudit"),
            @("DevPortsProtect", "WPFRunDevPortAudit"),
            @("TrimAudit", "WPFRunTrimAudit"),
            @("TrimOptimization", "WPFRunTrimAudit"),
            @("WmiAudit", "WPFRunPersistenceScan"),
            @("VbsHvciAudit", "WPFRunSecurityDashboard"),
            @("AiRecallDebloat", "WPFTweaksAiRecallDebloat"),
            @("AiDebloat", "WPFTweaksAiRecallDebloat"),
            @("DisableMpo", "WPFTweaksDisableMpo"),
            @("LsaProtection", "WPFTweaksLsaProtection"),
            @("AsrTier1", "WPFTweaksAsrTier1"),
            @("AsrTier2", "WPFTweaksAsrTier2"),
            @("ClearDefenderExclusions", "WPFTweaksClearDefenderExclusions"),
            @("EnableLowLatencyNic", "WPFTweaksEnableLowLatencyNic"),
            @("EnableMsiMode", "WPFTweaksEnableMsiMode"),
            @("MsiMode", "WPFTweaksEnableMsiMode"),
            @("DisableCpuParking", "WPFTweaksDisableCpuParking"),
            @("CpuParking", "WPFTweaksDisableCpuParking"),
            @("PowerThrottling", "WPFTweaksPowerThrottling"),
            @("DisablePowerThrottling", "WPFTweaksPowerThrottling"),
            @("OptimizeTimerBcd", "WPFTweaksOptimizeTimerBcd"),
            @("TimerBcd", "WPFTweaksOptimizeTimerBcd"),
            @("DisableRecall", "WPFTweaksRecallAiDisable"),
            @("WPFTweaksDisableRecall", "WPFTweaksRecallAiDisable")
        )) {
        $shortIds[$pair[0]] = $pair[1]
    }
    $shortTarget = $null
    if ($shortIds.TryGetValue($id, [ref]$shortTarget)) { $id = $shortTarget }

    # Each target is one owner that must exist; its candidates are spellings, first match wins.
    $targets = [System.Collections.Generic.List[object]]::new()
    $legacy = $null
    if ((Get-KaanLegacyKeyMap).TryGetValue($id, [ref]$legacy)) {
        foreach ($ownerKey in @($legacy.Keys)) {
            $targets.Add([pscustomobject]@{ Candidates = @([string]$ownerKey); State = $legacy.State; UndoState = $legacy.UndoState })
        }
    } else {
        $candidates = @($id)
        if (-not $id.StartsWith("WPF", [System.StringComparison]::OrdinalIgnoreCase)) {
            $candidates += "WPFTweaks$id"
            $candidates += "WPFTweak$id"
        }
        $targets.Add([pscustomobject]@{ Candidates = $candidates; State = $null; UndoState = $null })
    }

    $resolvedEntries = [System.Collections.Generic.List[object]]::new()
    foreach ($target in $targets) {
        $found = $null
        foreach ($configName in @("tweaks", "crysistweaks", "crysisconfig", "feature", "appx")) {
            $config = $sync.configs.$configName
            if ($null -eq $config) { continue }
            foreach ($key in $target.Candidates) {
                if ($key.StartsWith("_", [System.StringComparison]::Ordinal)) { continue }
                $entry = $null
                $entryKey = $null
                if ($config -is [System.Collections.IDictionary]) {
                    foreach ($candidate in @($config.Keys)) {
                        if ([string]::Equals([string]$candidate, $key, [System.StringComparison]::OrdinalIgnoreCase)) {
                            $entryKey = [string]$candidate
                            $entry = $config[$candidate]
                            break
                        }
                    }
                } else {
                    $property = $config.PSObject.Properties[$key]
                    if ($null -ne $property) {
                        $entryKey = $property.Name
                        $entry = $property.Value
                    }
                }
                if ($null -ne $entry) {
                    $found = [pscustomobject]@{
                        Key        = $entryKey
                        ConfigName = $configName
                        Entry      = $entry
                        State      = $target.State
                        UndoState  = $target.UndoState
                    }
                    break
                }
            }
            if ($null -ne $found) { break }
        }
        # One unknown owner means the ID does not resolve; running only part of it would
        # report a split entry as applied when it was not.
        if ($null -eq $found) { return }
        $resolvedEntries.Add($found)
    }

    return $resolvedEntries.ToArray()
}
