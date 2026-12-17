<#
.SYNOPSIS
    Builds and verifies a reproducible KaanUtil portable release ZIP archive.
.DESCRIPTION
    Packages KaanUtil under a clean KaanUtil/ root directory using an explicit allowlist.
    By default, non-redistributable offline assets declared in assets\offline\manifest.json
    ("redistributable": false) and dev/test directories (.git, .github, .vscode, pester, lint)
    are strictly excluded. Use -IncludeNonRedistributable only for private local USB bundles
    (defaults to output\KaanUtil_Offline_Full.zip, never uploaded to GitHub Releases).
.PARAMETER OutputPath
    Destination path for the ZIP archive. Defaults to output\KaanUtil_Release.zip
    (or output\KaanUtil_Offline_Full.zip when -IncludeNonRedistributable is specified).
.PARAMETER IncludeNonRedistributable
    Include offline assets marked "redistributable": false in assets\offline\manifest.json
    when present on disk. Intended for local offline USB use only.
.PARAMETER SkipBuild
    Skip running Test-KaanIntegrity.ps1 and Compile.ps1 -Release. Still enforces SHA-256
    verification between output\KaanUtil.ps1 and output\release-checksums.txt.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$OutputPath,
    [switch]$IncludeNonRedistributable,
    [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $defaultFileName = if ($IncludeNonRedistributable) { 'KaanUtil_Offline_Full.zip' } else { 'KaanUtil_Release.zip' }
    $OutputPath = Join-Path (Join-Path $root 'output') $defaultFileName
}
$OutputPath = [IO.Path]::GetFullPath($OutputPath)

function Get-KaanStreamSha256 {
    param([Parameter(Mandatory = $true)][System.IO.Stream]$Stream)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha.ComputeHash($Stream)
        return ([BitConverter]::ToString($hashBytes).Replace('-', '')).ToUpperInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Test-KaanReleaseZipAllowedFile {
    param(
        [Parameter(Mandatory = $true)][string]$RelativePath,
        [Parameter(Mandatory = $true)][string]$FileName
    )

    $norm = $RelativePath.Replace('\', '/')
    if ($FileName -match '(?i)\.(log|tmp|bak|orig|rej)$' -or
        $FileName -in @('desktop.ini', '.DS_Store', 'testResults.xml') -or
        $FileName -match '(?i)\.pyc$' -or
        $norm -match '(?i)(^|/)(__pycache__|\.venv|\.git|\.github|\.vscode|pester|lint)(/|$)') {
        return $false
    }
    return $true
}

# 1. Integrity + Release Build (unless -SkipBuild)
if (-not $SkipBuild) {
    Write-Host '[ZIP 1/4] Butunluk taramasi calistiriliyor...' -ForegroundColor Yellow
    $integrityScript = Join-Path $root 'Test-KaanIntegrity.ps1'
    $integrityResult = & $integrityScript | Select-Object -Last 1
    if ($null -eq $integrityResult -or -not $integrityResult.Passed) {
        $errCount = if ($integrityResult -and $integrityResult.Counts) { $integrityResult.Counts.Errors } else { '?' }
        throw "Butunluk testi basarisiz oldu ($errCount hata). ZIP paketleme iptal edildi."
    }

    Write-Host '[ZIP 2/4] output\KaanUtil.ps1 derleniyor (Compile.ps1 -Release)...' -ForegroundColor Yellow
    $compileScript = Join-Path $root 'Compile.ps1'
    $hostExe = Join-Path $PSHOME $(if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' })
    & $hostExe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $compileScript -Release
    if ($LASTEXITCODE -ne 0) {
        throw "Compile.ps1 -Release basarisiz oldu (cikis kodu: $LASTEXITCODE)."
    }
}

# 2. Verify output\KaanUtil.ps1 and output\release-checksums.txt match before packing
Write-Host '[ZIP 3/4] Derleme ve SHA-256 saglama listesi dogrulaniyor...' -ForegroundColor Yellow
$compiledPath = Join-Path $root 'output\KaanUtil.ps1'
$checksumPath = Join-Path $root 'output\release-checksums.txt'
if (-not (Test-Path -LiteralPath $compiledPath -PathType Leaf)) {
    throw "Derlenmis paket bulunamadi: $compiledPath"
}
if (-not (Test-Path -LiteralPath $checksumPath -PathType Leaf)) {
    throw "Saglama listesi bulunamadi: $checksumPath"
}

$compiledSha256 = (Get-FileHash -LiteralPath $compiledPath -Algorithm SHA256).Hash.ToUpperInvariant()
$checksumText = [IO.File]::ReadAllText($checksumPath, [Text.Encoding]::UTF8)
$checksumMatch = [regex]::Match($checksumText, '(?m)^\s*([0-9A-Fa-f]{64})\s+\*?KaanUtil\.ps1\s*$')
if (-not $checksumMatch.Success) {
    throw "release-checksums.txt icinde KaanUtil.ps1 satiri bulunamadi."
}
$listedSha256 = $checksumMatch.Groups[1].Value.ToUpperInvariant()
if ($listedSha256 -ne $compiledSha256) {
    throw "SHA-256 uyusmazligi! release-checksums.txt=$listedSha256, dosya=$compiledSha256"
}

# 3. Parse offline manifest & build explicit allowlist
$manifestPath = Join-Path $root 'assets\offline\manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "Offline manifest bulunamadi: $manifestPath"
}
$manifestObj = [IO.File]::ReadAllText($manifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop
$nonRedistFiles = New-Object System.Collections.Generic.List[string]
$entriesToPack = New-Object 'System.Collections.Generic.SortedDictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)

$addEntry = {
    param([string]$FullPath, [string]$RelativePath)
    $relNorm = $RelativePath.Replace('\', '/').TrimStart('/')
    $entryName = "KaanUtil/$relNorm"
    $entriesToPack[$entryName] = $FullPath
}

# Root allowlisted files
foreach ($rootFile in @('Compile.ps1', 'KaanUtil-Baslat.cmd', 'LICENSE', 'README.md', 'run.ps1', 'Start-KaanUtil.ps1', 'Test-KaanIntegrity.ps1')) {
    $fp = Join-Path $root $rootFile
    if (-not (Test-Path -LiteralPath $fp -PathType Leaf)) {
        throw "Zorunlu kok dosya eksik: $rootFile"
    }
    & $addEntry $fp $rootFile
}

# Recursive allowlisted directories
foreach ($dirRel in @('config', 'functions', 'scripts', 'xaml', 'assets\icons')) {
    $dirFull = Join-Path $root $dirRel
    if (-not (Test-Path -LiteralPath $dirFull -PathType Container)) {
        throw "Zorunlu dizin eksik: $dirRel"
    }
    foreach ($f in (Get-ChildItem -LiteralPath $dirFull -Recurse -File)) {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/')
        if (Test-KaanReleaseZipAllowedFile -RelativePath $rel -FileName $f.Name) {
            & $addEntry $f.FullName $rel
        }
    }
}

# tools\ recursively excluding runtime/secret folders and temp/zip artifacts
$toolsFull = Join-Path $root 'tools'
if (Test-Path -LiteralPath $toolsFull -PathType Container) {
    foreach ($f in (Get-ChildItem -LiteralPath $toolsFull -Recurse -File)) {
        $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/')
        $relNorm = $rel.Replace('\', '/')
        if ($relNorm -match '(?i)^tools/(Logs|Reports|State|DriverStoreBackup)(/|$)' -or
            $relNorm -match '(?i)(^|/)(\.wrangler|node_modules)(/|$)' -or
            $f.Name -match '(?i)^(\.dev\.vars|\.env)' -or
            $f.Name -match '(?i)\.zip$') {
            continue
        }
        if (Test-KaanReleaseZipAllowedFile -RelativePath $rel -FileName $f.Name) {
            & $addEntry $f.FullName $rel
        }
    }
}

# Single allowlisted files
foreach ($singleRel in @('assets\wallpaper.jpg', 'assets\KaanProfile.ps1', 'output\KaanUtil.ps1', 'output\release-checksums.txt')) {
    $fp = Join-Path $root $singleRel
    if (-not (Test-Path -LiteralPath $fp -PathType Leaf)) {
        throw "Zorunlu paket dosyasi eksik: $singleRel"
    }
    & $addEntry $fp $singleRel
}

# Drivers\*\.gitkeep only
$driversRoot = Join-Path $root 'Drivers'
if (Test-Path -LiteralPath $driversRoot -PathType Container) {
    foreach ($subDir in (Get-ChildItem -LiteralPath $driversRoot -Directory)) {
        $gitkeep = Join-Path $subDir.FullName '.gitkeep'
        if (Test-Path -LiteralPath $gitkeep -PathType Leaf) {
            $rel = $gitkeep.Substring($root.Length).TrimStart('\', '/')
            & $addEntry $gitkeep $rel
        }
    }
}

# Offline assets governed by manifest.json
& $addEntry $manifestPath 'assets\offline\manifest.json'
foreach ($asset in @($manifestObj.assets)) {
    $assetFile = [string]$asset.file
    $isRedist = [bool]$asset.redistributable
    if (-not $isRedist) {
        [void]$nonRedistFiles.Add($assetFile)
        if (-not $IncludeNonRedistributable) {
            continue
        }
    }
    $assetFull = Join-Path (Join-Path $root 'assets\offline') $assetFile
    if (-not (Test-Path -LiteralPath $assetFull -PathType Leaf)) {
        if ($isRedist) {
            throw "Redistributable offline varlik eksik: assets\offline\$assetFile"
        }
        continue
    }
    $actualAssetHash = (Get-FileHash -LiteralPath $assetFull -Algorithm SHA256).Hash.ToUpperInvariant()
    $expectedAssetHash = ([string]$asset.sha256).ToUpperInvariant()
    if ($actualAssetHash -ne $expectedAssetHash) {
        throw "Offline varlik SHA-256 uyusmazligi ($assetFile): beklenen=$expectedAssetHash, bulunan=$actualAssetHash"
    }
    & $addEntry $assetFull "assets\offline\$assetFile"
}

if (-not $PSCmdlet.ShouldProcess($OutputPath, "KaanUtil tasinabilir surum ZIP arsivini olustur ($($entriesToPack.Count) dosya)")) {
    return $null
}

# 4. Atomic ZIP creation + post-pack self-verification
Write-Host "[ZIP 4/4] Arsiv olusturuluyor ve dogrulaniyor: $OutputPath ($($entriesToPack.Count) dosya)..." -ForegroundColor Yellow
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$outDir = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($outDir)) {
    [void][IO.Directory]::CreateDirectory($outDir)
}

$tmpZip = "$OutputPath.tmp.$([guid]::NewGuid().ToString('N'))"
try {
    $zipWrite = [System.IO.Compression.ZipFile]::Open($tmpZip, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($kvp in $entriesToPack.GetEnumerator()) {
            [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $zipWrite,
                $kvp.Value,
                $kvp.Key,
                [System.IO.Compression.CompressionLevel]::Optimal
            )
        }
    } finally {
        $zipWrite.Dispose()
    }

    if (Test-Path -LiteralPath $OutputPath -PathType Leaf) {
        [IO.File]::Delete($OutputPath)
    }
    [IO.File]::Move($tmpZip, $OutputPath)
} finally {
    if (Test-Path -LiteralPath $tmpZip -PathType Leaf) {
        [IO.File]::Delete($tmpZip)
    }
}

# Post-pack self-verification on the written ZIP
$zipRead = [System.IO.Compression.ZipFile]::OpenRead($OutputPath)
try {
    $zipEntries = @($zipRead.Entries)
    foreach ($e in $zipEntries) {
        if (-not $e.FullName.StartsWith('KaanUtil/', [StringComparison]::Ordinal) -or $e.FullName.Contains('\')) {
            throw "ZIP giris yolu sozlesmesi ihlali: $($e.FullName)"
        }
        if ($e.FullName -match '(?i)^KaanUtil/(\.git|\.github|\.vscode|pester|lint)(/|$)' -or
            $e.FullName -match '(?i)\.(log|tmp|bak|orig|rej)$' -or
            $e.FullName -match '(?i)^KaanUtil/CrysisDaye\.ps1$') {
            throw "ZIP icinde yasakli/bayat dosya tespit edildi: $($e.FullName)"
        }
        if (-not $IncludeNonRedistributable) {
            foreach ($nr in $nonRedistFiles) {
                if ($e.FullName.EndsWith("/$nr", [StringComparison]::OrdinalIgnoreCase)) {
                    throw "Lisans ihlali: redistributable=false dosya ZIP'e giremez: $($e.FullName)"
                }
            }
        }
    }

    $scriptEntry = $zipRead.GetEntry('KaanUtil/output/KaanUtil.ps1')
    $checksumEntry = $zipRead.GetEntry('KaanUtil/output/release-checksums.txt')
    if ($null -eq $scriptEntry -or $null -eq $checksumEntry) {
        throw "ZIP icinde output/KaanUtil.ps1 veya output/release-checksums.txt eksik."
    }

    $sStream = $scriptEntry.Open()
    try { $zipCompiledSha = Get-KaanStreamSha256 -Stream $sStream } finally { $sStream.Dispose() }

    $cReader = New-Object System.IO.StreamReader($checksumEntry.Open(), [Text.Encoding]::UTF8)
    try { $zipChecksumText = $cReader.ReadToEnd() } finally { $cReader.Dispose() }

    $zipCsMatch = [regex]::Match($zipChecksumText, '(?m)^\s*([0-9A-Fa-f]{64})\s+\*?KaanUtil\.ps1\s*$')
    if (-not $zipCsMatch.Success -or $zipCsMatch.Groups[1].Value.ToUpperInvariant() -ne $zipCompiledSha) {
        throw "ZIP icindeki KaanUtil.ps1 SHA-256 degeri release-checksums.txt ile uyusmuyor!"
    }
} finally {
    $zipRead.Dispose()
}

$zipInfo = Get-Item -LiteralPath $OutputPath
$zipSha256 = (Get-FileHash -LiteralPath $OutputPath -Algorithm SHA256).Hash.ToUpperInvariant()

Write-Host "[ZIP] Dogrulandi: $OutputPath" -ForegroundColor Green
Write-Host ("      Boyut: {0:N0} bayt ({1:N2} MB) | Dosya: {2} | ZIP SHA-256: {3}" -f $zipInfo.Length, ($zipInfo.Length / 1MB), $entriesToPack.Count, $zipSha256) -ForegroundColor Cyan

[pscustomobject]@{
    ZipPath                   = $OutputPath
    ZipSha256                 = $zipSha256
    ZipSizeBytes              = [int64]$zipInfo.Length
    EntryCount                = $entriesToPack.Count
    CompiledSha256            = $compiledSha256
    IncludeNonRedistributable = [bool]$IncludeNonRedistributable
    Verified                  = $true
}
