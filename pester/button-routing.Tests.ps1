#===========================================================================
# Tests - Work button routing

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFUpdatesdisable.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    function Start-WinUtilJob {
        param([string]$Name, [scriptblock]$ScriptBlock, [hashtable]$Parameters)
    }
    function Step-WinUtilJob {
        param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay, [switch]$Hide)
    }
    function Write-WinUtilLog {
        param($Message, $Level, $Component)
    }
    function Write-WinUtilErrorRecord {
        param($ErrorRecord, $Component, $Context)
    }
    function Invoke-WPFFeatureInstall { }
    function Invoke-WinUtilInstallPSProfile { }
}

Describe "Work button preflight" {
    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            ActiveJob = $null
            configs = @{
                feature = @{
                    WPFFeatureInstall = [pscustomobject]@{
                        Content = "Install Features"
                        function = "Invoke-WPFFeatureInstall"
                    }
                }
            }
            WPFUpdatesdisable = [pscustomobject]@{ Content = "Disable Updates" }
        })
        $script:capturedJob = $null

        Mock Step-WinUtilJob { }
        Mock Write-WinUtilLog { }
        Mock Write-WinUtilErrorRecord { }
        Mock Invoke-WPFFeatureInstall { }
        Mock Invoke-WPFUpdatesdisable { }
        Mock Confirm-WPFUpdatesdisable { $true }
        Mock Start-WinUtilJob {
            $script:capturedJob = [pscustomobject]@{
                Name = $Name
                ScriptBlock = $ScriptBlock
                Parameters = $Parameters
            }
        }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        Remove-Variable -Name capturedJob -Scope Script -ErrorAction SilentlyContinue
    }

    It "lets feature installation validate its selection before starting a job" {
        Invoke-WPFButton -Button "WPFFeatureInstall"

        Should -Invoke Invoke-WPFFeatureInstall -Times 1 -Exactly
        Should -Invoke Start-WinUtilJob -Times 0 -Exactly
    }

    It "does not start the update-disable job when confirmation is declined" {
        Mock Confirm-WPFUpdatesdisable { $false }

        Invoke-WPFButton -Button "WPFUpdatesdisable"

        Should -Invoke Confirm-WPFUpdatesdisable -Times 1 -Exactly
        Should -Invoke Start-WinUtilJob -Times 0 -Exactly
    }

    It "passes completed confirmation into the update-disable job" {
        Invoke-WPFButton -Button "WPFUpdatesdisable"

        Should -Invoke Start-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Name -eq "Disable Updates" -and $Parameters.UpdatesDisableConfirmed -eq $true
        }

        $jobParameters = $script:capturedJob.Parameters
        & $script:capturedJob.ScriptBlock @jobParameters

        Should -Invoke Invoke-WPFUpdatesdisable -Times 1 -Exactly -ParameterFilter { $Confirmed }
        Should -Invoke Confirm-WPFUpdatesdisable -Times 1 -Exactly
    }
}

Describe "Switch-driven buttons" {
    BeforeAll {
        function Invoke-WPFPresets {
            param(
                [Parameter(Position = 0)][Array]$preset = $null,
                [Parameter(Position = 1)][bool]$imported = $false,
                [Parameter(Position = 2)][string]$checkboxfilterpattern = "**"
            )
        }
        function Invoke-WPFTab { param([string]$ClickedTab) }
        function Invoke-WPFInstall { }
    }

    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            ActiveJob = $null
            configs = @{ feature = @{} }
        })
        Mock Step-WinUtilJob { }
        Mock Write-WinUtilErrorRecord { }
        Mock Invoke-WPFPresets { }
        Mock Invoke-WPFTab { }
        Mock Invoke-WPFInstall { }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "selects the <Button> bundle from preset <Preset>" -TestCases @(
        @{ Button = "WPFBundleDeveloper"; Preset = "KaanDeveloper" }
        @{ Button = "WPFBundleGamer"; Preset = "KaanGamer" }
        @{ Button = "WPFBundleSecurity"; Preset = "KaanSecurity" }
        @{ Button = "WPFBundleOffice"; Preset = "KaanOffice" }
    ) {
        param($Button, $Preset)

        Invoke-WPFButton -Button $Button

        Should -Invoke Invoke-WPFPresets -Times 1 -Exactly -ParameterFilter {
            @($preset)[0] -eq $Preset -and $checkboxfilterpattern -eq "WPFInstall*" -and -not $imported
        }
    }

    It "names only presets that preset.json defines" {
        $presets = Get-Content -Path (Join-Path $script:repoRoot "config\preset.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $source = Get-Content -Path (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1") -Raw
        $named = @([regex]::Matches($source, 'Invoke-WPFPresets\s+"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })

        $named.Count | Should -BeGreaterThan 0
        $missing = @($named | Where-Object { $null -eq $presets.PSObject.Properties[$_] })
        $missing | Should -BeNullOrEmpty
    }

    It "selects the <ExpectedPreset> entries of the <ExpectedKind> tab from <Button>" -TestCases @(
        @{ Button = "WPFCrysisConfigPresetStandard"; ExpectedKind = "Configs"; ExpectedPreset = "Standard" }
        @{ Button = "WPFCrysisConfigPresetMinimal"; ExpectedKind = "Configs"; ExpectedPreset = "Minimal" }
        @{ Button = "WPFCrysisConfigPresetAdvanced"; ExpectedKind = "Configs"; ExpectedPreset = "Advanced" }
        @{ Button = "WPFCrysisTweaksPresetStandard"; ExpectedKind = "Tweaks"; ExpectedPreset = "Standard" }
        @{ Button = "WPFCrysisTweaksPresetMinimal"; ExpectedKind = "Tweaks"; ExpectedPreset = "Minimal" }
        @{ Button = "WPFCrysisTweaksPresetAdvanced"; ExpectedKind = "Tweaks"; ExpectedPreset = "Advanced" }
    ) {
        param($Button, $ExpectedKind, $ExpectedPreset)
        Mock Invoke-WPFCrysisPreset { }

        Invoke-WPFButton -Button $Button

        Should -Invoke Invoke-WPFCrysisPreset -Times 1 -Exactly -ParameterFilter { $Kind -eq $ExpectedKind -and $Preset -eq $ExpectedPreset }
    }

    It "selects all entries of the <ExpectedKind> tab from <Button>" -TestCases @(
        @{ Button = "WPFCrysisConfigSelectAll"; ExpectedKind = "Configs" }
        @{ Button = "WPFCrysisTweaksSelectAll"; ExpectedKind = "Tweaks" }
    ) {
        param($Button, $ExpectedKind)
        Mock Invoke-WPFCrysisSelectAll { }

        Invoke-WPFButton -Button $Button

        Should -Invoke Invoke-WPFCrysisSelectAll -Times 1 -Exactly -ParameterFilter { $Kind -eq $ExpectedKind }
    }

    It "clears the Tweaks selection from its Temizle button" {
        Invoke-WPFButton -Button "WPFClearTweaksSelection"

        Should -Invoke Invoke-WPFPresets -Times 1 -Exactly -ParameterFilter {
            $imported -and $checkboxfilterpattern -eq "WPFTweak*" -and $null -eq $preset
        }
    }

    It "routes WPFCrysisTweaksInstallProfile to Invoke-WinUtilInstallPSProfile" {
        Mock Invoke-WinUtilInstallPSProfile { }
        Invoke-WPFButtonAction -Button "WPFCrysisTweaksInstallProfile"
        Should -Invoke Invoke-WinUtilInstallPSProfile -Times 1 -Exactly
    }

    It "no longer carries the removed upstream and orphaned buttons" {
        $source = Get-Content -Path (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1") -Raw
        foreach ($removed in @("WPFOOSUbutton", "Invoke-WPFOOSU", "WPFBundleLicensed", "WPFApplyLicensesNow", "-Label")) {
            $source | Should -Not -Match ([regex]::Escape($removed))
        }
    }

    It "matches button names the same way on Turkish Windows" {
        # A wildcard switch compares with the current culture, where 'I' and 'i' differ
        $culture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo("tr-TR")
            Invoke-WPFButton -Button "WPFinstall"
            Invoke-WPFButton -Button "WPFTab1BT"
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $culture
        }

        Should -Invoke Invoke-WPFInstall -Times 1 -Exactly
        Should -Invoke Invoke-WPFTab -Times 1 -Exactly
    }
}
