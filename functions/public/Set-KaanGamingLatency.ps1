function Set-KaanGamingLatency {
    <#
    .SYNOPSIS
        E-Spor sifir-gecikme (Zero-Ping), MMCSS ve DPC/ISR oncelik ayarlarini uygular veya geri alir.
    .DESCRIPTION
        Valleyofdoom/PC-Tuning, AmitXWx/GamingPCSetup ve NicholasBly/Windows-11-Latency-Optimization
        repolarindan derlenen e-spor MMCSS ve ag gecikme azaltma anahtarlarini guvenle uygular:
        - SystemResponsiveness = 10 (MMCSS ag kuyruk gecikmesini optimize eder)
        - NetworkThrottlingIndex = 10 (Windows ag ve MMCSS dengeli onceliklendirmesi)
        - Games Task: GPU Priority = 8, Priority = 6, Scheduling Category = High, SFIO Priority = High
        - TCP Fast Open & Nagle algoritmasi optimizasyonu
    .PARAMETER Undo
        Degisiklikleri orijinal Windows varsayilanlarina geri dondurur.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $bundleName = "GamingLatency_MMCSS"

    if ($Undo) {
        Write-KaanUiLog -Level "INFO" -Component "Gaming" -Message "E-Spor MMCSS ve gecikme ayarlari geri aliniyor..."
        $ok = Restore-KaanPolicyBundle -BundleName $bundleName -Component "Gaming" -DryRun:$isDryRun

        # ASIMETRI: uygulama yolu (asagida) MMCSS demetine EK OLARAK
        # Set-KaanTcpGlobalTuning ve Set-KaanNicLatencyTuning alt modullerini de
        # tetikliyor. Geri alma bunlari cagirmayinca TCP yigin ayarlari ve NIC
        # surucu anahtarlari kalici olarak degismis kaliyordu; kullanici
        # "geri alindi" mesajini gorup sistemi orijinal saniyordu.
        foreach ($alt in @('Set-KaanTcpGlobalTuning', 'Set-KaanNicLatencyTuning')) {
            if (-not (Get-Command $alt -ErrorAction SilentlyContinue)) { continue }
            $altSonuc = & $alt -Undo -DryRun:$isDryRun
            if ($altSonuc -is [bool] -and -not $altSonuc) {
                Write-KaanUiLog -Level "WARN" -Component "Gaming" -Message "$alt geri alinamadi; ayrinti icin gunluge bakin."
                $ok = $false
            }
        }

        if ($ok) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Gaming" -Message "E-Spor MMCSS, TCP ve NIC ayarlari basariyla geri alindi."
        }
        return $ok
    }

    Write-KaanUiLog -Level "INFO" -Component "Gaming" -Message "E-Spor sifir-gecikme (Zero-Ping) & MMCSS ayarlari uygulaniyor..."

    $values = @(
        # 1. Multimedia Class Scheduler Service (MMCSS)
        @{
            Path  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
            Name  = 'SystemResponsiveness'
            Type  = 'DWord'
            Value = 10
        },
        @{
            Path  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
            Name  = 'NetworkThrottlingIndex'
            Type  = 'DWord'
            Value = 10
        },
        @{
            Path  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
            Name  = 'NoLazyMode'
            Type  = 'DWord'
            Value = 1
        },
        # 2. Games Task Profile
        @{
            Path  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
            Name  = 'GPU Priority'
            Type  = 'DWord'
            Value = 8
        },
        @{
            Path  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
            Name  = 'Priority'
            Type  = 'DWord'
            Value = 6
        },
        @{
            Path  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
            Name  = 'Scheduling Category'
            Type  = 'String'
            Value = 'High'
        },
        @{
            Path  = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
            Name  = 'SFIO Priority'
            Type  = 'String'
            Value = 'High'
        },
        # 3. Process Priority Quantum Separation (Foreground Boost: 0x26 = 38)
        @{
            Path  = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'
            Name  = 'Win32PrioritySeparation'
            Type  = 'DWord'
            Value = 38
        }
    )

    $result = Set-KaanPolicyBundle -BundleName $bundleName -Values $values -Component "Gaming" -DryRun:$isDryRun
    if ($result) {
        # TCP & NIC gecikme alt modullerini de tetikle
        Set-KaanTcpGlobalTuning -DryRun:$isDryRun | Out-Null
        Set-KaanNicLatencyTuning -DryRun:$isDryRun | Out-Null
        Write-KaanUiLog -Level "SUCCESS" -Component "Gaming" -Message "E-Spor MMCSS, GPU onceligi ve sifir-gecikme ag ayarlari uygulandi!"
    }
    return $result
}
