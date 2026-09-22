<#
.SYNOPSIS
    Kaan Windows Toolbox & Security Suite (KaanUtil / WinUtil) Starter
.DESCRIPTION
    Yerel kaynakları gerektiğinde yeniden derler ve güncel tek-dosya KaanUtil çıktısını çalıştırır.
#>

[CmdletBinding()]
param(
    [string]$Preset = "",
    [string]$Config,
    [switch]$Terminal,
    [switch]$TUI,
    [switch]$Gui,
    [switch]$DryRun,
    [switch]$ApplyAll,
    [switch]$Undo,
    [switch]$Unattended,
    [string[]]$OnlyApps,
    [string]$Action,

    # BILINMEYEN ARGUMANLARI YAKALA.
    #
    # Sozlesme: gecersiz arguman -> cikis kodu 4. Olcum (onceki surum):
    #   powershell -File .\Start-KaanUtil.ps1 -BoyleBirParametreYok
    #     -> "A parameter cannot be found that matches parameter name..."
    #     -> EXIT 1   (4 DEGIL)
    # Sebep: baglama hatasi PowerShell HOST'unda, betik govdesi HIC
    # calismadan olusur; betik onu yakalayamaz. ValueFromRemainingArguments
    # ile bilinmeyen belirtecler hata yerine bu diziye toplanir ve dogrulamayi
    # betik KENDISI yapar.
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$UnknownArguments
)

# --- Arguman sozlesmesi: gecersiz giris -> 4 (pahali derlemeden ONCE) -------
if ($UnknownArguments -and $UnknownArguments.Count -gt 0) {
    Write-Error ("Taninmayan arguman(lar): {0}" -f ($UnknownArguments -join ', '))
    exit 4
}

# Gecerli -Action degerleri scripts/main.ps1'deki switch ile AYNI olmalidir.
# Onceki surumde gecersiz bir -Action once TUM projeyi DERLIYOR, sonra
# reddediyordu; artik en basta reddedilir.
# DIKKAT - IKI MOTOR, TEK LISTE: buraya bir eylem eklerken scripts/main.ps1
# icindeki switch'e de EKLE (ve tersi). Yalniz birini guncellemek, eylemin
# ya burada "Gecersiz -Action" ile reddedilmesine ya da orada "Bilinmeyen hizli
# eylem" ile 4 donmesine yol acar - ikisi de KULLANICIYA sessiz bir kirilmadir.
# 'InstallApps' -> main.ps1 "installapps" -> Show-KaanAppsMenu
# (baslatici menusundeki [5] Uygulama Kurulumu bu zinciri kullanir).
$KaanValidActions = @(
    'QuickTweak', 'UpdateDNS', 'DPIBypass', 'StealerScan', 'PersistenceScan',
    'SecurityDashboard', 'RestorePoint', 'CpuParking', 'MemoryPurge', 'DiagReport',
    'InstallApps'
)
if (-not [string]::IsNullOrWhiteSpace($Action)) {
    # Turkce yerelde 'I'.ToLower() noktasiz 'i' verir; karsilastirma
    # DEGISMEZ kulturle yapilir (bkz. scripts/start.ps1 kultur sabitleyici).
    $actionMatch = @($KaanValidActions | Where-Object { $_.Equals($Action, [StringComparison]::OrdinalIgnoreCase) })
    if ($actionMatch.Count -eq 0) {
        Write-Error ("Gecersiz -Action degeri: '{0}'. Gecerli degerler: {1}" -f $Action, ($KaanValidActions -join ', '))
        exit 4
    }
}

$PSScriptRootResolved = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }
$targetCompiled = Join-Path $PSScriptRootResolved "output\KaanUtil.ps1"
$compileInputs = @(
    (Join-Path $PSScriptRootResolved "Compile.ps1"),
    (Join-Path $PSScriptRootResolved "scripts"),
    (Join-Path $PSScriptRootResolved "functions"),
    (Join-Path $PSScriptRootResolved "config"),
    (Join-Path $PSScriptRootResolved "xaml"),
    (Join-Path $PSScriptRootResolved "assets"),
    (Join-Path $PSScriptRootResolved "tools")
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
# Yukaridaki denetim yalniz MEVCUT girdilerin zaman damgasina bakar. Bir kaynak
# dosya SILINDIGINDE hicbir girdi paketten yeni olmaz, yeniden derleme
# tetiklenmez ve silinen fonksiyonun kodu output/KaanUtil.ps1 icinde YASAR.
# Compile.ps1 gomdugu dosya sayilarini pakete damgalar; burada ayni sayim
# yapilip karsilastirilir. Damga yoksa (eski paket) yeniden derlenir.
# YAPAMAYACAGIN YENIDEN DERLEMEYI TALEP ETME: bu denetim yalnizca derleyici VE
# kaynak koklari yerindeyken anlamlidir. Sarmalayici, kaynak agaci olmayan bir
# dizine (yalniz output\KaanUtil.ps1) kopyalanmis olabilir; orada damga
# aramak "derleyici bulunamadi" (exit 2) uretirdi.
$compilerPresent = Test-Path -LiteralPath (Join-Path $PSScriptRootResolved "Compile.ps1") -PathType Leaf
$functionsRoot = Join-Path $PSScriptRootResolved "functions"
$configRoot = Join-Path $PSScriptRootResolved "config"
$sourceTreePresent = (Test-Path -LiteralPath $functionsRoot -PathType Container) -and
                     (Test-Path -LiteralPath $configRoot -PathType Container)

if (-not $needsCompile -and $compilerPresent -and $sourceTreePresent) {
    $stamp = [regex]::Match(
        [IO.File]::ReadAllText($targetCompiled),
        '^# KaanCompileInputs: functions=(\d+);config=(\d+);locales=(\d+)',
        [Text.RegularExpressions.RegexOptions]::Multiline)

    if (-not $stamp.Success) {
        # Damgasiz paket ESKI bir derleyiciden gelmistir; silinmis kaynak olup
        # olmadigini bilemeyiz. Bir kez derlenir, sonra damga yerinde olur.
        Write-Host "KaanUtil paketinde girdi envanteri damgasi yok; yeniden derleniyor." -ForegroundColor DarkGray
        $needsCompile = $true
    } else {
        $currentFunctions = @(Get-ChildItem -LiteralPath $functionsRoot -Recurse -Filter "*.ps1" -File -ErrorAction SilentlyContinue).Count
        $currentConfigs = @(Get-ChildItem -LiteralPath $configRoot -Filter "*.json" -File -ErrorAction SilentlyContinue).Count
        $currentLocales = @(Get-ChildItem -LiteralPath (Join-Path $configRoot "locales") -Filter "*.json" -File -ErrorAction SilentlyContinue).Count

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
    & $compilePath
    if (-not $?) {
        Write-Error "KaanUtil derlemesi basarisiz oldu."
        exit 3
    }
}

if (-not (Test-Path -LiteralPath $targetCompiled -PathType Leaf)) {
    Write-Error "Derlenmis KaanUtil betigi bulunamadi: $targetCompiled"
    exit 4
}

$isHeadlessInvocation = (
    (-not [string]::IsNullOrWhiteSpace($Preset) -and $Preset -ne "GUI") -or
    -not [string]::IsNullOrWhiteSpace($Config) -or
    -not [string]::IsNullOrWhiteSpace($Action) -or
    $ApplyAll -or
    $Undo -or
    ($OnlyApps -and $OnlyApps.Count -gt 0)
)

# Nested script `exit N` returns control to this wrapper.  Reset a potentially
# stale native exit code first, then propagate the compiled application's
# explicit headless result instead of accidentally reporting success.
$global:LASTEXITCODE = 0
$targetInvocationSucceeded = $false
$targetExitCode = 1
try {
    & $targetCompiled @PSBoundParameters
    $targetInvocationSucceeded = $?
    $targetExitCode = [int]$global:LASTEXITCODE
} catch {
    Write-Error ("Derlenmis KaanUtil calistirilamadi: " + $_.Exception.Message)
    $targetInvocationSucceeded = $false
    $targetExitCode = 1
}

if ($isHeadlessInvocation) {
    if (-not $targetInvocationSucceeded -and $targetExitCode -eq 0) { $targetExitCode = 1 }
    exit $targetExitCode
}
if (-not $targetInvocationSucceeded) { exit 1 }
exit 0
