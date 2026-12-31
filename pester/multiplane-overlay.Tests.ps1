#===========================================================================
# Tests - Multiplane Overlay

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:config = Get-Content (Join-Path $script:repoRoot "config\tweaks.json") -Raw | ConvertFrom-Json
    $script:states = @(
        [pscustomobject]@{
            Path = 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm'
            Name = 'OverlayTestMode'
            Type = 'DWord'
            DefaultValue = '0'
            Values = [pscustomobject]@{ Enabled = '<RemoveEntry>'; 'Disabled (Compatibility)' = '5'; 'Fully Disabled' = '5' }
        },
        [pscustomobject]@{
            Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers'
            Name = 'DisableOverlays'
            Type = 'DWord'
            DefaultValue = '0'
            Values = [pscustomobject]@{ Enabled = '<RemoveEntry>'; 'Disabled (Compatibility)' = '<RemoveEntry>'; 'Fully Disabled' = '1' }
        }
    )
    . (Join-Path $script:repoRoot "functions\private\Get-WinUtilRegistryComboState.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-WinUtilRegistryComboValue.ps1")
    . (Join-Path $script:repoRoot "functions\private\Set-WinUtilRegistryComboState.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    function Set-WinUtilRegistry {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($Name, $Path, $Type, $Value) $null = $Name, $Path, $Type, $Value
    }
}

Describe "Multiplane Overlay configuration" {
    It "exposes WPFMultiplaneOverlay as a reversible Checkbox in kaantweaks.json (24H2+ DisableOverlays=1)" {
        $kt = Get-Content (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $mpo = $kt.WPFMultiplaneOverlay
        $mpo | Should -Not -BeNullOrEmpty
        $mpo.Type | Should -Be "Checkbox"
        $mpo.Reversible | Should -BeTrue
        $mpo.TechnicalTarget | Should -Match 'DisableOverlays=1'
        $mpo.TechnicalTarget | Should -Match 'OverlayTestMode=5'
    }
}

Describe "Get-WinUtilRegistryComboState" {
    It "treats missing registry properties and paths as absent" -TestCases @(
        @{ Exception = [System.Management.Automation.PSArgumentException]::new("Property is missing") }
        @{ Exception = [System.Management.Automation.ItemNotFoundException]::new("Path is missing") }
    ) {
        param($Exception); $null = $Exception;
        Mock Get-ItemProperty { throw $Exception }

        Get-WinUtilRegistryComboState -Registry $script:states | Should -Be "Enabled"
    }

    It "reports Enabled when the values are absent or zero" -TestCases @(
        @{ OverlayTestMode = $null; DisableOverlays = $null }
        @{ OverlayTestMode = 0; DisableOverlays = 0 }
    ) {
        param($OverlayTestMode, $DisableOverlays); $null = $OverlayTestMode, $DisableOverlays;
        Mock Get-ItemProperty {
            if ($Name -eq "OverlayTestMode") {
                return [pscustomobject]@{ OverlayTestMode = $OverlayTestMode }
            }
            [pscustomobject]@{ DisableOverlays = $DisableOverlays }
        }

        Get-WinUtilRegistryComboState -Registry $script:states | Should -Be "Enabled"
    }

    It "reports each disabled state" -TestCases @(
        @{ OverlayTestMode = 5; DisableOverlays = $null; Expected = "Disabled (Compatibility)" }
        @{ OverlayTestMode = 5; DisableOverlays = 1; Expected = "Fully Disabled" }
    ) {
        param($OverlayTestMode, $DisableOverlays, $Expected); $null = $OverlayTestMode, $DisableOverlays;
        Mock Get-ItemProperty {
            if ($Name -eq "OverlayTestMode") {
                return [pscustomobject]@{ OverlayTestMode = $OverlayTestMode }
            }
            [pscustomobject]@{ DisableOverlays = $DisableOverlays }
        }

        Get-WinUtilRegistryComboState -Registry $script:states | Should -Be $Expected
    }

    It "rejects an unsupported combination" {
        Mock Get-ItemProperty {
            if ($Name -eq "OverlayTestMode") {
                return [pscustomobject]@{ OverlayTestMode = 0 }
            }
            [pscustomobject]@{ DisableOverlays = 1 }
        }

        { Get-WinUtilRegistryComboState -Registry $script:states } | Should -Throw "Registry values do not match a supported state."
    }
}

Describe "Set-WinUtilRegistryComboState" {
    BeforeEach {
        $script:registryValues = @{ OverlayTestMode = 0; DisableOverlays = 0 }
        Mock Get-ItemProperty {
            param($Path, $Name); $null = $Path;
            $registryName = [string]$Name
            if ($script:registryValues.ContainsKey($registryName)) {
                $result = [pscustomobject]@{}
                $result | Add-Member -NotePropertyName $registryName -NotePropertyValue $script:registryValues[$registryName]
                return $result
            }
            [pscustomobject]@{}
        }
        Mock Set-WinUtilRegistry {
            param($Name, $Path, $Type, $Value); $null = $Path, $Type;
            if ($Value -eq "<RemoveEntry>") {
                $script:registryValues.Remove($Name)
            } else {
                $script:registryValues[$Name] = [int]$Value
            }
        }
    }

    It "applies each configured state" -TestCases @(
        @{ State = "Enabled"; OverlayTestMode = $null; DisableOverlays = $null }
        @{ State = "Disabled (Compatibility)"; OverlayTestMode = 5; DisableOverlays = $null }
        @{ State = "Fully Disabled"; OverlayTestMode = 5; DisableOverlays = 1 }
    ) {
        param($State, $OverlayTestMode, $DisableOverlays)

        Set-WinUtilRegistryComboState -Registry $script:states -State $State

        $script:registryValues.OverlayTestMode | Should -Be $OverlayTestMode
        $script:registryValues.DisableOverlays | Should -Be $DisableOverlays
    }

    It "restores previous values when verification fails" {
        Mock Set-WinUtilRegistry {
            param($Name, $Path, $Type, $Value); $null = $Path, $Type;
            if ($Name -eq "DisableOverlays" -and $Value -eq 1) {
                return
            }
            if ($Value -eq "<RemoveEntry>") {
                $script:registryValues.Remove($Name)
            } else {
                $script:registryValues[$Name] = [int]$Value
            }
        }

        { Set-WinUtilRegistryComboState -Registry $script:states -State "Fully Disabled" } | Should -Throw "Unable to apply registry state*"
        $script:registryValues.OverlayTestMode | Should -Be 0
        $script:registryValues.DisableOverlays | Should -Be 0
    }

    It "restores absence when a state cannot be applied" {
        $script:registryValues.Clear()
        Mock Set-WinUtilRegistry {
            param($Name, $Path, $Type, $Value); $null = $Path, $Type;
            if ($Name -eq "DisableOverlays" -and $Value -eq 1) {
                return
            }
            if ($Value -eq "<RemoveEntry>") {
                $script:registryValues.Remove($Name)
            } else {
                $script:registryValues[$Name] = [int]$Value
            }
        }

        { Set-WinUtilRegistryComboState -Registry $script:states -State "Fully Disabled" } | Should -Throw "Unable to apply registry state*"
        $script:registryValues.ContainsKey("OverlayTestMode") | Should -BeFalse
        $script:registryValues.ContainsKey("DisableOverlays") | Should -BeFalse
    }

    It "reports when the previous values cannot be restored" {
        Mock Set-WinUtilRegistry {
            param($Name, $Path, $Type, $Value); $null = $Path, $Type;
            if (($Name -eq "DisableOverlays" -and $Value -eq 1) -or ($Name -eq "OverlayTestMode" -and $Value -eq 0)) {
                return
            }
            if ($Value -eq "<RemoveEntry>") {
                $script:registryValues.Remove($Name)
            } else {
                $script:registryValues[$Name] = [int]$Value
            }
        }

        { Set-WinUtilRegistryComboState -Registry $script:states -State "Fully Disabled" } | Should -Throw "*previous registry state could not be restored*"
    }
}
