function Get-KaanCrysisConfigUndoKind {
    <#
    .SYNOPSIS
        Says how a CrysisConfig selection is undone, or $null when it cannot be.

    .DESCRIPTION
        Invoke-KaanCrysisConfigAction -Undo runs what this names, and Invoke-WPFCrysisApply
        -Undo leaves out every key it returns $null for, before any job starts. Entries that
        are themselves the undo of another (WPFDpiStop, WPFResetDnsDhcp, ...) and installs
        with no uninstall (Office, licenses) have none.

    .PARAMETER ActionKey
        The crysisconfig.json key.
    #>
    param([string]$ActionKey)

    switch ($ActionKey) {
        { $_ -in @("WPFAutoSelectDpi", "WPFDpiTurkTelekom", "WPFDpiTurkNet", "WPFDpiSuperonline", "WPFDpiVodafone", "WPFDpiMillenicom", "WPFDpiKablonet", "WPFDpiTurkiyeGenel", "WPFDpiTurkNetTtl4", "WPFDpiSuperonlineAlt4", "WPFDpiAggressive", "WPFDpiBlacklistOnly") } { return "StopDpi" }
        # Both public DoH and NextDNS entries save the DNS state first (-SaveState / -StrictNoLeak)
        { $_ -in @("WPFCrysisPublicDoH", "WPFCrysisQuad9DoH", "WPFCrysisAdGuardDoH", "WPFCrysisPublicDoHStrict", "WPFCrysisNextDnsDoH", "WPFCrysisNextDnsStrict", "WPFCrysisCloudflareDoH", "WPFInstallCloudflareDoH") } { return "RestoreDnsState" }
        "WPFCrysisNextDnsCli" { return "UninstallNextDnsCli" }
        # WPFCrysisPurgeNonNextDns: onceki kaydedilen DNS durumuna doner; yoksa DHCP'ye doner
        { $_ -in @("WPFCrysisPurgeNonNextDns") } { return "RestoreDnsStateOrDhcp" }
        "WPFDeployCanarySentry" { return "RemoveCanarySentry" }
        { $_ -in @("WPFCrysisKaanSysmon", "WPFCrysisSysmonModular") } { return "UninstallSysmon" }
        "WPFSetKaanWallpaper" { return "ResetWallpaper" }
        "WPFKaanVpnGuardToggle" { return "UnregisterVpnGuard" }
    }
    return $null
}
