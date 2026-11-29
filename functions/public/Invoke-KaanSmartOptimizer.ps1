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

    $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
    $buildNumber = if ($cv -and $cv.CurrentBuildNumber) { [int]$cv.CurrentBuildNumber } else { [Environment]::OSVersion.Version.Build }

    $analysis = [pscustomobject]@{
        OSName              = (Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction SilentlyContinue | Select-Object -First 1).Caption
        OSBuild             = $buildNumber
        IsWin11             = ($buildNumber -ge 22000)
        IsWin11_24H2        = ($buildNumber -ge 26100)
        CpuName             = ""
        CpuVendor           = "Unknown"
        CpuCores            = 0
        CpuLogical          = 0
        IsHybridCpu         = $false
        IsAmdVcache         = $false
        IsLaptop            = $false
        GpuVendors          = @()
        StorageTypes        = @()
        RecommendedTweaks   = New-Object System.Collections.Generic.List[string]
        OptimizationReasons = New-Object System.Collections.Generic.List[string]
        ApplySucceeded      = $true
        FailedTweaks        = @()
    }

    # 1. CPU Tespiti
    try {
        $cpu = Get-KaanCachedCimInstance -ClassName 'Win32_Processor' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpu) {
            $analysis.CpuName = $cpu.Name.Trim()
            $analysis.CpuCores = [int]$cpu.NumberOfCores
            $analysis.CpuLogical = [int]$cpu.NumberOfLogicalProcessors

            $rxIntel = [regex]::new('Intel', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $rxIntelGen = [regex]::new('i[3579]-(1[234]|2[0-9])[0-9]{3}|Core\s+Ultra', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $rxAmd = [regex]::new('AMD', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $rxX3d = [regex]::new('X3D|3D', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

            if ($rxIntel.IsMatch($analysis.CpuName)) {
                $analysis.CpuVendor = "Intel"
                # Intel 12th+ Gen (Alder/Raptor/Meteor/Arrow Lake) hibrit mimari tespiti
                if ($rxIntelGen.IsMatch($analysis.CpuName) -or $analysis.CpuLogical -gt ($analysis.CpuCores * 2) -or ($analysis.CpuLogical -ne ($analysis.CpuCores * 2) -and $analysis.CpuLogical -gt $analysis.CpuCores)) {
                    $analysis.IsHybridCpu = $true
                }
            } elseif ($rxAmd.IsMatch($analysis.CpuName)) {
                $analysis.CpuVendor = "AMD"
                if ($rxX3d.IsMatch($analysis.CpuName)) {
                    $analysis.IsAmdVcache = $true
                }
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Islemci kimligi WMI uzerinden okunamadi: $($_.Exception.Message)" }

    # 2. Sasi / Cihaz Turu (Masaustu vs Dizustu)
    try {
        $enclosure = Get-KaanCachedCimInstance -ClassName 'Win32_SystemEnclosure' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($enclosure -and $enclosure.ChassisTypes) {
            $laptopTypes = @(8, 9, 10, 11, 12, 14, 18, 21, 31, 32)
            foreach ($t in $enclosure.ChassisTypes) {
                if ($laptopTypes -contains [int]$t) {
                    $analysis.IsLaptop = $true
                    break
                }
            }
        }
        if (-not $analysis.IsLaptop) {
            $battery = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue
            if ($battery) { $analysis.IsLaptop = $true }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "SmartOptimizer" -Message "Sasi/pil bilgisi okunamadi; dizustu tespiti atlandi: $($_.Exception.Message)" }

    # 3. GPU Tespiti
    try {
        $gpus = @(Get-KaanCachedCimInstance -ClassName 'Win32_VideoController' -ErrorAction SilentlyContinue)
        $gpuVendors = New-Object System.Collections.Generic.HashSet[string]
        # PCI vendor ID from the device instance path (PCI\VEN_10DE&DEV_...), not the marketing
        # name: names vary by driver and language, and '-like "*Intel*"' misses 'INTEL' under tr-TR
        $vendorIds = @{ 'VEN_10DE' = 'NVIDIA'; 'VEN_1002' = 'AMD'; 'VEN_1022' = 'AMD'; 'VEN_8086' = 'Intel' }
        foreach ($g in $gpus) {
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

    # 4. Donanima Ozel Akilli Oneri Kurallari
    Write-KaanUiLog -Level "INFO" -Component "SmartOptimizer" -Message "Sistem: $($analysis.OSName) (Build $($analysis.OSBuild)) | CPU: $($analysis.CpuName) | Sasi: $(if ($analysis.IsLaptop) { 'Dizustu (Mobil)' } else { 'Masaustu' })"

    # Kural A: Genel Temel Guvenlik & Gizlilik
    $analysis.RecommendedTweaks.Add("WPFTweaksLsaProtection")
    $analysis.RecommendedTweaks.Add("WPFTweaksAsrTier1")
    $analysis.RecommendedTweaks.Add("WPFTweaksWin32PrioritySeparation")
    $analysis.RecommendedTweaks.Add("WPFTweaksMmcssResponsiveness")
    $analysis.OptimizationReasons.Add("LSA PPL + ASR Tier 1: Sifre hirsizligi ve ransomware kalkanı.")
    $analysis.OptimizationReasons.Add("Win32PrioritySeparation (0x26): Oyun ve on plan tepkiselligi artisi.")

    # Kural B: GPU & MPO Takilma Giderme
    if ($analysis.GpuVendors -contains "NVIDIA" -or $analysis.GpuVendors -contains "AMD") {
        $analysis.RecommendedTweaks.Add("WPFTweaksDisableMpo")
        $analysis.OptimizationReasons.Add("MPO Devre Disi: $($analysis.GpuVendors -join '/') GPU icin pencereli oyunlarda stuttering onleyici.")
    }

    # Kural C: MSI Modu & Kesme Onceligi
    $analysis.RecommendedTweaks.Add("WPFTweaksEnableMsiMode")
    $analysis.OptimizationReasons.Add("MSI Mode (High Priority): GPU ve Ethernet kesme gecikmelerini minimize eder.")

    # Kural D: CPU Cekirdek Parki & Guc Profili
    if ($analysis.IsHybridCpu) {
        $analysis.OptimizationReasons.Add("Hibrit CPU (P/E cekirdek) algilandi: Thread Director ve ECOQoS zamanlamasini korumak icin WPFTweaksPowerThrottling ve WPFTweaksDisableCpuParking atlandi.")
    } elseif ($analysis.IsAmdVcache) {
        if (-not $analysis.IsLaptop) {
            $analysis.RecommendedTweaks.Add("WPFTweaksDisableCpuParking")
            if ($analysis.CpuCores -le 8) {
                $analysis.RecommendedTweaks.Add("WPFTweaksPowerThrottling")
            }
            $analysis.OptimizationReasons.Add("AMD 3D V-Cache (X3D) algilandi: CCD0 V-Cache yerlesimi ve cekirdek zamanlama dengesi korunuyor.")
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
        $analysis.RecommendedTweaks.Add("WPFTweaksOptimizeTimerBcd")
        $analysis.RecommendedTweaks.Add("WPFTweaksCopilotRemove")
        $analysis.RecommendedTweaks.Add("WPFTweaksOfgbAds")
        $analysis.RecommendedTweaks.Add("WPFTweaksClassicContextMenu")
        $analysis.OptimizationReasons.Add("Windows 11 BCD: GlobalTimerResolutionRequests=1 ile mikrosaniyelik saat dogrulugu.")
        $analysis.OptimizationReasons.Add("Win11 Debloat: Copilot, reklamlar ve gereksiz telemetri temizligi.")

        if ($analysis.IsWin11_24H2) {
            $analysis.RecommendedTweaks.Add("WPFTweaksRecallAiDisable")
            $analysis.RecommendedTweaks.Add("WPFTweaksClickToDo")
            $analysis.OptimizationReasons.Add("Windows 11 24H2+: Recall ve Click-to-Do arka plan NPU telemetrisi kaldirildi.")
        }
    }

    # Kural F: Ag & Sifreli DNS
    $analysis.RecommendedTweaks.Add("WPFTweaksEnableLowLatencyNic")
    $analysis.RecommendedTweaks.Add("WPFCrysisNextDnsDoH")
    if (-not $isOffline) {
        $analysis.RecommendedTweaks.Add("WPFTweaksGoodbyeDpi")
        $analysis.OptimizationReasons.Add("Ag ve Sansur Kalkani: RSS CPU 2, NextDNS DoH ve otomatik Turkiye ISS DPI motoru.")
    } else {
        $analysis.OptimizationReasons.Add("Cevrimdisi kip: GoodbyeDPI atlandi; RSS CPU 2 ve NextDNS DoH yerelde onerildi.")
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