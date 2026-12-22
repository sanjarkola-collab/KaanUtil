<#
.SYNOPSIS
    Validates KaanUtil embedded assets\KaanProfile.ps1 hygiene and optionally audits parity with an external arsenik-cli repo.
.DESCRIPTION
    Checks UTF-8 BOM, CRLF line endings, PowerShell AST parse errors, tr-TR culture regex/case safety,
    secret hygiene, and shared command parity when an external arsenik-cli directory is provided or present.
#>
[CmdletBinding()]
param(
    [string]$EmbeddedProfilePath,
    [string]$ArsenikPath,
    [switch]$FailOnDrift,
    [switch]$Quiet,
    [switch]$Json
)

Set-StrictMode -Version Latest

$repoRoot = Split-Path -Parent $PSScriptRoot
if ([string]::IsNullOrWhiteSpace($EmbeddedProfilePath)) {
    $EmbeddedProfilePath = Join-Path $repoRoot 'assets\KaanProfile.ps1'
}

$coreCommands = @(
    'yardim', 'guncelle', 'guncelle-full', 'cliguncelle', 'sistem-saglik', 'nextdns-durum',
    'hiz-capraz', 'bufferbloat', 'pingzero', 'dnsleak', 'myip', 'arsenik-doktor',
    'Invoke-ArsenikDeElevatedCliProcess'
)

$errors = [System.Collections.Generic.List[string]]::new()
$hasBom = $false
$hasBareLf = $false
$astErrorCount = 0
$trOffenders = [System.Collections.Generic.List[string]]::new()
$secretHits = [System.Collections.Generic.List[string]]::new()

if (-not (Test-Path -LiteralPath $EmbeddedProfilePath -PathType Leaf)) {
    $errors.Add("Embedded profile not found: $EmbeddedProfilePath")
} else {
    $bytes = [System.IO.File]::ReadAllBytes($EmbeddedProfilePath)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    if (-not $hasBom) {
        $errors.Add('Embedded profile is missing UTF-8 BOM.')
    }

    $utf8 = [System.Text.UTF8Encoding]::new($false)
    $content = [System.IO.File]::ReadAllText($EmbeddedProfilePath, $utf8)
    if ($content.Length -gt 0 -and $content[0] -eq [char]0xFEFF) {
        $content = $content.Substring(1)
    }
    $hasBareLf = ($content -match '(?<!\r)\n')
    if ($hasBareLf) {
        $errors.Add('Embedded profile contains bare LF line endings (CRLF required).')
    }

    $parseErrors = $null
    $null = [System.Management.Automation.Language.Parser]::ParseFile($EmbeddedProfilePath, [ref]$null, [ref]$parseErrors)
    if ($parseErrors -and $parseErrors.Count -gt 0) {
        $astErrorCount = $parseErrors.Count
        $errors.Add("Embedded profile AST parse error(s): $astErrorCount ($($parseErrors[0].Message))")
    }

    $rxMatch = [regex]'-(?:not)?match\s+[''"][^''"]*\[[^\]]*(?:A-Z|a-z)[^\]]*\][^''"]*[''"]'
    $rxReplace = [regex]'-replace\s+[''"][^''"]*\[[^\]]*(?:A-Z|a-z)[^\]]*\][^''"]*[''"]'
    $rxCase = [regex]'\.To(?:Lower|Upper)\s*\(\s*\)'
    $rxValPat = [regex]'ValidatePattern\s*\(\s*[''"](?!\(\?-i\))[^''"]*(?:A-Z|a-z)[^''"]*[''"]'
    $rxSecret = [regex]'(?i)(?:ghp_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|sk-[A-Za-z0-9]{20,}|AIza[0-9A-Za-z\-_]{30,})'

    $lines = $content -split "`r?`n"
    $inBlock = $false
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        $trim = $line.Trim()
        if ($rxSecret.IsMatch($line)) {
            $secretHits.Add("L$($i + 1)")
        }
        if ($trim -match '^<#') { $inBlock = $true }
        if ($inBlock) {
            if ($trim -match '#>') { $inBlock = $false }
            continue
        }
        if ($trim -match '^#') { continue }
        if ($rxMatch.IsMatch($line) -or $rxReplace.IsMatch($line) -or $rxCase.IsMatch($line) -or $rxValPat.IsMatch($line)) {
            $trOffenders.Add("L$($i + 1)")
        }
    }
    if ($trOffenders.Count -gt 0) {
        $errors.Add("tr-TR culture-sensitive regex/case usage(s): $($trOffenders -join ', ')")
    }
    if ($secretHits.Count -gt 0) {
        $errors.Add("Potential secret token pattern(s) found: $($secretHits -join ', ')")
    }
}

$externalChecked = $false
$syncedCommands = [System.Collections.Generic.List[string]]::new()
$missingInEmbedded = [System.Collections.Generic.List[string]]::new()
$missingInExternal = [System.Collections.Generic.List[string]]::new()

if (-not [string]::IsNullOrWhiteSpace($ArsenikPath) -and (Test-Path -LiteralPath $ArsenikPath -PathType Container)) {
    $externalChecked = $true
    $embeddedText = if (Test-Path -LiteralPath $EmbeddedProfilePath -PathType Leaf) {
        [System.IO.File]::ReadAllText($EmbeddedProfilePath, [System.Text.Encoding]::UTF8)
    } else {
        ''
    }

    $extFiles = @(Get-ChildItem -LiteralPath $ArsenikPath -Filter '*.ps1' -File -ErrorAction SilentlyContinue)
    $subDir = Join-Path $ArsenikPath 'subsystems'
    if (Test-Path -LiteralPath $subDir -PathType Container) {
        $extFiles += @(Get-ChildItem -LiteralPath $subDir -Filter '*.ps1' -Recurse -File -ErrorAction SilentlyContinue)
    }
    $extBuilder = [System.Text.StringBuilder]::new()
    foreach ($ef in $extFiles) {
        [void]$extBuilder.AppendLine([System.IO.File]::ReadAllText($ef.FullName, [System.Text.Encoding]::UTF8))
    }
    $extText = $extBuilder.ToString()

    foreach ($cmd in $coreCommands) {
        $cmdPat = '(?m)^\s*function\s+(?:global:)?' + [regex]::Escape($cmd) + '\b'
        $inEmb = [regex]::IsMatch($embeddedText, $cmdPat, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
        $inExt = [regex]::IsMatch($extText, $cmdPat, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
        if ($inEmb -and $inExt) {
            $syncedCommands.Add($cmd)
        } elseif ($inExt -and -not $inEmb) {
            $missingInEmbedded.Add($cmd)
        } elseif ($inEmb -and -not $inExt) {
            $missingInExternal.Add($cmd)
        }
    }

    if ($FailOnDrift -and $missingInEmbedded.Count -gt 0) {
        $errors.Add("Parity drift: missing in embedded profile: $($missingInEmbedded -join ', ')")
    }
}

$result = [PSCustomObject]@{
    Passed            = ($errors.Count -eq 0)
    EmbeddedPath      = $EmbeddedProfilePath
    HasBom            = $hasBom
    HasBareLf         = $hasBareLf
    AstErrorCount     = $astErrorCount
    TrRegexOffenders  = $trOffenders.Count
    SecretHits        = $secretHits.Count
    ExternalChecked   = $externalChecked
    ExternalPath      = if ($externalChecked) { $ArsenikPath } else { $null }
    SyncedCommands    = @($syncedCommands)
    MissingInEmbedded = @($missingInEmbedded)
    MissingInExternal = @($missingInExternal)
    Errors            = @($errors)
}

if ($Json) {
    return ($result | ConvertTo-Json -Depth 4)
}

if (-not $Quiet) {
    Write-Host ("KaanProfile Sync Audit: Passed={0} BOM={1} BareLF={2} AST={3} tr-TR={4} Secrets={5}" -f $result.Passed, $result.HasBom, $result.HasBareLf, $result.AstErrorCount, $result.TrRegexOffenders, $result.SecretHits)
    if ($result.ExternalChecked) {
        Write-Host ("  Parity vs arsenik-cli: Synced={0} MissingInEmbedded={1} MissingInExternal={2}" -f $result.SyncedCommands.Count, $result.MissingInEmbedded.Count, $result.MissingInExternal.Count)
        if ($result.MissingInEmbedded.Count -gt 0) {
            Write-Host ("  Missing in embedded: {0}" -f ($result.MissingInEmbedded -join ', '))
        }
    }
    if ($result.Errors.Count -gt 0) {
        foreach ($e in $result.Errors) {
            Write-Host ("  [ERROR] {0}" -f $e) -ForegroundColor Red
        }
    }
}

return $result
