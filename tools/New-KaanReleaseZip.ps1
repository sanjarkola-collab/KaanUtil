<#
.SYNOPSIS
    Builds and verifies reproducible KaanUtil release archives.
.DESCRIPTION
    Supports three explicit package modes so end-user downloads stay small (< 2 MB) while
    offline assets and full developer source stay cleanly separated:

      -Release       (default): output\KaanUtil_Release.zip (< 2 MB).
                     Runtime-only files: Start-KaanUtil.ps1, KaanUtil-Baslat.cmd, run.ps1,
                     README.md, LICENSE, output\KaanUtil.ps1, output\release-checksums.txt,
                     assets\wallpaper.jpg, assets\icons\*.png, assets\offline\manifest.json,
                     Drivers\*\.gitkeep. Excludes raw source/dev tools and large offline ZIPs.

      -OfflineAssets: output\KaanUtil_Offline_Assets.zip.
                      Contains assets\offline\manifest.json plus SHA-256 verified offline
                      assets marked "redistributable": true (or all present assets when
                      -IncludeNonRedistributable is used for local USB bundles, defaulting to
                      output\KaanUtil_Offline_Full.zip).

      -SourceDev:     output\KaanUtil_Source_Dev.zip.
                      Contains developer source, build/integrity scripts, configs, functions,
                      scripts, xaml, and tools (excluding runtime/secret dirs).
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [ValidateSet('Release', 'OfflineAssets', 'SourceDev')]
    [string]$PackageMode = 'Release',
    [string]$OutputPath,
    [switch]$IncludeNonRedistributable,
    [switch]$SkipBuild
)

$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$maxReleaseZipBytes = 2097152 # 2 MB strict budget for user-facing KaanUtil_Release.zip

if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $defaultFileName = switch ($PackageMode) {
        'Release' {
            if ($IncludeNonRedistributable) { 'KaanUtil_Offline_Full.zip' } else { 'KaanUtil_Release.zip' }
        }
        'OfflineAssets' {
            if ($IncludeNonRedistributable) { 'KaanUtil_Offline_Full.zip' } else { 'KaanUtil_Offline_Assets.zip' }
        }
        'SourceDev' { 'KaanUtil_Source_Dev.zip' }
    }
    $OutputPath = Join-Path (Join-Path $root 'output') $defaultFileName
}
$OutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)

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
    if ([regex]::IsMatch($FileName, '\.(log|tmp|bak|orig|rej)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -or
        $FileName -in @('desktop.ini', '.DS_Store', 'testResults.xml') -or
        [regex]::IsMatch($FileName, '\.pyc$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -or
        [regex]::IsMatch($norm, '(^|/)(__pycache__|\.venv|\.git|\.github|\.vscode|pester|lint)(/|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
        return $false
    }
    return $true
}

# 1. Integrity + Release Build (only required for Release / SourceDev when -SkipBuild is absent)
if (-not $SkipBuild -and $PackageMode -ne 'OfflineAssets') {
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

# 2. Verify output\KaanUtil.ps1 and output\release-checksums.txt match for Release mode
$compiledSha256 = $null
if ($PackageMode -eq 'Release') {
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
    if ($listedSha256 -cne $compiledSha256) {
        throw "SHA-256 uyusmazligi! release-checksums.txt=$listedSha256, dosya=$compiledSha256"
    }
}

# 3. Parse offline manifest & build explicit allowlist for selected PackageMode
$manifestPath = Join-Path $root 'assets\offline\manifest.json'
if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "Offline manifest bulunamadi: $manifestPath"
}
$manifestObj = [IO.File]::ReadAllText($manifestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop
$nonRedistFiles = New-Object System.Collections.Generic.List[string]
foreach ($asset in @($manifestObj.assets)) {
    if (-not [bool]$asset.redistributable) {
        [void]$nonRedistFiles.Add([string]$asset.file)
    }
}

$entriesToPack = New-Object 'System.Collections.Generic.SortedDictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
$addEntry = {
    param([string]$FullPath, [string]$RelativePath)
    $relNorm = $RelativePath.Replace('\', '/').TrimStart('/')
    $entryName = "KaanUtil/$relNorm"
    $entriesToPack[$entryName] = $FullPath
}

if ($PackageMode -eq 'Release') {
    # Slim user-facing runtime package (target: < 2 MB)
    foreach ($rootFile in @('KaanUtil-Baslat.cmd', 'LICENSE', 'README.md', 'run.ps1', 'Start-KaanUtil.ps1')) {
        $fp = Join-Path $root $rootFile
        if (-not (Test-Path -LiteralPath $fp -PathType Leaf)) {
            throw "Zorunlu kok dosya eksik: $rootFile"
        }
        & $addEntry $fp $rootFile
    }

    foreach ($singleRel in @('assets\wallpaper.jpg', 'assets\offline\manifest.json', 'output\KaanUtil.ps1', 'output\release-checksums.txt')) {
        $fp = Join-Path $root $singleRel
        if (-not (Test-Path -LiteralPath $fp -PathType Leaf)) {
            throw "Zorunlu paket dosyasi eksik: $singleRel"
        }
        & $addEntry $fp $singleRel
    }

    $iconsFull = Join-Path $root 'assets\icons'
    if (Test-Path -LiteralPath $iconsFull -PathType Container) {
        foreach ($f in (Get-ChildItem -LiteralPath $iconsFull -Recurse -File)) {
            $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/')
            if (Test-KaanReleaseZipAllowedFile -RelativePath $rel -FileName $f.Name) {
                & $addEntry $f.FullName $rel
            }
        }
    }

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

    if ($IncludeNonRedistributable) {
        $offlineRootFull = [IO.Path]::GetFullPath((Join-Path $root 'assets\offline')).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
        foreach ($asset in @($manifestObj.assets)) {
            $assetFile = [string]$asset.file
            if ([string]::IsNullOrWhiteSpace($assetFile) -or [IO.Path]::IsPathRooted($assetFile) -or $assetFile -match '[\\/]|(\.\.)') {
                throw "Gecersiz offline varlik dosya adi: $assetFile"
            }
            $assetFull = [IO.Path]::GetFullPath((Join-Path (Join-Path $root 'assets\offline') $assetFile))
            if (-not $assetFull.StartsWith($offlineRootFull, [StringComparison]::OrdinalIgnoreCase)) {
                throw "Offline varlik yolu dizin disina tasiyor: $assetFile"
            }
            if (-not (Test-Path -LiteralPath $assetFull -PathType Leaf)) { continue }
            $actualAssetHash = (Get-FileHash -LiteralPath $assetFull -Algorithm SHA256).Hash.ToUpperInvariant()
            $expectedAssetHash = ([string]$asset.sha256).ToUpperInvariant()
            if ($actualAssetHash -cne $expectedAssetHash) {
                throw "Offline varlik SHA-256 uyusmazligi ($assetFile): beklenen=$expectedAssetHash, bulunan=$actualAssetHash"
            }
            & $addEntry $assetFull "assets\offline\$assetFile"
        }
    }
} elseif ($PackageMode -eq 'OfflineAssets') {
    & $addEntry $manifestPath 'assets\offline\manifest.json'
    $offlineRootFull = [IO.Path]::GetFullPath((Join-Path $root 'assets\offline')).TrimEnd('\', '/') + [IO.Path]::DirectorySeparatorChar
    foreach ($asset in @($manifestObj.assets)) {
        $assetFile = [string]$asset.file
        $isRedist = [bool]$asset.redistributable
        if (-not $isRedist -and -not $IncludeNonRedistributable) {
            continue
        }
        if ([string]::IsNullOrWhiteSpace($assetFile) -or [IO.Path]::IsPathRooted($assetFile) -or $assetFile -match '[\\/]|(\.\.)') {
            throw "Gecersiz offline varlik dosya adi: $assetFile"
        }
        $assetFull = [IO.Path]::GetFullPath((Join-Path (Join-Path $root 'assets\offline') $assetFile))
        if (-not $assetFull.StartsWith($offlineRootFull, [StringComparison]::OrdinalIgnoreCase)) {
            throw "Offline varlik yolu dizin disina tasiyor: $assetFile"
        }
        if (-not (Test-Path -LiteralPath $assetFull -PathType Leaf)) {
            if ($isRedist) {
                throw "Redistributable offline varlik eksik: assets\offline\$assetFile"
            }
            continue
        }
        $actualAssetHash = (Get-FileHash -LiteralPath $assetFull -Algorithm SHA256).Hash.ToUpperInvariant()
        $expectedAssetHash = ([string]$asset.sha256).ToUpperInvariant()
        if ($actualAssetHash -cne $expectedAssetHash) {
            throw "Offline varlik SHA-256 uyusmazligi ($assetFile): beklenen=$expectedAssetHash, bulunan=$actualAssetHash"
        }
        & $addEntry $assetFull "assets\offline\$assetFile"
    }
} elseif ($PackageMode -eq 'SourceDev') {
    foreach ($rootFile in @('Compile.ps1', 'KaanUtil-Baslat.cmd', 'LICENSE', 'README.md', 'run.ps1', 'Start-KaanUtil.ps1', 'Test-KaanIntegrity.ps1')) {
        $fp = Join-Path $root $rootFile
        if (-not (Test-Path -LiteralPath $fp -PathType Leaf)) {
            throw "Zorunlu kok dosya eksik: $rootFile"
        }
        & $addEntry $fp $rootFile
    }
    foreach ($dirRel in @('config', 'functions', 'scripts', 'xaml')) {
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
    $toolsFull = Join-Path $root 'tools'
    if (Test-Path -LiteralPath $toolsFull -PathType Container) {
        foreach ($f in (Get-ChildItem -LiteralPath $toolsFull -Recurse -File)) {
            $rel = $f.FullName.Substring($root.Length).TrimStart('\', '/')
            $relNorm = $rel.Replace('\', '/')
            if ([regex]::IsMatch($relNorm, '^tools/(Logs|Reports|State|DriverStoreBackup)(/|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -or
                [regex]::IsMatch($relNorm, '(^|/)(\.wrangler|node_modules)(/|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -or
                [regex]::IsMatch($f.Name, '^(\.dev\.vars|\.env)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -or
                [regex]::IsMatch($f.Name, '\.zip$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
                continue
            }
            if (Test-KaanReleaseZipAllowedFile -RelativePath $rel -FileName $f.Name) {
                & $addEntry $f.FullName $rel
            }
        }
    }
    foreach ($singleRel in @('assets\offline\manifest.json')) {
        $fp = Join-Path $root $singleRel
        if (Test-Path -LiteralPath $fp -PathType Leaf) {
            & $addEntry $fp $singleRel
        }
    }
}

if (-not $PSCmdlet.ShouldProcess($OutputPath, "KaanUtil $PackageMode ZIP arsivini olustur ($($entriesToPack.Count) dosya)")) {
    return $null
}

# 4. Atomic ZIP creation + post-pack self-verification
Write-Host "[ZIP 4/4] Arsiv ($PackageMode) olusturuluyor ve dogrulaniyor: $OutputPath ($($entriesToPack.Count) dosya)..." -ForegroundColor Yellow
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

    # Post-pack self-verification on $tmpZip BEFORE replacing any previous good release
    $zipRead = [System.IO.Compression.ZipFile]::OpenRead($tmpZip)
    try {
        $zipEntries = @($zipRead.Entries)
        foreach ($e in $zipEntries) {
            if (-not $e.FullName.StartsWith('KaanUtil/', [StringComparison]::Ordinal) -or $e.FullName.Contains('\')) {
                throw "ZIP giris yolu sozlesmesi ihlali: $($e.FullName)"
            }
            if ([regex]::IsMatch($e.FullName, '^KaanUtil/(\.git|\.github|\.vscode|pester|lint)(/|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -or
                [regex]::IsMatch($e.FullName, '\.(log|tmp|bak|orig|rej)$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -or
                [regex]::IsMatch($e.FullName, '^KaanUtil/CrysisDaye\.ps1$', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
                throw "ZIP icinde yasakli/bayat dosya tespit edildi: $($e.FullName)"
            }
            if (-not $IncludeNonRedistributable) {
                foreach ($nr in $nonRedistFiles) {
                    if ($e.FullName.EndsWith("/$nr", [StringComparison]::OrdinalIgnoreCase)) {
                        throw "Lisans ihlali: redistributable=false dosya ZIP'e giremez: $($e.FullName)"
                    }
                }
            }
            if ($PackageMode -eq 'Release' -and -not $IncludeNonRedistributable) {
                if ([regex]::IsMatch($e.FullName, '^KaanUtil/(Compile\.ps1|Test-KaanIntegrity\.ps1|(config|functions|scripts|xaml|tools)/)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
                    throw "Slim Release ZIP icinde gelistirici/ham kaynak dosyasi bulunamaz: $($e.FullName)"
                }
                if ([regex]::IsMatch($e.FullName, '^KaanUtil/assets/offline/(?!manifest\.json$).+', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
                    throw "Slim Release ZIP icinde buyuk offline varlik bulunamaz (ayri KaanUtil_Offline_Assets.zip paketine tasinmalidir): $($e.FullName)"
                }
            }
        }

        if ($PackageMode -eq 'Release') {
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
            if (-not $zipCsMatch.Success -or $zipCsMatch.Groups[1].Value.ToUpperInvariant() -cne $zipCompiledSha) {
                throw "ZIP icindeki KaanUtil.ps1 SHA-256 degeri release-checksums.txt ile uyusmuyor!"
            }
        }
    } finally {
        $zipRead.Dispose()
    }

    $tmpZipInfo = Get-Item -LiteralPath $tmpZip
    if ($PackageMode -eq 'Release' -and -not $IncludeNonRedistributable -and $tmpZipInfo.Length -gt $maxReleaseZipBytes) {
        throw ("KaanUtil_Release.zip boyut butcesini asti! Boyut={0:N2} MB ({1} bayt), hedef <= 2.00 MB ({2} bayt)." -f ($tmpZipInfo.Length / 1MB), $tmpZipInfo.Length, $maxReleaseZipBytes)
    }

    if ([IO.File]::Exists($OutputPath)) {
        try {
            [IO.File]::Replace($tmpZip, $OutputPath, [NullString]::Value)
        } catch [System.IO.IOException] {
            $bakZip = "$OutputPath.$([guid]::NewGuid().ToString('N')).bak"
            [IO.File]::Move($OutputPath, $bakZip)
            try {
                [IO.File]::Move($tmpZip, $OutputPath)
            } catch {
                [IO.File]::Move($bakZip, $OutputPath)
                throw
            }
            if ([IO.File]::Exists($bakZip)) { [IO.File]::Delete($bakZip) }
        }
    } else {
        [IO.File]::Move($tmpZip, $OutputPath)
    }
} finally {
    if (Test-Path -LiteralPath $tmpZip -PathType Leaf) {
        [IO.File]::Delete($tmpZip)
    }
}

$zipInfo = Get-Item -LiteralPath $OutputPath
$zipSha256 = (Get-FileHash -LiteralPath $OutputPath -Algorithm SHA256).Hash.ToUpperInvariant()

# Write/refresh release-zip-checksums.txt only for canonical outputs inside output\
$outDir = Join-Path $root 'output'
$outDirFull = [IO.Path]::GetFullPath($outDir).TrimEnd('\') + '\'
$outPathFull = [IO.Path]::GetFullPath($OutputPath)
$isCanonicalOut = ($PackageMode -in @('Release', 'OfflineAssets')) -and (-not $IncludeNonRedistributable) -and $outPathFull.StartsWith($outDirFull, [StringComparison]::OrdinalIgnoreCase)
if ($isCanonicalOut -and (Test-Path -LiteralPath $outDir -PathType Container)) {
    $zipCheckLines = New-Object System.Collections.Generic.List[string]
    $zipCheckLines.Add('# KaanUtil Release Archive Integrity Hashes (SHA-256)')
    $zipCheckLines.Add(('# GeneratedUtc: ' + [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)))
    $zipCheckLines.Add('')
    foreach ($artifactName in @('KaanUtil.ps1', 'KaanUtil_Release.zip', 'KaanUtil_Offline_Assets.zip')) {
        $artifactPath = Join-Path $outDir $artifactName
        if (Test-Path -LiteralPath $artifactPath -PathType Leaf) {
            $artifactHash = (Get-FileHash -LiteralPath $artifactPath -Algorithm SHA256).Hash.ToUpperInvariant()
            $zipCheckLines.Add("$artifactHash  $artifactName")
        }
    }
    $zipCheckPath = Join-Path $outDir 'release-zip-checksums.txt'
    [IO.File]::WriteAllText($zipCheckPath, (($zipCheckLines -join "`r`n") + "`r`n"), [Text.UTF8Encoding]::new($false))
}

Write-Host "[ZIP] Dogrulandi ($PackageMode): $OutputPath" -ForegroundColor Green
Write-Host ("      Boyut: {0:N0} bayt ({1:N2} MB) | Dosya: {2} | ZIP SHA-256: {3}" -f $zipInfo.Length, ($zipInfo.Length / 1MB), $entriesToPack.Count, $zipSha256) -ForegroundColor Cyan

[pscustomobject]@{
    PackageMode               = $PackageMode
    ZipPath                   = $OutputPath
    ZipSha256                 = $zipSha256
    ZipSizeBytes              = [int64]$zipInfo.Length
    EntryCount                = $entriesToPack.Count
    CompiledSha256            = $compiledSha256
    IncludeNonRedistributable = [bool]$IncludeNonRedistributable
    Verified                  = $true
}
