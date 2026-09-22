function Invoke-KaanCrysisAppsBatch {
    <#
    .SYNOPSIS
        CrysisApps: Kagan18.3 Hazir Uygulama Paketini (IDM, 7-Zip, Everything, WizTree, qBittorrent, SpotX, Thorium, Discord, Steam, System Informer) hizli kurar.
    .DESCRIPTION
        Secili en onemli e-spor, guvenlik ve verimlilik araclarini arka planda sirayla sessizce kurar.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host "   📦 CRYSISAPPS: KAGAN18.3 HAZIR UYGULAMA PAKETI KURUCUSU        " -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan
    if ($isDryRun) {
        Write-Host " [DryRun] Simulasyon modu aktif - uygulamalar gercekten kurulmayacak.`n" -ForegroundColor DarkGray
    }

    Write-KaanUiLog -Level "INFO" -Component "CrysisApps" -Message "Kagan18.3 CrysisApps paket kurulumu baslatiliyor..."

    # 1. IDM
    # NOT: Onceki surum burada Install-KaanIdmWithActivation cagiriyordu; boyle bir
    # fonksiyon depoda HIC TANIMLI DEGIL (yalniz bir test mock'unda vardi), bu yuzden
    # adim her calismada istisna firlatip yalnizca uyari birakiyordu - IDM hicbir zaman
    # kurulmuyordu. Katalogdaki gercek giris kullaniliyor (Tonec.InternetDownloadManager).
    Write-Host "`n[1/8] Internet Download Manager (Tonec)..." -ForegroundColor Yellow
    try {
        Install-KaanCatalogApplication -Key "internetdownloadmanager" -DryRun:$isDryRun
    } catch {
        Write-Warning "IDM kurulumunda hata: $($_.Exception.Message)"
    }

    # 2. Temel Sistem & Arşiv Araçları (7-Zip, Everything, WizTree)
    $systemTools = @("7zip", "everything", "wiztree")
    Write-Host "`n[2/8] Temel Sistem Araclari (7-Zip, Everything, WizTree)..." -ForegroundColor Yellow
    foreach ($tool in $systemTools) {
        try {
            Install-KaanCatalogApplication -Key $tool -DryRun:$isDryRun
        } catch {
            Write-Warning "$tool kurulumunda uyari: $($_.Exception.Message)"
        }
    }

    # 3. İndirme & Torrent İstemcisi (qBittorrent Enhanced / Motrix)
    Write-Host "`n[3/8] Gelismis Indirme & Torrent Istemcisi..." -ForegroundColor Yellow
    try {
        Install-KaanCatalogApplication -Key "qbittorrent" -DryRun:$isDryRun
        Install-KaanCatalogApplication -Key "motrix" -DryRun:$isDryRun
    } catch {
        Write-Warning "Indirme istemcisi kurulumunda uyari: $($_.Exception.Message)"
    }

    # 4. Yüksek Hızlı Tarayıcı (Thorium / Brave)
    Write-Host "`n[4/8] Hizli & Guvenli Tarayici..." -ForegroundColor Yellow
    try {
        Install-KaanCatalogApplication -Key "thorium" -DryRun:$isDryRun
    } catch {
        try {
            Install-KaanCatalogApplication -Key "brave" -DryRun:$isDryRun
        } catch {
            Write-Warning "Alternatif tarayici Brave yuklenemedi: $($_.Exception.Message)"
        }
    }

    # 5. İletişim & Oyun Platformları (Discord, Steam)
    Write-Host "`n[5/8] Iletisim & Oyun Platformlari (Discord, Steam)..." -ForegroundColor Yellow
    try {
        Install-KaanCatalogApplication -Key "discord" -DryRun:$isDryRun
        Install-KaanCatalogApplication -Key "steam" -DryRun:$isDryRun
    } catch {
        Write-Warning "Oyun platformlari kurulumunda uyari: $($_.Exception.Message)"
    }

    # 6. Müzik & Medya (Spotify / SpotX)
    Write-Host "`n[6/8] Muzik & Medya Araclari (Spotify / SpotX)..." -ForegroundColor Yellow
    try {
        Install-KaanCatalogApplication -Key "spotify" -DryRun:$isDryRun
    } catch {
        Write-Warning "Medya araci kurulumunda uyari: $($_.Exception.Message)"
    }

    # 7. Güvenlik & Süreç İnceleme (System Informer)
    Write-Host "`n[7/8] Guvenlik & Surec Inceleme (System Informer)..." -ForegroundColor Yellow
    try {
        Install-KaanCatalogApplication -Key "systeminformer" -DryRun:$isDryRun
    } catch {
        Write-Warning "System Informer kurulumunda uyari: $($_.Exception.Message)"
    }

    # 8. Lisans Dosyaları (WinRAR & Revo Pro)
    Write-Host "`n[8/8] WinRAR & Revo Uninstaller Pro Lisans Kalkanlari..." -ForegroundColor Yellow
    try {
        Install-KaanLicenses -DryRun:$isDryRun
    } catch {
        Write-Warning "Lisans kalkaninda uyari: $($_.Exception.Message)"
    }

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host " [OK] CRYSISAPPS HAZIR PAKET KURULUMU TAMAMLANDI!                 " -ForegroundColor Green
    Write-Host "====================================================================`n" -ForegroundColor Cyan
    Write-KaanUiLog -Level "SUCCESS" -Component "CrysisApps" -Message "CrysisApps paketi basariyla kuruldu!"
    return $true
}
