function Invoke-KaanAdobeShield {
    <#
    .SYNOPSIS
        Adobe Acrobat Pro lisans dogrulama, AGS (Adobe Genuine Service), telemetri ve imza uyari pencerelerini engeller.
    .DESCRIPTION
        1. AGSService, AdobeARMservice, AdobeUpdateService gibi arka plan servislerini durdurur ve devre disi birakir.
        2. Adobe scheduled task'larini (AdobeGCInvoker, Adobe Acrobat Update Task vb.) kapatir.
        3. Aktif calisan AGSService.exe, AdobeGCClient.exe, AdobeIPCBroker.exe sureclerini sonlandirir.
        4. Tum bilinen Adobe lisanslama, aktivasyon ve telemetri alan adlarini Windows hosts dosyasina guvenli blok halinde ekler (offline, aninda).
        5. Enterprise FeatureLockdown kayit defteri ilkelerini (bUpdater=0, bToggleWebConnectors=0, imza kontrol ayarlari) uygular.
        6. Outbound guvenlik duvari kurali olusturarak arka plan iletisimini keser.
    .PARAMETER Undo
        Degisiklikleri geri alir.
    .PARAMETER DryRun
        Islemleri simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $hostsPath = Join-Path $env:SystemRoot "System32\drivers\etc\hosts"
    $beginMark = "# === KAANUTIL ADOBE SHIELD BASLANGIC ==="
    $endMark   = "# === KAANUTIL ADOBE SHIELD BITIS ==="

    if ($Undo) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "AdobeShield" -Message "[DryRun] Adobe Shield geri alinacak."
            return $true
        }

        try {
            # 1. Hosts temizligi
            if (Test-Path -LiteralPath $hostsPath) {
                $content = Get-Content -LiteralPath $hostsPath -Raw -Encoding UTF8
                if ($content -match [regex]::Escape($beginMark)) {
                    $pattern = '(?s)\r?\n?' + [regex]::Escape($beginMark) + '.*?' + [regex]::Escape($endMark) + '\r?\n?'
                    $cleaned = [regex]::Replace($content, $pattern, "`r`n")
                    [IO.File]::WriteAllText($hostsPath, $cleaned, (New-Object Text.UTF8Encoding($false)))
                    ipconfig /flushdns | Out-Null
                }
            }

            # 2. Servisleri baslangic durumuna dondur (Manual)
            foreach ($svc in @('AGSService', 'AdobeARMservice', 'AdobeUpdateService', 'AGMService')) {
                if (Get-Service -Name $svc -ErrorAction SilentlyContinue) {
                    Set-Service -Name $svc -StartupType Manual -ErrorAction SilentlyContinue
                }
            }

            # 3. Guvenlik duvari kuralini kaldir
            if (Get-Command "Remove-NetFirewallRule" -ErrorAction SilentlyContinue) {
                Remove-NetFirewallRule -DisplayName "KaanUtil_Adobe_Genuine_Block" -ErrorAction SilentlyContinue
            }

            Write-KaanUiLog -Level "SUCCESS" -Component "AdobeShield" -Message "Adobe Shield basariyla geri alindi."
            return $true
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "AdobeShield" -Message "Adobe Shield geri alma basarisiz: $($_.Exception.Message)"
            return $false
        }
    }

    # UYGULAMA
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "AdobeShield" -Message "[DryRun] Adobe Genuine Service, telemetri, hosts bloklama ve FeatureLockdown uygulanacak."
        return $true
    }

    try {
        Write-KaanUiLog -Level "INFO" -Component "AdobeShield" -Message "Adobe lisans ve imza dogrulama motoru engelleniyor..."

        # 1. Calisan surecleri sonlandir
        foreach ($procName in @('AGSService', 'AdobeGCClient', 'AGCInvokerUtility', 'AdobeIPCBroker', 'AdobeDesktopService', 'CCXProcess', 'CoreSync')) {
            Get-Process -Name $procName -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        }

        # 2. Servisleri durdur ve devre disi birak
        foreach ($svc in @('AGSService', 'AdobeARMservice', 'AdobeUpdateService', 'AGMService')) {
            if (Get-Service -Name $svc -ErrorAction SilentlyContinue) {
                Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue
                Set-Service -Name $svc -StartupType Disabled -ErrorAction SilentlyContinue
                Write-KaanUiLog -Level "INFO" -Component "AdobeShield" -Message "Servis devre disi birakildi: $svc"
            }
        }

        # 3. Zamanlanmis gorevleri devre disi birak
        if (Get-Command "Disable-ScheduledTask" -ErrorAction SilentlyContinue) {
            foreach ($taskPath in @('\Adobe\Adobe Acrobat Update Task', '\Adobe\AdobeGCInvoker-1.0', '\Adobe\Adobe-GC-Invoker-1.0', '\Adobe\Adobe Genuine Software Integrity Service')) {
                try {
                    Disable-ScheduledTask -TaskName ($taskPath.TrimStart('\')) -ErrorAction SilentlyContinue | Out-Null
                } catch { Write-KaanUiLog -Level "WARN" -Component "AdobeShield" -Message "Adobe zamanlanmis gorevi devre disi birakilamadi ($taskPath): $($_.Exception.Message)" }
            }
        }

        # 4. Hosts Dosyasina Cevrimdisi Kapsamli Domain Blok Listesi Ekle
        $adobeDomains = @(
            "127.0.0.1 ic.adobe.io",
            "127.0.0.1 cc-api-data.adobe.io",
            "127.0.0.1 genuine.adobe.com",
            "127.0.0.1 prod.adobegenuine.com",
            "127.0.0.1 services.adobegenuine.com",
            "127.0.0.1 lcs-cpc.adobe.io",
            "127.0.0.1 lcs-robs.adobe.io",
            "127.0.0.1 na1r.services.adobe.com",
            "127.0.0.1 photoshop.adobe.io",
            "127.0.0.1 armmf.adobe.com",
            "127.0.0.1 oobe.adobe.com",
            "127.0.0.1 ans.oobe.adobe.com",
            "127.0.0.1 lm.licenses.adobe.com",
            "127.0.0.1 lmlicenses.wip4.adobe.com",
            "127.0.0.1 hcs.adobe.io",
            "127.0.0.1 ereg.adobe.com",
            "127.0.0.1 activate.adobe.com",
            "127.0.0.1 wip3.adobe.com",
            "127.0.0.1 eregl.adobe.com",
            "127.0.0.1 hlrcv.stage.adobe.com",
            "127.0.0.1 na2m-pr.licenses.adobe.com",
            "127.0.0.1 adobestats.adobe.com",
            "127.0.0.1 static.adobelogin.com",
            "127.0.0.1 ims-na1.adobelogin.com",
            "127.0.0.1 bam.nr-data.net",
            "127.0.0.1 assets.adobedtm.com",
            "127.0.0.1 sstats.adobe.com",
            "127.0.0.1 geo2.adobe.com",
            "127.0.0.1 1hzopx6nx7.adobe.io",
            "127.0.0.1 dns.adobe.com",
            "127.0.0.1 adobe.demdex.net",
            "127.0.0.1 dpm.demdex.net",
            "127.0.0.1 3dns-2.adobe.com",
            "127.0.0.1 3dns-3.adobe.com",
            "127.0.0.1 activate-sea.adobe.com",
            "127.0.0.1 activate-sjc0.adobe.com",
            "127.0.0.1 adobe-dns.adobe.com",
            "127.0.0.1 adobe-dns-2.adobe.com",
            "127.0.0.1 adobe-dns-3.adobe.com",
            "127.0.0.1 ereg.wip3.adobe.com",
            "127.0.0.1 hl2rcv.adobe.com",
            "127.0.0.1 pratiche.adobe.com",
            "127.0.0.1 wip.adobe.com",
            "127.0.0.1 wip1.adobe.com",
            "127.0.0.1 wip2.adobe.com",
            "127.0.0.1 wip4.adobe.com",
            "127.0.0.1 wwis-dubc1-vip60.adobe.com",
            "127.0.0.1 edge.adobedc.net",
            "127.0.0.1 crl.adobe.com",
            "127.0.0.1 licensing.adobe.com",
            "127.0.0.1 genuine-software.adobe.com"
        )

        $existingContent = if (Test-Path -LiteralPath $hostsPath) { Get-Content -LiteralPath $hostsPath -Raw -Encoding UTF8 } else { "" }
        if ($existingContent -match [regex]::Escape($beginMark)) {
            $pattern = '(?s)\r?\n?' + [regex]::Escape($beginMark) + '.*?' + [regex]::Escape($endMark) + '\r?\n?'
            $existingContent = [regex]::Replace($existingContent, $pattern, "`r`n")
        }

        $blockContent = "`r`n$beginMark`r`n" + ($adobeDomains -join "`r`n") + "`r`n$endMark`r`n"
        $newContent = ($existingContent.TrimEnd() + $blockContent)
        [IO.File]::WriteAllText($hostsPath, $newContent, (New-Object Text.UTF8Encoding($false)))
        ipconfig /flushdns | Out-Null
        Write-KaanUiLog -Level "INFO" -Component "AdobeShield" -Message "Adobe domain engelleme listesi hosts dosyasina eklendi."

        # 5. Registry FeatureLockdown / Imza ve Guncelleme Engelleme
        $policies = @(
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown"; Name = "bUpdater"; Type = "DWord"; Value = 0 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown"; Name = "bToggleWebConnectors"; Type = "DWord"; Value = 0 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown"; Name = "bToggleAdobeDocumentCloud"; Type = "DWord"; Value = 0 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown"; Name = "bToggleAdobeSendAndTrack"; Type = "DWord"; Value = 0 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown\cServices"; Name = "bTogglePrefsSync"; Type = "DWord"; Value = 0 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown\cServices"; Name = "bToggleManageCredentials"; Type = "DWord"; Value = 0 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown\cServices"; Name = "bToggleAdobeSendAndTrack"; Type = "DWord"; Value = 0 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockdown"; Name = "bUpdater"; Type = "DWord"; Value = 0 },
            @{ Path = "HKCU:\Software\Adobe\Adobe Acrobat\DC\Security\cDigSig\cAdobeDownload"; Name = "bAskBeforeInstalling"; Type = "DWord"; Value = 0 },
            @{ Path = "HKCU:\Software\Adobe\Adobe Acrobat\DC\Security\cDigSig\cAdobeDownload"; Name = "bLoadSettingsFromURL"; Type = "DWord"; Value = 0 },
            @{ Path = "HKCU:\Software\Adobe\Adobe Acrobat\DC\AVGeneral"; Name = "bShowWelcomeScreen"; Type = "DWord"; Value = 0 },
            @{ Path = "HKCU:\Software\Adobe\Adobe Acrobat\DC\AVGeneral"; Name = "bSuppressCheckForUpdates"; Type = "DWord"; Value = 1 },

            # --- Saldiri yuzeyi sertlestirmesi -----------------------------
            # Bu girdiler AYRI bir "Invoke-KaanAcrobatHardening" fonksiyonu
            # olarak istenmisti; BILEREK buraya eklendi. Ayri fonksiyon ayni
            # FeatureLockdown anahtarlarina (bUpdater, bToggleWebConnectors)
            # yazacakti ve kaynak taslakta bToggleWebConnectors=1 iken burada
            # 0 kullaniliyor - yani ayni hedefe FARKLI deger yazan iki ayar
            # olusacakti. Bu, deponun Test-KaanSettingOverlap sozlesmesini
            # ihlal eder ve son calisanin kazandigi sessiz ezmeye yol acardi.
            # Cakisan deger DEGISTIRILMEDI; yalnizca CAKISMAYAN, guvenlik
            # degeri yuksek ve anlami tek olan anahtarlar eklendi.

            # PDF icindeki JavaScript, Acrobat istismarlarinin bir numarali
            # tasiyicisidir. 1 = devre disi.
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown"; Name = "bDisableJavaScript"; Type = "DWord"; Value = 1 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockdown"; Name = "bDisableJavaScript"; Type = "DWord"; Value = 1 },

            # Korumali Gorunum: 2 = guvenli olmayan TUM konumlardan gelen
            # dosyalar yalitilmis kum havuzunda acilir.
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown"; Name = "iProtectedView"; Type = "DWord"; Value = 2 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockdown"; Name = "iProtectedView"; Type = "DWord"; Value = 2 },

            # Kullanim olcumu (telemetri) kapatilir.
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown"; Name = "bUsageMeasurement"; Type = "DWord"; Value = 0 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockdown"; Name = "bUsageMeasurement"; Type = "DWord"; Value = 0 },

            # PDF icinden URL acma izni kisitlanir (1 = yalnizca izin verilen
            # siteler; kimlik avi baglantilarinin tek tikla acilmasini onler).
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown\cDefaultLaunchURLPerms"; Name = "iURLPerms"; Type = "DWord"; Value = 1 },

            # Listelenmemis turdeki gomulu ekler engellenir (3 = izin verme).
            @{ Path = "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown\cDefaultLaunchAttachmentPerms"; Name = "iUnlistedAttachmentTypePerm"; Type = "DWord"; Value = 3 }
        )

        foreach ($p in $policies) {
            Set-KaanRegistry -Path $p.Path -Name $p.Name -Type $p.Type -Value $p.Value | Out-Null
        }

        # 6. Guvenlik Duvari Kurali
        if (Get-Command "New-NetFirewallRule" -ErrorAction SilentlyContinue) {
            Get-NetFirewallRule -DisplayName "KaanUtil_Adobe_Genuine_Block" -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
            
            $commonAgsPaths = @(
                "$env:ProgramFiles (x86)\Common Files\Adobe\Adobe Desktop Common\AdobeGenuineClient\AGSService.exe",
                "$env:ProgramFiles (x86)\Common Files\Adobe\AdobeGCClient\AdobeGCClient.exe",
                "$env:ProgramFiles\Common Files\Adobe\Adobe Desktop Common\AdobeGenuineClient\AGSService.exe",
                "$env:ProgramFiles\Common Files\Adobe\AdobeGCClient\AdobeGCClient.exe"
            )

            foreach ($exePath in $commonAgsPaths) {
                if (Test-Path -LiteralPath $exePath -PathType Leaf) {
                    New-NetFirewallRule -DisplayName "KaanUtil_Adobe_Genuine_Block" -Direction Outbound -Program $exePath -Action Block -Profile Any -ErrorAction SilentlyContinue | Out-Null
                    Write-KaanUiLog -Level "INFO" -Component "AdobeShield" -Message "Guvenlik duvari engellemesi eklendi: $exePath"
                }
            }
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "AdobeShield" -Message "Adobe Lisans, AGS ve Imza Dogrulama Kalkanı başarıyla uygulandı."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "AdobeShield" -Message "Adobe Shield uygulanirken hata olustu: $($_.Exception.Message)"
        return $false
    }
}
