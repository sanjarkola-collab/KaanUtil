#===========================================================================
# Tests - CrysisTweaks ASR tiers apply in the mode their cards promise
#===========================================================================
# Defender is never touched: the hardening functions are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Invoke-KaanEndpointHardening { param([string[]]$AsrRuleKeys, [string]$AsrActionMode, [switch]$AllAsrRules, [switch]$AsrStrictUntrusted, [switch]$EnableLsaProtection, [switch]$ClearRiskyExclusions, [switch]$DryRun) }
    function Undo-KaanEndpointHardening { param([string[]]$AsrRuleKeys, [switch]$DryRun) }

    $security = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\security.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:previousSync = $global:sync
    $global:sync = [hashtable]::Synchronized(@{ DryRun = $false; configs = @{ security = $security } })
    $script:tier2Keys = @($security.AsrRules.PSObject.Properties | Where-Object { $_.Value.tier -eq 2 } | ForEach-Object Name)
}

AfterAll { $global:sync = $script:previousSync }

Describe "ASR tier tweaks" {
    BeforeEach {
        Mock Invoke-KaanEndpointHardening { $true }
        Mock Undo-KaanEndpointHardening { $true }
    }

    It "applies the Tier 2 rules in Audit mode, as the card says" {
        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksAsrTier2' | Out-Null

        Should -Invoke Invoke-KaanEndpointHardening -Times 1 -Exactly -ParameterFilter {
            $AsrActionMode -eq 'Audit' -and @($AsrRuleKeys).Count -eq $script:tier2Keys.Count
        }
    }

    It "applies the Tier 1 rules in the default Block mode" {
        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksAsrTier1' | Out-Null

        Should -Invoke Invoke-KaanEndpointHardening -Times 1 -Exactly -ParameterFilter { [string]::IsNullOrEmpty($AsrActionMode) }
    }

    It "undoes Tier 2 through the undo path" {
        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksAsrTier2' -Undo | Out-Null

        Should -Invoke Undo-KaanEndpointHardening -Times 1 -Exactly
        Should -Invoke Invoke-KaanEndpointHardening -Times 0 -Exactly
    }
}
