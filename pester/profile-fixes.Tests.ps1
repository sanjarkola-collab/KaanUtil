#===========================================================================
# Tests - KaanProfile fixes: git shortcuts, sudo, dpi-baslat, grep streaming and more
#===========================================================================
# Only the functions under test are lifted out of the AST; git, admin and the KaanUtil functions
# are stand-ins, so nothing here runs git, opens a window or installs anything.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:profilePath = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
    $script:profileText = [IO.File]::ReadAllText($script:profilePath)
    $script:profileAst = [System.Management.Automation.Language.Parser]::ParseFile($script:profilePath, [ref]$null, [ref]$null)

    function Get-ProfileFunctionText {
        param([string]$Name)
        $definition = $script:profileAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq "global:$Name" }, $true)
        if (-not $definition) { throw "KaanProfile.ps1 does not define global:$Name" }
        $definition.Extent.Text
    }

    $script:lifted = 'gs', 'ga', 'gcommit', 'gp', 'gl', 'gd', 'gb', 'gco', 'sudo', 'Get-KaanProfileNativeSudo', 'dpi-baslat', 'grep', 'Write-KaanProfileTrace'
    foreach ($name in $script:lifted) { . ([scriptblock]::Create((Get-ProfileFunctionText -Name $name))) }
    Set-Variable -Name 'KaanProfileTrace' -Scope Global -Value ([System.Collections.Generic.List[string]]::new())

    # Stand-ins: a function named git is found before git.exe
    $script:gitCalls = [System.Collections.Generic.List[string]]::new()
    function global:git { $script:gitCalls.Add(($args | ForEach-Object { "<$_>" }) -join ' ') }
    function global:admin { $script:adminCalls++ }
    function global:Test-KaanProfileElevated { param([string]$Command, [object[]]$Arguments); $null = $Command, $Arguments;  $true }
    function global:Import-KaanProfileFunction { param([string]$Name); $null = $Name;  $true }
    function global:Install-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidAssignmentToAutomaticVariable', '', Justification = 'Mock mirrors target function parameter name (-Profile).')] param([string]$Profile, [switch]$DryRun) $script:installed = @{ Profile = $Profile; DryRun = [bool]$DryRun } }
}

AfterAll {
    foreach ($name in $script:lifted + @('git', 'admin', 'Test-KaanProfileElevated', 'Import-KaanProfileFunction', 'Install-KaanGoodbyeDpi')) {
        Remove-Item -Path "function:\$name" -ErrorAction SilentlyContinue
    }
    Remove-Variable -Name KaanProfileTrace -Scope Global -ErrorAction SilentlyContinue
}

Describe "git shortcuts" {
    BeforeEach { $script:gitCalls.Clear() }

    It "<Call> runs git <Expected>" -ForEach @(
        @{ Call = 'ga'; Expected = '<add> <-A>' }
        @{ Call = 'ga src/a.ps1'; Expected = '<add> <src/a.ps1>' }
        @{ Call = 'gcommit'; Expected = '<commit> <-m> <update>' }
        @{ Call = 'gcommit hata duzeltildi bugun'; Expected = '<commit> <-m> <hata duzeltildi bugun>' }
        @{ Call = 'gco'; Expected = '<checkout> <main>' }
        @{ Call = 'gco -b yeni-dal'; Expected = '<checkout> <-b> <yeni-dal>' }
        @{ Call = 'gp origin master'; Expected = '<push> <origin> <master>' }
        @{ Call = 'gp'; Expected = '<push>' }
        @{ Call = 'gl'; Expected = '<log> <--oneline> <-n> <10>' }
        @{ Call = 'gl --stat'; Expected = '<log> <--oneline> <-n> <10> <--stat>' }
        @{ Call = 'gd --cached'; Expected = '<diff> <--cached>' }
        @{ Call = 'gb'; Expected = '<branch> <-a>' }
        @{ Call = 'gb -d eski'; Expected = '<branch> <-d> <eski>' }
        @{ Call = 'gs'; Expected = '<status> <-sb>' }
    ) {
        # The function itself: in this test host the built-in gp / gl aliases are still there (the
        # profile's own load-time removal is checked in a real shell below)
        $parts = @($Call -split ' ')
        $rest = @($parts | Select-Object -Skip 1)
        & (Get-Command -Name $parts[0] -CommandType Function) @rest

        $script:gitCalls | Should -Be @($Expected)
    }

    It "frees gp and gl from the built-in aliases that ran Get-ItemProperty and Get-Location instead" {
        $exe = (Get-Process -Id $PID).Path
        $result = & $exe -NoProfile -NoLogo -Command ". '$($script:profilePath)' 6>`$null; (Get-Command gp).CommandType; (Get-Command gl).CommandType"
        @($result | Select-Object -Last 2) | Should -Be @('Function', 'Function')
    }
}

Describe "sudo" {
    BeforeEach {
        $script:adminCalls = 0
        $script:fakeSudo = Join-Path $TestDrive 'fake-sudo.ps1'
        $script:sudoLog = Join-Path $TestDrive 'sudo-args.txt'
        Set-Content -LiteralPath $script:fakeSudo -Value ("Set-Content -LiteralPath '{0}' -Value (`$args -join '|')" -f $script:sudoLog)
        Remove-Item -LiteralPath $script:sudoLog -ErrorAction SilentlyContinue
        Mock Write-Host { }
    }

    It "hands a command to Windows' own sudo, with every argument" {
        Mock Get-KaanProfileNativeSudo { $script:fakeSudo }

        sudo netsh winsock reset

        Get-Content -LiteralPath $script:sudoLog | Should -Be 'netsh|winsock|reset'
        $script:adminCalls | Should -Be 0
    }

    It "opens an elevated shell when no command is given" {
        Mock Get-KaanProfileNativeSudo { $script:fakeSudo }

        sudo

        $script:adminCalls | Should -Be 1
        Test-Path -LiteralPath $script:sudoLog | Should -BeFalse
    }

    It "says the command did not run when Windows has no sudo, and opens the shell" {
        Mock Get-KaanProfileNativeSudo { $null }

        sudo netsh winsock reset

        $script:adminCalls | Should -Be 1
        Should -Invoke Write-Host -ParameterFilter { "$Object" -like '*komut calistirilmadi*' }
    }

    It "only trusts sudo.exe in System32, never one found on PATH" {
        (Get-ProfileFunctionText -Name 'Get-KaanProfileNativeSudo') | Should -Match "Join-Path \`$env:SystemRoot 'System32\\sudo\.exe'"
        (Get-ProfileFunctionText -Name 'sudo') | Should -Not -Match 'Get-Command\s+(-Name\s+)?sudo'
    }
}

Describe "dpi-baslat" {
    BeforeEach { $script:installed = $null }

    It "passes -DryRun on, so a preview never installs" {
        dpi-baslat Superonline -DryRun

        $script:installed.Profile | Should -Be 'Superonline'
        $script:installed.DryRun | Should -BeTrue
    }

    It "keeps the profile in the elevation hint" {
        Mock Test-KaanProfileElevated { $script:hintArguments = $Arguments; $false }

        dpi-baslat TurkNet

        $script:hintArguments | Should -Be @('-Profile', 'TurkNet')
        $script:installed | Should -BeNullOrEmpty
    }

    It "refuses a profile name Install-KaanGoodbyeDpi does not know" {
        { dpi-baslat Bilinmeyen } | Should -Throw
    }
}

Describe "grep streaming" {
    It "emits each matching line as it arrives, before the pipeline ends" {
        $seen = [System.Collections.Generic.List[string]]::new()
        try {
            & { 'hata 1'; 'tamam'; throw 'akis kesildi' } | grep hata | ForEach-Object { $seen.Add($_.Line) }
        } catch { $null = $_ }

        $seen | Should -Be @('hata 1')
    }

    It "still searches objects as the table they print as" {
        $found = @([pscustomobject]@{ Name = 'chrome'; Id = 1 }, [pscustomobject]@{ Name = 'notepad'; Id = 2 } | grep chrome)

        $found.Count | Should -Be 1
        $found[0].Line | Should -Match 'chrome'
    }

    It "matches a capital I with -i on Turkish Windows and leaves the culture as it was" {
        $saved = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            @('INFO hazir', 'debug' | grep -i 'info' | ForEach-Object { $_.Line }) | Should -Be @('INFO hazir')
            [System.Threading.Thread]::CurrentThread.CurrentCulture.Name | Should -Be 'tr-TR'
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $saved
        }
    }
}

Describe "Other profile fixes, by their code" {
    It "reads winget's output to the end instead of spinning while it closes" {
        $script:profileText | Should -Not -Match 'while \(-not \$proc\.HasExited\)'
        $script:profileText | Should -Match 'while \(\$null -ne \(\$line = \$proc\.StandardOutput\.ReadLine\(\)\)\)'
    }

    It "tracerate asks Python where pip put the script instead of one fixed Python 3.13 path" {
        $tracerate = Get-ProfileFunctionText -Name 'tracerate'
        $tracerate | Should -Not -Match '\$cand = "\$env:LOCALAPPDATA\\Programs\\Python\\Python313\\Scripts\\tracerate\.exe"'
        $tracerate | Should -Match "sysconfig\.get_path\('scripts'\)"
    }

    It "the fallback speed test skips dead random4000x4000.jpg and measures the download directly on Cloudflare" {
        $function = $script:profileAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'global:Invoke-ArsenikOoklaEngine' }, $true)
        $function | Should -Not -BeNullOrEmpty
        $function.Extent.Text | Should -Not -Match 'random4000x4000\.jpg'
        $function.Extent.Text | Should -Match 'speed\.cloudflare\.com/__down\?bytes=25000000'
        $function.Extent.Text | Should -Match 'Engine\s+=\s+\$dlEngine'
    }
}

Describe "CommandNotFoundAction" {
    It "completes promptly without infinite recursion on unknown commands and resolves valid fallbacks" {
        $exe = (Get-Process -Id $PID).Path
        $probeFile = Join-Path $TestDrive 'cmdnotfound-probe.ps1'
        $stdoutFile = Join-Path $TestDrive 'cmdnotfound-out.txt'
        $probeScript = @"
. '$($script:profilePath)' 6>`$null
`$null = Get-Command 'nonexistent_probe_xyz' -ErrorAction SilentlyContinue
`$null = Get-Command -Name '-nonexistent_probe_xyz' -ErrorAction SilentlyContinue
try { & 'nonexistent_probe_xyz' 2>`$null } catch { }
function global:kaanprobetest { 'FALLBACK_HIT' }
function global:guncelledummy { 'TR_HIT' }
`$r1 = & '-kaanprobetest'
`$r2 = & 'kaan-probe-test'
`$r3 = & 'güncelledummy'
Write-Output ("PROBE_OK|{0}|{1}|{2}" -f `$r1, `$r2, `$r3)
"@
        [System.IO.File]::WriteAllText($probeFile, $probeScript, [System.Text.UTF8Encoding]::new($true))
        $proc = Start-Process -FilePath $exe -ArgumentList @('-NoLogo', '-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', $probeFile) -RedirectStandardOutput $stdoutFile -PassThru -WindowStyle Hidden
        try {
            $null = $proc.Handle
            $finished = $proc.WaitForExit(5000)
            if ($finished) {
                $proc.WaitForExit()
            } else {
                $proc.Kill()
            }
            $finished | Should -BeTrue
            $proc.ExitCode | Should -Be 0
            $out = (Get-Content -LiteralPath $stdoutFile -Raw).Trim()
            $out | Should -Match 'PROBE_OK\|FALLBACK_HIT\|FALLBACK_HIT\|TR_HIT$'
        } finally {
            if (-not $proc.HasExited) { $proc.Kill() }
        }
    }
}
