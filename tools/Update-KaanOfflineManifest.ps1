<#
.SYNOPSIS
    Updates redistributable offline asset hashes and metadata in assets\offline\manifest.json.
.DESCRIPTION
    Refreshes active redistributable=true assets (such as goodbyedpi-0.2.3rc3-turkey.zip),
    verifies downloads, stages all updates before replacing, and preserves all
    redistributable=false entries untouched.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$ManifestPath,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($ManifestPath)) {
    $ManifestPath = Join-Path $repoRoot 'assets\offline\manifest.json'
}
$offlineDir = Split-Path -Parent $ManifestPath
$offlineRootFull = [IO.Path]::GetFullPath($offlineDir).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
$isSim = [bool]$DryRun -or [bool]$WhatIfPreference -or ($PSBoundParameters.ContainsKey('WhatIf') -and [bool]$PSBoundParameters['WhatIf'])

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { $null = $_ }

function Move-KaanAtomicFile {
    param(
        [Parameter(Mandatory = $true)][string]$SourcePath,
        [Parameter(Mandatory = $true)][string]$DestinationPath
    )
    if ([IO.File]::Exists($DestinationPath)) {
        try {
            [IO.File]::Replace($SourcePath, $DestinationPath, [NullString]::Value)
        } catch [System.IO.IOException] {
            $bakPath = "$DestinationPath.$([guid]::NewGuid().ToString('N')).bak"
            [IO.File]::Move($DestinationPath, $bakPath)
            try {
                [IO.File]::Move($SourcePath, $DestinationPath)
            } catch {
                [IO.File]::Move($bakPath, $DestinationPath)
                throw
            }
            if ([IO.File]::Exists($bakPath)) { [IO.File]::Delete($bakPath) }
        }
    } else {
        [IO.File]::Move($SourcePath, $DestinationPath)
    }
}

$manifestObj = [IO.File]::ReadAllText($ManifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop
$today = [DateTime]::UtcNow.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
$tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('kaan_manifest_upd_' + [guid]::NewGuid().ToString('N'))

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$stagedUpdates = New-Object System.Collections.Generic.List[object]
try {
    if (-not $isSim) { $null = New-Item -ItemType Directory -Path $tmpDir -Force }

    foreach ($asset in @($manifestObj.assets)) {
        if (-not [bool]$asset.redistributable) {
            Write-Host "[SKIP] redistributable=false korundu: $($asset.file)" -ForegroundColor DarkGray
            continue
        }

        $fileName = [string]$asset.file
        if ([string]::IsNullOrWhiteSpace($fileName) -or [IO.Path]::IsPathRooted($fileName) -or $fileName -match '[\\/]|(\.\.)') {
            throw "Gecersiz/guvensiz manifest dosya adi: $fileName"
        }
        $targetPath = [IO.Path]::GetFullPath((Join-Path $offlineDir $fileName))
        if (-not $targetPath.StartsWith($offlineRootFull, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Manifest dosya yolu offline dizini disina tasiyor: $fileName"
        }
        if ($isSim) {
            Write-Host "[DryRun] Guncelleme kontrol edilecek: $fileName" -ForegroundColor Yellow
            continue
        }

        $workFile = Join-Path $tmpDir $fileName
        $srcUrl = ([string]$asset.source).Split(' ')[0]
        if ($srcUrl -cmatch '^https://') {
            Invoke-WebRequest -Uri $srcUrl -OutFile $workFile -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
        } else {
            Write-Host "[SKIP] Otomatik kaynak yok: $fileName" -ForegroundColor DarkGray
            continue
        }

        $newHash = (Get-FileHash -LiteralPath $workFile -Algorithm SHA256).Hash.ToUpperInvariant()
        $newSize = [int64](Get-Item -LiteralPath $workFile).Length
        if ($newHash -cne ([string]$asset.sha256).ToUpperInvariant()) {
            if ($fileName -like '*.zip') {
                $zipCheck = $null
                try {
                    $zipCheck = [System.IO.Compression.ZipFile]::OpenRead($workFile)
                    if ($zipCheck.Entries.Count -eq 0) { throw "Indirilen ZIP bos: $fileName" }
                } finally {
                    if ($null -ne $zipCheck) { $zipCheck.Dispose() }
                }
            }
            $stagedUpdates.Add([pscustomobject]@{
                FileName   = $fileName
                WorkFile   = $workFile
                TargetPath = $targetPath
                Asset      = $asset
                NewHash    = $newHash
                NewSize    = $newSize
            })
        } else {
            Write-Host "[UNCHANGED] $fileName" -ForegroundColor DarkCyan
        }
    }

    $updatedCount = 0
    if (-not $isSim -and $stagedUpdates.Count -gt 0) {
        $appliedRollbacks = New-Object System.Collections.Generic.List[object]
        try {
            foreach ($upd in $stagedUpdates) {
                if ($PSCmdlet.ShouldProcess($upd.TargetPath, "Cevrimdisi varligi guncelle ($($upd.FileName))")) {
                    $stageCopy = "$($upd.TargetPath).$([guid]::NewGuid().ToString('N')).tmp"
                    $rollbackCopy = $null
                    if ([IO.File]::Exists($upd.TargetPath)) {
                        $rollbackCopy = Join-Path $tmpDir ('rb_' + $upd.FileName)
                        [IO.File]::Copy($upd.TargetPath, $rollbackCopy, $true)
                    }
                    try {
                        [IO.File]::Copy($upd.WorkFile, $stageCopy, $true)
                        Move-KaanAtomicFile -SourcePath $stageCopy -DestinationPath $upd.TargetPath
                    } finally {
                        if ([IO.File]::Exists($stageCopy)) { [IO.File]::Delete($stageCopy) }
                    }
                    $appliedRollbacks.Add([pscustomobject]@{ TargetPath = $upd.TargetPath; BackupFile = $rollbackCopy })
                    $upd.Asset.sha256 = $upd.NewHash
                    $upd.Asset.size = $upd.NewSize
                    $upd.Asset.retrieved = $today
                    $updatedCount++
                    Write-Host "[UPDATED] $($upd.FileName) ($($upd.NewSize) bayt, SHA-256: $($upd.NewHash.Substring(0,16))...)" -ForegroundColor Green
                }
            }
            if ($updatedCount -gt 0 -and $PSCmdlet.ShouldProcess($ManifestPath, "Manifesti guncelle ($updatedCount degisiklik)")) {
                $jsonOut = ($manifestObj | ConvertTo-Json -Depth 10) + "`r`n"
                $manifestTmp = "$ManifestPath.$([guid]::NewGuid().ToString('N')).tmp"
                try {
                    [IO.File]::WriteAllText($manifestTmp, $jsonOut, [Text.UTF8Encoding]::new($false))
                    Move-KaanAtomicFile -SourcePath $manifestTmp -DestinationPath $ManifestPath
                } finally {
                    if ([IO.File]::Exists($manifestTmp)) { [IO.File]::Delete($manifestTmp) }
                }
                Write-Host "[OK] manifest.json guncellendi ($updatedCount varlik)." -ForegroundColor Green
            }
        } catch {
            foreach ($rb in $appliedRollbacks) {
                try {
                    if ($rb.BackupFile -and [IO.File]::Exists($rb.BackupFile)) {
                        $rbTmp = "$($rb.TargetPath).$([guid]::NewGuid().ToString('N')).rb"
                        [IO.File]::Copy($rb.BackupFile, $rbTmp, $true)
                        Move-KaanAtomicFile -SourcePath $rbTmp -DestinationPath $rb.TargetPath
                    } elseif ([IO.File]::Exists($rb.TargetPath)) {
                        [IO.File]::Delete($rb.TargetPath)
                    }
                } catch { $null = $_ }
            }
            throw
        }
    } else {
        Write-Host "[OK] manifest.json degismedi (updated=$updatedCount)." -ForegroundColor Cyan
    }
} finally {
    if (Test-Path -LiteralPath $tmpDir) {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
