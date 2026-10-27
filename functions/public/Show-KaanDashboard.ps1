function Show-KaanDashboard {
    <#
    .SYNOPSIS
        Terminal üzerinde tam sistem durumu, güvenlik skoru, DoH, açık dinleyiciler ve çekirdek gecikme analizi gösterir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "Sistem Durumu ve Canlı Tanı Panosu"

    # Güvenlik ve Donanım Analizi
    $dash = Get-KaanSecurityDashboard
    $score = $dash.SecurityScore
    $cpStatus = Get-KaanCpuParkingStatus
    $msiList = @(Get-KaanMsiDeviceList -ShowAll:$false)
    $msiEnabledCount = @($msiList | Where-Object { $_.MSI -eq 'Enabled' }).Count

    Write-Host "  SISTEM GUVENLIK & OPTIMIZASYON PANOSU" -ForegroundColor Cyan
    Write-Host "  GÜVENLİK PUANI: " -NoNewline -ForegroundColor Cyan
    Write-Host "$score / 100" -ForegroundColor $(if ($score -ge 80) { "Green" } elseif ($score -ge 60) { "Yellow" } else { "Red" })
    Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

    Write-Host "  [SİSTEM BİLGİSİ]" -ForegroundColor White
    Write-Host "  - İşletim Sistemi     : $([System.Environment]::OSVersion.VersionString) ($env:PROCESSOR_ARCHITECTURE)" -ForegroundColor Gray
    Write-Host "  - Secure Boot / TPM   : $(if ($dash.SecureBoot) { 'ETKİN' } else { 'KAPALI' }) / $(if ($dash.TpmReady) { 'HAZIR' } else { 'YOK/DEVRE DIŞI' })" -ForegroundColor $(if ($dash.SecureBoot -and $dash.TpmReady) { "Green" } else { "Yellow" })
    Write-Host "  - VBS / HVCI Bellek   : $(if ($dash.VbsRunning) { 'ETKİN' } else { 'KAPALI' }) / $(if ($dash.HvciRunning) { 'ÇALIŞIYOR' } else { 'KAPALI' })" -ForegroundColor $(if ($dash.VbsRunning -and $dash.HvciRunning) { "Green" } else { "Yellow" })
    Write-Host "  - LSA Koruması        : $(if ($dash.LsaProtection) { 'ETKİN (RunAsPPL)' } else { 'DEVRE DIŞI' })" -ForegroundColor $(if ($dash.LsaProtection) { "Green" } else { "Red" })
    Write-Host "  - Defender ASR        : $($dash.AsrRulesActiveCount) Aktif Kural" -ForegroundColor $(if ($dash.AsrRulesActiveCount -gt 0) { "Green" } else { "Yellow" })
    Write-Host "  - Şifreli DoH DNS     : $(if ($dash.DoHActive) { 'ETKİN (NextDNS / Cloudflare)' } else { 'YAPILANDIRILMAMIS' })" -ForegroundColor $(if ($dash.DoHActive) { "Green" } else { "Yellow" })

    Write-Host "`n  [ÇEKİRDEK & GECİKME MOTORU]" -ForegroundColor White
    Write-Host "  - CPU Core Parking    : $(if ($cpStatus.ParkingDisabled) { 'KAPALI (%100 Min Cores - Maksimum Performans)' } else { 'AÇIK (Çekirdekler Uyuyabilir)' })" -ForegroundColor $(if ($cpStatus.ParkingDisabled) { "Green" } else { "Yellow" })
    Write-Host "  - MSI Aygıt Durumu    : $msiEnabledCount / $($msiList.Count) Aygıt MSI Modunda (GPU/NIC/USB)" -ForegroundColor $(if ($msiEnabledCount -gt 0) { "Green" } else { "Yellow" })

    # Ping Ölçümü
    Write-Host "`n  [CANLI AĞ GECİKME TESTİ]" -ForegroundColor Cyan
    $testHosts = @("1.1.1.1", "8.8.8.8", "45.90.28.0")
    foreach ($th in $testHosts) {
        try {
            $ping = New-Object System.Net.NetworkInformation.Ping
            $reply = $ping.Send($th, 1000)
            if ($reply.Status -eq "Success") {
                Write-Host ("     -> {0,-15} : {1,3} ms" -f $th, $reply.RoundtripTime) -ForegroundColor Green
            } else {
                Write-Host ("     -> {0,-15} : Zaman Asimi" -f $th) -ForegroundColor Red
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "Dashboard" -Message "Ping olcumu basarisiz ($th): $($_.Exception.Message)" }
    }

    # Açık Portlar (İlk 6 Dinleyici)
    Write-Host "`n  [AÇIK TCP DİNLEYİCİLERİ]" -ForegroundColor Cyan
    try {
        $listeners = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Select-Object -First 6 LocalAddress, LocalPort, OwningProcess
        foreach ($l in $listeners) {
            Write-Host ("     -> Adres: {0,-16} Port: {1,-6} PID: {2}" -f $l.LocalAddress, $l.LocalPort, $l.OwningProcess) -ForegroundColor DarkCyan
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "Dashboard" -Message "Dinleyici portlari okunamadi: $($_.Exception.Message)" }

    Write-Host "`n-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host "  [1] HTML Formatında Raporu Masaüstüne Kaydet" -ForegroundColor Yellow
    Write-Host "  [2] Ağ & Düşük Gecikme Optimizasyonu Yap (NIC, MMCSS, TCP)" -ForegroundColor Yellow
    Write-Host "  [3] GPU & Ağ Kartı için MSI Modunu Aç (High Priority)" -ForegroundColor Yellow
    Write-Host "  [4] CPU Core Parking'i Kapat (%100 Performans)" -ForegroundColor Yellow
    Write-Host "  [5] MSI Modunu GERİ AL (ilk yedekteki aygıt ayarlarına dön)" -ForegroundColor DarkYellow
    Write-Host "  [6] CPU Core Parking'i GERİ AL (önceki güç planına dön)" -ForegroundColor DarkYellow
    Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
    Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Seçiminiz [0-6]"
        # $null (not ""): stdin is closed and no answer will come; leave instead of looping on it
        if ($null -eq $choice) { return }
        if ($choice -eq "0") {
            return
        } elseif ($choice -eq "1") {
            $rep = Export-KaanDiagnosticsReport
            Write-Host "`n  Rapor oluşturuldu: $rep" -ForegroundColor Green
            Read-Host "  Devam etmek için ENTER tuşuna basın..."
        } elseif ($choice -eq "2") {
            Optimize-KaanNetworkLatency -DryRun:$sync.DryRun | Out-Null
            Read-Host "  Devam etmek için ENTER tuşuna basın..."
        } elseif ($choice -eq "3") {
            Enable-KaanMsiMode -Priority "High" -DryRun:$sync.DryRun
            Read-Host "  Devam etmek için ENTER tuşuna basın..."
        } elseif ($choice -eq "4") {
            Disable-KaanCpuParking -DryRun:$sync.DryRun
            Read-Host "  Devam etmek için ENTER tuşuna basın..."
        } elseif ($choice -eq "5" -or $choice -eq "6") {
            # [3] and [4] had no way back from the console; these are the backup-based undos the
            # CrysisTweaks toggles use. Disable-KaanMsiMode is not one: it writes 0 on every device.
            $undoResult = if ($choice -eq "5") { Restore-KaanMsiMode -DryRun:$sync.DryRun } else { Restore-KaanCpuParking -DryRun:$sync.DryRun }
            if (Test-KaanActionFailed $undoResult) {
                Write-Host "`n  Geri alınamadı: yedek bulunamadı ya da geri yükleme başarısız oldu. Ayrıntı günlükte." -ForegroundColor Red
            } elseif ($null -ne $sync -and $sync.DryRun) {
                Write-Host "`n  [DryRun] Geri alma simüle edildi; sisteme yazılmadı." -ForegroundColor Yellow
            } else {
                Write-Host "`n  Önceki ayarlar geri yüklendi." -ForegroundColor Green
            }
            Read-Host "  Devam etmek için ENTER tuşuna basın..."
        }
    }
}
