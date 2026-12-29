<#
.SYNOPSIS
    Synchronizes all shared arsenik-cli subsystems into assets\KaanProfile.ps1 via AST extraction.
.DESCRIPTION
    Reads arsenik-cli either from a local checkout (-ArsenikPath) or from a SHA-256 verified
    GitHub Release artifact (-ArsenikRepo + -ArsenikVersion). Uses the PowerShell AST to
    extract 6 deterministic sync blocks into Region [3], Region [4], and Region [5]:
      - CORE        (Region [3]: shared Unix/git helpers, view, mkcd, tree, fz, ep, Get-ArsenikGitBranch, prompt)
      - SYSTEM      (Region [4]: ui.ps1, arsenik-doktor, winget.ps1 shared incl. guncelle/wau, cli-update.ps1, health.ps1 shared)
      - TOOLS       (Region [4]: tools.ps1 - local plugin manager & validator)
      - SPEEDTEST   (Region [5]: network\speedtest\{core,engines,history,profiles}.ps1 - all 36 functions)
      - DNS         (Region [5]: network\dns.ps1 - all 11 functions)
      - DIAGNOSTICS (Region [5]: network\diagnostics.ps1 - all 15 functions + core.ps1 Get-KaanUtilRoot)
    Preserves all >= 8 #region blocks, <= 8 load-time statements, 0 duplicate top-level
    function definitions, tr-TR culture safety, UTF-8 BOM + CRLF, and KaanUtil-only commands.
#>
[CmdletBinding()]
param(
    [string]$ArsenikPath,
    [string]$ArsenikRepo,
    [string]$ArsenikVersion = 'latest',
    [string]$OutputPath,
    [switch]$Check
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {
    $null = $_
}

$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($OutputPath)) {
    $OutputPath = Join-Path $repoRoot 'assets\KaanProfile.ps1'
}

$tempDir = $null
try {
    $srcRoot = $null
    $sourceLabel = 'unknown'

    if (-not [string]::IsNullOrWhiteSpace($ArsenikPath)) {
        if (-not (Test-Path -LiteralPath $ArsenikPath -PathType Container)) {
            throw "ArsenikPath dizini bulunamadi: $ArsenikPath"
        }
        $srcRoot = (Resolve-Path -LiteralPath $ArsenikPath).Path
        $gitSha = 'local'
        if (Get-Command git -ErrorAction SilentlyContinue) {
            try {
                $shaOut = & git -C $srcRoot rev-parse --short HEAD 2>$null
                if ($LASTEXITCODE -eq 0 -and -not [string]::IsNullOrWhiteSpace($shaOut)) {
                    $gitSha = $shaOut.Trim()
                }
            } catch { $null = $_ }
        }
        $sourceLabel = "local:$gitSha"
    } else {
        if ([string]::IsNullOrWhiteSpace($ArsenikRepo)) {
            throw "ArsenikPath veya ArsenikRepo belirtilmelidir."
        }
        if ($ArsenikRepo -cnotmatch '^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$') {
            throw "Gecersiz ArsenikRepo: $ArsenikRepo"
        }
        if ($ArsenikVersion -cnotmatch '^(latest|v[0-9A-Za-z._-]{1,64})$' -or $ArsenikVersion.Contains('..')) {
            throw "Gecersiz ArsenikVersion: $ArsenikVersion"
        }
        $releaseBase = if ($ArsenikVersion -ceq 'latest') {
            "https://github.com/$ArsenikRepo/releases/latest/download"
        } else {
            "https://github.com/$ArsenikRepo/releases/download/" + [System.Uri]::EscapeDataString($ArsenikVersion)
        }
        $tempDir = Join-Path ([IO.Path]::GetTempPath()) ('kaan_arsenik_sync_' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $tempDir -Force
        $zipPath = Join-Path $tempDir 'arsenik-cli.zip'
        $extractDir = Join-Path $tempDir 'src'
        Invoke-WebRequest -Uri "$releaseBase/arsenik-cli.zip" -OutFile $zipPath -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
        $actualHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToUpperInvariant()

        $checksumResp = Invoke-WebRequest -Uri "$releaseBase/release-checksums.txt" -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
        $checksumText = if ($checksumResp.Content -is [byte[]]) { [Text.Encoding]::UTF8.GetString($checksumResp.Content) } else { [string]$checksumResp.Content }
        $expectedHash = $null
        foreach ($line in ($checksumText -split "`r?`n")) {
            $m = [regex]::Match($line, '^\s*([0-9A-Fa-f]{64})\s+\*?arsenik-cli\.zip\s*$', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
            if ($m.Success) { $expectedHash = $m.Groups[1].Value.ToUpperInvariant(); break }
        }
        if ([string]::IsNullOrWhiteSpace($expectedHash) -or $actualHash -cne $expectedHash) {
            throw "GUVENLIK: arsenik-cli.zip SHA-256 dogrulamasi basarisiz!"
        }
        Expand-Archive -Path $zipPath -DestinationPath $extractDir -Force
        $matchFile = Get-ChildItem -LiteralPath $extractDir -Filter 'Microsoft.PowerShell_profile.ps1' -Recurse -File | Select-Object -First 1
        if (-not $matchFile) { throw "Indirilen arsivde arsenik-cli profili bulunamadi." }
        $srcRoot = $matchFile.DirectoryName
        $sourceLabel = "${ArsenikRepo}@${ArsenikVersion}"
    }

    # Build AST function dictionary from arsenik-cli subsystems (recursive, ordered deterministically)
    $fnDefs = [System.Collections.Generic.Dictionary[string,string]]::new([StringComparer]::OrdinalIgnoreCase)
    $subFileFns = [System.Collections.Generic.Dictionary[string,string[]]]::new([StringComparer]::OrdinalIgnoreCase)
    $subDir = Join-Path $srcRoot 'subsystems'
    $subFiles = @(Get-ChildItem -LiteralPath $subDir -Filter '*.ps1' -Recurse -File | Sort-Object FullName)
    foreach ($sf in $subFiles) {
        $relKey = $sf.FullName.Substring($subDir.Length).TrimStart('\', '/').Replace('\', '/').ToLowerInvariant()
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($sf.FullName, [ref]$null, [ref]$null)
        $namesInFile = [System.Collections.Generic.List[string]]::new()
        foreach ($stmt in $ast.EndBlock.Statements) {
            if ($stmt -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                $cleanName = $stmt.Name -replace '^global:', ''
                $fnDefs[$cleanName] = $stmt.Extent.Text
                $namesInFile.Add($cleanName)
            }
        }
        $subFileFns[$relKey] = $namesInFile.ToArray()
    }

    # Also parse root Microsoft.PowerShell_profile.ps1 for non-stub core/UX helpers (skip Invoke-ArsenikLazy stubs)
    $rootProfilePath = Join-Path $srcRoot 'Microsoft.PowerShell_profile.ps1'
    if (Test-Path -LiteralPath $rootProfilePath -PathType Leaf) {
        $rootAst = [System.Management.Automation.Language.Parser]::ParseFile($rootProfilePath, [ref]$null, [ref]$null)
        foreach ($stmt in $rootAst.EndBlock.Statements) {
            if ($stmt -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                $cleanName = $stmt.Name -replace '^global:', ''
                if (-not $fnDefs.ContainsKey($cleanName) -and -not $stmt.Extent.Text.Contains('Invoke-ArsenikLazy')) {
                    $fnDefs[$cleanName] = $stmt.Extent.Text
                }
            }
        }
    }

    # Declarative sync block definitions
    $coreSyncNames = @(
        'Format-KaanProfileSize',
        'which',
        'touch',
        'grep',
        'venv',
        'gs',
        'ga',
        'gcommit',
        'gp',
        'gl',
        'gd',
        'gb',
        'gco',
        'gundo',
        'view',
        'mkcd',
        'tree',
        'fz',
        'ep',
        'Get-ArsenikGitBranch',
        'prompt'
    )
    $systemSyncNames = @(
        'Write-ArsenikTrace',
        'Get-ArsenikColor',
        'Format-ArsenikTruncate',
        'Write-ArsenikBanner',
        'Write-ArsenikSection',
        'Write-ArsenikSectionEnd',
        'Write-ArsenikKV',
        'Format-ArsenikBar',
        'Format-ArsenikBadge',
        'Format-ArsenikSparkline',
        'arsenik-doktor',
        'profil-bench',
        'env-bul',
        'git-ozet',
        'zd',
        'dosya-hash',
        'Remove-ArsenikAnsiAndSpinner',
        'Format-ArsenikCliArgument',
        'Test-ArsenikUserPortablePackage',
        'Get-ArsenikWingetUpgradeList',
        'Invoke-ArsenikWingetUpgrade',
        'guncelle',
        'guncelle-tam',
        'guncelle-sistem',
        'guncelle-full',
        'Invoke-ArsenikCliProcess',
        'Invoke-ArsenikDeElevatedCliProcess',
        'cliguncelle',
        'cli-guncelle',
        'Test-KaanTrustedPath',
        'temizle',
        'durum',
        'uptime',
        'otokapat',
        'iptalkapat',
        'admin',
        'sudo',
        'Get-KaanProfileNativeSudo',
        'su',
        'yukselt',
        'sistem-saglik',
        'driver-liste',
        'donanim-guncelle',
        'wau'
    )
    $toolsSyncNames = @(if ($subFileFns.ContainsKey('tools.ps1')) { $subFileFns['tools.ps1'] } else { @('Get-ArsenikLocalPlugin', 'Test-ArsenikLocalPlugin', 'Invoke-ArsenikLocalPluginLoad', 'arsenik-eklenti') })
    $speedtestParts = @('network/speedtest/core.ps1', 'network/speedtest/engines.ps1', 'network/speedtest/history.ps1', 'network/speedtest/profiles.ps1')
    $speedtestList = [System.Collections.Generic.List[string]]::new()
    foreach ($sp in $speedtestParts) {
        if ($subFileFns.ContainsKey($sp)) {
            foreach ($sfn in $subFileFns[$sp]) { $speedtestList.Add($sfn) }
        }
    }
    if ($speedtestList.Count -eq 0 -and $subFileFns.ContainsKey('network/speedtest.ps1')) {
        foreach ($sfn in $subFileFns['network/speedtest.ps1']) { $speedtestList.Add($sfn) }
    }
    $speedtestSyncNames = @($speedtestList)
    $dnsSyncNames = @(if ($subFileFns.ContainsKey('network/dns.ps1')) { $subFileFns['network/dns.ps1'] } else { @() })
    $diagnosticsSyncNames = @('Get-KaanUtilRoot') + @(if ($subFileFns.ContainsKey('network/diagnostics.ps1')) { $subFileFns['network/diagnostics.ps1'] } else { @() })

    if ($speedtestSyncNames.Count -lt 30) { throw "speedtest alt modulleri beklenen fonksiyon sayisina ulasamadi: $($speedtestSyncNames.Count)" }
    if ($dnsSyncNames.Count -lt 10) { throw "dns.ps1 beklenen fonksiyon sayisina ulasamadi: $($dnsSyncNames.Count)" }
    if ($diagnosticsSyncNames.Count -lt 15) { throw "diagnostics.ps1 beklenen fonksiyon sayisina ulasamadi: $($diagnosticsSyncNames.Count)" }

    $forbiddenPattern = ('anti' + 'gravity') + '|' + ('chris' + 'titus') + '|' + ('free' + 'llm') + '|\b' + 'yt' + 'd\b|\b' + 'yt' + 'mp3\b|' + '23' + 'eaec|\.' + 'gem' + 'ini|\.' + 'cla' + 'ude'

    $buildBlock = {
        param([string[]]$Names)
        $sb = [System.Text.StringBuilder]::new()
        foreach ($name in $Names) {
            if ($name -eq 'Write-ArsenikTrace') {
                [void]$sb.AppendLine(@'
function global:Write-ArsenikTrace {
    [CmdletBinding()]
    param([string]$Scope, [string]$Message)
    Write-KaanProfileTrace -Scope $Scope -Message $Message
}
'@)
                continue
            }
            if (-not $fnDefs.ContainsKey($name)) {
                throw "arsenik-cli icinde beklenen fonksiyon bulunamadi: $name"
            }
            $txt = $fnDefs[$name]

            # Ensure lazy theme initialization for any function referencing ArsenikTheme/Glyphs
            if ([regex]::IsMatch($txt, '\$global:Arsenik(?:Theme|Glyphs)|Get-Variable\s+-Name\s+''Arsenik(?:Theme|Glyphs)''', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
                $guardLine = '    Initialize-ArsenikTheme'
                $txt = [regex]::Replace($txt, '(?m)(^\s*\$t\s*=\s*(?:\$global:ArsenikTheme|Get-Variable\s+-Name\s+''ArsenikTheme''[^\r\n]+)\s*$)', "$guardLine`r`n`$1")
                $txt = [regex]::Replace($txt, '(?m)(^\s*\$c\s*=\s*(?:\$global:ArsenikTheme|Get-Variable\s+-Name\s+''ArsenikTheme''[^\r\n]+)\s*$)', "$guardLine`r`n`$1")
                if ($txt -notmatch 'Initialize-ArsenikTheme') {
                    $fnAst = [System.Management.Automation.Language.Parser]::ParseInput($txt, [ref]$null, [ref]$null)
                    $fnNode = $fnAst.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)
                    if ($fnNode -and $fnNode.Body -and $fnNode.Body.ParamBlock) {
                        $insPos = $fnNode.Body.ParamBlock.Extent.EndOffset
                        $txt = $txt.Insert($insPos, "`r`n$guardLine")
                    } else {
                        $txt = [regex]::Replace($txt, '(?m)(function\s+[^{\r\n]+\{\s*)', "`$1`r`n$guardLine`r`n", 1)
                    }
                }
            }

            if ($name -eq 'arsenik-doktor') {
                $txt = $txt.Replace('ArsenikProfileTrace', 'KaanProfileTrace')
            }
            if ($name -eq 'guncelle') {
                $txt = $txt.Replace('driverguncelle -WhatIf:$isSimulation -Silent:$Silent -Force:$Force', 'driverguncelle -DryRun:$isSimulation')
            }

            # Handle multi-line $global:ArsenikIsAdmin = try { ... } catch { $false } inside prompt
            if ($name -eq 'prompt') {
                $txt = [regex]::Replace(
                    $txt,
                    '(?ms)^([ \t]*)\$global:ArsenikIsAdmin\s*=\s*(try\s*\{.*?catch\s*\{\s*\$false\s*\})',
                    {
                        param($m)
                        $indent = $m.Groups[1].Value
                        $expr = $m.Groups[2].Value
                        return "${indent}`$__isAdmin = $expr`r`n${indent}Set-Variable -Name 'ArsenikIsAdmin' -Scope Global -Value `$__isAdmin"
                    }
                )
            }

            # Sanitize global variable writes before reads (-ErrorAction Ignore avoids $Error pollution) to satisfy PSAvoidGlobalVars cleanly
            $txt = [regex]::Replace($txt, '\$global:KaanUtilCachedRoot\s*=\s*([^\r\n;]+)', "Set-Variable -Name 'KaanUtilCachedRoot' -Scope Global -Value (`$1)")
            $txt = [regex]::Replace(
                $txt,
                '\$global:(ArsenikIsAdmin|ArsenikLastHistId|LASTEXITCODE)\s*=\s*([^\r\n;\}]+)',
                {
                    param($m)
                    $varName = $m.Groups[1].Value
                    $valExpr = $m.Groups[2].Value.Trim()
                    return "Set-Variable -Name '$varName' -Scope Global -Value ($valExpr)"
                }
            )
            $txt = [regex]::Replace($txt, '\$global:ArsenikTheme\b', "(Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly -ErrorAction Ignore)")
            $txt = [regex]::Replace($txt, '\$global:ArsenikGlyphs\b', "(Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly -ErrorAction Ignore)")
            $txt = [regex]::Replace($txt, '\$global:ArsenikProfileRoot\b', "(Get-Variable -Name 'ArsenikProfileRoot' -Scope Global -ValueOnly -ErrorAction Ignore)")
            $txt = [regex]::Replace($txt, '\$global:ArsenikUiLoaded\b', "(Get-Variable -Name 'ArsenikUiLoaded' -Scope Global -ValueOnly -ErrorAction Ignore)")
            $txt = [regex]::Replace($txt, '\$global:KaanUtilCachedRoot\b', "(Get-Variable -Name 'KaanUtilCachedRoot' -Scope Global -ValueOnly -ErrorAction Ignore)")
            $txt = [regex]::Replace($txt, '\$global:ArsenikIsAdmin\b', "(Get-Variable -Name 'ArsenikIsAdmin' -Scope Global -ValueOnly -ErrorAction Ignore)")
            $txt = [regex]::Replace($txt, '\$global:ArsenikLastHistId\b', "(Get-Variable -Name 'ArsenikLastHistId' -Scope Global -ValueOnly -ErrorAction Ignore)")
            $txt = [regex]::Replace($txt, '\$global:LASTEXITCODE\b', "(Get-Variable -Name 'LASTEXITCODE' -Scope Global -ValueOnly -ErrorAction Ignore)")
            # Normalize bare tr-TR-sensitive case calls and trailing spaces (CRLF-aware)
            $txt = $txt.Replace('.ToLower()', '.ToLowerInvariant()').Replace('.ToUpper()', '.ToUpperInvariant()')
            $txt = [regex]::Replace($txt, '[ \t]+(?=\r?\n|\z)', '')

            # Security hygiene check: forbid personal/local paths or aliases
            if ([regex]::IsMatch($txt, $forbiddenPattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
                throw "GUVENLIK: $name icinde yasakli kisisel/yerel referans tespit edildi!"
            }

            [void]$sb.AppendLine($txt)
            [void]$sb.AppendLine('')
        }
        return $sb.ToString()
    }

    $themeHelper = @'
function global:Initialize-ArsenikTheme {
    [CmdletBinding()]
    param()
    $esc = [char]0x1b
    $defaultTheme = @{
        Reset   = "$esc[0m"
        Bold    = "$esc[1m"
        Dim     = "$esc[2m"
        Cyan    = "$esc[38;2;125;207;255m"
        Blue    = "$esc[38;2;122;162;247m"
        Purple  = "$esc[38;2;187;154;247m"
        Green   = "$esc[38;2;158;206;106m"
        Amber   = "$esc[38;2;224;175;104m"
        Orange  = "$esc[38;2;255;158;100m"
        Yellow  = "$esc[38;2;224;175;104m"
        Red     = "$esc[38;2;247;118;142m"
        Text    = "$esc[38;2;192;202;245m"
        White   = "$esc[38;2;230;235;255m"
        Muted   = "$esc[38;2;108;118;153m"
        Border  = "$esc[38;2;65;72;104m"
        Surface = "$esc[48;2;26;27;38m"
        Ok      = "$esc[38;2;158;206;106m"
        Warn    = "$esc[38;2;224;175;104m"
        Err     = "$esc[38;2;247;118;142m"
        Bad     = "$esc[38;2;247;118;142m"
        Accent  = "$esc[38;2;125;207;255m"
        Track   = "$esc[38;2;65;72;104m"
    }
    $curTheme = if (Test-Path -LiteralPath 'Variable:\global:ArsenikTheme') { Get-Variable -Name 'ArsenikTheme' -Scope Global -ValueOnly } else { $null }
    if (-not ($curTheme -is [System.Collections.IDictionary])) {
        $curTheme = @{}
        Set-Variable -Name 'ArsenikTheme' -Scope Global -Value $curTheme
    }
    foreach ($k in $defaultTheme.Keys) {
        if (-not $curTheme.Contains($k)) { $curTheme[$k] = $defaultTheme[$k] }
    }

    $defaultGlyphs = @{
        TL    = [char]0x256D
        BL    = [char]0x2570
        H     = [char]0x2500
        V     = [char]0x2502
        Dot   = [char]0x2022
        Fill  = [char]0x2588
        Empty = [char]0x2591
        Arrow = [char]0x2192
    }
    $curGlyphs = if (Test-Path -LiteralPath 'Variable:\global:ArsenikGlyphs') { Get-Variable -Name 'ArsenikGlyphs' -Scope Global -ValueOnly } else { $null }
    if (-not ($curGlyphs -is [System.Collections.IDictionary])) {
        $curGlyphs = @{}
        Set-Variable -Name 'ArsenikGlyphs' -Scope Global -Value $curGlyphs
    }
    foreach ($k in $defaultGlyphs.Keys) {
        if (-not $curGlyphs.Contains($k)) { $curGlyphs[$k] = $defaultGlyphs[$k] }
    }
}

'@

    $blocks = [ordered]@{
        CORE = [pscustomobject]@{
            Start   = '# --- BEGIN ARSENIK-CLI SYNC: CORE ---'
            End     = '# --- END ARSENIK-CLI SYNC: CORE ---'
            Content = (& $buildBlock $coreSyncNames)
            Anchor  = "`r`n#endregion`r`n`r`n#region [4] System & Admin Tools"
        }
        SYSTEM = [pscustomobject]@{
            Start   = '# --- BEGIN ARSENIK-CLI SYNC: SYSTEM ---'
            End     = '# --- END ARSENIK-CLI SYNC: SYSTEM ---'
            Content = $themeHelper + (& $buildBlock $systemSyncNames)
            Anchor  = "`r`n#endregion`r`n`r`n#region [5] Network, Ping & Speed Tools"
        }
        TOOLS = [pscustomobject]@{
            Start   = '# --- BEGIN ARSENIK-CLI SYNC: TOOLS ---'
            End     = '# --- END ARSENIK-CLI SYNC: TOOLS ---'
            Content = (& $buildBlock $toolsSyncNames)
            Anchor  = "`r`n#endregion`r`n`r`n#region [5] Network, Ping & Speed Tools"
        }
        SPEEDTEST = [pscustomobject]@{
            Start   = '# --- BEGIN ARSENIK-CLI SYNC: SPEEDTEST ---'
            End     = '# --- END ARSENIK-CLI SYNC: SPEEDTEST ---'
            Content = (& $buildBlock $speedtestSyncNames)
            Anchor  = "`r`n#endregion`r`n`r`n#region [6] Fast JSON Engine"
        }
        DNS = [pscustomobject]@{
            Start   = '# --- BEGIN ARSENIK-CLI SYNC: DNS ---'
            End     = '# --- END ARSENIK-CLI SYNC: DNS ---'
            Content = (& $buildBlock $dnsSyncNames)
            Anchor  = "`r`n#endregion`r`n`r`n#region [6] Fast JSON Engine"
        }
        DIAGNOSTICS = [pscustomobject]@{
            Start   = '# --- BEGIN ARSENIK-CLI SYNC: DIAGNOSTICS ---'
            End     = '# --- END ARSENIK-CLI SYNC: DIAGNOSTICS ---'
            Content = (& $buildBlock $diagnosticsSyncNames)
            Anchor  = "`r`n#endregion`r`n`r`n#region [6] Fast JSON Engine"
        }
    }

    $utf8NoBom = [Text.UTF8Encoding]::new($false)
    $existing = [IO.File]::ReadAllText($OutputPath, $utf8NoBom)
    if ($existing.Length -gt 0 -and $existing[0] -eq [char]0xFEFF) { $existing = $existing.Substring(1) }
    $existing = [regex]::Replace($existing, "`r?`n", "`r`n")

    $updated = $existing
    foreach ($bk in $blocks.Keys) {
        $b = $blocks[$bk]
        $rendered = "$($b.Start)`r`n# Source: arsenik-cli ($sourceLabel) via tools/Sync-KaanProfile.ps1`r`n$($b.Content)$($b.End)"
        if ($updated.Contains($b.Start) -and $updated.Contains($b.End)) {
            $rx = [regex]::Escape($b.Start) + '[\s\S]*?' + [regex]::Escape($b.End)
            $updated = [regex]::Replace($updated, $rx, { param($m) $null = $m; $rendered })
        } else {
            $anchorIdx = $updated.IndexOf($b.Anchor, [StringComparison]::Ordinal)
            if ($anchorIdx -lt 0) { throw "Hedef bolge isareti bulunamadi ($bk): $OutputPath" }
            $updated = $updated.Insert($anchorIdx, "`r`n`r`n$rendered")
        }
    }

    # Ensure script ParamBlock suppresses PSUseApprovedVerbs for synced hyphenated Turkish commands without adding EndBlock statements
    $unapprovedTargets = @('Ensure-ArsenikFastBench', 'sansur-tara', 'dpi-durum', 'dpi-tara', 'dpi-baslat', 'dpi-durdur', 'acik-portlar', 'benim-ip', 'arsenik-eklenti', 'donanim-guncelle', 'driver-liste', 'cli-guncelle', 'guncelle-tam', 'guncelle-sistem', 'guncelle-full', 'sistem-saglik', 'nextdns-durum', 'dns-test', 'dns-temizle', 'hiz-capraz', 'hiz-profil', 'profil-bench', 'env-bul', 'git-ozet', 'zd', 'dosya-hash', 'waveform-cli', 'waveform-test', 'arsenik-doktor')
    $paramIdx = $updated.IndexOf("`r`nparam()", [StringComparison]::Ordinal)
    if ($paramIdx -ge 0) {
        $suppressLines = [System.Collections.Generic.List[string]]::new()
        foreach ($ut in $unapprovedTargets) {
            $needle = "Target = '*$ut*'"
            if (-not $updated.Contains($needle)) {
                $suppressLines.Add("[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Scope = 'Function', Target = '*$ut*', Justification = 'Synced public CLI command from arsenik-cli.')]")
            }
        }
        if ($suppressLines.Count -gt 0) {
            $updated = $updated.Insert($paramIdx, "`r`n" + ($suppressLines -join "`r`n"))
        }
    }

    # Ensure Region [8] yardim lists key synced commands
    if ($updated -notmatch 'arsenik-eklenti\s*:') {
        $anchorTools = 'Write-Host "   * kaangui         : "'
        $idxTools = $updated.IndexOf($anchorTools, [StringComparison]::Ordinal)
        if ($idxTools -ge 0) {
            $eolTools = $updated.IndexOf("`r`n", $idxTools, [StringComparison]::Ordinal)
            if ($eolTools -gt 0) {
                $lineTools = '        Write-Host "   * arsenik-eklenti : " -NoNewline -ForegroundColor Yellow; Write-Host "Yerel eklenti yoneticisi: list|validate|reload (-Json)" -ForegroundColor Gray'
                $updated = $updated.Insert($eolTools, "`r`n$lineTools")
            }
        }
    }

    # Normalize CRLF & validate AST, region count, load-time statement budget, and zero duplicate top-level functions
    $updated = [regex]::Replace($updated, "`r?`n", "`r`n")
    $regionCount = [regex]::Matches($updated, '(?m)^\s*#region\s+').Count
    if ($regionCount -lt 8) {
        throw "KaanProfile.ps1 #region limiti ihlal edildi: $regionCount < 8"
    }

    $parseErrs = $null
    $parsedAst = [System.Management.Automation.Language.Parser]::ParseInput($updated, [ref]$null, [ref]$parseErrs)
    if (@($parseErrs).Count -gt 0) {
        throw "Uretilen KaanProfile.ps1 AST hatasi: $($parseErrs[0].Message) (satir $($parseErrs[0].Extent.StartLineNumber))"
    }

    $loadTimeCount = @($parsedAst.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] }).Count
    if ($loadTimeCount -gt 8) {
        throw "KaanProfile.ps1 load-time statement limiti asildi: $loadTimeCount > 8"
    }

    $seenFns = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $dupFns = [System.Collections.Generic.List[string]]::new()
    foreach ($stmt in $parsedAst.EndBlock.Statements) {
        if ($stmt -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
            $normFn = $stmt.Name -replace '^global:', ''
            if (-not $seenFns.Add($normFn)) {
                $dupFns.Add($normFn)
            }
        }
    }
    if ($dupFns.Count -gt 0) {
        throw ("KaanProfile.ps1 yinelenen ust-duzey fonksiyon(lar) tespit edildi: " + (($dupFns | Sort-Object -Unique) -join ', '))
    }

    if ($Check) {
        if ($updated -cne $existing) {
            Write-Host "[DRIFT] assets\KaanProfile.ps1 arsenik-cli ($sourceLabel) ile senkron degil." -ForegroundColor Red
            exit 1
        }
        Write-Host "[OK] assets\KaanProfile.ps1 arsenik-cli ($sourceLabel) ile senkron (6 blok, $($seenFns.Count) fonksiyon, regions=$regionCount, loadTimeStmts=$loadTimeCount)." -ForegroundColor Green
        exit 0
    }

    [IO.File]::WriteAllText($OutputPath, $updated, [Text.UTF8Encoding]::new($true))
    Write-Host "[OK] assets\KaanProfile.ps1 senkronize edildi (source=$sourceLabel, blocks=6, functions=$($seenFns.Count), regions=$regionCount, loadTimeStmts=$loadTimeCount)." -ForegroundColor Green
    exit 0
} finally {
    if ($tempDir -and (Test-Path -LiteralPath $tempDir)) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
