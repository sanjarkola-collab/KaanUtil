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

    It "fetches run.ps1 again from the distribution Worker when elevating, for a private repository" -Skip:$script:runningAsAdmin {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_DIST_BASE = 'https://kaanutil.example.workers.dev/k/abcdefghijklmnop/'; Remove-Item Env:\KAANUTIL_REF -ErrorAction SilentlyContinue; $script:printOnlyStartProcess"

        $output | Should -Match "irm -Uri 'https://kaanutil\.example\.workers\.dev/k/abcdefghijklmnop/run\.ps1'"
        $output | Should -Not -Match 'raw\.githubusercontent\.com'
        $output | Should -Match 'ALIVE\|0'
    }

    It "puts a pinned release tag into the distribution path" -Skip:$script:runningAsAdmin {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_DIST_BASE = 'https://kaanutil.example.workers.dev'; `$env:KAANUTIL_REF = 'v1.2.3'; $script:printOnlyStartProcess"

        $output | Should -Match "irm -Uri 'https://kaanutil\.example\.workers\.dev/tag/v1\.2\.3/run\.ps1'"
    }

    It "ignores a distribution address that could break out of the quoted elevation command" -Skip:$script:runningAsAdmin {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_DIST_BASE = 'https://evil.example/x''; calc; ''y'; Remove-Item Env:\KAANUTIL_REF -ErrorAction SilentlyContinue; $script:printOnlyStartProcess"

        $output | Should -Match 'KAANUTIL_DIST_BASE gecersiz'
        $output | Should -Match 'raw\.githubusercontent\.com/sanjarkola-collab/KaanUtil/master/run\.ps1'
        $output | Should -Not -Match 'SP\|RunAs\|.*calc'
    }

    It "has no line starting with '@, so the Worker can wrap it in a here-string" {
        $script:runText | Should -Not -Match "(?m)^'@"
    }

    It "treats the old branch-name defaults as the latest release" -Skip:$script:runningAsAdmin {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_REPO = 'acme/kaan-fork'; `$env:KAANUTIL_REF = 'main'; $script:printOnlyStartProcess"

        $output | Should -Match "KAANUTIL_REF = 'latest'"
        $output | Should -Not -Match "KAANUTIL_REF = 'main'"
    }

    It "forwards KAANUTIL_REPO into the elevated bootstrap command so forks do not fall back to upstream" -Skip:$script:runningAsAdmin {
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_REPO = 'acme/kaan-fork'; `$env:KAANUTIL_REF = 'v1.2.3'; $script:printOnlyStartProcess"

        $output | Should -Match "KAANUTIL_REPO = 'acme/kaan-fork'"
    }

    It "validates KaanRepositorySlug with culture-invariant regex and embeds KAANUTIL_REPO in the elevation bootstrap" {
        $script:runText | Should -Match "\`$KaanRepositorySlug -cnotmatch '\^\[A-Za-z0-9\._-\]\+/\[A-Za-z0-9\._-\]\+\`$'"
        $script:runText | Should -Match 'if \(-not \(Test-KaanRepositoryConfigured\)\)'
        $script:runText | Should -Match "\`$env:KAANUTIL_REPO = '\`$KaanRepositorySlug'"
    }

    It "rejects invalid -Preset, -Config and -OnlyApps before elevation with exit 4" {
        & $script:windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File $script:runScript -Preset 'bad;preset' *>$null
        $LASTEXITCODE | Should -Be 4

        & $script:windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File $script:runScript -Config "http://insecure.example/c.json" *>$null
        $LASTEXITCODE | Should -Be 4

        & $script:windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File $script:runScript -OnlyApps '7zip;calc' *>$null
        $LASTEXITCODE | Should -Be 4
    }

    It "forwards validated remote run parameters through KAANUTIL_ARGS_B64 across elevation" -Skip:$script:runningAsAdmin {
        $payload = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes((@{
            Preset     = 'Gaming'
            DryRun     = $true
            ApplyAll   = $false
            Config     = 'https://example.com/kaan.json'
            OnlyApps   = @('7zip', 'git')
            Undo       = $false
            Offline    = $true
            Terminal   = $false
            Unattended = $true
        } | ConvertTo-Json -Compress)))
        $output = Invoke-KaanLauncherChild -Prelude "`$env:KAANUTIL_REPO = 'acme/kaan-fork'; `$env:KAANUTIL_ARGS_B64 = '$payload'; $script:printOnlyStartProcess"

        $output | Should -Match 'SP\|RunAs\|'
        $m = [regex]::Match($output, "KAANUTIL_ARGS_B64 = '([A-Za-z0-9+/=]+)'")
        $m.Success | Should -BeTrue
        $decoded = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($m.Groups[1].Value)) | ConvertFrom-Json
        $decoded.Preset | Should -Be 'Gaming'
        [bool]$decoded.DryRun | Should -BeTrue
        $decoded.Config | Should -Be 'https://example.com/kaan.json'
        ($decoded.OnlyApps -join ',') | Should -Be '7zip,git'
        [bool]$decoded.Offline | Should -BeTrue
        [bool]$decoded.Unattended | Should -BeTrue
        $output | Should -Match 'ALIVE\|0'
    }
}

Describe "KaanUtil-Baslat.cmd" {
    BeforeAll {
        $script:launcherCmd = Join-Path $script:repoRoot "KaanUtil-Baslat.cmd"
        $script:launcherText = [IO.File]::ReadAllText($script:launcherCmd)

        function script:Invoke-KaanBaslat {
            # Runs the real launcher through cmd.exe with -Help-style arguments that never start
            # PowerShell tools, no log file, and returns the exit code and the printed text
            param([string]$ArgumentText)
            $startInfo = New-Object System.Diagnostics.ProcessStartInfo
            $startInfo.FileName = Join-Path $env:SystemRoot 'System32\cmd.exe'
            $startInfo.Arguments = '/d /s /c ""' + $script:launcherCmd + '" ' + $ArgumentText + '"'
            $startInfo.UseShellExecute = $false
            $startInfo.RedirectStandardOutput = $true
            $startInfo.RedirectStandardError = $true
            $startInfo.RedirectStandardInput = $true
            $startInfo.CreateNoWindow = $true
            $startInfo.EnvironmentVariables['KAANUTIL_LOG'] = '0'
            $process = [System.Diagnostics.Process]::Start($startInfo)
            $process.StandardInput.Close()
            $text = $process.StandardOutput.ReadToEnd() + $process.StandardError.ReadToEnd()
            $process.WaitForExit()
            return [pscustomobject]@{ ExitCode = $process.ExitCode; Text = $text }
        }
    }

    It "rejects an empty argument that is followed by others instead of dropping it and opening the menu" {
        $result = Invoke-KaanBaslat -ArgumentText '"" -DryRun'

        $result.ExitCode | Should -Be 4
        $result.Text | Should -Match 'Bos arguman'
    }

    It "rejects an empty value in the middle of the arguments" {
        (Invoke-KaanBaslat -ArgumentText '-Preset "" -DryRun').ExitCode | Should -Be 4
    }

    It "ignores an empty argument at the very end" {
        $result = Invoke-KaanBaslat -ArgumentText '-Help ""'

        $result.ExitCode | Should -Be 0
        $result.Text | Should -Match 'KAAN WINDOWS TOOLBOX'
    }

    It "captures its own path and the caller's directory before delayed expansion and pushd, so '!' survives and the elevated child starts where the caller was" {
        $delayed = $script:launcherText.IndexOf('setlocal EnableDelayedExpansion')
        $pushd = $script:launcherText.IndexOf('pushd "!LAUNCHER_DIR!"')
        $self = $script:launcherText.IndexOf('set "SELF_CMD=%~f0"')
        $cwd = $script:launcherText.IndexOf('set "KAANUTIL_CALLER_CWD=%CD%"')

        $self | Should -BeGreaterThan -1
        $cwd | Should -BeGreaterThan -1
        $self | Should -BeLessThan $delayed
        $cwd | Should -BeLessThan $delayed
        $cwd | Should -BeLessThan $pushd
        [regex]::Matches($script:launcherText, 'set "SELF_CMD=').Count | Should -Be 1
        [regex]::Matches($script:launcherText, 'set "KAANUTIL_CALLER_CWD=').Count | Should -Be 1
    }

    It "never elevates again from an elevated child and delegates elevation to Start-KaanUtil.ps1 / scripts/start.ps1" {
        $launcherLines = @($script:launcherText -split "`r?`n")
        $launcherLines.Count | Should -BeLessThan 150
        $script:launcherText | Should -Not -Match '-Verb RunAs'
        $script:launcherText | Should -Not -Match 'net\.exe" session'
        $script:launcherText | Should -Not -Match '[^\x00-\x7F]'
        $bytes = [IO.File]::ReadAllBytes($script:launcherCmd)
        ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse
    }

    It "routes -KaanSuite and deprecated -CrysisDaye/-CrysisDayi aliases in Start-KaanUtil.ps1" {
        $startLauncherText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'Start-KaanUtil.ps1'), [Text.Encoding]::UTF8)
        $startLauncherText | Should -Match "KaanSuite\s*=\s*'KaanSuite'"
        $startLauncherText | Should -Match "CrysisDaye\s*=\s*'KaanSuite'"
        $startLauncherText | Should -Match "CrysisDayi\s*=\s*'KaanSuite'"
        $startLauncherText | Should -Match 'kullanimdan kalkacaktir'
    }

    It "lists -KaanSuite and deprecated -CrysisDayi in -Help" {
        $result = Invoke-KaanBaslat -ArgumentText '-Help'
        $result.ExitCode | Should -Be 0
        $result.Text | Should -Match '-KaanSuite\s+'
        $result.Text | Should -Match '-CrysisDayi\s+\[DEPRECATED\]'
    }
}

Describe "scripts/start.ps1 elevation relaunch" {
    BeforeAll {
        $script:startPath = Join-Path $script:repoRoot 'scripts\start.ps1'
        $script:startAst = [System.Management.Automation.Language.Parser]::ParseFile($script:startPath, [ref]$null, [ref]$null)
        foreach ($functionName in @('Resolve-WinUtilLaunchPath', 'Get-WinUtilElevationDirectory')) {
            $script:wanted = $functionName
            $definition = $script:startAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $script:wanted }, $true)
            if (-not $definition) { throw "scripts\start.ps1 does not define $functionName" }
            . ([scriptblock]::Create($definition.Extent.Text))
        }
    }

    AfterEach {
        Remove-Item -LiteralPath Env:\KAANUTIL_CALLER_CWD -ErrorAction SilentlyContinue
        Set-Location -LiteralPath $script:repoRoot
    }

    Context "Resolve-WinUtilLaunchPath" {
        It "makes a relative path absolute against the folder the caller started from" {
            $caller = Join-Path $TestDrive 'cagiran'
            $null = New-Item -ItemType Directory -Path $caller
            $env:KAANUTIL_CALLER_CWD = $caller

            Resolve-WinUtilLaunchPath -Path '.\ayarlar\secim.json' | Should -Be (Join-Path $caller 'ayarlar\secim.json')
        }

        It "uses the current location when no caller folder was passed or it no longer exists" {
            Set-Location -LiteralPath $TestDrive
            Resolve-WinUtilLaunchPath -Path 'secim.json' | Should -Be (Join-Path $TestDrive 'secim.json')

            $env:KAANUTIL_CALLER_CWD = Join-Path $TestDrive 'silinmis'
            Resolve-WinUtilLaunchPath -Path 'secim.json' | Should -Be (Join-Path $TestDrive 'secim.json')
        }

        It "leaves URLs, rooted paths, ~ paths and empty values alone" {
            $env:KAANUTIL_CALLER_CWD = $TestDrive
            Resolve-WinUtilLaunchPath -Path 'https://example.test/secim.json' | Should -Be 'https://example.test/secim.json'
            Resolve-WinUtilLaunchPath -Path 'C:\ayar\secim.json' | Should -Be 'C:\ayar\secim.json'
            Resolve-WinUtilLaunchPath -Path '\sunucu\pay\secim.json' | Should -Be '\sunucu\pay\secim.json'
            Resolve-WinUtilLaunchPath -Path '~\secim.json' | Should -Be '~\secim.json'
            Resolve-WinUtilLaunchPath -Path '' | Should -Be ''
        }
    }

    Context "Get-WinUtilElevationDirectory" {
        It "gives the elevated child the folder this process is in" {
            Set-Location -LiteralPath $TestDrive

            Get-WinUtilElevationDirectory | Should -Be (Get-Item -LiteralPath $TestDrive).FullName
        }

        It "returns nothing outside the file system, where a working directory has no meaning" {
            Set-Location -LiteralPath 'Env:\'

            Get-WinUtilElevationDirectory | Should -BeNullOrEmpty
        }
    }

    Context "source contract" {
        It "elevates the host it runs in by full path, never a PATH lookup of pwsh" {
            $text = [IO.File]::ReadAllText($script:startPath)
            $text | Should -Not -Match 'Get-Command pwsh'
            $text | Should -Match 'Join-Path \$PSHOME'
        }

        It "starts every elevated child in a working directory and forwards a resolved -Config" {
            $elevations = @($script:startAst.FindAll({
                        param($node)
                        $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq 'Start-Process' -and
                        (@($node.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] -and $_.ParameterName -eq 'Verb' }).Count -gt 0)
                    }, $true))
            $elevations.Count | Should -Be 3
            foreach ($elevation in $elevations) {
                $elevation.Extent.Text | Should -Match '@kaanElevationStart' -Because 'an elevated child without -WorkingDirectory starts in System32'
            }
            [IO.File]::ReadAllText($script:startPath) | Should -Match '\$Config = Resolve-WinUtilLaunchPath -Path \$Config'
        }
    }
}
