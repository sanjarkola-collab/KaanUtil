<#
.SYNOPSIS
    Updates redistributable offline asset hashes and metadata in assets\offline\manifest.json.
.DESCRIPTION
    Refreshes active redistributable=true assets (such as goodbyedpi-0.2.3rc3-turkey.zip),
    verifies downloads, and preserves all redistributable=false entries untouched.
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
$isSim = [bool]$DryRun -or [bool]$WhatIfPreference -or ($PSBoundParameters.ContainsKey('WhatIf') -and [bool]$PSBoundParameters['WhatIf'])

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { $null = $_ }

$manifestObj = [IO.File]::ReadAllText($ManifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop
$today = [DateTime]::UtcNow.ToString('yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
$tmpDir = Join-Path ([IO.Path]::GetTempPath()) ('kaan_manifest_upd_' + [guid]::NewGuid().ToString('N'))

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$updatedCount = 0
try {
    if (-not $isSim) { $null = New-Item -ItemType Directory -Path $tmpDir -Force }

    foreach ($asset in @($manifestObj.assets)) {
        if (-not [bool]$asset.redistributable) {
            Write-Host "[SKIP] redistributable=false korundu: $($asset.file)" -ForegroundColor DarkGray
            continue
        }

        $fileName = [string]$asset.file
        $targetPath = Join-Path $offlineDir $fileName
        if ($isSim) {
            Write-Host "[DryRun] Guncelleme kontrol edilecek: $fileName" -ForegroundColor Yellow
            continue
        }

        $workFile = Join-Path $tmpDir $fileName
        switch -Exact ($fileName) {
            default {
                $srcUrl = ([string]$asset.source).Split(' ')[0]
                if ($srcUrl -cmatch '^https://') {
                    Invoke-WebRequest -Uri $srcUrl -OutFile $workFile -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
                } else {
                    Write-Host "[SKIP] Otomatik kaynak yok: $fileName" -ForegroundColor DarkGray
                    continue
                }
            }
        }

        $newHash = (Get-FileHash -LiteralPath $workFile -Algorithm SHA256).Hash.ToUpperInvariant()
        $newSize = [int64](Get-Item -LiteralPath $workFile).Length
        if ($newHash -cne ([string]$asset.sha256).ToUpperInvariant()) {
            if ($fileName -like '*.zip') {
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                $zipCheck = $null
                try {
                    $zipCheck = [System.IO.Compression.ZipFile]::OpenRead($workFile)
                    if ($zipCheck.Entries.Count -eq 0) { throw "Indirilen ZIP bos: $fileName" }
                } finally {
                    if ($null -ne $zipCheck) { $zipCheck.Dispose() }
                }
            }
            if ($PSCmdlet.ShouldProcess($targetPath, "Cevrimdisi varligi guncelle ($fileName)")) {
                Copy-Item -LiteralPath $workFile -Destination $targetPath -Force
                $asset.sha256 = $newHash
                $asset.size = $newSize
                $asset.retrieved = $today
                $updatedCount++
                Write-Host "[UPDATED] $fileName ($newSize bayt, SHA-256: $($newHash.Substring(0,16))...)" -ForegroundColor Green
            }
        } else {
            Write-Host "[UNCHANGED] $fileName" -ForegroundColor DarkCyan
        }
    }

    if (-not $isSim -and $updatedCount -gt 0 -and $PSCmdlet.ShouldProcess($ManifestPath, "Manifesti guncelle ($updatedCount degisiklik)")) {
        $jsonOut = ($manifestObj | ConvertTo-Json -Depth 10) + "`r`n"
        [IO.File]::WriteAllText($ManifestPath, $jsonOut, [Text.UTF8Encoding]::new($false))
        Write-Host "[OK] manifest.json guncellendi ($updatedCount varlik)." -ForegroundColor Green
    } else {
        Write-Host "[OK] manifest.json degismedi (updated=$updatedCount)." -ForegroundColor Cyan
    }
} finally {
    if (Test-Path -LiteralPath $tmpDir) {
        Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
