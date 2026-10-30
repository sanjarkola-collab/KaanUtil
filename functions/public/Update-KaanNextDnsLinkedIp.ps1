function Update-KaanNextDnsLinkedIp {
    <#
    .SYNOPSIS
        NextDNS profilinin bagli IP adresini (Linked IP) resmi API uzerinden gunceller.
    .DESCRIPTION
        https://link-ip.nextdns.io/<profileId>/<apiKey> uc noktasi cagrilir.
        Kullanicinin guncel dis IP adresi profil ile eslestirilir.
    #>
    [CmdletBinding()]
    param(
        [string]$ProfileId = "23eaec",
        [string]$ApiKey = "6f0f50566d8ae32ba95ceac695e874d4cb3ac07a",
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS $ProfileId icin bagli IP yenileme istegi gonderilecek."
        return $true
    }

    try {
        Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "NextDNS bagli IP adresi yenileniyor (Profil: $ProfileId)..."
        $linkUrl = "https://link-ip.nextdns.io/$ProfileId/$ApiKey"
        $response = Invoke-RestMethod -Uri $linkUrl -Method Get -TimeoutSec 10 -ErrorAction Stop
        Write-KaanUiLog -Level "SUCCESS" -Component "NextDNS" -Message "NextDNS bagli IP basariyla guncellendi: $response"
        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS bagli IP guncellenemedi: $($_.Exception.Message)"
        return $false
    }
}
