#===========================================================================
# E2E Test Suite #1 - F1 (Repo Hygiene & Residue Purge) & F2 (Build, Integrity, Lint, CLI)
# Opaque-box Pester 5.8.0 verification for Windows PowerShell 5.1 & PowerShell 7+
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
    $script:utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $script:windowsPowerShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $pwshCmd = Get-Command -Name 'pwsh.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $script:pwshExe = if ($pwshCmd) { $pwshCmd.Source } else { $null }

    function script:Get-KaanAstErrorCount-E2E {
        param(
            [Parameter(Mandatory = $true)]
            [string]$EnginePath,
            [Parameter(Mandatory = $true)]
            [string]$TargetPath
        )

        $scriptText = @'
$p = $env:KAAN_E2E_AST_TARGET
$tokens = $null
$errors = $null
[void][System.Management.Automation.Language.Parser]::ParseFile($p, [ref]$tokens, [ref]$errors)
$errList = @($errors)
[pscustomobject]@{
    Count    = $errList.Count
    Messages = @($errList | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" })
} | ConvertTo-Json -Compress
'@
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($scriptText))
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $EnginePath
        $psi.Arguments = "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded"
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $true
        $psi.CreateNoWindow = $true
        $psi.EnvironmentVariables['KAAN_E2E_AST_TARGET'] = $TargetPath

        $proc = [System.Diagnostics.Process]::Start($psi)
        try {
            $proc.StandardInput.Close()
            $outTask = $proc.StandardOutput.ReadToEndAsync()
            $errText = $proc.StandardError.ReadToEnd()
            if (-not $proc.WaitForExit(30000)) {
                try { $proc.Kill() } catch { Write-Verbose 'Process kill skipped' }
                throw "AST parse timed out for $TargetPath on $EnginePath"
            }
            $outText = $outTask.GetAwaiter().GetResult()
            if ($proc.ExitCode -ne 0) {
                throw "AST parse process failed ($($proc.ExitCode)): $errText"
            }
            return ($outText.Trim() | ConvertFrom-Json)
        } finally {
            $proc.Dispose()
        }
    }

    function script:Invoke-KaanProcess-E2E {
        param(
            [Parameter(Mandatory = $true)]
            [string]$FileName,
            [Parameter(Mandatory = $true)]
            [string]$Arguments,
            [string]$WorkingDirectory = $script:repoRoot,
            [hashtable]$Environment = @{},
            [int]$TimeoutMs = 60000
        )

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FileName
        $psi.Arguments = $Arguments
        $psi.WorkingDirectory = $WorkingDirectory
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $true
        $psi.CreateNoWindow = $true
        foreach ($entry in $Environment.GetEnumerator()) {
            if ($null -eq $entry.Value) {
                if ($psi.EnvironmentVariables.ContainsKey([string]$entry.Key)) {
                    $psi.EnvironmentVariables.Remove([string]$entry.Key)
                }
            } else {
                $psi.EnvironmentVariables[[string]$entry.Key] = [string]$entry.Value
            }
        }

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $proc = [System.Diagnostics.Process]::Start($psi)
        try {
            $proc.StandardInput.Close()
            $outTask = $proc.StandardOutput.ReadToEndAsync()
            $errText = $proc.StandardError.ReadToEnd()
            if (-not $proc.WaitForExit($TimeoutMs)) {
                try { $proc.Kill() } catch { Write-Verbose 'Process kill skipped' }
                throw "Process timed out after ${TimeoutMs}ms: $FileName $Arguments"
            }
            $sw.Stop()
            $outText = $outTask.GetAwaiter().GetResult()
            return [pscustomobject]@{
                ExitCode  = $proc.ExitCode
                StdOut    = $outText
                StdErr    = $errText
                Combined  = ($outText + "`r`n" + $errText)
                ElapsedMs = $sw.ElapsedMilliseconds
            }
        } finally {
            $proc.Dispose()
        }
    }

    function script:Test-KaanUtf8BomAndCrlf-E2E {
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path
        )

        $bytes = [System.IO.File]::ReadAllBytes($Path)
        $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
        $text = [System.IO.File]::ReadAllText($Path, $script:utf8NoBom)
        $hasCrlf = $text.Contains("`r`n")
        $hasLoneLf = [regex]::IsMatch($text, '(?<!\r)\n')
        $hasLoneCr = [regex]::IsMatch($text, '\r(?!\n)')

        return [pscustomobject]@{
            HasBom    = $hasBom
            HasCrlf   = $hasCrlf
            HasLoneLf = $hasLoneLf
            HasLoneCr = $hasLoneCr
        }
    }

    function script:New-KaanBuildCopy-E2E {
        param(
            [Parameter(Mandatory = $true)]
            [string]$DestinationRoot
        )

        New-Item -ItemType Directory -Path $DestinationRoot -Force | Out-Null
        foreach ($folder in @('scripts', 'functions', 'config', 'xaml')) {
            Copy-Item -LiteralPath (Join-Path $script:repoRoot $folder) -Destination $DestinationRoot -Recurse -Force
        }
        Copy-Item -LiteralPath (Join-Path $script:repoRoot 'Compile.ps1') -Destination $DestinationRoot -Force
        foreach ($optionalRel in @('tools\autounattend.xml', 'tools\DriverManager.ps1', 'assets\KaanProfile.ps1', 'assets\offline\manifest.json')) {
            $src = Join-Path $script:repoRoot $optionalRel
            if (Test-Path -LiteralPath $src -PathType Leaf) {
                $dst = Join-Path $DestinationRoot $optionalRel
                $dstParent = Split-Path -Parent $dst
                if (-not (Test-Path -LiteralPath $dstParent -PathType Container)) {
                    New-Item -ItemType Directory -Path $dstParent -Force | Out-Null
                }
                Copy-Item -LiteralPath $src -Destination $dst -Force
            }
        }
        return $DestinationRoot
    }
}

Describe 'F1 Tier 1 - Repo Hygiene and Personal Residue Purge' -Tag 'E2E', 'Tier1', 'F1' {
    It 'removes all prohibited AI and stale artifacts from the repository' -Tag 'E2E', 'Tier1', 'F1' {
        $prohibitedPaths = @(
            '.agents',
            'graft',
            'testResults.xml',
            'tools\Logs',
            'tools\Reports',
            'tools\State',
            '.github\context-mode',
            'AGENTS.md',
            'SPEC.md',
            'CLAUDE.md',
            'functions\public\Invoke-KaanCrysisEngineTweak.ps1'
        )

        $present = @(
            foreach ($rel in $prohibitedPaths) {
                $full = Join-Path $script:repoRoot $rel
                if (Test-Path -LiteralPath $full) { $rel }
            }
        )
        $present | Should -BeNullOrEmpty
    }

    It 'contains zero personal NextDNS 23eaec or 45.90.28.234 references across runtime sources' -Tag 'E2E', 'Tier1', 'F1' {
        $textExtensions = @('.ps1', '.psm1', '.psd1', '.json', '.xaml', '.xml', '.cmd', '.bat', '.txt', '.md')
        $filesToScan = New-Object System.Collections.Generic.List[System.IO.FileInfo]
        foreach ($dirName in @('scripts', 'functions', 'config', 'xaml', 'assets', 'tools')) {
            $dirPath = Join-Path $script:repoRoot $dirName
            if (Test-Path -LiteralPath $dirPath -PathType Container) {
                foreach ($f in (Get-ChildItem -LiteralPath $dirPath -Recurse -File)) {
                    if ($textExtensions -contains $f.Extension.ToLowerInvariant()) {
                        $filesToScan.Add($f)
                    }
                }
            }
        }
        foreach ($rootName in @('KaanUtil-Baslat.cmd', 'Start-KaanUtil.ps1', 'run.ps1')) {
            $rootFile = Join-Path $script:repoRoot $rootName
            if (Test-Path -LiteralPath $rootFile -PathType Leaf) {
                $filesToScan.Add((Get-Item -LiteralPath $rootFile))
            }
        }

        $offenders = @(
            foreach ($file in $filesToScan) {
                $content = [System.IO.File]::ReadAllText($file.FullName, $script:utf8NoBom)
                if ([regex]::IsMatch($content, '23eaec|45\.90\.28\.234', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
                    $file.FullName
                }
            }
        )
        $offenders | Should -BeNullOrEmpty
    }

    It 'contains zero Antigravity, CrysisEngine, Kagan Omega V18.3, bulgu K-10, or Kural 4 residue' -Tag 'E2E', 'Tier1', 'F1' {
        $filesToScan = New-Object System.Collections.Generic.List[System.IO.FileInfo]
        foreach ($dirName in @('scripts', 'functions', 'config', 'tools')) {
            $dirPath = Join-Path $script:repoRoot $dirName
            if (Test-Path -LiteralPath $dirPath -PathType Container) {
                foreach ($f in (Get-ChildItem -LiteralPath $dirPath -Recurse -File)) {
                    $ext = $f.Extension.ToLowerInvariant()
                    if ($ext -eq '.ps1' -or $ext -eq '.json') {
                        $filesToScan.Add($f)
                    }
                }
            }
        }
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        if (Test-Path -LiteralPath $profilePath -PathType Leaf) {
            $filesToScan.Add((Get-Item -LiteralPath $profilePath))
        }

        $pattern = 'Antigravity|CrysisEngine|Invoke-KaanCrysisEngineTweak|Ka\u011Fan Omega V18\.3|bulgu K-10|Kural 4'
        $offenders = @(
            foreach ($file in $filesToScan) {
                $content = [System.IO.File]::ReadAllText($file.FullName, $script:utf8NoBom)
                if ([regex]::IsMatch($content, $pattern, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
                    $file.FullName
                }
            }
        )
        $offenders | Should -BeNullOrEmpty
    }

    It 'removes risky and orphaned icon files from assets/icons' -Tag 'E2E', 'Tier1', 'F1' {
        $iconsDir = Join-Path $script:repoRoot 'assets\icons'
        $removedIcons = @('idmactivator.png', 'kmsvlall.png', 'massgrave.png', 'antigravity.png', 'antigravityide.png', 'revouninstaller.png', 'win11debloat.png', 'ghostty.png')
        $stillPresent = @($removedIcons | Where-Object { Test-Path -LiteralPath (Join-Path $iconsDir $_) -PathType Leaf })
        $stillPresent | Should -BeNullOrEmpty
    }

    It 'provides a clean Turkish user README.md without AGENTS.md, SPEC.md, 23eaec, or Antigravity' -Tag 'E2E', 'Tier1', 'F1' {
        $readmePath = Join-Path $script:repoRoot 'README.md'
        Test-Path -LiteralPath $readmePath -PathType Leaf | Should -BeTrue

        $readmeText = [System.IO.File]::ReadAllText($readmePath, $script:utf8NoBom)
        [string]::IsNullOrWhiteSpace($readmeText) | Should -BeFalse
        $readmeText | Should -Match 'KaanUtil'
        $readmeText | Should -Match 'Windows 10'
        $readmeText | Should -Match 'Windows 11'
        ([regex]::IsMatch($readmeText, 'Uyumluluk|Ba\u015Flatma|\u00D6zellikler|Gereksinimler')) | Should -BeTrue
        ([regex]::IsMatch($readmeText, 'AGENTS\.md|SPEC\.md|23eaec|Antigravity', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse
    }

    It 'sanitizes assets/KaanProfile.ps1 with UTF-8 BOM, CRLF, and 0 AST errors in PS 5.1 and 7+' -Tag 'E2E', 'Tier1', 'F1' {
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        Test-Path -LiteralPath $profilePath -PathType Leaf | Should -BeTrue

        $profileText = [System.IO.File]::ReadAllText($profilePath, $script:utf8NoBom)
        ([regex]::IsMatch($profileText, 'freellm|\bytd\b|ytmp3|23eaec|\.gemini|\.claude', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse

        $fmt = Test-KaanUtf8BomAndCrlf-E2E -Path $profilePath
        $fmt.HasBom | Should -BeTrue
        $fmt.HasCrlf | Should -BeTrue
        $fmt.HasLoneLf | Should -BeFalse

        Test-Path -LiteralPath $script:windowsPowerShell -PathType Leaf | Should -BeTrue
        $ast5 = Get-KaanAstErrorCount-E2E -EnginePath $script:windowsPowerShell -TargetPath $profilePath
        $ast5.Count | Should -Be 0 -Because ($ast5.Messages -join '; ')

        $script:pwshExe | Should -Not -BeNullOrEmpty
        $ast7 = Get-KaanAstErrorCount-E2E -EnginePath $script:pwshExe -TargetPath $profilePath
        $ast7.Count | Should -Be 0 -Because ($ast7.Messages -join '; ')
    }

    It 'sanitizes config/applications.json, config/dns.json, and config/goodbyedpi.json to public DNS without broken or AI entries' -Tag 'E2E', 'Tier1', 'F1' {
        $appsPath = Join-Path $script:repoRoot 'config\applications.json'
        $appsObj = [System.IO.File]::ReadAllText($appsPath, $script:utf8NoBom) | ConvertFrom-Json
        $appKeys = @($appsObj.PSObject.Properties | ForEach-Object { $_.Name })
        foreach ($forbiddenApp in @('win11debloat', 'antigravity', 'antigravityide', 'revouninstaller')) {
            @($appKeys | Where-Object { [string]::Equals($_, $forbiddenApp, [StringComparison]::OrdinalIgnoreCase) }).Count | Should -Be 0 -Because "$forbiddenApp must not remain in applications.json"
        }

        $brokenApps = @(
            foreach ($prop in $appsObj.PSObject.Properties) {
                $val = $prop.Value
                $hasPm = $false
                foreach ($pmField in @('winget', 'choco', 'scoop')) {
                    if ($null -ne $val.PSObject.Properties[$pmField]) {
                        $pmVal = [string]$val.$pmField
                        if ((-not [string]::IsNullOrWhiteSpace($pmVal)) -and ($pmVal -ne 'na')) {
                            $hasPm = $true
                        }
                    }
                }
                if ((-not $hasPm) -and ($null -ne $val.PSObject.Properties['upstream']) -and ($null -ne $val.upstream) -and (-not [string]::IsNullOrWhiteSpace([string]$val.upstream.url))) {
                    $hasPm = $true
                }
                if (-not $hasPm) { $prop.Name }
            }
        )
        $brokenApps | Should -BeNullOrEmpty -Because 'every applications.json entry must have a package manager ID or valid upstream URL'

        $duplicateWinget = @(
            $appsObj.PSObject.Properties |
                Where-Object { (-not [string]::IsNullOrWhiteSpace([string]$_.Value.winget)) -and ([string]$_.Value.winget -ne 'na') } |
                Group-Object { ([string]$_.Value.winget).ToLowerInvariant() } |
                Where-Object { $_.Count -gt 1 } |
                ForEach-Object { $_.Name }
        )
        $duplicateWinget | Should -BeNullOrEmpty -Because 'applications.json must not contain duplicate winget package entries'

        $dnsPath = Join-Path $script:repoRoot 'config\dns.json'
        $dnsRaw = [System.IO.File]::ReadAllText($dnsPath, $script:utf8NoBom)
        ([regex]::IsMatch($dnsRaw, '23eaec|45\.90\.28\.234', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse
        $dnsObj = $dnsRaw | ConvertFrom-Json
        @($dnsObj.PSObject.Properties.Name) | Should -Be @('NextDNS')
        $dnsObj.NextDNS.Primary | Should -Be '45.90.28.0'
        $dnsObj.NextDNS.Secondary | Should -Be '45.90.30.0'
        $dnsObj.NextDNS.Primary6 | Should -Be '2a07:a8c0::'
        $dnsObj.NextDNS.Secondary6 | Should -Be '2a07:a8c1::'
        $dnsObj.NextDNS.RequiresProfileId | Should -BeTrue

        $gdpiPath = Join-Path $script:repoRoot 'config\goodbyedpi.json'
        $gdpiRaw = [System.IO.File]::ReadAllText($gdpiPath, $script:utf8NoBom)
        ([regex]::IsMatch($gdpiRaw, '23eaec|45\.90\.28\.234', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse
        $gdpiObj = $gdpiRaw | ConvertFrom-Json
        $backendNames = @($gdpiObj.DnsBackends.PSObject.Properties | ForEach-Object { $_.Name })
        $backendNames | Should -Contain 'Quad9'
        $backendNames | Should -Contain 'Cloudflare'
        $backendNames | Should -Contain 'AdGuard'
        $backendNames | Should -Contain 'NextDNS'

        $nextDnsProfiles = @(
            $gdpiObj.Profiles.PSObject.Properties | Where-Object {
                $null -ne $_.Value.PSObject.Properties['dnsBackend'] -and
                [string]::Equals([string]$_.Value.dnsBackend, 'NextDNS', [StringComparison]::OrdinalIgnoreCase)
            }
        )
        $nextDnsProfiles.Count | Should -Be 0
    }
}

Describe 'F1 Tier 2 - Hygiene Edge Cases and Profile Safety' -Tag 'E2E', 'Tier2', 'F1' {
    It 'keeps .gitignore free of UTF-8 mojibake while retaining required ignore rules' -Tag 'E2E', 'Tier2', 'F1' {
        $gitignorePath = Join-Path $script:repoRoot '.gitignore'
        Test-Path -LiteralPath $gitignorePath -PathType Leaf | Should -BeTrue

        $text = [System.IO.File]::ReadAllText($gitignorePath, $script:utf8NoBom)
        ([regex]::IsMatch($text, '\u00E2\u20AC\u201D|\u00E2\u20AC')) | Should -BeFalse
        ([regex]::IsMatch($text, 'Antigravity|AGENTS\.md|SPEC\.md|CLAUDE\.md|\.claude|\.gemini|\.codex', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse

        $lines = @($text -split "\r?\n" | ForEach-Object { $_.Trim() })
        $lines | Should -Contain 'testResults.xml'
        $lines | Should -Contain 'output/KaanUtil.ps1'
        $lines | Should -Contain 'tools/Logs/'
        $lines | Should -Contain 'tools/Reports/'
        $lines | Should -Contain 'tools/State/'
    }

    It 'excludes personal AI paths from functions/private/Get-KaanTrustedToolRoots.ps1' -Tag 'E2E', 'Tier2', 'F1' {
        $trustedPath = Join-Path $script:repoRoot 'functions\private\Get-KaanTrustedToolRoots.ps1'
        Test-Path -LiteralPath $trustedPath -PathType Leaf | Should -BeTrue

        $sourceText = [System.IO.File]::ReadAllText($trustedPath, $script:utf8NoBom)
        ([regex]::IsMatch($sourceText, '\.claude|\.gemini|\.codex|\.cursor|Antigravity', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse

        . $trustedPath
        $roots = @(Get-KaanTrustedToolRoots -IncludeUserData)
        foreach ($root in $roots) {
            ([regex]::IsMatch($root, '\\(\.claude|\.gemini|\.codex|\.cursor|Antigravity)(\\|$)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse
        }
    }

    It 'has zero references to Invoke-KaanCrysisEngineTweak in functions/public/Show-KaanDiagnosticsMenu.ps1' -Tag 'E2E', 'Tier2', 'F1' {
        $menuPath = Join-Path $script:repoRoot 'functions\public\Show-KaanDiagnosticsMenu.ps1'
        Test-Path -LiteralPath $menuPath -PathType Leaf | Should -BeTrue

        $menuText = [System.IO.File]::ReadAllText($menuPath, $script:utf8NoBom)
        ([regex]::IsMatch($menuText, 'Invoke-KaanCrysisEngineTweak', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($menuPath, [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0
        $matchingAstNodes = @($ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.CommandAst] -or
            $node -is [System.Management.Automation.Language.StringConstantExpressionAst]
        }, $true) | Where-Object {
            [regex]::IsMatch($_.Extent.Text, 'Invoke-KaanCrysisEngineTweak', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        })
        $matchingAstNodes.Count | Should -Be 0

        $repoRefHits = @(
            foreach ($dirName in @('scripts', 'functions', 'config', 'xaml')) {
                $dirPath = Join-Path $script:repoRoot $dirName
                if (Test-Path -LiteralPath $dirPath -PathType Container) {
                    foreach ($f in (Get-ChildItem -LiteralPath $dirPath -Recurse -File)) {
                        if ($f.Extension.ToLowerInvariant() -in @('.ps1', '.json', '.xaml')) {
                            $fileText = [System.IO.File]::ReadAllText($f.FullName, $script:utf8NoBom)
                            if ([regex]::IsMatch($fileText, 'Invoke-KaanCrysisEngineTweak', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
                                $f.FullName
                            }
                        }
                    }
                }
            }
        )
        $repoRefHits | Should -BeNullOrEmpty
    }

    It 'handles an unknown command via assets/KaanProfile.ps1 CommandNotFoundAction in PS 5.1 under 5 seconds without recursion hang' -Tag 'E2E', 'Tier2', 'F1' {
        $profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        Test-Path -LiteralPath $script:windowsPowerShell -PathType Leaf | Should -BeTrue

        $childScript = @'
$ErrorActionPreference = 'Stop'
. $env:KAAN_E2E_PROFILE_PATH
$sw = [System.Diagnostics.Stopwatch]::StartNew()
$caught = $false
try {
    & '__kaan_e2e_nonexistent_cmd_99999__'
} catch [System.Management.Automation.CommandNotFoundException] {
    $caught = $true
}
$sw.Stop()
[Console]::Out.WriteLine(('CAUGHT={0};MS={1}' -f $caught, $sw.ElapsedMilliseconds))
if (-not $caught) { exit 2 }
if ($sw.ElapsedMilliseconds -ge 5000) { exit 3 }
exit 0
'@
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($childScript))
        $res = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded" `
            -Environment @{ KAAN_E2E_PROFILE_PATH = $profilePath } `
            -TimeoutMs 15000

        $res.ExitCode | Should -Be 0 -Because $res.Combined
        $res.StdOut | Should -Match 'CAUGHT=True;MS=\d+'
        $res.ElapsedMs | Should -BeLessThan 5000
    }

    It 'reflects Python 3.13 and KaanUtil branding without Kagan Omega in config/appnavigation.json' -Tag 'E2E', 'Tier2', 'F1' {
        $navPath = Join-Path $script:repoRoot 'config\appnavigation.json'
        Test-Path -LiteralPath $navPath -PathType Leaf | Should -BeTrue

        $navText = [System.IO.File]::ReadAllText($navPath, $script:utf8NoBom)
        $navText | Should -Match 'Python 3\.13'
        $navText | Should -Not -Match 'Python 3\.12'
        ([regex]::IsMatch($navText, 'Ka\u011Fan Omega|Kagan Omega', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse
        $navText | Should -Match 'KaanUtil'
    }
}

Describe 'F2 Tier 1 - Integrity, Lint, Build and Entrypoint Contracts' -Tag 'E2E', 'Tier1', 'F2' {
    It 'passes Test-KaanIntegrity.ps1 in pwsh.exe with ExitCode 0 and Errors 0' -Tag 'E2E', 'Tier1', 'F2' {
        $script:pwshExe | Should -Not -BeNullOrEmpty
        $integrityPath = Join-Path $script:repoRoot 'Test-KaanIntegrity.ps1'
        Test-Path -LiteralPath $integrityPath -PathType Leaf | Should -BeTrue

        $childScript = @'
$result = . $env:KAAN_E2E_INTEGRITY_PATH |
    Where-Object { $null -ne $_ -and $_.PSObject.TypeNames -contains 'KaanUtil.IntegrityResult' } |
    Select-Object -Last 1
if ($null -eq $result) { exit 99 }
$summary = [pscustomobject]@{
    Passed      = [bool]$result.Passed
    ExitCode    = [int]$result.ExitCode
    Errors      = [int]$result.Counts.Errors
    IssuesCount = @($result.Issues).Count
}
[Console]::Out.WriteLine('__INTEGRITY_JSON__' + ($summary | ConvertTo-Json -Compress))
exit ([int]$result.ExitCode)
'@
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($childScript))
        $res = Invoke-KaanProcess-E2E -FileName $script:pwshExe `
            -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded" `
            -Environment @{ KAAN_E2E_INTEGRITY_PATH = $integrityPath } `
            -TimeoutMs 120000

        $res.ExitCode | Should -Be 0 -Because $res.Combined
        $match = [regex]::Match($res.StdOut, '__INTEGRITY_JSON__(\{[^\r\n]+\})')
        $match.Success | Should -BeTrue -Because $res.Combined
        $parsed = $match.Groups[1].Value | ConvertFrom-Json
        $parsed.Passed | Should -BeTrue
        $parsed.ExitCode | Should -Be 0
        $parsed.Errors | Should -Be 0
        $parsed.IssuesCount | Should -Be 0
    }

    It 'reports 0 Error or ParseError diagnostics from Invoke-ScriptAnalyzer across the repository' -Tag 'E2E', 'Tier1', 'F2' {
        $settingsPath = Join-Path $script:repoRoot 'lint\PSScriptAnalyser.ps1'
        Test-Path -LiteralPath $settingsPath -PathType Leaf | Should -BeTrue

        $pssaTempDir = Join-Path $TestDrive 'e2e-pssa-temp'
        if (-not (Test-Path -LiteralPath $pssaTempDir -PathType Container)) {
            New-Item -ItemType Directory -Path $pssaTempDir -Force | Out-Null
        }
        $enginePath = if (($PSVersionTable.PSEdition -eq 'Core') -and ($null -ne $script:pwshExe)) {
            $script:pwshExe
        } elseif ($null -ne $script:windowsPowerShell) {
            $script:windowsPowerShell
        } else {
            $script:pwshExe
        }
        $enginePath | Should -Not -BeNullOrEmpty

        $childScript = @'
$ErrorActionPreference = 'Stop'
Import-Module PSScriptAnalyzer -ErrorAction Stop
$pssaErrors = @()
$diagnostics = @(Invoke-ScriptAnalyzer -Path $env:KAAN_E2E_PSSA_PATH -Settings $env:KAAN_E2E_PSSA_SETTINGS -Severity @('Error', 'ParseError') -Recurse -ErrorVariable +pssaErrors)
if ($pssaErrors.Count -gt 0) {
    $errText = ($pssaErrors | ForEach-Object { $_.ToString() }) -join '; '
    throw ("PSScriptAnalyzer emitted errors: " + $errText)
}
$blocking = @($diagnostics | Where-Object {
    ([string]$_.Severity -eq 'Error') -or ([string]$_.Severity -eq 'ParseError')
})
$details = @($blocking | ForEach-Object { "$($_.ScriptPath):$($_.Line) [$($_.RuleName)] $($_.Message)" })
$summary = [pscustomobject]@{
    BlockingCount = $blocking.Count
    Details       = $details
}
[Console]::Out.WriteLine('__PSSA_JSON__' + ($summary | ConvertTo-Json -Depth 5 -Compress))
if ($blocking.Count -gt 0) {
    exit 1
}
exit 0
'@
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($childScript))
        $pssaEnv = @{
            KAAN_E2E_PSSA_PATH     = $script:repoRoot
            KAAN_E2E_PSSA_SETTINGS = $settingsPath
            TEMP                   = $pssaTempDir
            TMP                    = $pssaTempDir
        }
        $res = Invoke-KaanProcess-E2E -FileName $enginePath `
            -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded" `
            -Environment $pssaEnv `
            -TimeoutMs 120000

        $res.ExitCode | Should -Be 0 -Because $res.Combined
        $match = [regex]::Match($res.StdOut, '__PSSA_JSON__(\{[^\r\n]+\})')
        $match.Success | Should -BeTrue -Because $res.Combined
        $parsed = $match.Groups[1].Value | ConvertFrom-Json
        $detailList = if ($null -eq $parsed.Details) { @() } else { @($parsed.Details) }
        [int]$parsed.BlockingCount | Should -Be 0 -Because ($detailList -join '; ')
        $detailList.Count | Should -Be 0 -Because ($detailList -join '; ')
    }

    It 'builds an isolated TestDrive copy via Compile.ps1 with UTF-8 BOM, CRLF, stamps, and 0 AST errors in PS 5.1 and 7+ without modifying repo output' -Tag 'E2E', 'Tier1', 'F2' {
        $repoOutput = Join-Path $script:repoRoot 'output\KaanUtil.ps1'
        $repoOutputExisted = Test-Path -LiteralPath $repoOutput -PathType Leaf
        $repoOutputHashBefore = if ($repoOutputExisted) { (Get-FileHash -LiteralPath $repoOutput -Algorithm SHA256).Hash } else { $null }
        $repoOutputTimeBefore = if ($repoOutputExisted) { (Get-Item -LiteralPath $repoOutput).LastWriteTimeUtc } else { $null }

        $copyRoot = New-KaanBuildCopy-E2E -DestinationRoot (Join-Path $TestDrive 'e2e-compile-copy')
        $compilePath = Join-Path $copyRoot 'Compile.ps1'
        $engine = if ($script:pwshExe) { $script:pwshExe } else { $script:windowsPowerShell }
        $buildRes = Invoke-KaanProcess-E2E -FileName $engine `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $compilePath + '"') `
            -WorkingDirectory $copyRoot `
            -TimeoutMs 120000

        $buildRes.ExitCode | Should -Be 0 -Because $buildRes.Combined

        $builtFile = Join-Path $copyRoot 'output\KaanUtil.ps1'
        Test-Path -LiteralPath $builtFile -PathType Leaf | Should -BeTrue

        $fmt = Test-KaanUtf8BomAndCrlf-E2E -Path $builtFile
        $fmt.HasBom | Should -BeTrue
        $fmt.HasCrlf | Should -BeTrue
        $fmt.HasLoneLf | Should -BeFalse

        $lines = [System.IO.File]::ReadAllLines($builtFile, $script:utf8NoBom)
        $lines.Length | Should -BeGreaterThan 2
        $lines[0] | Should -Match '^# KaanCompileInputs: functions=\d+;config=\d+;locales=\d+$'
        $lines[1] | Should -Match '^# KaanCompileHash: [0-9A-Fa-f]{16}$'

        $ast5 = Get-KaanAstErrorCount-E2E -EnginePath $script:windowsPowerShell -TargetPath $builtFile
        $ast5.Count | Should -Be 0 -Because ($ast5.Messages -join '; ')
        $ast7 = Get-KaanAstErrorCount-E2E -EnginePath $script:pwshExe -TargetPath $builtFile
        $ast7.Count | Should -Be 0 -Because ($ast7.Messages -join '; ')

        if ($repoOutputExisted) {
            Test-Path -LiteralPath $repoOutput -PathType Leaf | Should -BeTrue
            (Get-FileHash -LiteralPath $repoOutput -Algorithm SHA256).Hash | Should -Be $repoOutputHashBefore
            (Get-Item -LiteralPath $repoOutput).LastWriteTimeUtc | Should -Be $repoOutputTimeBefore
        } else {
            Test-Path -LiteralPath $repoOutput | Should -BeFalse
        }
    }

    It 'exposes all 15 CLI parameters in Start-KaanUtil.ps1 and scripts/start.ps1 and parses cleanly in PS 5.1 and 7+' -Tag 'E2E', 'Tier1', 'F2' {
        $expectedParams = @(
            'Config', 'Preset', 'Offline', 'DryRun', 'Action',
            'Terminal', 'TUI', 'Gui', 'ApplyAll', 'Undo',
            'OnlyApps', 'Unattended', 'Silent', 'ImportConfig', 'ExportConfig'
        )
        $targets = @(
            (Join-Path $script:repoRoot 'Start-KaanUtil.ps1'),
            (Join-Path $script:repoRoot 'scripts\start.ps1')
        )

        foreach ($target in $targets) {
            Test-Path -LiteralPath $target -PathType Leaf | Should -BeTrue

            $ast5 = Get-KaanAstErrorCount-E2E -EnginePath $script:windowsPowerShell -TargetPath $target
            $ast5.Count | Should -Be 0 -Because "$target PS5.1: $($ast5.Messages -join '; ')"

            $ast7 = Get-KaanAstErrorCount-E2E -EnginePath $script:pwshExe -TargetPath $target
            $ast7.Count | Should -Be 0 -Because "$target PS7: $($ast7.Messages -join '; ')"

            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($target, [ref]$tokens, [ref]$errors)
            @($errors).Count | Should -Be 0
            $declared = @($ast.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
            foreach ($p in $expectedParams) {
                $declared | Should -Contain $p -Because "$target must declare -$p"
            }
        }
    }

    It 'verifies KaanUtil-Baslat.cmd is pure ASCII, CRLF-only, and BOM-free, and run.ps1 parses cleanly in PS 5.1 and 7+' -Tag 'E2E', 'Tier1', 'F2' {
        $cmdPath = Join-Path $script:repoRoot 'KaanUtil-Baslat.cmd'
        Test-Path -LiteralPath $cmdPath -PathType Leaf | Should -BeTrue

        $bytes = [System.IO.File]::ReadAllBytes($cmdPath)
        $bytes.Length | Should -BeGreaterThan 0
        ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse
        ($bytes.Length -ge 2 -and (($bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) -or ($bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF))) | Should -BeFalse

        $nonAsciiCount = @($bytes | Where-Object { $_ -gt 0x7F }).Count
        $nonAsciiCount | Should -Be 0

        $hasCrlf = $false
        $loneLf = 0
        $loneCr = 0
        for ($i = 0; $i -lt $bytes.Length; $i++) {
            if ($bytes[$i] -eq 0x0D) {
                if (($i + 1) -lt $bytes.Length -and $bytes[$i + 1] -eq 0x0A) {
                    $hasCrlf = $true
                    $i++
                } else {
                    $loneCr++
                }
            } elseif ($bytes[$i] -eq 0x0A) {
                $loneLf++
            }
        }
        $hasCrlf | Should -BeTrue
        $loneLf | Should -Be 0
        $loneCr | Should -Be 0

        $runPath = Join-Path $script:repoRoot 'run.ps1'
        Test-Path -LiteralPath $runPath -PathType Leaf | Should -BeTrue

        $ast5 = Get-KaanAstErrorCount-E2E -EnginePath $script:windowsPowerShell -TargetPath $runPath
        $ast5.Count | Should -Be 0 -Because ($ast5.Messages -join '; ')
        $ast7 = Get-KaanAstErrorCount-E2E -EnginePath $script:pwshExe -TargetPath $runPath
        $ast7.Count | Should -Be 0 -Because ($ast7.Messages -join '; ')
    }
}

Describe 'F2 Tier 2 - CLI Validation, Tamper Detection and Launcher Guards' -Tag 'E2E', 'Tier2', 'F2' {
    It 'rejects an invalid -Action in scripts/start.ps1 pre-elevation with exit code 4' -Tag 'E2E', 'Tier2', 'F2' {
        $startPath = Join-Path $script:repoRoot 'scripts\start.ps1'
        $res5 = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $startPath + '" -Action InvalidE2EAction')
        $res5.ExitCode | Should -Be 4 -Because $res5.Combined

        $res7 = Invoke-KaanProcess-E2E -FileName $script:pwshExe `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $startPath + '" -Action InvalidE2EAction')
        $res7.ExitCode | Should -Be 4 -Because $res7.Combined
    }

    It 'rejects conflicting mode switches in scripts/start.ps1 pre-elevation with exit code 4' -Tag 'E2E', 'Tier2', 'F2' {
        $startPath = Join-Path $script:repoRoot 'scripts\start.ps1'
        $guiTerm = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $startPath + '" -Gui -Terminal')
        $guiTerm.ExitCode | Should -Be 4 -Because $guiTerm.Combined

        $applyUndo = Invoke-KaanProcess-E2E -FileName $script:pwshExe `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $startPath + '" -ApplyAll -Undo')
        $applyUndo.ExitCode | Should -Be 4 -Because $applyUndo.Combined
    }

    It 'rejects unknown arguments in Start-KaanUtil.ps1 with exit code 4' -Tag 'E2E', 'Tier2', 'F2' {
        $launcherPath = Join-Path $script:repoRoot 'Start-KaanUtil.ps1'
        $badSwitch = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $launcherPath + '" -NoSuchE2ESwitch')
        $badSwitch.ExitCode | Should -Be 4 -Because $badSwitch.Combined

        $strayPositional = Invoke-KaanProcess-E2E -FileName $script:pwshExe `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $launcherPath + '" StrayE2EPositionalArg')
        $strayPositional.ExitCode | Should -Be 4 -Because $strayPositional.Combined
    }

    It 'detects tampered # KaanCompileHash in an isolated TestDrive copy and triggers Compile.ps1 rebuild or exits 2 when Compile.ps1 is absent' -Tag 'E2E', 'Tier2', 'F2' {
        # Case A: Tampered # KaanCompileHash with Compile.ps1 present triggers rebuild
        $tamperRoot = Join-Path $TestDrive 'e2e-tamper-rebuild'
        foreach ($sub in @('scripts', 'functions\private', 'config', 'output')) {
            New-Item -ItemType Directory -Path (Join-Path $tamperRoot $sub) -Force | Out-Null
        }
        Copy-Item -LiteralPath (Join-Path $script:repoRoot 'Start-KaanUtil.ps1') -Destination $tamperRoot -Force
        [System.IO.File]::WriteAllText((Join-Path $tamperRoot 'scripts\start.ps1'), "# stub`r`n", $script:utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path $tamperRoot 'scripts\main.ps1'), "# stub`r`n", $script:utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path $tamperRoot 'functions\private\Stub-E2E.ps1'), "# stub`r`n", $script:utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path $tamperRoot 'config\stub.json'), "{}`r`n", $script:utf8NoBom)

        $stubCompile = @'
[CmdletBinding()]
param()
$outDir = Join-Path $PSScriptRoot 'output'
if (-not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null
}
[System.IO.File]::WriteAllText((Join-Path $PSScriptRoot 'rebuilt.marker'), 'rebuilt')
$compiledBody = @"
# KaanCompileInputs: functions=1;config=1;locales=0
# KaanCompileHash: FFFFFFFFFFFFFFFF
[CmdletBinding()]
param()
exit 0
"@
[System.IO.File]::WriteAllText((Join-Path $outDir 'KaanUtil.ps1'), $compiledBody, (New-Object System.Text.UTF8Encoding($true)))
exit 0
'@
        [System.IO.File]::WriteAllText((Join-Path $tamperRoot 'Compile.ps1'), $stubCompile, (New-Object System.Text.UTF8Encoding($true)))

        $tamperedOutput = @"
# KaanCompileInputs: functions=1;config=1;locales=0
# KaanCompileHash: 0000000000000000
[CmdletBinding()]
param()
exit 0
"@
        $tamperedPath = Join-Path $tamperRoot 'output\KaanUtil.ps1'
        [System.IO.File]::WriteAllText($tamperedPath, $tamperedOutput, (New-Object System.Text.UTF8Encoding($true)))

        $pastUtc = [DateTime]::UtcNow.AddHours(-1)
        foreach ($item in (Get-ChildItem -LiteralPath $tamperRoot -Recurse -File)) {
            $item.LastWriteTimeUtc = $pastUtc
        }
        (Get-Item -LiteralPath $tamperedPath).LastWriteTimeUtc = [DateTime]::UtcNow

        $rebuildRes = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + (Join-Path $tamperRoot 'Start-KaanUtil.ps1') + '"') `
            -WorkingDirectory $tamperRoot
        $rebuildRes.ExitCode | Should -Be 0 -Because $rebuildRes.Combined
        Test-Path -LiteralPath (Join-Path $tamperRoot 'rebuilt.marker') -PathType Leaf | Should -BeTrue

        # Case B: Rebuild required when Compile.ps1 is absent exits with code 2
        $noCompilerRoot = Join-Path $TestDrive 'e2e-no-compiler'
        foreach ($sub in @('scripts', 'functions\private', 'config')) {
            New-Item -ItemType Directory -Path (Join-Path $noCompilerRoot $sub) -Force | Out-Null
        }
        Copy-Item -LiteralPath (Join-Path $script:repoRoot 'Start-KaanUtil.ps1') -Destination $noCompilerRoot -Force
        [System.IO.File]::WriteAllText((Join-Path $noCompilerRoot 'scripts\start.ps1'), "# stub`r`n", $script:utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path $noCompilerRoot 'functions\private\Stub-E2E.ps1'), "# stub`r`n", $script:utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path $noCompilerRoot 'config\stub.json'), "{}`r`n", $script:utf8NoBom)

        $noCompilerRes = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + (Join-Path $noCompilerRoot 'Start-KaanUtil.ps1') + '"') `
            -WorkingDirectory $noCompilerRoot
        $noCompilerRes.ExitCode | Should -Be 2 -Because $noCompilerRes.Combined
    }

    It 'runs KaanUtil-Baslat.cmd -Help and -Verify with exit code 0 without elevation and rejects empty non-trailing args or shell metacharacters with exit code 4' -Tag 'E2E', 'Tier2', 'F2' {
        $cmdExe = Join-Path $env:SystemRoot 'System32\cmd.exe'
        $launcherCmd = Join-Path $script:repoRoot 'KaanUtil-Baslat.cmd'
        $isolatedLocalAppData = Join-Path $TestDrive 'cmd-localappdata'
        New-Item -ItemType Directory -Path $isolatedLocalAppData -Force | Out-Null
        $envNoLog = @{
            KAANUTIL_LOG = '0'
            LocalAppData = $isolatedLocalAppData
        }

        $helpRes = Invoke-KaanProcess-E2E -FileName $cmdExe `
            -Arguments ('/d /s /c ""' + $launcherCmd + '" -Help"') `
            -Environment $envNoLog
        $helpRes.ExitCode | Should -Be 0 -Because $helpRes.Combined
        $helpRes.Combined | Should -Match 'KAAN WINDOWS TOOLBOX'

        $verifyRes = Invoke-KaanProcess-E2E -FileName $cmdExe `
            -Arguments ('/d /s /c ""' + $launcherCmd + '" -Verify"') `
            -Environment $envNoLog `
            -TimeoutMs 120000
        $verifyRes.ExitCode | Should -Be 0 -Because $verifyRes.Combined
        $verifyRes.Combined | Should -Match 'Butunluk taramasi temiz'

        $emptyArgRes = Invoke-KaanProcess-E2E -FileName $cmdExe `
            -Arguments ('/d /s /c ""' + $launcherCmd + '" "" -DryRun"') `
            -Environment $envNoLog
        $emptyArgRes.ExitCode | Should -Be 4 -Because $emptyArgRes.Combined

        $metaRes = Invoke-KaanProcess-E2E -FileName $cmdExe `
            -Arguments ('/d /s /c ""' + $launcherCmd + '" "-Bad^Switch&calc""') `
            -Environment $envNoLog
        $metaRes.ExitCode | Should -Be 4 -Because $metaRes.Combined
    }

    It 'validates run.ps1 invalid -Ref rejection, local clone dispatch, and unconfigured remote guard without network calls' -Tag 'E2E', 'Tier2', 'F2' {
        $runSrc = Join-Path $script:repoRoot 'run.ps1'
        Test-Path -LiteralPath $runSrc -PathType Leaf | Should -BeTrue
        $utf8BomLocal = New-Object System.Text.UTF8Encoding($true)

        # Case A: Invalid -Ref rejected with exit code 4 before network or elevation
        $invalidRefRoot = Join-Path $TestDrive 'e2e-run-invalid-ref'
        New-Item -ItemType Directory -Path $invalidRefRoot -Force | Out-Null
        $runInvalidCopy = Join-Path $invalidRefRoot 'run.ps1'
        Copy-Item -LiteralPath $runSrc -Destination $runInvalidCopy -Force

        $badRef5 = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $runInvalidCopy + '" -Ref "bad;calc"') `
            -WorkingDirectory $invalidRefRoot
        $badRef5.ExitCode | Should -Be 4 -Because $badRef5.Combined

        $badRef7 = Invoke-KaanProcess-E2E -FileName $script:pwshExe `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $runInvalidCopy + '" -Ref "../master"') `
            -WorkingDirectory $invalidRefRoot
        $badRef7.ExitCode | Should -Be 4 -Because $badRef7.Combined

        # Case B: Local clone detection dispatches Start-KaanUtil.ps1 without network calls
        $localRoot = Join-Path $TestDrive 'e2e-run-local-clone'
        New-Item -ItemType Directory -Path $localRoot -Force | Out-Null
        $runLocalCopy = Join-Path $localRoot 'run.ps1'
        Copy-Item -LiteralPath $runSrc -Destination $runLocalCopy -Force
        [System.IO.File]::WriteAllText((Join-Path $localRoot 'Compile.ps1'), "# stub compiler`r`nexit 0`r`n", $utf8BomLocal)
        $stubLauncher = "[System.IO.File]::WriteAllText((Join-Path `$PSScriptRoot 'local-launched.marker'), 'ok')`r`nexit 0`r`n"
        [System.IO.File]::WriteAllText((Join-Path $localRoot 'Start-KaanUtil.ps1'), $stubLauncher, $utf8BomLocal)

        $localRes = Invoke-KaanProcess-E2E -FileName $script:pwshExe `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $runLocalCopy + '"') `
            -WorkingDirectory $localRoot `
            -Environment @{ KAANUTIL_REPO = 'OWNER/REPO' }
        $localRes.ExitCode | Should -Be 0 -Because $localRes.Combined
        Test-Path -LiteralPath (Join-Path $localRoot 'local-launched.marker') -PathType Leaf | Should -BeTrue

        # Case C: Remote mode without local clone/compiled artifact fails closed on unconfigured repo with exit 4 and zero network calls
        $remoteRoot = Join-Path $TestDrive 'e2e-run-remote-guard'
        New-Item -ItemType Directory -Path $remoteRoot -Force | Out-Null
        $runRemoteCopy = Join-Path $remoteRoot 'run.ps1'
        Copy-Item -LiteralPath $runSrc -Destination $runRemoteCopy -Force

        $remoteEnv = @{
            KAANUTIL_REPO      = 'OWNER/REPO'
            KAANUTIL_DIST_BASE = $null
        }
        $remoteRes5 = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $runRemoteCopy + '"') `
            -WorkingDirectory $remoteRoot `
            -Environment $remoteEnv
        $remoteRes5.ExitCode | Should -Be 4 -Because $remoteRes5.Combined

        $remoteRes7 = Invoke-KaanProcess-E2E -FileName $script:pwshExe `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $runRemoteCopy + '"') `
            -WorkingDirectory $remoteRoot `
            -Environment $remoteEnv
        $remoteRes7.ExitCode | Should -Be 4 -Because $remoteRes7.Combined
    }
}
