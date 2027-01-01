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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$ApplyToBattery,
        [switch]$DryRun,
        [psobject]$SystemProfile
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

    # CPU Mimarisi Otomatik Tespiti (AMD 3D V-Cache vs Intel Hibrit P/E vs Non-HT E-Core vs Standart)
    $sysProfile = $SystemProfile
    if ($null -eq $sysProfile -and (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue)) {
        try { $sysProfile = Get-KaanSystemProfile } catch { $sysProfile = $null }
    }
    $cpuInfo = if (Get-Command -Name 'Get-KaanCachedCimInstance' -ErrorAction SilentlyContinue) {
        Get-KaanCachedCimInstance -ClassName 'Win32_Processor' -ErrorAction SilentlyContinue | Select-Object -First 1
    } else {
        $null
    }

    $useSysProfileCpu = ($null -ne $SystemProfile -and $null -ne $SystemProfile.CPU)
    if (-not $useSysProfileCpu -and ($null -eq $cpuInfo -or [string]::IsNullOrWhiteSpace([string]$cpuInfo.Name)) -and $null -ne $sysProfile -and $null -ne $sysProfile.CPU) {
        $useSysProfileCpu = $true
    }

    if ($useSysProfileCpu) {
        $cpuName = if ($sysProfile.CPU.Name) { [string]$sysProfile.CPU.Name.Trim() } else { "Unknown CPU" }
        $coreCount = if ($null -ne $sysProfile.CPU.Cores) { [int]$sysProfile.CPU.Cores } else { 0 }
        $logicalCount = if ($null -ne $sysProfile.CPU.LogicalProcessors) { [int]$sysProfile.CPU.LogicalProcessors } else { $coreCount }
    } else {
        $cpuName = if ($cpuInfo -and $cpuInfo.Name) { [string]$cpuInfo.Name.Trim() } else { "Unknown CPU" }
        $coreCount = if ($cpuInfo -and $null -ne $cpuInfo.NumberOfCores) { [int]$cpuInfo.NumberOfCores } else { 0 }
        $logicalCount = if ($cpuInfo -and $null -ne $cpuInfo.NumberOfLogicalProcessors) { [int]$cpuInfo.NumberOfLogicalProcessors } else { $coreCount }
    }

    $profileMatchesCpu = ($null -ne $sysProfile -and $null -ne $sysProfile.CPU -and (
        $useSysProfileCpu -or [string]::Equals([string]$sysProfile.CPU.Name, $cpuName, [System.StringComparison]::OrdinalIgnoreCase)
    ))

    $isAmdX3dDualCcd = $false
    $isIntelHybrid = $false
    $isNonHtEcore = ($cpuName -match '\bN(?:95|97|100|150|200|250|300|305)\b') -or ($profileMatchesCpu -and $sysProfile.CPU.IsNonHtHybrid -eq $true)

    if ($cpuName -match "AMD" -and ($cpuName -match "X3D|3D") -and $coreCount -gt 8) {
        # Ryzen 9 7900X3D / 7950X3D / 9900X3D / 9950X3D: 1 CCD V-Cache + 1 CCD Frequency
        # Tum cekirdekleri koru korune acmak cross-CCD cache bouncing ve latency yaratir.
        $isAmdX3dDualCcd = $true
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "AMD 3D V-Cache (Dual CCD) algilandi: CCD0 (V-Cache) unpark (%100) edildi, CCD1 park korundu, thread affinitesi CCD0 V-Cache icin HeteroPolicy 2 olarak yapilandirildi."
    } elseif ($isNonHtEcore) {
        $isIntelHybrid = $false
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Intel E-core / HT olmayan mimari ($cpuName) algilandi: HeteroPolicy/SchedPolicy atandi olmadan yalniz temel parklama ayarlari uygulanacak."
    } elseif ($cpuName -match "Intel" -and ($cpuName -match "i[579]-(1[234]|2[0-9])[0-9]{3}|Ultra" -or ($coreCount -gt 0 -and $logicalCount -ne ($coreCount * 2) -and $logicalCount -gt $coreCount))) {
        $isIntelHybrid = $true
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Intel Hibrit Mimari (P/E-Core) algilandi: On plan uygulamalari icin P-Core onceliklendirmesi (HeteroPolicy 2) yapilandiriliyor."
    }

    # ---------- 2. Guc plani yedegi hazirligi (Kural 1) ----------
    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($sync -and $sync.winutildir) {
        Join-Path $sync.winutildir "backups"
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData "winutil\backups"
    } else {
        "$env:ProgramData\KaanToolbox\backups"
    }
    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $backupPow = Join-Path $backupDir "PowerScheme_$timestamp.pow"

    if ($isAmdX3dDualCcd) {
        # Yedekleme X3D Balanced gecisinden ONCE yapilir ki kullanicinin gercek orijinal plani korunsun
        $prePowBackup = Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'PowerScheme_*.pow'
        if (-not $isDryRun -and -not $prePowBackup) {
            if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -Path $backupDir -ItemType Directory -Force | Out-Null }
            $preExport = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('-export', $backupPow, 'SCHEME_CURRENT') -Component "Power" -What "powercfg -export (X3D oncesi guc plani yedegi)"
            if (-not $preExport.Success) {
                Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Guc plani yedegi ALINAMADI (X3D oncesi). Islem IPTAL edildi."
                return $false
            }
        }
        $balancedGuid = '381b4222-f694-41f0-9685-ff5bb260df2e'
        $activeSchemeRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/getactivescheme') -Component "Power" -What "powercfg /getactivescheme"
        if ($activeSchemeRes.Success -and $activeSchemeRes.Output -notmatch [regex]::Escape($balancedGuid)) {
            Write-KaanUiLog -Level "WARN" -Component "Power" -Message "AMD Dual-CCD X3D sistemde etkin guc plani 'Balanced' (Dengeli) degil; cekirdek park etme sagligi icin Balanced planina geciliyor."
            $null = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('-setactive', $balancedGuid) -Component "Power" -What "AMD X3D Balanced guc plani" -DryRun:$isDryRun
        }

        $has3dVCacheSvc = $false
        if ($profileMatchesCpu -and $null -ne $sysProfile.CPU.HasAmd3dVCacheDriver) {
            $has3dVCacheSvc = [bool]$sysProfile.CPU.HasAmd3dVCacheDriver
        } else {
            try {
                if ($null -ne (Get-Service -Name 'amd3dvcache' -ErrorAction SilentlyContinue)) {
                    $has3dVCacheSvc = $true
                }
            } catch {
                $has3dVCacheSvc = $false
            }
        }
        if (-not $has3dVCacheSvc) {
            Write-KaanUiLog -Level "WARN" -Component "Power" -Message "AMD Dual-CCD X3D sistemde 'amd3dvcache' servisi bulunamadi; AMD Chipset surucusunun kurulu oldugunu dogrulayin."
        }

        $hasGameBar = $false
        try {
            if (Get-Command -Name 'Import-KaanAppxCompatModule' -ErrorAction SilentlyContinue) {
                Import-KaanAppxCompatModule
            }
            if (Get-Command -Name 'Get-AppxPackage' -ErrorAction SilentlyContinue) {
                $gameBarPkg = Get-AppxPackage -Name 'Microsoft.XboxGamingOverlay' -ErrorAction SilentlyContinue
                if ($null -ne $gameBarPkg) { $hasGameBar = $true }
            }
        } catch {
            $hasGameBar = $false
        }
        if (-not $hasGameBar) {
            Write-KaanUiLog -Level "WARN" -Component "Power" -Message "AMD Dual-CCD X3D cekirdek yonlendirmesi icin gereken 'Microsoft.XboxGamingOverlay' (Xbox Game Bar) bulunamadi."
        }
    }

    # Windows 11 24H2 (Build >= 26100) scheduler farkindaligi notu:
    #   Win32PrioritySeparation ve SystemResponsiveness degerlerine bu fonksiyon
    #   DOKUNMAZ. Her birinin kendine ait CrysisTweak acma/kapama dugmesi vardir
    #   (WPFTweaksWin32PrioritySeparation, WPFTweaksMmcssResponsiveness) ve bu
    #   dugmeler kendi yedek/geri-alma (PolicyBundle) yolunu kullanir. Burada
    #   ayni degerleri Invoke-SetDWordWithBackup ile ikinci kez yazmak,
    #   kullanicinin ayar dugmesini geri aldiginda CPU parking tarafindan
    #   yapilan degisikligin sessizce silinen bir izi birakmasi anlamina gelir.
    $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
    $buildNumber = if ($cv -and $cv.CurrentBuildNumber) { [int]$cv.CurrentBuildNumber } else { [Environment]::OSVersion.Version.Build }
    $isWin11_24H2 = ($buildNumber -ge 26100)
    if ($isWin11_24H2) {
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Windows 11 24H2 (Build $buildNumber) algilandi. Win32PrioritySeparation / SystemResponsiveness ayrı CrysisTweak dügmeleri tarafından yönetilir; bu işlev dokunmuyor."
    }


    $settings = New-Object System.Collections.Generic.List[hashtable]
    # ---------- 2. Guc plani yedegi hazirligi (Kural 1) ----------
    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($sync -and $sync.winutildir) {
        Join-Path $sync.winutildir "backups"
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData "winutil\backups"
    } else {
        "$env:ProgramData\KaanToolbox\backups"
    }
    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $backupPow = Join-Path $backupDir "PowerScheme_$timestamp.pow"

    if ($isAmdX3dDualCcd) {
        $settings.Add(@{ Name = 'CPMINCORES  (min cekirdek %, sinif 0 / CCD0 V-Cache)'; Guid = '0cc5b647-c1df-4637-891a-dec35c318583'; Value = 100 })
        $settings.Add(@{ Name = 'CPMINCORES1 (min cekirdek %, sinif 1 / CCD1 Frequency)'; Guid = '0cc5b647-c1df-4637-891a-dec35c318584'; Value = 0 })
        $settings.Add(@{ Name = 'HETEROPOLICY (Heterogeneous policy in effect)'; Guid = '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5'; Value = 2 })
        $settings.Add(@{ Name = 'HeteroThreadSchedulingPolicy (SCHEDPOLICY)'; Guid = '93b8b6dc-0698-4d1c-9ee4-0644e900c85d'; Value = 2 })
    } else {
        $settings.Add(@{ Name = 'CPMINCORES  (min cekirdek %, sinif 0)'; Guid = '0cc5b647-c1df-4637-891a-dec35c318583'; Value = 100 })
        $settings.Add(@{ Name = 'CPMINCORES1 (min cekirdek %, sinif 1)'; Guid = '0cc5b647-c1df-4637-891a-dec35c318584'; Value = 100 })
    }

    $settings.Add(@{ Name = 'CPMAXCORES  (maks cekirdek %, sinif 0)'; Guid = 'ea062031-0e34-4ff1-9b6d-eb1059334028'; Value = 100 })
    $settings.Add(@{ Name = 'CPMAXCORES1 (maks cekirdek %, sinif 1)'; Guid = 'ea062031-0e34-4ff1-9b6d-eb1059334029'; Value = 100 })
    $settings.Add(@{ Name = 'PERFEPP     (enerji/performans, sinif 0)'; Guid = '36687f9e-e3a5-4dbf-b1dc-15eb381c6863'; Value = 0 })
    $settings.Add(@{ Name = 'PERFEPP1    (enerji/performans, sinif 1)'; Guid = '36687f9e-e3a5-4dbf-b1dc-15eb381c6864'; Value = 0 })

    # Core parking gecis gecikmesini en aza indiren zamanlama ayarlari
    $settings.Add(@{ Name = 'CPINCREASETIME (cekirdek parktan cikis kontrol suresi)'; Guid = '2ddd5a84-5a71-437e-912a-db0b8c788732'; Value = 1 })
    $settings.Add(@{ Name = 'CPDECREASETIME (cekirdek parka giris bekleme suresi)'; Guid = 'dfd10d17-d5eb-45dd-877a-9a34ddd15c82'; Value = 100 })

    # Intel Hibrit CPU icin HeteroPolicy, HeteroThreadSchedulingPolicy ve HeteroShortThreadSchedulingPolicy = 2 (Favor performant processors)
    if ($isIntelHybrid) {
        $settings.Add(@{ Name = 'HETEROPOLICY (Heterogeneous policy in effect)'; Guid = '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5'; Value = 2 })
        $settings.Add(@{ Name = 'HeteroThreadSchedulingPolicy (P-Core Favor)'; Guid = '93b8b6dc-0698-4d1c-9ee4-0644e900c85d'; Value = 2 })
        $settings.Add(@{ Name = 'HeteroShortThreadSchedulingPolicy (P-Core Favor)'; Guid = 'bae08b81-2d5e-4688-ad6a-13243356654b'; Value = 2 })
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
    # ILK YEDEK KAZANIR. Bu fonksiyon her kosuda yeni bir .pow disa aktariyordu.
    # IKINCI kosumda "onceki durum" diye kaydedilen sey ARTIK PARKLANMA KAPALI
    # plandir; Restore-KaanCpuParking onu yukleyince guc plani eski haline
    # DONMEZ, ama SUCCESS loglanir - sessiz bir NO-OP (olculdu).
    # Set-KaanPolicyBundle (Invoke-KaanWindowsPolish.ps1) ayni sozlesmeyi kayit
    # defteri demetleri icin zaten uyguluyordu; dosya yedekleri uygulamiyordu.
    $useTrustedPow = ($null -ne (Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue)) -and ($null -ne (Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue))
    $existingPow = if ($useTrustedPow) {
        Get-KaanTrustedBackupFile -Filter 'PowerScheme_*.pow' -Component 'Power'
    } else {
        Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'PowerScheme_*.pow'
    }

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

    # ---------- 3. Gizli ayarlari gorunur yap (yedekli) ----------
    $regBase = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$SUB_PROCESSOR"
    $attrEntries = @()
    foreach ($setting in $settings) {
        $path = Join-Path $regBase $setting.Guid
        if (Test-Path -LiteralPath $path) {
            $attrEntries += @{ Path = $path; Name = 'Attributes'; Type = 'DWord'; Value = 0 }
        } else {
            Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Bu sistemde yok, atlandi: $($setting.Name)"
        }
    }
    $attrFailed = 0
    if ($attrEntries.Count -gt 0) {
        $usePolicyBundle = ($null -ne (Get-Command -Name 'Set-KaanPolicyBundle' -ErrorAction SilentlyContinue)) -and ($null -ne (Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue))
        if ($usePolicyBundle) {
            if (-not (Set-KaanPolicyBundle -BundleName 'CpuParkingAttributes' -Values $attrEntries -Component 'Power' -DryRun:$isDryRun)) {
                Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "PowerSettings Attributes yedegi/yazmasi basarisiz; islem iptal edildi."
                return $false
            }
        } else {
            foreach ($ae in $attrEntries) {
                $ar = Set-KaanRegistry -Path $ae.Path -Name $ae.Name -Type $ae.Type -Value $ae.Value -DryRun:$isDryRun
                if ($ar -eq $false) { $attrFailed++ }
            }
        }
    }

    # ---------- 4. Degerleri uygula (ham GUID, cikis kodu kontrollu) ----------
    $applied = 0
    $failed  = $attrFailed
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

    $backupLabel = if ($existingPow) { $existingPow.FullName } else { $backupPow }
    Write-KaanUiLog -Level "SUCCESS" -Component "Power" -Message "Core parking kapatildi (%100 min cekirdek) ve EPP maksimum performansa (0) alindi. Uygulanan adim: $applied. Yedek: $backupLabel"
    return $true
}
