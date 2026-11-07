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
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state
ic-offload.json"
    )

    return (Invoke-KaanNicLatencyOffload -Undo -DryRun:$DryRun -StatePath:$StatePath)
}
