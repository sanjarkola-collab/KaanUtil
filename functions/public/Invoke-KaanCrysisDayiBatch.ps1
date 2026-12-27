function Invoke-KaanCrysisDayiBatch {
    <#
    .SYNOPSIS
        CrysisDayi: Tum optimizasyon, zero-ping ve guvenlik ayarlarini tek tikla uygular.
    .DESCRIPTION
        1. MMCSS, NIC Gecikme, TCP & GlobalTimerResolutionRequests Optimizasyonu
        2. Cloudflare DoH Güvenli DNS (1.1.1.1)
        3. StevenBlack Hosts Kalkanı
        4. 9 Temel Defender ASR Kuralı
        5. Telemetri Kapatma, Gizlilik & AI Recall Debloat
        6. GoodbyeDPI & VPN Guard Entegrasyonu
        7. CPU Core Unparking & Donanım Uyumlu Güç Planı
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host "   ⚡ CRYSISDAYI: FULL OPTIMIZASYON, GECIKME & GUVENLIK MOTORU     " -ForegroundColor Cyan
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

    # 1. MMCSS, NIC Gecikme, TCP ve Zamanlayici Optimizasyonu
    Write-Host "`n[1/7] MMCSS GPU Onceligi, NIC, TCP ve Zamanlayici Ayarlari Uygulaniyor..." -ForegroundColor Yellow
    & $runStep "Gecikme optimizasyonu" "MMCSS, NIC, TCP ve Zamanlayici (Timer) ayarlari uygulandi." {
        Set-KaanGamingLatency -DryRun:$isDryRun
        Set-KaanNicLatencyTuning -DryRun:$isDryRun
        Set-KaanTcpGlobalTuning -DryRun:$isDryRun
        Set-KaanTimerResolutionBcd -DryRun:$isDryRun
    }

    # 2. NextDNS DoH ve Bagdastirici Guvenligi
    Write-Host "`n[2/7] NextDNS DoH ve Guvenli DNS Uygulaniyor..." -ForegroundColor Yellow
    & $runStep "NextDNS DoH" "NextDNS DoH aktif." {
        $nextProfile = $env:KAANUTIL_NEXTDNS_PROFILE_ID
        if ([string]::IsNullOrWhiteSpace($nextProfile) -and (Get-Command -Name 'Get-KaanNextDnsConfig' -ErrorAction SilentlyContinue)) {
            $nextProfile = (Get-KaanNextDnsConfig).ProfileId
        }
        $isUnattended = ($null -ne $sync -and $sync.Unattended -eq $true)
        if (-not $isDryRun -and $isUnattended -and [string]::IsNullOrWhiteSpace($nextProfile)) {
            Write-KaanUiLog -Level "INFO" -Component "CrysisDayi" -Message "NextDNS Profil ID tanimli olmadigindan katilimsiz kipte DNS adimi atlandi."
            $true
        } else {
            Set-KaanNextDnsDoH -Provider "NextDNS" -DoHPolicy 2 -AllowFallbackToUdp $true -SaveState -DryRun:$isDryRun
        }
    }

    # 3. StevenBlack 100k+ Hosts Reklam & Telemetri Kalkani
    Write-Host "`n[3/7] StevenBlack 100.000+ Hosts Kalkani Kuruluyor..." -ForegroundColor Yellow
    & $runStep "Hosts kalkani" "Hosts kalkani etkinlestirildi." {
        Set-KaanHostsShield -Variant "Base" -DryRun:$isDryRun
    }

    # 4. Defender ASR Kurallari (9 Varsayilan Kural)
    Write-Host "`n[4/7] 9 Temel Defender ASR Kurali Sertlestirmesi..." -ForegroundColor Yellow
    & $runStep "ASR sertlestirmesi" "9 temel Defender ASR kurali aktif." {
        Invoke-KaanEndpointHardening -DryRun:$isDryRun
    }

    # 5. Telemetri Kapatma & Windows AI Recall Debloat
    Write-Host "`n[5/7] Telemetri Kapatma & Windows AI Recall Debloat..." -ForegroundColor Yellow
    & $runStep "Telemetri ve AI debloat" "Telemetri ve AI debloat tamamlandi." {
        Invoke-KaanAiDebloat -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableTelemetry" -DryRun:$isDryRun
        Invoke-KaanTweak -TweakId "DisableWin11Ads" -DryRun:$isDryRun
    }

    # 6. GoodbyeDPI & VPN Guard
    Write-Host "`n[6/7] GoodbyeDPI Servisi & VPN Guard Entegrasyonu..." -ForegroundColor Yellow
    & $runStep "GoodbyeDPI ve VPN Guard" "GoodbyeDPI ve VPN Guard aktif." {
        Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$isDryRun
    }

    # 7. Donanim Guc Plani ve CPU Parking (Laptop & Cift-CCD X3D & Hibrit Korumali)
    Write-Host "`n[7/7] CPU Core Unparking & Donanim Uyumlu Guc Plani..." -ForegroundColor Yellow
    & $runStep "CPU parking ve guc plani" "CPU Unparking ve Guc Plani adimlari tamamlandi." {
        $sysProf = $null
        if (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) {
            try { $sysProf = Get-KaanSystemProfile } catch { $sysProf = $null }
        }
        $allowCpuUnpark = $true
        $cpuSkipReason = ""
        if (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) {
            $cpuEntry = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.crysistweaks -and $sync.configs.crysistweaks.PSObject.Properties['WPFTweaksDisableCpuParking']) {
                $sync.configs.crysistweaks.WPFTweaksDisableCpuParking
            } else {
                [pscustomobject]@{ RequiredChassis = @('Desktop'); ExcludedCpuTraits = @('IntelHybrid', 'NonHtHybrid', 'AmdX3dDualCcd') }
            }
            $cpuCompat = Test-KaanTweakOsCompatibility -TweakEntry $cpuEntry -TweakKey 'WPFTweaksDisableCpuParking' -SystemProfile $sysProf
            if ($null -ne $cpuCompat -and ($cpuCompat.IsConditionBlocked -eq $true -or $cpuCompat.IsCompatible -eq $false)) {
                $allowCpuUnpark = $false
                $cpuSkipReason = [string]$cpuCompat.Reason
            }
        }
        if ($allowCpuUnpark -and $null -ne $sysProf) {
            $isLaptop = ($null -ne $sysProf.Chassis -and [string]$sysProf.Chassis.DeviceKind -eq 'Laptop')
            $isHybrid = ($null -ne $sysProf.CPU -and ([bool]$sysProf.CPU.IsIntelHybrid -or [bool]$sysProf.CPU.IsNonHtHybrid))
            $isDualX3d = ($null -ne $sysProf.CPU -and [bool]$sysProf.CPU.IsAmdX3dDualCcd)
            if ($isLaptop -or $isHybrid -or $isDualX3d) {
                $allowCpuUnpark = $false
                $traits = @()
                if ($isLaptop) { $traits += 'Laptop' }
                if ($isHybrid) { $traits += 'IntelHybrid/NonHtHybrid' }
                if ($isDualX3d) { $traits += 'AmdX3dDualCcd' }
                $cpuSkipReason = "Donanim profili ($($traits -join ', ')) nedeniyle Thread Director / V-Cache / pil korumasi icin atlandi."
            }
        }
        if ($allowCpuUnpark) {
            Disable-KaanCpuParking -DryRun:$isDryRun
        } else {
            Write-KaanUiLog -Level "INFO" -Component "CrysisDayi" -Message "CPU core unparking atlandi: $cpuSkipReason"
            $true
        }
        $allowUltPerf = $true
        if (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) {
            $ultEntry = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks -and $sync.configs.tweaks.PSObject.Properties['WPFAddUltPerf']) {
                $sync.configs.tweaks.WPFAddUltPerf
            } else {
                [pscustomobject]@{ RequiredChassis = @('Desktop'); ExcludedCpuTraits = @('AmdX3dDualCcd') }
            }
            $compat = Test-KaanTweakOsCompatibility -TweakEntry $ultEntry -TweakKey 'WPFAddUltPerf' -SystemProfile $sysProf
            if ($null -ne $compat -and ($compat.IsConditionBlocked -eq $true -or $compat.IsCompatible -eq $false)) {
                $allowUltPerf = $false
                Write-KaanUiLog -Level "INFO" -Component "CrysisDayi" -Message "Nihai Performans guc plani atlandi: $($compat.Reason)"
            }
        }
        if ($allowUltPerf) {
            Set-KaanUltimatePowerPlan -DryRun:$isDryRun
        } else {
            $true
        }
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
