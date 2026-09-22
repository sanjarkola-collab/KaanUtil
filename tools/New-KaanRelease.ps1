<#
.SYNOPSIS
    Automates KaanUtil release packaging and SHA256 integrity validation for GitHub Releases.
#>
[CmdletBinding()]
param()

$root = Split-Path -Parent $PSScriptRoot
Write-Host "`n====================================================================" -ForegroundColor Cyan
Write-Host "  KAANUTIL MASTERPIECE - GITHUB RELEASE OTOMASYONU" -ForegroundColor Cyan
Write-Host "====================================================================`n"

# 1. Bütünlük Testini Çalıştır
Write-Host "[1/3] Bütünlük testi calistiriliyor..." -ForegroundColor Yellow
# BUTUNLUK KAPISI OLU KODDU.
#
# Test-KaanIntegrity.ps1 sonucunu 'exit' ile DEGIL
# '[Environment]::ExitCode = $exitCode' ile bildiriyor (satir 723-724; betikte
# 'exit' anahtar sozcugu HIC yok). Bu deger AYRI SUREC olarak '-File' ile
# calistirildiginda cagirana TASINMAZ.
# OLCULDU:
#   betik: [Environment]::ExitCode = 3   -> cagiranda $LASTEXITCODE = 0
#   betik: exit 3                        -> cagiranda $LASTEXITCODE = 3
# Yani asagidaki '-ne 0' kosulu HER ZAMAN yanlisti: butunluk testi 100 hata
# bulsa bile surum uretimi devam ediyordu.
#
# Cozum: .github/workflows/build.yml:30-32'nin ZATEN kullandigi desen -
# betigi SUREC ICINDE cagir ve donen nesnenin alanini denetle.
# (Test-KaanIntegrity.ps1:740-741 Passed ve ExitCode alanlarini dondurur.)
$integrityScript = Join-Path $root "Test-KaanIntegrity.ps1"
$integrityResult = & $integrityScript
if ($null -eq $integrityResult -or -not $integrityResult.Passed) {
    $errCount = if ($integrityResult -and $integrityResult.Counts) { $integrityResult.Counts.Errors } else { "?" }
    Write-Error "Bütünlük testi basarisiz oldu ($errCount hata)! Sürüm olusturma iptal edildi."
    if ($integrityResult -and $integrityResult.Issues) {
        $integrityResult.Issues | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    }
    exit 1
}

# 2. Derleme
Write-Host "`n[2/3] Standalone paketler derleniyor..." -ForegroundColor Yellow
$compileScript = Join-Path $root "Compile.ps1"
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $compileScript
if ($LASTEXITCODE -ne 0) {
    Write-Error "Derleme basarisiz oldu!"
    exit 1
}

# 3. SHA-256 saglama listesini DOGRULA (URETME - Compile.ps1 zaten uretti)
#
# Onceki surum bu adimda listeyi BASTAN YAZIYORDU. Bu, Compile.ps1:207-217'nin
# birebir kopyasiydi ve iki yazicinin olmasi tek basina bir hata kaynagidir:
#   - Compile.ps1 damgayi [DateTime]::UtcNow + InvariantCulture ile uretiyor;
#     buradaki kopya 'Get-Date -Format "... UTC"' kullaniyordu ve Get-Date
#     YEREL saati doner (Turkiye'de liste 3 saat ileri damgalaniyordu).
#   - Compile.ps1 dosyayi acikca UTF8Encoding($false) ile yaziyor; buradaki
#     kopya WriteAllLines'a kodlama HIC vermiyordu.
# Tek yazici birakildi. Bu adim artik yalnizca DOGRULAR: liste eksikse veya
# paketle uyusmuyorsa surum uretimi DURUR - cunku run.ps1 indirdigi paketi bu
# listeye karsi dogrular ve tutmazsa kurulumu "GUVENLIK IHLALI" ile keser.
Write-Host "`n[3/3] SHA-256 saglama listesi dogrulaniyor..." -ForegroundColor Yellow
$outputDir = Join-Path $root "output"
$releaseChecksumFile = Join-Path $outputDir "release-checksums.txt"

if (-not (Test-Path -LiteralPath $releaseChecksumFile -PathType Leaf)) {
    Write-Error "release-checksums.txt uretilmemis: $releaseChecksumFile"
    exit 1
}

$checksumText = Get-Content -LiteralPath $releaseChecksumFile -Raw -Encoding UTF8
$filesToHash = @("KaanUtil.ps1", "winutil.ps1")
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
    Write-Error "release-checksums.txt paketle uyusmuyor ($mismatch kalem). Compile.ps1 yeniden calistirilmali; aksi halde her uzaktan kurulum GUVENLIK IHLALI ile durur."
    exit 1
}

Write-Host "`n[Release] release-checksums.txt paketle uyusuyor: $releaseChecksumFile" -ForegroundColor Cyan
Write-Host "KaanUtil yayinlanmaya hazir!`n" -ForegroundColor Green
