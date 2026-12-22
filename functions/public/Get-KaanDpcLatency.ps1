function Get-KaanDpcLatency {
    <#
    .SYNOPSIS
        Profiles system DPC/ISR performance counters and high-resolution timer state.
    .DESCRIPTION
        Reads kernel performance counters for DPC rate, interrupt frequency,
        and queries ntdll high-precision timer resolution without introducing placebo hacks.
    #>
    [CmdletBinding()]
    param()

    Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Sistem DPC/ISR ve Timer Cozunurlugu profili cikariliyor..."

    $report = [pscustomobject]@{
        MinTimerResolutionMs = 0.0
        MaxTimerResolutionMs = 0.0
        CurrentTimerResolutionMs = 0.0
        DpcRatePerSec = 0
        InterruptRatePerSec = 0
        DpcTimePercent = 0.0
        InterruptTimePercent = 0.0
        HighLatencyDrivers = New-Object System.Collections.Generic.List[string]
        MsiRecommendation = ""
        Status = "Normal"
    }

    # 1. Timer Resolution via P/Invoke
    try {
        $typeDef = @"
using System;
using System.Runtime.InteropServices;

public class KaanTimerApi {
    [DllImport("ntdll.dll", SetLastError = true)]
    public static extern int NtQueryTimerResolution(out uint MinimumResolution, out uint MaximumResolution, out uint CurrentResolution);
}
"@
        if (-not ([System.Management.Automation.PSTypeName]'KaanTimerApi').Type) {
            Add-Type -TypeDefinition $typeDef -ErrorAction SilentlyContinue
        }

        if (([System.Management.Automation.PSTypeName]'KaanTimerApi').Type) {
            [uint32]$min = 0
            [uint32]$max = 0
            [uint32]$cur = 0
            $status = [KaanTimerApi]::NtQueryTimerResolution([ref]$min, [ref]$max, [ref]$cur)
            if ($status -eq 0) {
                # Values are in 100ns units -> divide by 10000 to get ms
                $report.MinTimerResolutionMs = [Math]::Round(($min / 10000.0), 3)
                $report.MaxTimerResolutionMs = [Math]::Round(($max / 10000.0), 3)
                $report.CurrentTimerResolutionMs = [Math]::Round(($cur / 10000.0), 3)
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "DpcLatency" -Message "NtQueryTimerResolution cagrisi basarisiz; zamanlayici cozunurlugu raporlanamadi: $($_.Exception.Message)" }

    # 2. Performance Counters (Get-Counter primary, CIM fallback for non-English/Turkish Windows)
    $countersPopulated = $false
    try {
        $counters = Get-Counter -Counter @(
            "\Processor Information(_Total)\% DPC Time",
            "\Processor Information(_Total)\% Interrupt Time",
            "\Processor Information(_Total)\DPCs Queued/sec",
            "\Processor Information(_Total)\Interrupts/sec"
        ) -MaxSamples 1 -ErrorAction SilentlyContinue

        if ($counters -and $counters.CounterSamples) {
            foreach ($sample in $counters.CounterSamples) {
                if ($sample.Path -like "*% DPC Time*") { $report.DpcTimePercent = [Math]::Round($sample.CookedValue, 2); $countersPopulated = $true }
                # Get-Counter returns lower-case paths ('% interrupt time'); under tr-TR -like folds
                # the pattern's 'I' to dotless 'ı', so these two never matched. Ordinal is culture-free.
                if (([string]$sample.Path).IndexOf('% Interrupt Time', [StringComparison]::OrdinalIgnoreCase) -ge 0) { $report.InterruptTimePercent = [Math]::Round($sample.CookedValue, 2); $countersPopulated = $true }
                if ($sample.Path -like "*DPCs Queued/sec*") { $report.DpcRatePerSec = [int]$sample.CookedValue; $countersPopulated = $true }
                if (([string]$sample.Path).IndexOf('Interrupts/sec', [StringComparison]::OrdinalIgnoreCase) -ge 0) { $report.InterruptRatePerSec = [int]$sample.CookedValue; $countersPopulated = $true }
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "DpcLatency" -Message "DPC/Interrupt performans sayaclari okunamadi: $($_.Exception.Message)" }

    if (-not $countersPopulated) {
        try {
            $cimPerf = Get-CimInstance -ClassName 'Win32_PerfFormattedData_Counters_ProcessorInformation' -Filter "Name='_Total'" -ErrorAction Stop | Select-Object -First 1
            if ($cimPerf) {
                $report.DpcTimePercent = [Math]::Round([double]$cimPerf.PercentDPCTime, 2)
                $report.InterruptTimePercent = [Math]::Round([double]$cimPerf.PercentInterruptTime, 2)
                $report.DpcRatePerSec = [int]$cimPerf.DPCsQueuedPersec
                $report.InterruptRatePerSec = [int]$cimPerf.InterruptsPersec
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "DpcLatency" -Message "CIM performans sayaclari okunamadi: $($_.Exception.Message)"
        }
    }

    # 3. MSI Mod ve Surucu Denetimi (GPU / NIC - Audio/HDAudBus haric)
    try {
        if (Get-Command Get-KaanMsiDeviceList -ErrorAction SilentlyContinue) {
            $msiDevices = @(Get-KaanMsiDeviceList -ErrorAction SilentlyContinue)
            foreach ($dev in $msiDevices) {
                if ($dev.Category -eq 'Audio' -or $dev.Service -eq 'HDAudBus') { continue }
                if ($dev.MSISupported -ne 1) {
                    $driverTag = if ($dev.Driver -and $dev.Driver -ne 'Unknown') { " [$($dev.Driver)]" } else { "" }
                    $report.HighLatencyDrivers.Add("$($dev.Name) ($($dev.Category))$driverTag")
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "DpcLatency" -Message "MSI aygit listesi alinamadi: $($_.Exception.Message)"
    }

    if ($report.HighLatencyDrivers.Count -gt 0) {
        $report.MsiRecommendation = "Enable-KaanMsiMode -Categories @('GPU', 'Network')"
    }

    if ($report.DpcTimePercent -gt 5.0 -or $report.InterruptTimePercent -gt 5.0) {
        if ($report.HighLatencyDrivers.Count -gt 0) {
            $report.Status = "Yuksek Gecikme (Surucu Denetimi ve MSI Optimizasyonu Gerekir)"
        } else {
            $report.Status = "Yuksek Gecikme (Surucu Denetimi Gerekir)"
        }
    } elseif ($report.HighLatencyDrivers.Count -gt 0) {
        $report.Status = "MSI Modu Kapali Suruculer Var (MSI Optimizasyonu Onerilir)"
    } else {
        $report.Status = "Mukemmel (Dusuk Gecikme)"
    }

    Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Timer: $($report.CurrentTimerResolutionMs) ms | DPC: %$($report.DpcTimePercent) ($($report.DpcRatePerSec) /s) | Kesme: %$($report.InterruptTimePercent) ($($report.InterruptRatePerSec) /s)"

    return $report
}