#===========================================================================
# Tests - Work button routing

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFUpdatesdisable.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    function Start-WinUtilJob {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param([string]$Name, [scriptblock]$ScriptBlock, [hashtable]$Parameters) $null = $Name, $ScriptBlock, $Parameters
    }
    function Step-WinUtilJob {
        param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide
    }
    function Write-WinUtilLog {
        param($Message, $Level, $Component) $null = $Message, $Level, $Component
    }
    function Write-WinUtilErrorRecord {
        param($ErrorRecord, $Component, $Context) $null = $ErrorRecord, $Component, $Context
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
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
            param(
                [Parameter(Position = 0)][Array]$preset = $null,
                [Parameter(Position = 1)][bool]$imported = $false,
                [Parameter(Position = 2)][string]$checkboxfilterpattern = "**"
            ) $null = $preset, $imported, $checkboxfilterpattern
        }
        function Invoke-WPFTab { param([string]$ClickedTab) $null = $ClickedTab  }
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
        param($Button, $Preset); $null = $Preset;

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
        param($Button, $ExpectedKind, $ExpectedPreset); $null = $ExpectedKind, $ExpectedPreset;
        Mock Invoke-WPFCrysisPreset { }

        Invoke-WPFButton -Button $Button

        Should -Invoke Invoke-WPFCrysisPreset -Times 1 -Exactly -ParameterFilter { $Kind -eq $ExpectedKind -and $Preset -eq $ExpectedPreset }
    }

    It "selects all entries of the <ExpectedKind> tab from <Button>" -TestCases @(
        @{ Button = "WPFCrysisConfigSelectAll"; ExpectedKind = "Configs" }
        @{ Button = "WPFCrysisTweaksSelectAll"; ExpectedKind = "Tweaks" }
    ) {
        param($Button, $ExpectedKind); $null = $ExpectedKind;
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

Describe "Invoke-WPFCrysisSelectAll" -Skip:([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne "STA") {
    # Select-all used to take every checkbox, including every member of a pick-one
    # ExclusiveGroup, so the next 'Secilenleri Uygula' was always refused by Get-KaanSelectionPlan
    BeforeAll {
        Add-Type -AssemblyName PresentationFramework
        function Invoke-WPFPresets { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param($preset, $imported, $checkboxfilterpattern) $null = $preset, $imported, $checkboxfilterpattern  }
    }

    BeforeEach {
        $script:selectedKeys = $null
        Mock Write-WinUtilLog { }
        Mock Invoke-WPFPresets { $script:selectedKeys = @($preset) }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "leaves out every member of a group with rivals, but not an entry alone in its group" {
        $entry = { param($group) if ($group) { [pscustomobject]@{ Type = "Checkbox"; ExclusiveGroup = $group } } else { [pscustomobject]@{ Type = "Checkbox" } } }
        $script:sync = [Hashtable]::Synchronized(@{
            configs = @{
                crysisconfig = [pscustomobject]@{
                    _meta       = [pscustomobject]@{ Version = 1 }
                    WPFPlain1   = & $entry $null
                    WPFDpiA     = & $entry "GoodbyeDPI Profili"
                    WPFDpiB     = & $entry "GoodbyeDPI Profili"
                    WPFDnsA     = & $entry "DNS Yapilandirmasi"
                    WPFDnsB     = & $entry "dns yapilandirmasi"
                    WPFSolo     = & $entry "Canary Sentry"
                    WPFPlain2   = & $entry $null
                    WPFTile     = [pscustomobject]@{ Type = "Button" }
                }
            }
        })
        foreach ($name in "WPFPlain1", "WPFDpiA", "WPFDpiB", "WPFDnsA", "WPFDnsB", "WPFSolo", "WPFPlain2") {
            $script:sync[$name] = [System.Windows.Controls.CheckBox]::new()
        }
        $script:sync["WPFTile"] = [System.Windows.Controls.Button]::new()

        Invoke-WPFCrysisSelectAll -Kind "Configs"

        @($script:selectedKeys | Sort-Object) | Should -Be @("WPFPlain1", "WPFPlain2", "WPFSolo")
        Should -Invoke Write-WinUtilLog -Times 1 -Exactly -ParameterFilter { $Message -like "*3 oge secildi*4 oge (ExclusiveGroup) secilmedi*" }
    }

    It "never selects two members of one ExclusiveGroup from the shipped CrysisConfig" {
        $shipped = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaanconfig.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:sync = [Hashtable]::Synchronized(@{ configs = @{ crysisconfig = $shipped } })
        $checkboxes = @($shipped.PSObject.Properties | Where-Object { -not $_.Name.StartsWith("_") -and [string]$_.Value.Type -eq "Checkbox" })
        foreach ($property in $checkboxes) { $script:sync[$property.Name] = [System.Windows.Controls.CheckBox]::new() }

        Invoke-WPFCrysisSelectAll -Kind "Configs"

        $groups = @($script:selectedKeys | ForEach-Object { [string]$shipped.$_.ExclusiveGroup } | Where-Object { $_ })
        @($groups | Group-Object | Where-Object Count -gt 1) | Should -BeNullOrEmpty
        # the plain entries are still selected
        $plain = @($checkboxes | Where-Object { -not $_.Value.ExclusiveGroup } | ForEach-Object Name)
        $plain.Count | Should -BeGreaterThan 0
        @($plain | Where-Object { $script:selectedKeys -notcontains $_ }) | Should -BeNullOrEmpty
        # and the 13 GoodbyeDPI, 4 DNS and 2 Sysmon pick-one entries are left to the user
        @($script:selectedKeys | Where-Object { $shipped.$_.ExclusiveGroup -in @("GoodbyeDPI Profili", "DNS Yapilandirmasi", "Sysmon Kural Seti") }) | Should -BeNullOrEmpty
    }
}

# The DryRun plan switch is case-sensitive; labels spelled "WPFtweaksbutton" and "WPFundoall"
# never matched the XAML names, so "Tweakleri Uygula" skipped the DryRun block entirely.
Describe "Case-sensitive button switches" {
    It "names only buttons that exist with exactly that spelling" {
        $known = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        $xaml = [IO.File]::ReadAllText((Join-Path $script:repoRoot "xaml\inputXML.xaml"))
        foreach ($match in [regex]::Matches($xaml, '(?<![\w:])(?:x:)?Name="(WPF[^"]+)"')) { [void]$known.Add($match.Groups[1].Value) }
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "config") -Filter *.json) {
            $config = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($property in $config.PSObject.Properties) { [void]$known.Add($property.Name) }
        }

        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1"), [ref]$null, [ref]$null)
        $switches = @($ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.SwitchStatementAst] -and $node.Flags.HasFlag([System.Management.Automation.Language.SwitchFlags]::CaseSensitive) }, $true))
        $switches.Count | Should -BeGreaterThan 0
        $labels = @($switches | ForEach-Object { $_.Clauses } | ForEach-Object { $_.Item1 } |
            Where-Object { $_ -is [System.Management.Automation.Language.StringConstantExpressionAst] -and $_.Value.StartsWith('WPF', [StringComparison]::Ordinal) } |
            ForEach-Object { $_.Value })

        $labels | Should -Contain 'WPFTweaksbutton'
        @($labels | Where-Object { -not $known.Contains($_) }) | Should -BeNullOrEmpty
    }
}

Describe "Set-WinUtilDNS in DryRun" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Set-WinUtilDNS.ps1")
    }

    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{ DryRun = $true; configs = @{ dns = @{} } })
        Mock Write-WinUtilLog { }
        Mock Get-NetAdapter { throw 'DryRun must not read or change adapters' }
    }

    AfterEach { Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue }

    It "changes no adapter's DNS and lets the tweak run go on" {
        Set-WinUtilDNS -DNSProvider "Cloudflare" | Should -BeTrue

        Should -Invoke Get-NetAdapter -Times 0 -Exactly
        Should -Invoke Write-WinUtilLog -ParameterFilter { $Component -eq 'DryRun' -and $Message -like '*DNS: Cloudflare*' }
    }
}
