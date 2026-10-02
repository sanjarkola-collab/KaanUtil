function Undo-KaanGamingLatency {
    <#
    .SYNOPSIS
        E-Spor sifir-gecikme (Zero-Ping), MMCSS, TCP ve NIC ayarlarini varsayilana dondurur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    return (Set-KaanGamingLatency -Undo -DryRun:$isDryRun)
}