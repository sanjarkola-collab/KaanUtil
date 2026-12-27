#===========================================================================
# Tests - Parallel winget package cache (argument quoting, timeout kill)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    . (Join-Path $script:repoRoot "functions\private\ConvertTo-KaanProcessArgumentString.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-KaanPackageCache.ps1")

    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Step-WinUtilJob { param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide  }
    function Get-KaanTrustedWingetPath { }

    $script:testRoot = Join-Path ([IO.Path]::GetTempPath()) ("KaanCacheTest_" + [Guid]::NewGuid().ToString("N"))
    # A directory with a space in its name stands in for C:\Users\John Doe
    $script:spacedDir = Join-Path $script:testRoot "John Doe"
    New-Item -ItemType Directory -Path $script:spacedDir -Force | Out-Null

    # Real executable (not a mock): the bugs are in how Windows PowerShell 5.1 builds the
    # command line and in what outlives a stopped runspace, which only a real child can show.
    $script:fakeExe = Join-Path $script:testRoot "fakewinget.exe"
    if ($PSVersionTable.PSEdition -eq "Desktop") {
        Add-Type -OutputAssembly $script:fakeExe -OutputType ConsoleApplication -TypeDefinition @"
using System;
using System.Diagnostics;
using System.IO;
using System.Threading;

public static class KaanFakeWinget
{
    public static int Main(string[] args)
    {
        string pidFile = Environment.GetEnvironmentVariable("KAAN_FAKE_PIDFILE");
        if (!string.IsNullOrEmpty(pidFile))
        {
            File.WriteAllText(pidFile, Process.GetCurrentProcess().Id.ToString());
        }

        int dir = Array.IndexOf(args, "--download-directory");
        if (args.Length > 0 && args[0] == "download" && dir >= 0 && dir + 1 < args.Length && Directory.Exists(args[dir + 1]))
        {
            File.WriteAllText(Path.Combine(args[dir + 1], "pkg.yaml"), "PackageIdentifier: x");
        }

        string sleep = Environment.GetEnvironmentVariable("KAAN_FAKE_SLEEP_MS");
        if (!string.IsNullOrEmpty(sleep)) { Thread.Sleep(int.Parse(sleep)); }
        return 0;
    }
}
"@
    }
}

AfterAll {
    if ($script:testRoot -and (Test-Path -LiteralPath $script:testRoot)) {
        Remove-Item -LiteralPath $script:testRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe "Install-KaanCachedPackage argument quoting" {
    It "quotes a --manifest directory that contains a space" {
        $script:manifestDir = Join-Path $script:spacedDir "manifest dir"
        New-Item -ItemType Directory -Path $script:manifestDir -Force | Out-Null
        Set-Content -LiteralPath (Join-Path $script:manifestDir "pkg.yaml") -Value "x"

        Mock Get-KaanTrustedWingetPath { "C:\fake\winget.exe" }
        Mock Write-WinUtilLog { }
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }

        Install-KaanCachedPackage -ManifestDirectory $script:manifestDir -Program "Git.Git" | Should -BeTrue

        Should -Invoke -CommandName Start-Process -Times 1 -Exactly -ParameterFilter {
            # ONE pre-quoted line: Start-Process (5.1) would join an array without quoting
            @($ArgumentList).Count -eq 1 -and $ArgumentList[0].Contains("--manifest `"$($script:manifestDir)`" ")
        }
    }
}

Describe "Invoke-KaanParallelPackageDownload runspace lifetime" {
    It "starts every download inside the try whose finally disposes the pool" {
        # A throw while queueing (BeginInvoke on a broken pool) used to leave the opened pool and the
        # started shells outside the finally that disposes them
        $path = Join-Path (Resolve-Path (Join-Path $PSScriptRoot "..")).Path "functions\private\Invoke-KaanPackageCache.ps1"
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-KaanParallelPackageDownload' }, $true)
        $beginInvoke = $function.Find({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Member.Value -eq 'BeginInvoke' }, $true)
        $beginInvoke | Should -Not -BeNullOrEmpty
        $guard = $beginInvoke.Parent
        while ($guard -and -not ($guard -is [System.Management.Automation.Language.TryStatementAst] -and $guard.Finally -and $guard.Finally.Extent.Text -match '\$pool\.Dispose\(\)')) { $guard = $guard.Parent }
        $guard | Should -Not -BeNullOrEmpty
    }

    It "tells running downloads to stop their winget before disposing them" {
        # Dispose stops the worker thread but not the winget it started; the workers kill it on $state.Cancel
        $path = Join-Path (Resolve-Path (Join-Path $PSScriptRoot "..")).Path "functions\private\Invoke-KaanPackageCache.ps1"
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-KaanParallelPackageDownload' }, $true)
        $try = $function.Find({ param($n) $n -is [System.Management.Automation.Language.TryStatementAst] -and $n.Finally -and $n.Finally.Extent.Text -match '\$pool\.Dispose\(\)' }, $true)
        $finally = $try.Finally.Extent.Text
        $finally.IndexOf('$state.Cancel = $true') | Should -BeGreaterThan -1
        $finally.IndexOf('$state.Cancel = $true') | Should -BeLessThan $finally.IndexOf('$job.Shell.Dispose()')
    }
}

Describe "Invoke-KaanParallelPackageDownload" -Skip:($PSVersionTable.PSEdition -ne "Desktop") {
    BeforeEach {
        Mock Get-KaanTrustedWingetPath { $script:fakeExe }
        Mock Test-KaanWingetDownloadSupport { $true }
        Mock Test-KaanWingetLocalManifestEnabled { $true }
        Mock Get-KaanPackageCacheRoot { Join-Path $script:spacedDir "Local App Data" }
        Mock Write-WinUtilLog { }
        Mock Step-WinUtilJob { }
        $script:pidFile = Join-Path $script:testRoot ("pid_" + [Guid]::NewGuid().ToString("N") + ".txt")
    }

    AfterEach {
        Remove-Item Env:\KAAN_FAKE_SLEEP_MS -ErrorAction SilentlyContinue
        Remove-Item Env:\KAAN_FAKE_PIDFILE -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $script:pidFile) {
            $stray = Get-Process -Id ([int](Get-Content -LiteralPath $script:pidFile -Raw)) -ErrorAction SilentlyContinue
            if ($stray) { $stray.Kill() }
        }
    }

    It "downloads into a cache root whose path contains a space" {
        $result = Invoke-KaanParallelPackageDownload -Programs @("Git.Git")

        @($result.Fallback).Count | Should -Be 0
        @($result.Cached).Count | Should -Be 1
        $result.Cached[0].Path | Should -BeLike "*John Doe*Git.Git"
        Test-Path -LiteralPath (Join-Path $result.Cached[0].Path "pkg.yaml") | Should -BeTrue
    }

    It "kills a still-running winget on timeout before falling back" {
        $env:KAAN_FAKE_SLEEP_MS = "120000"
        $env:KAAN_FAKE_PIDFILE = $script:pidFile

        $clock = [Diagnostics.Stopwatch]::StartNew()
        $result = Invoke-KaanParallelPackageDownload -Programs @("Git.Git") -TimeoutSeconds 30
        $clock.Stop()

        # The fake winget really started (otherwise the kill assertion below proves nothing)
        Test-Path -LiteralPath $script:pidFile | Should -BeTrue
        $wingetPid = [int](Get-Content -LiteralPath $script:pidFile -Raw)

        @($result.Cached).Count | Should -Be 0
        @($result.Fallback) | Should -Contain "Git.Git"
        Get-Process -Id $wingetPid -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        $clock.Elapsed.TotalSeconds | Should -BeLessThan 60
    }
}
