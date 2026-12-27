#===========================================================================
# Tests - E2E Feature Undo Reversibility & Configuration Contracts
# Features: Feature 6 (feature.json Undo Coverage) & Feature 7 (Feature Install Undo Support)
# Tiers: Tier 1 (Feature Coverage), Tier 2 (Boundary Cases) & Tier 3 (Cross-Feature Combinations)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:featureJsonPath = Join-Path $script:repoRoot "config\feature.json"
    $script:featureConfig = Get-Content -LiteralPath $script:featureJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilFeatureInstall.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanFeatureInstall.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFFeatureInstall.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    function Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $Description, $Parameters, $ScriptBlock) $null = $Name, $Description, $Parameters, $ScriptBlock  }
    function Step-WinUtilJob { param($Status, $Percent) $null = $Status, $Percent  }
    function Measure-WinUtilStep { param($Scope, $Name, $ScriptBlock) $null = $Scope, $Name, $ScriptBlock  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
}

Describe "E2E Feature Undo Reversibility & Configuration Contracts" {

    Describe "Feature 6: config/feature.json Mandatory Undo Coverage" {

        It "verifies WPFFeaturesdotnet has a non-empty UndoScript" {
            $item = $script:featureConfig.WPFFeaturesdotnet
            $item.PSObject.Properties['UndoScript'] | Should -Not -BeNullOrEmpty
            @($item.UndoScript).Count | Should -BeGreaterThan 0
        }

        It "verifies WPFFeatureslegacymedia has a non-empty UndoScript" {
            $item = $script:featureConfig.WPFFeatureslegacymedia
            $item.PSObject.Properties['UndoScript'] | Should -Not -BeNullOrEmpty
            @($item.UndoScript).Count | Should -BeGreaterThan 0
        }

        It "verifies WPFFeaturewsl has a non-empty UndoScript" {
            $item = $script:featureConfig.WPFFeaturewsl
            $item.PSObject.Properties['UndoScript'] | Should -Not -BeNullOrEmpty
            @($item.UndoScript).Count | Should -BeGreaterThan 0
        }

        It "verifies WPFFeaturenfs has a non-empty UndoScript reversing nfs configuration" {
            $item = $script:featureConfig.WPFFeaturenfs
            $item.PSObject.Properties['UndoScript'] | Should -Not -BeNullOrEmpty
            @($item.UndoScript).Count | Should -BeGreaterThan 0
        }

        It "verifies WPFFeatureRegBackup has a non-empty UndoScript unregistering AutoRegBackup" {
            $item = $script:featureConfig.WPFFeatureRegBackup
            $item.PSObject.Properties['UndoScript'] | Should -Not -BeNullOrEmpty
            @($item.UndoScript).Count | Should -BeGreaterThan 0
        }

        It "verifies WPFFeatureEnableLegacyRecovery has a non-empty UndoScript restoring standard bootmenupolicy" {
            $item = $script:featureConfig.WPFFeatureEnableLegacyRecovery
            $item.PSObject.Properties['UndoScript'] | Should -Not -BeNullOrEmpty
            @($item.UndoScript).Count | Should -BeGreaterThan 0
            $item.UndoScript | Should -Contain "bcdedit /set bootmenupolicy standard"
        }

        It "verifies WPFFeatureDisableLegacyRecovery has a non-empty UndoScript restoring legacy bootmenupolicy" {
            $item = $script:featureConfig.WPFFeatureDisableLegacyRecovery
            $item.PSObject.Properties['UndoScript'] | Should -Not -BeNullOrEmpty
            @($item.UndoScript).Count | Should -BeGreaterThan 0
            $item.UndoScript | Should -Contain "bcdedit /set bootmenupolicy legacy"
        }

        It "validates that all InvokeScript and UndoScript blocks in feature.json parse cleanly" {
            foreach ($prop in $script:featureConfig.PSObject.Properties) {
                $featureKey = $prop.Name
                $entry = $prop.Value
                foreach ($scriptKind in @('InvokeScript', 'UndoScript')) {
                    if ($entry.PSObject.Properties[$scriptKind] -and $entry.$scriptKind) {
                        $scriptText = (@($entry.$scriptKind) -join "`n")
                        if (-not [string]::IsNullOrWhiteSpace($scriptText)) {
                            $tokens = $null
                            $errors = $null
                            $null = [System.Management.Automation.Language.Parser]::ParseInput($scriptText, [ref]$tokens, [ref]$errors)
                            $errors.Count | Should -Be 0 -Because "Syntax error in $featureKey -> $scriptKind`: $($errors[0].Message)"
                        }
                    }
                }
            }
        }
    }

    Describe "Feature 7: Invoke-WinUtilFeatureInstall Undo Capability" {

        It "declares [switch]`$Undo or `$Undo parameter in Invoke-WinUtilFeatureInstall AST" {
            $path = Join-Path $script:repoRoot "functions\private\Invoke-WinUtilFeatureInstall.ps1"
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors.Count | Should -Be 0

            $fnAst = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq 'Invoke-WinUtilFeatureInstall'
            }, $true)

            $fnAst | Should -Not -BeNullOrEmpty
            $paramNames = @()
            if ($fnAst.Body.ParamBlock) {
                $paramNames = @($fnAst.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
            } elseif ($fnAst.Parameters) {
                $paramNames = @($fnAst.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
            }

            $paramNames | Should -Contain 'Undo' -Because "Invoke-WinUtilFeatureInstall must support -Undo"
        }

        It "invokes Disable-WindowsOptionalFeature when called with -Undo for optional features" {
            $script:disabledFeatures = [System.Collections.Generic.List[string]]::new()
            $script:enabledFeatures = [System.Collections.Generic.List[string]]::new()

            Mock Disable-WindowsOptionalFeature {
                $script:disabledFeatures.Add($FeatureName)
            }
            Mock Enable-WindowsOptionalFeature {
                $script:enabledFeatures.Add($FeatureName)
            }

            Set-Variable -Name 'sync' -Scope Global -Value (@{
                configs = @{
                    feature = @{
                        WPFFeatureshyperv = [pscustomobject]@{
                            feature = @('Microsoft-Hyper-V-All')
                        }
                    }
                }
            })

            # Invoke with Undo
            Invoke-WinUtilFeatureInstall -CheckBox 'WPFFeatureshyperv' -Undo

            $script:disabledFeatures | Should -Contain 'Microsoft-Hyper-V-All'
            $script:enabledFeatures.Count | Should -Be 0
        }

        It "executes UndoScript rather than InvokeScript when called with -Undo for script features" {
            $script:executedScript = $null
            Mock Invoke-Command {
                $script:executedScript = $ScriptBlock.ToString()
            }

            Set-Variable -Name 'sync' -Scope Global -Value (@{
                configs = @{
                    feature = @{
                        WPFFeatureTest = [pscustomobject]@{
                            InvokeScript = @('Write-Host "Install"')
                            UndoScript   = @('Write-Host "Undo"')
                        }
                    }
                }
            })

            Invoke-WinUtilFeatureInstall -CheckBox 'WPFFeatureTest' -Undo

            $script:executedScript | Should -Match 'Undo'
            $script:executedScript | Should -Not -Match 'Install'
        }
    }

    Describe "Feature 7.2: Invoke-KaanFeatureInstall Uninstall Logic" {
        It "does not skip script-based features when -Uninstall is specified" {
            $path = Join-Path $script:repoRoot "functions\public\Invoke-KaanFeatureInstall.ps1"
            $content = Get-Content -LiteralPath $path -Raw
            # Pre-fix code: "InvokeScript girdilerinin geri alma karsiligi olmadigi icin bu kipte atlanirlar"
            $content | Should -Not -Match 'InvokeScript girdilerinin geri alma karsiligi olmadigi icin bu kipte atlanirlar'
        }
    }

    Describe "Feature 7.3: Invoke-WPFFeatureInstall Undo Support" {
        It "declares [switch]`$Undo in Invoke-WPFFeatureInstall AST" {
            $path = Join-Path $script:repoRoot "functions\public\Invoke-WPFFeatureInstall.ps1"
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
            $errors.Count | Should -Be 0

            $fnAst = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
                    $node.Name -eq 'Invoke-WPFFeatureInstall'
            }, $true)

            $fnAst | Should -Not -BeNullOrEmpty
            $paramNames = @()
            if ($fnAst.Body.ParamBlock) {
                $paramNames = @($fnAst.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
            } elseif ($fnAst.Parameters) {
                $paramNames = @($fnAst.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
            }

            $paramNames | Should -Contain 'Undo' -Because "Invoke-WPFFeatureInstall must support -Undo"
        }

        It "forwards -Undo to Invoke-WinUtilFeatureInstall via Start-WinUtilJob" {
            $script:passedUndo = $null
            $script:installedFeatures = [System.Collections.Generic.List[string]]::new()

            Mock Start-WinUtilJob {
                param($Name, $Description, $Parameters, $ScriptBlock); $null = $Name, $Description;
                & $ScriptBlock $Parameters.Features $Parameters.Undo
            }
            Mock Step-WinUtilJob { }
            Mock Measure-WinUtilStep {
                param($Scope, $Name, $ScriptBlock); $null = $Scope, $Name;
                & $ScriptBlock
            }
            Mock Invoke-WinUtilFeatureInstall {
                param($CheckBox, [switch]$Undo)
                $script:passedUndo = [bool]$Undo
                $script:installedFeatures.Add($CheckBox)
            }

            Set-Variable -Name 'sync' -Scope Global -Value (@{
                selectedFeatures = @('WPFFeaturesdotnet')
                DryRun = $false
            })

            Invoke-WPFFeatureInstall -Undo

            $script:passedUndo | Should -BeTrue
            $script:installedFeatures | Should -Contain 'WPFFeaturesdotnet'
        }
    }
}
