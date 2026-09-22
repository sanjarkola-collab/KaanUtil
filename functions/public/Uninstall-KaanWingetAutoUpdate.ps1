function Uninstall-KaanWingetAutoUpdate {
    <#
    .SYNOPSIS
        Winget otomatik güncelleme zamanlanmış görevini (WAU) sistemden kaldırır.
    #>
    [CmdletBinding()]
    param([switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $taskName = "KaanUtil-Winget-AutoUpdate"

    Write-KaanUiLog "Winget Otomatik Guncelleme gorevi kaldiriliyor..." -Level "INFO" -Component "Tweak"

    if ($isDryRun) {
        Write-Host "  [DryRun] $taskName kaldirma islemi simule edildi." -ForegroundColor Yellow
        return $true
    }

    try {
        Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
        Write-KaanUiLog "Winget Otomatik Guncelleme gorevi basariyla kaldirildi." -Level "SUCCESS" -Component "Tweak"
        return $true
    } catch {
        Write-KaanUiLog "Winget otomatik guncelleme gorevi kaldirilamadi: $($_.Exception.Message)" -Level "ERROR" -Component "Tweak"
        return $false
    }
}
