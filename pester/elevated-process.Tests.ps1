#===========================================================================
# Tests - Invoke-KaanElevatedProcess ends the whole process tree on a timeout
#===========================================================================
# Real processes, nothing elevated: cmd.exe starts a ping with arguments no other process uses,
# and the test looks for that ping after the timeout. Leftovers are ended in AfterEach.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Invoke-KaanElevatedProcess.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    function script:Get-TestPing {
        @(Get-CimInstance -ClassName Win32_Process -Filter "Name = 'PING.EXE'" -ErrorAction SilentlyContinue |
            Where-Object { [string]$_.CommandLine -like "*$script:pingTarget*" })
    }
}

Describe "Invoke-KaanElevatedProcess timeout" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        # A loopback address and wait value of its own, so only this test's ping matches
        $script:pingTarget = "-n 90 -w {0} 127.0.0.{1}" -f (Get-Random -Minimum 1001 -Maximum 1999), (Get-Random -Minimum 2 -Maximum 250)
    }

    AfterEach {
        Get-TestPing | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
    }

    It "reports the timeout and leaves no child of the timed-out process running" {
        $cmd = Join-Path $env:SystemRoot 'System32\cmd.exe'

        $result = Invoke-KaanElevatedProcess -FilePath $cmd -ArgumentList "/c ping $script:pingTarget >nul" -TimeoutSeconds 3

        $result.TimedOut | Should -BeTrue
        Start-Sleep -Milliseconds 500
        Get-TestPing | Should -BeNullOrEmpty
    }

    It "returns the output of a process that ends in time" {
        $cmd = Join-Path $env:SystemRoot 'System32\cmd.exe'

        $result = Invoke-KaanElevatedProcess -FilePath $cmd -ArgumentList "/c echo kaan-ok" -TimeoutSeconds 30

        $result.TimedOut | Should -BeFalse
        $result.ExitCode | Should -Be 0
        $result.StdOut | Should -Match 'kaan-ok'
    }
}
