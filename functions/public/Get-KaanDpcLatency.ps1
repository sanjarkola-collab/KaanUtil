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

    # 2. Performance Counters
    try {
        $counters = Get-Counter -Counter @(
            "\Processor Information(_Total)\% DPC Time",
            "\Processor Information(_Total)\% Interrupt Time",
            "\Processor Information(_Total)\DPCs Queued/sec",
            "\Processor Information(_Total)\Interrupts/sec"
        ) -MaxSamples 1 -ErrorAction SilentlyContinue

        if ($counters -and $counters.CounterSamples) {
            foreach ($sample in $counters.CounterSamples) {
                if ($sample.Path -like "*% DPC Time*") { $report.DpcTimePercent = [Math]::Round($sample.CookedValue, 2) }
                # Get-Counter returns lower-case paths ('% interrupt time'); under tr-TR -like folds
                # the pattern's 'I' to dotless 'ı', so these two never matched. Ordinal is culture-free.
                if (([string]$sample.Path).IndexOf('% Interrupt Time', [StringComparison]::OrdinalIgnoreCase) -ge 0) { $report.InterruptTimePercent = [Math]::Round($sample.CookedValue, 2) }
                if ($sample.Path -like "*DPCs Queued/sec*") { $report.DpcRatePerSec = [int]$sample.CookedValue }
                if (([string]$sample.Path).IndexOf('Interrupts/sec', [StringComparison]::OrdinalIgnoreCase) -ge 0) { $report.InterruptRatePerSec = [int]$sample.CookedValue }
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "DpcLatency" -Message "DPC/Interrupt performans sayaclari okunamadi: $($_.Exception.Message)" }

    if ($report.DpcTimePercent -gt 5.0 -or $report.InterruptTimePercent -gt 5.0) {
        $report.Status = "Yuksek Gecikme (Surucu Denetimi Gerekir)"
    } else {
        $report.Status = "Mukemmel (Dukuk Gecikme)"
    }

    Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Timer: $($report.CurrentTimerResolutionMs) ms | DPC: %$($report.DpcTimePercent) ($($report.DpcRatePerSec) /s) | Kesme: %$($report.InterruptTimePercent) ($($report.InterruptRatePerSec) /s)"

    return $report
}