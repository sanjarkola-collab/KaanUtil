function Get-KaanDynamicPagefileSizeMB {
    <#
    .SYNOPSIS
        RAM ve bos disk alanina gore uygun statik sayfa dosyasi boyutunu (MB) hesaplar.
    .DESCRIPTION
        Iki sinir uygulanir: en az 2048 MB (cok kucuk RAM'de bile) ve bos diskin en fazla
        %20'si (diski doldurmamak icin). Oyunlarda bellek fragmentasyonunu ve dinamik
        yeniden boyutlandirma takilmalarini (micro-stutter) onlemek amaciyla baslangic
        ve azami boyut birbirine esitlenir.
    .PARAMETER RamGB
        Sistemin toplam fiziksel RAM miktari (GB).
    .PARAMETER FreeDiskMB
        Sistem surucusundeki bos disk alani (MB).
    .OUTPUTS
        [int] Megabayt cinsinden statik pagefile boyutu.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [int]$RamGB,
        [Parameter(Mandatory = $true)]
        [int]$FreeDiskMB
    )

    if ($RamGB -le 0) {
        $targetMB = 2048
    } else {
        $targetMB = [int]([math]::Round($RamGB * 1024 * 1.5))
    }

    $maxByDisk = [int]([math]::Floor($FreeDiskMB * 0.20))
    if ($maxByDisk -gt 0 -and $targetMB -gt $maxByDisk) { $targetMB = $maxByDisk }
    if ($targetMB -lt 2048) { $targetMB = 2048 }
    return $targetMB
}
