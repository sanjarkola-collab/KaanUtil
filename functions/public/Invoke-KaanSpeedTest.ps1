function Invoke-KaanSpeedTest {
    <#
    .SYNOPSIS
        Measures network ping, jitter, and download speed via Cloudflare CDN.
    #>
    [CmdletBinding()]
    param(
        [int]$DownloadBytes = 5000000
    )

    Write-KaanUiLog -Level "INFO" -Component "SpeedTest" -Message "Ag hizi ve ping testi baslatiliyor..."
    return Measure-KaanNetworkQuality -DownloadBytes $DownloadBytes
}