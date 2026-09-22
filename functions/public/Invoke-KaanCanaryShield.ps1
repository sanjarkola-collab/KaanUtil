function Invoke-KaanCanaryShield {
    <#
    .SYNOPSIS
        InfoStealer tespiti icin tuzak (honeypot) dosyalari yerlestirir.
    .DESCRIPTION
        Hassas kullanici dizinlerine (Desktop, Documents, AppData) tuzak dosyalari yerlestirir.

        KAPSAM SINIRI: kodda SACL (denetim erisim kurali) YAZILMAZ - Set-Acl/AuditRule cagrisi yoktur. Yalnizca tuzak dosyalari olusturulur; erisim denetimi icin Windows nesne denetim ilkesi ayrica yapilandirilmalidir.
    #>
    [CmdletBinding()]
    param(
        [switch]$AuditOnly,
        [switch]$DryRun
    )

    Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "Canary tuzak dosyalari yapilandiriliyor..."

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component "CanaryShield" -Message "[WHATIF] Canary tuzaklari konumlandirilacakti."
        return $true
    }

    try {
        $result = Install-KaanCanaryDecoys -DryRun:$false
        # "OK" gecerli bir seviye DEGIL (ValidateSet: INFO/SUCCESS/WARN/ERROR/DEBUG).
        # Write-KaanUiLog parametre dogrulamasi istisna firlatiyor, bu da disaridaki
        # catch'e dusup tuzaklar BASARIYLA kurulmus olsa bile fonksiyonun $false
        # donmesine yol aciyordu.
        Write-KaanUiLog -Level "SUCCESS" -Component "CanaryShield" -Message "Canary tuzak dosyalari yerlestirildi. NOT: erisim izleme UYGULANMAMISTIR; olay gunlugu kaydi icin Windows nesne denetimi ayrica acilmalidir."
        return $result
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "CanaryShield" -Message "Canary kalkanı kurulamadi: $($_.Exception.Message)"
        return $false
    }
}
