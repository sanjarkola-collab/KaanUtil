function Enable-KaanMsiMode {
    <#
    .SYNOPSIS
        GPU, Ağ Kartı (NIC) ve USB Controller için MSI (Message Signaled Interrupts) modunu etkinleştirir (varsayılan öncelik: 'Undefined').
    .DESCRIPTION
        Kayıt defteri yedeği alarak PCI aygıtlarının Interrupt Management özelliklerini MSI moduna geçirir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string[]]$Categories = @('GPU', 'Network'),
        [string[]]$DeviceIds,
        [ValidateSet('High', 'Normal', 'Undefined')][string]$Priority = 'Undefined',
        # MessageNumberLimit: kac MSI-X mesaj vektoru ayrilacagi.
        # VARSAYILAN 0 = DOKUNMA. Bu bilerek opt-in birakildi: aygitin
        # DESTEKLEDIGINDEN fazla vektor istemek surucunun baslamamasina
        # (Aygit Yoneticisi'nde sari unlem, Kod 10) yol acabilir ve bu, ekran
        # karti veya ag karti icin agir bir ariza demektir. Deger yalnizca
        # acikca istenirse yazilir ve her zaman yedeklenir.
        [ValidateRange(0, 2048)]
        [int]$MessageNumberLimit = 0,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    $isDryRun = $DryRun -or ($null -ne $syncRef -and $syncRef.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "MSI Modu optimizasyonu başlatılıyor..."

    $devices = @(Get-KaanMsiDeviceList -ShowAll:$false)
    if ($devices.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "MSI modu için uygun aygıt bulunamadı."
        return $false
    }

    $targetDevices = @(if ($DeviceIds -and $DeviceIds.Count -gt 0) {
        $devices | Where-Object { $DeviceIds -contains $_.DeviceID -or ($_.PSObject.Properties['MsiRegPath'] -and $DeviceIds -contains $_.MsiRegPath) }
    } else {
        $devices | Where-Object { $Categories -contains $_.Category }
    })

    if ($targetDevices.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "Seçilen kategorilerde ($($Categories -join ', ')) aygıt bulunamadı."
        return $false
    }

    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($syncRef -and $syncRef.winutildir) {
        Join-Path $syncRef.winutildir "backups"
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData "winutil\backups"
    } else {
        "$env:ProgramData\KaanToolbox\backups"
    }
    if (-not $isDryRun -and -not (Test-Path -LiteralPath $backupDir)) {
        New-Item -Path $backupDir -ItemType Directory -Force | Out-Null
    }

    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
    $backupJsonPath = Join-Path $backupDir "MsiState_$timestamp.json"
    $backupRegPath = Join-Path $backupDir "MsiState_$timestamp.reg"

    $stateList = New-Object System.Collections.Generic.List[object]
    $regBuilder = New-Object System.Text.StringBuilder
    [void]$regBuilder.AppendLine('Windows Registry Editor Version 5.00')
    [void]$regBuilder.AppendLine('')

    foreach ($d in $targetDevices) {
        $oldMsi = $null
        if (Test-Path -LiteralPath $d.MsiRegPath) {
            $oldMsi = (Get-ItemProperty -LiteralPath $d.MsiRegPath -Name 'MSISupported' -ErrorAction SilentlyContinue).MSISupported
        }
        $oldPriority = $null
        if ($d.AffinityRegPath -and (Test-Path -LiteralPath $d.AffinityRegPath)) {
            $oldPriority = (Get-ItemProperty -LiteralPath $d.AffinityRegPath -Name 'DevicePriority' -ErrorAction SilentlyContinue).DevicePriority
        }
        $oldMessageLimit = $null
        if (Test-Path -LiteralPath $d.MsiRegPath) {
            $oldMessageLimit = (Get-ItemProperty -LiteralPath $d.MsiRegPath -Name 'MessageNumberLimit' -ErrorAction SilentlyContinue).MessageNumberLimit
        }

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

        # Reg stanza
        $rawMsi = $d.MsiRegPath -replace '^.*Registry::', '' -replace '^HKLM:\\', 'HKEY_LOCAL_MACHINE\'
        [void]$regBuilder.AppendLine("[$rawMsi]")
        if ($null -eq $oldMsi) {
            [void]$regBuilder.AppendLine('"MSISupported"=-')
        } else {
            [void]$regBuilder.AppendLine(('"MSISupported"=dword:{0:x8}' -f [int]$oldMsi))
        }
        if ($null -eq $oldMessageLimit) {
            [void]$regBuilder.AppendLine('"MessageNumberLimit"=-')
        } else {
            [void]$regBuilder.AppendLine(('"MessageNumberLimit"=dword:{0:x8}' -f [int]$oldMessageLimit))
        }
        [void]$regBuilder.AppendLine('')

        if ($d.AffinityRegPath) {
            $rawAff = $d.AffinityRegPath -replace '^.*Registry::', '' -replace '^HKLM:\\', 'HKEY_LOCAL_MACHINE\'
            [void]$regBuilder.AppendLine("[$rawAff]")
            if ($null -eq $oldPriority) {
                [void]$regBuilder.AppendLine('"DevicePriority"=-')
            } else {
                [void]$regBuilder.AppendLine(('"DevicePriority"=dword:{0:x8}' -f [int]$oldPriority))
            }
            [void]$regBuilder.AppendLine('')
        }
    }

    # ILK YEDEK KAZANIR + Artimli guvenilir yedekleme.
    $canUseTrustedRoot = [bool](Get-Command -Name Get-KaanBackupRoot -ErrorAction SilentlyContinue) -and
                         [bool](Get-Command -Name Get-KaanTrustedBackupFile -ErrorAction SilentlyContinue) -and
                         (-not ($syncRef -and $syncRef.winutildir -and $syncRef.winutildir -like '*TestDrive*'))
    $existingMsiBackup = if ($canUseTrustedRoot) {
        Get-KaanTrustedBackupFile -Filter 'MsiState_*.json' -Component "MSI"
    } else {
        Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'MsiState_*.json'
    }

    if (-not $isDryRun) {
        $useTrustedSave = $canUseTrustedRoot -and
                          [bool](Get-Command -Name Save-KaanTrustedBackupFile -ErrorAction SilentlyContinue) -and
                          [bool](Get-Command -Name Set-KaanSecureDirectory -ErrorAction SilentlyContinue)
        if ($existingMsiBackup) {
            $trustedExisting = $true
            if (Get-Command -Name Test-KaanTrustedStateFile -ErrorAction SilentlyContinue) {
                $trustedExisting = (Test-KaanTrustedStateFile -Path $existingMsiBackup.FullName)
            }
            if ($trustedExisting) {
                try {
                    $parsed = Get-Content -LiteralPath $existingMsiBackup.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
                    $existingArr = @($parsed)
                    $existingIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                    foreach ($e in $existingArr) {
                        $dedupKey = if ($e.PSObject.Properties['MsiRegPath'] -and -not [string]::IsNullOrWhiteSpace([string]$e.MsiRegPath)) { [string]$e.MsiRegPath } else { [string]$e.DeviceID }
                        if (-not [string]::IsNullOrWhiteSpace($dedupKey)) { [void]$existingIds.Add($dedupKey) }
                    }
                    $newEntries = @($stateList | Where-Object {
                        $dedupKey = if (-not [string]::IsNullOrWhiteSpace([string]$_.MsiRegPath)) { [string]$_.MsiRegPath } else { [string]$_.DeviceID }
                        -not $existingIds.Contains($dedupKey)
                    })
                    if ($newEntries.Count -gt 0) {
                        $merged = @($existingArr) + @($newEntries)
                        $mergedJson = $merged | ConvertTo-Json -Depth 5
                        $mergedRegBuilder = New-Object Text.StringBuilder
                        [void]$mergedRegBuilder.AppendLine('Windows Registry Editor Version 5.00')
                        [void]$mergedRegBuilder.AppendLine('')
                        foreach ($me in $merged) {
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
                            $savedMergedJson = Save-KaanTrustedBackupFile -Name $existingMsiBackup.Name -Content $mergedJson -Replaces $existingMsiBackup -Component "MSI"
                            $mergedRegPath = Join-Path (Split-Path -Parent $savedMergedJson) ([IO.Path]::ChangeExtension($existingMsiBackup.Name, '.reg'))
                        } else {
                            if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
                                Write-KaanAtomicTextFile -Path $existingMsiBackup.FullName -Content $mergedJson -Encoding (New-Object System.Text.UTF8Encoding($false))
                            } else {
                                [System.IO.File]::WriteAllText($existingMsiBackup.FullName, $mergedJson, (New-Object System.Text.UTF8Encoding($false)))
                            }
                            $mergedRegPath = [IO.Path]::ChangeExtension($existingMsiBackup.FullName, '.reg')
                        }
                        if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
                            Write-KaanAtomicTextFile -Path $mergedRegPath -Content $mergedRegBuilder.ToString() -Encoding ([Text.Encoding]::Unicode)
                        } else {
                            [IO.File]::WriteAllText($mergedRegPath, $mergedRegBuilder.ToString(), [Text.Encoding]::Unicode)
                        }
                        Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "Orijinal MSI yedegine $($newEntries.Count) yeni aygit eklendi ve .reg guncellendi: $($existingMsiBackup.Name)"
                    } else {
                        Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "Orijinal MSI durum yedegi korunuyor (yenisi YAZILMADI): $($existingMsiBackup.Name)"
                    }
                } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "Mevcut MSI yedegi okunamadi/guncellenemedi ($($_.Exception.Message)); degisiklik IPTAL edildi."
                    return $false
                }
            } else {
                Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "Guvenilmeyen MSI yedegi yok sayildi: $($existingMsiBackup.FullName)"
                $existingMsiBackup = $null
            }
        }

        if (-not $existingMsiBackup) {
            try {
                $jsonContent = $stateList.ToArray() | ConvertTo-Json -Depth 5
                $loggedJsonPath = $backupJsonPath
                if ($useTrustedSave) {
                    $savedJsonPath = Save-KaanTrustedBackupFile -Name "MsiState_$timestamp.json" -Content $jsonContent -Component "MSI"
                    $loggedJsonPath = $savedJsonPath
                    $backupRegPath = Join-Path (Split-Path -Parent $savedJsonPath) "MsiState_$timestamp.reg"
                } else {
                    $jsonContent | Set-Content -LiteralPath $backupJsonPath -Encoding UTF8 -ErrorAction Stop
                }
                if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
                    Write-KaanAtomicTextFile -Path $backupRegPath -Content $regBuilder.ToString() -Encoding ([Text.Encoding]::Unicode)
                } else {
                    [IO.File]::WriteAllText($backupRegPath, $regBuilder.ToString(), [Text.Encoding]::Unicode)
                }
                Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "MSI durumu yedeklendi: $loggedJsonPath"
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "MSI yedegi kaydedilemedi, degisiklik IPTAL edildi: $($_.Exception.Message)"
                return $false
            }
        }
    }

    $priorityVal = switch ($Priority) {
        'High' { 3 }
        'Normal' { 2 }
        default { $null }
    }

    $successCount = 0
    foreach ($d in $targetDevices) {
        if ($isDryRun) {
            $limitNote = if ($MessageNumberLimit -gt 0) { ", MessageNumberLimit: $MessageNumberLimit" } else { "" }
            Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "[DryRun] $($d.Name) ($($d.Category)) -> MSI: Enabled (1), Priority: $Priority$limitNote"
            $successCount++
            continue
        }

        try {
            if (-not (Test-Path -LiteralPath $d.MsiRegPath)) {
                New-Item -Path $d.MsiRegPath -ItemType Directory -Force | Out-Null
            }
            Set-ItemProperty -Path $d.MsiRegPath -Name "MSISupported" -Value 1 -Type DWord -Force -ErrorAction Stop

            if ($MessageNumberLimit -gt 0) {
                Set-ItemProperty -Path $d.MsiRegPath -Name "MessageNumberLimit" -Value $MessageNumberLimit -Type DWord -Force -ErrorAction Stop
                Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "$($d.Name): MessageNumberLimit=$MessageNumberLimit yazildi. Aygit bu kadar vektoru desteklemiyorsa yeniden baslatmada Kod 10 verebilir; sorun olursa Restore-KaanMsiMode calistirin."
            }

            if ($null -ne $priorityVal -and -not [string]::IsNullOrWhiteSpace([string]$d.AffinityRegPath)) {
                if (-not (Test-Path -LiteralPath $d.AffinityRegPath)) {
                    New-Item -Path $d.AffinityRegPath -ItemType Directory -Force | Out-Null
                }
                Set-ItemProperty -Path $d.AffinityRegPath -Name "DevicePriority" -Value $priorityVal -Type DWord -Force -ErrorAction Stop
            }

            Write-KaanUiLog -Level "SUCCESS" -Component "MSI" -Message "MSI Etkinleştirildi: $($d.Name) ($($d.Category)) [Öncelik: $Priority]"
            $successCount++
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "MSI yazılamadı ($($d.Name)): $($_.Exception.Message)"
        }
    }

    $allSucceeded = ($successCount -eq $targetDevices.Count)
    if ($allSucceeded) {
        Write-KaanUiLog -Level "SUCCESS" -Component "MSI" -Message "Tüm hedeflenen aygıtlarda ($successCount adet) MSI modu başarıyla etkinleştirildi! (Yeniden başlatma önerilir)"
    }
    return $allSucceeded
}
