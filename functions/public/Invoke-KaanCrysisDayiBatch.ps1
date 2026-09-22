function Invoke-KaanCrysisDayiBatch {
    <#
    .SYNOPSIS
        CrysisDayi: Tum optimizasyon, zero-ping ve guvenlik ayarlarini tek tikla uygular.
    .DESCRIPTION
        1. E-Spor Sıfır-Gecikme & Nagle İptali (TcpAckFrequency=1, TCPNoDelay=1, MMCSS E-Sport)
        2. 0.500ms Donanım Zamanlayıcısı (Platform Tick & Dynamic Tick Devre Dışı)
        3. NextDNS DoH Güvenli DNS (23eaec)
        4. StevenBlack 100k+ Hosts Kalkanı
        5. Defender ASR Kuralları & LSA RunAsPPL
        6. Telemetri Kapatma, Gizlilik & AI Recall Debloat
        7. GoodbyeDPI & VPN Guard Entegrasyonu
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host "   ⚡ CRYSISDAYI: FULL OPTIMIZASYON, ZERO-PING & GUVENLIK MOTORU    " -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan
    if ($isDryRun) {
        Write-Host " [DryRun] Simulasyon modu aktif - sistem ayarlarina dokunulmayacak.`n" -ForegroundColor DarkGray
    }

    Write-KaanUiLog -Level "INFO" -Component "CrysisDayi" -Message "CrysisDayi tam paket optimizasyon zinciri baslatiliyor..."

    # 1. E-Spor Sıfır-Gecikme ve MMCSS Oyun Önceliği
    Write-Host "`n[1/7] E-Spor Sifir-Gecikme & MMCSS GPU Onceligi Uygulaniyor..." -ForegroundColor Yellow
    try {
        Set-KaanGamingLatency -DryRun:$isDryRun
        Set-KaanNicLatencyTuning -DryRun:$isDryRun
        Set-KaanTcpGlobalTuning -DryRun:$isDryRun
        Set-KaanTimerResolutionBcd -DryRun:$isDryRun
        Write-Host " -> [OK] Zero-Ping, Nagle Iptali ve 0.500ms Timer ayarlandi." -ForegroundColor Green
    } catch {
        Write-Warning "Gecikme optimizasyonunda uyari: $($_.Exception.Message)"
    }

    # 2. NextDNS DoH ve Bagdastirici Guvenligi
    Write-Host "`n[2/7] NextDNS DoH (23eaec) ve Guvenli DNS Uygulaniyor..." -ForegroundColor Yellow
    try {
        Set-KaanNextDnsDoH -ProfileId "23eaec" -DoHPolicy 2 -AllowFallbackToUdp $true -SaveState -DryRun:$isDryRun
        Write-Host " -> [OK] NextDNS DoH aktif." -ForegroundColor Green
    } catch {
        Write-Warning "DNS yapilandirmasinda uyari: $($_.Exception.Message)"
    }

    # 3. StevenBlack 100k+ Hosts Reklam & Telemetri Kalkani
    Write-Host "`n[3/7] StevenBlack 100.000+ Hosts Kalkani Kuruluyor..." -ForegroundColor Yellow
    try {
        Set-KaanHostsShield -Variant "Base" -DryRun:$isDryRun
        Write-Host " -> [OK] Hosts kalkani etkinlestirildi." -ForegroundColor Green
    } catch {
        Write-Warning "Hosts kalkani uyarisi: $($_.Exception.Message)"
    }

    # 4. Defender ASR Kurallari & LSA Korumasi
    Write-Host "`n[4/7] 19 Defender ASR Kurali & LSA RunAsPPL Sertlestirmesi..." -ForegroundColor Yellow
    try {
        Invoke-KaanEndpointHardening -DryRun:$isDryRun
        Write-Host " -> [OK] Uç nokta guvenlik kurallari aktif." -ForegroundColor Green
    } catch {
        Write-Warning "ASR/LSA sertlestirmesinde uyari: $($_.Exception.Message)"
    }

    # 5. Telemetri Kapatma & Windows AI Recall Debloat
    Write-Host "`n[5/7] Telemetri Kapatma & Windows AI Recall Debloat..." -ForegroundColor Yellow
    try {
        Invoke-KaanAiDebloat -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableTelemetry" -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableWin11Ads" -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableBingSearch" -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableWidgets" -DryRun:$isDryRun
        Write-Host " -> [OK] Telemetri ve AI debloat tamamlandi." -ForegroundColor Green
    } catch {
        Write-Warning "Debloat isleminde uyari: $($_.Exception.Message)"
    }

    # 6. GoodbyeDPI & VPN Guard
    Write-Host "`n[6/7] GoodbyeDPI Servisi & VPN Guard Entegrasyonu..." -ForegroundColor Yellow
    try {
        Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$isDryRun
        Write-Host " -> [OK] GoodbyeDPI ve VPN Guard aktif." -ForegroundColor Green
    } catch {
        Write-Warning "GoodbyeDPI uyarisi: $($_.Exception.Message)"
    }

    # 7. Donanim Guc Plani ve CPU Parking
    Write-Host "`n[7/7] CPU Core Unparking & Nihai Performans Guc Plani..." -ForegroundColor Yellow
    try {
        Disable-KaanCpuParking -DryRun:$isDryRun
        Set-KaanUltimatePowerPlan -DryRun:$isDryRun
        Write-Host " -> [OK] CPU Unparking ve Guc Plani ayarlandi." -ForegroundColor Green
    } catch {
        Write-Warning "Guc plani uyarisi: $($_.Exception.Message)"
    }

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host " [OK] CRYSISDAYI TUM OPTIMIZASYON VE GUVENLIK PAKETI TAMAMLANDI!   " -ForegroundColor Green
    Write-Host "====================================================================`n" -ForegroundColor Cyan
    Write-KaanUiLog -Level "SUCCESS" -Component "CrysisDayi" -Message "CrysisDayi tam paket basariyla uygulandi!"
    return $true
}
