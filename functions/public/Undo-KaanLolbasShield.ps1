function Undo-KaanLolbasShield {
    <#
    .SYNOPSIS
        LOLBAS ve Windows Script Host ayarlarini varsayilana dondurur.
    .DESCRIPTION
        Invoke-KaanLolbasShield -Undo islemini cagiran genel arayuz fonksiyonudur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak islemleri simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Invoke-KaanLolbasShield -Undo -DryRun:$isDryRun
}
