#===========================================================================
# Tests - Invoke-KaanCanaryShield and Undo-KaanCanaryShield integration
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanCanaryDecoyPlan.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCanaryShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanCanaryShield.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Invoke-KaanCanarySentry { param([switch]$DeployDecoys, [switch]$Decommission, [switch]$Status, [switch]$DryRun); $null = $DeployDecoys, $Decommission, $Status, $DryRun;  $true }
    function Get-NetFirewallRule { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name) $null = $Name  }
    function New-NetFirewallRule {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param(
            $Name, $DisplayName, $Description, $Direction, $Action, $Enabled, $RemoteAddress,
            [Parameter(ValueFromRemainingArguments = $true)]$rest
        ) $null = $Name, $DisplayName, $Description, $Direction, $Action, $Enabled, $RemoteAddress, $rest
    }
    function Remove-NetFirewallRule { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name) $null = $Name  }
}

Describe "Canary Shield and Honeytoken Decoy Plan" {
    It "includes AppData passwords and wallet honeytokens and excludes Desktop decoys from the plan" {
        $plan = Get-KaanCanaryDecoyPlan
        $plan | Should -Not -BeNullOrEmpty
        $plan.Decoys | Should -Not -BeNullOrEmpty

        $paths = @($plan.Decoys | ForEach-Object { [string]$_.Path })
        $names = @($plan.Decoys | ForEach-Object { [string]$_.Name })

        $names | Should -Not -Contain 'Desktop passwords'
        $names | Should -Not -Contain 'Desktop wallet backup'
        $names | Should -Contain 'AppData passwords'
        $names | Should -Contain 'AppData wallet backup'

        $desktop = [Environment]::GetFolderPath([Environment+SpecialFolder]::Desktop)
        if ([string]::IsNullOrWhiteSpace($desktop)) { $desktop = Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)) 'Desktop' }
        $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)

        $paths | Should -Not -Contain "$desktop\passwords.txt"
        $paths | Should -Not -Contain "$desktop\wallet_backup.json"
        $paths | Should -Contain "$appData\passwords.txt"
        $paths | Should -Contain "$appData\wallet_backup.json"
    }

    It "deploys decoys without creating any firewall rule blocking Telegram IPs" {
        $script:fwCreated = $false
        Mock Invoke-KaanCanarySentry { $true }
        Mock Get-NetFirewallRule { $null }
        Mock New-NetFirewallRule { $script:fwCreated = $true }

        Invoke-KaanCanaryShield | Should -BeTrue

        Should -Invoke Invoke-KaanCanarySentry -Times 1 -Exactly -ParameterFilter { [bool]$DeployDecoys -and -not [bool]$DryRun }
        Should -Invoke New-NetFirewallRule -Times 0 -Exactly
        $script:fwCreated | Should -BeFalse
    }

    It "removes firewall rule and decommissions decoys on undo" {
        $script:fwRemoved = $false
        Mock Invoke-KaanCanarySentry { $true }
        Mock Get-NetFirewallRule { [pscustomobject]@{ Name = 'KaanUtil_Canary_C2WebhookBlock' } }
        Mock Remove-NetFirewallRule { $script:fwRemoved = $true }

        Undo-KaanCanaryShield | Should -BeTrue

        Should -Invoke Invoke-KaanCanarySentry -Times 1 -Exactly -ParameterFilter { [bool]$Decommission -and -not [bool]$DryRun }
        $script:fwRemoved | Should -BeTrue
    }

    It "delegates -Undo switch in Invoke-KaanCanaryShield to Undo-KaanCanaryShield" {
        Mock Undo-KaanCanaryShield { $true }
        Invoke-KaanCanaryShield -Undo | Should -BeTrue
        Should -Invoke Undo-KaanCanaryShield -Times 1 -Exactly
    }

    It "does not create firewall rules or touch system in DryRun" {
        $script:fwCreated = $false
        Mock Invoke-KaanCanarySentry { $true }
        Mock Get-NetFirewallRule { $null }
        Mock New-NetFirewallRule { $script:fwCreated = $true }

        Invoke-KaanCanaryShield -DryRun | Should -BeTrue

        Should -Invoke Invoke-KaanCanarySentry -Times 1 -Exactly -ParameterFilter { [bool]$DeployDecoys -and [bool]$DryRun }
        $script:fwCreated | Should -BeFalse
    }

    It "returns false when Invoke-KaanCanarySentry fails" {
        Mock Invoke-KaanCanarySentry { $false }
        Invoke-KaanCanaryShield | Should -BeFalse
    }

    It "returns CanarySentry status on -AuditOnly without deploying decoys or adding firewall rules" {
        $statusReport = [pscustomobject]@{ Status = "Canary Aktif"; ActiveDecoys = 10 }
        Mock Invoke-KaanCanarySentry { $statusReport } -ParameterFilter { [bool]$Status }
        Mock New-NetFirewallRule { throw "Firewall rule must not be created during AuditOnly" }

        $res = Invoke-KaanCanaryShield -AuditOnly
        $res | Should -Be $statusReport
        Should -Invoke Invoke-KaanCanarySentry -Times 1 -Exactly -ParameterFilter { [bool]$Status }
        Should -Invoke Invoke-KaanCanarySentry -Times 0 -Exactly -ParameterFilter { [bool]$DeployDecoys }
    }

    Context "Telegram connectivity safeguards" {
        It "never creates KaanUtil_Canary_C2WebhookBlock regardless of Telegram install state" {
            Mock Invoke-KaanCanarySentry { $true }
            Mock Get-NetFirewallRule { $null }
            Mock New-NetFirewallRule { throw "Firewall rule must not be created" }
            Mock Test-Path { $false } -ParameterFilter { $LiteralPath -like "*Telegram Desktop*" }
            Mock Get-Process { @() } -ParameterFilter { $Name -eq 'Telegram' }

            Invoke-KaanCanaryShield | Should -BeTrue

            Should -Invoke New-NetFirewallRule -Times 0 -Exactly
        }
    }
}
