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

    # Each handler reports failure as $false or a result object rather than throwing. Their output
    # used to fall through unread while every step printed [OK] and the run ended "basariyla".
    $failedSteps = [System.Collections.Generic.List[string]]::new()
    $runStep = {
        param([string]$Name, [string]$Done, [scriptblock]$Body)
        try {
            if (Test-KaanActionFailed @(& $Body)) {
                $failedSteps.Add($Name)
                Write-Host " -> [HATA] $Name tamamlanamadi; ayrinti icin gunluge bakin." -ForegroundColor Red
            } else {
                Write-Host " -> [OK] $Done" -ForegroundColor Green
            }
        } catch {
            $failedSteps.Add($Name)
            Write-Warning "$Name uyarisi: $($_.Exception.Message)"
        }
    }

    # 1. E-Spor Sıfır-Gecikme ve MMCSS Oyun Önceliği
    Write-Host "`n[1/7] E-Spor Sifir-Gecikme & MMCSS GPU Onceligi Uygulaniyor..." -ForegroundColor Yellow
    & $runStep "Gecikme optimizasyonu" "Zero-Ping, Nagle Iptali ve 0.500ms Timer ayarlandi." {
        Set-KaanGamingLatency -DryRun:$isDryRun
        Set-KaanNicLatencyTuning -DryRun:$isDryRun
        Set-KaanTcpGlobalTuning -DryRun:$isDryRun
        Set-KaanTimerResolutionBcd -DryRun:$isDryRun
    }

    # 2. NextDNS DoH ve Bagdastirici Guvenligi
    Write-Host "`n[2/7] NextDNS DoH (23eaec) ve Guvenli DNS Uygulaniyor..." -ForegroundColor Yellow
    & $runStep "NextDNS DoH" "NextDNS DoH aktif." {
        Set-KaanNextDnsDoH -ProfileId "23eaec" -DoHPolicy 2 -AllowFallbackToUdp $true -SaveState -DryRun:$isDryRun
    }

    # 3. StevenBlack 100k+ Hosts Reklam & Telemetri Kalkani
    Write-Host "`n[3/7] StevenBlack 100.000+ Hosts Kalkani Kuruluyor..." -ForegroundColor Yellow
    & $runStep "Hosts kalkani" "Hosts kalkani etkinlestirildi." {
        Set-KaanHostsShield -Variant "Base" -DryRun:$isDryRun
    }

    # 4. Defender ASR Kurallari & LSA Korumasi
    Write-Host "`n[4/7] 19 Defender ASR Kurali & LSA RunAsPPL Sertlestirmesi..." -ForegroundColor Yellow
    & $runStep "ASR/LSA sertlestirmesi" "Uç nokta guvenlik kurallari aktif." {
        Invoke-KaanEndpointHardening -DryRun:$isDryRun
    }

    # 5. Telemetri Kapatma & Windows AI Recall Debloat
    Write-Host "`n[5/7] Telemetri Kapatma & Windows AI Recall Debloat..." -ForegroundColor Yellow
    & $runStep "Telemetri ve AI debloat" "Telemetri ve AI debloat tamamlandi." {
        Invoke-KaanAiDebloat -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableTelemetry" -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableWin11Ads" -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableBingSearch" -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableWidgets" -DryRun:$isDryRun
    }

    # 6. GoodbyeDPI & VPN Guard
    Write-Host "`n[6/7] GoodbyeDPI Servisi & VPN Guard Entegrasyonu..." -ForegroundColor Yellow
    & $runStep "GoodbyeDPI ve VPN Guard" "GoodbyeDPI ve VPN Guard aktif." {
        Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$isDryRun
    }

    # 7. Donanim Guc Plani ve CPU Parking
    Write-Host "`n[7/7] CPU Core Unparking & Nihai Performans Guc Plani..." -ForegroundColor Yellow
    & $runStep "CPU parking ve guc plani" "CPU Unparking ve Guc Plani ayarlandi." {
        Disable-KaanCpuParking -DryRun:$isDryRun
        Set-KaanUltimatePowerPlan -DryRun:$isDryRun
    }

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    if ($failedSteps.Count -gt 0) {
        Write-Host " [!] CRYSISDAYI PAKETI EKSIK TAMAMLANDI: $($failedSteps -join ', ')" -ForegroundColor Yellow
        Write-Host "====================================================================`n" -ForegroundColor Cyan
        Write-KaanUiLog -Level "WARN" -Component "CrysisDayi" -Message "CrysisDayi paketi eksik tamamlandi; basarisiz adimlar: $($failedSteps -join ', ')"
        return $false
    }
    Write-Host " [OK] CRYSISDAYI TUM OPTIMIZASYON VE GUVENLIK PAKETI TAMAMLANDI!   " -ForegroundColor Green
    Write-Host "====================================================================`n" -ForegroundColor Cyan
    Write-KaanUiLog -Level "SUCCESS" -Component "CrysisDayi" -Message "CrysisDayi tam paket basariyla uygulandi!"
    return $true
}
