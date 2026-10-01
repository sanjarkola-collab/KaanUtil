#Requires -Version 5.1
<#
.SYNOPSIS
    KaanUtil Web One-Liner Launcher
.DESCRIPTION
    Launches Kaan Windows Toolbox & Security Suite directly via:
        irm https://raw.githubusercontent.com/<repo>/main/run.ps1 | iex

    Guvenlik sozlesmesi:
      - Indirilen paket CALISTIRILMADAN ONCE SHA-256 ile dogrulanir
        (output/release-checksums.txt). Uyusmazlik = kosulsuz iptal.
      - Paket her zaman -STA kipinde ayri bir Windows PowerShell surecinde baslatilir;
        WPF arayuzu MTA kipinde (PowerShell 7 varsayilani) yuklenemez.
.PARAMETER Ref
    Indirilecek dal veya etiket. Varsayilan: main. Surum sabitlemek icin
    bir etiket verin (ornek: -Ref v1.0.0).

    YUKSELTME NOTU: "irm ... | iex" bicimi bir betige parametre GECIREMEZ.
    Bu yuzden yukseltme oncesi deger KAANUTIL_REF ortam degiskenine yazilir ve
    yukseltilmis surec onu buradan okur. Aksi halde "-Ref v1.0.0" ile surum
    sabitleyen kullanici UAC'den sonra sessizce main dalini alirdi (olculdu).
.PARAMETER SkipIntegrityCheck
    SHA-256 dogrulamasini atlar. Yalnizca kendi catalliginizi (fork) test
    ederken kullanin; tedarik zinciri korumasini devre disi birakir.
    Bu bayrak yukseltilmis surece BILEREK aktarilmaz.
.NOTES
    Depo adresi tek yerden yonetilir: $KaanRepositorySlug.
    Catallayanlar icin: KAANUTIL_REPO ortam degiskeni bu degeri ezer.
#>
[CmdletBinding()]
param(
    [string]$Ref = $(if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_REF)) { $env:KAANUTIL_REF } else { "master" }),
    [switch]$SkipIntegrityCheck
)

# --- Tek dogruluk kaynagi: depo adresi -------------------------------------
# Yayin deposu. Guncellemeler ve butunluk listesi BURADAN alinir.
# KAANUTIL_REPO ortam degiskeni bu degeri ezer - catallayanlar (fork) icin:
#     $env:KAANUTIL_REPO = 'kullaniciadi/kaanutil'
# Yer tutucu birakilirsa uzaktan kurulum SESSIZCE 404 dondurmez, acikca durur
# (bkz. Test-KaanRepositoryConfigured). tests/Test-KaanReleaseIntegrity.Mock.ps1
# bu degerin doldurulmus oldugunu her kosuda dogrular.
$KaanRepositorySlug = if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_REPO)) { $env:KAANUTIL_REPO } else { "crysisdaye/kaanutil" }

# --- Ref dogrulamasi -------------------------------------------------------
# $Ref hem URL'ye hem de (yukseltme sirasinda) ALT SURECIN KOMUT SATIRINA
# giriyor. Dogrulanmadan gecerse tirnak/noktali virgul iceren bir deger
# yukseltilmis kabukta komut enjeksiyonuna donusur. Git ref dilbilgisi zaten
# bu karakterlere izin vermez; kapiyi burada koyariz.
if ($Ref -notmatch '^[A-Za-z0-9][A-Za-z0-9._/-]{0,100}$' -or $Ref -match '\.\.') {
    Write-Host "[KaanUtil] Gecersiz -Ref degeri: $Ref" -ForegroundColor Red
    Write-Host "           Yalnizca harf, rakam, nokta, alt cizgi, tire ve / kullanilabilir." -ForegroundColor Yellow
    exit 4
}
$KaanRawBase = "https://raw.githubusercontent.com/$KaanRepositorySlug/$Ref"

function Test-KaanRepositoryConfigured {
    if ($KaanRepositorySlug -notmatch '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$' -or $KaanRepositorySlug -eq "OWNER/REPO") {
        Write-Host "`n[KaanUtil] Depo adresi henuz ayarlanmadi." -ForegroundColor Yellow
        Write-Host "  run.ps1 icindeki `$KaanRepositorySlug degerini gercek GitHub deposuyla degistirin," -ForegroundColor Yellow
        Write-Host "  ya da calistirmadan once ortam degiskenini ayarlayin:" -ForegroundColor Yellow
        Write-Host "      `$env:KAANUTIL_REPO = 'kullaniciadi/kaanutil'`n" -ForegroundColor Cyan
        Write-Host "  (Yerel klondan calistiriyorsaniz depo adresi GEREKMEZ: Start-KaanUtil.ps1 kullanin.)`n" -ForegroundColor Gray
        return $false
    }
    return $true
}

# TLS 1.2 + 1.3; eski Windows 10 varsayilanlari GitHub'a baglanamaz.
try {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12 -bor 3072
} catch {
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12
}
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
[System.Globalization.CultureInfo]::DefaultThreadCurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture

# Yerel klon icinde miyiz? ($PSScriptRoot "irm | iex" ile bostur.)
$localCompiled = $null
if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
    # KLON ONCE YEREL DERLENIR. output\KaanUtil.ps1 git'e girmez (.gitignore); taze bir
    # klonda yoktur ve onceki surum bu yuzden paketi internetten indiriyordu - hem cevrimdisi
    # calismiyordu hem de kullanicinin elindeki kaynak yerine yayindaki surumu calistiriyordu.
    # Start-KaanUtil.ps1 gerekirse derler, derlenmis betik de yonetici yetkisini kendisi ister.
    $localLauncher = Join-Path $PSScriptRoot "Start-KaanUtil.ps1"
    if ((Test-Path -LiteralPath $localLauncher -PathType Leaf) -and
        (Test-Path -LiteralPath (Join-Path $PSScriptRoot "Compile.ps1") -PathType Leaf)) {
        Write-Host "[KaanUtil] Yerel kaynak agaci bulundu; Start-KaanUtil.ps1 ile baslatiliyor." -ForegroundColor Cyan
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $localLauncher
        exit $LASTEXITCODE
    }

    $candidate = Join-Path $PSScriptRoot "output\KaanUtil.ps1"
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { $localCompiled = $candidate }
}

# --- 1. Yonetici yetkisi ----------------------------------------------------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "`n[KaanUtil] Yonetici yetkisi gerekli. UAC penceresinde Evet secenegini onaylayin...`n" -ForegroundColor Yellow

    # Yerel klondan calisiyorsak yukseltmeyi de YEREL dosyayla yap; aksi halde
    # kullanicinin uzerinde calistigi surum sessizce internetteki surumle degisir.
    # YUKSELTME SONUCU DENETLENIR.
    #
    # Onceki surumde Start-Process ne -ErrorAction Stop aliyor ne de try/catch
    # icindeydi; ardindan KOSULSUZ 'exit 0' geliyordu. Yani kullanici UAC'yi
    # REDDETTIGINDE betik hicbir sey baslatmadan "basarili" (0) donuyordu.
    # start.ps1'de de ayni sinif hata vardi (orada kod 1223 dali hic
    # calismiyordu); ikisi birlikte "baslatici sessizce hicbir sey yapmiyor"
    # belirtisini uretiyordu.
    #
    # NOT: run.ps1 'irm ... | iex' ile TEK BASINA calisabilmelidir; depodaki
    # yardimcilari dot-source EDEMEZ. Bu yuzden UAC-iptal tespiti burada
    # bilerek tekrarlanir.
    # SECILEN REF YUKSELTMEDE KAYBOLUYORDU (olculdu):
    # Onceki bootstrap "irm .../run.ps1 | iex" idi. `iex` bir betige PARAMETRE
    # GECIREMEZ; yukseltilmis surecte $Ref varsayilanina ("main") donuyordu.
    # Yani "-Ref v1.0.0" ile surum sabitleyen kullanici, UAC'den sonra sessizce
    # main dalindaki PAKETI aliyordu - surum sabitlemenin tek amaci buydu.
    # Ayni sekilde -SkipIntegrityCheck de dusuyordu.
    #
    # Cozum: metni scriptblock'a cevirip PARAMETRELERLE cagirmak. $Ref yukarida
    # dogrulandigi icin tek tirnak icinde guvenle gomulebilir.
    $elevArgs = if ($localCompiled) {
        @("-NoProfile", "-ExecutionPolicy", "Bypass", "-STA", "-File", "`"$localCompiled`"")
    } else {
        if (-not (Test-KaanRepositoryConfigured)) { exit 4 }
        if ($SkipIntegrityCheck) {
            Write-Host "[BILGI] -SkipIntegrityCheck yukseltilmis surece AKTARILMAZ; paket yine dogrulanacak." -ForegroundColor Yellow
            Write-Host "        Bayragi kullanmak icin zaten yonetici olan bir kabuktan calistirin." -ForegroundColor Gray
        }
        $bootstrap = "`$env:KAANUTIL_REF = '$Ref'; " +
                     "[System.Net.ServicePointManager]::SecurityProtocol = 3072; " +
                     "irm -Uri '$KaanRawBase/run.ps1' -UseBasicParsing -TimeoutSec 60 | iex"
        @("-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", "`"& { $bootstrap }`"")
    }

    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList $elevArgs -ErrorAction Stop | Out-Null
        exit 0
    } catch {
        # Start-Process, Win32Exception'i InvalidOperationException'a sararak
        # NativeErrorCode'u KAYBEDER (olculdu). Once zincir yurunur, sonra
        # 1223'un yerellestirilmis metni ISLETIM SISTEMINDEN alinip aranir -
        # metin sabit kodlanmaz.
        $isUacCancel = $false
        $probe = $_.Exception
        $probeDepth = 0
        while ($probe -and $probeDepth -lt 6) {
            if ($probe -is [System.ComponentModel.Win32Exception] -and [int]$probe.NativeErrorCode -eq 1223) {
                $isUacCancel = $true
                break
            }
            $probe = $probe.InnerException
            $probeDepth++
        }
        if (-not $isUacCancel) {
            try {
                $cancelText = (New-Object System.ComponentModel.Win32Exception 1223).Message
                $thrownText = [string]$_.Exception.Message
                if (-not [string]::IsNullOrWhiteSpace($cancelText) -and $thrownText.Contains($cancelText)) {
                    $isUacCancel = $true
                }
            } catch {
                # Sistem metni alinamadi: UAC-iptal olarak SINIFLANDIRMA.
                # Yanlis pozitif, gercek bir arizayi "kullanici vazgecti" diye
                # gizlerdi; guvenli varsayilan asagidaki genel hata dalidir.
                Write-Verbose ("1223 metni okunamadi: " + $_.Exception.Message)
            }
        }

        if ($isUacCancel) {
            Write-Warning "Yonetici yetkisi verilmedi (UAC iptal edildi). KaanUtil baslatilmadi."
            exit 1223
        }
        Write-Error ("KaanUtil yukseltilemedi: " + $_.Exception.Message)
        exit 1
    }
}

# --- 2. Yerel derleme varsa onu calistir ------------------------------------
if ($localCompiled) {
    Write-Host "[KaanUtil] Yerel derleme baslatiliyor: $localCompiled" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $localCompiled
    exit $LASTEXITCODE
}

# --- 3. Uzaktan indir, DOGRULA, sonra calistir ------------------------------
if (-not (Test-KaanRepositoryConfigured)) { exit 4 }

$remoteUrl = "$KaanRawBase/output/KaanUtil.ps1"
$checksumUrl = "$KaanRawBase/output/release-checksums.txt"
Write-Host "`n[KaanUtil] Windows Toolbox & Security Suite indiriliyor...`n" -ForegroundColor Cyan

$workDir = Join-Path ([System.IO.Path]::GetTempPath()) ("KaanUtil_" + [Guid]::NewGuid().ToString("N"))
$payloadPath = Join-Path $workDir "KaanUtil.ps1"

try {
    # Tahmin edilemez, yeni olusturulmus dizin: baska bir surecin onceden
    # yerlestirdigi dosyayi calistirma (TOCTOU) riskini kaldirir.
    New-Item -ItemType Directory -Path $workDir -Force -ErrorAction Stop | Out-Null

    # Acik zaman asimlari: yanit vermeyen bir baglanti kurulumu sonsuza dek bekletmesin.
    Invoke-WebRequest -Uri $remoteUrl -OutFile $payloadPath -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop
    $actualHash = (Get-FileHash -LiteralPath $payloadPath -Algorithm SHA256).Hash.ToUpperInvariant()

    if ($SkipIntegrityCheck) {
        Write-Host "[UYARI] SHA-256 dogrulamasi atlandi (-SkipIntegrityCheck). Indirilen SHA-256: $actualHash" -ForegroundColor Yellow
    } else {
        $expectedHash = $null
        try {
            $checksumResponse = Invoke-WebRequest -Uri $checksumUrl -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
            $checksumText = if ($checksumResponse.Content -is [byte[]]) {
                [System.Text.Encoding]::UTF8.GetString($checksumResponse.Content)
            } else {
                [string]$checksumResponse.Content
            }
            foreach ($line in ($checksumText -split "`r?`n")) {
                if ($line -match '^\s*([0-9A-Fa-f]{64})\s+\*?KaanUtil\.ps1\s*$') {
                    $expectedHash = $Matches[1].ToUpperInvariant()
                    break
                }
            }
        } catch {
            Write-Host "[UYARI] Dogrulama listesi indirilemedi: $($_.Exception.Message)" -ForegroundColor Yellow
            # Private depoda raw.githubusercontent.com anonim okumayi 404 ile
            # reddeder. Bu, "paket bozuk" gibi okunuyordu; sebep acikca yazilir.
            #
            # HTTP durum kodu istisna ZINCIRINDE aranir: Windows PowerShell 5.1
            # System.Net.WebException (Response = HttpWebResponse), PowerShell 7
            # HttpResponseException (Response = HttpResponseMessage) firlatir ve kod
            # bir sarmalayicinin icinde gelebilir. Ikisinde de Response.StatusCode vardir.
            $httpStatus = 0
            $probe = $_.Exception
            $probeDepth = 0
            while ($probe -and $probeDepth -lt 6) {
                if ($null -ne $probe.PSObject.Properties['Response'] -and $null -ne $probe.Response) {
                    try { $httpStatus = [int]$probe.Response.StatusCode } catch { $httpStatus = 0 }
                    break
                }
                $probe = $probe.InnerException
                $probeDepth++
            }
            if ($httpStatus -eq 404) {
                Write-Host "        404: depo private olabilir. Private depoda uzaktan kurulum CALISMAZ;" -ForegroundColor Yellow
                Write-Host "        'git clone' ile yerel kopya alip .\Start-KaanUtil.ps1 kullanin." -ForegroundColor Cyan
            }
        }

        if (-not $expectedHash) {
            # FAIL-CLOSED. Onceki surum burada "Dogrulamadan devam edilsin mi?"
            # diye soruyordu ve 'e' cevabi DOGRULANMAMIS kodu YONETICI olarak
            # calistiriyordu. Dosyanin basindaki sozlesme ("Uyusmazlik =
            # kosulsuz iptal") bu dalda tutulmuyordu; ustelik depo private
            # oldugu icin dal HER KOSUDA tetikleniyor, yani tek satirlik
            # kurulumun normal akisi "onay penceresini gecistir" haline
            # geliyordu. Interaktif bir soru, tedarik zinciri korumasi degildir.
            #
            # Kacis yolu kaldirilmadi, ACIK HALE getirildi: dogrulamayi atlamak
            # isteyen kullanici bunu -SkipIntegrityCheck ile ONCEDEN beyan eder.
            Write-Host "`n[GUVENLIK] '$Ref' icin beklenen SHA-256 degeri alinamadi - PAKET CALISTIRILMADI." -ForegroundColor Red
            Write-Host "           Indirilen dosyanin SHA-256 degeri: $actualHash" -ForegroundColor Yellow
            Write-Host "           Dogrulama listesi olmadan kod calistirilmaz." -ForegroundColor Yellow
            Write-Host "           Depo private ise uzaktan kurulum desteklenmez: 'git clone' + .\Start-KaanUtil.ps1 kullanin." -ForegroundColor Cyan
            Write-Host "           Riski bilerek almak istiyorsaniz -SkipIntegrityCheck parametresini ACIKCA verin.`n" -ForegroundColor Gray
            exit 2
        } elseif ($actualHash -ne $expectedHash) {
            Write-Host "`n[GUVENLIK IHLALI] Indirilen paket dogrulanamadi - CALISTIRILMADI." -ForegroundColor Red
            Write-Host "  Beklenen SHA-256 : $expectedHash" -ForegroundColor Red
            Write-Host "  Bulunan  SHA-256 : $actualHash" -ForegroundColor Red
            Write-Host "  Paket bozulmus veya degistirilmis olabilir. Yayinci ile dogrulayin.`n" -ForegroundColor Red
            exit 3
        } else {
            Write-Host "[KaanUtil] Paket butunlugu dogrulandi (SHA-256: $($actualHash.Substring(0,16))...)" -ForegroundColor Green
        }
    }

    # Arayuz WPF'tir: STA zorunludur. PowerShell 7 varsayilani MTA oldugundan
    # paket her zaman ayri bir Windows PowerShell surecinde -STA ile baslatilir.
    Write-Host "[KaanUtil] Baslatiliyor...`n" -ForegroundColor Cyan
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File $payloadPath
    $exitCode = $LASTEXITCODE
} catch {
    Write-Host "[HATA] KaanUtil calistirilamadi: $($_.Exception.Message)" -ForegroundColor Red
    $exitCode = 1
} finally {
    if (Test-Path -LiteralPath $workDir) {
        Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

exit $exitCode
