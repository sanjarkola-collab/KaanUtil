function Undo-KaanVpnGuard {
    <#
    .SYNOPSIS
        VPN Guard gorevini ve izleyici dosyalarini kaldirir (Unregister-KaanVpnGuard sarmalayicisi).
    .PARAMETER DryRun
        Sistem durumunu degistirmeden simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    return (Unregister-KaanVpnGuard -DryRun:$isDryRun)
}