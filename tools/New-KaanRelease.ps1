<#
.SYNOPSIS
    Automates KaanUtil release packaging and SHA256 integrity validation for GitHub Releases.
.DESCRIPTION
    1. Test-KaanIntegrity.ps1 must pass.
    2. Compile.ps1 -Release builds output\KaanUtil.ps1 (the only compiled output) and writes
       output\release-checksums.txt.
    3. The listed SHA-256 must match the package, because run.ps1 refuses a download whose
       hash differs from that list.
    4. Unless -SkipZip is passed, tools\New-KaanReleaseZip.ps1 builds and verifies the
       portable KaanUtil_Release.zip archive.
#>
[CmdletBinding()]
param(
    [string]$ZipOutputPath,
    [switch]$SkipZip,
    [switch]$IncludeNonRedistributable
)

$root = Split-Path -Parent $PSScriptRoot
Write-Host "`n====================================================================" -ForegroundColor Cyan
Write-Host "  KAANUTIL - GITHUB RELEASE OTOMASYONU" -ForegroundColor Cyan
Write-Host "====================================================================`n"

# 1. Bütünlük Testini Çalıştır
Write-Host "[1/4] Bütünlük testi calistiriliyor..." -ForegroundColor Yellow
# Test-KaanIntegrity.ps1 sonuc nesnesini (Passed, ExitCode, Counts, Issues) dondurur ve
# ayrica 'exit' ile cikis kodu verir. Surec icinde cagrildiginda nesne okunur; ikisi de
# ayni sonucu tasir.
$integrityScript = Join-Path $root "Test-KaanIntegrity.ps1"
$integrityResult = & $integrityScript | Select-Object -Last 1
if ($null -eq $integrityResult -or -not $integrityResult.Passed) {
    $errCount = if ($integrityResult -and $integrityResult.Counts) { $integrityResult.Counts.Errors } else { "?" }
    Write-Error "Bütünlük testi basarisiz oldu ($errCount hata)! Sürüm olusturma iptal edildi."
    if ($integrityResult -and $integrityResult.Issues) {
        $integrityResult.Issues | ForEach-Object { Write-Host "  - $($_.Type) $($_.File):$($_.Line) $($_.Message)" -ForegroundColor Red }
    }
    exit 1
}

# 2. Derleme (-Release: release-checksums.txt de yazilir; tek yazici Compile.ps1'dir)
Write-Host "`n[2/4] output\KaanUtil.ps1 derleniyor..." -ForegroundColor Yellow
$compileScript = Join-Path $root "Compile.ps1"
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $compileScript -Release
if ($LASTEXITCODE -ne 0) {
    Write-Error "Derleme basarisiz oldu!"
    exit 1
}

# 3. SHA-256 saglama listesini DOGRULA (URETME - Compile.ps1 -Release uretti).
# Liste eksikse veya paketle uyusmuyorsa surum uretimi DURUR: run.ps1 indirdigi paketi bu
# listeye karsi dogrular ve tutmazsa kurulumu "GUVENLIK IHLALI" ile keser.
Write-Host "`n[3/4] SHA-256 saglama listesi dogrulaniyor..." -ForegroundColor Yellow
$outputDir = Join-Path $root "output"
$releaseChecksumFile = Join-Path $outputDir "release-checksums.txt"

if (-not (Test-Path -LiteralPath $releaseChecksumFile -PathType Leaf)) {
    Write-Error "release-checksums.txt uretilmemis: $releaseChecksumFile"
    exit 1
}

$checksumText = Get-Content -LiteralPath $releaseChecksumFile -Raw -Encoding UTF8
$filesToHash = @("KaanUtil.ps1")
$mismatch = 0

foreach ($fn in $filesToHash) {
    $fp = Join-Path $outputDir $fn
    if (-not (Test-Path -LiteralPath $fp -PathType Leaf)) {
        Write-Host "  -> $fn : PAKET YOK" -ForegroundColor Red
        $mismatch++
        continue
    }
    $actual = (Get-FileHash -LiteralPath $fp -Algorithm SHA256).Hash.ToUpperInvariant()
    $listed = ([regex]::Match($checksumText, ('(?m)^([0-9A-Fa-f]{64})\s+' + [regex]::Escape($fn) + '\s*$'))).Groups[1].Value
    if ([string]::IsNullOrWhiteSpace($listed)) {
        Write-Host "  -> $fn : LISTEDE SATIRI YOK" -ForegroundColor Red
        $mismatch++
    } elseif ($listed.ToUpperInvariant() -ne $actual) {
        Write-Host "  -> $fn : UYUSMUYOR" -ForegroundColor Red
        Write-Host "       listede: $listed" -ForegroundColor Red
        Write-Host "       dosyada: $actual" -ForegroundColor Red
        $mismatch++
    } else {
        Write-Host "  -> $fn : $actual" -ForegroundColor Green
    }
}

if ($mismatch -gt 0) {
    Write-Error "release-checksums.txt paketle uyusmuyor ($mismatch kalem). Compile.ps1 -Release yeniden calistirilmali; aksi halde her uzaktan kurulum GUVENLIK IHLALI ile durur."
    exit 1
}

Write-Host "`n[Release] release-checksums.txt paketle uyusuyor: $releaseChecksumFile" -ForegroundColor Cyan

if (-not $SkipZip) {
    Write-Host "`n[4/4] Tasinabilir surum ZIP arsivleri olusturuluyor..." -ForegroundColor Yellow
    $zipScript = Join-Path $root 'tools\New-KaanReleaseZip.ps1'
    $zipParams = @{ PackageMode = 'Release'; SkipBuild = $true }
    if (-not [string]::IsNullOrWhiteSpace($ZipOutputPath)) {
        $zipParams['OutputPath'] = $ZipOutputPath
    }
    if ($IncludeNonRedistributable) {
        $zipParams['IncludeNonRedistributable'] = $true
    }
    $zipResult = & $zipScript @zipParams | Select-Object -Last 1
    if ($null -eq $zipResult -or -not $zipResult.Verified) {
        Write-Error "Tasinabilir surum ZIP arsivi dogrulanamadi!"
        exit 1
    }

    if (-not $IncludeNonRedistributable) {
        $offlineResult = & $zipScript -PackageMode OfflineAssets -SkipBuild | Select-Object -Last 1
        if ($null -eq $offlineResult -or -not $offlineResult.Verified) {
            Write-Error "Offline varlik ZIP arsivi dogrulanamadi!"
            exit 1
        }
    }
}

Write-Host "KaanUtil yayinlanmaya hazir!`n" -ForegroundColor Green
