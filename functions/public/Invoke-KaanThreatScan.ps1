function Invoke-KaanThreatScan {
    <#
    .SYNOPSIS
        Stealer, RAT ve yetkisiz baslangic kalintilarini derinlemesine tarar (Salt Okunur).
    .DESCRIPTION
        PersistenceSniper ve ThreatHunter modelleri uzerinden:
        - HKCU / HKLM Run & RunOnce anahtarlari
        - Startup (Baslangic) klasoru dosyalari
        - IFEO Debugger ve AppInit_DLLs kancalari
        - Winlogon Userinit & Shell degisiklikleri
        - WMI Olay Abonelikleri (Event Consumer / Filter)
        - Yetkisiz baslangic servisleri
        Herhangi bir sisteme yazma yapmaz, salt okunur raporlar.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "ThreatScan" -Message "Stealer ve RAT kalinti taramasi baslatiliyor..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ThreatScan" -Message "[DryRun] Kalinti ve tehdit taramasi calistirilacak."
        return $true
    }

    try {
        $findings = Invoke-KaanPersistenceScan -IncludeLowSignal
        $reviewItems = @($findings | Where-Object { $_.Risk -eq 'review' })
        $infoItems   = @($findings | Where-Object { $_.Risk -eq 'info' })

        Write-Host "`n====================================================================" -ForegroundColor Cyan
        Write-Host "       STEALER & TEHDIT KALINTI TARAMA RAPORU (SALT OKUNUR)       " -ForegroundColor Cyan
        Write-Host "====================================================================" -ForegroundColor Cyan
        Write-Host " Toplam Incelenen Girdi: $($findings.Count)" -ForegroundColor Gray
        Write-Host " Supheli / Inceleme Gerektiren: $($reviewItems.Count)" -ForegroundColor $(if ($reviewItems.Count -gt 0) { "Yellow" } else { "Green" })

        foreach ($r in $reviewItems) {
            Write-Host " [!] $($r.Technique) -> $($r.Name) ($($r.Location))`n     Deger: $($r.Value)" -ForegroundColor Yellow
        }

        if ($reviewItems.Count -eq 0) {
            Write-Host " [+] Kritik baslangic kancasi veya supheli persistence bulunamadi." -ForegroundColor Green
        }
        Write-Host "====================================================================`n" -ForegroundColor Cyan

        Write-KaanUiLog -Level "SUCCESS" -Component "ThreatScan" -Message "Tarama tamamlandi. Supheli: $($reviewItems.Count), Guvenli: $($infoItems.Count)"
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "ThreatScan" -Message "Tarama sirasinda hata: $($_.Exception.Message)"
        return $false
    }
}
