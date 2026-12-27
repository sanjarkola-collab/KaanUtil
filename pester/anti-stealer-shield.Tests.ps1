#===========================================================================
# Tests - Invoke-KaanAntiStealerShield and Undo-KaanAntiStealerShield
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanAntiStealerShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanAntiStealerShield.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Set-KaanPolicyBundle { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($BundleName, $Values, $Component, [switch]$DryRun); $null = $BundleName, $Values, $Component, $DryRun;  $true }
    function Restore-KaanPolicyBundle { param($BundleName, $Values, $Defaults, $Component, [switch]$DryRun); $null = $BundleName, $Values, $Defaults, $Component, $DryRun;  $true }
    function Invoke-KaanEndpointHardening { param([switch]$EnableLsaProtection, [switch]$ClearRiskyExclusions, [string]$AsrActionMode, [switch]$AllAsrRules, [switch]$DryRun); $null = $EnableLsaProtection, $ClearRiskyExclusions, $AsrActionMode, $AllAsrRules, $DryRun;  $true }
    function Undo-KaanEndpointHardening { param([string[]]$AsrRuleKeys, [switch]$DisableLsaProtection, [switch]$IncludeExclusions, [switch]$DryRun); $null = $AsrRuleKeys, $DisableLsaProtection, $IncludeExclusions, $DryRun;  $true }
}

Describe "Invoke-KaanAntiStealerShield" {
    BeforeEach {
        $script:setPolicyCalls = [System.Collections.Generic.List[object]]::new()
        $script:hardeningCalls = [System.Collections.Generic.List[object]]::new()

        Mock Set-KaanPolicyBundle {
            param($BundleName, $Values, $Component, [switch]$DryRun)
            $script:setPolicyCalls.Add([pscustomobject]@{
                BundleName = $BundleName
                Values     = $Values
                Component  = $Component
                DryRun     = [bool]$DryRun
            })
            $true
        }

        Mock Invoke-KaanEndpointHardening {
            param([switch]$EnableLsaProtection, [switch]$ClearRiskyExclusions, [string]$AsrActionMode, [switch]$AllAsrRules, [switch]$DryRun)
            $script:hardeningCalls.Add([pscustomobject]@{
                EnableLsaProtection = [bool]$EnableLsaProtection
                ClearRiskyExclusions = [bool]$ClearRiskyExclusions
                AsrActionMode       = $AsrActionMode
                AllAsrRules         = [bool]$AllAsrRules
                DryRun              = [bool]$DryRun
            })
            $true
        }
    }

    It "deploys AntiStealer_Shield policy bundle and triggers endpoint hardening" {
        $result = Invoke-KaanAntiStealerShield
        $result | Should -BeTrue

        $script:setPolicyCalls.Count | Should -Be 1
        $policy = $script:setPolicyCalls[0]
        $policy.BundleName | Should -Be "AntiStealer_Shield"
        $policy.Component | Should -Be "AntiStealer"
        $policy.DryRun | Should -BeFalse

        $names = @($policy.Values | ForEach-Object { $_.Name })
        $names | Should -Contain "EnableScriptBlockLogging"
        $names | Should -Contain "EnableModuleLogging"
        $names | Should -Contain "*"

        $script:hardeningCalls.Count | Should -Be 1
        $h = $script:hardeningCalls[0]
        $h.EnableLsaProtection | Should -BeTrue
        $h.ClearRiskyExclusions | Should -BeTrue
        $h.AsrActionMode | Should -Be "Block"
        $h.AllAsrRules | Should -BeTrue
        $h.DryRun | Should -BeFalse
    }

    It "passes -DryRun to both policy bundle and endpoint hardening" {
        $result = Invoke-KaanAntiStealerShield -DryRun
        $result | Should -BeTrue

        $script:setPolicyCalls.Count | Should -Be 1
        $script:setPolicyCalls[0].DryRun | Should -BeTrue

        $script:hardeningCalls.Count | Should -Be 1
        $script:hardeningCalls[0].DryRun | Should -BeTrue
    }

    It "returns false when Set-KaanPolicyBundle fails" {
        Mock Set-KaanPolicyBundle { $false }

        $result = Invoke-KaanAntiStealerShield
        $result | Should -BeFalse
    }

    It "returns false when Invoke-KaanEndpointHardening fails" {
        Mock Invoke-KaanEndpointHardening { $false }

        $result = Invoke-KaanAntiStealerShield
        $result | Should -BeFalse
    }

    It "delegates -Undo switch to Undo-KaanAntiStealerShield" {
        Mock Undo-KaanAntiStealerShield { $true }

        Invoke-KaanAntiStealerShield -Undo | Should -BeTrue
        Should -Invoke Undo-KaanAntiStealerShield -Times 1 -Exactly
    }
}

Describe "Undo-KaanAntiStealerShield" {
    BeforeEach {
        $script:restorePolicyCalls = [System.Collections.Generic.List[object]]::new()
        $script:undoHardeningCalls = [System.Collections.Generic.List[object]]::new()

        Mock Restore-KaanPolicyBundle {
            param($BundleName, $Values, $Defaults, $Component, [switch]$DryRun)
            $script:restorePolicyCalls.Add([pscustomobject]@{
                BundleName = $BundleName
                Values     = $Values
                Defaults   = $Defaults
                Component  = $Component
                DryRun     = [bool]$DryRun
            })
            $true
        }

        Mock Undo-KaanEndpointHardening {
            param([string[]]$AsrRuleKeys, [switch]$DisableLsaProtection, [switch]$IncludeExclusions, [switch]$DryRun); $null = $AsrRuleKeys;
            $script:undoHardeningCalls.Add([pscustomobject]@{
                DisableLsaProtection = [bool]$DisableLsaProtection
                IncludeExclusions    = [bool]$IncludeExclusions
                DryRun               = [bool]$DryRun
            })
            $true
        }
    }

    It "restores AntiStealer_Shield policy bundle with -Defaults and disables LSA protection with -IncludeExclusions" {
        $result = Undo-KaanAntiStealerShield
        $result | Should -BeTrue

        $script:restorePolicyCalls.Count | Should -Be 1
        $policy = $script:restorePolicyCalls[0]
        $policy.BundleName | Should -Be "AntiStealer_Shield"
        $policy.Component | Should -Be "AntiStealer"
        $policy.DryRun | Should -BeFalse
        @($policy.Defaults).Count | Should -Be 3
        @($policy.Defaults | Where-Object { $_.Value -ne '__ABSENT__' }) | Should -BeNullOrEmpty

        $names = @($policy.Values | ForEach-Object { $_.Name })
        $names | Should -Contain "EnableScriptBlockLogging"
        $names | Should -Contain "EnableModuleLogging"
        $names | Should -Contain "*"

        $script:undoHardeningCalls.Count | Should -Be 1
        $h = $script:undoHardeningCalls[0]
        $h.DisableLsaProtection | Should -BeTrue
        $h.IncludeExclusions | Should -BeTrue
        $h.DryRun | Should -BeFalse
    }

    It "passes -DryRun to both restore policy and undo endpoint hardening" {
        $result = Undo-KaanAntiStealerShield -DryRun
        $result | Should -BeTrue

        $script:restorePolicyCalls.Count | Should -Be 1
        $script:restorePolicyCalls[0].DryRun | Should -BeTrue

        $script:undoHardeningCalls.Count | Should -Be 1
        $script:undoHardeningCalls[0].DryRun | Should -BeTrue
    }

    It "returns false when Restore-KaanPolicyBundle fails" {
        Mock Restore-KaanPolicyBundle { $false }

        $result = Undo-KaanAntiStealerShield
        $result | Should -BeFalse
    }

    It "returns false when Undo-KaanEndpointHardening fails" {
        Mock Undo-KaanEndpointHardening { $false }

        $result = Undo-KaanAntiStealerShield
        $result | Should -BeFalse
    }
}

Describe "Endpoint Hardening ASR softening, PrintNightmare & Get-KaanAsrStatus" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanEndpointHardening.ps1")
        . (Join-Path $script:repoRoot "functions\public\Undo-KaanEndpointHardening.ps1")
        . (Join-Path $script:repoRoot "functions\public\Get-KaanAsrStatus.ps1")
        function Test-KaanAdminElevation { $true }
        function Save-KaanEndpointState { param($AsrGuids, [switch]$IncludeLsa, [switch]$IncludeWDigest, $ExclusionPaths); $null = $AsrGuids, $IncludeLsa, $IncludeWDigest, $ExclusionPaths;  $true }
        function Restore-KaanEndpointState { param($AsrGuids, [switch]$IncludeLsa, [switch]$IncludeWDigest, [switch]$IncludeExclusions, [switch]$DryRun); $null = $AsrGuids, $IncludeLsa, $IncludeWDigest, $IncludeExclusions, $DryRun;  $true }
        function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name, $Type, $Value, [switch]$DryRun); $null = $Path, $Name, $Type, $Value, $DryRun;  $true }
        function Add-MpPreference { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($AttackSurfaceReductionRules_Ids, $AttackSurfaceReductionRules_Actions) $null = $AttackSurfaceReductionRules_Ids, $AttackSurfaceReductionRules_Actions  }
        function Get-MpPreference { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }
    }

    BeforeEach {
        Mock Test-KaanAdminElevation { $true }
        Mock Save-KaanEndpointState { $true }
        Mock Restore-KaanEndpointState { $true }
        Mock Set-KaanPolicyBundle { $true }
        Mock Restore-KaanPolicyBundle { $true }
        Mock Set-KaanRegistry { $true }
    }

    It "softens 01443614 to Warn (6) and Tier-2 high-FP rules (d1e49aac, c0033c00, b2b3f03d) to Audit (2) under Block unless -AsrStrictUntrusted is passed" {
        $script:capturedIds = @()
        $script:capturedActions = @()
        Mock Add-MpPreference {
            param($AttackSurfaceReductionRules_Ids, $AttackSurfaceReductionRules_Actions)
            $script:capturedIds = @($AttackSurfaceReductionRules_Ids)
            $script:capturedActions = @($AttackSurfaceReductionRules_Actions)
        }

        Invoke-KaanEndpointHardening -AllAsrRules -AsrActionMode "Block" | Should -BeTrue

        $map = @{}
        for ($i = 0; $i -lt $script:capturedIds.Count; $i++) {
            $map[$script:capturedIds[$i]] = $script:capturedActions[$i]
        }
        $map["01443614-cd74-433a-b99e-2ecdc07bfc25"] | Should -Be 6
        $map["d1e49aac-8f56-4280-b9ba-993a6d77406c"] | Should -Be 2
        $map["c0033c00-d16d-4114-a5a0-dc9b3a7d2ceb"] | Should -Be 2
        $map["b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4"] | Should -Be 2
        $map["9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2"] | Should -Be 1

        Invoke-KaanEndpointHardening -AllAsrRules -AsrActionMode "Block" -AsrStrictUntrusted | Should -BeTrue
        $strictMap = @{}
        for ($i = 0; $i -lt $script:capturedIds.Count; $i++) {
            $strictMap[$script:capturedIds[$i]] = $script:capturedActions[$i]
        }
        $strictMap["01443614-cd74-433a-b99e-2ecdc07bfc25"] | Should -Be 1
        $strictMap["d1e49aac-8f56-4280-b9ba-993a6d77406c"] | Should -Be 1
        $strictMap["c0033c00-d16d-4114-a5a0-dc9b3a7d2ceb"] | Should -Be 1
        $strictMap["b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4"] | Should -Be 1
    }

    It "hardens PrintNightmare RestrictDriverInstallationToAdministrators=1 via Endpoint_PrintNightmare bundle and restores on Undo" {
        Mock Add-MpPreference { }

        Invoke-KaanEndpointHardening -EnableLsaProtection -AsrRuleKeys @() | Should -BeTrue
        Should -Invoke Set-KaanPolicyBundle -Times 1 -Exactly -ParameterFilter {
            $BundleName -eq "Endpoint_PrintNightmare" -and
            @($Values | Where-Object { $_.Name -eq "RestrictDriverInstallationToAdministrators" -and $_.Value -eq 1 }).Count -eq 1
        }

        Undo-KaanEndpointHardening -DisableLsaProtection -IncludeExclusions | Should -BeTrue
        Should -Invoke Restore-KaanEndpointState -Times 1 -Exactly -ParameterFilter { $IncludeExclusions -and $IncludeLsa }
        Should -Invoke Restore-KaanPolicyBundle -Times 1 -Exactly -ParameterFilter { $BundleName -eq "Endpoint_PrintNightmare" }
    }

    It "tracks WarnModeCount (action 6) separately from DisabledCount in Get-KaanAsrStatus" {
        Mock Get-MpPreference {
            [pscustomobject]@{
                AttackSurfaceReductionRules_Ids     = @('r1', 'r2', 'r3', 'r4')
                AttackSurfaceReductionRules_Actions = @(1, 2, 6, 0)
            }
        }
        Mock Get-WinEvent { @() }

        $status = Get-KaanAsrStatus
        $status.BlockModeCount | Should -Be 1
        $status.AuditModeCount | Should -Be 1
        $status.WarnModeCount  | Should -Be 1
        $status.DisabledCount  | Should -Be 1
    }
}
