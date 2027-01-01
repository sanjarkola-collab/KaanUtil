<#
.SYNOPSIS
    Builds the single-file KaanUtil script, output\KaanUtil.ps1.

.DESCRIPTION
    Every input is read relative to this file, never the current folder. All inputs are read
    and checked before anything is written: a missing or empty required input, a JSON file
    that does not parse, text that would end an embedded here-string early, or a result that
    does not parse stops the build with exit code 1 and leaves the previous output as it was.

    Output order:
      1. "# KaanCompileInputs: ..." stamp (Start-KaanUtil.ps1 compares it with the source tree)
      2. scripts\start.ps1 (version and local-compile placeholders filled in)
      3. functions\**\*.ps1
      4. config\*.json as raw text           -> $sync.configs.<name>
      5. config\locales\*.json as raw text   -> $sync.configs.locales.<name>
      6. assets\offline\manifest.json        -> $sync.KaanOfflineManifest
      7. tools\DriverManager.ps1 as RAW here-string
                                             -> $sync.KaanEmbeddedScripts[<file name>]
      8. xaml\inputXML.xaml                  -> $inputXML
      9. tools\autounattend.xml              -> $WinUtilAutounattendXml
     10. scripts\main.ps1

    JSON is embedded exactly as written; nothing goes through ConvertFrom-Json/ConvertTo-Json,
    which used to reorder, re-indent and depth-truncate it. Inputs are read as UTF-8, sorted
    ordinally and joined with CRLF, so Windows PowerShell 5.1 and PowerShell 7 produce the same
    bytes. The only output is output\KaanUtil.ps1 (UTF-8 with BOM).

.PARAMETER Run
    Start the compiled script after a successful build.

.PARAMETER Release
    Also write output\release-checksums.txt (SHA-256 of KaanUtil.ps1). Both output\KaanUtil.ps1
    and output\release-checksums.txt are gitignored build/release outputs produced by
    Compile.ps1 -Release and CI (ci-release.yml).
#>
[CmdletBinding()]
param(
    [switch]$Run,
    [switch]$Release
)

$ErrorActionPreference = 'Stop'

[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
[System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture

$compileRoot = $PSScriptRoot
$newline = "`r`n"
$readEncoding = New-Object System.Text.UTF8Encoding($false)
$writeEncoding = New-Object System.Text.UTF8Encoding($true)
$invariantCulture = [System.Globalization.CultureInfo]::InvariantCulture

function Read-KaanCompileInput {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RelativePath,

        [switch]$Optional
    )

    $fullPath = [IO.Path]::Combine($compileRoot, $RelativePath)
    if (-not [IO.File]::Exists($fullPath)) {
        if ($Optional) { return $null }
        throw "Gerekli girdi eksik: $RelativePath"
    }

    # ReadAllText drops a UTF-8 BOM, so every engine sees the same text
    $text = [IO.File]::ReadAllText($fullPath, $readEncoding)
    if ([string]::IsNullOrWhiteSpace($text)) {
        throw "Girdi bos: $RelativePath"
    }
    return $text
}

function Get-KaanCompileFileList {
    param(
        [Parameter(Mandatory = $true)]
        [string]$RelativeDirectory,

        [Parameter(Mandatory = $true)]
        [string]$Extension,

        [switch]$Recurse
    )

    $directory = [IO.Path]::Combine($compileRoot, $RelativeDirectory)
    if (-not [IO.Directory]::Exists($directory)) {
        return , ([string[]]@())
    }

    # -Filter '*.ps1' also matches 8.3 short names such as 'x.ps1xml', so the extension is
    # checked again. Sorted ordinally: Get-ChildItem order and culture sorting vary.
    $files = @(Get-ChildItem -LiteralPath $directory -File -Recurse:$Recurse -Filter "*$Extension" |
        Where-Object { [string]::Equals($_.Extension, $Extension, [StringComparison]::OrdinalIgnoreCase) } |
        ForEach-Object { $_.FullName })
    $sorted = [string[]]$files
    [Array]::Sort($sorted, [StringComparer]::OrdinalIgnoreCase)
    return , $sorted
}

function Get-KaanRelativePath {
    param([string]$Path)
    return $Path.Substring($compileRoot.TrimEnd('\').Length).TrimStart('\')
}

function ConvertTo-KaanHereString {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [string]$Label
    )

    # A line that starts with '@ would end the single-quoted here-string and turn the rest of
    # the embedded text into code
    if ([regex]::IsMatch($Text, "(^|[\r\n])[ \t]*'@")) {
        throw "$Label icinde satir basinda '@ var; tek tirnakli here-string olarak gomulemez."
    }
    return "@'" + $newline + $Text + $newline + "'@"
}

function ConvertTo-KaanRawBundleLiteral {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text
    )

    # Deterministic, bijective escape so bundled scripts containing line-start '@ can live as
    # plain single-quoted here-strings (compressing ~3x better than Base64 in Release ZIP).
    $normalized = [regex]::Replace($Text, "`r?`n", $newline)
    $escaped = $normalized.Replace('<<KAAN_HS_AT>>', '<<KAAN_HS_AT_ESC>>')
    $escaped = [regex]::Replace($escaped, "(?m)^([ \t]*)'@", "`$1'<<KAAN_HS_AT>>")
    return "'RAW:' + @'" + $newline + $escaped + $newline + "'@"
}

function Optimize-KaanCompiledFunctionSource {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text
    )

    # Token-safe comment compaction: removes pure comment tokens (keeping #region, #endregion,
    # #requires, # Kaan, # --- markers) identically across WinPS 5.1 and PS 7+.
    $tokens = $null
    $parseErrors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$parseErrors)
    if (@($parseErrors).Count -gt 0 -or $null -eq $tokens) {
        return $Text
    }

    $stringKinds = @(
        [System.Management.Automation.Language.TokenKind]::StringLiteral,
        [System.Management.Automation.Language.TokenKind]::StringExpandable,
        [System.Management.Automation.Language.TokenKind]::HereStringLiteral,
        [System.Management.Automation.Language.TokenKind]::HereStringExpandable
    )
    $sb = New-Object System.Text.StringBuilder($Text.Length)
    $codeBuf = New-Object System.Text.StringBuilder
    $flushCode = {
        param([bool]$AtEof)
        if ($codeBuf.Length -gt 0) {
            $trailPattern = if ($AtEof) { '(?m)[ \t]+(?=\r?\n|$)' } else { '(?m)[ \t]+(?=\r?\n)' }
            $seg = [regex]::Replace($codeBuf.ToString(), $trailPattern, '')
            $seg = [regex]::Replace($seg, '(\r?\n){3,}', "$newline$newline")
            [void]$sb.Append($seg)
            $codeBuf.Length = 0
        }
    }
    $pos = 0
    foreach ($tok in $tokens) {
        if ($tok.Kind -eq [System.Management.Automation.Language.TokenKind]::Comment) {
            $ct = $tok.Text
            if ($ct -match '^(?i)#(region|endregion|requires| Kaan| ---)') { continue }
            $start = $tok.Extent.StartOffset
            $end = $tok.Extent.EndOffset
            if ($start -ge $pos) {
                [void]$codeBuf.Append($Text, $pos, $start - $pos)
                $pos = $end
            }
        } elseif ($stringKinds -contains $tok.Kind) {
            $start = $tok.Extent.StartOffset
            $end = $tok.Extent.EndOffset
            if ($start -ge $pos) {
                [void]$codeBuf.Append($Text, $pos, $start - $pos)
                & $flushCode $false
                [void]$sb.Append($Text, $start, $end - $start)
                $pos = $end
            }
        }
    }
    if ($pos -lt $Text.Length) {
        [void]$codeBuf.Append($Text, $pos, $Text.Length - $pos)
    }
    & $flushCode $true
    return $sb.ToString()
}

function Assert-KaanJsonText {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Text,

        [Parameter(Mandatory = $true)]
        [string]$Label
    )

    try {
        $parsed = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
    } catch {
        throw "$Label gecerli JSON degil: $($_.Exception.Message)"
    }
    if ($null -eq $parsed) {
        throw "$Label bos JSON."
    }
}

$temporaryPath = $null
$outputReplaced = $false
try {
    $buildVersion = [DateTime]::Now.ToString("yy.MM.dd", $invariantCulture)
    $isLocalCompile = -not [string]::Equals($env:GITHUB_ACTIONS, "true", [StringComparison]::OrdinalIgnoreCase)

    # --- 1-2. start.ps1 -------------------------------------------------------------------
    $startText = Read-KaanCompileInput -RelativePath "scripts\start.ps1"
    $startText = $startText.Replace('#{replaceme}', $buildVersion)
    $startText = $startText.Replace('#{islocalcompile}', $isLocalCompile.ToString().ToLowerInvariant())
    $mainText = Read-KaanCompileInput -RelativePath "scripts\main.ps1"

    # --- 3. functions ----------------------------------------------------------------------
    $functionPaths = Get-KaanCompileFileList -RelativeDirectory "functions" -Extension ".ps1" -Recurse
    if ($functionPaths.Count -eq 0) {
        throw "functions\ altinda derlenecek .ps1 dosyasi yok."
    }
    $functionTexts = New-Object System.Collections.Generic.List[string]
    foreach ($functionPath in $functionPaths) {
        $rawFnText = Read-KaanCompileInput -RelativePath (Get-KaanRelativePath $functionPath)
        $functionTexts.Add((Optimize-KaanCompiledFunctionSource -Text $rawFnText))
    }

    # --- 4. config -------------------------------------------------------------------------
    $configPaths = Get-KaanCompileFileList -RelativeDirectory "config" -Extension ".json"
    if ($configPaths.Count -eq 0) {
        throw "config\ altinda .json dosyasi yok."
    }
    $configBlocks = New-Object System.Collections.Generic.List[string]
    foreach ($configPath in $configPaths) {
        $relativeConfig = Get-KaanRelativePath $configPath
        $configName = [IO.Path]::GetFileNameWithoutExtension($configPath)
        if ($configName -cnotmatch '^[A-Za-z][A-Za-z0-9_]*$') {
            throw "$relativeConfig : dosya adi `$sync.configs.<ad> olarak kullanilamaz."
        }
        if ([string]::Equals($configName, "locales", [StringComparison]::OrdinalIgnoreCase)) {
            throw "$relativeConfig : 'locales' adi config\locales icin ayrilmistir."
        }
        $configText = Read-KaanCompileInput -RelativePath $relativeConfig
        Assert-KaanJsonText -Text $configText -Label $relativeConfig
        $configBlocks.Add("`$sync.configs.$configName = " + (ConvertTo-KaanHereString -Text $configText -Label $relativeConfig) + " | ConvertFrom-Json")
        if ([string]::Equals($configName, "kaanconfig", [StringComparison]::OrdinalIgnoreCase)) {
            $configBlocks.Add("`$sync.configs.crysisconfig = `$sync.configs.kaanconfig")
        } elseif ([string]::Equals($configName, "kaantweaks", [StringComparison]::OrdinalIgnoreCase)) {
            $configBlocks.Add("`$sync.configs.crysistweaks = `$sync.configs.kaantweaks")
        }
    }

    # --- 5. locales ------------------------------------------------------------------------
    $localePaths = Get-KaanCompileFileList -RelativeDirectory "config\locales" -Extension ".json"
    $localeBlocks = New-Object System.Collections.Generic.List[string]
    if ($localePaths.Count -gt 0) {
        # A PSObject, not a hashtable: readers look locales up through PSObject.Properties
        $localeBlocks.Add("`$sync.configs.locales = New-Object -TypeName psobject")
        foreach ($localePath in $localePaths) {
            $relativeLocale = Get-KaanRelativePath $localePath
            $localeName = [IO.Path]::GetFileNameWithoutExtension($localePath)
            if ($localeName -cnotmatch '^[A-Za-z]{2,3}(-[A-Za-z0-9]{2,8})*$') {
                throw "$relativeLocale : gecerli bir dil kodu degil."
            }
            $localeText = Read-KaanCompileInput -RelativePath $relativeLocale
            Assert-KaanJsonText -Text $localeText -Label $relativeLocale
            $localeBlocks.Add("Add-Member -InputObject `$sync.configs.locales -MemberType NoteProperty -Name '$localeName' -Value (" + (ConvertTo-KaanHereString -Text $localeText -Label $relativeLocale) + " | ConvertFrom-Json)")
        }
    }

    # --- 6. offline manifest ---------------------------------------------------------------
    $manifestText = Read-KaanCompileInput -RelativePath "assets\offline\manifest.json" -Optional
    if ($null -ne $manifestText) {
        Assert-KaanJsonText -Text $manifestText -Label "assets\offline\manifest.json"
    } else {
        Write-Warning "[Compile] assets\offline\manifest.json yok; Get-KaanAssetPath -Verify calisma aninda dosyayi arayacak."
    }

    # --- 7. helper scripts -----------------------------------------------------------------
    $bundleBlocks = New-Object System.Collections.Generic.List[string]
    foreach ($bundle in @(
            @{ Name = "DriverManager.ps1"; Path = "tools\DriverManager.ps1" })) {
        $bundlePath = [IO.Path]::Combine($compileRoot, $bundle.Path)
        if (-not [IO.File]::Exists($bundlePath)) {
            Write-Warning "[Compile] $($bundle.Path) yok; derlenmis paket onu kaynak agaci olmadan acamaz."
            continue
        }
        $bundleBytes = [IO.File]::ReadAllBytes($bundlePath)
        if ($bundleBytes.Length -eq 0) {
            throw "Girdi bos: $($bundle.Path)"
        }
        $bundleText = $readEncoding.GetString($bundleBytes).TrimStart([char]0xFEFF)
        if ($bundle.Name -eq "DriverManager.ps1") {
            $dmModDir = [IO.Path]::Combine($compileRoot, "tools\drivermanager")
            if ([IO.Directory]::Exists($dmModDir)) {
                $dmModPaths = Get-KaanCompileFileList -RelativeDirectory "tools\drivermanager" -Extension ".ps1"
                if ($dmModPaths.Count -gt 0) {
                    $dmMerged = New-Object System.Text.StringBuilder
                    foreach ($dmModPath in $dmModPaths) {
                        $modText = [IO.File]::ReadAllText($dmModPath, $readEncoding).TrimStart([char]0xFEFF)
                        [void]$dmMerged.Append($modText).Append($newline)
                    }
                    $bundleText = [regex]::Replace(
                        $bundleText,
                        '(?s)if\s*\(Test-Path\s+-LiteralPath\s+\$dmModulesDir\s+-PathType\s+Container\)\s*\{.*?# KAAN_DM_MODULES_END\s*\}\s*else\s*\{[^}]*\}',
                        { param($m) $null = $m; $dmMerged.ToString().TrimEnd() }
                    )
                    if ($bundleText -cmatch 'KAAN_DM_MODULES_BEGIN') {
                        throw "DriverManager.ps1 modul inline birlestirme basarisiz (KAAN_DM_MODULES_BEGIN kaldi)."
                    }
                    $bundleBytes = $writeEncoding.GetBytes($bundleText)
                }
            }
        }
        $bundleTokens = $null
        $bundleErrors = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput($bundleText, [ref]$bundleTokens, [ref]$bundleErrors)
        if (@($bundleErrors).Count -gt 0) {
            throw "$($bundle.Path) ayristirilamiyor: $(@($bundleErrors)[0].Message)"
        }
        # Deterministic RAW: here-string embedding (Resolve-KaanBundledScript still supports GZIP: and legacy plain Base64)
        $bundleLiteral = ConvertTo-KaanRawBundleLiteral -Text $bundleText
        $bundleBlocks.Add("`$sync.KaanEmbeddedScripts['$($bundle.Name)'] = $bundleLiteral")
    }

    # --- 8-9. XAML and autounattend --------------------------------------------------------
    $xamlBuilderPath = [IO.Path]::Combine($compileRoot, "tools\Build-KaanXaml.ps1")
    $xamlPartsDir = [IO.Path]::Combine($compileRoot, "xaml\parts")
    if ([IO.File]::Exists($xamlBuilderPath) -and [IO.Directory]::Exists($xamlPartsDir)) {
        & $xamlBuilderPath | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw "xaml\parts derleme basarisiz (Build-KaanXaml.ps1)."
        }
    }
    $xamlText = Read-KaanCompileInput -RelativePath "xaml\inputXML.xaml"
    $autounattendText = Read-KaanCompileInput -RelativePath "tools\autounattend.xml" -Optional

    # --- assemble --------------------------------------------------------------------------
    $localeCount = $localePaths.Count
    $stampHasher = [System.Security.Cryptography.SHA256]::Create()
    $stampSource = New-Object System.Text.StringBuilder
    try {
        foreach ($rel in @('Compile.ps1', 'scripts\start.ps1', 'scripts\main.ps1', 'xaml\inputXML.xaml', 'assets\offline\manifest.json', 'tools\DriverManager.ps1', 'tools\autounattend.xml')) {
            $full = [IO.Path]::Combine($compileRoot, $rel)
            if ([IO.File]::Exists($full)) {
                $fi = [IO.FileInfo]::new($full)
                [void]$stampSource.Append($rel).Append('|').Append($fi.Length).Append('|').Append($fi.LastWriteTimeUtc.Ticks).Append("`n")
            }
        }
        foreach ($p in @($functionPaths + $configPaths + $localePaths + (Get-KaanCompileFileList -RelativeDirectory "tools\drivermanager" -Extension ".ps1") + (Get-KaanCompileFileList -RelativeDirectory "xaml\parts" -Extension ".xamlfrag"))) {
            $fi = [IO.FileInfo]::new($p)
            [void]$stampSource.Append((Get-KaanRelativePath $p)).Append('|').Append($fi.Length).Append('|').Append($fi.LastWriteTimeUtc.Ticks).Append("`n")
        }
        $inputHashBytes = $stampHasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($stampSource.ToString()))
        $inputHash = ([BitConverter]::ToString($inputHashBytes).Replace('-', '')).Substring(0, 16)
    } finally {
        $stampHasher.Dispose()
    }

    $builder = New-Object System.Text.StringBuilder
    [void]$builder.Append(("# KaanCompileInputs: functions={0};config={1};locales={2}" -f $functionPaths.Count, $configPaths.Count, $localeCount)).Append($newline)
    [void]$builder.Append(("# KaanCompileHash: {0}" -f $inputHash)).Append($newline)
    [void]$builder.Append($startText).Append($newline)
    foreach ($functionText in $functionTexts) {
        [void]$builder.Append($functionText).Append($newline)
    }
    foreach ($configBlock in $configBlocks) {
        [void]$builder.Append($newline).Append($configBlock).Append($newline)
    }
    foreach ($localeBlock in $localeBlocks) {
        [void]$builder.Append($newline).Append($localeBlock).Append($newline)
    }
    if ($null -ne $manifestText) {
        [void]$builder.Append($newline).Append("`$sync.KaanOfflineManifest = ").Append((ConvertTo-KaanHereString -Text $manifestText -Label "assets\offline\manifest.json")).Append(" | ConvertFrom-Json").Append($newline)
    }
    [void]$builder.Append($newline).Append("`$sync.KaanEmbeddedScripts = @{}").Append($newline)
    foreach ($bundleBlock in $bundleBlocks) {
        [void]$builder.Append($bundleBlock).Append($newline)
    }
    [void]$builder.Append($newline).Append("`$inputXML = ").Append((ConvertTo-KaanHereString -Text $xamlText -Label "xaml\inputXML.xaml")).Append($newline)
    if ($null -ne $autounattendText) {
        [void]$builder.Append($newline).Append("`$WinUtilAutounattendXml = ").Append((ConvertTo-KaanHereString -Text $autounattendText -Label "tools\autounattend.xml")).Append($newline)
    }
    [void]$builder.Append($newline).Append($mainText)
    $compiledText = [regex]::Replace($builder.ToString(), "(?<!\r)\n", "`r`n")

    # --- the result has to parse before it may replace the previous build ------------------
    $compiledTokens = $null
    $compiledErrors = $null
    [void][System.Management.Automation.Language.Parser]::ParseInput($compiledText, [ref]$compiledTokens, [ref]$compiledErrors)
    if (@($compiledErrors).Count -gt 0) {
        $firstErrors = @($compiledErrors | Select-Object -First 5 | ForEach-Object { "satir $($_.Extent.StartLineNumber): $($_.Message)" })
        throw "Derlenen betik ayristirilamiyor ($(@($compiledErrors).Count) hata): $($firstErrors -join ' | ')"
    }

    # --- write -----------------------------------------------------------------------------
    $outputDirectory = [IO.Path]::Combine($compileRoot, "output")
    [void][IO.Directory]::CreateDirectory($outputDirectory)
    $outputPath = [IO.Path]::Combine($outputDirectory, "KaanUtil.ps1")
    $temporaryPath = $outputPath + ".tmp"
    [IO.File]::WriteAllText($temporaryPath, $compiledText, $writeEncoding)
    if ([IO.File]::Exists($outputPath)) {
        # One filesystem operation, not Copy(overwrite): that truncates the target first, so an
        # interruption (power loss, killed process, full disk) could leave a half-written
        # KaanUtil.ps1 that is newer than every input and is therefore never rebuilt. The backup
        # name is [NullString]::Value, not $null: PowerShell passes $null to a string parameter
        # as "", and an empty backup path is rejected.
        try {
            [IO.File]::Replace($temporaryPath, $outputPath, [NullString]::Value)
        } catch [System.IO.IOException] {
            # Volumes without ReplaceFile support (some removable file systems) report an I/O
            # error. Move-over by renaming the old build aside; a target that is merely in use
            # fails here again, with the previous build still in place.
            $previousBuild = $outputPath + ".bak"
            if ([IO.File]::Exists($previousBuild)) { [IO.File]::Delete($previousBuild) }
            [IO.File]::Move($outputPath, $previousBuild)
            try {
                [IO.File]::Move($temporaryPath, $outputPath)
            } catch {
                [IO.File]::Move($previousBuild, $outputPath)
                throw
            }
            [IO.File]::Delete($previousBuild)
        }
        $outputReplaced = $true
    } else {
        [IO.File]::Move($temporaryPath, $outputPath)
        $outputReplaced = $true
    }

    if ($Release -or -not $isLocalCompile) {
        $hasher = [System.Security.Cryptography.SHA256]::Create()
        try {
            $outputHash = [BitConverter]::ToString($hasher.ComputeHash([IO.File]::ReadAllBytes($outputPath))).Replace("-", "")
        } finally {
            $hasher.Dispose()
        }
        $checksumText = "# KaanUtil Release Integrity Hashes (SHA-256)" + $newline +
            "# Version: $buildVersion" + $newline + $newline +
            "$outputHash  KaanUtil.ps1" + $newline
        [IO.File]::WriteAllText([IO.Path]::Combine($outputDirectory, "release-checksums.txt"), $checksumText, $readEncoding)

        $zipManifestLines = New-Object System.Collections.Generic.List[string]
        $zipManifestLines.Add("# KaanUtil Release Archive Integrity Hashes (SHA-256)")
        $zipManifestLines.Add("# Version: $buildVersion")
        $zipManifestLines.Add("")
        $zipManifestLines.Add("$outputHash  KaanUtil.ps1")
        foreach ($zipName in @("KaanUtil_Release.zip", "KaanUtil_Offline_Assets.zip")) {
            $zipFull = [IO.Path]::Combine($outputDirectory, $zipName)
            if ([IO.File]::Exists($zipFull)) {
                $zh = (Get-FileHash -LiteralPath $zipFull -Algorithm SHA256).Hash.ToUpperInvariant()
                $zipManifestLines.Add("$zh  $zipName")
            }
        }
        [IO.File]::WriteAllText([IO.Path]::Combine($outputDirectory, "release-zip-checksums.txt"), (($zipManifestLines -join $newline) + $newline), $readEncoding)
    }
} catch {
    Write-Host "[Compile] HATA: $($_.Exception.Message)" -ForegroundColor Red
    # A target locked by antivirus or marked read-only fails the copy; the 2.8 MB .tmp must not
    # stay behind as an untracked file
    if ($temporaryPath -and [IO.File]::Exists($temporaryPath)) {
        try {
            [IO.File]::Delete($temporaryPath)
        } catch {
            Write-Host "[Compile] Gecici dosya silinemedi: $temporaryPath" -ForegroundColor Red
        }
    }
    if ($outputReplaced) {
        Write-Host "[Compile] output\KaanUtil.ps1 yazildi, ancak sonraki adim basarisiz oldu." -ForegroundColor Red
    } else {
        Write-Host "[Compile] output\KaanUtil.ps1 degistirilmedi." -ForegroundColor Red
    }
    exit 1
}

Write-Host ("[Compile] output\KaanUtil.ps1 derlendi (UTF-8 BOM): {0} fonksiyon dosyasi, {1} config, {2} dil dosyasi." -f $functionPaths.Count, $configPaths.Count, $localeCount) -ForegroundColor Green

if ($Run) {
    # The build's 'Stop' preference must not leak into the application it starts
    $ErrorActionPreference = 'Continue'
    & $outputPath
} else {
    # Failure exits 1; success must say 0 too, or a caller in the same session reads whatever
    # $LASTEXITCODE an earlier command left behind
    exit 0
}
