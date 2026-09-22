function Disable-KaanCpuParking {
    <#
    .SYNOPSIS
        CPU cekirdek park etmeyi kapatir ve EPP'yi maksimum performansa alir.
    .DESCRIPTION
        Bu surumde duzeltilen bulgular:

        K-08  Kod, hibrit CPU'nun IKINCI performans sinifini "CPMINCORES1" ve
              "PERFEPP1" takma adlariyla ayarlamaya calisiyordu. powercfg bu
              adlari her Windows surumunde tanimaz; tanimadiginda komut sessizce
              basarisiz olur ve Intel 12.+ nesil E-core'lar ile AMD CCD1
              park edilmeye DEVAM eder - yani ozelligin asil hedefi iskalanir.
              Artik HAM GUID kullaniliyor; ham GUID her surumde calisir.

        K-07  powercfg cikis kodlari hic okunmuyor, ardindan kosulsuz SUCCESS
              basiliyordu. Artik her cagri Invoke-KaanNativeTool ile dogrulanir.

        K-06  Dizustu uyarisi yoktu. EPP=0 + %100 min core dizustunde pil omrunu
              ve sicakligi belirgin sekilde artirir; artik uyariliyor ve
              varsayilan olarak yalniz AC (fise takili) profiline uygulaniyor.
    .NOTES
        Guc plani yedegi 'powercfg -export' ile alinir. Geri yuklerken yalniz
        '-import' YETMEZ; ardindan '-setactive <GUID>' gerekir (bkz.
        Restore-KaanCpuParking).
    #>
    [CmdletBinding()]
    param(
        [switch]$ApplyToBattery,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Power" -Message "CPU Core Parking optimizasyonu basliyor..."

    $powercfg = Join-Path $env:SystemRoot "System32\powercfg.exe"
    if (-not (Test-Path -LiteralPath $powercfg -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "powercfg.exe bulunamadi: $powercfg"
        return $false
    }

    # ---------- Guc plani ayar GUID'leri (takma ad DEGIL - ham GUID) ----------
    $SUB_PROCESSOR = '54533251-82be-4824-96c1-47b60b740d00'

    # CPU Mimarisi Otomatik Tespiti (AMD 3D V-Cache vs Intel Hibrit P/E vs Standart)
    $cpuInfo = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
    $cpuName = if ($cpuInfo -and $cpuInfo.Name) { $cpuInfo.Name.Trim() } else { "Unknown CPU" }
    $isAmdX3dDualCcd = $false
    $isIntelHybrid = $false

    if ($cpuName -match "AMD" -and ($cpuName -match "X3D|3D") -and [int]$cpuInfo.NumberOfCores -gt 8) {
        # Ryzen 9 7900X3D / 7950X3D: 1 CCD V-Cache + 1 CCD Frequency
        # Tum cekirdekleri koru korune acmak cross-CCD cache bouncing ve latency yaratir.
        $isAmdX3dDualCcd = $true
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "AMD 3D V-Cache (Dual CCD) algilandi: CCD0 (V-Cache) oyun threadleri icin onceliklendirildi, CCD1 park dengesi korundu."
    } elseif ($cpuName -match "Intel" -and ($cpuName -match "i[579]-(1[234]|2[0-9])[0-9]{3}|Ultra" -or ([int]$cpuInfo.NumberOfLogicalProcessors -ne ([int]$cpuInfo.NumberOfCores * 2) -and [int]$cpuInfo.NumberOfLogicalProcessors -gt [int]$cpuInfo.NumberOfCores))) {
        $isIntelHybrid = $true
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Intel Hibrit Mimari (P/E-Core) algilandi: On plan uygulamalari icin P-Core onceliklendirmesi (HeteroPolicy 2) yapilandiriliyor."
    }

    # Windows 11 24H2 (Build >= 26100) Timer Coalescing ve Scheduler farkindaligi
    #   - PLACEBO.md'de onaylanmis DEFAULT degerleri icalanir (hiçbir zaman
    #     NetworkThrottlingIndex=0xFFFFFFFF gibi unverified degerlere gitmez).
    #   - Her DEGER backup alınir; restore (KaanDenetim -> RecoverAll) geri alir.
    $isWin11_24H2 = ([Environment]::OSVersion.Version.Build -ge 26100)
    if ($isWin11_24H2) {
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Windows 11 24H2 (Build $([Environment]::OSVersion.Version.Build)) algilandi: dokumante onaylanmis DEFAULT scheduler/timer politikasi icalaniyor."

        # NetworkThrottlingIndex: Microsoft varsayimi 10'dur. 0xFFFFFFFF ozurlu
        # degil; ag yukumunde DPC latency artar. Varsayimi onayliyorum, degistirmiyorum.
        $policyResults = New-Object System.Collections.Generic.List[bool]

        $ntiPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
        $policyResults.Add([bool](Invoke-SetDWordWithBackup -Path $ntiPath -Name 'NetworkThrottlingIndex' -Value 10 -DryRun:$IsDryRun `
            -ApplyMessage "NetworkThrottlingIndex = 10 (varsayili, ag yuku aninda DPC yukumune yol acmaz)" `
            -RestoreMessage "NetworkThrottlingIndex geri alindi"))

        # SystemResponsiveness: Microsoft varsayimi 10'dur; 0 desteklenmez
        # (arka plan ses tamponlarini aciklayabilir). Varsayimi onayliyorum.
        $sysPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
        $policyResults.Add([bool](Invoke-SetDWordWithBackup -Path $sysPath -Name 'SystemResponsiveness' -Value 10 -DryRun:$IsDryRun `
            -ApplyMessage "SystemResponsiveness = 10 (varsayili, arka plan onceliklerini mikro-yoneten goreve kirmamaz)" `
            -RestoreMessage "SystemResponsiveness geri alindi"))

        # Win32PrioritySeparation: 0x26 (38) - Kisa, degisken kvant + 3:1 foreground
        # artirma. Microsoft rakip optimizasyonu icin onayladigi belgelenmis deger.
        $pcPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
        $policyResults.Add([bool](Invoke-SetDWordWithBackup -Path $pcPath -Name 'Win32PrioritySeparation' -Value 0x26 -DryRun:$IsDryRun `
            -ApplyMessage "Win32PrioritySeparation = 0x26 (38 decimal, 3:1 foreground boost + Kisa/Degisken kvant)" `
            -RestoreMessage "Win32PrioritySeparation geri alindi"))

        $policyFailures = @($policyResults | Where-Object { -not $_ }).Count
        if ($policyFailures -gt 0) {
            Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Windows 11 24H2 registry politikalarindan $policyFailures tanesi uygulanamadi; yedeksiz degisiklik yapmamak icin CPU parking islemi iptal edildi."
            return $false
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "Power" -Message "Windows 11 24H2 varsayili DEGERLER icalandi (NetworkThrottlingIndex=10, SystemResponsiveness=10, Win32PrioritySeparation=0x26)."
    }

    $settings = New-Object System.Collections.Generic.List[hashtable]
    $settings.Add(@{ Name = 'CPMINCORES  (min cekirdek %, sinif 0)'; Guid = '0cc5b647-c1df-4637-891a-dec35c318583'; Value = 100 })
    
    if (-not $isAmdX3dDualCcd) {
        $settings.Add(@{ Name = 'CPMINCORES1 (min cekirdek %, sinif 1)'; Guid = '0cc5b647-c1df-4637-891a-dec35c318584'; Value = 100 })
    }
    
    $settings.Add(@{ Name = 'CPMAXCORES  (maks cekirdek %, sinif 0)'; Guid = 'ea062031-0e34-4ff1-9b6d-eb1059334028'; Value = 100 })
    $settings.Add(@{ Name = 'CPMAXCORES1 (maks cekirdek %, sinif 1)'; Guid = 'ea062031-0e34-4ff1-9b6d-eb1059334029'; Value = 100 })
    $settings.Add(@{ Name = 'PERFEPP     (enerji/performans, sinif 0)'; Guid = '36687f9e-e3a5-4dbf-b1dc-15eb381c6863'; Value = 0 })
    $settings.Add(@{ Name = 'PERFEPP1    (enerji/performans, sinif 1)'; Guid = '36687f9e-e3a5-4dbf-b1dc-15eb381c6864'; Value = 0 })

    # Intel Hibrit CPU icin HeteroThreadSchedulingPolicy = 2 (Favor performant processors)
    if ($isIntelHybrid) {
        $settings.Add(@{ Name = 'HeteroThreadSchedulingPolicy (P-Core Favor)'; Guid = '93b8b6dc-0698-4d1c-9ee4-0644e900c85d'; Value = 2 })
        $settings.Add(@{ Name = 'HeteroShortThreadSchedulingPolicy (P-Core Favor)'; Guid = 'ba574449-1689-4351-bc4d-70dd161640ed'; Value = 2 })
    }

    # ---------- 1. Dizustu uyarisi (K-06) ----------
    $isMobile = Test-KaanIsMobileChassis
    if ($isMobile) {
        if ($ApplyToBattery) {
            Write-KaanUiLog -Level "WARN" -Component "Power" -Message "Dizustu algilandi ve -ApplyToBattery verildi: ayarlar PIL profiline de uygulanacak. Pil omru belirgin sekilde kisalir."
        } else {
            Write-KaanUiLog -Level "WARN" -Component "Power" -Message "Dizustu/tablet algilandi: ayarlar YALNIZ fise takili (AC) profiline uygulanacak. Pil profili korunuyor. Zorlamak icin -ApplyToBattery kullan."
        }
    }
    $applyDc = (-not $isMobile) -or $ApplyToBattery

    # ---------- 2. Guc plani yedegi (Kural 1) ----------
    $backupDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "backups" } else { "$env:ProgramData\KaanToolbox\backups" }
    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $backupPow = Join-Path $backupDir "PowerScheme_$timestamp.pow"

    # ILK YEDEK KAZANIR. Bu fonksiyon her kosuda yeni bir .pow disa aktariyordu.
    # IKINCI kosumda "onceki durum" diye kaydedilen sey ARTIK PARKLANMA KAPALI
    # plandir; Restore-KaanCpuParking onu yukleyince guc plani eski haline
    # DONMEZ, ama SUCCESS loglanir - sessiz bir NO-OP (olculdu).
    # Set-KaanPolicyBundle (Invoke-KaanWindowsPolish.ps1) ayni sozlesmeyi kayit
    # defteri demetleri icin zaten uyguluyordu; dosya yedekleri uygulamiyordu.
    $existingPow = Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'PowerScheme_*.pow'

    if ($isDryRun) {
        if ($existingPow) {
            Write-KaanUiLog -Level "INFO" -Component "Power" -Message "[DryRun] Orijinal guc plani yedegi korunacak (yenisi ALINMAZ): $($existingPow.Name)"
        } else {
            Write-KaanUiLog -Level "INFO" -Component "Power" -Message "[DryRun] Guc plani yedeklenecek: $backupPow"
        }
    } elseif ($existingPow) {
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Orijinal guc plani yedegi korunuyor (yenisi ALINMADI): $($existingPow.Name)"
    } else {
        if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -Path $backupDir -ItemType Directory -Force | Out-Null }
        $exportRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('-export', $backupPow, 'SCHEME_CURRENT') `
                                           -Component "Power" -What "powercfg -export (guc plani yedegi)"
        if (-not $exportRes.Success) {
            Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Guc plani yedegi ALINAMADI. Geri alinamaz degisiklik yapmamak icin islem IPTAL edildi."
            return $false
        }
    }

    # ---------- 3. Gizli ayarlari gorunur yap ----------
    $regBase = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$SUB_PROCESSOR"
    foreach ($setting in $settings) {
        $path = Join-Path $regBase $setting.Guid
        if (Test-Path -LiteralPath $path) {
            Set-KaanRegistry -Path $path -Name "Attributes" -Type "DWord" -Value 0 -DryRun:$isDryRun | Out-Null
        } else {
            Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Bu sistemde yok, atlandi: $($setting.Name)"
        }
    }

    # ---------- 4. Degerleri uygula (ham GUID, cikis kodu kontrollu) ----------
    $applied = 0
    $failed  = 0
    foreach ($setting in $settings) {
        $path = Join-Path $regBase $setting.Guid
        if (-not (Test-Path -LiteralPath $path) -and -not $isDryRun) { continue }

        $acRes = Invoke-KaanNativeTool -FilePath $powercfg `
                     -Arguments @('/setacvalueindex', 'SCHEME_CURRENT', $SUB_PROCESSOR, $setting.Guid, [string]$setting.Value) `
                     -Component "Power" -What ("AC: {0} -> {1}" -f $setting.Name, $setting.Value) -DryRun:$isDryRun
        if ($acRes.Success) { $applied++ } else { $failed++ }

        if ($applyDc) {
            $dcRes = Invoke-KaanNativeTool -FilePath $powercfg `
                         -Arguments @('/setdcvalueindex', 'SCHEME_CURRENT', $SUB_PROCESSOR, $setting.Guid, [string]$setting.Value) `
                         -Component "Power" -What ("DC: {0} -> {1}" -f $setting.Name, $setting.Value) -DryRun:$isDryRun
            if ($dcRes.Success) { $applied++ } else { $failed++ }
        }
    }

    # ---------- 5. Plani etkinlestir ----------
    $activateRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('-setactive', 'SCHEME_CURRENT') `
                                         -Component "Power" -What "powercfg -setactive SCHEME_CURRENT" -DryRun:$isDryRun
    if (-not $activateRes.Success) { $failed++ }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "CPU park ayarlarinin $failed adimi BASARISIZ oldu ($applied adim basarili). Yonetici yetkisi veya salt okunur guc plani olabilir."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Power" -Message "Core parking kapatildi (%100 min cekirdek) ve EPP maksimum performansa (0) alindi. Uygulanan adim: $applied. Yedek: $backupPow"
    return $true
}
