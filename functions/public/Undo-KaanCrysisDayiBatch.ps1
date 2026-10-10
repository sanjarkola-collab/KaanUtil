function Undo-KaanCrysisDayiBatch {
    <#
    .SYNOPSIS
        Invoke-KaanCrysisDayiBatch'in uyguladigi yedi adimi ters sirada geri alir.
    .DESCRIPTION
        Her adim kendi durum kaydindan geri yuklenir (gecikme, BCD, DNS, hosts, ASR, AI/telemetri,
        GoodbyeDPI, CPU parking ve guc plani). Bir adimin basarisiz olmasi digerlerini durdurmaz;
        basarisiz adimlar sonda listelenir ve sonuc $false olur.

        ASR: toplu is Invoke-KaanEndpointHardening'i parametresiz cagirir, yani yalniz o
        fonksiyonun varsayilan dokuz kuralini uygular ve LSA'ya dokunmaz. Geri alma da yalniz bu
        dokuz kurali geri yukler (-DisableLsaProtection:$false); baska bir ayarin actigi LSA
        korumasi yerinde kalir.
    .PARAMETER DryRun
        Sistemi degistirmeden yapilacaklari bildirir.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    # Invoke-KaanEndpointHardening's default -AsrRuleKeys (the rules the batch applies); a Pester
    # test keeps the two lists equal
    $batchAsrRuleKeys = @(
        "BlockVulnerableSignedDrivers", "BlockLsassCredentialTheft", "BlockWmiPersistence",
        "BlockObfuscatedScripts", "BlockScriptDownloadedExe", "BlockAdvancedRansomware",
        "BlockOfficeChildProcesses", "BlockOfficeExecutableContent", "BlockEmailExecutableContent"
    )

    $failures = [System.Collections.Generic.List[string]]::new()
    $runStep = {
        param([string]$Label, [scriptblock]$Operation)
        try {
            $stepResult = & $Operation
            if (Test-KaanActionFailed $stepResult) {
                $failures.Add($Label)
                Write-KaanUiLog -Level "WARN" -Component "CrysisDayi" -Message "Geri alma adimi basarisiz: $Label"
            }
        } catch {
            $failures.Add($Label)
            Write-KaanUiLog -Level "WARN" -Component "CrysisDayi" -Message "Geri alma adimi hata verdi ($Label): $($_.Exception.Message)"
        }
    }

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host "   CRYSISDAYI GERI ALMA: YEDI ADIM TERS SIRADA ONCEKI DURUMA       " -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan
    if ($isDryRun) {
        Write-Host " [DryRun] Simulasyon modu aktif - sistem ayarlarina dokunulmayacak.`n" -ForegroundColor DarkGray
    }
    Write-KaanUiLog -Level "INFO" -Component "CrysisDayi" -Message "CrysisDayi geri alma zinciri baslatiliyor (DryRun=$isDryRun)..."

    # Order: the plan first, then CPU parking. Restore-KaanCpuParking imports the original plan's
    # .pow backup as a new copy and activates it, so the copy with the original parking values ends
    # up active. In the other order the plan restore would reactivate the plan whose parking values
    # Disable-KaanCpuParking changed in place.
    Write-Host "`n[1/7] Guc plani ve CPU parking geri yukleniyor..." -ForegroundColor Yellow
    & $runStep "Guc plani" { Restore-KaanPowerPlan -DryRun:$isDryRun }
    & $runStep "CPU parking" { Restore-KaanCpuParking -DryRun:$isDryRun }

    Write-Host "`n[2/7] GoodbyeDPI servisi ve VPN Guard kaldiriliyor..." -ForegroundColor Yellow
    & $runStep "VPN Guard" { Unregister-KaanVpnGuard -DryRun:$isDryRun }
    & $runStep "GoodbyeDPI" { Remove-KaanGoodbyeDpi -DryRun:$isDryRun }

    Write-Host "`n[3/7] Telemetri, reklam ve AI ayarlari geri aliniyor..." -ForegroundColor Yellow
    foreach ($tweakId in @("DisableWidgets", "DisableBingSearch", "DisableWin11Ads", "DisableTelemetry")) {
        & $runStep $tweakId { Undo-KaanTweak -TweakId $tweakId -DryRun:$isDryRun }
    }
    & $runStep "AI debloat" { Undo-KaanAiDebloat -DryRun:$isDryRun }

    Write-Host "`n[4/7] Defender ASR kurallari onceki durumuna donduruluyor..." -ForegroundColor Yellow
    & $runStep "Defender ASR" { Undo-KaanEndpointHardening -AsrRuleKeys $batchAsrRuleKeys -DisableLsaProtection:$false -DryRun:$isDryRun }

    Write-Host "`n[5/7] Hosts kalkani kaldiriliyor..." -ForegroundColor Yellow
    & $runStep "Hosts kalkani" { Set-KaanHostsShield -Variant "Base" -Undo -DryRun:$isDryRun }

    Write-Host "`n[6/7] Kayitli DNS/DoH durumu geri yukleniyor..." -ForegroundColor Yellow
    & $runStep "DNS ve DoH" { Restore-KaanDnsState -DryRun:$isDryRun }

    Write-Host "`n[7/7] Gecikme, TCP, NIC ve zamanlayici/BCD ayarlari geri aliniyor..." -ForegroundColor Yellow
    # Only with a KaanUtil record: without one the restore resets BCD to Windows defaults and would
    # erase values the user set by hand (a batch run by an older build saved none)
    & $runStep "Zamanlayici/BCD" {
        if (-not (Test-KaanTimerBcdRecord)) {
            Write-KaanUiLog -Level "INFO" -Component "CrysisDayi" -Message "Zamanlayici/BCD icin KaanUtil kaydi yok; atlandi."
            return $true
        }
        Restore-KaanTimerResolutionBcd -DryRun:$isDryRun
    }
    & $runStep "TCP genel ayarlari" { Set-KaanTcpGlobalTuning -Undo -DryRun:$isDryRun }
    & $runStep "NIC gecikme ayarlari" { Set-KaanNicLatencyTuning -Undo -DryRun:$isDryRun }
    & $runStep "Oyun gecikmesi/MMCSS" { Undo-KaanGamingLatency -DryRun:$isDryRun }

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    if ($failures.Count -gt 0) {
        Write-Host " [UYARI] Geri alma kismen tamamlandi. Eksik adimlar: $($failures -join ', ')" -ForegroundColor Yellow
        Write-KaanUiLog -Level "WARN" -Component "CrysisDayi" -Message "CrysisDayi geri alma kismen tamamlandi; eksik adimlar: $($failures -join ', ')"
        Write-Host "====================================================================`n" -ForegroundColor Cyan
        return $false
    }
    Write-Host " [OK] CRYSISDAYI AYARLARI ONCEKI DURUMLARINA DONDURULDU" -ForegroundColor Green
    Write-Host "====================================================================`n" -ForegroundColor Cyan
    Write-KaanUiLog -Level "SUCCESS" -Component "CrysisDayi" -Message "CrysisDayi geri alma zinciri tamamlandi."
    return $true
}
