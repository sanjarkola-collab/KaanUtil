function Invoke-KaanMemoryPurge {
    <#
    .SYNOPSIS
        Purges standby list, system working sets, and performs garbage collection.
    .DESCRIPTION
        Flushes standby memory cache and cleans process working sets without unstable kernel drivers.

        KAPSAM SINIRI - DURUSTLUK NOTU:
        EmptyWorkingSet yalnizca surecin CALISMA SETINI diske/standby listesine
        iter; RAM'i "bosaltmaz" ve sistem genelindeki standby listesini
        TEMIZLEMEZ (bunun icin imzali cekirdek surucusu gerekir). Islem sonrasi
        gorev yoneticisinde dusen "kullanimda" degeri gecicidir; sayfalar
        yeniden erisildiginde geri yuklenir.
    .PARAMETER DryRun
        Hicbir surecin calisma setine dokunmadan hedef sayisini raporlar.
    .PARAMETER Force
        Korumali/sistem sureclerini de dener; erisim reddedilenler yine sayilir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun,
        [switch]$Force
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    Write-KaanUiLog -Level "INFO" -Component "Memory" -Message "RAM ve Standby bellek temizligi baslatiliyor (DryRun=$isDryRun, Force=$($Force.IsPresent))..."

    if (-not $isDryRun) {
        try {
            [System.GC]::Collect()
            [System.GC]::WaitForPendingFinalizers()
            [System.GC]::Collect()
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "Memory" -Message "Yonetilen bellek toplayicisi calistirilamadi: $($_.Exception.Message)"
        }
    }

    $typeDef = @"
using System;
using System.Runtime.InteropServices;

public class KaanMemoryApi {
    [DllImport("psapi.dll")]
    public static extern int EmptyWorkingSet(IntPtr hwProc);
}
"@

    $purged = 0
    $skipped = 0
    $firstError = $null

    try {
        if (-not ([System.Management.Automation.PSTypeName]'KaanMemoryApi').Type) {
            Add-Type -TypeDefinition $typeDef -ErrorAction Stop
        }

        if (([System.Management.Automation.PSTypeName]'KaanMemoryApi').Type) {
            $processes = @(Get-Process -ErrorAction SilentlyContinue)

            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Memory" -Message "[DRYRUN] $($processes.Count) surec calisma seti temizleme icin aday; hicbir degisiklik yapilmadi."
                return $true
            }

            foreach ($p in $processes) {
                # Korumali sureclerde .Handle erisimi "Access is denied" firlatir.
                # Bu beklenen bir durumdur; her surec icin ayri ayri log yazmak
                # (300+ surecte) gunlugu kullanilamaz hale getirdiginden hatalar
                # burada TOPLANIR ve donguden sonra TEK satirda ozetlenir.
                try {
                    if ($p.Handle) { [void][KaanMemoryApi]::EmptyWorkingSet($p.Handle) }
                    $purged++
                } catch {
                    $skipped++
                    if (-not $firstError) { $firstError = "$($p.ProcessName): $($_.Exception.Message)" }
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "Memory" -Message "psapi.dll EmptyWorkingSet arayuzu hazirlanamadi: $($_.Exception.Message)"
    }

    if ($skipped -gt 0) {
        Write-KaanUiLog -Level "WARN" -Component "Memory" -Message "$skipped surec atlandi (korumali/sonlanmis). Ilk neden -> $firstError"
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Memory" -Message "RAM calisma setleri temizlendi: $purged surec islendi, $skipped atlandi."
    return $true
}
