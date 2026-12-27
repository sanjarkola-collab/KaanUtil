function Disable-KaanMsiMode {
    <#
    .SYNOPSIS
        GPU, Ağ Kartı veya seçilen PCI aygıtlarında MSI modunu devre dışı bırakır (0 yazar).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string[]]$Categories = @('GPU', 'Network'),
        [string[]]$DeviceIds,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "MSI Modu devre dışı bırakılıyor..."

    $devices = @(Get-KaanMsiDeviceList -ShowAll:$false)
    $targetDevices = @(if ($DeviceIds -and $DeviceIds.Count -gt 0) {
        $devices | Where-Object { $DeviceIds -contains $_.DeviceID }
    } else {
        $devices | Where-Object { $Categories -contains $_.Category }
    })

    if ($targetDevices.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "Devre dışı bırakılacak aygıt bulunamadı."
        return $false
    }

    if (-not $isDryRun) {
        $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
            Get-KaanUnifiedBackupRoot
        } elseif ($sync -and $sync.winutildir) {
            Join-Path $sync.winutildir "backups"
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            Join-Path $env:LocalAppData "winutil\backups"
        } else {
            "$env:ProgramData\KaanToolbox\backups"
        }
        $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $stateList = New-Object System.Collections.Generic.List[object]
        foreach ($d in $targetDevices) {
            $oldMsi = if (Test-Path -LiteralPath $d.MsiRegPath) { (Get-ItemProperty -LiteralPath $d.MsiRegPath -Name 'MSISupported' -ErrorAction SilentlyContinue).MSISupported } else { $null }
            $oldPriority = if (Test-Path -LiteralPath $d.AffinityRegPath) { (Get-ItemProperty -LiteralPath $d.AffinityRegPath -Name 'DevicePriority' -ErrorAction SilentlyContinue).DevicePriority } else { $null }
            $oldMessageLimit = if (Test-Path -LiteralPath $d.MsiRegPath) { (Get-ItemProperty -LiteralPath $d.MsiRegPath -Name 'MessageNumberLimit' -ErrorAction SilentlyContinue).MessageNumberLimit } else { $null }
            $stateList.Add([pscustomobject]@{
                Name            = $d.Name
                Category        = $d.Category
                DeviceID        = $d.DeviceID
                MsiRegPath      = $d.MsiRegPath
                AffinityRegPath = $d.AffinityRegPath
                OldMsi          = $oldMsi
                OldPriority     = $oldPriority
                OldMessageLimit = $oldMessageLimit
            })
        }

        $canUseTrustedRoot = [bool](Get-Command -Name Get-KaanBackupRoot -ErrorAction SilentlyContinue) -and
                             [bool](Get-Command -Name Get-KaanTrustedBackupFile -ErrorAction SilentlyContinue) -and
                             (-not ($sync -and $sync.winutildir -and $sync.winutildir -like '*TestDrive*'))
        $useTrustedSave = $canUseTrustedRoot -and
                          [bool](Get-Command -Name Save-KaanTrustedBackupFile -ErrorAction SilentlyContinue) -and
                          [bool](Get-Command -Name Set-KaanSecureDirectory -ErrorAction SilentlyContinue)
        $existingBackup = if ($canUseTrustedRoot) {
            Get-KaanTrustedBackupFile -Filter 'MsiState_*.json' -Component "MSI"
        } else {
            Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'MsiState_*.json'
        }

        try {
            if ($existingBackup) {
                $trusted = $true
                if (Get-Command -Name Test-KaanTrustedStateFile -ErrorAction SilentlyContinue) {
                    $trusted = (Test-KaanTrustedStateFile -Path $existingBackup.FullName)
                }
                if ($trusted) {
                    $parsed = Get-Content -LiteralPath $existingBackup.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
                    $existingArr = @($parsed)
                    $existingIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                    foreach ($e in $existingArr) { if ($e.DeviceID) { [void]$existingIds.Add([string]$e.DeviceID) } }
                    $newEntries = @($stateList | Where-Object { -not $existingIds.Contains([string]$_.DeviceID) })
                    if ($newEntries.Count -gt 0) {
                        $mergedJson = (@($existingArr) + @($newEntries)) | ConvertTo-Json -Depth 5
                        if ($useTrustedSave) {
                            $null = Save-KaanTrustedBackupFile -Name $existingBackup.Name -Content $mergedJson -Replaces $existingBackup -Component "MSI"
                        } else {
                            [System.IO.File]::WriteAllText($existingBackup.FullName, $mergedJson, (New-Object System.Text.UTF8Encoding($false)))
                        }
                    }
                } else {
                    $existingBackup = $null
                }
            }
            if (-not $existingBackup) {
                $jsonContent = $stateList.ToArray() | ConvertTo-Json -Depth 5
                if ($useTrustedSave) {
                    $null = Save-KaanTrustedBackupFile -Name "MsiState_$timestamp.json" -Content $jsonContent -Component "MSI"
                } else {
                    if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -Path $backupDir -ItemType Directory -Force | Out-Null }
                    [System.IO.File]::WriteAllText((Join-Path $backupDir "MsiState_$timestamp.json"), $jsonContent, (New-Object System.Text.UTF8Encoding($false)))
                }
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "MSI yedegi kaydedilemedi, devre disi birakma IPTAL edildi: $($_.Exception.Message)"
            return $false
        }
    }

    $successCount = 0
    foreach ($d in $targetDevices) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "[DryRun] $($d.Name) -> MSI: Disabled (0)"
            $successCount++
            continue
        }

        try {
            if (-not (Test-Path -LiteralPath $d.MsiRegPath)) {
                New-Item -Path $d.MsiRegPath -ItemType Directory -Force | Out-Null
            }
            Set-ItemProperty -Path $d.MsiRegPath -Name "MSISupported" -Value 0 -Type DWord -Force -ErrorAction Stop

            if (Test-Path -LiteralPath $d.AffinityRegPath) {
                Remove-ItemProperty -Path $d.AffinityRegPath -Name "DevicePriority" -ErrorAction SilentlyContinue
            }

            Write-KaanUiLog -Level "SUCCESS" -Component "MSI" -Message "MSI Devre Dışı Bırakıldı: $($d.Name)"
            $successCount++
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "MSI devre dışı bırakılamadı ($($d.Name)): $($_.Exception.Message)"
        }
    }

    return ($successCount -eq $targetDevices.Count)
}
