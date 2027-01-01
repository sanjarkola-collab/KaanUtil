function Invoke-WPFUpdatesdefault {
    <#

    .SYNOPSIS
        Resets Windows Update settings to default

    #>
    if (Get-Command -Name 'Test-KaanDryRunBlocked' -ErrorAction SilentlyContinue) {
        if (Test-KaanDryRunBlocked -Action 'Windows Update Default' -Component 'Updates') { return }
    } elseif ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true) {
        Write-WinUtilLog -Level "INFO" -Component "Updates" -Message "[DryRun] Windows Update varsayilan ayarlara dondurme atlandi."
        return
    }
    Write-WinUtilLog -Component "Updates" -Message "Resetting Windows Update settings to default."

    Write-Host "Removing Windows Update settings managed by KaanUtil..." -ForegroundColor Green
    Write-WinUtilLog -Component "Updates" -Message "Removing Windows Update registry values managed by KaanUtil."

    $registryValues = @(
        @{
            Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU"
            Names = @("NoAutoUpdate", "AUOptions", "NoAutoRebootWithLoggedOnUsers", "AUPowerManagement")
        },
        @{
            Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate"
            Names = @("ExcludeWUDriversInQualityUpdate", "DeferFeatureUpdates", "DeferFeatureUpdatesPeriodInDays", "DeferQualityUpdates", "DeferQualityUpdatesPeriodInDays")
        },
        @{
            Path = "HKLM:\SOFTWARE\Microsoft\WindowsUpdate\UX\Settings"
            Names = @("BranchReadinessLevel", "DeferFeatureUpdatesPeriodInDays", "DeferQualityUpdatesPeriodInDays")
        },
        @{
            Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Device Metadata"
            Names = @("PreventDeviceMetadataFromNetwork")
        },
        @{
            Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DriverSearching"
            Names = @("DontPromptForWindowsUpdate", "DontSearchWindowsUpdate", "DriverUpdateWizardWuSearchEnabled")
        },
        @{
            Path = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config"
            Names = @("DODownloadMode")
        }
    )

    foreach ($registryEntry in $registryValues) {
        foreach ($valueName in $registryEntry.Names) {
            Remove-ItemProperty -Path $registryEntry.Path -Name $valueName -ErrorAction SilentlyContinue
        }
    }

    $explorerPolicyPath = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"
    $settingsPageVisibility = (Get-ItemProperty -Path $explorerPolicyPath -Name "SettingsPageVisibility" -ErrorAction SilentlyContinue).SettingsPageVisibility
    if (-not [string]::IsNullOrWhiteSpace([string]$settingsPageVisibility)) {
        $spvText = ([string]$settingsPageVisibility).Trim()
        if ($spvText.StartsWith("hide:", [System.StringComparison]::OrdinalIgnoreCase)) {
            $hasWindowsUpdate = $false
            $remainingTokens = [System.Collections.Generic.List[string]]::new()
            $seenTokens = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($part in ($spvText.Substring(5) -split ';')) {
                $token = $part.Trim().ToLowerInvariant()
                if ([string]::IsNullOrWhiteSpace($token)) { continue }
                if ([string]::Equals($token, 'windowsupdate', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $hasWindowsUpdate = $true
                    continue
                }
                if ($seenTokens.Add($token)) {
                    $remainingTokens.Add($token)
                }
            }
            if ($hasWindowsUpdate) {
                Write-Host "Removing the legacy Windows Update page restriction..."
                Write-WinUtilLog -Component "Updates" -Message "Removing the legacy Windows Update settings page restriction."
                if ($remainingTokens.Count -eq 0) {
                    Remove-ItemProperty -Path $explorerPolicyPath -Name "SettingsPageVisibility" -ErrorAction SilentlyContinue
                } else {
                    Set-ItemProperty -Path $explorerPolicyPath -Name "SettingsPageVisibility" -Type String -Value ("hide:" + ($remainingTokens -join ';')) -Force -ErrorAction SilentlyContinue
                }
            }
        }
    }

    Write-Host "Reenabling Windows Update Services..." -ForegroundColor Green
    Write-WinUtilLog -Component "Updates" -Message "Restoring Windows Update service startup types."

    # Windows defaults: BITS and wuauserv Manual, UsoSvc Automatic, WaaSMedicSvc Manual. The helper
    # reports failure and writes WaaSMedicSvc, which refuses Set-Service, through the registry.
    $failures = [System.Collections.Generic.List[string]]::new()
    foreach ($service in @(
            @{ Name = 'BITS'; StartupType = 'Manual' },
            @{ Name = 'wuauserv'; StartupType = 'Manual' },
            @{ Name = 'UsoSvc'; StartupType = 'Automatic'; Start = $true },
            @{ Name = 'WaaSMedicSvc'; StartupType = 'Manual' })) {
        Write-Host "Restoring $($service.Name) to $($service.StartupType)."
        Write-WinUtilLog -Component "Updates" -Message "Restoring $($service.Name) service to $($service.StartupType)."
        if (-not (Set-KaanWindowsUpdateService -Name $service.Name -StartupType $service.StartupType -Start:([bool]$service.Start))) { $failures.Add($service.Name) }
    }

    Write-Host "Enabling update related scheduled tasks..." -ForegroundColor Green
    Write-WinUtilLog -Component "Updates" -Message "Enabling the update related scheduled tasks that were enabled before."

    $Tasks =
        '\Microsoft\Windows\InstallService\*',
        '\Microsoft\Windows\UpdateOrchestrator\*',
        '\Microsoft\Windows\UpdateAssistant\*',
        '\Microsoft\Windows\WaaSMedic\*',
        '\Microsoft\Windows\WindowsUpdate\*',
        '\Microsoft\WindowsUpdate\*'

    # Only the tasks "Devre disi" recorded as enabled; enabling every task under these paths also
    # turned on the ones Windows ships disabled (WakeUpAndContinueUpdates, WakeUpAndScanForUpdates)
    if (-not (Restore-KaanUpdateTaskState -TaskPaths $Tasks)) { $failures.Add('zamanlanmis gorevler') }

    if ($failures.Count -gt 0) {
        throw "Windows Update varsayilanlari eksik geri yuklendi: $($failures -join ', ')."
    }

    Write-Host "Note: You must restart your system in order for all changes to take effect." -ForegroundColor Yellow
    Write-WinUtilLog -Component "Updates" -Message "Windows Update default workflow completed. Restart required."
    if (Get-Command -Name 'Update-KaanUpdatesStatusBadge' -ErrorAction SilentlyContinue) { Update-KaanUpdatesStatusBadge }
}
