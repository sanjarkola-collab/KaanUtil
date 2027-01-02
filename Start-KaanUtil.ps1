<#
.SYNOPSIS
    KaanUtil tekil baslaticisi: arguman/kisayol yonlendirme, gerekirse derleme ve output\KaanUtil.ps1 calistirma.
.DESCRIPTION
    KaanUtil-Baslat.cmd artik minimal bir ASCII bootstrapper'dir; tum arguman ayristirma,
    kisayol esleme (-KaanSuite, deprecated -CrysisDaye/-CrysisDayi, -QuickTweak vb.) ve
    -Help ciktilari burada tekillestirilmistir. UAC yukseltmesini derlenmis paket
    (scripts/start.ps1) tek noktadan yonetir.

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
    [switch]$Silent,
    [string]$ImportConfig,
    [string]$ExportConfig,
    [string[]]$OnlyApps,
    [string]$Action,
    [switch]$Help,
    [switch]$Verify,
    [switch]$Build,
    [switch]$KaanSuite,
    [switch]$CrysisDaye,
    [switch]$CrysisDayi,
    [switch]$QuickTweak,
    [switch]$InstallApps,
    [switch]$CpuParking,
    [switch]$MemoryPurge,
    [switch]$UpdateDNS,
    [switch]$DPIBypass,
    [switch]$RestorePoint,
    [switch]$DiagReport,

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$UnknownArguments
)

$ErrorActionPreference = 'Continue'

[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
[System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture

$PSScriptRootResolved = if ($PSScriptRoot) { $PSScriptRoot } else { (Get-Location).Path }

function Show-KaanLauncherHelp {
    Write-Host ''
    Write-Host '  KAAN WINDOWS TOOLBOX & SECURITY SUITE (KAANUTIL)' -ForegroundColor Cyan
    Write-Host '  ----------------------------------------------------------------' -ForegroundColor DarkGray
    Write-Host '  Kullanim: KaanUtil-Baslat.cmd [secenekler]  |  .\Start-KaanUtil.ps1 [secenekler]' -ForegroundColor Gray
    Write-Host ''
    Write-Host '  Modlar:' -ForegroundColor Yellow
    Write-Host '    -Gui                  WPF arayuzunu acar (varsayilan)'
    Write-Host '    -Terminal / -TUI      Konsol panosunu acar'
    Write-Host '    -DryRun               Simulasyon kipi (sistem ayari degistirilmez)'
    Write-Host '    -Offline              Cevrimdisi kip (ag sondasi atlanir)'
    Write-Host '    -Preset <ad>          config\preset.json hazir ayarini uygular'
    Write-Host '    -Config <yol|url>     Secim dosyasi ice aktarir ve uygular'
    Write-Host '    -OnlyApps <a,b>       Yalnizca belirtilen uygulamalari kurar'
    Write-Host '    -ApplyAll / -Undo     Onerilen paketi uygular veya geri alir'
    Write-Host '    -Unattended / -Silent Etkilesimsiz calistirma'
    Write-Host ''
    Write-Host '  Hizli Eylemler:' -ForegroundColor Yellow
    Write-Host '    -KaanSuite            KaanSuite moduler optimizasyon paketini uygular'
    Write-Host '    -CrysisDaye           [DEPRECATED] -KaanSuite icin eski takma ad'
    Write-Host '    -CrysisDayi           [DEPRECATED] -KaanSuite icin eski takma ad'
    Write-Host '    -QuickTweak           Standart hizli optimizasyon'
    Write-Host '    -InstallApps          Uygulama katalogunu acar'
    Write-Host '    -CpuParking           CPU Core Parking kapatir'
    Write-Host '    -MemoryPurge          Bellek temizligi calistirir'
    Write-Host '    -UpdateDNS            Guvenli DNS yapilandirir'
    Write-Host '    -DPIBypass            GoodbyeDPI sansur asma araci'
    Write-Host '    -RestorePoint         Sistem geri yukleme noktasi olusturur'
    Write-Host '    -DiagReport           Tanilama raporu uretir'
    Write-Host '    -Verify               Test-KaanIntegrity.ps1 butunluk taramasi'
    Write-Host '    -Build                Compile.ps1 ile yeniden derler'
    Write-Host '    -Help                 Bu yardim ekranini gosterir'
    Write-Host ''
}

# Parse raw arguments forwarded from KaanUtil-Baslat.cmd via environment (zero %~1 expansion, preserves '!' and blocks embedded-quote injection)
$cmdBound = @{}
if ($env:KAANUTIL_FROM_CMD -eq '1') {
    Remove-Item -LiteralPath Env:\KAANUTIL_FROM_CMD -ErrorAction SilentlyContinue
    $rawArgs = New-Object System.Collections.Generic.List[string]
    if ($null -ne $env:KAANUTIL_RAW_CMDLINE) {
        $rawLine = [string]$env:KAANUTIL_RAW_CMDLINE
        Remove-Item -LiteralPath Env:\KAANUTIL_RAW_CMDLINE -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath Env:\KAANUTIL_ARG_COUNT -ErrorAction SilentlyContinue
        $selfCmd = [string]$env:SELF_CMD
        Remove-Item -LiteralPath Env:\SELF_CMD -ErrorAction SilentlyContinue
        $tail = $rawLine.Trim()
        # Strip leading cmd.exe /d /s /c wrapper and script path token safely
        if (-not [string]::IsNullOrWhiteSpace($selfCmd)) {
            $selfCandidates = @(
                $selfCmd,
                [IO.Path]::GetFileName($selfCmd),
                [IO.Path]::GetFileNameWithoutExtension($selfCmd)
            )
            $selfIdx = -1
            $matchedLen = 0
            foreach ($cand in $selfCandidates) {
                if ([string]::IsNullOrWhiteSpace($cand)) { continue }
                $idx = $tail.IndexOf($cand, [StringComparison]::OrdinalIgnoreCase)
                if ($idx -ge 0) {
                    $selfIdx = $idx
                    $matchedLen = $cand.Length
                    break
                }
            }
            if ($selfIdx -ge 0) {
                $afterSelf = $selfIdx + $matchedLen
                if ($afterSelf -lt $tail.Length -and $tail[$afterSelf] -eq '"') { $afterSelf++ }
                $tail = $tail.Substring($afterSelf).Trim()
                # If invoked via cmd.exe /c ""script.cmd" args", strip matching single trailing quote
                if ([regex]::IsMatch($rawLine, '/c\s+""', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) -and $tail.EndsWith('"')) {
                    # Count unescaped quotes in $tail; odd count means outer cmd /c closing quote is at the end
                    $qCount = 0
                    for ($qi = 0; $qi -lt $tail.Length; $qi++) { if ($tail[$qi] -eq '"') { $qCount++ } }
                    if (($qCount % 2) -eq 1) { $tail = $tail.Substring(0, $tail.Length - 1).Trim() }
                }
            } else {
                $tail = ''
            }
        } else {
            $tail = ''
        }
        # Tokenize $tail (standard Windows double-quote rules; trailing empty "" ignored, middle/leading "" rejected with exit 4)
        $pos = 0
        $rawTokens = New-Object System.Collections.Generic.List[string]
        while ($pos -lt $tail.Length) {
            while ($pos -lt $tail.Length -and [char]::IsWhiteSpace($tail[$pos])) { $pos++ }
            if ($pos -ge $tail.Length) { break }
            if ($tail[$pos] -eq '"') {
                $pos++
                $sb = New-Object System.Text.StringBuilder
                $closed = $false
                while ($pos -lt $tail.Length) {
                    if ($tail[$pos] -eq '"') {
                        if (($pos + 1) -lt $tail.Length -and $tail[$pos + 1] -eq '"') {
                            [void]$sb.Append('"'); $pos += 2; continue
                        }
                        $closed = $true; $pos++; break
                    }
                    [void]$sb.Append($tail[$pos]); $pos++
                }
                if (-not $closed) {
                    Write-Host "  [HATA] Kapatilmamis tirnak iceren komut satiri argumani." -ForegroundColor Red
                    exit 4
                }
                $rawTokens.Add($sb.ToString())
            } else {
                $start = $pos
                while ($pos -lt $tail.Length -and -not [char]::IsWhiteSpace($tail[$pos])) { $pos++ }
                $tokVal = $tail.Substring($start, $pos - $start)
                if ($tokVal.Contains('"')) {
                    Write-Host "  [HATA] Arguman icinde gecersiz tirnak karakteri." -ForegroundColor Red
                    exit 4
                }
                $rawTokens.Add($tokVal)
            }
        }
        # Trim a single trailing empty argument (matches cmd.exe launcher contract) while rejecting leading/middle empty args
        while ($rawTokens.Count -gt 0 -and $rawTokens[$rawTokens.Count - 1].Length -eq 0) {
            $rawTokens.RemoveAt($rawTokens.Count - 1)
        }
        foreach ($rt in $rawTokens) {
            if ($rt.Length -eq 0) {
                Write-Host "  [HATA] Bos arguman kabul edilmez: bir arguman yalnizca tirnak cifti." -ForegroundColor Red
                exit 4
            }
            $rawArgs.Add($rt)
        }
        if ($rawArgs.Count -gt 64) {
            Write-Host "  [HATA] En fazla 64 komut satiri argumani kabul edilir." -ForegroundColor Red
            exit 4
        }
    } else {
        $rawCount = 0
        if (-not [int]::TryParse([string]$env:KAANUTIL_ARG_COUNT, [ref]$rawCount)) { $rawCount = 0 }
        Remove-Item -LiteralPath Env:\KAANUTIL_ARG_COUNT -ErrorAction SilentlyContinue
        if ($rawCount -lt 0 -or $rawCount -gt 64) {
            Write-Host "  [HATA] Gecersiz komut satiri arguman sayisi ($rawCount); en fazla 64 kabul edilir." -ForegroundColor Red
            exit 4
        }
        for ($i = 1; $i -le $rawCount; $i++) {
            $varName = "KAANUTIL_ARG_$i"
            $val = [System.Environment]::GetEnvironmentVariable($varName, 'Process')
            [System.Environment]::SetEnvironmentVariable($varName, $null, 'Process')
            if ($null -ne $val) { $rawArgs.Add($val) }
        }
    }

    $switchMap = [System.Collections.Generic.Dictionary[string,string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($sw in @('Terminal','TUI','Gui','DryRun','Offline','ApplyAll','Undo','Unattended','Silent','Help','Verify','Build','KaanSuite','CrysisDaye','CrysisDayi','QuickTweak','InstallApps','CpuParking','MemoryPurge','UpdateDNS','DPIBypass','RestorePoint','DiagReport')) {
        $switchMap["-$sw"] = $sw
    }
    $valueMap = [System.Collections.Generic.Dictionary[string,string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($vp in @('Preset','Config','ImportConfig','ExportConfig','OnlyApps','Action')) {
        $valueMap["-$vp"] = $vp
    }

    for ($idx = 0; $idx -lt $rawArgs.Count; $idx++) {
        $tok = $rawArgs[$idx]
        if ($switchMap.ContainsKey($tok)) {
            $cmdBound[$switchMap[$tok]] = $true
        } elseif ($valueMap.ContainsKey($tok)) {
            if ($idx + 1 -ge $rawArgs.Count) {
                Write-Error "Parametre degeri eksik: $tok"
                exit 4
            }
            $idx++
            $pName = $valueMap[$tok]
            if ($pName -eq 'OnlyApps') {
                $cmdBound[$pName] = @($rawArgs[$idx] -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            } else {
                $cmdBound[$pName] = $rawArgs[$idx]
            }
        } else {
            Write-Error ("Taninmayan arguman(lar): {0}" -f $tok)
            exit 4
        }
    }
}

foreach ($kv in $cmdBound.GetEnumerator()) {
    switch ($kv.Key) {
        'Preset'            { $Preset = [string]$kv.Value }
        'Config'            { $Config = [string]$kv.Value }
        'ImportConfig'      { $ImportConfig = [string]$kv.Value }
        'ExportConfig'      { $ExportConfig = [string]$kv.Value }
        'OnlyApps'          { $OnlyApps = @($kv.Value) }
        'Action'            { $Action = [string]$kv.Value }
        'Terminal'          { $Terminal = $true }
        'TUI'               { $TUI = $true }
        'Gui'               { $Gui = $true }
        'DryRun'            { $DryRun = $true }
        'Offline'           { $Offline = $true }
        'ApplyAll'          { $ApplyAll = $true }
        'Undo'              { $Undo = $true }
        'Unattended'        { $Unattended = $true }
        'Silent'            { $Silent = $true }
        'Help'              { $Help = $true }
        'Verify'            { $Verify = $true }
        'Build'             { $Build = $true }
        'KaanSuite'         { $KaanSuite = $true }
        'CrysisDaye'        { $CrysisDaye = $true }
        'CrysisDayi'        { $CrysisDayi = $true }
        'QuickTweak'        { $QuickTweak = $true }
        'InstallApps'       { $InstallApps = $true }
        'CpuParking'        { $CpuParking = $true }
        'MemoryPurge'       { $MemoryPurge = $true }
        'UpdateDNS'         { $UpdateDNS = $true }
        'DPIBypass'         { $DPIBypass = $true }
        'RestorePoint'      { $RestorePoint = $true }
        'DiagReport'        { $DiagReport = $true }
    }
    if (-not $PSBoundParameters.ContainsKey($kv.Key)) {
        $PSBoundParameters[$kv.Key] = $kv.Value
    }
}

# --- Arguman sozlesmesi: gecersiz giris -> 4 (pahali derlemeden ONCE) -------
if ($UnknownArguments -and $UnknownArguments.Count -gt 0) {
    Write-Error ("Taninmayan arguman(lar): {0}" -f ($UnknownArguments -join ', '))
    exit 4
}

if ($Help) {
    Show-KaanLauncherHelp
    exit 0
}

if ($Verify) {
    $integrityPath = Join-Path $PSScriptRootResolved 'Test-KaanIntegrity.ps1'
    if (-not (Test-Path -LiteralPath $integrityPath -PathType Leaf)) {
        Write-Error "Butunluk tarayicisi bulunamadi: $integrityPath"
        exit 2
    }
    $res = & $integrityPath | Select-Object -Last 1
    if ($res -and $res.Passed) {
        Write-Host 'Butunluk taramasi temiz.' -ForegroundColor Green
        exit 0
    }
    exit 1
}

if ($Build) {
    $compileOnlyPath = Join-Path $PSScriptRootResolved 'Compile.ps1'
    if (-not (Test-Path -LiteralPath $compileOnlyPath -PathType Leaf)) {
        Write-Error "Derleyici bulunamadi: $compileOnlyPath"
        exit 2
    }
    & $compileOnlyPath
    exit ([int]$LASTEXITCODE)
}

# Map shortcut switches to canonical -Action
$shortcutActions = [ordered]@{
    KaanSuite         = 'KaanSuite'
    CrysisDaye        = 'KaanSuite'
    CrysisDayi        = 'KaanSuite'
    QuickTweak        = 'QuickTweak'
    InstallApps       = 'InstallApps'
    CpuParking        = 'CpuParking'
    MemoryPurge       = 'MemoryPurge'
    UpdateDNS         = 'UpdateDNS'
    DPIBypass         = 'DPIBypass'
    RestorePoint      = 'RestorePoint'
    DiagReport        = 'DiagReport'
}
$chosenShortcuts = New-Object System.Collections.Generic.List[string]
foreach ($scKey in $shortcutActions.Keys) {
    if ($PSBoundParameters.ContainsKey($scKey) -and [bool]$PSBoundParameters[$scKey]) {
        if ($scKey -eq 'CrysisDaye' -or $scKey -eq 'CrysisDayi') {
            Write-Warning "[UYARI] -$scKey kullanimdan kalkacaktir; yerine -KaanSuite kullanin."
        }
        $chosenShortcuts.Add("-$scKey")
        $Action = $shortcutActions[$scKey]
        $PSBoundParameters['Action'] = $Action
        [void]$PSBoundParameters.Remove($scKey)
    }
}
if ($chosenShortcuts.Count -gt 1) {
    Write-Host ("  [HATA] Birden fazla kisayol bayragi birlikte kullanilamaz: {0}" -f ($chosenShortcuts -join ', ')) -ForegroundColor Red
    exit 4
}

$targetCompiled = Join-Path $PSScriptRootResolved "output\KaanUtil.ps1"
$compilerPresent = Test-Path -LiteralPath (Join-Path $PSScriptRootResolved "Compile.ps1") -PathType Leaf
$functionsRoot = Join-Path $PSScriptRootResolved "functions"
$configRoot = Join-Path $PSScriptRootResolved "config"
$sourceTreePresent = (Test-Path -LiteralPath $functionsRoot -PathType Container) -and
                     (Test-Path -LiteralPath $configRoot -PathType Container)

# Runtime-only ZIP packages (KaanUtil_Release.zip) have no Compile.ps1 or source tree;
# only check staleness/timestamps when both compiler and source tree exist.
$needsCompile = -not (Test-Path -LiteralPath $targetCompiled -PathType Leaf)
if (-not $needsCompile -and $compilerPresent -and $sourceTreePresent) {
    $compileInputs = @(
        (Join-Path $PSScriptRootResolved "Compile.ps1"),
        (Join-Path $PSScriptRootResolved "scripts"),
        (Join-Path $PSScriptRootResolved "functions"),
        (Join-Path $PSScriptRootResolved "config"),
        (Join-Path $PSScriptRootResolved "xaml"),
        (Join-Path $PSScriptRootResolved "assets\offline\manifest.json"),
        (Join-Path $PSScriptRootResolved "tools\DriverManager.ps1"),
        (Join-Path $PSScriptRootResolved "tools\drivermanager"),
        (Join-Path $PSScriptRootResolved "tools\autounattend.xml")
    ) | Where-Object { Test-Path -LiteralPath $_ }
    $compiledTime = (Get-Item -LiteralPath $targetCompiled).LastWriteTimeUtc
    $newerInput = Get-ChildItem -LiteralPath $compileInputs -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTimeUtc -gt $compiledTime } |
        Select-Object -First 1
    $needsCompile = $null -ne $newerInput
}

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
    $hashLine = $null
    try {
        $stampReader = New-Object System.IO.StreamReader -ArgumentList $targetCompiled, $true
        try {
            $stampLine = $stampReader.ReadLine()
            $hashLine = $stampReader.ReadLine()
        } finally {
            $stampReader.Dispose()
        }
    } catch {
        $stampLine = $null
        $hashLine = $null
    }
    $stamp = [regex]::Match([string]$stampLine, '^# KaanCompileInputs: functions=(\d+);config=(\d+);locales=(\d+)$')
    $hashMatch = [regex]::Match([string]$hashLine, '^# KaanCompileHash: ([0-9A-Fa-f]{16})$')
    $stampHash = if ($hashMatch.Success) { $hashMatch.Groups[1].Value } else { $null }

    if (-not $stamp.Success) {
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
        } elseif (-not [string]::IsNullOrWhiteSpace($stampHash)) {
            $stampHasher = [System.Security.Cryptography.SHA256]::Create()
            $stampSource = New-Object System.Text.StringBuilder
            try {
                foreach ($rel in @('Compile.ps1', 'scripts\start.ps1', 'scripts\main.ps1', 'xaml\inputXML.xaml', 'assets\offline\manifest.json', 'tools\DriverManager.ps1', 'tools\autounattend.xml')) {
                    $full = [IO.Path]::Combine($PSScriptRootResolved, $rel)
                    if ([IO.File]::Exists($full)) {
                        $fi = [IO.FileInfo]::new($full)
                        [void]$stampSource.Append($rel).Append('|').Append($fi.Length).Append('|').Append($fi.LastWriteTimeUtc.Ticks).Append("`n")
                    }
                }
                foreach ($dirInfo in @(
                    @{ Dir = $functionsRoot; Ext = '.ps1'; Rec = $true },
                    @{ Dir = $configRoot; Ext = '.json'; Rec = $false },
                    @{ Dir = (Join-Path $configRoot 'locales'); Ext = '.json'; Rec = $false },
                    @{ Dir = (Join-Path $PSScriptRootResolved 'tools\drivermanager'); Ext = '.ps1'; Rec = $false },
                    @{ Dir = (Join-Path $PSScriptRootResolved 'xaml\parts'); Ext = '.xamlfrag'; Rec = $false }
                )) {
                    if ([IO.Directory]::Exists($dirInfo.Dir)) {
                        $files = @(Get-ChildItem -LiteralPath $dirInfo.Dir -File -Recurse:($dirInfo.Rec) -Filter "*$($dirInfo.Ext)" -ErrorAction SilentlyContinue |
                            Where-Object { [string]::Equals($_.Extension, $dirInfo.Ext, [StringComparison]::OrdinalIgnoreCase) } |
                            ForEach-Object { $_.FullName })
                        $sorted = [string[]]$files
                        [Array]::Sort($sorted, [StringComparer]::OrdinalIgnoreCase)
                        foreach ($p in $sorted) {
                            $fi = [IO.FileInfo]::new($p)
                            $relPath = $p.Substring($PSScriptRootResolved.TrimEnd('\').Length).TrimStart('\')
                            [void]$stampSource.Append($relPath).Append('|').Append($fi.Length).Append('|').Append($fi.LastWriteTimeUtc.Ticks).Append("`n")
                        }
                    }
                }
                $currentHash = ([BitConverter]::ToString($stampHasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($stampSource.ToString()))).Replace('-', '')).Substring(0, 16)
            } finally {
                $stampHasher.Dispose()
            }
            if (-not [string]::Equals($stampHash, $currentHash, [StringComparison]::OrdinalIgnoreCase)) {
                Write-Host "Kaynak dosya envanter ozeti degisti; yeniden derleniyor." -ForegroundColor DarkGray
                $needsCompile = $true
            }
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

$forwardParameters = @{}
$undeclaredParameters = New-Object System.Collections.Generic.List[string]
$launcherOnly = @('UnknownArguments', 'Help', 'Verify', 'Build') + @($shortcutActions.Keys)
foreach ($boundParameter in $PSBoundParameters.GetEnumerator()) {
    $parameterName = [string]$boundParameter.Key
    if ($launcherOnly -contains $parameterName) { continue }
    if ([System.Management.Automation.PSCmdlet]::CommonParameters.Contains($parameterName)) { continue }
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

$global:LASTEXITCODE = 0
$targetExitCode = 1
try {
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
