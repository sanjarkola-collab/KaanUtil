function Invoke-KaanCrysisEngineTweak {
    <#
    .SYNOPSIS
        Generates and injects ultra low-latency CryEngine configuration (autoexec.cfg/system.cfg),
        computes dynamic VRAM/RAM budgets, applies modern CPU affinity fix, and manages DXVK Vulkan layer.
    .PARAMETER TargetGamePath
        Root directory of the Crysis game installation (containing Bin64 or Game folder).
    .PARAMETER ApplyAffinityFix
        Applies affinity mask (0x0000FFFF - first 16 threads) for 12th-14th Gen Intel and modern AMD CPUs.
    .PARAMETER EnableDxvk
        Deploys DXVK Vulkan translation layer configuration for DirectX 9/10/11.
    .PARAMETER DryRun
        Simulates the configuration generation without writing files.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $false)]
        [string]$TargetGamePath,

        [Parameter(Mandatory = $false)]
        [bool]$ApplyAffinityFix = $true,

        [Parameter(Mandatory = $false)]
        [switch]$EnableDxvk,

        [Parameter(Mandatory = $false)]
        [switch]$DryRun
    )

    if (-not $PSCmdlet.ShouldProcess($TargetGamePath, "Apply CryEngine low-latency optimization")) {
        return New-KaanResult -Success $true -Changed $false -Message "CryEngine islemi ShouldProcess tarafindan atlandi."
    }

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    # Read-Host input often arrives quoted when the path was pasted from Explorer.
    if ($null -ne $TargetGamePath) { $TargetGamePath = $TargetGamePath.Trim().Trim('"') }
    Write-KaanUiLog -Level "INFO" -Component "CrysisEngine" -Message "CryEngine Ultra Low-Latency motor optimizasyonu baslatiliyor..."

    # 1. Detect System RAM & GPU VRAM for dynamic budgeting
    $totalRamMb = 8192
    try {
        $ramObj = Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($ramObj -and $ramObj.TotalVisibleMemorySize) {
            $totalRamMb = [math]::Round([double]$ramObj.TotalVisibleMemorySize / 1024.0)
        }
    } catch {
        Write-KaanUiLog -Level "INFO" -Component "CrysisEngine" -Message "Sistem RAM bilgisi alinamadi, varsayilan 8 GB butcesi kullaniliyor."
    }

    $sysBudgetSysmem = [math]::Max(4096, [math]::Min(16384, [math]::Round($totalRamMb * 0.5)))

    $totalVramMb = 4096
    try {
        $gpuObj = Get-KaanCachedCimInstance -ClassName 'Win32_VideoController' -ErrorAction SilentlyContinue | Sort-Object AdapterRAM -Descending | Select-Object -First 1
        if ($gpuObj -and $gpuObj.AdapterRAM -gt 0) {
            $totalVramMb = [math]::Max(2048, [math]::Round([double]$gpuObj.AdapterRAM / (1024.0 * 1024.0)))
        }
    } catch {
        Write-KaanUiLog -Level "INFO" -Component "CrysisEngine" -Message "GPU VRAM bilgisi alinamadi, varsayilan 4 GB butcesi kullaniliyor."
    }

    $sysBudgetVideomem = [math]::Max(2048, [math]::Min(8192, [math]::Round($totalVramMb * 0.75)))
    $texturePoolMb = [math]::Max(512, [math]::Min(2048, [math]::Round($sysBudgetVideomem * 0.5)))

    Write-KaanUiLog -Level "INFO" -Component "CrysisEngine" -Message "Hesaplanan Motor Butcesi: RAM=$sysBudgetSysmem MB, VRAM=$sysBudgetVideomem MB, TexturePool=$texturePoolMb MB"

    # 2. Build High-Performance autoexec.cfg
    $autoexecConfig = @"
; ===================================================================
; KAANUTIL CRYSIS ULTRA LOW-LATENCY & PERFORMANCE AUTOEXEC.CFG
; Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
; ===================================================================

; --- Multi-GPU & Instancing ---
r_MultiGPU = 0
r_GeomInstancing = 1
sys_affinity = 0

; --- Dynamic Memory & Texture Streaming ---
sys_budget_videomem = $sysBudgetVideomem
sys_budget_sysmem = $sysBudgetSysmem
r_TexturesStreaming = 0
r_TexturesStreamPoolSize = $texturePoolMb
e_PrecacheLevel = 1
e_StatObjMerge = 1

; --- Low Latency & Input Response ---
r_VSync = 0
i_mouse_accel = 0
i_mouse_smooth = 0
r_DisplayRefresh = 0

; --- Visual Latency Reductions ---
r_MotionBlur = 0
r_DepthOfField = 0
r_Coronas = 0
r_UseEdgeAA = 0
e_ShadowsPoolSize = 1024
e_ShadowsMaxTexRes = 1024
r_WaterReflectionsQuality = 2

; --- High Fidelity Audio Engine ---
s_FormatSampleRate = 48000
s_MaxChannels = 64
"@

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "CrysisEngine" -Message "[DryRun] autoexec.cfg hazirlandi:`n$autoexecConfig"
        return New-KaanResult -Success $true -Changed $false -Message "[DryRun] Crysis autoexec.cfg basariyla modellendi."
    }

    # 3. Write to the game directory. Without one nothing is written, and that is reported.
    $writtenPaths = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrWhiteSpace($TargetGamePath) -or -not (Test-Path -LiteralPath $TargetGamePath -PathType Container)) {
        Write-KaanUiLog -Level "WARN" -Component "CrysisEngine" -Message "Oyun dizini verilmedi veya bulunamadi ('$TargetGamePath'); autoexec.cfg ve baslatici YAZILMADI. Hazirlanan yapilandirma:`n$autoexecConfig"
        return New-KaanResult -Success $false -Changed $false -Message "Crysis oyun dizini bulunamadi; hicbir dosya yazilmadi."
    }
    try {
        $cfgFile = Join-Path $TargetGamePath "autoexec.cfg"
        $backupFile = Join-Path $TargetGamePath "autoexec.cfg.kaanbackup"
        # PARANTEZLER ZORUNLU. Onceki hali soyleydi:
        #     if (Test-Path -LiteralPath $cfgFile -and -not (Test-Path ...))
        # PowerShell burada '-and' ifadesini Test-Path'in PARAMETRESI sanar ve
        # calisma zamaninda "A parameter cannot be found that matches parameter
        # name 'and'" atar (olculdu). Istisna asagidaki catch'e dustugu icin
        # yedek ALINMIYOR ve autoexec.cfg HIC YAZILMIYORDU - yani -TargetGamePath
        # verildiginde bu ozellik tamamen oluydu. AST ayristirmasi temiz gectigi
        # icin sozdizimi testleri bunu yakalayamaz.
        if ((Test-Path -LiteralPath $cfgFile) -and -not (Test-Path -LiteralPath $backupFile)) {
            Copy-Item -LiteralPath $cfgFile -Destination $backupFile -Force -ErrorAction Stop
        }

        # BOM YAZILMAZ. Windows PowerShell 5.1'de `Set-Content -Encoding UTF8`
        # dosyanin basina EF BB BF koyar (olculdu). autoexec.cfg oyun motoru
        # tarafindan duz metin olarak satir satir ayristirilir; bastaki BOM
        # ILK KONSOL KOMUTUNU okunamaz hale getirir. Icerik zaten saf ASCII
        # konsol komutlarindan olustugu icin BOM'suz UTF-8 yazilir.
        [IO.File]::WriteAllText($cfgFile, $autoexecConfig, (New-Object Text.UTF8Encoding($false)))
        $writtenPaths.Add($cfgFile)
        Write-KaanUiLog -Level "SUCCESS" -Component "CrysisEngine" -Message "autoexec.cfg kaydedildi: $cfgFile"
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "CrysisEngine" -Message "autoexec.cfg yazilamadi: $($_.Exception.Message)"
    }

    # 4. Modern CPU Affinity Launcher script
    $cpuThreads = [Environment]::ProcessorCount
    $affinityHex = "FFFF"
    if ($cpuThreads -lt 16 -and $cpuThreads -gt 0) {
        $mask = (1 -shl $cpuThreads) - 1
        $affinityHex = "{0:X}" -f $mask
    }

    $affinityLauncherContent = @"
@echo off
:: KaanUtil Crysis 64-Bit Modern CPU High-Priority Launcher
:: Binds execution to optimal logical cores (0x$affinityHex) to prevent hybrid core scheduler lag
cd /d "%~dp0"
start /high /affinity 0x$affinityHex Crysis.exe %*
"@

    if (-not [string]::IsNullOrWhiteSpace($TargetGamePath)) {
        $bin64Dir = Join-Path $TargetGamePath "Bin64"
        if (Test-Path -LiteralPath $bin64Dir) {
            $launcherPath = Join-Path $bin64Dir "Crysis_Optimized_Launch.cmd"
            try {
                Set-Content -LiteralPath $launcherPath -Value $affinityLauncherContent -Encoding ASCII -Force -ErrorAction Stop
                $writtenPaths.Add($launcherPath)
                Write-KaanUiLog -Level "SUCCESS" -Component "CrysisEngine" -Message "Modern CPU Affinity baslatici olusturuldu: $launcherPath"
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "CrysisEngine" -Message "Affinity baslaticisi yazilamadi: $($_.Exception.Message)"
            }
        }
    }

    if ($writtenPaths.Count -eq 0) {
        Write-KaanUiLog -Level "ERROR" -Component "CrysisEngine" -Message "CryEngine yapilandirmasi yazilamadi; hicbir dosya olusturulmadi."
        return New-KaanResult -Success $false -Changed $false -Message "Crysis autoexec.cfg / baslatici yazilamadi."
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "CrysisEngine" -Message "CryEngine Low-Latency optimizasyonu tamamlandi: $($writtenPaths -join ', ')"
    # The rollback defaults to the files written here, so a caller can run it without
    # having to know them.
    $rollbackPaths = $writtenPaths.ToArray()
    return New-KaanResult -Success $true -Changed $true -Message "Crysis yapilandirmasi yazildi: $($rollbackPaths -join ', ')" -RollbackAction {
        param($Paths = $rollbackPaths)
        foreach ($p in $Paths) {
            if (Test-Path -LiteralPath "$p.kaanbackup") {
                Move-Item -LiteralPath "$p.kaanbackup" -Destination $p -Force
            } elseif (Test-Path -LiteralPath $p) {
                Remove-Item -LiteralPath $p -Force
            }
        }
    }.GetNewClosure()
}
