#===========================================================================
# Tests - a change whose backup cannot be written is not made
#===========================================================================
# Set-Content reports a failed write as a non-terminating error, which a try/catch does not
# see; the backups therefore have to be written with -ErrorAction Stop. A file named
# 'backups' stands where the backup directory should be, so every backup write fails.
# The registry and BCD writes are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanTimerResolutionBcd.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanBcdEnumText.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Set-KaanRegistry { param($Path, $Name, $Type, $Value, [switch]$DryRun) $true }
    function Get-KaanOriginalBackupFile { param($BackupDirectory, $Filter) }
    $script:previousSync = $global:sync
}

AfterAll { $global:sync = $script:previousSync }

Describe "Backups that cannot be written" {
    BeforeEach {
        $script:work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:work
        $null = New-Item -ItemType File -Path (Join-Path $script:work 'backups')
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false; winutildir = $script:work })
        Mock Write-KaanUiLog { }
        Mock Set-KaanRegistry { $true }
    }

    It "Set-KaanPolicyBundle writes no registry value without its backup" {
        $values = @(@{ Path = 'HKCU:\Software\KaanUtilTest'; Name = 'Value'; Type = 'DWord'; Value = 1 })

        Set-KaanPolicyBundle -BundleName 'Test' -Values $values | Should -BeFalse

        Should -Invoke Set-KaanRegistry -Times 0 -Exactly
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'ERROR' -and $Message -like '*IPTAL*' }
    }

    It "Set-KaanTimerResolutionBcd runs no bcdedit change without its backup" {
        function Test-KaanTimerResolutionSupported { $false }
        Mock Get-KaanBcdEnumText { [pscustomobject]@{ Success = $true; Text = "useplatformclock        Yes"; ExitCode = 0 } }
        function Save-KaanTimerBcdUndoState { param($BackupDirectory, $Items, $Timestamp) $true }
        function Invoke-KaanNativeTool { param($FilePath, $Arguments, $Component, $What, [switch]$DryRun) [pscustomobject]@{ Success = $true; ExitCode = 0 } }
        Mock Invoke-KaanNativeTool { [pscustomobject]@{ Success = $true; ExitCode = 0 } }

        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeFalse

        Should -Invoke Invoke-KaanNativeTool -Times 0 -Exactly
    }
}
