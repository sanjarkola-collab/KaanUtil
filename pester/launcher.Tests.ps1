#===========================================================================
# Tests - run.ps1 one-liner bootstrap and the batch launcher's file format
#===========================================================================
# Nothing here downloads, elevates or starts KaanUtil. run.ps1 is exercised in child Windows
# PowerShell processes that stop before any network or UAC call (invalid -Ref) or that replace
# Start-Process with a function that only prints its arguments.

BeforeDiscovery {
    $script:runningAsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:runScript = Join-Path $script:repoRoot "run.ps1"
    $script:runText = [IO.File]::ReadAllText($script:runScript)
    $script:windowsPowerShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'

    function script:Invoke-KaanLauncherChild {
        # Runs <Prelude>; then run.ps1 through "Get-Content | iex" in a fresh Windows PowerShell,
        # exactly how "irm <url> | iex" runs it, then <Postlude>, and returns everything the child printed
        param([string]$Prelude, [string]$Postlude = '')
        $quotedScript = $script:runScript.Replace("'", "''")
        $command = "$Prelude`r`nGet-Content -Raw -LiteralPath '$quotedScript' | Invoke-Expression`r`n$Postlude`r`n[Console]::Out.WriteLine('ALIVE|' + `$LASTEXITCODE)"
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        $output = & $script:windowsPowerShell -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded 2>&1
        return (@($output | ForEach-Object { [string]$_ }) -join "`n")
    }
}

Describe "run.ps1 download source" {
    It "fetches release assets, because output\KaanUtil.ps1 is git-ignored and never on raw.githubusercontent.com" {
        $script:runText | Should -Match 'releases/latest/download'
        $script:runText | Should -Match 'releases/download/'
        $script:runText | Should -Not -Match '\$KaanRawBase/output'
    }

    It "asks for the asset names the release workflow uploads" {
        $workflow = [IO.File]::ReadAllText((Join-Path $script:repoRoot '.github\workflows\ci-release.yml'))
        $releaseStep = $workflow.Substring($workflow.IndexOf('softprops/action-gh-release'))
        $releaseStep | Should -Match 'output/KaanUtil\.ps1'
        $releaseStep | Should -Match 'output/release-checksums\.txt'
        $script:runText | Should -Match '\$KaanReleaseBase/KaanUtil\.ps1'
        $script:runText | Should -Match '\$KaanReleaseBase/release-checksums\.txt'
    }

    It "documents the default branch the one-liner really lives on" {
        $script:runText | Should -Not -Match 'raw\.githubusercontent\.com/<repo>/main/'
        $script:runText | Should -Match 'raw\.githubusercontent\.com/<repo>/master/run\.ps1'
    }
}

Describe "run.ps1 does not close the caller's shell" {
    It "calls exit only in the branch that runs when it is a script file" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($script:runScript, [ref]$null, [ref]$null)
        $exits = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.ExitStatementAst] }, $true))
        $exits.Count | Should -Be 1
        $guard = $null
        for ($parent = $exits[0].Parent; $null -ne $parent; $parent = $parent.Parent) {
            if ($parent -is [System.Management.Automation.Language.IfStatementAst]) { $guard = $parent; break }
        }
        $guard | Should -Not -BeNullOrEmpty
        $guard.Clauses[0].Item1.Extent.Text | Should -Match 'ExternalScript'
    }

    It "reports the exit code through `$LASTEXITCODE and keeps an irm | iex shell alive" {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_REF = 'bad;ref'"

        $output | Should -Match 'Gecersiz -Ref'
        $output | Should -Match 'ALIVE\|4'
    }

    It "still exits with the code when run as a script file" {
        & $script:windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File $script:runScript -Ref 'bad;ref' *>$null

        $LASTEXITCODE | Should -Be 4
    }

    It "leaves no helper function or variable behind in the caller's session" {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_REF = 'bad;ref'" -Postlude "[Console]::Out.WriteLine('LEFT|' + @(Get-Command Invoke-KaanBootstrap, Test-KaanRepositoryConfigured -ErrorAction SilentlyContinue).Count + '|' + @(Get-Variable KaanBootstrapExit -ErrorAction SilentlyContinue).Count)"

        $output | Should -Match 'ALIVE\|4'
        $output | Should -Match 'LEFT\|0\|0'
    }
}

Describe "run.ps1 elevation bootstrap" {
    BeforeAll {
        # Not reached from an elevated shell: the child would go on to download the package
        $script:printOnlyStartProcess = "function Start-Process { [CmdletBinding()] param(`$FilePath, `$ArgumentList, `$Verb) [Console]::Out.WriteLine('SP|' + `$Verb + '|' + (@(`$ArgumentList) -join ' ')) }"
    }

    It "pins the elevated run to the requested release tag" -Skip:$script:runningAsAdmin {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_REPO = 'acme/kaan-fork'; `$env:KAANUTIL_REF = 'v1.2.3'; $script:printOnlyStartProcess"

        $output | Should -Match 'SP\|RunAs\|'
        $output | Should -Match "KAANUTIL_REF = 'v1\.2\.3'"
        $output | Should -Match 'raw\.githubusercontent\.com/acme/kaan-fork/v1\.2\.3/run\.ps1'
        $output | Should -Match 'ALIVE\|0'
    }

    It "reads run.ps1 itself from the default branch when the latest release is wanted" -Skip:$script:runningAsAdmin {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_REPO = 'acme/kaan-fork'; Remove-Item Env:\KAANUTIL_REF -ErrorAction SilentlyContinue; $script:printOnlyStartProcess"

        $output | Should -Match "KAANUTIL_REF = 'latest'"
        $output | Should -Match 'raw\.githubusercontent\.com/acme/kaan-fork/master/run\.ps1'
    }

    It "treats the old branch-name defaults as the latest release" -Skip:$script:runningAsAdmin {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_REPO = 'acme/kaan-fork'; `$env:KAANUTIL_REF = 'main'; $script:printOnlyStartProcess"

        $output | Should -Match "KAANUTIL_REF = 'latest'"
        $output | Should -Not -Match "KAANUTIL_REF = 'main'"
    }
}
