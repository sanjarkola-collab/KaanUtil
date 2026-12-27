<#
.SYNOPSIS
    Synchronizes prioritized arsenik-cli commands and UI helpers into assets\KaanProfile.ps1.
.DESCRIPTION
    Reads arsenik-cli either from a local checkout (-ArsenikPath) or from a SHA-256 verified
    GitHub Release artifact (-ArsenikRepo + -ArsenikVersion). Uses the PowerShell AST to
    extract only the target functions into a marked sync block inside Region [4] / [5] while
    preserving all 8 regions, load-time statement budget (<= 8), tr-TR culture safety, and
    KaanUtil-specific commands.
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

    # Build AST function dictionary from arsenik-cli subsystems (recursive)
    $fnDefs = [System.Collections.Generic.Dictionary[string,string]]::new([StringComparer]::OrdinalIgnoreCase)
    $subDir = Join-Path $srcRoot 'subsystems'
    $subFiles = @(Get-ChildItem -LiteralPath $subDir -Filter '*.ps1' -Recurse -File | Sort-Object FullName)
    foreach ($sf in $subFiles) {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($sf.FullName, [ref]$null, [ref]$null)
        foreach ($stmt in $ast.EndBlock.Statements) {
            if ($stmt -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                $cleanName = $stmt.Name -replace '^global:', ''
                $fnDefs[$cleanName] = $stmt.Extent.Text
            }
        }
    }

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
        'Remove-ArsenikAnsiAndSpinner',
        'Format-ArsenikCliArgument',
        'Test-ArsenikUserPortablePackage',
        'Get-ArsenikWingetUpgradeList',
        'Invoke-ArsenikWingetUpgrade',
        'guncelle-full',
        'Invoke-ArsenikCliProcess',
        'Invoke-ArsenikDeElevatedCliProcess',
        'cliguncelle',
        'cli-guncelle',
        'sistem-saglik'
    )
    $networkSyncNames = @(
        'nextdns-durum'
    )

    # Helper to extract & sanitize a function body (zero load-time side effects, tr-TR safe, CmdletBinding kept)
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
            if ($txt -match '\$global:Arsenik(?:Theme|Glyphs)|Get-Variable\s+-Name\s+''Arsenik(?:Theme|Glyphs)''') {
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
                        $txt = [regex]::Replace($txt, '(?m)(param\s*\([^\)]*\)\s*\r?\n)', "`$1$guardLine`r`n", 1)
                    }
                }
            }
            if ($name -eq 'arsenik-doktor') {
                $txt = $txt.Replace('ArsenikProfileTrace', 'KaanProfileTrace')
            }
            # Ensure no bare personal/forbidden tokens leaked in (split to avoid literal self-match)
            $forbiddenPattern = 'freellm|\bytd\b|\bytmp3\b|' + '23' + 'eaec|\.gemini|\.claude'
            if ([regex]::IsMatch($txt, $forbiddenPattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) {
                throw "GUVENLIK: $name icinde yasakli kisisel/yerel referans tespit edildi!"
            }
            # Convert bare .ToLower()/.ToUpper() if any to culture-invariant form
            $txt = $txt.Replace('.ToLower()', '.ToLowerInvariant()').Replace('.ToUpper()', '.ToUpperInvariant()')
            # Avoid overwriting global:guncelle - guncelle-full delegates cleanly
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

    $sysMarkerStart = '# --- BEGIN ARSENIK-CLI SYNC: SYSTEM ---'
    $sysMarkerEnd   = '# --- END ARSENIK-CLI SYNC: SYSTEM ---'
    $netMarkerStart = '# --- BEGIN ARSENIK-CLI SYNC: NETWORK ---'
    $netMarkerEnd   = '# --- END ARSENIK-CLI SYNC: NETWORK ---'

    $sysBlock = "$sysMarkerStart`r`n# Source: arsenik-cli ($sourceLabel) via tools/Sync-KaanProfile.ps1`r`n" +
                $themeHelper +
                (& $buildBlock $systemSyncNames) +
                "$sysMarkerEnd"

    $netBlock = "$netMarkerStart`r`n# Source: arsenik-cli ($sourceLabel) via tools/Sync-KaanProfile.ps1`r`n" +
                (& $buildBlock $networkSyncNames) +
                "$netMarkerEnd"

    $utf8NoBom = [Text.UTF8Encoding]::new($false)
    $existing = [IO.File]::ReadAllText($OutputPath, $utf8NoBom)
    if ($existing.Length -gt 0 -and $existing[0] -eq [char]0xFEFF) { $existing = $existing.Substring(1) }
    $existing = [regex]::Replace($existing, "`r?`n", "`r`n")

    $updated = $existing
    if ($updated.Contains($sysMarkerStart) -and $updated.Contains($sysMarkerEnd)) {
        $sysRx = [regex]::Escape($sysMarkerStart) + '[\s\S]*?' + [regex]::Escape($sysMarkerEnd)
        $updated = [regex]::Replace($updated, $sysRx, { param($m) $null = $m; $sysBlock })
    } else {
        $r4End = $updated.IndexOf("`r`n#endregion`r`n`r`n#region [5] Network, Ping & Speed Tools", [StringComparison]::Ordinal)
        if ($r4End -lt 0) { throw "Region [4] sonu bulunamadi: $OutputPath" }
        $updated = $updated.Insert($r4End, "`r`n`r`n$sysBlock")
    }

    if ($updated.Contains($netMarkerStart) -and $updated.Contains($netMarkerEnd)) {
        $netRx = [regex]::Escape($netMarkerStart) + '[\s\S]*?' + [regex]::Escape($netMarkerEnd)
        $updated = [regex]::Replace($updated, $netRx, { param($m) $null = $m; $netBlock })
    } else {
        $r5End = $updated.IndexOf("`r`n#endregion`r`n`r`n#region [6] Fast JSON Engine", [StringComparison]::Ordinal)
        if ($r5End -lt 0) { throw "Region [5] sonu bulunamadi: $OutputPath" }
        $updated = $updated.Insert($r5End, "`r`n`r`n$netBlock")
    }

    # Ensure Region [8] yardim mentions the synced commands once
    if ($updated -notmatch 'guncelle-full\s*:') {
        $anchor = 'Write-Host "   * guncelle        : "'
        $idx = $updated.IndexOf($anchor, [StringComparison]::Ordinal)
        if ($idx -ge 0) {
            $eol = $updated.IndexOf("`r`n", $idx, [StringComparison]::Ordinal)
            if ($eol -gt 0) {
                $helpLines = @(
                    '        Write-Host "   * guncelle-full   : " -NoNewline -ForegroundColor Yellow; Write-Host "Onaysiz tam guncelleme (Winget + CLI + Surucu + Git)" -ForegroundColor Gray',
                    '        Write-Host "   * cliguncelle     : " -NoNewline -ForegroundColor Yellow; Write-Host "CLI araclarini gunceller (npm, pip, uv, gh, bun, scoop)" -ForegroundColor Gray',
                    '        Write-Host "   * sistem-saglik   : " -NoNewline -ForegroundColor Yellow; Write-Host "Disk, TPM, SecureBoot, VT-x, Win11 uyumluluk (-Deep|-Json)" -ForegroundColor Gray',
                    '        Write-Host "   * arsenik-doktor  : " -NoNewline -ForegroundColor Yellow; Write-Host "Profil sagligi ve CLI arac envanteri" -ForegroundColor Gray'
                ) -join "`r`n"
                $updated = $updated.Insert($eol, "`r`n$helpLines")
            }
        }
    }
    if ($updated -notmatch 'nextdns-durum\s*:') {
        $anchor2 = 'Write-Host "   * dnsleak         : "'
        $idx2 = $updated.IndexOf($anchor2, [StringComparison]::Ordinal)
        if ($idx2 -ge 0) {
            $eol2 = $updated.IndexOf("`r`n", $idx2, [StringComparison]::Ordinal)
            if ($eol2 -gt 0) {
                $helpLine2 = '        Write-Host "   * nextdns-durum   : " -NoNewline -ForegroundColor Yellow; Write-Host "Canli NextDNS DoH/DoT, CLI ve kasa durumu (-Json)" -ForegroundColor Gray'
                $updated = $updated.Insert($eol2, "`r`n$helpLine2")
            }
        }
    }

    # Normalize CRLF & validate AST before writing/comparing
    $updated = [regex]::Replace($updated, "`r?`n", "`r`n")
    $parseErrs = $null
    $parsedAst = [System.Management.Automation.Language.Parser]::ParseInput($updated, [ref]$null, [ref]$parseErrs)
    if (@($parseErrs).Count -gt 0) {
        throw "Uretilen KaanProfile.ps1 AST hatasi: $($parseErrs[0].Message) (satir $($parseErrs[0].Extent.StartLineNumber))"
    }
    $loadTimeCount = @($parsedAst.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] }).Count
    if ($loadTimeCount -gt 8) {
        throw "KaanProfile.ps1 load-time statement limiti asildi: $loadTimeCount > 8"
    }

    if ($Check) {
        if ($updated -cne $existing) {
            Write-Host "[DRIFT] assets\KaanProfile.ps1 arsenik-cli ($sourceLabel) ile senkron degil." -ForegroundColor Red
            exit 1
        }
        Write-Host "[OK] assets\KaanProfile.ps1 arsenik-cli ($sourceLabel) ile senkron." -ForegroundColor Green
        exit 0
    }

    [IO.File]::WriteAllText($OutputPath, $updated, [Text.UTF8Encoding]::new($true))
    Write-Host "[OK] assets\KaanProfile.ps1 senkronize edildi (source=$sourceLabel, loadTimeStmts=$loadTimeCount)." -ForegroundColor Green
    exit 0
} finally {
    if ($tempDir -and (Test-Path -LiteralPath $tempDir)) {
        Remove-Item -LiteralPath $tempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
