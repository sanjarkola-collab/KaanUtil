<#
.SYNOPSIS
    Validates KaanUtil embedded assets\KaanProfile.ps1 hygiene and AST parity with an external arsenik-cli repo.
.DESCRIPTION
    Checks UTF-8 BOM, CRLF line endings, PowerShell AST parse errors, duplicate top-level functions,
    #region count (>= 8), load-time statement budget (<= 8), tr-TR culture regex/case safety,
    secret hygiene, and full 6-block sync parity when an external arsenik-cli directory is provided.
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
    'yardim', 'guncelle', 'guncelle-tam', 'guncelle-sistem', 'guncelle-full', 'wau',
    'cliguncelle', 'sistem-saglik', 'nextdns-durum',
    'hiz-capraz', 'hiz-profil', 'bufferbloat', 'pingzero', 'dnsleak', 'dnsleaktest', 'dnstest', 'flushdns',
    'myip', 'ports', 'killport', 'findport', 'dpi', 'dpi-durum', 'sansur-tara', 'dpi-baslat', 'dpi-durdur',
    'durum', 'uptime', 'temizle', 'donanim-guncelle', 'driver-liste',
    'Get-KaanProfileNativeSudo', 'su',
    'mkcd', 'tree', 'view', 'fz', 'ep', 'Get-ArsenikGitBranch', 'prompt',
    'Get-ArsenikSpeedComparison', 'Export-ArsenikSpeedReport',
    'arsenik-doktor', 'arsenik-eklenti', 'Test-ArsenikLocalPlugin',
    'profil-bench', 'env-bul', 'git-ozet', 'zd', 'dosya-hash',
    'Ensure-ArsenikFastBench', 'Get-ArsenikWaveformOfficialGrade', 'Get-ArsenikNetworkContext',
    'Get-KaanUtilRoot', 'Invoke-ArsenikDeElevatedCliProcess'
)

$errors = [System.Collections.Generic.List[string]]::new()
$hasBom = $false
$hasBareLf = $false
$astErrorCount = 0
$regionCount = 0
$loadTimeStatements = 0
$duplicateFunctions = [System.Collections.Generic.List[string]]::new()
$trOffenders = [System.Collections.Generic.List[string]]::new()
$secretHits = [System.Collections.Generic.List[string]]::new()
$blockSyncOk = $true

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
    $hasBareLf = [regex]::IsMatch($content, '(?<!\r)\n')
    if ($hasBareLf) {
        $errors.Add('Embedded profile contains bare LF line endings (CRLF required).')
    }

    $defaultEmbeddedPath = Join-Path $repoRoot 'assets\KaanProfile.ps1'
    $isDefaultProfile = (Test-Path -LiteralPath $defaultEmbeddedPath -PathType Leaf) -and
        [string]::Equals((Resolve-Path -LiteralPath $EmbeddedProfilePath).Path, (Resolve-Path -LiteralPath $defaultEmbeddedPath).Path, [StringComparison]::OrdinalIgnoreCase)
    $regionCount = [regex]::Matches($content, '(?m)^\s*#region\s+').Count
    if (($isDefaultProfile -or $regionCount -gt 0) -and $regionCount -lt 8) {
        $errors.Add("Embedded profile has fewer than 8 #region blocks ($regionCount).")
    }

    $parseErrors = $null
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($EmbeddedProfilePath, [ref]$null, [ref]$parseErrors)
    if ($parseErrors -and $parseErrors.Count -gt 0) {
        $astErrorCount = $parseErrors.Count
        $errors.Add("Embedded profile AST parse error(s): $astErrorCount ($($parseErrors[0].Message))")
    } elseif ($null -ne $ast) {
        $loadTimeStatements = @($ast.EndBlock.Statements | Where-Object { $_ -isnot [System.Management.Automation.Language.FunctionDefinitionAst] }).Count
        if ($loadTimeStatements -gt 8) {
            $errors.Add("Embedded profile exceeds load-time statement budget: $loadTimeStatements > 8.")
        }
        $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($stmt in $ast.EndBlock.Statements) {
            if ($stmt -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
                $norm = $stmt.Name -replace '^global:', ''
                if (-not $seen.Add($norm)) {
                    $duplicateFunctions.Add($norm)
                }
            }
        }
        if ($duplicateFunctions.Count -gt 0) {
            $errors.Add("Duplicate top-level function(s) in embedded profile: $(($duplicateFunctions | Sort-Object -Unique) -join ', ')")
        }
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

    if ($FailOnDrift) {
        $syncScript = Join-Path $PSScriptRoot 'Sync-KaanProfile.ps1'
        if (Test-Path -LiteralPath $syncScript -PathType Leaf) {
            $hostExe = Join-Path $PSHOME $(if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' })
            $prevEap = $ErrorActionPreference
            $syncOut = @()
            $syncExit = 1
            try {
                $ErrorActionPreference = 'Continue'
                $syncOut = @(& $hostExe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $syncScript -ArsenikPath $ArsenikPath -OutputPath $EmbeddedProfilePath -Check 2>&1)
                $syncExit = $LASTEXITCODE
            } finally {
                $ErrorActionPreference = $prevEap
            }
            if ($syncExit -ne 0) {
                $blockSyncOk = $false
                $errors.Add("AST sync block drift detected: $(($syncOut -join ' ').Trim())")
            }
        }
    }
}

$result = [PSCustomObject]@{
    Passed                 = ($errors.Count -eq 0)
    EmbeddedPath           = $EmbeddedProfilePath
    HasBom                 = $hasBom
    HasBareLf              = $hasBareLf
    AstErrorCount          = $astErrorCount
    RegionCount            = $regionCount
    LoadTimeStatements     = $loadTimeStatements
    DuplicateFunctionCount = $duplicateFunctions.Count
    TrRegexOffenders       = $trOffenders.Count
    SecretHits             = $secretHits.Count
    ExternalChecked        = $externalChecked
    ExternalPath           = if ($externalChecked) { $ArsenikPath } else { $null }
    BlockSyncOk            = $blockSyncOk
    SyncedCommands         = @($syncedCommands)
    MissingInEmbedded      = @($missingInEmbedded)
    MissingInExternal      = @($missingInExternal)
    Errors                 = @($errors)
}

if ($Json) {
    return ($result | ConvertTo-Json -Depth 4)
}

if (-not $Quiet) {
    Write-Host ("KaanProfile Sync Audit: Passed={0} BOM={1} BareLF={2} AST={3} Regions={4} LoadStmts={5} DupFns={6} tr-TR={7} Secrets={8}" -f $result.Passed, $result.HasBom, $result.HasBareLf, $result.AstErrorCount, $result.RegionCount, $result.LoadTimeStatements, $result.DuplicateFunctionCount, $result.TrRegexOffenders, $result.SecretHits)
    if ($result.ExternalChecked) {
        Write-Host ("  Parity vs arsenik-cli: Synced={0} MissingInEmbedded={1} MissingInExternal={2} BlockSyncOk={3}" -f $result.SyncedCommands.Count, $result.MissingInEmbedded.Count, $result.MissingInExternal.Count, $result.BlockSyncOk)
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
