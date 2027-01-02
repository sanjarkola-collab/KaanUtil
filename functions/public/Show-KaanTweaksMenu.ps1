function Show-KaanTweaksMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde Windows 11 optimizasyon, debloat, MSI, CPU parking ve ağ gecikmesi ayarlarını yönetir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "⚡ Windows 11 Optimizasyon, Debloat & Oyun Motoru"

        Write-Host "  Mevcut Optimizasyon ve Düşük Gecikme Seçenekleri:" -ForegroundColor Cyan
        Write-Host "  [1] Tüm Önerilen Tweakleri Uygula (Reklamlar, Telemetri, AI Debloat, Sağ Tık)" -ForegroundColor White
        Write-Host "  [2] GPU & Ağ Kartı için MSI Modunu Aç (Varsayılan Öncelik - Düşük DPC Gecikmesi)" -ForegroundColor White
        Write-Host "  [3] CPU Core Parking'i Kapat (%100 Min Cores & EPP 0 - Maksimum FPS)" -ForegroundColor White
        Write-Host "  [4] Global Timer Resolution (0.5ms) & BCD Düşük Gecikme Ayarları" -ForegroundColor White
        Write-Host "  [5] Windows 11 AI Recall, Copilot, Paint/Notepad AI & Reklamları Kapat" -ForegroundColor White
        Write-Host "  [6] Windows 11 Telemetri & Tanılama Verilerini Kapat" -ForegroundColor White
        Write-Host "  [7] Başlat Menüsü & Kilit Ekranı Reklamlarını Kapat (OFGB)" -ForegroundColor White
        Write-Host "  [8] Başlat Menüsü Bing Arama Sonuçlarını Kapat" -ForegroundColor White
        Write-Host "  [9] Windows 10 Klasik Sağ Tık Menüsüne Geç" -ForegroundColor White
        Write-Host "  [10] Xbox Game DVR Arka Plan Kaydını Kapat (Oyun Performansı)" -ForegroundColor White
        Write-Host "  [11] Ağ Kartı Güç Tasarrufunu Kapat & TCP/MMCSS Gecikmesini Düşür" -ForegroundColor White
        Write-Host "  [12] Geçici Dosyaları ve Önbelleği Temizle (%TEMP%)" -ForegroundColor White
        Write-Host "  [13] Tüm Tweakleri Geri Al (Orijinal Windows Ayarlarına Dön)" -ForegroundColor Yellow
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  MASAUSTU VE SAG TIK ARACLARI:" -ForegroundColor Yellow
        Write-Host "  [14] Klasik Sağ Tık + Geliştirici Kısayolları (Yönetici PowerShell ile Aç)" -ForegroundColor White
        Write-Host "  [15] Masaüstü Hızlı Erişim Kısayolları (Bu Bilgisayar, Denetim Masası, Aygıt Yön.)" -ForegroundColor White
        Write-Host "  [16] MPO (Multi-Plane Overlay) Durumunu Sorgula / Kapat (ekran titremesi)" -ForegroundColor White
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  İŞLEMCİ ZAMANLAYICI (Win32PrioritySeparation):" -ForegroundColor Yellow
        Write-Host "  [17] Win32PrioritySeparation: 0x26 Dengeli Oyun Profili Uygula" -ForegroundColor White
        Write-Host "  [18] Win32PrioritySeparation: Varsayılan Windows Değerine Geri Al" -ForegroundColor Yellow
        Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Lütfen bir işlem seçiniz [0-18]"
        # $null (not ""): stdin is closed and no answer will come; leave instead of looping on it
        if ($null -eq $choice) { return }

        switch ($choice) {
            "0" { return }
            "1" {
                $stdTweaks = @("DisableTelemetry", "DisableWin11Ads", "ClassicContextMenu", "ExplorerTweaks", "DisableDeliveryOptimization", "CleanTempFiles")
                foreach ($tw in $stdTweaks) {
                    Invoke-KaanTweak -TweakId $tw -DryRun:$sync.DryRun
                }
                Undo-KaanTweak -TweakId "WPFToggleBingSearch" -DryRun:$sync.DryRun
                Invoke-KaanAiDebloat -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "2" {
                Enable-KaanMsiMode -Priority "Undefined" -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER..."
            }
            "3" {
                Disable-KaanCpuParking -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER..."
            }
            "4" {
                Set-KaanTimerResolutionBcd -OptimizeBcd:$true -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER..."
            }
            "5" {
                Invoke-KaanAiDebloat -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER..."
            }
            "6" { Invoke-KaanTweak -TweakId "DisableTelemetry" -DryRun:$sync.DryRun; Read-Host "`n  Devam etmek için ENTER..." }
            "7" { Invoke-KaanTweak -TweakId "DisableWin11Ads" -DryRun:$sync.DryRun; Read-Host "`n  Devam etmek için ENTER..." }
            "8" { Undo-KaanTweak -TweakId "WPFToggleBingSearch" -DryRun:$sync.DryRun; Read-Host "`n  Devam etmek için ENTER..." }
            "9" { Invoke-KaanTweak -TweakId "ClassicContextMenu" -DryRun:$sync.DryRun; Read-Host "`n  Devam etmek için ENTER..." }
            "10" { Invoke-KaanTweak -TweakId "DisableGameDvr" -DryRun:$sync.DryRun; Read-Host "`n  Devam etmek için ENTER..." }
            "11" {
                Invoke-KaanTweak -TweakId "DisableNicPowerSaving" -DryRun:$sync.DryRun
                Optimize-KaanNetworkLatency -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER..."
            }
            "12" { Invoke-KaanTweak -TweakId "CleanTempFiles" -DryRun:$sync.DryRun; Read-Host "`n  Devam etmek için ENTER..." }
            "13" {
                $allTweaks = @("DisableTelemetry", "DisableWin11Ads", "ClassicContextMenu", "ExplorerTweaks", "DisableGameDvr", "DisableNicPowerSaving", "DisableDeliveryOptimization")
                foreach ($tw in $allTweaks) {
                    Undo-KaanTweak -TweakId $tw -DryRun:$sync.DryRun
                }
                Invoke-KaanTweak -TweakId "WPFToggleBingSearch" -DryRun:$sync.DryRun
                Undo-KaanAiDebloat -DryRun:$sync.DryRun
                Restore-KaanMsiMode -DryRun:$sync.DryRun
                Restore-KaanCpuParking -DryRun:$sync.DryRun
                if (-not (Get-Command -Name 'Test-KaanTimerBcdRecord' -ErrorAction SilentlyContinue) -or (Test-KaanTimerBcdRecord)) {
                    Restore-KaanTimerResolutionBcd -DryRun:$sync.DryRun
                } else {
                    Write-Host "  [BILGI] KaanUtil Timer/BCD yedek kaydi yok; manuel BCD degerlerine dokunulmadi." -ForegroundColor Gray
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            # --- Denetimde ERISILEMEZ bulunan giris noktalari ------------------
            # Set-KaanContextMenuTools, Install-KaanDesktopQuickTools ve
            # Set-KaanMpoState depoda tanimliydi ama hicbir menu/buton onlari
            # cagirmiyordu.
            "14" {
                Set-KaanContextMenuTools -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "15" {
                # Bu fonksiyonun DryRun parametresi YOKTUR; simulasyon kipinde
                # calistirmak yerine acikca atlanir, aksi halde DryRun sozu
                # sessizce ihlal edilirdi.
                if ($sync.DryRun) {
                    Write-Host "`n  [DryRun] Masaüstü kısayolları oluşturulacaktı (bu modül simülasyonu desteklemiyor)." -ForegroundColor Yellow
                } else {
                    Install-KaanDesktopQuickTools | Out-Null
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "16" {
                # SALT OKUNUR IKIZ. Onceki surumde burada 'Set-KaanMpoState'
                # parametresiz cagriliyordu. O fonksiyonun param blogu
                # [switch]$DisableMpo / [switch]$Undo / [switch]$DryRun'dir ve
                # -Undo verilmediginde ELSE dalina duser:
                #   Set-KaanRegistry HKLM:\SOFTWARE\Microsoft\Windows\Dwm
                #                    OverlayTestMode = 5   (= MPO KAPALI)
                # Yani MPO, kullaniciya asagida sorulan
                # "MPO KAPATILSIN mi? (E/H)" sorusundan ONCE zaten kapatiliyordu;
                # 'H' cevabi hicbir seyi geri almiyordu ve Format-List ciktisi da
                # durum raporu degil bir [bool] yazdiriyordu.
                # Gercek salt okunur ikiz AYNI DOSYADA: Get-KaanMpoStatus
                # (Set-KaanMpoState.ps1:1) - MpoDisabled/OverlayTestMode/
                # Interpretation alanlarini dondurur.
                $mpo = Get-KaanMpoStatus
                Write-Host ""
                if ($null -ne $mpo) { $mpo | Format-List | Out-String | Write-Host }
                $disable = Read-Host "  MPO KAPATILSIN mı? (oyunlarda titreme/artefakt yaşıyorsanız) (E/H)"
                if ($disable -match '^(E|e|Y|y)$') {
                    Set-KaanMpoState -DisableMpo -DryRun:$sync.DryRun | Out-Null
                    Write-Host "  Not: Değişiklik için Explorer yeniden başlatılmalı veya oturum kapatılmalı." -ForegroundColor Yellow
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "17" {
                Set-KaanWin32PrioritySeparation -Mode 'BalancedGaming' -DryRun:$sync.DryRun | Out-Host
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "18" {
                Set-KaanWin32PrioritySeparation -Undo -DryRun:$sync.DryRun | Out-Host
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
        }
    }
}
