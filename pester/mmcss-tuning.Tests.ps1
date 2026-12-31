#===========================================================================
# Tests - Set-KaanMmcssTuning & Restore-KaanMmcssTuning
#===========================================================================
# Set-KaanMmcssTuning is the one writer of the MMCSS 'Games' task values; the gaming, network and
# audio latency functions delegate to it. Registry writes are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Set-KaanMmcssTuning.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanMmcssTuning.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanGamingLatency.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Set-KaanPolicyBundle { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($BundleName, $Values, $Component, [switch]$DryRun); $null = $BundleName, $Values, $Component, $DryRun;  $true }
    function Restore-KaanPolicyBundle { param($BundleName, $Values, $Defaults, $Component, [switch]$DryRun); $null = $BundleName, $Values, $Defaults, $Component, $DryRun;  $true }
    function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name, $Type, $Value, $Owner, [switch]$DryRun); $null = $Path, $Name, $Type, $Value, $Owner, $DryRun;  $true }
    function Get-KaanBackupRoot { $TestDrive }
    function Get-KaanTrustedBackupFile { param($Filter, $Component); $null = $Filter, $Component;  $null }
    function Set-KaanBackupFileRestored { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component); $null = $Path, $Component;  $true }
    function Set-KaanTcpGlobalTuning { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun); $null = $Undo, $DryRun;  $true }
    function Set-KaanNicLatencyTuning { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun); $null = $Undo, $DryRun;  $true }

    $script:gamesPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
}

Describe "Set-KaanMmcssTuning" {
    It "writes the five Games task values (including SystemResponsiveness=10) through a backed-up bundle" {
        Mock Set-KaanPolicyBundle { $true }

        Set-KaanMmcssTuning | Should -BeTrue

        Should -Invoke Set-KaanPolicyBundle -Times 1 -Exactly -ParameterFilter {
            $BundleName -eq 'MmcssGameTuning' -and @($Values).Count -eq 5 -and
            (@($Values | Where-Object { $_.Name -eq 'SystemResponsiveness' })[0].Value -eq 10) -and
            (@($Values | Where-Object { $_.Name -eq 'Priority' })[0].Value -eq 6) -and
            (@($Values | Where-Object { $_.Name -eq 'Scheduling Category' })[0].Value -eq 'High') -and
            (@($Values | Where-Object { $_.Name -eq 'SFIO Priority' })[0].Value -eq 'High') -and
            (@($Values | Where-Object { $_.Name -eq 'GPU Priority' })[0].Value -eq 8)
        }
    }

    It "sets SystemResponsiveness=10 per AtlasOS/Microsoft Gaming spec" {
        Mock Set-KaanPolicyBundle { $true }

        Set-KaanMmcssTuning | Out-Null

        Should -Invoke Set-KaanPolicyBundle -Times 1 -Exactly -ParameterFilter {
            (@($Values | Where-Object { $_.Name -eq 'SystemResponsiveness' })[0].Value -eq 10)
        }
    }

    It "passes DryRun on and reports a failed bundle" {
        Mock Set-KaanPolicyBundle { $false }

        Set-KaanMmcssTuning -DryRun | Should -BeFalse

        Should -Invoke Set-KaanPolicyBundle -Times 1 -Exactly -ParameterFilter { $DryRun }
    }
}

Describe "Restore-KaanMmcssTuning" {
    It "writes the Windows factory values" {
        $script:written = @{}
        Mock Set-KaanRegistry { $script:written[$Name] = $Value; $true }

        Restore-KaanMmcssTuning | Should -BeTrue

        $script:written['GPU Priority'] | Should -Be 8
        $script:written['Priority'] | Should -Be 2
        $script:written['Scheduling Category'] | Should -Be 'Medium'
        $script:written['SFIO Priority'] | Should -Be 'Normal'
    }

    It "retires the apply backup so the next apply captures a fresh one" {
        Mock Get-KaanTrustedBackupFile { [pscustomobject]@{ FullName = (Join-Path $TestDrive 'Policy_MmcssGameTuning_1.json') } }
        Mock Set-KaanBackupFileRestored { $true }

        Restore-KaanMmcssTuning | Should -BeTrue

        Should -Invoke Get-KaanTrustedBackupFile -Times 1 -Exactly -ParameterFilter { $Filter -eq 'Policy_MmcssGameTuning_*.json' }
        Should -Invoke Set-KaanBackupFileRestored -Times 1 -Exactly
    }

    It "fails and keeps the backup when a value cannot be written" {
        Mock Set-KaanRegistry { $Name -ne 'Priority' }
        Mock Set-KaanBackupFileRestored { $true }

        Restore-KaanMmcssTuning | Should -BeFalse

        Should -Invoke Set-KaanBackupFileRestored -Times 0 -Exactly
    }

    It "touches no backup in DryRun" {
        Mock Set-KaanRegistry { $true }
        Mock Set-KaanBackupFileRestored { $true }

        Restore-KaanMmcssTuning -DryRun | Should -BeTrue

        Should -Invoke Set-KaanRegistry -Times 5 -Exactly -ParameterFilter { $DryRun }
        Should -Invoke Set-KaanBackupFileRestored -Times 0 -Exactly
    }
}

Describe "Single owner of the Games task values" {
    It "has no other function writing a Games task value from a literal table" {
        $writers = foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "functions") -Recurse -Filter *.ps1) {
            if ($file.Name -in @('Set-KaanMmcssTuning.ps1', 'Restore-KaanMmcssTuning.ps1', 'Restore-KaanSystemSnapshotV2.ps1')) { continue }
            $text = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
            if ($text -match "Name\s*=\s*['""](GPU Priority|Scheduling Category|SFIO Priority)['""]") { $file.Name }
        }
        @($writers) | Should -BeNullOrEmpty
    }

    It "Set-KaanGamingLatency delegates apply and undo" {
        Mock Set-KaanMmcssTuning { $true }
        Mock Restore-KaanMmcssTuning { $true }

        Set-KaanGamingLatency | Should -BeTrue
        Set-KaanGamingLatency -Undo | Should -BeTrue

        Should -Invoke Set-KaanMmcssTuning -Times 1 -Exactly
        Should -Invoke Restore-KaanMmcssTuning -Times 1 -Exactly
    }

    It "Set-KaanGamingLatency reports failure when the Games profile was not written" {
        Mock Set-KaanMmcssTuning { $false }

        Set-KaanGamingLatency | Should -BeFalse
    }
}

Describe "WPFTweaksMmcssGameTuning dispatch" {
    BeforeAll {
        $script:entry = (Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json).WPFTweaksMmcssGameTuning
    }

    It "is a CrysisTweaks checkbox handled by Invoke-KaanCrysisTweak" {
        $script:entry | Should -Not -BeNullOrEmpty
        $script:entry.function | Should -Be 'Invoke-KaanCrysisTweak'
        $script:entry.Type | Should -Be 'Checkbox'
        $script:entry.Tags | Should -Contain 'Reversible'
    }

    It "routes apply and undo to the MMCSS pair" {
        Mock Set-KaanMmcssTuning { $true }
        Mock Restore-KaanMmcssTuning { $true }

        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksMmcssGameTuning' | Should -BeTrue
        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksMmcssGameTuning' -Undo | Should -BeTrue

        Should -Invoke Set-KaanMmcssTuning -Times 1 -Exactly
        Should -Invoke Restore-KaanMmcssTuning -Times 1 -Exactly
    }

    It "returns false when the handler fails" {
        Mock Set-KaanMmcssTuning { $false }

        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksMmcssGameTuning' | Should -BeFalse
    }
}
