#Requires -Version 5.1
<#
.SYNOPSIS
    KaanUtil Web One-Liner Launcher
.DESCRIPTION
    Launches Kaan Windows Toolbox & Security Suite directly via:
        irm https://raw.githubusercontent.com/<repo>/master/run.ps1 | iex

    Paket GitHub SURUM varliklarindan indirilir (KaanUtil.ps1 + release-checksums.txt;
    bkz. .github/workflows/ci-release.yml). output\KaanUtil.ps1 git'e girmez
    (.gitignore), bu yuzden raw.githubusercontent.com uzerinde BULUNMAZ; yalniz
    'v*' etiketiyle tetiklenen yayin zinciri onu surum varligi olarak yukler.

    Guvenlik sozlesmesi:
      - Indirilen paket CALISTIRILMADAN ONCE SHA-256 ile dogrulanir
        (surumle birlikte yayinlanan release-checksums.txt). Uyusmazlik = kosulsuz iptal.
      - Paket her zaman -STA kipinde ayri bir Windows PowerShell surecinde baslatilir;
        WPF arayuzu MTA kipinde (PowerShell 7 varsayilani) yuklenemez.
      - "irm | iex" ile calisirken kullanicinin kabugunu KAPATMAZ: cikis kodu
        $LASTEXITCODE'a yazilir, 'exit' yalniz betik dosyasi olarak (-File) calisirken kullanilir.
.PARAMETER Ref
    Indirilecek surum etiketi. Varsayilan: latest (en son yayinlanan surum).
    Surum sabitlemek icin bir etiket verin (ornek: -Ref v1.0.0). Dal adi
    (master/main) 'latest' sayilir: dallarin surum varligi yoktur.

    YUKSELTME NOTU: "irm ... | iex" bicimi bir betige parametre GECIREMEZ.
    Bu yuzden yukseltme oncesi deger KAANUTIL_REF ortam degiskenine yazilir ve
    yukseltilmis surec onu buradan okur. Aksi halde "-Ref v1.0.0" ile surum
    sabitleyen kullanici UAC'den sonra sessizce en son surumu alirdi (olculdu).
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
    [string]$Ref = $(if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_REF)) { $env:KAANUTIL_REF } else { "latest" }),
    [switch]$SkipIntegrityCheck,
    [string]$Preset = $(if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_PRESET)) { $env:KAANUTIL_PRESET } else { "" }),
    [switch]$DryRun,
    [switch]$ApplyAll,
    [string]$Config = $(if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_CONFIG)) { $env:KAANUTIL_CONFIG } else { "" }),
    [string[]]$OnlyApps = @(),
    [switch]$Undo,
    [switch]$Offline,
    [switch]$Terminal,
    [switch]$Unattended
)

# --- Tek dogruluk kaynagi: depo adresi -------------------------------------
# Yayin deposu. Guncellemeler ve butunluk listesi BURADAN alinir.
# KAANUTIL_REPO ortam degiskeni bu degeri ezer - catallayanlar (fork) icin:
#     $env:KAANUTIL_REPO = 'kullaniciadi/kaanutil'
# Yer tutucu birakilirsa uzaktan kurulum SESSIZCE 404 dondurmez, acikca durur
# (bkz. Test-KaanRepositoryConfigured). Test-KaanIntegrity.ps1 bu degerin
# gecerli bir sahip/depo oldugunu her kosuda dogrular.
$KaanRepositorySlug = if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_REPO)) { $env:KAANUTIL_REPO } else { "sanjarkola-collab/KaanUtil" }

function Test-KaanRepositoryConfigured {
    if ($KaanRepositorySlug -cnotmatch '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$' -or $KaanRepositorySlug -eq "OWNER/REPO") {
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
$kaanPrevCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
$kaanPrevDefaultCulture = [System.Globalization.CultureInfo]::DefaultThreadCurrentCulture
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
[System.Globalization.CultureInfo]::DefaultThreadCurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture

# Tum is bu fonksiyonda yapilir. "irm | iex" betigi cagiranin kabugunda calistirir; en ust
# duzeydeki bir 'exit' o kabugu KAPATIRDI. Cikis kodu $script:KaanBootstrapExit'e yazilip
# 'return' edilir; 'exit' yalniz en alttaki dosya-kipi dalinda cagrilir.
function Invoke-KaanBootstrap {
    [CmdletBinding()]
    param(
        [string]$Ref,
        [switch]$SkipIntegrityCheck,
        [string]$Preset = "",
        [switch]$DryRun,
        [switch]$ApplyAll,
        [string]$Config = "",
        [string[]]$OnlyApps = @(),
        [switch]$Undo,
        [switch]$Offline,
        [switch]$Terminal,
        [switch]$Unattended
    )

    $script:KaanBootstrapExit = 0

    # UAC yukseltme sonrasi Base64 JSON zarfi varsa eksik parametreleri guvenle doldur.
    if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_ARGS_B64)) {
        $rawArgsB64 = $env:KAANUTIL_ARGS_B64
        Remove-Item -LiteralPath Env:\KAANUTIL_ARGS_B64 -ErrorAction SilentlyContinue
        if ($rawArgsB64 -cnotmatch '^[A-Za-z0-9+/=]{1,8192}$') {
            Write-Host "[KaanUtil] Gecersiz KAANUTIL_ARGS_B64 degeri." -ForegroundColor Red
            $script:KaanBootstrapExit = 4
            return
        }
        try {
            $decodedArgsJson = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($rawArgsB64))
            $decodedArgs = ConvertFrom-Json -InputObject $decodedArgsJson -ErrorAction Stop
            if ($null -ne $decodedArgs) {
                if ([string]::IsNullOrWhiteSpace($Preset) -and $decodedArgs.PSObject.Properties['Preset'] -and -not [string]::IsNullOrWhiteSpace([string]$decodedArgs.Preset)) { $Preset = [string]$decodedArgs.Preset }
                if ([string]::IsNullOrWhiteSpace($Config) -and $decodedArgs.PSObject.Properties['Config'] -and -not [string]::IsNullOrWhiteSpace([string]$decodedArgs.Config)) { $Config = [string]$decodedArgs.Config }
                if ((@($OnlyApps | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -eq 0) -and $decodedArgs.PSObject.Properties['OnlyApps'] -and $decodedArgs.OnlyApps) {
                    $OnlyApps = @($decodedArgs.OnlyApps | ForEach-Object { [string]$_ })
                }
                if (-not $DryRun -and $decodedArgs.PSObject.Properties['DryRun'] -and [bool]$decodedArgs.DryRun) { $DryRun = $true }
                if (-not $ApplyAll -and $decodedArgs.PSObject.Properties['ApplyAll'] -and [bool]$decodedArgs.ApplyAll) { $ApplyAll = $true }
                if (-not $Undo -and $decodedArgs.PSObject.Properties['Undo'] -and [bool]$decodedArgs.Undo) { $Undo = $true }
                if (-not $Offline -and $decodedArgs.PSObject.Properties['Offline'] -and [bool]$decodedArgs.Offline) { $Offline = $true }
                if (-not $Terminal -and $decodedArgs.PSObject.Properties['Terminal'] -and [bool]$decodedArgs.Terminal) { $Terminal = $true }
                if (-not $Unattended -and $decodedArgs.PSObject.Properties['Unattended'] -and [bool]$decodedArgs.Unattended) { $Unattended = $true }
            }
        } catch {
            Write-Host "[KaanUtil] KAANUTIL_ARGS_B64 cozulemedi: $($_.Exception.Message)" -ForegroundColor Red
            $script:KaanBootstrapExit = 4
            return
        }
    }

    # --- Ref dogrulamasi -------------------------------------------------------
    # $Ref hem URL'ye hem de (yukseltme sirasinda) ALT SURECIN KOMUT SATIRINA
    # giriyor. Dogrulanmadan gecerse tirnak/noktali virgul iceren bir deger
    # yukseltilmis kabukta komut enjeksiyonuna donusur. Git ref dilbilgisi zaten
    # bu karakterlere izin vermez; kapiyi burada koyariz.
    if ($Ref -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._/-]{0,100}$' -or $Ref -match '\.\.') {
        Write-Host "[KaanUtil] Gecersiz -Ref degeri: $Ref" -ForegroundColor Red
        Write-Host "           Yalnizca harf, rakam, nokta, alt cizgi, tire ve / kullanilabilir." -ForegroundColor Yellow
        $script:KaanBootstrapExit = 4
        return
    }
    # Eski varsayilan dal adlari: dallarin surum varligi yoktur, en son surum alinir.
    if ($Ref -ceq 'master' -or $Ref -ceq 'main') { $Ref = 'latest' }

    # --- Calistirma parametreleri dogrulamasi (whitelist / regex) --------------
    if (-not [string]::IsNullOrWhiteSpace($Preset)) {
        $Preset = $Preset.Trim()
        if ($Preset -cnotmatch '^[A-Za-z0-9][A-Za-z0-9 _.-]{0,63}$') {
            Write-Host "[KaanUtil] Gecersiz -Preset degeri: $Preset" -ForegroundColor Red
            $script:KaanBootstrapExit = 4
            return
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($Config)) {
        $Config = $Config.Trim()
        $isHttpsConfig = ($Config -cmatch '^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/[A-Za-z0-9._~:/?#\[\]@!$&()*+,;=%-]+)?$')
        if (-not $isHttpsConfig) {
            if ([regex]::IsMatch($Config, '[\x00\r\n"''`$;|&<>]', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant) -or
                $Config -cmatch '^[A-Za-z][A-Za-z0-9+.-]*://') {
                Write-Host "[KaanUtil] Gecersiz -Config degeri: $Config" -ForegroundColor Red
                $script:KaanBootstrapExit = 4
                return
            }
            if (-not $Config.StartsWith('~', [StringComparison]::Ordinal) -and -not [System.IO.Path]::IsPathRooted($Config)) {
                try {
                    $Config = [System.IO.Path]::GetFullPath((Join-Path (Get-Location).Path $Config))
                } catch {
                    Write-Host "[KaanUtil] Gecersiz -Config yolu: $Config" -ForegroundColor Red
                    $script:KaanBootstrapExit = 4
                    return
                }
            }
        }
    }

    $validatedApps = New-Object System.Collections.Generic.List[string]
    foreach ($rawAppEntry in @($OnlyApps)) {
        foreach ($token in ([string]$rawAppEntry -split ',')) {
            $trimmedToken = $token.Trim()
            if ([string]::IsNullOrWhiteSpace($trimmedToken)) { continue }
            if ($trimmedToken -cnotmatch '^[A-Za-z0-9][A-Za-z0-9._+-]{0,127}$') {
                Write-Host "[KaanUtil] Gecersiz -OnlyApps ogesi: $trimmedToken" -ForegroundColor Red
                $script:KaanBootstrapExit = 4
                return
            }
            if (-not $validatedApps.Contains($trimmedToken)) {
                $validatedApps.Add($trimmedToken)
            }
        }
    }

    $forwardArgs = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($Preset)) {
        $forwardArgs.Add('-Preset'); $forwardArgs.Add($Preset)
    }
    if (-not [string]::IsNullOrWhiteSpace($Config)) {
        $forwardArgs.Add('-Config'); $forwardArgs.Add($Config)
    }
    if ($validatedApps.Count -gt 0) {
        $forwardArgs.Add('-OnlyApps'); $forwardArgs.Add(($validatedApps -join ','))
    }
    if ($DryRun)     { $forwardArgs.Add('-DryRun') }
    if ($ApplyAll)   { $forwardArgs.Add('-ApplyAll') }
    if ($Undo)       { $forwardArgs.Add('-Undo') }
    if ($Offline)    { $forwardArgs.Add('-Offline') }
    if ($Terminal)   { $forwardArgs.Add('-Terminal') }
    if ($Unattended) { $forwardArgs.Add('-Unattended') }

    $hasForwardPayload = ($forwardArgs.Count -gt 0)
    $argsEnvelopeB64 = ''
    if ($hasForwardPayload) {
        $envelopeObj = [ordered]@{
            Preset     = $Preset
            Config     = $Config
            OnlyApps   = @($validatedApps)
            DryRun     = [bool]$DryRun
            ApplyAll   = [bool]$ApplyAll
            Undo       = [bool]$Undo
            Offline    = [bool]$Offline
            Terminal   = [bool]$Terminal
            Unattended = [bool]$Unattended
        }
        $envelopeJson = $envelopeObj | ConvertTo-Json -Depth 4 -Compress
        $argsEnvelopeB64 = [System.Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($envelopeJson))
    }

    # run.ps1'in kendisi git'te izlenir (raw.githubusercontent.com'dan gelir); paket ise
    # SURUM varligidir. 'latest' bir git ref'i degildir: yukseltmede betik varsayilan daldan alinir.
    $scriptRef = if ($Ref -eq 'latest') { 'master' } else { $Ref }
    $KaanRawBase = "https://raw.githubusercontent.com/$KaanRepositorySlug/$scriptRef"
    $KaanReleaseBase = if ($Ref -eq 'latest') {
        "https://github.com/$KaanRepositorySlug/releases/latest/download"
    } else {
        "https://github.com/$KaanRepositorySlug/releases/download/" + [System.Uri]::EscapeDataString($Ref)
    }

    # Private depoda GitHub'in anonim adresleri 404 doner. tools\distribution\worker.js erisim
    # anahtarini kendinde tutup ayni dosyalari sunar ve bu degiskeni sundugu run.ps1'in basina
    # kendisi yazar ("irm https://<worker> | iex"). Adres yukseltmede alt surecin komut satirina
    # tek tirnak icinde girer: yalniz https (test icin yerel http) ve tirnaksiz bir yol kabul edilir.
    if (-not [string]::IsNullOrWhiteSpace($env:KAANUTIL_DIST_BASE)) {
        $distributionBase = $env:KAANUTIL_DIST_BASE.TrimEnd('/')
        if ($distributionBase -cmatch '^(https://[A-Za-z0-9.-]+(:[0-9]{1,5})?|http://(localhost|127\.0\.0\.1)(:[0-9]{1,5})?)(/[A-Za-z0-9._~-]+)*$') {
            $distributionRoot = if ($Ref -eq 'latest') { $distributionBase } else { "$distributionBase/tag/" + [System.Uri]::EscapeDataString($Ref) }
            $KaanRawBase = $distributionRoot
            $KaanReleaseBase = $distributionRoot
        } else {
            Write-Host "[KaanUtil] KAANUTIL_DIST_BASE gecersiz, yok sayildi: $($env:KAANUTIL_DIST_BASE)" -ForegroundColor Yellow
        }
    }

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
            $localFwd = $forwardArgs.ToArray()
            $psExePath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            & $psExePath -NoProfile -ExecutionPolicy Bypass -STA -File $localLauncher @localFwd
            $script:KaanBootstrapExit = [int]$LASTEXITCODE
            return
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
        # GECIREMEZ; yukseltilmis surecte $Ref varsayilanina donuyordu.
        # Yani "-Ref v1.0.0" ile surum sabitleyen kullanici, UAC'den sonra sessizce
        # en son surumun PAKETINI aliyordu - surum sabitlemenin tek amaci buydu.
        # Ayni sekilde -SkipIntegrityCheck de dusuyordu.
        #
            # Cozum: metni scriptblock'a cevirip PARAMETRELERLE cagirmak. $Ref ve
            # $KaanRepositorySlug yukarida dogrulandigi icin tek tirnak icinde guvenle gomulebilir.
            $elevArgs = if ($localCompiled) {
                $escapeWin32Arg = {
                    param([string]$ArgText)
                    if ([string]::IsNullOrEmpty($ArgText)) { return '""' }
                    if ($ArgText -notmatch '[\s"]') { return $ArgText }
                    $escaped = [regex]::Replace($ArgText, '(\\*)"', '$1$1\"')
                    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
                    return '"' + $escaped + '"'
                }
                $localElev = @("-NoProfile", "-ExecutionPolicy", "Bypass", "-STA", "-File", (& $escapeWin32Arg $localCompiled))
                foreach ($fa in $forwardArgs) {
                    $localElev += (& $escapeWin32Arg ([string]$fa))
                }
                $localElev
            } else {
                if (-not (Test-KaanRepositoryConfigured)) { $script:KaanBootstrapExit = 4; return }
                if ($SkipIntegrityCheck) {
                    Write-Host "[BILGI] -SkipIntegrityCheck yukseltilmis surece AKTARILMAZ; paket yine dogrulanacak." -ForegroundColor Yellow
                    Write-Host "        Bayragi kullanmak icin zaten yonetici olan bir kabuktan calistirin." -ForegroundColor Gray
                }
                $argsPrefix = if ($argsEnvelopeB64) { "`$env:KAANUTIL_ARGS_B64 = '$argsEnvelopeB64'; " } else { "" }
                $bootstrap = $argsPrefix +
                             "`$env:KAANUTIL_REF = '$Ref'; " +
                             "`$env:KAANUTIL_REPO = '$KaanRepositorySlug'; " +
                             "try { [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12 -bor 3072 } catch { [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12 }; " +
                             "& ([scriptblock]::Create((irm -Uri '$KaanRawBase/run.ps1' -UseBasicParsing -TimeoutSec 60)))"
                @("-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", "`"& { $bootstrap }`"")
            }

        try {
            $psExePath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            Start-Process -FilePath $psExePath -Verb RunAs -ArgumentList $elevArgs -ErrorAction Stop | Out-Null
            $script:KaanBootstrapExit = 0
            return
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
                $script:KaanBootstrapExit = 1223
                return
            }
            Write-Host ("KaanUtil yukseltilemedi: " + $_.Exception.Message) -ForegroundColor Red
            $script:KaanBootstrapExit = 1
            return
        }
    }

    # --- 2. Yerel derleme varsa onu calistir ------------------------------------
    if ($localCompiled) {
        Write-Host "[KaanUtil] Yerel derleme baslatiliyor: $localCompiled" -ForegroundColor Cyan
        $localFwd = $forwardArgs.ToArray()
        $psExePath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        & $psExePath -NoProfile -ExecutionPolicy Bypass -STA -File $localCompiled @localFwd
        $script:KaanBootstrapExit = [int]$LASTEXITCODE
        return
    }

    # --- 3. Uzaktan indir, DOGRULA, sonra calistir ------------------------------
    if (-not (Test-KaanRepositoryConfigured)) { $script:KaanBootstrapExit = 4; return }

    $remoteUrl = "$KaanReleaseBase/KaanUtil.ps1"
    $checksumUrl = "$KaanReleaseBase/release-checksums.txt"
    Write-Host "`n[KaanUtil] Windows Toolbox & Security Suite indiriliyor ($Ref)...`n" -ForegroundColor Cyan

    $workDir = Join-Path ([System.IO.Path]::GetTempPath()) ("KaanUtil_" + [Guid]::NewGuid().ToString("N"))
    $payloadPath = Join-Path $workDir "KaanUtil.ps1"
    $exitCode = 0

    try {
        # Tahmin edilemez, yeni olusturulmus dizin: baska bir surecin onceden
        # yerlestirdigi dosyayi calistirma (TOCTOU) riskini kaldirir.
        New-Item -ItemType Directory -Path $workDir -Force -ErrorAction Stop | Out-Null

        # Acik zaman asimlari: yanit vermeyen bir baglanti kurulumu sonsuza dek bekletmesin.
        try {
            Invoke-WebRequest -Uri $remoteUrl -OutFile $payloadPath -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop
        } catch {
            Write-Host "[HATA] Paket indirilemedi: $remoteUrl" -ForegroundColor Red
            Write-Host "       Bu etiket icin yayinlanmis bir surum (KaanUtil.ps1 varligi) olmayabilir ya da depo private olabilir." -ForegroundColor Yellow
            throw
        }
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
                # Private depoda anonim indirme 404 ile reddedilir. Bu, "paket bozuk"
                # gibi okunuyordu; sebep acikca yazilir.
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
                    Write-Host "        404: surumde release-checksums.txt yok ya da depo private. Private depoda uzaktan kurulum CALISMAZ;" -ForegroundColor Yellow
                    Write-Host "        'git clone' ile yerel kopya alip .\Start-KaanUtil.ps1 kullanin" -ForegroundColor Cyan
                    Write-Host "        ya da dagitim Worker'ini kurun (tools\distribution\Deploy-Worker.ps1): irm https://<worker> | iex" -ForegroundColor Cyan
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
                $script:KaanBootstrapExit = 2
                return
            } elseif ($actualHash -ne $expectedHash) {
                Write-Host "`n[GUVENLIK IHLALI] Indirilen paket dogrulanamadi - CALISTIRILMADI." -ForegroundColor Red
                Write-Host "  Beklenen SHA-256 : $expectedHash" -ForegroundColor Red
                Write-Host "  Bulunan  SHA-256 : $actualHash" -ForegroundColor Red
                Write-Host "  Paket bozulmus veya degistirilmis olabilir. Yayinci ile dogrulayin.`n" -ForegroundColor Red
                $script:KaanBootstrapExit = 3
                return
            } else {
                Write-Host "[KaanUtil] Paket butunlugu dogrulandi (SHA-256: $($actualHash.Substring(0,16))...)" -ForegroundColor Green
            }
        }

        # Arayuz WPF'tir: STA zorunludur. PowerShell 7 varsayilani MTA oldugundan
        # paket her zaman ayri bir Windows PowerShell surecinde -STA ile baslatilir.
        Write-Host "[KaanUtil] Baslatiliyor...`n" -ForegroundColor Cyan
        $payloadFwd = $forwardArgs.ToArray()
        $psExePath = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        & $psExePath -NoProfile -ExecutionPolicy Bypass -STA -File $payloadPath @payloadFwd
        $exitCode = [int]$LASTEXITCODE
    } catch {
        Write-Host "[HATA] KaanUtil calistirilamadi: $($_.Exception.Message)" -ForegroundColor Red
        $exitCode = 1
    } finally {
        if (Test-Path -LiteralPath $workDir) {
            Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $script:KaanBootstrapExit = $exitCode
}

$script:KaanBootstrapExit = 0
$kaanInvokeParams = @{
    Ref                = $Ref
    SkipIntegrityCheck = [bool]$SkipIntegrityCheck
    Preset             = $Preset
    DryRun             = [bool]$DryRun
    ApplyAll           = [bool]$ApplyAll
    Config             = $Config
    OnlyApps           = @($OnlyApps)
    Undo               = [bool]$Undo
    Offline            = [bool]$Offline
    Terminal           = [bool]$Terminal
    Unattended         = [bool]$Unattended
}
try {
    Invoke-KaanBootstrap @kaanInvokeParams
    $kaanFinalExit = [int]$script:KaanBootstrapExit
} finally {
    try { [System.Threading.Thread]::CurrentThread.CurrentCulture = $kaanPrevCulture } catch { $null = $_ }
    try { [System.Globalization.CultureInfo]::DefaultThreadCurrentCulture = $kaanPrevDefaultCulture } catch { $null = $_ }
}
Remove-Variable -Name KaanBootstrapExit -Scope Script -ErrorAction SilentlyContinue
Remove-Variable -Name kaanInvokeParams, kaanPrevCulture, kaanPrevDefaultCulture -ErrorAction SilentlyContinue

# Betik dosyasi olarak (-File / & .\run.ps1) calisiyorsa cikis kodu surec kodudur. "irm | iex"
# cagirananin kabugunda calisir: orada 'exit' kabugu kapatirdi, kod yalniz $LASTEXITCODE'a yazilir.
if ($MyInvocation.MyCommand.CommandType -eq 'ExternalScript') {
    exit $kaanFinalExit
}
$global:LASTEXITCODE = $kaanFinalExit
Remove-Item -LiteralPath Function:\Invoke-KaanBootstrap, Function:\Test-KaanRepositoryConfigured -ErrorAction SilentlyContinue
