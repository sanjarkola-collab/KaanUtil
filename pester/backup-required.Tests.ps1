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
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path) $true }
    function Set-KaanSecureDirectory { param($Path, $Component, [switch]$DryRun) $true }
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
        Mock Get-KaanBackupRoot { Join-Path $script:work 'backups' }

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

    It "Invoke-KaanCrysisEngineTweak keeps the game's autoexec.cfg when it cannot be backed up" {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisEngineTweak.ps1")
        . (Join-Path $script:repoRoot "functions\private\New-KaanResult.ps1")
        $game = Join-Path $script:work 'Crysis'
        $null = New-Item -ItemType Directory -Path $game
        $cfg = Join-Path $game 'autoexec.cfg'
        [IO.File]::WriteAllText($cfg, 'r_my_own_setting = 1')
        # A failed copy reports a non-terminating error, as the real Copy-Item does
        Mock Copy-Item { Write-Error 'The disk is full.' } -ParameterFilter { "$Destination".EndsWith('.kaanbackup') }
        Mock Get-CimInstance { }

        Invoke-KaanCrysisEngineTweak -TargetGamePath $game -Confirm:$false | Out-Null

        [IO.File]::ReadAllText($cfg) | Should -Be 'r_my_own_setting = 1'
    }
}
