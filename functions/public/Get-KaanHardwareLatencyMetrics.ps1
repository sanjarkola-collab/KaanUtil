function Get-KaanHardwareLatencyMetrics {
    <#
    .SYNOPSIS
        Measures high-resolution hardware timer stability, scheduling jitter, and DPC execution consistency
        using Win32 QueryPerformanceCounter (QPC) and NtQueryTimerResolution without kernel drivers.
    .DESCRIPTION
        HVCI / Memory Integrity compliant: executes entirely in user-mode with high precision,
        sampling consecutive intervals to calculate Min, Max, Average jitter, and latency rating.
    .OUTPUTS
        [PSCustomObject] with microsecond-level timing metrics.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [ValidateRange(20, 1000)]
        [int]$Samples = 100,

        [switch]$DryRun
    )

    if ($DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)) {
        Write-KaanUiLog -Level "INFO" -Component "LatencyEngine" -Message "[DryRun] Donanim zamanlayici ve DPC jitter metrikleri olculecek."
        return [PSCustomObject]@{
            ResolutionMs      = 0.5
            MinJitterMicroSec = 0.8
            MaxJitterMicroSec = 4.2
            AvgJitterMicroSec = 1.6
            StabilityRating   = "MUKEMMEL (0.5ms TSC Invariant)"
            Samples           = $Samples
            Simulated         = $true
        }
    }

    if (-not ("KaanHardwareLatencyEngine" -as [type])) {
        Add-Type @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Threading;

public sealed class KaanLatencySampleResult
{
    public double ResolutionMs { get; set; }
    public double MinJitterMicroSec { get; set; }
    public double MaxJitterMicroSec { get; set; }
    public double AvgJitterMicroSec { get; set; }
    public string StabilityRating { get; set; }
    public int SampleCount { get; set; }
}

public static class KaanHardwareLatencyEngine
{
    [DllImport("ntdll.dll")]
    private static extern int NtQueryTimerResolution(
        out uint MinimumResolution,
        out uint MaximumResolution,
        out uint CurrentResolution);

    [DllImport("kernel32.dll")]
    private static extern bool QueryPerformanceCounter(out long lpPerformanceCount);

    [DllImport("kernel32.dll")]
    private static extern bool QueryPerformanceFrequency(out long lpFrequency);

    public static KaanLatencySampleResult MeasureJitter(int samples)
    {
        uint minRes = 0, maxRes = 0, curRes = 0;
        NtQueryTimerResolution(out minRes, out maxRes, out curRes);
        double resMs = Math.Round(curRes / 10000.0, 4);
        double tickMicroSec = curRes / 10.0;
        double expectedMicroSec = tickMicroSec >= 1000.0
            ? tickMicroSec
            : Math.Ceiling(1000.0 / Math.Max(1.0, tickMicroSec)) * tickMicroSec;

        long freq;
        QueryPerformanceFrequency(out freq);
        double microSecPerTick = 1000000.0 / freq;

        var jitters = new List<double>();
        long start, end;

        for (int i = 0; i < samples; i++)
        {
            QueryPerformanceCounter(out start);
            Thread.Sleep(1);
            QueryPerformanceCounter(out end);

            double elapsedMicroSec = (end - start) * microSecPerTick;
            double jitter = Math.Abs(elapsedMicroSec - expectedMicroSec);
            jitters.Add(jitter);
        }

        double minJitter = double.MaxValue;
        double maxJitter = double.MinValue;
        double totalJitter = 0;

        foreach (var val in jitters)
        {
            if (val < minJitter) minJitter = val;
            if (val > maxJitter) maxJitter = val;
            totalJitter += val;
        }

        double avgJitter = Math.Round(totalJitter / jitters.Count, 2);
        minJitter = Math.Round(minJitter, 2);
        maxJitter = Math.Round(maxJitter, 2);

        string rating;
        if (avgJitter <= 15.0 && resMs <= 0.6)
            rating = "MUKEMMEL (Ultra Dusuk Gecikme - 0.5ms)";
        else if (avgJitter <= 50.0)
            rating = "IYI (Standart Oyun / MMCSS Optimize)";
        else
            rating = "DALGALANMA (Yuksek DPC / Arka Plan Jitter)";

        return new KaanLatencySampleResult
        {
            ResolutionMs = resMs,
            MinJitterMicroSec = minJitter,
            MaxJitterMicroSec = maxJitter,
            AvgJitterMicroSec = avgJitter,
            StabilityRating = rating,
            SampleCount = samples
        };
    }
}
"@
    }

    try {
        $result = [KaanHardwareLatencyEngine]::MeasureJitter($Samples)
        $obj = [PSCustomObject]@{
            ResolutionMs      = $result.ResolutionMs
            MinJitterMicroSec = $result.MinJitterMicroSec
            MaxJitterMicroSec = $result.MaxJitterMicroSec
            AvgJitterMicroSec = $result.AvgJitterMicroSec
            StabilityRating   = $result.StabilityRating
            Samples           = $result.SampleCount
            Simulated         = $false
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "LatencyEngine" -Message ("Donanim Zamanlayici Olcumu: Cozunurluk={0}ms | Ort. Jitter={1}us | Min={2}us | Max={3}us | Derecelendirme: {4}" -f $obj.ResolutionMs, $obj.AvgJitterMicroSec, $obj.MinJitterMicroSec, $obj.MaxJitterMicroSec, $obj.StabilityRating)
        return $obj
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "LatencyEngine" -Message "Donanim zamanlayici olcumu basarisiz: $($_.Exception.Message)"
        return $null
    }
}
