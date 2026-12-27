#===========================================================================
# Tests - Invoke-KaanRecallShield / Undo-KaanRecallShield round trip
#===========================================================================
# The registry is a hashtable: Test-Path, Get-ItemProperty, Remove-ItemProperty
# and Set-KaanRegistry are replaced for HKLM:/HKCU: paths, and the policy-bundle
# backup lives under TestDrive. Nothing touches the machine.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanRecallShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanRecallShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    function Set-KaanRegistry {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($Path, $Name, $Type, $Value, [switch]$DryRun); $null = $Type, $DryRun;
        $script:registry["$Path\$Name"] = $Value
        $script:writes++
        return $true
    }

    # DISM cmdlets are not loaded by default in pwsh
    function Get-WindowsOptionalFeature { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([switch]$Online, $FeatureName, $ErrorAction) $null = $Online, $FeatureName, $ErrorAction  }
    function Disable-WindowsOptionalFeature { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($FeatureName, [switch]$Online, [switch]$NoRestart) $null = $FeatureName, $Online, $NoRestart  }
    function Enable-WindowsOptionalFeature { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($FeatureName, [switch]$Online, [switch]$NoRestart) $null = $FeatureName, $Online, $NoRestart  }

    $script:ai = "Policies\Microsoft\Windows\WindowsAI"
    $script:copilot = "Policies\Microsoft\Windows\WindowsCopilot"
}

Describe "Recall Shield" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive ([guid]::NewGuid())); DryRun = $false })
        $script:backupDir = Join-Path $script:sync.winutildir "backups"
        Mock Get-KaanBackupRoot { $script:backupDir }
        $script:registry = @{}
        $script:writes = 0

        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like 'HK*' }
        # -LiteralPath and -Name are string[]; a hashtable key built from the array would not match
        Mock Get-ItemProperty {
            $valueName = [string]@($Name)[0]
            $key = "$(@($LiteralPath)[0])\$valueName"
            if ($script:registry.ContainsKey($key)) { [pscustomobject]@{ $valueName = $script:registry[$key] } }
        } -ParameterFilter { $LiteralPath -like 'HK*' }
        Mock Remove-ItemProperty { $script:registry.Remove("$(@($LiteralPath)[0])\$(@($Name)[0])") } -ParameterFilter { $LiteralPath -like 'HK*' }
    }

    It "writes only documented WindowsAI and WindowsCopilot policies" {
        $names = @(Get-KaanRecallShieldValues | ForEach-Object { $_.Name } | Sort-Object -Unique)

        $names | Should -Contain "DisableAIDataAnalysis"
        $names | Should -Contain "DisableClickToDo"
        $names | Should -Contain "TurnOffWindowsCopilot"
        $names | Should -Not -Contain "TurnOffRecall"
    }

    It "puts back a value that was already there and removes the ones that were not" {
        $gpo = "HKLM:\SOFTWARE\$script:copilot\TurnOffWindowsCopilot"
        $script:registry[$gpo] = 1
        $script:registry["HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\ShowCopilotButton"] = 1

        Invoke-KaanRecallShield | Should -BeTrue
        $script:registry["HKLM:\SOFTWARE\$script:ai\DisableAIDataAnalysis"] | Should -Be 1
        $script:registry["HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\ShowCopilotButton"] | Should -Be 0
        @(Get-ChildItem -LiteralPath $script:backupDir -Filter "Policy_RecallShield_*.json").Count | Should -Be 1

        Undo-KaanRecallShield | Should -BeTrue

        $script:registry[$gpo] | Should -Be 1
        $script:registry["HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\ShowCopilotButton"] | Should -Be 1
        $script:registry.ContainsKey("HKLM:\SOFTWARE\$script:ai\DisableAIDataAnalysis") | Should -BeFalse
        $script:registry.ContainsKey("HKCU:\Software\$script:ai\DisableClickToDo") | Should -BeFalse
        $script:registry.Count | Should -Be 2
    }

    It "removes the shield and the old TurnOffRecall values when no backup exists" {
        foreach ($v in Get-KaanRecallShieldValues) { $script:registry["$($v.Path)\$($v.Name)"] = $v.Value }
        $script:registry["HKLM:\SOFTWARE\$script:ai\TurnOffRecall"] = 1
        $script:registry["HKCU:\Software\$script:ai\TurnOffRecall"] = 1

        Undo-KaanRecallShield | Should -BeTrue

        $script:registry.Count | Should -Be 0
    }

    It "changes nothing and takes no backup in DryRun" {
        $script:sync.DryRun = $true

        Invoke-KaanRecallShield | Should -BeTrue
        Undo-KaanRecallShield | Should -BeTrue

        $script:writes | Should -Be 0
        $script:registry.Count | Should -Be 0
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        Test-Path -LiteralPath $script:backupDir | Should -BeFalse
    }

    It "disables WSAIFabricSvc service and Recall feature on apply, restores on undo" {
        $script:svcStatus = @{ WSAIFabricSvc = 'Running' }
        $script:svcStartup = @{ WSAIFabricSvc = 'Manual' }
        $script:dismState = 'Enabled'

        Mock Get-Service {
            [pscustomobject]@{ Name = 'WSAIFabricSvc'; Status = $script:svcStatus['WSAIFabricSvc']; StartType = $script:svcStartup['WSAIFabricSvc'] }
        } -ParameterFilter { $Name -eq 'WSAIFabricSvc' }
        Mock Stop-Service {
            $script:svcStatus['WSAIFabricSvc'] = 'Stopped'
        } -ParameterFilter { $Name -eq 'WSAIFabricSvc' }
        Mock Set-Service {
            $script:svcStartup['WSAIFabricSvc'] = $StartupType
        } -ParameterFilter { $Name -eq 'WSAIFabricSvc' }
        Mock Get-WindowsOptionalFeature {
            [pscustomobject]@{ FeatureName = 'Recall'; State = $script:dismState }
        }
        Mock Disable-WindowsOptionalFeature {
            $script:dismState = 'Disabled'
        }
        Mock Enable-WindowsOptionalFeature {
            $script:dismState = 'Enabled'
        }

        Invoke-KaanRecallShield | Should -BeTrue

        $script:svcStatus['WSAIFabricSvc'] | Should -Be 'Stopped'
        $script:svcStartup['WSAIFabricSvc'] | Should -Be 'Manual'
        $script:dismState | Should -Be 'Disabled'

        Undo-KaanRecallShield | Should -BeTrue

        $script:svcStartup['WSAIFabricSvc'] | Should -Be 'Manual'
        $script:dismState | Should -Be 'Enabled'
    }

    It "persists original WSAIFabricSvc startup mode and OriginalRecallState via Save-KaanTrustedBackupFile before mutations" {
        $script:svcStatus = @{ WSAIFabricSvc = 'Running' }
        $script:svcStartup = @{ WSAIFabricSvc = 'Automatic' }
        $script:dismState = 'Enabled'

        Mock Get-Service {
            [pscustomobject]@{
                Name      = $Name
                Status    = $script:svcStatus[$Name]
                StartType = $script:svcStartup[$Name]
            }
        } -ParameterFilter { $Name -eq 'WSAIFabricSvc' }
        Mock Stop-Service { }
        Mock Set-Service { }
        Mock Get-WindowsOptionalFeature {
            [pscustomobject]@{ FeatureName = 'Recall'; State = $script:dismState }
        }
        Mock Disable-WindowsOptionalFeature { }

        Invoke-KaanRecallShield | Should -BeTrue

        $stateFiles = @(Get-ChildItem -LiteralPath $script:backupDir -Filter "RecallShield_*.json")
        $stateFiles.Count | Should -Be 1
        $stateContent = Get-Content -LiteralPath $stateFiles[0].FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        $stateContent.Services.WSAIFabricSvc | Should -Be 'Automatic'
        $stateContent.OriginalRecallState | Should -Be 'Enabled'
    }

    It "never mutates registry, services or DISM when RecallShield backup cannot be saved" {
        Mock Save-KaanTrustedBackupFile { throw "backup root untrusted" }
        Mock Set-Service { }
        Mock Disable-WindowsOptionalFeature { }

        Invoke-KaanRecallShield | Should -BeFalse

        $script:writes | Should -Be 0
        Should -Invoke Set-Service -Times 0 -Exactly
        Should -Invoke Disable-WindowsOptionalFeature -Times 0 -Exactly
    }

    It "restores exact original WSAIFabricSvc startup type and Recall feature from trusted backup, then retires it" {
        $script:svcStatus = @{ WSAIFabricSvc = 'Stopped' }
        $script:svcStartup = @{ WSAIFabricSvc = 'Disabled' }
        $script:dismState = 'Disabled'

        Mock Get-Service {
            [pscustomobject]@{
                Name      = $Name
                Status    = $script:svcStatus[$Name]
                StartType = $script:svcStartup[$Name]
            }
        } -ParameterFilter { $Name -eq 'WSAIFabricSvc' }
        Mock Set-Service {
            $script:svcStartup[$Name] = $StartupType
        }
        Mock Get-WindowsOptionalFeature {
            [pscustomobject]@{ FeatureName = 'Recall'; State = $script:dismState }
        }
        Mock Enable-WindowsOptionalFeature {
            $script:dismState = 'Enabled'
        }

        $null = New-Item -ItemType Directory -Path $script:backupDir -Force
        $stateFilePath = Join-Path $script:backupDir "RecallShield_20260101_000000.json"
        [pscustomobject]@{
            Services = @{
                WSAIFabricSvc = 'Automatic'
            }
            OriginalRecallState = 'Disabled'
            Timestamp = (Get-Date -Format 'o')
        } | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $stateFilePath -Encoding UTF8

        Undo-KaanRecallShield | Should -BeTrue

        $script:svcStartup['WSAIFabricSvc'] | Should -Be 'Automatic'
        # Recall was recorded as Disabled originally, so it should NOT be enabled
        $script:dismState | Should -Be 'Disabled'
        Should -Invoke Enable-WindowsOptionalFeature -Times 0 -Exactly
        # State file should be retired with .restored after undo
        Test-Path -LiteralPath $stateFilePath | Should -BeFalse
        Test-Path -LiteralPath "$stateFilePath.restored" | Should -BeTrue
    }

    It "never enables Recall or changes WSAIFabricSvc when no RecallShield backup exists" {
        $script:dismState = 'Disabled'
        Mock Get-WindowsOptionalFeature {
            [pscustomobject]@{ FeatureName = 'Recall'; State = $script:dismState }
        }
        Mock Enable-WindowsOptionalFeature { $script:dismState = 'Enabled' }
        Mock Set-Service { }

        Undo-KaanRecallShield | Should -BeTrue

        $script:dismState | Should -Be 'Disabled'
        Should -Invoke Enable-WindowsOptionalFeature -Times 0 -Exactly
        Should -Invoke Set-Service -Times 0 -Exactly
    }

    It "maps legacy WPFTweaksRecallAiDisable to WPFTweaksDeepAiDisable and routes apply/undo to Set-KaanDeepAiFeatureState" {
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        $legacyMap = Get-KaanLegacyKeyMap
        $legacyMap.ContainsKey('WPFTweaksRecallAiDisable') | Should -BeTrue
        $legacyMap['WPFTweaksRecallAiDisable'].Keys | Should -Be @('WPFTweaksDeepAiDisable')

        $script:invokedApply = $false
        $script:invokedUndo = $false

        function Set-KaanDeepAiFeatureState {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')]
            param([switch]$Undo, [switch]$DryRun)
            $null = $DryRun
            if ($Undo) { $script:invokedUndo = $true } else { $script:invokedApply = $true }
            return $true
        }

        Invoke-KaanCrysisTweak -TweakKey "WPFTweaksDeepAiDisable" | Should -BeTrue
        $script:invokedApply | Should -BeTrue
        $script:invokedUndo | Should -BeFalse

        Invoke-KaanCrysisTweak -TweakKey "WPFTweaksDeepAiDisable" -Undo | Should -BeTrue
        $script:invokedUndo | Should -BeTrue
    }
}
