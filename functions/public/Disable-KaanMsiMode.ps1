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

    $syncRef = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    $isDryRun = $DryRun -or ($null -ne $syncRef -and $syncRef.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "MSI Modu devre dışı bırakılıyor..."

    $devices = @(Get-KaanMsiDeviceList -ShowAll:$false)
    $targetDevices = @(if ($DeviceIds -and $DeviceIds.Count -gt 0) {
        $devices | Where-Object { $DeviceIds -contains $_.DeviceID -or ($_.PSObject.Properties['MsiRegPath'] -and $DeviceIds -contains $_.MsiRegPath) }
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
        } elseif ($syncRef -and $syncRef.winutildir) {
            Join-Path $syncRef.winutildir "backups"
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            Join-Path $env:LocalAppData "winutil\backups"
        } else {
            "$env:ProgramData\KaanToolbox\backups"
        }
        $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $stateList = New-Object System.Collections.Generic.List[object]
        foreach ($d in $targetDevices) {
            $oldMsi = if (Test-Path -LiteralPath $d.MsiRegPath) { (Get-ItemProperty -LiteralPath $d.MsiRegPath -Name 'MSISupported' -ErrorAction SilentlyContinue).MSISupported } else { $null }
            $oldPriority = if ($d.AffinityRegPath -and (Test-Path -LiteralPath $d.AffinityRegPath)) { (Get-ItemProperty -LiteralPath $d.AffinityRegPath -Name 'DevicePriority' -ErrorAction SilentlyContinue).DevicePriority } else { $null }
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
                             (-not ($syncRef -and $syncRef.winutildir -and $syncRef.winutildir -like '*TestDrive*'))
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
                    foreach ($e in $existingArr) {
                        $dedupKey = if ($e -and $e.PSObject.Properties['MsiRegPath'] -and -not [string]::IsNullOrWhiteSpace([string]$e.MsiRegPath)) { [string]$e.MsiRegPath } elseif ($e -and $e.PSObject.Properties['DeviceID']) { [string]$e.DeviceID } else { '' }
                        if (-not [string]::IsNullOrWhiteSpace($dedupKey)) { [void]$existingIds.Add($dedupKey) }
                    }
                    $newEntries = @($stateList | Where-Object {
                        $dedupKey = if (-not [string]::IsNullOrWhiteSpace([string]$_.MsiRegPath)) { [string]$_.MsiRegPath } else { [string]$_.DeviceID }
                        -not $existingIds.Contains($dedupKey)
                    })
                    if ($newEntries.Count -gt 0) {
                        $mergedArrAll = @($existingArr) + @($newEntries)
                        $mergedJson = $mergedArrAll | ConvertTo-Json -Depth 5
                        $mergedRegBuilder = New-Object Text.StringBuilder
                        [void]$mergedRegBuilder.AppendLine('Windows Registry Editor Version 5.00')
                        [void]$mergedRegBuilder.AppendLine('')
                        foreach ($me in $mergedArrAll) {
                            if ($null -eq $me -or [string]::IsNullOrWhiteSpace([string]$me.MsiRegPath)) { continue }
                            $mRaw = [string]$me.MsiRegPath -replace '^.*Registry::', '' -replace '^HKLM:\\', 'HKEY_LOCAL_MACHINE\'
                            [void]$mergedRegBuilder.AppendLine("[$mRaw]")
                            if ($null -eq $me.OldMsi) { [void]$mergedRegBuilder.AppendLine('"MSISupported"=-') } else { [void]$mergedRegBuilder.AppendLine(('"MSISupported"=dword:{0:x8}' -f [int]$me.OldMsi)) }
                            if ($null -eq $me.OldMessageLimit) { [void]$mergedRegBuilder.AppendLine('"MessageNumberLimit"=-') } else { [void]$mergedRegBuilder.AppendLine(('"MessageNumberLimit"=dword:{0:x8}' -f [int]$me.OldMessageLimit)) }
                            [void]$mergedRegBuilder.AppendLine('')
                            if ($me.PSObject.Properties['AffinityRegPath'] -and -not [string]::IsNullOrWhiteSpace([string]$me.AffinityRegPath)) {
                                $aRaw = [string]$me.AffinityRegPath -replace '^.*Registry::', '' -replace '^HKLM:\\', 'HKEY_LOCAL_MACHINE\'
                                [void]$mergedRegBuilder.AppendLine("[$aRaw]")
                                if ($null -eq $me.OldPriority) { [void]$mergedRegBuilder.AppendLine('"DevicePriority"=-') } else { [void]$mergedRegBuilder.AppendLine(('"DevicePriority"=dword:{0:x8}' -f [int]$me.OldPriority)) }
                                [void]$mergedRegBuilder.AppendLine('')
                            }
                        }
                        if ($useTrustedSave) {
                            $savedMergedJson = Save-KaanTrustedBackupFile -Name $existingBackup.Name -Content $mergedJson -Replaces $existingBackup -Component "MSI"
                            $mergedRegPath = Join-Path (Split-Path -Parent $savedMergedJson) ([IO.Path]::ChangeExtension($existingBackup.Name, '.reg'))
                        } else {
                            if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
                                Write-KaanAtomicTextFile -Path $existingBackup.FullName -Content $mergedJson -Encoding (New-Object System.Text.UTF8Encoding($false))
                            } else {
                                [System.IO.File]::WriteAllText($existingBackup.FullName, $mergedJson, (New-Object System.Text.UTF8Encoding($false)))
                            }
                            $mergedRegPath = [IO.Path]::ChangeExtension($existingBackup.FullName, '.reg')
                        }
                        if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
                            Write-KaanAtomicTextFile -Path $mergedRegPath -Content $mergedRegBuilder.ToString() -Encoding ([Text.Encoding]::Unicode)
                        } else {
                            [IO.File]::WriteAllText($mergedRegPath, $mergedRegBuilder.ToString(), [Text.Encoding]::Unicode)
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
                    $newJsonPath = Join-Path $backupDir "MsiState_$timestamp.json"
                    if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
                        Write-KaanAtomicTextFile -Path $newJsonPath -Content $jsonContent -Encoding (New-Object System.Text.UTF8Encoding($false))
                    } else {
                        [System.IO.File]::WriteAllText($newJsonPath, $jsonContent, (New-Object System.Text.UTF8Encoding($false)))
                    }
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

            if ($d.AffinityRegPath -and (Test-Path -LiteralPath $d.AffinityRegPath)) {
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
