BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Test-KaanAppxProtected.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanAppxCleanup.ps1")
    . (Join-Path $script:repoRoot "functions\private\Update-WinUtilSelections.ps1")
    . (Join-Path $script:repoRoot "functions\private\Reset-WPFCheckBoxes.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFImpex.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1")

    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Write-WinUtilErrorRecord { param($ErrorRecord, $Component, $Context) $null = $ErrorRecord, $Component, $Context  }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Name, [scriptblock]$ScriptBlock, [hashtable]$Parameters, [string]$Description) $null = $Name, $ScriptBlock, $Parameters, $Description  }
    function Step-WinUtilJob { param([string]$Status, [int]$Percent, [switch]$Hide) $null = $Status, $Percent, $Hide  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
    function Get-AppxPackage { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name, [switch]$AllUsers) $null = $Name, $AllUsers  }
    function Remove-AppxPackage { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([Parameter(ValueFromPipeline)]$InputObject, [switch]$AllUsers) process { $null = $InputObject, $AllUsers; } }
    function Get-AppxProvisionedPackage { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([switch]$Online) $null = $Online  }
    function Remove-AppxProvisionedPackage { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([Parameter(ValueFromPipeline)]$InputObject, [switch]$Online) process { $null = $InputObject, $Online; } }
}

Describe "AppX Allowlist & v2 Import" {
    BeforeEach {
        $appxObj = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\appx.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $allowObj = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\appx_allowlist.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $tweaksObj = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json

        $script:sync = [Hashtable]::Synchronized(@{
            configs = @{
                appx           = $appxObj
                appx_allowlist = $allowObj
                tweaks         = $tweaksObj
            }
            selectedApps          = [System.Collections.Generic.List[string]]::new()
            selectedTweaks        = [System.Collections.Generic.List[string]]::new()
            selectedToggles       = [System.Collections.Generic.List[string]]::new()
            selectedFeatures      = [System.Collections.Generic.List[string]]::new()
            selectedAppx          = [System.Collections.Generic.List[string]]::new()
            selectedCrysisTweaks  = [System.Collections.Generic.List[string]]::new()
            selectedCrysisConfigs = [System.Collections.Generic.List[string]]::new()
        })
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "protects Store, runtime, XboxGamingOverlay, and core utility packages in Test-KaanAppxProtected" {
        Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.WindowsStore' | Should -BeTrue
        Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.VCLibs.140.00' | Should -BeTrue
        Test-KaanAppxProtected -PackageIdOrKey 'WPFAppxMicrosoft_WindowsCalculator' | Should -BeTrue
        Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.XboxGamingOverlay' | Should -BeTrue
        Test-KaanAppxProtected -PackageIdOrKey 'WPFAppxMicrosoft_XboxGamingOverlay' | Should -BeTrue
        Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.WindowsFeedbackHub' | Should -BeFalse
    }

    It "protects Microsoft.XboxGamingOverlay in appx.json, appx_allowlist.json, and fallback list" {
        $script:sync.configs.appx_allowlist.ProtectedPackages | Should -Contain 'Microsoft.XboxGamingOverlay'
        $script:sync.configs.appx.WPFAppxMicrosoft_XboxGamingOverlay.Protected | Should -BeTrue
        $script:sync.configs.appx.WPFAppxMicrosoft_XboxGamingOverlay.SafeToRemove | Should -BeFalse

        # Fallback path when $sync.configs is absent
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.XboxGamingOverlay' | Should -BeTrue
    }

    It "skips protected packages by default in Invoke-KaanAppxCleanup and honors -IncludeProtected" {
        Mock Get-AppxPackage { @([pscustomobject]@{ PackageFullName = 'MockPkg' }) }
        Mock Remove-AppxPackage { }
        Mock Get-AppxProvisionedPackage { @() }

        Invoke-KaanAppxCleanup -PackageIds @('Microsoft.WindowsStore', 'Microsoft.WindowsFeedbackHub')
        Should -Invoke Get-AppxPackage -Times 2 -Exactly -ParameterFilter { $Name -eq '*Microsoft.WindowsFeedbackHub*' }
        Should -Invoke Get-AppxPackage -Times 0 -Exactly -ParameterFilter { $Name -eq '*Microsoft.WindowsStore*' }

        Invoke-KaanAppxCleanup -PackageIds @('Microsoft.WindowsStore') -IncludeProtected
        Should -Invoke Get-AppxPackage -Times 2 -Exactly -ParameterFilter { $Name -eq '*Microsoft.WindowsStore*' }
    }

    It "imports v2 envelope JSON in Invoke-WPFImpex" {
        $v2Path = Join-Path $TestDrive "v2config.json"
        $v2Json = @{
            schemaVersion = 2
            selections    = @('WPFTweaksTelemetry')
        } | ConvertTo-Json -Depth 4
        [IO.File]::WriteAllText($v2Path, $v2Json, [Text.UTF8Encoding]::new($false))

        Mock Reset-WPFCheckBoxes { }
        Mock Write-WinUtilLog { }

        Invoke-WPFImpex -type "import" -Config $v2Path -ThrowOnError

        $script:sync.selectedTweaks | Should -Contain 'WPFTweaksTelemetry'
    }

    It "checks only non-protected AppX entries on WPFSelectSafeAppx" {
        $appxHashtable = @{}
        foreach ($prop in $script:sync.configs.appx.PSObject.Properties) {
            $appxHashtable[$prop.Name] = $prop.Value
            $script:sync[$prop.Name] = [pscustomobject]@{ IsChecked = $false }
        }
        $script:sync.configs.appxHashtable = $appxHashtable

        Invoke-WPFButtonAction -Button 'WPFSelectSafeAppx'

        $script:sync['WPFAppxMicrosoft_WindowsCalculator'].IsChecked | Should -BeFalse
        $script:sync['WPFAppxMicrosoft_WindowsCamera'].IsChecked | Should -BeFalse
        $script:sync['WPFAppxMicrosoft_XboxGamingOverlay'].IsChecked | Should -BeFalse
        $script:sync['WPFAppxMicrosoft_WindowsFeedbackHub'].IsChecked | Should -BeTrue
        $script:sync['WPFAppxMicrosoft_BingNews'].IsChecked | Should -BeTrue
    }
}
