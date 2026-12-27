function Invoke-KaanLolbasShield {
    <#
    .SYNOPSIS
        LOLBAS (Living Off The Land) ikililerinin ve Windows Script Host (WSH) dosyalarinin zararlilarca somurulmesini engeller.
    .DESCRIPTION
        UYGULANAN TEK SEY: Windows Script Host (.vbs / .js) calistirmasi HKLM,
        SysWOW64 ve HKCU kovanlarinda kapatilir (phishing eklerindeki
        VBScript/JScript dropper'larina karsi).

        UYGULANMAYAN - ACIKCA BELIRTILIR (docs/PLACEBO.md "sifir plasebo" kurali):
        Bu fonksiyonun eski .DESCRIPTION'i ayrica "MSHTA ve uzaktan HTA
        calistirma izinlerini kisitlar" ve "Certutil uzaktan dosya indirme
        kancalarini denetler" diyordu. KOD BUNLARIN HICBIRINI YAPMIYOR; yalnizca
        asagidaki uc WSH degerini yaziyor. Bir guvenlik fonksiyonunun vermedigi
        korumayi bildirmesi, korumasiz kullaniciyi korundugunu sanmaya iter -
        bu yuzden vaat kaldirildi, uydurma bir uygulama EKLENMEDI.

        MSHTA/certutil kisitlamasi gercekten isteniyorsa dogru yer ASR
        kurallaridir (Invoke-KaanEndpointHardening); burada yarim bir kayit
        defteri numarasi eklemek plasebo olurdu.

        ETKI UYARISI: WSH sistem genelinde kapatilir. Bazi mesru kurulum
        paketleri, MSI ozel eylemleri ve kurumsal oturum acma betikleri .vbs/.js
        kullanir ve bunlar CALISMAZ hale gelir. Geri alma: Undo-KaanLolbasShield
        (yazilan uc degeri de kaldirir - simetrik).
    .PARAMETER Undo
        LOLBAS ve Windows Script Host ayarlarini varsayilana dondurur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        return (Undo-KaanLolbasShield -DryRun:$isDryRun)
    }

    Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "LOLBAS ve Script Exploit Kalkani uygulaniyor (DryRun=$isDryRun)..."

    $tweaks = @(
        @{
            Path  = "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings"
            Name  = "Enabled"
            Type  = "DWord"
            Value = 0
        },
        @{
            Path  = "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Script Host\Settings"
            Name  = "Enabled"
            Type  = "DWord"
            Value = 0
        },
        @{
            Path  = "HKCU:\Software\Microsoft\Windows Script Host\Settings"
            Name  = "Enabled"
            Type  = "DWord"
            Value = 0
        }
    )

    # Bir GUVENLIK kalkaninin sessizce yarim uygulanmasi, hic uygulanmamasindan
    # daha tehlikelidir: kullanici korundugunu sanir. Tum yazmalar Set-KaanPolicyBundle
    # uzerinden onceki durum yedeklenerek yapilir.
    $result = Set-KaanPolicyBundle -BundleName "LolbasShield" -Values $tweaks -Component "LolbasShield" -DryRun:$isDryRun
    if ($isDryRun) { return $true }

    if ($result -is [bool] -and -not $result) {
        Write-KaanUiLog -Level "ERROR" -Component "LolbasShield" -Message "LOLBAS kalkani EKSIK uygulandi; ayrinti icin gunluge bakin."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "LolbasShield" -Message "LOLBAS ve VBS/JS Script Kalkani basariyla etkinlestirildi ($($tweaks.Count) ayar)."
    return $true
}
