#===========================================================================
# Tests - policy bundles that write the same value
#===========================================================================
# Copilot, RecallShield and AiDebloat all write TurnOffWindowsCopilot; the MMCSS and priority
# bundles share SystemResponsiveness. Each bundle's backup was first-wins for itself only, so
# the second bundle recorded the first one's tweak as its original: undoing both left the tweak
# in place, and undoing one of them switched off a value the other still applies.
# The registry is a hashtable behind mocks; backups go to a TestDrive root.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name, $Type, $Value, [switch]$DryRun); $null = $Path, $Name, $Type, $Value, $DryRun;  $true }
    function Remove-KaanRegistryValueLiteral { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name) $null = $Path, $Name  }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

    $script:key = 'HKCU:\Software\KaanLedgerTest'
    $script:bundleA = @(
        @{ Path = $script:key; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Value = 1 },
        @{ Path = $script:key; Name = 'OnlyA'; Type = 'DWord'; Value = 1 }
    )
    $script:bundleB = @(
        @{ Path = $script:key; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Value = 1 },
        @{ Path = $script:key; Name = 'OnlyB'; Type = 'DWord'; Value = 1 }
    )

    function Get-LedgerBackup {
        param([string]$Bundle)
        $file = @(Get-ChildItem -LiteralPath $script:root -Filter ("Policy_{0}_*.json" -f $Bundle) -File)[0]
        $parsed = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        @($parsed)
    }
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Policy bundles sharing a value" {
    BeforeEach {
        $script:root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:root
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:reg = @{}
        $script:stamp = '20260101_000001'

        Mock Write-KaanUiLog { }
        Mock Get-KaanBackupRoot { $script:root }
        Mock Get-Date { $script:stamp } -ParameterFilter { $Format -eq 'yyyyMMdd_HHmmss' }
        Mock Test-Path { $true } -ParameterFilter { "$LiteralPath" -like 'HKCU:\Software\KaanLedgerTest*' }
        Mock Get-ItemProperty {
            $n = [string]@($Name)[0]; $k = "$LiteralPath|$n"
            if ($script:reg.ContainsKey($k)) { [pscustomobject]@{ $n = $script:reg[$k] } }
        } -ParameterFilter { "$LiteralPath" -like 'HKCU:\Software\KaanLedgerTest*' }
        Mock Remove-ItemProperty { $script:reg.Remove("$LiteralPath|$Name") } -ParameterFilter { "$LiteralPath" -like 'HKCU:\Software\KaanLedgerTest*' }
        Mock Set-KaanRegistry { $script:reg["$Path|$Name"] = $Value; $true }
    }

    It "records the true original for the second bundle, not the first one's tweak" {
        Set-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeTrue
        $script:stamp = '20260101_000002'
        Set-KaanPolicyBundle -BundleName 'LedgerB' -Values $script:bundleB | Should -BeTrue

        $shared = Get-LedgerBackup -Bundle 'LedgerB' | Where-Object Name -eq 'TurnOffWindowsCopilot'
        $shared.Previous | Should -Be '__ABSENT__'
    }

    It "undoing in the order applied leaves the value as it was before either bundle" {
        Set-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeTrue
        $script:stamp = '20260101_000002'
        Set-KaanPolicyBundle -BundleName 'LedgerB' -Values $script:bundleB | Should -BeTrue

        Restore-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeTrue
        # B is still applied: its value stays, A's own value is gone
        $script:reg["$($script:key)|TurnOffWindowsCopilot"] | Should -Be 1
        $script:reg.ContainsKey("$($script:key)|OnlyA") | Should -BeFalse

        Restore-KaanPolicyBundle -BundleName 'LedgerB' -Values $script:bundleB | Should -BeTrue
        $script:reg.Count | Should -Be 0
    }

    It "undoing in reverse order leaves the value as it was before either bundle" {
        $script:reg["$($script:key)|TurnOffWindowsCopilot"] = 0
        Set-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeTrue
        $script:stamp = '20260101_000002'
        Set-KaanPolicyBundle -BundleName 'LedgerB' -Values $script:bundleB | Should -BeTrue

        Restore-KaanPolicyBundle -BundleName 'LedgerB' -Values $script:bundleB | Should -BeTrue
        $script:reg["$($script:key)|TurnOffWindowsCopilot"] | Should -Be 1

        Restore-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeTrue
        $script:reg["$($script:key)|TurnOffWindowsCopilot"] | Should -Be 0
        $script:reg.Count | Should -Be 1
    }

    It "hands the original over to a backup taken before the ledger existed" {
        # Written by the old code: B recorded A's tweak (1) as its original
        $a = @(@{ Path = $script:key; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Previous = '__ABSENT__' })
        $b = @(@{ Path = $script:key; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Previous = 1 })
        [IO.File]::WriteAllText((Join-Path $script:root 'Policy_LedgerA_20250101_000001.json'), (ConvertTo-Json -InputObject $a))
        [IO.File]::WriteAllText((Join-Path $script:root 'Policy_LedgerB_20250101_000002.json'), (ConvertTo-Json -InputObject $b))
        $script:reg["$($script:key)|TurnOffWindowsCopilot"] = 1

        Restore-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeTrue
        $script:reg["$($script:key)|TurnOffWindowsCopilot"] | Should -Be 1
        (Get-LedgerBackup -Bundle 'LedgerB').Previous | Should -Be '__ABSENT__'

        Restore-KaanPolicyBundle -BundleName 'LedgerB' -Values $script:bundleB | Should -BeTrue
        $script:reg.Count | Should -Be 0
    }

    It "keeps its own backup when the original cannot be handed over" {
        $a = @(@{ Path = $script:key; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Previous = '__ABSENT__' })
        $b = @(@{ Path = $script:key; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Previous = 1 })
        [IO.File]::WriteAllText((Join-Path $script:root 'Policy_LedgerA_20250101_000001.json'), (ConvertTo-Json -InputObject $a))
        [IO.File]::WriteAllText((Join-Path $script:root 'Policy_LedgerB_20250101_000002.json'), (ConvertTo-Json -InputObject $b))
        Mock Save-KaanTrustedBackupFile { throw 'Access is denied.' }

        Restore-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $script:root 'Policy_LedgerA_20250101_000001.json') | Should -BeTrue
    }

    It "ignores retired and untrusted backups of other bundles" {
        $planted = @(@{ Path = $script:key; Name = 'TurnOffWindowsCopilot'; Type = 'DWord'; Previous = 7 })
        [IO.File]::WriteAllText((Join-Path $script:root 'Policy_LedgerB_20250101_000001.json.restored'), (ConvertTo-Json -InputObject $planted))
        $script:untrusted = Join-Path $script:root 'Policy_Planted_20200101_000001.json'
        [IO.File]::WriteAllText($script:untrusted, (ConvertTo-Json -InputObject $planted))
        Mock Test-KaanTrustedStateFile { $Path -ne $script:untrusted }

        Set-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeTrue
        (Get-LedgerBackup -Bundle 'LedgerA' | Where-Object Name -eq 'TurnOffWindowsCopilot').Previous | Should -Be '__ABSENT__'

        Restore-KaanPolicyBundle -BundleName 'LedgerA' -Values $script:bundleA | Should -BeTrue
        $script:reg.Count | Should -Be 0
    }
}
