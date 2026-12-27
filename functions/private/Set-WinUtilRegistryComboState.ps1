function Set-WinUtilRegistryComboState {
    <#
    .SYNOPSIS
        Applies and verifies a config-defined registry combo-box state.

    .PARAMETER Registry
        Registry settings containing a value mapping for each supported state.

    .PARAMETER State
        The state name to apply.

    .PARAMETER Undo
        Restores the previously backed up registry values (or each entry's OriginalValue if no backup exists).
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)]
        $Registry,

        [string]$State,

        [switch]$Undo
    )

    $getComboBackupPath = {
        param($RegItems, [switch]$Legacy)
        $keys = @($RegItems | ForEach-Object { "$($_.Path)|$($_.Name)" } | Sort-Object) -join "`n"
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try {
            $bytes = [System.Text.Encoding]::UTF8.GetBytes($keys)
            $hashBytes = $sha.ComputeHash($bytes)
            $hash = ([System.BitConverter]::ToString($hashBytes) -replace '-', '').Substring(0, 12).ToLowerInvariant()
        } finally {
            $sha.Dispose()
        }
        $backupDir = if ($Legacy) {
            if (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue) {
                Get-KaanLegacyBackupRoot
            } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
                Join-Path $env:LocalAppData 'winutil\backups'
            } else {
                $null
            }
        } elseif (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
            Get-KaanUnifiedBackupRoot
        } elseif ($null -ne $sync -and $sync.winutildir) {
            Join-Path $sync.winutildir 'backups'
        } else {
            Join-Path $env:LocalAppData 'winutil\backups'
        }
        if ([string]::IsNullOrWhiteSpace($backupDir)) { return $null }
        return (Join-Path $backupDir "ComboState_$hash.json")
    }

    if ($Undo) {
        if (Test-KaanDryRunBlocked -Action "Kayit defteri durumu geri alma") {
            throw "Deneme kipi (DryRun) acik: geri alma uygulanmadi, sistem degistirilmedi."
        }
        $backupPath = & $getComboBackupPath $Registry
        if (-not (Test-Path -LiteralPath $backupPath -PathType Leaf)) {
            $legacyComboPath = & $getComboBackupPath $Registry -Legacy
            if (-not [string]::IsNullOrWhiteSpace($legacyComboPath) -and (Test-Path -LiteralPath $legacyComboPath -PathType Leaf)) {
                $backupPath = $legacyComboPath
            }
        }
        if (Test-Path -LiteralPath $backupPath -PathType Leaf) {
            try {
                $backupEntries = @(Get-Content -LiteralPath $backupPath -Raw -Encoding UTF8 | ConvertFrom-Json)
                foreach ($entry in $backupEntries) {
                    $setting = @($Registry | Where-Object { $_.Path -eq $entry.Path -and $_.Name -eq $entry.Name }) | Select-Object -First 1
                    if ($null -eq $setting) { continue }
                    $restoreVal = if ($entry.Exists) { $entry.Value } else { "<RemoveEntry>" }
                    Set-WinUtilRegistry -Name $setting.Name -Path $setting.Path -Type $setting.Type -Value $restoreVal
                }
                Remove-Item -LiteralPath $backupPath -Force -ErrorAction SilentlyContinue
                return
            } catch {
                if (Get-Command Write-WinUtilLog -ErrorAction SilentlyContinue) {
                    Write-WinUtilLog -Level "WARN" -Component "Registry" -Message "Combobox yedeginden geri yukleme basarisiz ($backupPath): $($_.Exception.Message)"
                }
            }
        }
        foreach ($setting in @($Registry)) {
            $fallback = if ($setting.PSObject.Properties['OriginalValue'] -and -not [string]::IsNullOrWhiteSpace([string]$setting.OriginalValue)) {
                [string]$setting.OriginalValue
            } else {
                "<RemoveEntry>"
            }
            Set-WinUtilRegistry -Name $setting.Name -Path $setting.Path -Type $setting.Type -Value $fallback
        }
        return
    }

    if ([string]::IsNullOrWhiteSpace($State) -or ($Registry[0].Values.PSObject.Properties.Name -notcontains $State)) {
        throw "Unknown registry state '$State'."
    }

    # The combo box handler reports a throw and puts the previous selection back, which is
    # exactly what DryRun should look like
    if (Test-KaanDryRunBlocked -Action "Kayit defteri durumu: $State") {
        throw "Deneme kipi (DryRun) acik: '$State' uygulanmadi, sistem degistirilmedi."
    }

    # Preserve exact prior values so a partial update can be rolled back.
    $previousValues = foreach ($setting in @($Registry)) {
        $currentValue = Get-WinUtilRegistryComboValue -Setting $setting
        [pscustomobject]@{ Setting = $setting; Exists = $currentValue.Exists; Value = $currentValue.Value }
    }

    # First-backup-wins: persist original pre-change state for Invoke-WinUtilTweaks -undo / Invoke-WPFundoall
    try {
        $backupPath = & $getComboBackupPath $Registry
        if (-not (Test-Path -LiteralPath $backupPath -PathType Leaf)) {
            $backupDir = Split-Path -Parent $backupPath
            if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) {
                New-Item -Path $backupDir -ItemType Directory -Force | Out-Null
            }
            $serializable = @($previousValues | ForEach-Object {
                [pscustomobject]@{
                    Path   = $_.Setting.Path
                    Name   = $_.Setting.Name
                    Type   = $_.Setting.Type
                    Exists = [bool]$_.Exists
                    Value  = $_.Value
                }
            })
            $comboJson = $serializable | ConvertTo-Json -Depth 4
            if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
                Write-KaanAtomicTextFile -Path $backupPath -Content $comboJson -Encoding ([System.Text.UTF8Encoding]::new($false))
            } else {
                $comboJson | Set-Content -LiteralPath $backupPath -Encoding UTF8 -Force
            }
        }
    } catch {
        if (Get-Command Write-WinUtilLog -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Level "WARN" -Component "Registry" -Message "Combobox yedegi kaydedilemedi: $($_.Exception.Message)"
        }
    }

    try {
        foreach ($setting in @($Registry)) {
            $configuredValue = $setting.Values.PSObject.Properties[$State].Value
            $previousValue = $previousValues | Where-Object Setting -EQ $setting
            if ($configuredValue -ne "<RemoveEntry>" -or $previousValue.Exists) {
                Set-WinUtilRegistry -Name $setting.Name -Path $setting.Path -Type $setting.Type -Value $configuredValue
            }
        }

        # Set-WinUtilRegistry reports write errors without throwing, so verify each result explicitly.
        foreach ($setting in @($Registry)) {
            $configuredValue = $setting.Values.PSObject.Properties[$State].Value
            $currentValue = Get-WinUtilRegistryComboValue -Setting $setting
            $writeMatches = if ($configuredValue -eq "<RemoveEntry>") {
                -not $currentValue.Exists
            } else {
                $currentValue.Exists -and [string]$currentValue.Value -eq [string]$configuredValue
            }
            if (-not $writeMatches) {
                throw "The registry values did not match the requested state."
            }
        }
    } catch {
        $applyError = $_.Exception.Message
        if ([string]::IsNullOrWhiteSpace($applyError)) {
            $applyError = "The registry values did not match the requested state."
        }
        $rollbackFailed = $false
        foreach ($previousValue in $previousValues) {
            try {
                $currentValue = Get-WinUtilRegistryComboValue -Setting $previousValue.Setting
                if ($previousValue.Exists -or $currentValue.Exists) {
                    $rollbackValue = if ($previousValue.Exists) { $previousValue.Value } else { "<RemoveEntry>" }
                    Set-WinUtilRegistry -Name $previousValue.Setting.Name -Path $previousValue.Setting.Path -Type $previousValue.Setting.Type -Value $rollbackValue
                }
                $restoredValue = Get-WinUtilRegistryComboValue -Setting $previousValue.Setting
                if ($restoredValue.Exists -ne $previousValue.Exists -or ($restoredValue.Exists -and [string]$restoredValue.Value -ne [string]$previousValue.Value)) {
                    $rollbackFailed = $true
                }
            } catch {
                $rollbackFailed = $true
            }
        }
        if ($rollbackFailed) {
            throw "Unable to apply registry state '$State': $applyError. The previous registry state could not be restored."
        }
        throw "Unable to apply registry state '$State': $applyError"
    }
}
