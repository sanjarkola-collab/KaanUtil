#===========================================================================
# Tests - Invoke-KaanLolbasShield and Undo-KaanLolbasShield
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanLolbasShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanLolbasShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    . (Join-Path $script:repoRoot "functions\private\Remove-KaanRegistryValueLiteral.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    function Set-KaanRegistry {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($Path, $Name, $Type, $Value, [switch]$DryRun); $null = $DryRun;
        $script:writtenProperties.Add([pscustomobject]@{
            Path  = $Path
            Name  = $Name
            Value = $Value
            Type  = $Type
        })
        $script:registry["$Path\$Name"] = $Value
        return $true
    }
}

Describe "Invoke-KaanLolbasShield" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive ([guid]::NewGuid())); DryRun = $false })
        $script:backupDir = Join-Path $script:sync.winutildir "backups"
        Mock Get-KaanBackupRoot { $script:backupDir }
        $script:writtenProperties = [System.Collections.Generic.List[object]]::new()
        $script:registry = @{}

        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like 'HK*' }
        Mock Get-ItemProperty {
            $valueName = [string]@($Name)[0]
            $key = "$(@($LiteralPath)[0])\$valueName"
            if ($script:registry.ContainsKey($key)) { [pscustomobject]@{ $valueName = $script:registry[$key] } }
        } -ParameterFilter { $LiteralPath -like 'HK*' }
        Mock Remove-ItemProperty { $script:registry.Remove("$(@($LiteralPath)[0])\$(@($Name)[0])") } -ParameterFilter { $LiteralPath -like 'HK*' }
    }

    It "applies Enabled = 0 via LolbasShield policy bundle to 64-bit HKLM, WOW6432Node, and HKCU" {
        $result = Invoke-KaanLolbasShield
        $result | Should -BeTrue

        $script:writtenProperties.Count | Should -Be 3
        @(Get-ChildItem -LiteralPath $script:backupDir -Filter "Policy_LolbasShield_*.json").Count | Should -Be 1

        $hklm64 = @($script:writtenProperties | Where-Object { $_.Path -eq "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings" })
        $hklm64.Count | Should -Be 1
        $hklm64[0].Name | Should -Be "Enabled"
        $hklm64[0].Value | Should -Be 0
        $hklm64[0].Type | Should -Be "DWord"

        $hklm32 = @($script:writtenProperties | Where-Object { $_.Path -eq "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Script Host\Settings" })
        $hklm32.Count | Should -Be 1
        $hklm32[0].Name | Should -Be "Enabled"
        $hklm32[0].Value | Should -Be 0
        $hklm32[0].Type | Should -Be "DWord"

        $hkcu = @($script:writtenProperties | Where-Object { $_.Path -eq "HKCU:\Software\Microsoft\Windows Script Host\Settings" })
        $hkcu.Count | Should -Be 1
        $hkcu[0].Name | Should -Be "Enabled"
        $hkcu[0].Value | Should -Be 0
        $hkcu[0].Type | Should -Be "DWord"
    }

    It "preserves pre-existing WSH Enabled values and removes absent ones on round-trip undo" {
        $script:registry["HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings\Enabled"] = 1

        Invoke-KaanLolbasShield | Should -BeTrue
        $script:registry["HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings\Enabled"] | Should -Be 0

        Undo-KaanLolbasShield | Should -BeTrue
        $script:registry["HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings\Enabled"] | Should -Be 1
        $script:registry.ContainsKey("HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Script Host\Settings\Enabled") | Should -BeFalse
        $script:registry.ContainsKey("HKCU:\Software\Microsoft\Windows Script Host\Settings\Enabled") | Should -BeFalse
    }

    It "does not write to registry or take backup in DryRun" {
        $result = Invoke-KaanLolbasShield -DryRun
        $result | Should -BeTrue

        $script:writtenProperties.Count | Should -Be 0
        Test-Path -LiteralPath $script:backupDir | Should -BeFalse
    }

    It "reports failure if Set-KaanPolicyBundle fails" {
        Mock Set-KaanPolicyBundle { $false }

        $result = Invoke-KaanLolbasShield
        $result | Should -BeFalse
    }

    It "delegates -Undo switch to Undo-KaanLolbasShield" {
        Mock Undo-KaanLolbasShield { $true }

        Invoke-KaanLolbasShield -Undo | Should -BeTrue
        Should -Invoke Undo-KaanLolbasShield -Times 1 -Exactly
    }
}

Describe "Undo-KaanLolbasShield" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive ([guid]::NewGuid())); DryRun = $false })
        $script:backupDir = Join-Path $script:sync.winutildir "backups"
        Mock Get-KaanBackupRoot { $script:backupDir }
        $script:writtenProperties = [System.Collections.Generic.List[object]]::new()
        $script:removedProperties = [System.Collections.Generic.List[object]]::new()
        $script:registry = @{
            "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings\Enabled"             = 0
            "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Script Host\Settings\Enabled" = 0
            "HKCU:\Software\Microsoft\Windows Script Host\Settings\Enabled"             = 0
        }

        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like 'HK*' }
        Mock Get-ItemProperty {
            $valueName = [string]@($Name)[0]
            $key = "$(@($LiteralPath)[0])\$valueName"
            if ($script:registry.ContainsKey($key)) { [pscustomobject]@{ $valueName = $script:registry[$key] } }
        } -ParameterFilter { $LiteralPath -like 'HK*' }
        Mock Remove-ItemProperty {
            param($LiteralPath, $Name, [switch]$Force, $ErrorAction); $null = $Force, $ErrorAction;
            $script:removedProperties.Add([pscustomobject]@{
                Path = @($LiteralPath)[0]
                Name = @($Name)[0]
            })
            $script:registry.Remove("$(@($LiteralPath)[0])\$(@($Name)[0])")
        } -ParameterFilter { $LiteralPath -like 'HK*' }
    }

    It "removes Enabled property from all 3 keys via Restore-KaanPolicyBundle defaults when no backup exists" {
        $result = Undo-KaanLolbasShield
        $result | Should -BeTrue

        $script:removedProperties.Count | Should -Be 3
        $paths = @($script:removedProperties | ForEach-Object { $_.Path })
        $paths | Should -Contain "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings"
        $paths | Should -Contain "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows Script Host\Settings"
        $paths | Should -Contain "HKCU:\Software\Microsoft\Windows Script Host\Settings"
    }

    It "is idempotent and succeeds when keys or properties do not exist" {
        $script:registry = @{}
        Mock Test-Path { $false } -ParameterFilter { $LiteralPath -like 'HK*' }
        Mock Get-ItemProperty { $null } -ParameterFilter { $LiteralPath -like 'HK*' }

        $result = Undo-KaanLolbasShield
        $result | Should -BeTrue

        $script:removedProperties.Count | Should -Be 0
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
    }

    It "does not remove anything or call Restore-KaanPolicyBundle in DryRun" {
        Mock Restore-KaanPolicyBundle { $true }

        $result = Undo-KaanLolbasShield -DryRun
        $result | Should -BeTrue

        $script:removedProperties.Count | Should -Be 0
        Should -Invoke Restore-KaanPolicyBundle -Times 0 -Exactly
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
    }

    It "reports failure if Restore-KaanPolicyBundle fails" {
        Mock Restore-KaanPolicyBundle { $false }

        $result = Undo-KaanLolbasShield
        $result | Should -BeFalse
    }
}
