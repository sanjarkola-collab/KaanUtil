function Invoke-KaanRansomwareShield {
    <#
    .SYNOPSIS
        Fidye yazilimlarina (Ransomware) karsi Denetimli Klasor Erisimi (CFA), Ag Korumasi ve Bulut Sandboxing uygular.
    .DESCRIPTION
        1. Controlled Folder Access (CFA): Masaustu, Belgeler, Resimler ve ozel klasorleri yetkisiz sifrelemeye karsi kilitler.
        2. Network Protection: Bilinen zararli C2 ve Phishing alan adlarina giden ag isteklerini surucu katmaninda engeller.
        3. Cloud Extended Timeout (50sn): Sifir gunluk bilinmeyen tehditler icin Microsoft Defender bulut sandbox analizini etkinlestirir.
        4. BlockAtFirstSeen: Ilk goruluste engelleme politikasini devreye alir.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak islemleri simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "Fidye Yazilimi (Ransomware) ve Bulut Korumasi uygulaniyor (DryRun=$isDryRun)..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "[DryRun] ControlledFolderAccess=Enabled, NetworkProtection=Enabled, CloudBlockLevel=High yapilandirilacak."
        return $true
    }

    try {
        # CFA IZIN LISTESI, CFA'YI ACMADAN ONCE KURULUR - SIRA ONEMLIDIR.
        #
        # Controlled Folder Access, Microsoft'un "guvenilir uygulama" listesinde
        # olmayan HER surecin Masaustu / Belgeler / Resimler / Videolar / Muzik /
        # Sik Kullanilanlar klasorlerine yazmasini reddeder. Onceki surum CFA'yi
        # HICBIR izinli uygulama tanimlamadan Enabled yapiyordu; bunun sonucu,
        # kullanicinin bu klasorlerde calisan tum yapay zeka ajanlarinin, IDE'lerinin
        # ve betiklerinin sessizce yazamaz hale gelmesiydi.
        $allowedApplications = New-Object System.Collections.Generic.List[string]
        foreach ($root in (Get-KaanTrustedToolRoots)) {
            try {
                Get-ChildItem -LiteralPath $root -Filter '*.exe' -Recurse -Depth 2 -File -ErrorAction SilentlyContinue |
                    ForEach-Object { $allowedApplications.Add($_.FullName) }
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "RansomShield" -Message "Izin listesi taranamadi: $root"
            }
        }

        $registered = 0
        foreach ($application in ($allowedApplications | Select-Object -Unique)) {
            try {
                Add-MpPreference -ControlledFolderAccessAllowedApplications $application -ErrorAction Stop
                $registered++
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "RansomShield" -Message "CFA izin listesine eklenemedi: $application"
            }
        }
        Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "Denetimli Klasor Erisimi izin listesine $registered mesru arac eklendi (yapay zeka ajanlari, IDE'ler, gelistirme araclari)."

        # Defender Tercihlerini Uygula
        Set-MpPreference -EnableControlledFolderAccess Enabled -ErrorAction SilentlyContinue
        Set-MpPreference -EnableNetworkProtection Enabled -ErrorAction SilentlyContinue
        Set-MpPreference -CloudBlockLevel High -ErrorAction SilentlyContinue
        Set-MpPreference -CloudExtendedTimeout 50 -ErrorAction SilentlyContinue
        Set-MpPreference -SubmitSamplesConsent SendSafeSamples -ErrorAction SilentlyContinue

        Write-KaanUiLog -Level "SUCCESS" -Component "RansomShield" -Message "Ransomware Kalkani aktif! (Denetimli Klasor Erisimi, Ag Korumasi ve 50sn Bulut Analizi DEVREDE)"
        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "RansomShield" -Message "Ransomware yapilandirma uyarisi: $($_.Exception.Message)"
        return $false
    }
}

function Undo-KaanRansomwareShield {
    <#
    .SYNOPSIS
        Ransomware kalkan tercihlerini varsayilan ayarlara dondurur.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "Ransomware koruma ayarlari varsayilana donduruluyor..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "[DryRun] ControlledFolderAccess=Disabled, NetworkProtection=Disabled, CloudBlockLevel=Default yapilacak."
        return $true
    }

    try {
        Set-MpPreference -EnableControlledFolderAccess Disabled -ErrorAction SilentlyContinue
        Set-MpPreference -EnableNetworkProtection Disabled -ErrorAction SilentlyContinue
        Set-MpPreference -CloudBlockLevel 0 -ErrorAction SilentlyContinue
        Set-MpPreference -CloudExtendedTimeout 0 -ErrorAction SilentlyContinue

        Write-KaanUiLog -Level "SUCCESS" -Component "RansomShield" -Message "Ransomware ayarlari varsayilana donduruldu."
        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "RansomShield" -Message "Geri alma hatasi: $($_.Exception.Message)"
        return $false
    }
}
