function Restore-KaanNicLatencyOffload {
    <#
    .SYNOPSIS
        Invoke-KaanNicLatencyOffload ile uygulanan gelişmiş ağ parametrelerini geri yükler.
    .DESCRIPTION
        Durum dosyasındaki (*InterruptModeration, *RSS, *UDPChecksumOffload, *FlowControl) orijinal
        değerleri fiziksel ağ kartlarına geri yazar.
    .PARAMETER DryRun
        Sistem durumunu değiştirmeden simülasyon yapar.
    .PARAMETER StatePath
        Geri alma durum dosyasının yolu.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun,
        [string]$StatePath = (Join-Path "$env:ProgramData\KaanToolbox\state" "nic-offload.json")
    )

    return (Invoke-KaanNicLatencyOffload -Undo -DryRun:$DryRun -StatePath:$StatePath)
}
