#===========================================================================
# Tests - tools/distribution: the Cloudflare Worker that serves a private repository to irm | iex
#===========================================================================
# worker.js runs under Node against a fake GitHub (pester\distribution\worker.harness.mjs); nothing
# here reaches the network, Cloudflare or GitHub. Without Node those cases are skipped.

BeforeDiscovery {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:node = Get-Command -Name node.exe, node -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $script:harnessCases = @()
    if ($script:node) {
        $lines = & $script:node.Source (Join-Path $repoRoot 'pester\distribution\worker.harness.mjs') (Join-Path $repoRoot 'tools\distribution\worker.js') 2>$null
        $script:harnessCases = @($lines | Where-Object { $_ -like '{*' } | ForEach-Object {
                $result = $_ | ConvertFrom-Json
                @{ Name = $result.name; Pass = $result.pass; Detail = $result.detail }
            })
    }
    $script:runningAsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:distribution = Join-Path $script:repoRoot 'tools\distribution'
    $script:nodeExe = (Get-Command -Name node.exe, node -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}

Describe "Distribution Worker behaviour (Node, fake GitHub)" {
    It "has harness results to check" -Skip:(-not $script:node) -TestCases @(@{ CaseCount = $script:harnessCases.Count }) {
        $CaseCount | Should -BeGreaterThan 10
    }

    It "<Name>" -ForEach $script:harnessCases {
        $Pass | Should -BeTrue -Because $Detail
    }
}

Describe "Distribution Worker end to end" {
    It "runs the Worker's answer in Windows PowerShell like irm | iex, keeps run.ps1's parameters and elevates through the Worker" -Skip:($script:runningAsAdmin -or -not $script:node) {
        $key = 'Kaan_Test-Key-0123456789abcdef'
        $body = (& $script:nodeExe (Join-Path $script:repoRoot 'pester\distribution\worker.harness.mjs') (Join-Path $script:distribution 'worker.js') --emit-bootstrap (Join-Path $script:repoRoot 'run.ps1') $key) -join "`r`n"
        $LASTEXITCODE | Should -Be 0
        $bootstrapPath = Join-Path $TestDrive 'bootstrap.ps1'
        [IO.File]::WriteAllText($bootstrapPath, $body, [Text.UTF8Encoding]::new($false))

        # Start-Process only prints, so no UAC prompt appears and nothing is downloaded
        $printOnly = "function Start-Process { [CmdletBinding()] param(`$FilePath, `$ArgumentList, `$Verb) [Console]::Out.WriteLine('SP|' + `$Verb + '|' + (@(`$ArgumentList) -join ' ')) }"
        $command = "$printOnly`r`nGet-Content -Raw -LiteralPath '$($bootstrapPath.Replace("'", "''"))' | Invoke-Expression`r`n[Console]::Out.WriteLine('ALIVE|' + `$LASTEXITCODE)"
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        $powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $output = (& $powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded 2>&1 | ForEach-Object { [string]$_ }) -join "`n"

        $output | Should -Match "SP\|RunAs\|.*irm -Uri 'https://kaanutil\.test\.workers\.dev/k/$key/run\.ps1'"
        $output | Should -Not -Match 'raw\.githubusercontent\.com'
        $output | Should -Match 'ALIVE\|0'
    }
}

Describe "Distribution secrets stay out of the repository" {
    It "commits no token, and the configuration only names where secrets go" {
        foreach ($file in 'worker.js', 'wrangler.toml', 'Deploy-Worker.ps1') {
            $text = [IO.File]::ReadAllText((Join-Path $script:distribution $file))
            $text | Should -Not -Match '(?-i)\b(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}' -Because "$file must not hold a GitHub token"
            $text | Should -Not -Match '(?-i)github_pat_[A-Za-z0-9_]{20,}' -Because "$file must not hold a fine-grained token"
        }
        $toml = [IO.File]::ReadAllText((Join-Path $script:distribution 'wrangler.toml'))
        $toml | Should -Not -Match '(?m)^\s*(GITHUB_TOKEN|ACCESS_KEY)\s*='
    }

    It "keeps wrangler's local secret file and state out of git" {
        Push-Location -LiteralPath $script:repoRoot
        try {
            foreach ($path in 'tools/distribution/.dev.vars', 'tools/distribution/.wrangler/state.json', 'tools/distribution/node_modules/x.js', 'tools/distribution/.env') {
                git check-ignore -q -- $path
                $LASTEXITCODE | Should -Be 0 -Because "$path must be ignored"
            }
        } finally {
            Pop-Location
        }
    }

    It "lets wrangler ask for the GitHub token itself, so the value never passes through the deploy script" {
        $script = [IO.File]::ReadAllText((Join-Path $script:distribution 'Deploy-Worker.ps1'))
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseInput($script, [ref]$null, [ref]$errors)
        $errors | Should -BeNullOrEmpty
        $script | Should -Not -Match 'Read-Host'
        $tokenCalls = @($script -split "`r?`n" | Where-Object { $_ -match 'secret put GITHUB_TOKEN' -and $_ -match '&\s*\$script:npx' })
        $tokenCalls.Count | Should -Be 1
        $tokenCalls[0] | Should -Not -Match 'InputText|\|'
    }

    It "carries the token and Cloudflare setup guide in its Get-Help text" {
        $help = Get-Help (Join-Path $script:distribution 'Deploy-Worker.ps1') -Full
        $help.Synopsis | Should -Match 'Cloudflare'
        ($help.description | Out-String) | Should -Match 'Contents: Read-only'
        ($help.description | Out-String) | Should -Match 'secret put GITHUB_TOKEN'
    }

    It "answers with text/plain in UTF-8 and caches for five minutes" {
        $worker = [IO.File]::ReadAllText((Join-Path $script:distribution 'worker.js'))
        $worker | Should -Match "'Content-Type': 'text/plain; charset=utf-8'"
        $worker | Should -Match 'const CACHE_SECONDS = 300;'
        $worker | Should -Match 'public, max-age=\$\{CACHE_SECONDS\}'
    }
}
