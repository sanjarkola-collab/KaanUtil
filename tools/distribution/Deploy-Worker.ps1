<#
.SYNOPSIS
    KaanUtil dagitim Worker'ini Cloudflare'a kurar: private depo, tek satirlik "irm | iex" kurulum.

.DESCRIPTION
    tools\distribution\worker.js, private GitHub deposundaki SON SURUMUN derlenmis paketini
    (KaanUtil.ps1 + release-checksums.txt) ve run.ps1'i sunar. GitHub erisim anahtari yalniz
    Cloudflare'da gizli degisken (secret) olarak durur; depoya, bu betige ya da bir yanita girmez.
    Son kullanici komutu:

        irm https://kaanutil.<hesap>.workers.dev | iex

    run.ps1 paketi indirir, SHA-256'sini surumun listesiyle dogrular ve gerekirse yonetici olarak
    kendini yeniden baslatir (derlenmis betik "iex" ile verildiginde bunu yapamaz).

    ON KOSUL - YAYINLANMIS BIR SURUM
    Worker paketi GitHub Releases'ten alir; output\KaanUtil.ps1 git'e girmez. Surum, master
    uzerindeki bir "v*" etiketi gonderilince .github\workflows\ci-release.yml ile olusur:
        git tag v26.10.13
        git push origin v26.10.13

    1) GITHUB FINE-GRAINED TOKEN (yalniz okuma, yalniz bu depo)
       a. github.com > sag ust profil > Settings > Developer settings > Personal access tokens >
          Fine-grained tokens > Generate new token
       b. Token name: kaanutil-worker | Expiration: 90 gun (suresi dolunca yenileyip yeniden
          -SetToken calistirin) | Resource owner: sanjarkola-collab
       c. Repository access: "Only select repositories" > kaanutil
       d. Permissions > Repository permissions > Contents: Read-only
          (Metadata: Read-only kendiliginden eklenir). BASKA HICBIR IZIN VERMEYIN.
       e. Generate token; deger yalniz bir kez gosterilir. Hicbir dosyaya kaydetmeyin.

    2) CLOUDFLARE
       a. Ucretsiz hesap yeterli (dash.cloudflare.com). Node.js gerekir:
          winget install OpenJS.NodeJS.LTS
       b. Bu betik: .\Deploy-Worker.ps1 -SetToken
          Ilk calistirmada tarayicida Cloudflare girisi acilir (wrangler login). Worker kurulur,
          sonra wrangler token'i GIZLI bir istemle sorar: 1. adimdaki degeri yapistirin.
          Token bu betikten gecmez; dogrudan wrangler'a ve Cloudflare'a gider.
       c. Elle yapmak isterseniz (bu klasorde):
          npx wrangler@4 deploy
          npx wrangler@4 secret put GITHUB_TOKEN

    3) ISTEGE BAGLI ERISIM ANAHTARI
       Derlenmis paket KaanUtil'in kaynak kodunun tamamini icerir: adresi bilen herkes indirebilir.
       Bunu kisitlamak icin -NewAccessKey rastgele bir anahtar uretip ACCESS_KEY olarak kaydeder;
       adres o zaman https://kaanutil.<hesap>.workers.dev/k/<anahtar> olur ve anahtarsiz istekler
       404 alir. Anahtari degistirmek icin -NewAccessKey'i yeniden calistirin.
       Sinir: anahtar adresin parcasidir; kullanicinin PowerShell gecmisinde ve yukseltilmis
       surecin komut satirinda gorunur. Parola degil, "adresi bilen indirir" duzeyinde bir kapidir.

    GUVENLIK NOTLARI
       - Token yalniz api.github.com'a gider; GitHub'in imzali indirme adresine ve hicbir yanita
         gitmez. Hata yanitlari sabit metindir, GitHub'in yaniti istemciye aktarilmaz.
       - npx her calistirmada wrangler'in bu ana surumunun en yenisini indirir. Tedarik zinciri
         riskini daraltmak icin ilk basarili kurulumdan sonra tam surumu sabitleyin, ornegin
         -WranglerVersion 4.20.0 (npx wrangler@4 --version ile ogrenin).
       - Token'in suresi doldugunda Worker 502 doner (gunlukte "GitHub 401"); yenisini olusturup
         -SkipDeploy -SetToken calistirin.

    4) TEST
       irm https://kaanutil.<hesap>.workers.dev/health                 -> ok
       irm https://kaanutil.<hesap>.workers.dev/release-checksums.txt  -> SHA-256 listesi
       (Invoke-WebRequest https://kaanutil.<hesap>.workers.dev/KaanUtil.ps1 -UseBasicParsing).Headers['X-KaanUtil-SHA256']
       Normal (yonetici olmayan) bir PowerShell penceresinde:
       irm https://kaanutil.<hesap>.workers.dev | iex                  -> UAC, sonra KaanUtil
       Sorun olursa: npx wrangler@4 tail   (Worker gunlugu; token yazilmaz)

.PARAMETER WorkerName
    Worker adi; adres https://<WorkerName>.<hesap>.workers.dev olur.

.PARAMETER SetToken
    Kurulumdan sonra GITHUB_TOKEN'i wrangler'in gizli istemiyle kaydeder.

.PARAMETER NewAccessKey
    Rastgele bir erisim anahtari uretip ACCESS_KEY olarak kaydeder ve anahtarli adresi yazar.

.PARAMETER SkipDeploy
    Kodu yeniden kurmadan yalniz gizli degiskenleri gunceller.

.PARAMETER WranglerVersion
    npx ile calistirilacak wrangler ana surumu.

.EXAMPLE
    .\Deploy-Worker.ps1 -SetToken
    Worker'i kurar ve GitHub token'ini sorar.

.EXAMPLE
    .\Deploy-Worker.ps1 -SkipDeploy -NewAccessKey
    Yalniz yeni bir erisim anahtari uretir.
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [ValidatePattern('^[a-z0-9][a-z0-9-]{0,62}$')]
    [string]$WorkerName = 'kaanutil',
    [switch]$SetToken,
    [switch]$NewAccessKey,
    [switch]$SkipDeploy,
    [ValidatePattern('^[0-9]+(\.[0-9]+){0,2}$')]
    [string]$WranglerVersion = '4'
)

$ErrorActionPreference = 'Stop'

function Invoke-KaanWrangler {
    <#
    .SYNOPSIS
        npx wrangler'i bu klasorde calistirir; -InputText verilirse standart girdiye yazar.
    #>
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [string]$InputText,
        [switch]$Capture
    )
    $command = @('--yes', "wrangler@$WranglerVersion") + $Arguments
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        if ($PSBoundParameters.ContainsKey('InputText')) {
            $output = $InputText | & $script:npx @command 2>&1
        } else {
            $output = & $script:npx @command 2>&1
        }
        $exitCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    $text = @($output | ForEach-Object { [string]$_ })
    if (-not $Capture) { $text | ForEach-Object { Write-Host "  $_" } }
    if ($exitCode -ne 0) { throw "wrangler $($Arguments[0]) basarisiz oldu (cikis kodu $exitCode)." }
    return $text
}

function New-KaanAccessKey {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
    <#
    .SYNOPSIS
        URL'de kullanilabilen 43 karakterlik rastgele anahtar (256 bit, base64url).
    #>
    $bytes = New-Object byte[] 32
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $generator.GetBytes($bytes) } finally { $generator.Dispose() }
    return [Convert]::ToBase64String($bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_')
}

$script:npx = (Get-Command -Name npx.cmd, npx -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if (-not $script:npx) {
    Write-Host "[HATA] Node.js (npx) bulunamadi. Kurun ve yeni bir pencere acin: winget install OpenJS.NodeJS.LTS" -ForegroundColor Red
    exit 1
}

Push-Location -LiteralPath $PSScriptRoot
try {
    Write-Host "[1] Cloudflare hesabi denetleniyor..." -ForegroundColor Cyan
    # Girissiz bir hesapta whoami surumden surume 0 ya da hata koduyla doner; ikisi de "giris yok" sayilir
    $whoami = try { Invoke-KaanWrangler -Arguments @('whoami') -Capture } catch { @($_.Exception.Message) }
    if (($whoami -join "`n") -match 'not authenticated|You are not logged in') {
        Write-Host "    Giris yapilmamis; tarayicida Cloudflare girisi aciliyor." -ForegroundColor Yellow
        Invoke-KaanWrangler -Arguments @('login') | Out-Null
    }

    $workerUrl = $null
    if (-not $SkipDeploy) {
        Write-Host "[2] Worker kuruluyor ($WorkerName)..." -ForegroundColor Cyan
        $deployOutput = Invoke-KaanWrangler -Arguments @('deploy', '--name', $WorkerName)
        $urlMatch = [regex]::Match(($deployOutput -join "`n"), 'https://[A-Za-z0-9.-]+\.workers\.dev')
        if ($urlMatch.Success) { $workerUrl = $urlMatch.Value }
    }

    if ($SetToken) {
        Write-Host "[3] GITHUB_TOKEN kaydediliyor. Istem gelince fine-grained token'i yapistirin (ekranda gorunmez)." -ForegroundColor Cyan
        # Deger bu betikten gecmez: wrangler kendi gizli istemiyle sorar ve Cloudflare'a yollar
        & $script:npx --yes "wrangler@$WranglerVersion" secret put GITHUB_TOKEN --name $WorkerName
        if ($LASTEXITCODE -ne 0) { throw "GITHUB_TOKEN kaydedilemedi." }
    }

    $keyPrefix = ''
    if ($NewAccessKey) {
        Write-Host "[4] Yeni erisim anahtari uretiliyor ve ACCESS_KEY olarak kaydediliyor..." -ForegroundColor Cyan
        $accessKey = New-KaanAccessKey
        Invoke-KaanWrangler -Arguments @('secret', 'put', 'ACCESS_KEY', '--name', $WorkerName) -InputText $accessKey -Capture | Out-Null
        $keyPrefix = "/k/$accessKey"
    }

    if ($workerUrl) {
        $publicUrl = $workerUrl + $keyPrefix
        Write-Host "[5] Saglik denetimi: $publicUrl/health" -ForegroundColor Cyan
        try {
            $health = Invoke-RestMethod -Uri ($publicUrl + '/health') -UseBasicParsing -TimeoutSec 30
            Write-Host "    Yanit: $(([string]$health).Trim())" -ForegroundColor Green
        } catch {
            Write-Host "    Henuz yanit yok (yeni Worker'in yayilmasi birkac saniye surebilir): $($_.Exception.Message)" -ForegroundColor Yellow
        }
        Write-Host ""
        Write-Host "  Kurulum komutu (normal PowerShell penceresinde):" -ForegroundColor White
        Write-Host "      irm $publicUrl | iex" -ForegroundColor Green
    } elseif ($keyPrefix) {
        Write-Host ""
        Write-Host "  Kurulum komutu: irm https://$WorkerName.<hesap>.workers.dev$keyPrefix | iex" -ForegroundColor Green
    }
    if ($keyPrefix) {
        Write-Host "  Anahtar yalniz simdi gosterildi; Cloudflare'da saklaniyor, bu bilgisayarda kaydedilmedi." -ForegroundColor Yellow
    }
} finally {
    Pop-Location
}
