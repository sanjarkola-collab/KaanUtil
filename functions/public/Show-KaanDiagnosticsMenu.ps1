function Show-KaanDiagnosticsMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde tanı, onarım ve bakım araçlarını yönetir.
    .DESCRIPTION
        Bu menü, depoda TANIMLI olduğu halde hiçbir menüden, butondan veya config
        girdisinden ÇAĞRILMAYAN tanı/bakım fonksiyonlarına erişim noktası açar.
        Denetimde ölçüldü: yedi fonksiyon (SystemDoctor, SmartOptimizer,
        MemoryPurge, StorageHealth, SpeedTest, StateSnapshot, LiveKernelHud)
        kullanıcıya hiçbir yoldan sunulmuyordu.

        Menüdeki her madde kendi DryRun sözleşmesine saygı duyar; salt okunur
        raporlar (hız testi, anlık görüntü, çekirdek HUD) sisteme yazmaz.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "Tani, Onarim ve Bakim Merkezi"

        Write-Host "  TANI VE RAPOR (salt okunur):" -ForegroundColor Cyan
        Write-Host "  [1] Canlı Çekirdek HUD (Timer çözünürlüğü, DPC yükü, güvenlik skoru)" -ForegroundColor White
        Write-Host "  [2] Ağ Hız ve Gecikme Testi (Cloudflare - ping, jitter, indirme)" -ForegroundColor White
        Write-Host "  [3] Akıllı Donanım Analizi (CPU/GPU/dizüstü tespiti + öneri reçetesi)" -ForegroundColor White
        Write-Host "  [4] Sistem Durum Anlık Görüntüsü Al (tweak öncesi/sonrası karşılaştırma için)" -ForegroundColor White
        Write-Host "  [8] GPU / Ağ Kartı Kesme (IRQ) CPU Benzeşim İlkesini Sorgula" -ForegroundColor White
        Write-Host " [13] Donanım Zamanlayıcı Hassasiyeti & Jitter Analizi (QPC / Microsecond)" -ForegroundColor White
        Write-Host " [17] VBS / HVCI (Bellek Bütünlüğü) Durumu ve DPC Gecikme Etkisi" -ForegroundColor White
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  ONARIM VE BAKIM (sisteme yazar):" -ForegroundColor Yellow
        Write-Host "  [5] Sistem Doktoru (Winsock/TCP-IP, Windows Update önbelleği, SMART teşhisi)" -ForegroundColor White
        Write-Host "  [6] RAM ve Çalışma Seti Temizliği (stutter önleyici)" -ForegroundColor White
        Write-Host "  [7] Depolama Sağlığı (SSD/NVMe TRIM + DirectStorage BypassIO durumu)" -ForegroundColor White
        Write-Host " [12] ntdll Çekirdek Zamanlayıcısını 0.500ms Kilitle (Geçici Süreç Modu)" -ForegroundColor White
        Write-Host " [16] ntdll Zamanlayıcı Kilidini GERİ AL ([12] - varsayılan çözünürlüğe dön)" -ForegroundColor Yellow
        Write-Host " [14] İstenmeyen Masaüstü Kısayollarını Temizle (Snapshot Karşılaştırmalı)" -ForegroundColor White
        Write-Host " [15] CryEngine / Oyun Motoru Düşük Gecikme Yapılandırması (autoexec.cfg)" -ForegroundColor White
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  AĞ / DNS TEŞHİS VE ONARIM:" -ForegroundColor Yellow
        Write-Host "  [9] Canlı Sağlık Denetimi (DoH/VPN uyumu, DPI çakışması, tünel DNS, loopback)" -ForegroundColor White
        Write-Host " [10] Eski Kalıntıları Temizle (DoHPolicy=3 → 2, yetim WinDivert, tünel DNS kilidi)" -ForegroundColor White
        Write-Host " [11] Geliştirici Portları için Güvenlik Duvarı İzni (3000/5000/8000/8080/8081/1433/3306)" -ForegroundColor White
        Write-Host "  [D] DryRun Simülasyon Modu: " -NoNewline -ForegroundColor White
        Write-Host $(if ($sync.DryRun) { "[ACIK - Degisiklik Yapilmaz]" } else { "[KAPALI - Gercek Yazma]" }) -ForegroundColor $(if ($sync.DryRun) { "Yellow" } else { "Green" })
        Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Lütfen bir işlem seçiniz [0-17, D]"
        # $null (not ""): stdin is closed and no answer will come; leave instead of looping on it
        if ($null -eq $choice) { return }

        switch ($choice) {
            "0" { return }

            "1" {
                $hud = Invoke-KaanLiveKernelHud
                if ($hud) {
                    Write-Host ""
                    Write-Host ("   Timer çözünürlüğü : {0} ms  ({1})" -f $hud.TimerResolutionMs, $hud.TimerStatus) -ForegroundColor Gray
                    Write-Host ("   DPC yükü          : %{0}" -f $hud.DpcLoadPercent) -ForegroundColor Gray
                    Write-Host ("   Kesme (interrupt) : %{0}" -f $hud.InterruptPercent) -ForegroundColor Gray
                    Write-Host ("   Güvenlik skoru    : {0}/100" -f $hud.SecurityScore) -ForegroundColor Gray
                    Write-Host ("   GoodbyeDPI servisi: {0}" -f $(if ($hud.DpiServiceActive) { "CALISIYOR" } else { "kapali" })) -ForegroundColor Gray
                    Write-Host ("   VPN Guard görevi  : {0}" -f $(if ($hud.VpnGuardActive) { "KURULU" } else { "yok" })) -ForegroundColor Gray
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "2" {
                Write-Host "`n  Ağ kalitesi ölçülüyor (birkaç saniye sürebilir)..." -ForegroundColor Cyan
                $net = Invoke-KaanSpeedTest
                if ($net) {
                    Write-Host ""
                    Write-Host ("   Mod        : {0}" -f $net.Mode) -ForegroundColor Gray
                    Write-Host ("   Ping       : {0} ms" -f $net.PingMs) -ForegroundColor Gray
                    Write-Host ("   Jitter     : {0} ms" -f $net.JitterMs) -ForegroundColor Gray
                    Write-Host ("   Indirme    : {0} Mbps" -f $net.DownloadMbps) -ForegroundColor Gray
                    Write-Host ("   Örnek sayısı: {0}" -f $net.Samples) -ForegroundColor Gray
                } else {
                    Write-Host "   Ölçüm alınamadı." -ForegroundColor Yellow
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "3" {
                # -AutoApply BILEREK gecilmiyor: bu madde yalnizca ANALIZ eder ve
                # oneri uretir. Otomatik uygulama ayri bir kullanici karari olmali.
                Invoke-KaanSmartOptimizer -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "4" {
                $snapshot = Invoke-KaanStateSnapshot
                if ($snapshot) {
                    Write-Host "`n  Anlık görüntü alındı (yol için yukarıdaki günlük satırına bakın)." -ForegroundColor Green
                } else {
                    Write-Host "`n  Anlık görüntü alınamadı; ayrıntı için günlüğe bakın." -ForegroundColor Yellow
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "5" {
                Write-Host "`n  [DIKKAT] Sistem Doktoru ağ yığınını sıfırlayabilir ve Windows Update" -ForegroundColor Yellow
                Write-Host "  önbelleğini temizleyebilir. İşlem sonrası yeniden başlatma önerilir." -ForegroundColor Yellow
                $confirm = Read-Host "  Onarımlar çalıştırılsın mı? (E/H)"
                if ($confirm -match '^(E|e|Y|y)$') {
                    Invoke-KaanSystemDoctor -RepairAll -DryRun:$sync.DryRun | Out-Null
                } else {
                    # Onaysiz durumda yalnizca TESHIS calisir, onarim yapilmaz.
                    Invoke-KaanSystemDoctor -DryRun:$sync.DryRun | Out-Null
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "6" {
                Invoke-KaanMemoryPurge -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "7" {
                Optimize-KaanStorageHealth -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "8" {
                # SALT OKUNUR IKIZ cagrilir. Onceki surumde burada
                # 'Set-KaanInterruptAffinity' vardi ve ustundeki yorum onu
                # "parametresiz cagri salt okurdur" diye ANLATIYORDU - YANLIS:
                #   Set-KaanInterruptAffinity param() -> [switch]$Undo, [switch]$DryRun
                #   -Undo verilmezse uygulama daline duser ve her PCI GPU/NIC icin
                #   DevicePolicy=4 + AssignmentSetOverride=<maske> degerlerini
                #   Set-KaanPolicyBundle ile YAZAR, sonra [bool] $true dondurur.
                # Yani "TANI VE RAPOR (salt okunur)" basligi altindaki bu madde
                # GPU kesmelerini CPU 4'e, NIC kesmelerini CPU 2'ye KALICI olarak
                # sabitliyordu. Ustelik donen deger dizi degil tek bir bool
                # oldugu icin asagidaki dongu bos alanlar basiyordu
                # ("Ilke :  ()", "Maske: tanimsiz").
                # Gercek salt okunur fonksiyon AYNI DOSYADA: Get-KaanInterruptAffinity
                # (Set-KaanInterruptAffinity.ps1:1) ve duz dizi dondurur.
                # Yazma islemi isteniyorsa "ONARIM VE BAKIM" basligi altinda,
                # onay istemi ve -DryRun ile ayri bir madde olarak sunulmalidir.
                $irq = @(Get-KaanInterruptAffinity)
                if ($irq.Count -gt 0) {
                    Write-Host ""
                    foreach ($d in $irq) {
                        Write-Host ("   [{0}] {1}" -f $d.DeviceType, $d.DeviceName) -ForegroundColor Cyan
                        Write-Host ("      Ilke : {0} ({1})" -f $d.DevicePolicy, $d.PolicyDescription) -ForegroundColor Gray
                        Write-Host ("      Maske: {0}" -f $(if ($null -ne $d.AffinityMask) { $d.AffinityMask } else { "tanimsiz" })) -ForegroundColor Gray
                    }
                } else {
                    Write-Host "`n  Uygun PCI aygıtı bulunamadı veya kayıt okunamadı." -ForegroundColor Yellow
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "9" {
                # SALT OKUNUR: hicbir degisiklik yapmaz, yonetici gerektirmez.
                $health = Test-KaanHealthCheck
                Write-Host ""
                foreach ($item in @($health.Results)) {
                    $color = switch ($item.Status) {
                        'PASS' { 'Green' }
                        'FAIL' { 'Red' }
                        'WARN' { 'Yellow' }
                        default { 'DarkGray' }
                    }
                    Write-Host ("   [{0,-4}] {1}" -f $item.Status, $item.Name) -ForegroundColor $color
                    if (-not [string]::IsNullOrWhiteSpace($item.Summary))  { Write-Host ("          {0}" -f $item.Summary) -ForegroundColor Gray }
                    if (-not [string]::IsNullOrWhiteSpace($item.Evidence)) { Write-Host ("          kanit: {0}" -f $item.Evidence) -ForegroundColor DarkGray }
                    if ($item.Status -in @('FAIL', 'WARN') -and -not [string]::IsNullOrWhiteSpace($item.Remedy)) {
                        Write-Host ("          cozum: {0}" -f $item.Remedy) -ForegroundColor DarkYellow
                    }
                }
                Write-Host ""
                Write-Host ("   TOPLAM: {0} PASS, {1} FAIL, {2} UYARI, {3} ATLANDI" -f $health.PassCount, $health.FailCount, $health.WarnCount, $health.SkipCount) `
                    -ForegroundColor $(if ($health.FailCount -gt 0) { 'Red' } else { 'Green' })
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "10" {
                Write-Host "`n  [DIKKAT] Bu islem DoHPolicy=3 kalintisini 2'ye ceker, ikili dosyasi" -ForegroundColor Yellow
                Write-Host "  BULUNAMAYAN yetim WinDivert servislerini kaldirir ve tunel kartlarindaki" -ForegroundColor Yellow
                Write-Host "  statik DNS kilitlerini temizler. Degisiklikler geri alinabilir kaydedilir." -ForegroundColor Yellow
                $confirm = Read-Host "  Devam edilsin mi? (E/H)"
                if ($confirm -match '^(E|e|Y|y)$') {
                    $cleanup = Invoke-KaanLegacyCleanup -DryRun:$sync.DryRun
                    Write-Host ("`n  Degisiklik: {0}, atlanan: {1}" -f $cleanup.Changed, $cleanup.Skipped) -ForegroundColor Cyan
                } else {
                    Write-Host "  Islem iptal edildi." -ForegroundColor Cyan
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "11" {
                Write-Host "`n  Kurallar VARSAYILAN olarak yalnizca Ozel ve Etki Alani aglarinda gecerlidir." -ForegroundColor Cyan
                Write-Host "  Genel (Public) aglarda gelistirme portlarini acmak, yerel sunucunuzu" -ForegroundColor Yellow
                Write-Host "  ayni agdaki HERKESE sunar." -ForegroundColor Yellow
                $pub = Read-Host "  Genel ag profili de dahil edilsin mi? (E/H - onerilen: H)"
                $fw = Set-KaanDevFirewallRules -IncludePublic:($pub -match '^(E|e|Y|y)$') -DryRun:$sync.DryRun
                Write-Host ("`n  Sonuc: {0} (portlar: {1} / profil: {2})" -f $(if ($fw.Success) { 'BASARILI' } else { 'BASARISIZ' }), ($fw.Ports -join ', '), $fw.Profiles) `
                    -ForegroundColor $(if ($fw.Success) { 'Green' } else { 'Red' })
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "12" {
                # PARAMETRE ADI: '-Resolution' DIYE BIR PARAMETRE YOK.
                # Set-KaanTimerResolutionNt'in param blogu:
                #   [double]$DesiredResolutionMs (varsayilan 0.5)
                #   [bool]$SetResolution, [switch]$DryRun
                # 'Resolution' bunlarin hicbirinin ON EKI olmadigi icin kismi ad
                # esleme de devreye giremez. Fonksiyon [CmdletBinding()] tasidigi
                # icin fazladan arguman $args'a DUSMEZ, dogrudan istisna olur.
                # Olcum (gercek fonksiyon dot-source edilip cagrildi):
                #   ParameterBindingException:
                #   "A parameter cannot be found that matches parameter name 'Resolution'."
                # Yani [12] maddesi HER SECILDIGINDE kiriliyordu.
                # 5000 degeri 100-nanosaniye birimiydi; fonksiyon MILISANIYE
                # bekler ve donusumu kendisi yapar (0.5 ms = 5000 birim), bu da
                # satir 33'teki "0.500ms" etiketiyle birebir ortusur.
                Set-KaanTimerResolutionNt -DesiredResolutionMs 0.5 -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "16" {
                # [12]'nin geri alinmasi hicbir menuden cagrilamiyordu. Kilit bu surece aittir ve
                # KaanUtil kapaninca kendiliginden duser; bu secenek onu oturum acikken birakir.
                $timerUndo = Restore-KaanTimerResolutionNt -DryRun:$sync.DryRun
                Write-Host ("`n  {0}" -f $timerUndo.Message) -ForegroundColor $(if (Test-KaanActionFailed $timerUndo) { 'Red' } else { 'Green' })
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "17" {
                # Salt okunur: Win32_DeviceGuard'i okur ve paneli kendisi cizer. Hicbir menuden,
                # butondan veya config girdisinden cagrilamiyordu.
                Get-KaanVbsHvciStatus | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "13" {
                Write-Host "`n  Donanım zamanlayıcı jitter analizi yapılıyor (QPC / 100 örnek)..." -ForegroundColor Cyan
                $metrics = Get-KaanHardwareLatencyMetrics -Samples 100 -DryRun:$sync.DryRun
                if ($metrics) {
                    Write-Host ""
                    Write-Host ("   Çözünürlük     : {0} ms" -f $metrics.ResolutionMs) -ForegroundColor Gray
                    Write-Host ("   Ortalama Jitter: {0} µs" -f $metrics.AvgJitterMicroSec) -ForegroundColor Gray
                    Write-Host ("   Min / Max      : {0} µs / {1} µs" -f $metrics.MinJitterMicroSec, $metrics.MaxJitterMicroSec) -ForegroundColor Gray
                    Write-Host ("   Kararlılık     : {0}" -f $metrics.StabilityRating) -ForegroundColor Green
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "14" {
                Write-Host "`n  Masaüstü kısayol temizliği:" -ForegroundColor Cyan
                Write-Host "  [1] Mevcut masaüstü kısayollarının anlık görüntüsünü kaydet (Snapshot)" -ForegroundColor White
                Write-Host "  [2] Kaydedilen anlık görüntüden SONRA oluşan yeni kısayolları temizle" -ForegroundColor White
                $sub = Read-Host "  Seçiminiz [1/2]"
                if ($sub -eq "1") {
                    Invoke-KaanDesktopCleanup -Snapshot -DryRun:$sync.DryRun
                } elseif ($sub -eq "2") {
                    Invoke-KaanDesktopCleanup -RemoveNew -DryRun:$sync.DryRun
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "15" {
                $gamePath = Read-Host "`n  Hedef Crysis / CryEngine oyun dizini (boş bırakılırsa simüle/varsayılan)"
                Invoke-KaanCrysisEngineTweak -TargetGamePath $gamePath -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }

            "D" {
                $sync.DryRun = -not $sync.DryRun
                Write-Host "`n  DryRun Modu: $(if ($sync.DryRun) { 'AKTIF (Simulasyon)' } else { 'DEVRE DISI (Gercek Islem)' })" -ForegroundColor $(if ($sync.DryRun) { 'Yellow' } else { 'Green' })
                Start-Sleep -Seconds 1
            }

            default {
                Write-Warning "Gecersiz secim! Lutfen gecerli bir secenek giriniz."
                Start-Sleep -Seconds 1
            }
        }
    }
}
