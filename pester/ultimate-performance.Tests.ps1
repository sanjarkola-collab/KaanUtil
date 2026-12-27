#===========================================================================
# Tests - the Ultimate Performance buttons (Invoke-WPFUltimatePerformance)
#===========================================================================
# powercfg is a script function here, so nothing reaches the real power plans.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFUltimatePerformance.ps1")

    function Step-WinUtilJob { param([string]$Status, [int]$Percent, [string]$State) $null = $Status, $Percent, $State  }
    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Set-KaanUltimatePowerPlan { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [string]$StatePath, [switch]$DryRun); $null = $Undo, $StatePath, $DryRun;  $true }
    function powercfg { $script:powercfgCalls.Add(($args -join ' ')) }
}

Describe "Invoke-WPFUltimatePerformance" {
    BeforeEach {
        $script:powercfgCalls = [System.Collections.Generic.List[string]]::new()
        Mock Set-KaanUltimatePowerPlan { $true }
    }

    It "goes back to the recorded plan on disable instead of resetting every plan" {
        Invoke-WPFUltimatePerformance

        Should -Invoke Set-KaanUltimatePowerPlan -Times 1 -Exactly -ParameterFilter { $Undo }
        $script:powercfgCalls | Should -BeNullOrEmpty
    }

    It "activates through the plan-reusing path on enable" {
        Invoke-WPFUltimatePerformance -Enable

        Should -Invoke Set-KaanUltimatePowerPlan -Times 1 -Exactly -ParameterFilter { -not $Undo }
        $script:powercfgCalls | Should -BeNullOrEmpty
    }

    It "turns a failure into an error the job reports" {
        Mock Set-KaanUltimatePowerPlan { $false }

        { Invoke-WPFUltimatePerformance } | Should -Throw '*previous power plan*'
        { Invoke-WPFUltimatePerformance -Enable } | Should -Throw '*could not be activated*'
    }

    It "leaves no code that resets every power plan" {
        $hits = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "functions") -Recurse -Filter *.ps1 | ForEach-Object {
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$null)
                $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $node.Extent.Text -match '(?i)restoredefaultschemes' }, $true)
            })
        $hits | Should -BeNullOrEmpty
    }
}
