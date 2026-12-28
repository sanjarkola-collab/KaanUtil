<#
.SYNOPSIS
    Updates redistributable offline asset hashes and metadata in assets\offline\manifest.json.
.DESCRIPTION
    Refreshes redistributable=true assets (stevenblack-hosts.zip, HardeningKitty.zip,
    sysmon-modular-sysmonconfig.xml, sysmon-modular-LICENSE.md, goodbyedpi-0.2.3rc3-turkey.zip),
    verifies downloads (including Sysmon-Modular SHA256SUMS when available), and preserves
    all redistributable=false entries untouched.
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
            'stevenblack-hosts.zip' {
                $sbDir = Join-Path $tmpDir 'sb_hosts'
                $null = New-Item -ItemType Directory -Path $sbDir -Force
                $variants = [ordered]@{
                    Base     = 'https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts'
                    FakeNews = 'https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/fakenews/hosts'
                    Gambling = 'https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/gambling/hosts'
                    Porn     = 'https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/porn/hosts'
                    Social   = 'https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/social/hosts'
                    Full     = 'https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/fakenews-gambling-porn-social/hosts'
                }
                if (Test-Path -LiteralPath $workFile) { Remove-Item -LiteralPath $workFile -Force }
                $z = [System.IO.Compression.ZipFile]::Open($workFile, [System.IO.Compression.ZipArchiveMode]::Create)
                try {
                    foreach ($vk in $variants.Keys) {
                        $vf = Join-Path $sbDir "$vk-hosts"
                        Invoke-WebRequest -Uri $variants[$vk] -OutFile $vf -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
                        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($z, $vf, "$vk/hosts", [System.IO.Compression.CompressionLevel]::Optimal)
                    }
                } finally {
                    $z.Dispose()
                }
            }
            'HardeningKitty.zip' {
                # Pinned immutable commit SHA (v0.9.4+ audited master snapshot, avoids mutable refs/heads/master.zip)
                $hkCommit = 'da0976073caad006c48b2478588c2f7fa572ab46'
                $rawHkZip = Join-Path $tmpDir 'hk_raw.zip'
                Invoke-WebRequest -Uri "https://github.com/scipag/HardeningKitty/archive/$hkCommit.zip" -OutFile $rawHkZip -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
                if (Test-Path -LiteralPath $workFile) { Remove-Item -LiteralPath $workFile -Force }
                $srcPrefix = "HardeningKitty-$hkCommit/"
                $dstPrefix = 'HardeningKitty-master/'
                $srcZip = [System.IO.Compression.ZipFile]::OpenRead($rawHkZip)
                $dstZip = [System.IO.Compression.ZipFile]::Open($workFile, [System.IO.Compression.ZipArchiveMode]::Create)
                try {
                    foreach ($srcEntry in $srcZip.Entries) {
                        $normName = $srcEntry.FullName.Replace('\', '/')
                        if ($normName.StartsWith($srcPrefix, [StringComparison]::OrdinalIgnoreCase)) {
                            $normName = $dstPrefix + $normName.Substring($srcPrefix.Length)
                        }
                        if ($normName.EndsWith('/', [StringComparison]::Ordinal)) { continue }
                        $dstEntry = $dstZip.CreateEntry($normName, [System.IO.Compression.CompressionLevel]::Optimal)
                        $inStream = $srcEntry.Open()
                        $outStream = $dstEntry.Open()
                        try {
                            $inStream.CopyTo($outStream)
                        } finally {
                            $outStream.Dispose()
                            $inStream.Dispose()
                        }
                    }
                } finally {
                    $dstZip.Dispose()
                    $srcZip.Dispose()
                }
            }
            'sysmon-modular-sysmonconfig.xml' {
                Invoke-WebRequest -Uri 'https://github.com/olafhartong/sysmon-modular/releases/latest/download/sysmonconfig.xml' -OutFile $workFile -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
                try {
                    $sumsResp = Invoke-WebRequest -Uri 'https://github.com/olafhartong/sysmon-modular/releases/latest/download/SHA256SUMS' -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
                    $sumsTxt = if ($sumsResp.Content -is [byte[]]) { [Text.Encoding]::UTF8.GetString($sumsResp.Content) } else { [string]$sumsResp.Content }
                    $m = [regex]::Match($sumsTxt, '(?m)^\s*([0-9A-Fa-f]{64})\s+\*?sysmonconfig\.xml\s*$', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
                    if (-not $m.Success) {
                        throw "sysmon-modular SHA256SUMS icinde sysmonconfig.xml kaydi bulunamadi (fail-closed)!"
                    }
                    $dlHash = (Get-FileHash -LiteralPath $workFile -Algorithm SHA256).Hash.ToUpperInvariant()
                    if ($dlHash -cne $m.Groups[1].Value.ToUpperInvariant()) {
                        throw "sysmonconfig.xml SHA256SUMS dogrulamasi basarisiz!"
                    }
                } catch {
                    Write-Warning "sysmon-modular SHA256SUMS kontrolu atlanamadi: $($_.Exception.Message)"
                    throw
                }
            }
            'sysmon-modular-LICENSE.md' {
                Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/olafhartong/sysmon-modular/master/license.md' -OutFile $workFile -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
            }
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
            Copy-Item -LiteralPath $workFile -Destination $targetPath -Force
            $asset.sha256 = $newHash
            $asset.size = $newSize
            $asset.retrieved = $today
            $updatedCount++
            Write-Host "[UPDATED] $fileName ($newSize bayt, SHA-256: $($newHash.Substring(0,16))...)" -ForegroundColor Green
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
