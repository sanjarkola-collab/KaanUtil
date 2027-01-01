function Invoke-WPFUpdatesdisable {
    <#

    .SYNOPSIS
        Disables Windows Update

    .NOTES
        Disabling Windows Update is not recommended. This is only for advanced users who know what they are doing.

    #>
    param([switch]$Confirmed)

    if (Get-Command -Name 'Test-KaanDryRunBlocked' -ErrorAction SilentlyContinue) {
        if (Test-KaanDryRunBlocked -Action 'Windows Update Disable' -Component 'Updates') { return }
    } elseif ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true) {
        Write-WinUtilLog -Level "INFO" -Component "Updates" -Message "[DryRun] Windows Update kapatma atlandi."
        return
    }

    if (-not $Confirmed -and -not (Confirm-WPFUpdatesdisable)) {
        return
    }

    Write-WinUtilLog -Component "Updates" -Message "Disabling Windows Update settings."

    $Tasks =
        '\Microsoft\Windows\InstallService\*',
        '\Microsoft\Windows\UpdateOrchestrator\*',
        '\Microsoft\Windows\UpdateAssistant\*',
        '\Microsoft\Windows\WaaSMedic\*',
        '\Microsoft\Windows\WindowsUpdate\*',
        '\Microsoft\WindowsUpdate\*'

    # Recorded before anything changes (first record wins): the default and security profiles
    # enable again only the tasks that were enabled, not the ones Windows ships disabled
    if (-not (Save-KaanUpdateTaskState -TaskPaths $Tasks)) {
        throw "Guncelleme gorevlerinin onceki durumu kaydedilemedi; hicbir ayar degistirilmedi."
    }

    Write-Host "Configuring registry settings..." -ForegroundColor Yellow
    Write-WinUtilLog -Component "Updates" -Message "Configuring Windows Update registry policy values for disable mode."
    $null = New-Item -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Force

    Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "NoAutoUpdate" -Type DWord -Value 1
    Set-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "AUOptions" -Type DWord -Value 1

    $null = New-Item -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config" -Force
    Set-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config" -Name "DODownloadMode" -Type DWord -Value 0

    # Set-KaanWindowsUpdateService reports failure and also handles WaaSMedicSvc, which refuses
    # Set-Service; left running, the Medic service repaired the disabled services
    $serviceFailures = [System.Collections.Generic.List[string]]::new()
    foreach ($serviceName in @("BITS", "wuauserv", "UsoSvc", "WaaSMedicSvc")) {
        Write-Host "Stopping and disabling $serviceName service."
        Write-WinUtilLog -Component "Updates" -Message "Stopping and disabling $serviceName service."
        if (-not (Set-KaanWindowsUpdateService -Name $serviceName -StartupType Disabled -Stop)) { $serviceFailures.Add($serviceName) }
    }

    $sdRoot = Join-Path $env:SystemRoot "SoftwareDistribution"
    $sdPath = Join-Path $sdRoot "*"
    $sdRemoveErrors = $null
    Remove-Item -Path $sdPath -Recurse -Force -ErrorAction SilentlyContinue -ErrorVariable sdRemoveErrors
    $listErrors = $null
    $remainingSd = @(Get-ChildItem -Path $sdRoot -Force -ErrorAction SilentlyContinue -ErrorVariable listErrors)
    if (@($sdRemoveErrors).Count -gt 0 -or @($listErrors).Count -gt 0 -or $remainingSd.Count -gt 0) {
        Write-Warning "Some files in SoftwareDistribution could not be removed."
        Write-WinUtilLog -Level "WARN" -Component "Updates" -Message "SoftwareDistribution klasoru kismen temizlenemedi (silme=$(@($sdRemoveErrors).Count), tarama=$(@($listErrors).Count), kalan=$($remainingSd.Count))."
    } else {
        Write-Host "Cleared SoftwareDistribution folder."
        Write-WinUtilLog -Component "Updates" -Message "Cleared SoftwareDistribution folder."
    }

    Write-Host "Disabling update related scheduled tasks..." -ForegroundColor Yellow
    Write-WinUtilLog -Component "Updates" -Message "Disabling update related scheduled tasks."

    foreach ($Task in $Tasks) {
        Get-ScheduledTask -TaskPath $Task -ErrorAction SilentlyContinue | Disable-ScheduledTask -ErrorAction SilentlyContinue | Out-Null
    }

    if ($serviceFailures.Count -gt 0) {
        throw "Su servisler devre disi birakilamadi: $($serviceFailures -join ', ')."
    }

    Write-Host "Note: You must restart your system in order for all changes to take effect." -ForegroundColor Yellow
    Write-WinUtilLog -Component "Updates" -Message "Windows Update disable workflow completed. Restart required."
    if (Get-Command -Name 'Update-KaanUpdatesStatusBadge' -ErrorAction SilentlyContinue) { Update-KaanUpdatesStatusBadge }
}

function Confirm-WPFUpdatesdisable {
    $confirmation = Show-WinUtilMessage `
        -Message "Disabling Windows Update stops update services, disables scheduled tasks, and clears downloaded update files. Security updates will not be installed until defaults are restored. Continue?" `
        -Title "Disable Windows Update?" `
        -Button "YesNo" `
        -Icon "Warning"

    if ($confirmation -ne "Yes") {
        Write-WinUtilLog -Component "Updates" -Message "Windows Update disable workflow cancelled."
        return $false
    }
    return $true
}
