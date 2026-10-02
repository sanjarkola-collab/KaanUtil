function Undo-KaanRansomwareShield {
    <#
    .SYNOPSIS
        Fidye kalkani tercihlerini kalkan uygulanmadan onceki degerlerine dondurur.
    .DESCRIPTION
        Invoke-KaanRansomwareShield -Undo islemini cagiran genel arayuz fonksiyonudur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak islemleri simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Invoke-KaanRansomwareShield -Undo -DryRun:$isDryRun
}
