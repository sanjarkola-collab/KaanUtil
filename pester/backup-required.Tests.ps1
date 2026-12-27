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
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Path, $Component, $DryRun;  $true }
    function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name, $Type, $Value, [switch]$DryRun); $null = $Path, $Name, $Type, $Value, $DryRun;  $true }
    function Get-KaanOriginalBackupFile { param($BackupDirectory, $Filter) $null = $BackupDirectory, $Filter  }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Backups that cannot be written" {
    BeforeEach {
        $script:work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:work
        $null = New-Item -ItemType File -Path (Join-Path $script:work 'backups')
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; winutildir = $script:work }))
        Mock Write-KaanUiLog { }
        Mock Set-KaanRegistry { $true }
    }

    It "Set-KaanPolicyBundle writes no registry value without its backup" {
        $values = @(@{ Path = 'HKCU:\Software\KaanUtilTest'; Name = 'Value'; Type = 'DWord'; Value = 1 })
        Mock Get-KaanBackupRoot { Join-Path $script:work 'backups' }

        Set-KaanPolicyBundle -BundleName 'Test' -Values $values | Should -BeFalse

        Should -Invoke Set-KaanRegistry -Times 0 -Exactly
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'ERROR' -and $Message -like '*IPTAL*' }
    }

    It "Set-KaanTimerResolutionBcd runs no bcdedit change without its backup" {
        function Test-KaanTimerResolutionSupported { $false }
        Mock Get-KaanBcdEnumText { [pscustomobject]@{ Success = $true; Text = "useplatformclock        Yes"; ExitCode = 0 } }
        function Save-KaanTimerBcdUndoState { param($BackupDirectory, $Items, $Timestamp); $null = $BackupDirectory, $Items, $Timestamp;  $true }
        function Invoke-KaanNativeTool { param($FilePath, $Arguments, $Component, $What, [switch]$DryRun); $null = $FilePath, $Arguments, $Component, $What, $DryRun;  [pscustomobject]@{ Success = $true; ExitCode = 0 } }
        Mock Invoke-KaanNativeTool { [pscustomobject]@{ Success = $true; ExitCode = 0 } }

        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeFalse

        Should -Invoke Invoke-KaanNativeTool -Times 0 -Exactly
    }

    It "Invoke-SetDWordWithBackup reports a refused registry write as a failure" {
        . (Join-Path $script:repoRoot "functions\private\Invoke-SetDWordWithBackup.ps1")
        $backups = Join-Path $script:work 'regbackups'
        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like 'HKCU:*' }
        Mock Get-ItemProperty { [pscustomobject]@{ KaanTestValue = 1 } }
        # A refused write is a non-terminating error, as the real Set-ItemProperty reports it
        Mock Set-ItemProperty { Write-Error 'Requested registry access is not allowed.' }

        Invoke-SetDWordWithBackup -Path 'HKCU:\Software\KaanUtilTest' -Name 'KaanTestValue' -Value 2 -BackupDirectory $backups | Should -BeFalse

        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Level -eq 'SUCCESS' }
    }
}
