function Get-KaanLegacyKeyMap {
    <#
    .SYNOPSIS
        Returns the one table of selection keys that were renamed, merged or split.
    .DESCRIPTION
        Every engine that resolves a key reads this table, so a key from an older preset, an
        exported selection, a -Config file or another function resolves the same way in
        Invoke-KaanTweak / Undo-KaanTweak (through Resolve-KaanTweakId), in
        Invoke-KaanCrysisConfigAction and in the GUI selection layer.

        Each value is a [pscustomobject] with:
          Keys      - the current key or keys that own the setting now ([string[]], run order).
                      More than one key means the old entry was split between owners.
          State     - only for a key merged into a tweaks.json combobox: the state the old key
                      selected. A checkbox selection cannot set a combobox, so a selection
                      layer skips these with a warning; Invoke-KaanTweak applies the state.
          UndoState - the combobox state that undo selects (set together with State).

        pester/kaan-config.Tests.ps1 checks that no legacy key is a live config key, that every
        target is one, and that every State and UndoState is an item of its combobox.

        Lookups are OrdinalIgnoreCase: the culture comparer of @{} treats 'I' and 'i' as
        different letters on Turkish Windows.
    .OUTPUTS
        [System.Collections.Generic.Dictionary[string, object]]
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.Dictionary[string, object]])]
    param()

    $map = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $add = {
        param([string]$LegacyKey, [string[]]$Keys, [string]$State, [string]$UndoState)
        $map[$LegacyKey] = [pscustomobject]@{
            Keys      = [string[]]$Keys
            State     = if ([string]::IsNullOrEmpty($State)) { $null } else { $State }
            UndoState = if ([string]::IsNullOrEmpty($UndoState)) { $null } else { $UndoState }
        }
    }

    # crysisconfig keys that started with WPFInstall and were read as apps (C7)
    & $add "WPFInstallNextDnsDoH" @("WPFCrysisNextDnsDoH")
    & $add "WPFInstallNextDnsStrict" @("WPFCrysisNextDnsStrict")
    & $add "WPFInstallCloudflareDoH" @("WPFCrysisPublicDoH")
    & $add "WPFCrysisCloudflareDoH" @("WPFCrysisPublicDoH")
    & $add "WPFInstallOfficeProPlus" @("WPFCrysisOfficeProPlus")
    & $add "WPFInstallKaanSysmon" @("WPFCrysisKaanSysmon")
    & $add "WPFInstallSysmonModular" @("WPFCrysisSysmonModular")

    # Entries merged into the entry that owns the same setting
    & $add "WPFTweaksKillTelemetry" @("WPFTweaksTelemetry")
    & $add "WPFTweaksDisableConsumerFeatures" @("WPFTweaksConsumerFeatures")
    & $add "WPFTweaksEnableGameMode" @("WPFToggleGameMode")
    & $add "WPFTweaksInstallSysmon" @("WPFCrysisSysmonModular")
    & $add "WPFTweaksCanaryDecoys" @("WPFDeployCanarySentry")
    & $add "WPFTweaksRightClickMenu" @("WPFTweaksClassicContextMenu")
    & $add "WPFTweaksDisableLockscreen" @("WPFToggleDisableLockscreen")
    & $add "WPFTweaksDisablePowerThrottling" @("WPFTweaksPowerThrottling")
    & $add "WPFTweaksDisableRecallPolicy" @("WPFTweaksRecallAiDisable")

    # AppX removal belongs to appx.json; the old debloat entry removed these five packages
    & $add "WPFTweaksRemoveStoreBloat" @(
        "WPFAppxMicrosoft_BingNews",
        "WPFAppxMicrosoft_BingWeather",
        "WPFAppxMicrosoft_MicrosoftSolitaireCollection",
        "WPFAppxMicrosoft_GetHelp",
        "WPFAppxMicrosoft_Getstarted"
    )

    # Entries merged into a tweaks.json combobox
    & $add "WPFTweaksDisableMpo" @("WPFMultiplaneOverlay") "Disabled (Compatibility)" "Enabled"
    & $add "WPFTweaksIPv46" @("WPFTweaksIPv6Mode") "IPv4 Oncelikli" "Varsayilan"
    & $add "WPFTweaksDisableIPv6" @("WPFTweaksIPv6Mode") "IPv6 Kapali" "Varsayilan"
    & $add "WPFTweaksTeredo" @("WPFTweaksIPv6Mode") "Tuneller Kapali" "Varsayilan"
    & $add "WPFToggleTaskbarSearch" @("WPFTaskbarSearchMode") "Yalnizca Simge" "Gizli"
    & $add "WPFTweaksRemoveHomeAndGallery" @("WPFToggleHideExplorerHome", "WPFToggleHideExplorerGallery", "WPFTweaksExplorerLaunchToThisPC")
    & $add "WPFTweaksDisableBitLocker" @("WPFTweaksPreventBitLockerAutoEncryption")
    & $add "WPFTweaksRemoveEdge" @("WPFTweaksEdgeDebloat")
    & $add "WPFTweaksDisableStoreSearch" @("WPFTweaksOfgbAds")

    # Handler-only keys that other functions (Smart Optimizer, older presets) still name
    & $add "WPFTweaksNextDnsDoH" @("WPFCrysisNextDnsDoH")
    & $add "WPFTweaksNextDnsStrict" @("WPFCrysisNextDnsStrict")
    & $add "WPFTweaksGoodbyeDpi" @("WPFAutoSelectDpi")
    & $add "WPFTweaksDevPortsPreserve" @("WPFRunDevPortAudit")
    & $add "WPFTweaksDevPortsProtect" @("WPFRunDevPortAudit")
    & $add "WPFTweaksTrimAudit" @("WPFRunTrimAudit")
    & $add "WPFTweaksTrimOptimization" @("WPFRunTrimAudit")
    & $add "WPFTweaksWmiAudit" @("WPFRunPersistenceScan")
    & $add "WPFTweaksVbsHvciAudit" @("WPFRunSecurityDashboard")
    # The Secure Boot / TPM / VBS / HVCI audit was a subset of the security dashboard
    & $add "WPFRunVbsAudit" @("WPFRunSecurityDashboard")
    # Invoke-KaanAiDebloat covered Recall, Click to Do, Copilot, the Paint/Notepad/Edge AI
    # features and the OFGB set; each now has its own entry.
    & $add "WPFTweaksAiRecallDebloat" @(
        "WPFTweaksRecallAiDisable",
        "WPFTweaksClickToDo",
        "WPFTweaksCopilotRemove",
        "WPFTweaksAppAiFeatures",
        "WPFTweaksOfgbAds"
    )
    & $add "WPFTweaksDisableRecall" @("WPFTweaksRecallAiDisable")

    # Consolidated / retired Ag & Guvenlik cards
    & $add "WPFDpiVodafone" @("WPFDpiTurkiyeGenel")
    & $add "WPFDpiKablonet" @("WPFDpiTurkiyeGenel")
    & $add "WPFDpiMillenicom" @("WPFDpiTurkTelekom")
    & $add "WPFDpiTurkNetTtl4" @("WPFDpiTurkNet")
    & $add "WPFDpiSuperonlineAlt4" @("WPFDpiSuperonline")
    & $add "WPFCrysisNextDnsLinkIp" @("WPFCrysisNextDnsDoH")
    & $add "WPFRunCensorshipScan" @("WPFRunCensorshipLayerScan")
    & $add "WPFRunBrowserShield" @("WPFRunStealerSentryV2")
    & $add "WPFCreateRestorePoint" @("WPFTweaksRestorePoint")

    return , $map
}
