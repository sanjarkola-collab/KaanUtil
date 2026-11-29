function Restore-KaanNicLatencyTuning {
    <#
    .SYNOPSIS
        NIC kesme moderasyonu ve paket önceliklendirme ayarlarını geri yükler.
    .DESCRIPTION
        Set-KaanNicLatencyTuning -Undo çağrısı yaparak kaydedilen önceki donanım değerlerini geri yazar.
    .PARAMETER DryRun
        Sisteme yazmadan yapılacak değişiklikleri simüle eder.
    .PARAMETER StatePath
        Geri alma durum dosyasının yolu.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun,
        [string]$StatePath = (Join-Path "$env:ProgramData\KaanToolbox\state" "nic-latency.json")
    )

    return (Set-KaanNicLatencyTuning -Undo -DryRun:$DryRun -StatePath:$StatePath)
}
