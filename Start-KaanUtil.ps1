<#
.SYNOPSIS
    KaanUtil baslaticisi: gerekirse yeniden derler ve output\KaanUtil.ps1'i calistirir.
.DESCRIPTION
    Yerel kaynaklar derlenmis paketten yeniyse (ya da kaynak dosya sayisi paketteki
    "# KaanCompileInputs" damgasiyla tutmuyorsa) Compile.ps1 calistirilir. Derleme hatasi
    baslatmayi durdurur (cikis 3); eski paket sessizce calistirilmaz.

    Parametreler derlenmis betige aynen iletilir. Yalnizca hedefin gercekten tanimladigi
    parametreler iletilir; tanimlamadigi bir parametre sessizce dusurulmez, cikis 4 olur.
    -Action, -Preset ve digerlerinin gecerliligini derlenmis betik denetler
    (scripts/start.ps1 ve scripts/main.ps1) - burada ikinci bir liste tutulmaz.

    Cikis kodlari: 0 basarili, 1 hata, 2 derleyici yok / secim yok, 3 derleme hatasi,
    4 gecersiz arguman.
#>

[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Preset = "",
    [string]$Config,
    [switch]$Terminal,
    [switch]$TUI,
    [switch]$Gui,
    [switch]$DryRun,
    [switch]$Offline,
    [switch]$ApplyAll,
    [switch]$Undo,
    [switch]$Unattended,
    [string[]]$OnlyApps,
    [string]$Action,

    # BILINMEYEN ARGUMANLARI YAKALA.
    #
    # Sozlesme: gecersiz arguman -> cikis kodu 4. Baglama hatasi PowerShell HOST'unda,
    # betik govdesi HIC calismadan olusur ve 1 dondururdu; ValueFromRemainingArguments ile
    # bilinmeyen belirtecler bu diziye toplanir ve dogrulamayi betik KENDISI yapar.
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$UnknownArguments
)

# Hata raporlari 'Write-Error; exit N' bicimindedir. Cagiran 'Stop' tercihiyle calisiyorsa
# (orn. baslaticinin baglayicisi) Write-Error firlatir ve 2/3/4 kodlari 1'e donusurdu; ayni
# tercih derlenmis betige de gecip ilk sonlandirmayan hatada hizli yolu bitiriyordu.
$ErrorActionPreference = 'Continue'

# --- Arguman sozlesmesi: gecersiz giris -> 4 (pahali derlemeden ONCE) -------
if ($UnknownArguments -and $UnknownArguments.Count -gt 0) {
    Write-Error ("Taninmayan arguman(lar): {0}" -f ($UnknownArguments -join ', '))
    exit 4
}

$PSScriptRootResolved = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$targetCompiled = Join-Path $PSScriptRootResolved "output\KaanUtil.ps1"
# Yalniz Compile.ps1'in gercekten okudugu girdiler. assets\ ve tools\ agaclarinin tamami
# izlenmez: DriverManager.ps1 calistikca tools\Logs, tools\Reports ve tools\State altina yazar
# ve her acilista gereksiz bir derleme tetiklerdi.
$compileInputs = @(
    (Join-Path $PSScriptRootResolved "Compile.ps1"),
    (Join-Path $PSScriptRootResolved "scripts"),
    (Join-Path $PSScriptRootResolved "functions"),
    (Join-Path $PSScriptRootResolved "config"),
    (Join-Path $PSScriptRootResolved "xaml"),
    (Join-Path $PSScriptRootResolved "assets\offline\manifest.json"),
    (Join-Path $PSScriptRootResolved "assets\KaanProfile.ps1"),
    (Join-Path $PSScriptRootResolved "tools\DriverManager.ps1"),
    (Join-Path $PSScriptRootResolved "tools\autounattend.xml")
)
$needsCompile = -not (Test-Path -LiteralPath $targetCompiled -PathType Leaf)
if (-not $needsCompile) {
    $compiledTime = (Get-Item -LiteralPath $targetCompiled).LastWriteTimeUtc
    $newerInput = Get-ChildItem -LiteralPath $compileInputs -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTimeUtc -gt $compiledTime } |
        Select-Object -First 1
    $needsCompile = $null -ne $newerInput
}

# BAYAT PAKET - SILME DURUMU:
# Yukaridaki denetim yalniz MEVCUT girdilerin zaman damgasina bakar. Bir kaynak dosya
# SILINDIGINDE hicbir girdi paketten yeni olmaz ve silinen fonksiyonun kodu paketin icinde
# yasar. Compile.ps1 gomdugu dosya sayilarini paketin ilk satirina damgalar
# ("# KaanCompileInputs: functions=N;config=N;locales=N"); burada ayni sayim yapilir.
# Sayim Compile.ps1 ile BIREBIR ayni kurala uyar: yalniz uzantisi tam .ps1 / .json olanlar.
# Derleyici veya kaynak agaci yoksa (yalniz output\KaanUtil.ps1 kopyalanmissa) damga
# aranmaz: yapilamayacak bir derleme talep edilmez.
$compilerPresent = Test-Path -LiteralPath (Join-Path $PSScriptRootResolved "Compile.ps1") -PathType Leaf
$functionsRoot = Join-Path $PSScriptRootResolved "functions"
$configRoot = Join-Path $PSScriptRootResolved "config"
$sourceTreePresent = (Test-Path -LiteralPath $functionsRoot -PathType Container) -and
                     (Test-Path -LiteralPath $configRoot -PathType Container)

function Get-KaanSourceFileCount {
    param(
        [string]$Path,
        [string]$Extension,
        [switch]$Recurse
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return 0 }
    return @(Get-ChildItem -LiteralPath $Path -File -Recurse:$Recurse -Filter "*$Extension" -ErrorAction SilentlyContinue |
        Where-Object { [string]::Equals($_.Extension, $Extension, [StringComparison]::OrdinalIgnoreCase) }).Count
}

if (-not $needsCompile -and $compilerPresent -and $sourceTreePresent) {
    $stampLine = $null
    try {
        $stampReader = New-Object System.IO.StreamReader -ArgumentList $targetCompiled, $true
        try {
            $stampLine = $stampReader.ReadLine()
        } finally {
            $stampReader.Dispose()
        }
    } catch {
        $stampLine = $null
    }
    $stamp = [regex]::Match([string]$stampLine, '^# KaanCompileInputs: functions=(\d+);config=(\d+);locales=(\d+)')

    if (-not $stamp.Success) {
        # Damgasiz paket ESKI bir derleyiciden gelmistir; silinmis kaynak olup
        # olmadigini bilemeyiz. Bir kez derlenir, sonra damga yerinde olur.
        Write-Host "KaanUtil paketinde girdi envanteri damgasi yok; yeniden derleniyor." -ForegroundColor DarkGray
        $needsCompile = $true
    } else {
        $currentFunctions = Get-KaanSourceFileCount -Path $functionsRoot -Extension ".ps1" -Recurse
        $currentConfigs = Get-KaanSourceFileCount -Path $configRoot -Extension ".json"
        $currentLocales = Get-KaanSourceFileCount -Path (Join-Path $configRoot "locales") -Extension ".json"

        if ([int]$stamp.Groups[1].Value -ne $currentFunctions -or
            [int]$stamp.Groups[2].Value -ne $currentConfigs -or
            [int]$stamp.Groups[3].Value -ne $currentLocales) {
            Write-Host ("Kaynak dosya sayisi degisti (paket: {0}/{1}/{2}, agac: {3}/{4}/{5}); yeniden derleniyor." -f `
                $stamp.Groups[1].Value, $stamp.Groups[2].Value, $stamp.Groups[3].Value,
                $currentFunctions, $currentConfigs, $currentLocales) -ForegroundColor DarkGray
            $needsCompile = $true
        }
    }
}

if ($needsCompile) {
    Write-Host "KaanUtil derleniyor..." -ForegroundColor Cyan
    $compilePath = Join-Path $PSScriptRootResolved "Compile.ps1"
    if (-not (Test-Path -LiteralPath $compilePath -PathType Leaf)) {
        Write-Error "Derleyici bulunamadi: $compilePath"
        exit 2
    }

    # Compile.ps1 basarisizlikta 'exit 1' ile doner ve onceki paketi degistirmez. Onceki
    # surum yalniz $? denetliyordu; bos bir paket "basarili" sayilip calistiriliyordu.
    $global:LASTEXITCODE = 0
    $compileSucceeded = $true
    try {
        & $compilePath
        if ($LASTEXITCODE -ne 0) { $compileSucceeded = $false }
    } catch {
        Write-Host ("Derleyici hata verdi: " + $_.Exception.Message) -ForegroundColor Red
        $compileSucceeded = $false
    }
    if (-not $compileSucceeded) {
        Write-Error "KaanUtil derlemesi basarisiz oldu; baslatma durduruldu."
        exit 3
    }
}

if (-not (Test-Path -LiteralPath $targetCompiled -PathType Leaf)) {
    Write-Error "Derlenmis KaanUtil betigi bulunamadi: $targetCompiled"
    exit 4
}

try {
    $targetCommand = Get-Command -Name $targetCompiled -CommandType ExternalScript -ErrorAction Stop
} catch {
    Write-Error ("Derlenmis KaanUtil okunamadi: " + $_.Exception.Message)
    exit 1
}

# Yalnizca hedefin tanimladigi parametreler iletilir. Eski bir paket bir parametreyi
# tanimlamiyorsa (orn. -DryRun) sessizce dusurmek yerine reddedilir: -DryRun'in dusmesi
# gercek degisiklik demekti.
$forwardParameters = @{}
$undeclaredParameters = New-Object System.Collections.Generic.List[string]
foreach ($boundParameter in $PSBoundParameters.GetEnumerator()) {
    $parameterName = [string]$boundParameter.Key
    if ($parameterName -eq 'UnknownArguments') { continue }
    if ([System.Management.Automation.PSCmdlet]::CommonParameters.Contains($parameterName)) { continue }
    # -Preset GUI eskiden "pencereyi ac" demekti; hazir ayar degildir
    if ($parameterName -eq 'Preset' -and ([string]::IsNullOrWhiteSpace([string]$boundParameter.Value) -or
        [string]::Equals(([string]$boundParameter.Value).Trim(), 'GUI', [StringComparison]::OrdinalIgnoreCase))) { continue }
    if (-not $targetCommand.Parameters.ContainsKey($parameterName)) {
        $undeclaredParameters.Add("-$parameterName")
        continue
    }
    $forwardParameters[$parameterName] = $boundParameter.Value
}
if ($undeclaredParameters.Count -gt 0) {
    Write-Error ("Derlenmis paket bu parametre(ler)i tanimlamiyor: {0}. Paketi yeniden derleyin (Compile.ps1)." -f ($undeclaredParameters -join ', '))
    exit 4
}

# Ic ice betikteki 'exit N' denetimi bu sarmalayiciya dondurur. Once eski bir yerel cikis kodu
# sifirlanir, sonra derlenmis betigin acikca bildirdigi sonuc aktarilir. Derlenmis betik her
# yolda $LASTEXITCODE'u kendisi ayarlar (pencere yolu dahil).
$global:LASTEXITCODE = 0
$targetExitCode = 1
try {
    # Bellek ici cagiran icin derlenmis betik sonucu ayrica 'return <kod>' ile dondurur; kod
    # zaten $LASTEXITCODE'da oldugu icin konsola ciplak bir "0"/"4" basilmaz
    & $targetCommand @forwardParameters | Where-Object { $_ -isnot [int] }
    $targetExitCode = [int]$global:LASTEXITCODE
} catch [System.Management.Automation.ParameterBindingException] {
    Write-Error ("Gecersiz arguman: " + $_.Exception.Message)
    $targetExitCode = 4
} catch {
    Write-Error ("Derlenmis KaanUtil calistirilamadi: " + $_.Exception.Message)
    $targetExitCode = 1
}

exit $targetExitCode
