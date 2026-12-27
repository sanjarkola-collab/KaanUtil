#===========================================================================
# Tests - CrysisTweaks ASR tiers apply in the mode their cards promise
#===========================================================================
# Defender is never touched: the hardening functions are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Invoke-KaanEndpointHardening { param([string[]]$AsrRuleKeys, [string]$AsrActionMode, [switch]$AllAsrRules, [switch]$AsrStrictUntrusted, [switch]$EnableLsaProtection, [switch]$ClearRiskyExclusions, [switch]$DryRun) $null = $AsrRuleKeys, $AsrActionMode, $AllAsrRules, $AsrStrictUntrusted, $EnableLsaProtection, $ClearRiskyExclusions, $DryRun  }
    function Undo-KaanEndpointHardening { param([string[]]$AsrRuleKeys, [switch]$DryRun) $null = $AsrRuleKeys, $DryRun  }

    $security = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\security.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; configs = @{ security = $security } }))
    $script:tier2Keys = @($security.AsrRules.PSObject.Properties | Where-Object { $_.Value.tier -eq 2 } | ForEach-Object Name)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "ASR tier tweaks" {
    BeforeEach {
        Mock Invoke-KaanEndpointHardening { $true }
        Mock Undo-KaanEndpointHardening { $true }
    }

    It "loads both Tier 1 and Tier 2 ASR rule lists from config/security.json" {
        @(Get-KaanAsrTierRuleKeys -Tier 1).Count | Should -BeGreaterThan 0
        @(Get-KaanAsrTierRuleKeys -Tier 2).Count | Should -Be $script:tier2Keys.Count
    }

    It "applies the Tier 1 rules in the default Block mode" {
        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksAsrTier1' | Out-Null

        Should -Invoke Invoke-KaanEndpointHardening -Times 1 -Exactly -ParameterFilter { [string]::IsNullOrEmpty($AsrActionMode) }
    }

    It "undoes Tier 1 through the undo path" {
        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksAsrTier1' -Undo | Out-Null

        Should -Invoke Undo-KaanEndpointHardening -Times 1 -Exactly
        Should -Invoke Invoke-KaanEndpointHardening -Times 0 -Exactly
    }
}
