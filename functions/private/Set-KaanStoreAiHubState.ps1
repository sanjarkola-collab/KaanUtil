function Set-KaanStoreAiHubState {
    <#
    .SYNOPSIS
        Microsoft Store kenar cubugundaki AI Hub sekmesini yerel kullanici onbelleginden
        guvenli, sinirli ve geri alinabilir sekilde kaldirir (RemoveWindowsAI 3f07032).
    .DESCRIPTION
        Yalniz mevcut perUserCache_* (Global haric) dizinlerindeki '/pages/chrome?' JSON
        dosyalarini yamar; asla sonsuz dongude ms-windows-store baslatmaz.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string]$CacheRoot = $(if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
            Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsStore_8wekyb3d8bbwe\LocalCache'
        } else { '' }),
        [switch]$Undo,
        [switch]$DryRun,
        [string]$BackupDir = ''
    )

    $writeLog = {
        param([string]$Level, [string]$Message)
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level $Level -Component 'AiDebloat' -Message $Message
        } elseif (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Level $Level -Component 'AiDebloat' -Message $Message
        }
    }

    $isDryRun = [bool]$DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess('MicrosoftStoreAiHub', $(if ($Undo) { 'Geri al' } else { 'Uygula' }))) {
        return $false
    }

    $useCustomBackup = -not [string]::IsNullOrWhiteSpace($BackupDir)
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    if ($Undo) {
        if ($isDryRun) {
            & $writeLog 'INFO' '[DryRun] Microsoft Store AI Hub onbellek yedegi geri yuklenecek.'
            return [pscustomobject]@{ Success = $true; RestoredFiles = 0; DryRun = $true }
        }

        $backupFile = $null
        if ($useCustomBackup) {
            if (Test-Path -LiteralPath $BackupDir -PathType Container) {
                $backupFile = Get-ChildItem -LiteralPath $BackupDir -Filter 'StoreAiHub_*.json' -File -ErrorAction SilentlyContinue |
                    Sort-Object -Property LastWriteTimeUtc -Descending |
                    Select-Object -First 1
            }
        } elseif (Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue) {
            $backupFile = Get-KaanTrustedBackupFile -Filter 'StoreAiHub_*.json' -Component 'AiDebloat'
        }

        if ($null -eq $backupFile) {
            & $writeLog 'INFO' 'Microsoft Store AI Hub yedegi bulunamadi; geri yukleme gerekmedi.'
            return [pscustomobject]@{ Success = $true; RestoredFiles = 0; DryRun = $false }
        }

        $restored = 0
        try {
            $rawBackup = [System.IO.File]::ReadAllText($backupFile.FullName, [System.Text.Encoding]::UTF8)
            $entries = @($rawBackup | ConvertFrom-Json)
            foreach ($entry in $entries) {
                if ($null -eq $entry -or [string]::IsNullOrWhiteSpace([string]$entry.Path)) { continue }
                $targetPath = [string]$entry.Path
                $parentDir = Split-Path -Parent $targetPath
                if (-not [string]::IsNullOrWhiteSpace($parentDir) -and -not (Test-Path -LiteralPath $parentDir -PathType Container)) {
                    $null = New-Item -ItemType Directory -Path $parentDir -Force -ErrorAction Stop
                }
                [System.IO.File]::WriteAllText($targetPath, [string]$entry.Content, $utf8NoBom)
                $restored++
            }
            if ($useCustomBackup) {
                Remove-Item -LiteralPath $backupFile.FullName -Force -ErrorAction SilentlyContinue
            } elseif (Get-Command -Name 'Set-KaanBackupFileRestored' -ErrorAction SilentlyContinue) {
                $null = Set-KaanBackupFileRestored -Path $backupFile.FullName -Component 'AiDebloat'
            }
            & $writeLog 'INFO' "Microsoft Store AI Hub onbellegi geri yuklendi ($restored dosya)."
            return [pscustomobject]@{ Success = $true; RestoredFiles = $restored; DryRun = $false }
        } catch {
            & $writeLog 'WARN' "Microsoft Store AI Hub yedegi geri yuklenemedi: $($_.Exception.Message)"
            return [pscustomobject]@{ Success = $false; RestoredFiles = $restored; DryRun = $false; Error = $_.Exception.Message }
        }
    }

    # Apply mode: never launch ms-windows-store or spin in a polling loop.
    if ([string]::IsNullOrWhiteSpace($CacheRoot) -or -not (Test-Path -LiteralPath $CacheRoot -PathType Container)) {
        & $writeLog 'INFO' 'Microsoft Store onbellek dizini bulunamadi; AI Hub yamasi atlandi.'
        return [pscustomobject]@{ Success = $true; PatchedFiles = 0; RemovedEntries = 0; Skipped = $true; DryRun = $isDryRun }
    }

    $userCacheDirs = @(Get-ChildItem -LiteralPath $CacheRoot -Directory -Filter 'perUserCache_*' -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notlike '*Global*' })
    if ($userCacheDirs.Count -eq 0) {
        & $writeLog 'INFO' 'Microsoft Store perUserCache_* dizini bulunamadi; AI Hub yamasi atlandi.'
        return [pscustomobject]@{ Success = $true; PatchedFiles = 0; RemovedEntries = 0; Skipped = $true; DryRun = $isDryRun }
    }

    $patches = [System.Collections.Generic.List[object]]::new()
    $removedCount = 0

    foreach ($dir in $userCacheDirs) {
        $files = @(Get-ChildItem -LiteralPath $dir.FullName -File -Recurse -ErrorAction SilentlyContinue)
        foreach ($file in $files) {
            try {
                $raw = [System.IO.File]::ReadAllText($file.FullName, [System.Text.Encoding]::UTF8)
                if ([string]::IsNullOrEmpty($raw) -or $raw.IndexOf('/pages/chrome?', [System.StringComparison]::OrdinalIgnoreCase) -lt 0) {
                    continue
                }
                $parsed = $raw | ConvertFrom-Json
                $wasArray = ($parsed -is [System.Array])
                $items = @($parsed)
                $fileRemoved = 0
                foreach ($response in $items) {
                    if ($null -eq $response -or [string]$response.Path -notlike '/pages/chrome*') { continue }
                    $rootModules = $null
                    if ($null -ne $response.Payload -and $null -ne $response.Payload.PageObject -and $null -ne $response.Payload.PageObject.RootModule) {
                        $rootModules = $response.Payload.PageObject.RootModule.Modules
                    }
                    if ($null -eq $rootModules) { continue }
                    $responseModified = $false
                    foreach ($area in @($rootModules)) {
                        if ($null -eq $area -or $null -eq $area.Modules) { continue }
                        foreach ($region in @($area.Modules)) {
                            if ($null -eq $region -or [string]$region.Id -ne 'regionOfActionLinks' -or $null -eq $region.Modules) { continue }
                            $origModules = @($region.Modules)
                            $keptModules = @($origModules | Where-Object { $null -ne $_ -and [string]$_.Id -ne 'aihub' })
                            $delta = $origModules.Count - $keptModules.Count
                            if ($delta -gt 0) {
                                $region.Modules = $keptModules
                                $fileRemoved += $delta
                                $responseModified = $true
                            }
                        }
                    }
                    if ($responseModified) {
                        $response.ExpiryUtc = '2099-01-01T00:00:00Z'
                    }
                }
                if ($fileRemoved -gt 0) {
                    $removedCount += $fileRemoved
                    $patches.Add([pscustomobject]@{
                        Path        = $file.FullName
                        OriginalRaw = $raw
                        PatchedJson = (ConvertTo-Json -InputObject $(if ($wasArray) { @($items) } else { $items[0] }) -Depth 100 -Compress)
                    })
                }
            } catch {
                & $writeLog 'WARN' "Microsoft Store onbellek dosyasi okunamadi ($($file.Name)): $($_.Exception.Message)"
            }
        }
    }

    $patchedCount = $patches.Count
    if ($isDryRun) {
        & $writeLog 'INFO' "[DryRun] Microsoft Store AI Hub yamasi: $patchedCount dosya, $removedCount girdi kaldirilacak."
        return [pscustomobject]@{ Success = $true; PatchedFiles = $patchedCount; RemovedEntries = $removedCount; Skipped = $false; DryRun = $true }
    }

    if ($patchedCount -eq 0) {
        & $writeLog 'INFO' 'Microsoft Store onbelleginde kaldirilacak AI Hub girdisi bulunamadi.'
        return [pscustomobject]@{ Success = $true; PatchedFiles = 0; RemovedEntries = 0; Skipped = $false; DryRun = $false }
    }

    if (-not $PSBoundParameters.ContainsKey('CacheRoot')) {
        Stop-Process -Name 'WinStore.App' -Force -ErrorAction SilentlyContinue
    }

    # Save backup once so repeated applies never overwrite the original snapshot.
    $existingBak = $null
    if ($useCustomBackup) {
        if (Test-Path -LiteralPath $BackupDir -PathType Container) {
            $existingBak = Get-ChildItem -LiteralPath $BackupDir -Filter 'StoreAiHub_*.json' -File -ErrorAction SilentlyContinue | Select-Object -First 1
        }
    } elseif (Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue) {
        $existingBak = Get-KaanTrustedBackupFile -Filter 'StoreAiHub_*.json' -Component 'AiDebloat'
    }

    if ($null -eq $existingBak) {
        $snapshot = @($patches | ForEach-Object { [pscustomobject]@{ Path = $_.Path; Content = $_.OriginalRaw } })
        $bakJson = ConvertTo-Json -InputObject $snapshot -Depth 4
        $bakName = 'StoreAiHub_{0}.json' -f (Get-Date -Format 'yyyyMMdd_HHmmss')
        if ($useCustomBackup) {
            if (-not (Test-Path -LiteralPath $BackupDir -PathType Container)) {
                $null = New-Item -ItemType Directory -Path $BackupDir -Force -ErrorAction Stop
            }
            [System.IO.File]::WriteAllText((Join-Path $BackupDir $bakName), $bakJson, $utf8NoBom)
        } elseif (Get-Command -Name 'Save-KaanTrustedBackupFile' -ErrorAction SilentlyContinue) {
            $null = Save-KaanTrustedBackupFile -Name $bakName -Content $bakJson -Component 'AiDebloat'
        }
    }

    foreach ($patch in $patches) {
        [System.IO.File]::WriteAllText($patch.Path, $patch.PatchedJson, $utf8NoBom)
    }
    & $writeLog 'INFO' "Microsoft Store AI Hub sekmesi kaldirildi ($patchedCount dosya, $removedCount girdi)."
    return [pscustomobject]@{ Success = $true; PatchedFiles = $patchedCount; RemovedEntries = $removedCount; Skipped = $false; DryRun = $false }
}
