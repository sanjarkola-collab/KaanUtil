#===========================================================================
# Tests - Process argument quoting for Start-Process (Windows PowerShell 5.1)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    . (Join-Path $script:repoRoot "functions\private\ConvertTo-KaanProcessArgumentString.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-KaanWingetLocked.ps1")

    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Write-KaanUiLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }

    $script:bs = [string][char]92
    $script:testRoot = Join-Path ([IO.Path]::GetTempPath()) ("KaanArgTest_" + [Guid]::NewGuid().ToString("N"))
    # A directory with a space in its name stands in for C:\Users\John Doe
    $script:spacedDir = Join-Path $script:testRoot "John Doe"
    New-Item -ItemType Directory -Path $script:spacedDir -Force | Out-Null

    # Real executable (not a mock): the bug is in how Windows PowerShell 5.1 builds the
    # command line, which only a real child process can observe.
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
        foreach (string a in args) { Console.WriteLine("[" + a + "]"); }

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

Describe "ConvertTo-KaanProcessArgumentString" {
    It "leaves arguments without whitespace or quotes untouched" {
        ConvertTo-KaanProcessArgumentString -Argument @("download", "--id", "Git.Git", "--exact") |
            Should -Be "download --id Git.Git --exact"
    }

    It "quotes an argument that contains whitespace" {
        ConvertTo-KaanProcessArgumentString -Argument @("--download-directory", "C:${script:bs}Users${script:bs}John Doe${script:bs}x") |
            Should -Be ('--download-directory "C:\Users\John Doe\x"')
    }

    It "quotes an empty argument so it is not dropped" {
        ConvertTo-KaanProcessArgumentString -Argument @("a", "", "b") | Should -Be 'a "" b'
    }

    It "escapes embedded quotes" {
        ConvertTo-KaanProcessArgumentString -Argument @('say "hi"') | Should -Be '"say \"hi\""'
    }

    It "doubles trailing backslashes so they cannot escape the closing quote" {
        ConvertTo-KaanProcessArgumentString -Argument @('C:\dir with space\') | Should -Be '"C:\dir with space\\"'
    }

    It "returns an empty string for no arguments" {
        ConvertTo-KaanProcessArgumentString -Argument @() | Should -Be ""
    }

    It "round-trips awkward arguments through a real child process" -Skip:($PSVersionTable.PSEdition -ne "Desktop") {
        $cases = @(
            "plain",
            "C:${script:bs}Users${script:bs}John Doe${script:bs}x",
            "",
            'say "hi"',
            "C:${script:bs}dir with space${script:bs}",
            "a${script:bs}${script:bs}${script:bs}`"b",
            "two  spaces"
        )
        $stdout = Join-Path $script:testRoot "roundtrip.out"
        $line = ConvertTo-KaanProcessArgumentString -Argument $cases
        $null = Start-Process -FilePath $script:fakeExe -ArgumentList $line -NoNewWindow -Wait -PassThru -RedirectStandardOutput $stdout

        $seen = @(Get-Content -LiteralPath $stdout)
        $seen.Count | Should -Be $cases.Count
        for ($i = 0; $i -lt $cases.Count; $i++) {
            $seen[$i] | Should -BeExactly ("[" + $cases[$i] + "]")
        }
    }
}

Describe "Invoke-KaanWingetLocked argument quoting" {
    It "hands a whitespace path to winget as ONE argument" -Skip:($PSVersionTable.PSEdition -ne "Desktop") {
        $path = Join-Path $script:spacedDir "dl dir"

        $result = Invoke-KaanWingetLocked -WingetPath $script:fakeExe -Arguments @("download", "--download-directory", $path, "--exact")

        $result.Success | Should -BeTrue
        (@($result.Output -split '\r?\n' | Where-Object { $_ -match '^\[' }) -join "|") |
            Should -Be ("[download]|[--download-directory]|[" + $path + "]|[--exact]")
    }
}
