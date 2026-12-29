#===========================================================================
# Tests - Embedded KaanProfile Hygiene & Optional arsenik-cli Parity Audit
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:syncTool = Join-Path $script:repoRoot 'tools\Test-KaanProfileSync.ps1'
}

Describe 'Test-KaanProfileSync' {
    It 'validates assets\KaanProfile.ps1 hygiene with zero errors' {
        $res = & $script:syncTool -Quiet
        $res.Passed | Should -BeTrue -Because ($res.Errors -join '; ')
        $res.HasBom | Should -BeTrue
        $res.HasBareLf | Should -BeFalse
        $res.AstErrorCount | Should -Be 0
        $res.TrRegexOffenders | Should -Be 0
        $res.SecretHits | Should -Be 0
    }

    It 'detects shared and missing commands against a mock external arsenik-cli directory' {
        $mockRoot = Join-Path $TestDrive 'mock-arsenik'
        $mockSub = Join-Path $mockRoot 'subsystems'
        $null = New-Item -ItemType Directory -Path $mockSub -Force
        $mockEmb = Join-Path $TestDrive 'mock-embedded.ps1'

        $utf8Bom = [System.Text.UTF8Encoding]::new($true)
        $embBody = "function global:yardim { 'help' }`r`nfunction global:guncelle { 'upd' }`r`n"
        $extBody = "function global:yardim { 'help' }`r`nfunction global:sistem-saglik { 'health' }`r`n"
        [System.IO.File]::WriteAllText($mockEmb, $embBody, $utf8Bom)
        [System.IO.File]::WriteAllText((Join-Path $mockSub 'system.ps1'), $extBody, $utf8Bom)

        $res = & $script:syncTool -EmbeddedProfilePath $mockEmb -ArsenikPath $mockRoot -Quiet
        $res.Passed | Should -BeTrue
        $res.ExternalChecked | Should -BeTrue
        $res.SyncedCommands | Should -Contain 'yardim'
        $res.MissingInEmbedded | Should -Contain 'sistem-saglik'
        $res.MissingInExternal | Should -Contain 'guncelle'
    }

    It 'emits valid JSON with -Json' {
        $raw = & $script:syncTool -Json
        $obj = $raw | ConvertFrom-Json
        $obj.Passed | Should -BeTrue
        $obj.AstErrorCount | Should -Be 0
    }

    It 'fails when -FailOnDrift is passed and a core command is missing in embedded profile' {
        $mockRoot = Join-Path $TestDrive 'mock-arsenik-drift'
        $mockSub = Join-Path $mockRoot 'subsystems\system'
        $null = New-Item -ItemType Directory -Path $mockSub -Force
        $mockEmb = Join-Path $TestDrive 'mock-embedded-drift.ps1'

        $utf8Bom = [System.Text.UTF8Encoding]::new($true)
        [System.IO.File]::WriteAllText($mockEmb, "function global:yardim { 'help' }`r`n", $utf8Bom)
        [System.IO.File]::WriteAllText((Join-Path $mockSub 'winget.ps1'), "function global:guncelle-full { 'full' }`r`n", $utf8Bom)

        $res = & $script:syncTool -EmbeddedProfilePath $mockEmb -ArsenikPath $mockRoot -FailOnDrift -Quiet
        $res.Passed | Should -BeFalse
        $res.MissingInEmbedded | Should -Contain 'guncelle-full'
    }

    It 'includes all prioritized arsenik-cli commands in assets\KaanProfile.ps1' {
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($profilePath, [ref]$null, [ref]$null)
        $fnNames = @($ast.EndBlock.Statements | Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] } | ForEach-Object { $_.Name -replace '^global:', '' })
        foreach ($cmd in @('guncelle', 'guncelle-tam', 'guncelle-sistem', 'guncelle-full', 'wau', 'cliguncelle', 'sistem-saglik', 'nextdns-durum', 'arsenik-doktor', 'Invoke-ArsenikDeElevatedCliProcess', 'mkcd', 'tree', 'view', 'fz', 'ep', 'Get-ArsenikGitBranch', 'prompt', 'Get-ArsenikSpeedComparison', 'Export-ArsenikSpeedReport')) {
            $fnNames | Should -Contain $cmd -Because "KaanProfile.ps1 must stay synced with $cmd"
        }
    }

    It 'executes Test-KaanProfileElevated -Quiet, arsenik-doktor theme init, and guncelle-full -DryRun without parameter errors' {
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        $probeScript = @"
`$ErrorActionPreference = 'Stop'
. '$($profilePath.Replace("'", "''"))'
`$elev = Test-KaanProfileElevated -Quiet
if (`$elev -isnot [bool]) { throw 'Test-KaanProfileElevated -Quiet did not return bool' }
`$global:ArsenikTheme = `$null
function global:Get-Command {
    param([string[]]`$Name, [string]`$CommandType, [string]`$ErrorAction)
    if (`$Name -contains 'winget.exe') {
        return [pscustomobject]@{ Source = 'winget.exe'; Name = 'winget.exe' }
    }
    return (Microsoft.PowerShell.Core\Get-Command @PSBoundParameters)
}
function global:Invoke-ArsenikCliProcess {
    param([string]`$FilePath, [string[]]`$ArgumentList, [int]`$TimeoutSeconds = 180)
    `$null = `$FilePath, `$ArgumentList, `$TimeoutSeconds
    return [pscustomobject]@{
        ExitCode    = 0
        TimedOut    = `$false
        Output      = "Name Id Version Available Source`n---------------------------------`n0 upgrades available."
        Error       = ''
        CombinedLog = ''
        Diagnostic  = 'Basarili'
    }
}
arsenik-doktor | Out-Null
if (-not `$global:ArsenikTheme) { throw 'arsenik-doktor did not initialize ArsenikTheme' }
`$gfRes = guncelle-full -DryRun -SkipGitSync -SkipModules -PassThru
Write-Output ("RUNTIME_OK:" + [bool](`$null -ne `$gfRes -and `$gfRes.Success))
"@
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($probeScript))
        $exe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { (Get-Command pwsh).Source } else { (Get-Command powershell).Source }
        $out = & $exe -NoLogo -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $out
        $out | Should -Match 'RUNTIME_OK:True'
        $out | Should -Not -Match '\[Tier 3: Driver\].*\[Basarisiz\]'
    }

    It 'recovers cleanly when ArsenikTheme is set without ArsenikGlyphs or vice-versa (partial-state guard)' {
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        $probeScript = @"
`$ErrorActionPreference = 'Stop'
. '$($profilePath.Replace("'", "''"))'
Set-StrictMode -Version Latest
Initialize-ArsenikTheme
# Case 1: Theme present, Glyphs missing
`$global:ArsenikGlyphs = `$null
Write-ArsenikBanner -Title 'PartialTest1' | Out-Null
if (-not `$global:ArsenikGlyphs -or -not `$global:ArsenikGlyphs['H']) { throw 'Glyphs not initialized when Theme was pre-populated' }
# Case 2: Glyphs present, Theme missing
`$global:ArsenikTheme = `$null
`$bar = Format-ArsenikBar -Percent 50
if ([string]::IsNullOrEmpty(`$bar) -or -not `$global:ArsenikTheme -or -not `$global:ArsenikTheme['Reset']) { throw 'Theme not initialized when Glyphs was pre-populated' }
# Case 3: Empty dictionaries
`$global:ArsenikTheme = @{}
`$global:ArsenikGlyphs = @{}
Initialize-ArsenikTheme
if (`$global:ArsenikTheme.Count -eq 0 -or `$global:ArsenikGlyphs.Count -eq 0) { throw 'Empty dictionaries were not re-initialized' }
# Case 4: Partially populated dictionaries (missing required keys like H/Cyan)
`$global:ArsenikTheme = @{ Reset = '' }
`$global:ArsenikGlyphs = @{ TL = '+' }
Initialize-ArsenikTheme
Write-ArsenikBanner -Title 'PartialDictTest' | Out-Null
if (-not `$global:ArsenikTheme.ContainsKey('Cyan') -or -not `$global:ArsenikGlyphs.ContainsKey('H') -or `$global:ArsenikGlyphs['TL'] -ne '+') { throw 'Partially populated dictionaries were not backfilled' }
Write-Output 'PARTIAL_STATE_OK:True'
"@
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($probeScript))
        $exe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { (Get-Command pwsh).Source } else { (Get-Command powershell).Source }
        $out = & $exe -NoLogo -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $out
        $out | Should -Match 'PARTIAL_STATE_OK:True'
    }

    It 'executes arsenik-doktor -Json, sistem-saglik -Json, and nextdns-durum -Json cleanly under Set-StrictMode -Version Latest' {
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        $probeScript = @"
`$ErrorActionPreference = 'Stop'
. '$($profilePath.Replace("'", "''"))'
Set-StrictMode -Version Latest
function global:Invoke-RestMethod {
    param(`$Uri, `$Headers, `$TimeoutSec)
    `$null = `$Uri, `$Headers, `$TimeoutSec
    throw 'offline probe'
}
`$doc = arsenik-doktor -Json | ConvertFrom-Json
if (-not `$doc.PSVersion -or `$doc.Tools.Count -le 0) { throw 'arsenik-doktor -Json incomplete' }
`$health = sistem-saglik -Json | ConvertFrom-Json
if (-not `$health.Build) { throw 'sistem-saglik -Json incomplete' }
`$nd = nextdns-durum -Json -TimeoutSec 1 | ConvertFrom-Json
if (`$nd.Status -ne 'unreachable') { throw ('nextdns-durum unexpected status: ' + `$nd.Status) }
Write-Output 'SYNCED_JSON_STRICT_OK:True'
"@
        $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($probeScript))
        $exe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { (Get-Command pwsh).Source } else { (Get-Command powershell).Source }
        $out = & $exe -NoLogo -NoProfile -NonInteractive -EncodedCommand $enc 2>&1 | Out-String
        $LASTEXITCODE | Should -Be 0 -Because $out
        $out | Should -Match 'SYNCED_JSON_STRICT_OK:True'
    }
}
