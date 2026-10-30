function Invoke-WinUtilFeatureInstall {
    <#
    .SYNOPSIS
        Applies or undoes a Windows feature action defined in config/feature.json.
    .PARAMETER CheckBox
        The feature configuration key name (e.g. WPFFeatureshyperv).
    .PARAMETER Undo
        If specified, reverses the feature by executing UndoScript or disabling Windows optional features.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$CheckBox,

        [switch]$Undo
    )

    $action = if ($Undo) { "undo" } else { "install" }
    Write-WinUtilLog -Component "Feature" -Message "Applying feature $action action: $CheckBox"

    if (Get-Command -Name Test-KaanDryRunBlocked -ErrorAction SilentlyContinue) {
        if (Test-KaanDryRunBlocked -Action "$action feature: $CheckBox") {
            return
        }
    }

    $entry = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.feature) {
        $sync.configs.feature.$CheckBox
    } else {
        $null
    }

    if ($null -eq $entry) {
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "Feature entry not found in config: $CheckBox"
        return
    }

    if ($Undo) {
        # Script execution: execute UndoScript blocks
        if ($entry.UndoScript) {
            foreach ($script in $entry.UndoScript) {
                if ([string]::IsNullOrWhiteSpace($script)) { continue }
                Write-Host "Running Undo Script for $CheckBox"
                Write-WinUtilLog -Component "Feature" -Message "Running feature undo script for: $CheckBox"
                try {
                    Invoke-Command -ScriptBlock ([scriptblock]::Create($script)) -ErrorAction Stop
                    Write-WinUtilLog -Component "Feature" -Message "Completed feature undo script for: $CheckBox"
                } catch {
                    Write-WinUtilLog -Level "ERROR" -Component "Feature" -Message "Failed feature undo script for $($CheckBox): $($_.Exception.Message)"
                }
            }
        }

        # Optional features: disable via Disable-WindowsOptionalFeature
        if ($entry.feature) {
            foreach ($feature in $entry.feature) {
                if ([string]::IsNullOrWhiteSpace($feature)) { continue }
                Write-Host "Uninstalling $feature"
                Write-WinUtilLog -Component "Feature" -Message "Disabling Windows optional feature: $feature"
                try {
                    Disable-WindowsOptionalFeature -Online -FeatureName $feature -NoRestart -ErrorAction Stop
                    Write-WinUtilLog -Component "Feature" -Message "Disabled Windows optional feature: $feature"
                } catch {
                    Write-WinUtilLog -Level "ERROR" -Component "Feature" -Message "Failed disabling Windows optional feature $($feature): $($_.Exception.Message)"
                }
            }
        }
    } else {
        # Optional features: enable via Enable-WindowsOptionalFeature
        if ($entry.feature) {
            foreach ($feature in $entry.feature) {
                if ([string]::IsNullOrWhiteSpace($feature)) { continue }
                Write-Host "Installing $feature"
                Write-WinUtilLog -Component "Feature" -Message "Enabling Windows optional feature: $feature"
                try {
                    Enable-WindowsOptionalFeature -Online -FeatureName $feature -All -NoRestart -ErrorAction Stop
                    Write-WinUtilLog -Component "Feature" -Message "Enabled Windows optional feature: $feature"
                } catch {
                    Write-WinUtilLog -Level "ERROR" -Component "Feature" -Message "Failed enabling Windows optional feature $($feature): $($_.Exception.Message)"
                }
            }
        }

        # Script execution: execute InvokeScript blocks
        if ($entry.InvokeScript) {
            foreach ($script in $entry.InvokeScript) {
                if ([string]::IsNullOrWhiteSpace($script)) { continue }
                Write-Host "Running Script for $CheckBox"
                Write-WinUtilLog -Component "Feature" -Message "Running feature script for: $CheckBox"
                try {
                    Invoke-Command -ScriptBlock ([scriptblock]::Create($script)) -ErrorAction Stop
                    Write-WinUtilLog -Component "Feature" -Message "Completed feature script for: $CheckBox"
                } catch {
                    Write-WinUtilLog -Level "ERROR" -Component "Feature" -Message "Failed feature script for $($CheckBox): $($_.Exception.Message)"
                }
            }
        }
    }

    Write-WinUtilLog -Component "Feature" -Message "Feature $action action completed: $CheckBox"
}
