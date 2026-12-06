function Update-KaanNextDnsLinkedIp {
    <#
    .SYNOPSIS
        NextDNS profilinin bagli IP adresini (Linked IP) resmi API uzerinden gunceller.
    .DESCRIPTION
        https://link-ip.nextdns.io/<profileId>/<apiKey> uc noktasi cagrilir.
        API anahtari -ApiKey parametresinden veya KAANUTIL_NEXTDNS_API_KEY ortam degiskeninden okunur.
        Alternatif olarak tam baglanti adresi KAANUTIL_NEXTDNS_LINKED_IP_URL ile verilebilir.
        Kullanicinin guncel dis IP adresi profil ile eslestirilir.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()][string]$ProfileId = $env:KAANUTIL_NEXTDNS_PROFILE_ID,
        [string]$ApiKey = $env:KAANUTIL_NEXTDNS_API_KEY,
        [string]$LinkedIpUrl = $env:KAANUTIL_NEXTDNS_LINKED_IP_URL,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ([string]::IsNullOrWhiteSpace($LinkedIpUrl) -and [string]::IsNullOrWhiteSpace($ProfileId)) {
        Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS Profil ID tanimli degil. -ProfileId verin veya KAANUTIL_NEXTDNS_PROFILE_ID / KAANUTIL_NEXTDNS_LINKED_IP_URL ortam degiskenini ayarlayin."
        return $false
    }
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS $ProfileId icin bagli IP yenileme istegi gonderilecek."
        return $true
    }

    if ([string]::IsNullOrWhiteSpace($LinkedIpUrl) -and [string]::IsNullOrWhiteSpace($ApiKey)) {
        Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS bagli IP anahtari tanimli degil. -ApiKey verin veya KAANUTIL_NEXTDNS_API_KEY / KAANUTIL_NEXTDNS_LINKED_IP_URL ortam degiskenini ayarlayin (https://my.nextdns.io)."
        return $false
    }

    try {
        $cleanProfile = ([string]$ProfileId).Trim()
        Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "NextDNS bagli IP adresi yenileniyor (Profil: $cleanProfile)..."
        $linkUrl = if (-not [string]::IsNullOrWhiteSpace($LinkedIpUrl)) {
            $LinkedIpUrl.Trim()
        } else {
            "https://link-ip.nextdns.io/$cleanProfile/$($ApiKey.Trim())"
        }
        $response = Invoke-RestMethod -Uri $linkUrl -Method Get -TimeoutSec 10 -ErrorAction Stop
        Write-KaanUiLog -Level "SUCCESS" -Component "NextDNS" -Message "NextDNS bagli IP basariyla guncellendi: $response"
        return $true
    } catch {
        $safeErr = [string]$_.Exception.Message
        if (-not [string]::IsNullOrWhiteSpace($ApiKey)) { $safeErr = $safeErr.Replace($ApiKey.Trim(), '***') }
        if (-not [string]::IsNullOrWhiteSpace($LinkedIpUrl)) { $safeErr = $safeErr.Replace($LinkedIpUrl.Trim(), '***') }
        Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS bagli IP guncellenemedi: $safeErr"
        return $false
    }
}
