function Uninstall-KaanSysmon {
    <#
    .SYNOPSIS
        Sysmon servisini ve sürücüsünü sistemden kaldırır.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Sysmon kaldırma işlemi başlatılıyor..."

    $status = Get-KaanSysmonStatus
    if (-not $status.Installed) {
        Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Sysmon zaten sistemde kurulu değil."
        return $true
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "[DryRun] Sysmon servisi ve sürücüsü kaldırılacak."
        return $true
    }

    $toolsDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "tools" } else { "$env:ProgramData\KaanToolbox\tools" }
    $sysmonExePath = Join-Path $toolsDir "Sysmon64.exe"

    if (-not (Test-Path -LiteralPath $sysmonExePath)) {
        $existingSysmon = Get-Command "Sysmon64.exe", "Sysmon.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($existingSysmon) { $sysmonExePath = $existingSysmon.Source }
    }

    if ($sysmonExePath -and (Test-Path -LiteralPath $sysmonExePath)) {
        try {
            $p = Start-Process -FilePath $sysmonExePath -ArgumentList "-u" -Wait -NoNewWindow -PassThru
            if ($p.ExitCode -eq 0) {
                Write-KaanUiLog -Level "SUCCESS" -Component "Sysmon" -Message "Sysmon başarıyla sistemden kaldırıldı."
                return $true
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "Sysmon kaldirma islemi basarisiz: $($_.Exception.Message)" }
    }

    # Alternatif sc stop & delete
    try {
        & sc.exe stop Sysmon 2>&1 | Out-Null
        & sc.exe delete Sysmon 2>&1 | Out-Null
        & sc.exe stop SysmonDrv 2>&1 | Out-Null
        Write-KaanUiLog -Level "SUCCESS" -Component "Sysmon" -Message "Sysmon servisi durduruldu ve silindi."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message "Sysmon kaldırılamadı: $($_.Exception.Message)"
        return $false
    }
}
