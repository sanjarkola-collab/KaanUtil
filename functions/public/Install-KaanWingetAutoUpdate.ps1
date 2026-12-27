function Install-KaanWingetAutoUpdate {
    <#
    .SYNOPSIS
        Winget paketlerini her gün arka planda sessizce güncelleyen otomatik zamanlanmış görevi (WAU) kurar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $taskName = "KaanUtil-Winget-AutoUpdate"

    Write-KaanUiLog "Winget Gunluk Otomatik Guncelleme gorevi kuruluyor..." -Level "INFO" -Component "Tweak"

    if ($isDryRun) {
        Write-Host "  [DryRun] $taskName zamanlanmis gorevi simule edildi." -ForegroundColor Yellow
        return $true
    }

    try {
        $logDir = "$env:ProgramData\KaanToolbox\Logs"
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
        $logFile = Join-Path $logDir "WingetAutoUpdate.log"

        $cmdArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command `"Start-Transcript -Path '$logFile' -Append; winget upgrade --all --include-unknown --accept-package-agreements --accept-source-agreements --silent --disable-interactivity; Stop-Transcript`""
        $action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $cmdArgs
        $trigger = New-ScheduledTaskTrigger -Daily -At 12:00
        $currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        $principal = New-ScheduledTaskPrincipal -UserId $currentUser -LogonType Interactive -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable

        Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force -ErrorAction Stop | Out-Null
        Write-KaanUiLog "Winget Gunluk Otomatik Guncelleme gorevi basariyla aktif edildi." -Level "SUCCESS" -Component "Tweak"
        return $true
    } catch {
        Write-KaanUiLog "Winget otomatik guncelleme gorevi kurulamadi: $($_.Exception.Message)" -Level "ERROR" -Component "Tweak"
        return $false
    }
}
