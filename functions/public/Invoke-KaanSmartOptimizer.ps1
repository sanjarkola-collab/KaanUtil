function Invoke-KaanSmartOptimizer {
    <#
    .SYNOPSIS
        Performs deep hardware-aware analysis and generates a scientifically tailored optimization prescription.
    .DESCRIPTION
        Inspects CPU architecture (Intel Hybrid P/E vs AMD 3D V-Cache vs standard), chassis type (Desktop vs Laptop),
        GPU vendor (NVIDIA, AMD, Intel), storage technology (NVMe SSD vs SATA), OS build (Win10 vs Win11 24H2),
        and network topology to produce an individualized, zero-placebo optimization plan.
    .PARAMETER AutoApply
        If specified, automatically applies the recommended safe tweaks for the detected hardware.
    .PARAMETER Undo
        Reverts the hardware-recommended tweaks via Invoke-KaanCrysisTweak -Undo.
    .PARAMETER DryRun
        Simulates the optimization plan without modifying system state.
    #>
    [CmdletBinding()]
    param(
        [switch]$AutoApply,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isOffline = ($null -ne $sync -and $sync.Offline -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "SmartOptimizer" -Message "Donanim ve isletim sistemi analizi baslatiliyor..."

    $sysProfile = $null
    if (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) {
        try {
            $sysProfile = Get-KaanSystemProfile -Refresh
        } catch {
            $sysProfile = $null
        }
    }

    $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
    $buildNumber = if ($null -ne $sysProfile -and $null -ne $sysProfile.OS -and $sysProfile.OS.BuildNumber -gt 0) {
        [int]$sysProfile.OS.BuildNumber
    } elseif ($cv -and $cv.CurrentBuildNumber) {
        [int]$cv.CurrentBuildNumber
    } else {
        [Environment]::OSVersion.Version.Build
    }

    $osCaption = ''
    try {
        $osCim = if (Get-Command -Name 'Get-KaanCachedCimInstance' -ErrorAction SilentlyContinue) {
            Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction SilentlyContinue | Select-Object -First 1
        } else {
            Get-CimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction SilentlyContinue | Select-Object -First 1
        }
        if ($osCim -and $osCim.Caption) { $osCaption = [string]$osCim.Caption }
    } catch {
        $osCaption = ''
    }

    $analysis = [pscustomobject]@{
        OSName                = $osCaption
        OSBuild               = $buildNumber
        IsWin11               = ($buildNumber -ge 22000)
        IsWin11_24H2          = ($buildNumber -ge 26100)
        EditionCategory       = if ($null -ne $sysProfile -and $null -ne $sysProfile.OS) { [string]$sysProfile.OS.EditionCategory } else { 'Unknown' }
        PartOfDomain          = if ($null -ne $sysProfile -and $null -ne $sysProfile.OS) { [bool]$sysProfile.OS.PartOfDomain } else { $false }
        CpuName               = ""
        CpuVendor             = "Unknown"
        CpuCores              = 0
        CpuLogical            = 0
        IsHybridCpu           = $false
        IsNonHtHybrid         = $false
        IsAmdVcache           = $false
        IsAmdX3dDualCcd       = $false
        HasAmd3dVCacheDriver  = $false
        IsLaptop              = $false
        ChassisKind           = "Unknown"
        GpuVendors            = @()
        StorageTypes          = @()
        RecommendedTweaks     = New-Object System.Collections.Generic.List[string]
        OptimizationReasons   = New-Object System.Collections.Generic.List[string]
        ApplySucceeded        = $true
        FailedTweaks          = @()
    }

    if ($null -ne $sysProfile) {
        if ($null -ne $sysProfile.CPU) {
            $analysis.CpuName = [string]$sysProfile.CPU.Name
            $analysis.CpuVendor = [string]$sysProfile.CPU.Vendor
            $analysis.CpuCores = [int]$sysProfile.CPU.Cores
            $analysis.CpuLogical = [int]$sysProfile.CPU.LogicalProcessors
            $analysis.IsHybridCpu = [bool]$sysProfile.CPU.IsIntelHybrid
            $analysis.IsNonHtHybrid = [bool]$sysProfile.CPU.IsNonHtHybrid
            $analysis.IsAmdVcache = [bool]$sysProfile.CPU.IsAmdX3d
            $analysis.IsAmdX3dDualCcd = [bool]$sysProfile.CPU.IsAmdX3dDualCcd
            $analysis.HasAmd3dVCacheDriver = [bool]$sysProfile.CPU.HasAmd3dVCacheDriver
        }
        if ($null -ne $sysProfile.Chassis) {
            $analysis.ChassisKind = [string]$sysProfile.Chassis.DeviceKind
            $analysis.IsLaptop = ($sysProfile.Chassis.DeviceKind -eq 'Laptop')
        }
        if ($null -ne $sysProfile.GPUs) {
            $gpuSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            foreach ($g in @($sysProfile.GPUs)) {
                if ($null -ne $g -and -not [string]::IsNullOrWhiteSpace([string]$g.Vendor) -and $g.Vendor -ne 'Unknown') {
                    [void]$gpuSet.Add([string]$g.Vendor)
                }
            }
            $analysis.GpuVendors = @($gpuSet)
        }
        if ($null -ne $sysProfile.Storage) {
            $stList = New-Object System.Collections.Generic.List[string]
            if ($sysProfile.Storage.HasNVMe) { $stList.Add('NVMe') }
            if ($sysProfile.Storage.HasSSD) { $stList.Add('SSD') }
            if ($sysProfile.Storage.HasHDD) { $stList.Add('HDD') }
            $analysis.StorageTypes = @($stList)
        }
    } else {
        # 1. CPU Tespiti (fallback when Get-KaanSystemProfile is not loaded)
        try {
            $cpu = Get-KaanCachedCimInstance -ClassName 'Win32_Processor' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($cpu) {
                $analysis.CpuName = $cpu.Name.Trim()
                $analysis.CpuCores = [int]$cpu.NumberOfCores
                $analysis.CpuLogical = [int]$cpu.NumberOfLogicalProcessors

                $rxIntel = [regex]::new('Intel', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $rxIntelGen = [regex]::new('i[3579]-(1[2-9]|2[0-9])[0-9]{3}|Core\s+Ultra|\bN(?:95|97|100|150|200|250|300|305)\b', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $rxNonHt = [regex]::new('\bN(?:95|97|100|150|200|250|300|305)\b', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $rxAmd = [regex]::new('AMD', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $rxX3d = [regex]::new('X3D|3D\s*V-Cache', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $rxQualcomm = [regex]::new('Qualcomm|Snapdragon|QCOM|Oryon', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

                if ($rxIntel.IsMatch($analysis.CpuName)) {
                    $analysis.CpuVendor = "Intel"
                    if ($rxNonHt.IsMatch($analysis.CpuName) -or ($analysis.CpuName -match '(?i)Core\s+Ultra' -and $analysis.CpuCores -gt 0 -and $analysis.CpuLogical -eq $analysis.CpuCores)) {
                        $analysis.IsNonHtHybrid = $true
                        $analysis.IsHybridCpu = $true
                    } elseif ($rxIntelGen.IsMatch($analysis.CpuName) -or $analysis.CpuLogical -gt ($analysis.CpuCores * 2) -or ($analysis.CpuLogical -ne ($analysis.CpuCores * 2) -and $analysis.CpuLogical -gt $analysis.CpuCores)) {
                        $analysis.IsHybridCpu = $true
                    }
                } elseif ($rxAmd.IsMatch($analysis.CpuName)) {
                    $analysis.CpuVendor = "AMD"
                    if ($rxX3d.IsMatch($analysis.CpuName)) {
                        $analysis.IsAmdVcache = $true
                        $analysis.IsAmdX3dDualCcd = ($analysis.CpuCores -gt 8)
                    }
                } elseif ($rxQualcomm.IsMatch($analysis.CpuName)) {
                    $analysis.CpuVendor = "Qualcomm"
                }
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Islemci kimligi CIM uzerinden okunamadi: $($_.Exception.Message)" }

        # 2. Sasi / Cihaz Turu (Masaustu vs Dizustu)
        try {
            $enclosure = Get-KaanCachedCimInstance -ClassName 'Win32_SystemEnclosure' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($enclosure -and $enclosure.ChassisTypes) {
                $laptopTypes = @(8, 9, 10, 11, 14, 30, 31, 32)
                foreach ($t in $enclosure.ChassisTypes) {
                    if ($laptopTypes -contains [int]$t) {
                        $analysis.IsLaptop = $true
                        $analysis.ChassisKind = "Laptop"
                        break
                    }
                }
            }
            if (-not $analysis.IsLaptop) {
                $battery = Get-KaanCachedCimInstance -ClassName 'Win32_Battery' -ErrorAction SilentlyContinue
                if ($battery) {
                    $analysis.IsLaptop = $true
                    $analysis.ChassisKind = "Laptop"
                }
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Sasi/pil bilgisi okunamadi; dizustu tespiti atlandi: $($_.Exception.Message)" }

        # 3. GPU Tespiti
        try {
            $gpus = @(Get-KaanCachedCimInstance -ClassName 'Win32_VideoController' -ErrorAction SilentlyContinue)
            $gpuVendors = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            $vendorIds = @{ 'VEN_10DE' = 'NVIDIA'; 'VEN_1002' = 'AMD'; 'VEN_1022' = 'AMD'; 'VEN_8086' = 'Intel'; 'VEN_5143' = 'Qualcomm'; 'QCOM' = 'Qualcomm' }
            $virtualRx = '(?i)Microsoft Basic|Remote Desktop|VMware|VirtualBox|Citrix|Parsec|Hyper-V|RDPDD'
            foreach ($g in $gpus) {
                if ([string]$g.Name -match $virtualRx -or [string]$g.PNPDeviceID -match '^(?i)(ROOT|SWD)\\') { continue }
                $deviceId = [string]$g.PNPDeviceID
                foreach ($vendorId in $vendorIds.Keys) {
                    if ($deviceId.IndexOf($vendorId, [StringComparison]::OrdinalIgnoreCase) -ge 0) { [void]$gpuVendors.Add($vendorIds[$vendorId]) }
                }
            }
            $analysis.GpuVendors = @($gpuVendors)
        } catch { Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Ekran karti listesi okunamadi: $($_.Exception.Message)" }

        # 3b. Depolama Tespiti (NVMe / SSD / HDD)
        try {
            if (Get-Command Get-PhysicalDisk -ErrorAction SilentlyContinue) {
                $disks = @(Get-PhysicalDisk -ErrorAction SilentlyContinue)
                $storageSet = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                foreach ($d in $disks) {
                    $bus = [string]$d.BusType
                    $media = [string]$d.MediaType
                    if (-not [string]::IsNullOrWhiteSpace($bus) -and $bus -ne 'Unspecified') { [void]$storageSet.Add($bus) }
                    if (-not [string]::IsNullOrWhiteSpace($media) -and $media -ne 'Unspecified') { [void]$storageSet.Add($media) }
                }
                $analysis.StorageTypes = @($storageSet)
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Depolama birimi turleri okunamadi: $($_.Exception.Message)" }
    }

    # 4. Donanima Ozel Akilli Oneri Kurallari
    Write-KaanUiLog -Level "INFO" -Component "SmartOptimizer" -Message "Sistem: $($analysis.OSName) (Build $($analysis.OSBuild)) | CPU: $($analysis.CpuName) | Sasi: $(if ($analysis.IsLaptop) { 'Dizustu (Mobil)' } else { 'Masaustu' })"

    # Kural A: Genel Temel Guvenlik & Yanit Suresi
    $analysis.RecommendedTweaks.Add("WPFTweaksAsrTier1")
    $analysis.RecommendedTweaks.Add("WPFTweaksWin32PrioritySeparation")
    $analysis.RecommendedTweaks.Add("WPFTweaksMmcssResponsiveness")
    $analysis.OptimizationReasons.Add("ASR Tier 1: Kimlik hirsizligi ve fidye yazilimi kurallari etkin.")
    if ($analysis.PartOfDomain) {
        $analysis.OptimizationReasons.Add("Etki Alani (Domain) algilandi: Kurumsal GPO ilkeleriyle cakismamasi icin LSA RunAsPPL manuel onayda birakildi.")
    } else {
        $analysis.OptimizationReasons.Add("LSA PPL (WPFTweaksLsaProtection): Uyumsuz 3. parti AV/EDR surucusu olmadigindan emin olundugunda ayri uygulanabilir.")
    }
    $analysis.OptimizationReasons.Add("Win32PrioritySeparation (0x26): Oyun ve on plan tepkiselligi artisi.")

    # Kural B: GPU Topolojisi
    if ($analysis.GpuVendors -contains "NVIDIA" -or $analysis.GpuVendors -contains "AMD") {
        $analysis.OptimizationReasons.Add("GPU ($($analysis.GpuVendors -join '/')): VRR/HDR korumasi icin MPO varsayilan birakildi; pencereli oyunlarda takilma olursa WPFMultiplaneOverlay kullanilabilir.")
    } elseif ($analysis.GpuVendors -contains "Qualcomm") {
        $analysis.OptimizationReasons.Add("Qualcomm Adreno GPU algilandi: Yerlesik goruntu ve guc zamanlamasi korunuyor.")
    }

    # Kural C: MSI Modu & Kesme Onceligi
    $analysis.RecommendedTweaks.Add("WPFTweaksEnableMsiMode")
    $analysis.OptimizationReasons.Add("MSI Mode: GPU ve ag denetleyicisi kesme gecikmelerini optimize eder.")

    # Kural D: CPU Cekirdek Parki & Guc Profili
    if ($analysis.IsNonHtHybrid) {
        $analysis.OptimizationReasons.Add("HT'siz Intel Hibrit/E-Core CPU (or. N100-N305 / non-HT Core Ultra) algilandi: Termal ve cekirdek zamanlama dengesi icin CpuParking/PowerThrottling atlandi.")
    } elseif ($analysis.IsHybridCpu) {
        $analysis.OptimizationReasons.Add("Hibrit CPU (P/E cekirdek) algilandi: Thread Director ve ECOQoS zamanlamasini korumak icin WPFTweaksPowerThrottling ve WPFTweaksDisableCpuParking atlandi.")
    } elseif ($analysis.IsAmdVcache) {
        if ($analysis.IsAmdX3dDualCcd) {
            $vcacheNote = if ($analysis.HasAmd3dVCacheDriver) { "amd3dvcache surucusu aktif" } else { "amd3dvcache yonga seti surucusu onerilir" }
            $analysis.OptimizationReasons.Add("Cift CCD AMD 3D V-Cache ($($analysis.CpuCores) cekirdek) algilandi ($vcacheNote): CCD park etmeyi korumak icin Balanced guc plani ve Xbox Game Bar korunuyor; CpuParking/PowerThrottling atlandi.")
        } elseif (-not $analysis.IsLaptop) {
            $analysis.RecommendedTweaks.Add("WPFTweaksDisableCpuParking")
            $analysis.RecommendedTweaks.Add("WPFTweaksPowerThrottling")
            $analysis.OptimizationReasons.Add("Tek CCD AMD 3D V-Cache (X3D) algilandi: CCD0 V-Cache yerlesimi ve cekirdek zamanlama dengesi korunuyor.")
        } else {
            $analysis.OptimizationReasons.Add("Mobil AMD 3D V-Cache algilandi: Pil sagligi ve sicaklik korumasi icin guc profili zorlanmadi.")
        }
    } elseif (-not $analysis.IsLaptop) {
        $analysis.RecommendedTweaks.Add("WPFTweaksDisableCpuParking")
        $analysis.RecommendedTweaks.Add("WPFTweaksPowerThrottling")
        $analysis.OptimizationReasons.Add("Masaustu CPU: Core unparking + PERFEPP 0 ve PowerThrottlingOff ile tam cekirdek hazirligi.")
    } else {
        $analysis.OptimizationReasons.Add("Dizustu Algilandi: Pil sagligi ve sicaklik korumasi icin CpuParking/PowerThrottling zorlanmadi.")
    }

    # Kural D2: Depolama Topolojisi
    if ($analysis.StorageTypes.Count -gt 0) {
        if ($analysis.StorageTypes -contains 'NVMe' -or $analysis.StorageTypes -contains 'SSD') {
            $analysis.OptimizationReasons.Add("Depolama ($($analysis.StorageTypes -join ', ')): NVMe/SSD dusuk gecikme yapisi dogrulandi.")
        } else {
            $analysis.OptimizationReasons.Add("Depolama ($($analysis.StorageTypes -join ', ')): Mekanik disk topolojisi algilandi.")
        }
    }

    # Kural E: Windows 11 ve 24H2 AI Debloat
    if ($analysis.IsWin11) {
        if ($analysis.OSBuild -ge 22621) {
            $analysis.RecommendedTweaks.Add("WPFTweaksOptimizeTimerBcd")
            $analysis.RecommendedTweaks.Add("WPFTweaksCopilotRemove")
            $analysis.OptimizationReasons.Add("Windows 11 22H2+ BCD: GlobalTimerResolutionRequests=1 ve Copilot temizligi.")
        }
        $analysis.RecommendedTweaks.Add("WPFTweaksOfgbAds")
        $analysis.RecommendedTweaks.Add("WPFTweaksClassicContextMenu")
        $analysis.OptimizationReasons.Add("Win11 Debloat: Reklam, gereksiz telemetri ve klasik sag tik iyilestirmesi.")

        if ($analysis.IsWin11_24H2) {
            $analysis.RecommendedTweaks.Add("WPFTweaksRecallAiDisable")
            $analysis.RecommendedTweaks.Add("WPFTweaksClickToDo")
            $analysis.OptimizationReasons.Add("Windows 11 24H2+: Recall ve Click-to-Do arka plan NPU telemetrisi kaldirildi.")
        }
    }

    # Kural F: Ag & Sifreli DNS
    $analysis.RecommendedTweaks.Add("WPFTweaksEnableLowLatencyNic")
    $analysis.RecommendedTweaks.Add("WPFCrysisPublicDoH")
    if (-not $isOffline) {
        $analysis.RecommendedTweaks.Add("WPFTweaksGoodbyeDpi")
        $analysis.OptimizationReasons.Add("Ag ve Sansur Kalkani: RSS CPU 2, Cloudflare DoH ve otomatik Turkiye ISS DPI motoru.")
    } else {
        $analysis.OptimizationReasons.Add("Cevrimdisi kip: GoodbyeDPI atlandi; RSS CPU 2 ve Cloudflare DoH yerelde onerildi.")
    }

    # Sonuclari Goster
    Write-KaanUiLog -Level "SUCCESS" -Component "SmartOptimizer" -Message "=== AKILLI OPTIMIZASYON RECETESI ($($analysis.RecommendedTweaks.Count) Tweak Onerildi) ==="
    foreach ($reason in $analysis.OptimizationReasons) {
        Write-KaanUiLog -Level "INFO" -Component "SmartOptimizer" -Message "-> $reason"
    }

    if ($Undo -or $AutoApply) {
        $dry = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
        $failedList = New-Object System.Collections.Generic.List[string]
        $tweakSequence = @($analysis.RecommendedTweaks)
        if ($Undo) {
            [array]::Reverse($tweakSequence)
            Write-KaanUiLog -Level "INFO" -Component "SmartOptimizer" -Message "Onerilen ayarlar geri aliniyor (DryRun=$dry)..."
        } else {
            Write-KaanUiLog -Level "INFO" -Component "SmartOptimizer" -Message "Onerilen ayarlar sisteme uygulaniyor (DryRun=$dry)..."
        }

        foreach ($twk in $tweakSequence) {
            try {
                $twkResult = Invoke-KaanCrysisTweak -TweakKey $twk -Undo:$Undo -DryRun:$dry
                if (@($twkResult)[-1] -ne $true) {
                    $failedList.Add($twk)
                    Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Tweak $(if ($Undo) { 'geri alinamadi' } else { 'uygulanamadi' }) ($twk)."
                }
            } catch {
                $failedList.Add($twk)
                Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Tweak hatasi ($twk): $($_.Exception.Message)"
            }
        }

        $analysis.FailedTweaks = $failedList.ToArray()
        $analysis.ApplySucceeded = ($failedList.Count -eq 0)
        if ($analysis.ApplySucceeded) {
            Write-KaanUiLog -Level "SUCCESS" -Component "SmartOptimizer" -Message $(if ($Undo) { "Akilli optimizasyon ayarlari basariyla geri alindi!" } else { "Akilli optimizasyon basariyla tamamlandi!" })
        } else {
            Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Islem kismen tamamlandi; basarisiz ($($failedList.Count)): $($failedList -join ', ')"
        }
    }

    return $analysis
}