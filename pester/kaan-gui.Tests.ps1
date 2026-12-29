#===========================================================================
# Tests - CrysisConfig / CrysisTweaks tabs and the window chrome they rely on
#===========================================================================
# Everything here is read-only: the tabs are built into a window that is never shown, the
# applied-state text only reads the registry and the VPN Guard switch only asks the Task
# Scheduler. No handler that changes the system is called; Invoke-WPFButton is a stub.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:xamlPath = Join-Path $script:repoRoot "xaml\inputXML.xaml"
    # UTF-8 explicitly: the XAML has no BOM and Windows PowerShell 5.1 would read it as ANSI
    $script:xamlText = [IO.File]::ReadAllText($script:xamlPath, [Text.Encoding]::UTF8)
    $script:xaml = [xml]$script:xamlText
    $script:xamlNames = @($script:xaml.SelectNodes("//*[@Name]") | ForEach-Object { $_.GetAttribute("Name") })
    $script:rendererPath = Join-Path $script:repoRoot "functions\public\Invoke-WPFUIElements.ps1"
    $script:rendererText = @(
        [IO.File]::ReadAllText($script:rendererPath, [Text.Encoding]::UTF8),
        [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\private\Build-KaanUiElementHelpers.ps1"), [Text.Encoding]::UTF8),
        [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\private\Get-KaanCrysisEntryState.ps1"), [Text.Encoding]::UTF8),
        [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\private\Initialize-WPFCrysisTab.ps1"), [Text.Encoding]::UTF8)
    ) -join "`r`n"

    function script:Get-KaanTestConfig {
        param([string]$Name)
        $path = Join-Path $script:repoRoot "config\$Name.json"
        if (-not (Test-Path -LiteralPath $path)) {
            if ($Name -eq 'crysisconfig') { $path = Join-Path $script:repoRoot "config\kaanconfig.json" }
            elseif ($Name -eq 'crysistweaks') { $path = Join-Path $script:repoRoot "config\kaantweaks.json" }
        }
        [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8) | ConvertFrom-Json
    }

    # WPF windows need an STA thread; pwsh runs Pester on an MTA one. The build runs in its own
    # STA runspace and hands back plain values.
    function script:Invoke-KaanStaBuild {
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = "STA"
        $runspace.ThreadOptions = "ReuseThread"
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        try {
            [void]$shell.AddScript({
                param($RepoRoot)
                $ErrorActionPreference = "Stop"
                Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

                $text = [IO.File]::ReadAllText((Join-Path $RepoRoot "xaml\inputXML.xaml"), [Text.Encoding]::UTF8)
                [xml]$xml = $text
                $form = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))

                $sync = [Hashtable]::Synchronized(@{})
                $sync.Form = $form
                foreach ($node in $xml.SelectNodes("//*[@Name]")) {
                    $name = $node.GetAttribute("Name")
                    $sync[$name] = $form.FindName($name)
                }
                $readConfig = {
                    param($n)
                    $cfgPath = Join-Path $RepoRoot "config\$n.json"
                    if (-not (Test-Path -LiteralPath $cfgPath)) {
                        if ($n -eq 'crysisconfig') { $cfgPath = Join-Path $RepoRoot "config\kaanconfig.json" }
                        elseif ($n -eq 'crysistweaks') { $cfgPath = Join-Path $RepoRoot "config\kaantweaks.json" }
                    }
                    [IO.File]::ReadAllText($cfgPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
                }
                $sync.configs = @{
                    crysistweaks = & $readConfig "crysistweaks"
                    crysisconfig = & $readConfig "crysisconfig"
                    goodbyedpi = & $readConfig "goodbyedpi"
                }
                $sync.Buttons = [System.Collections.Generic.List[PSObject]]::new()
                $sync.selectedCrysisTweaks = [System.Collections.Generic.List[string]]::new()
                $sync.selectedCrysisConfigs = [System.Collections.Generic.List[string]]::new()
                $sync.ActiveJob = $null

                . (Join-Path $RepoRoot "functions\public\Invoke-WPFUIThread.ps1")
                . (Join-Path $RepoRoot "functions\private\Get-WinUtilEntryToolTip.ps1")
                . (Join-Path $RepoRoot "functions\private\Get-KaanCrysisEntryState.ps1")
                . (Join-Path $RepoRoot "functions\private\Initialize-WPFCrysisTab.ps1")
                . (Join-Path $RepoRoot "functions\public\Invoke-WPFUIElements.ps1")
                # The real select-all, with the preset call it ends in captured instead of run
                . (Join-Path $RepoRoot "functions\public\Invoke-WPFButton.ps1")
                function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component }
                function Invoke-WPFPresets { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param($preset, $imported, $checkboxfilterpattern) $null = $imported, $checkboxfilterpattern; $script:PresetKeys = @($preset) }
                function Invoke-WPFSelectedCheckboxesUpdate {
                    param($type, $checkboxName)
                    $listName = if ($sync.configs.crysistweaks.PSObject.Properties[$checkboxName]) { "selectedCrysisTweaks" } else { "selectedCrysisConfigs" }
                    if ($type -eq "Add") { $sync[$listName].Add($checkboxName) } else { [void]$sync[$listName].Remove($checkboxName) }
                }
                function Invoke-WPFButton { param($Button) $script:ClickedButton = $Button }

                $sync.selectedCrysisTweaks.Add("WPFTweaksGameDVR")
                # The same call Initialize-WinUtilTabContent makes: the plain column renderer
                Invoke-WPFUIElements -configVariable $sync.configs.crysistweaks -targetGridName "kaantweakspanel" -columncount 2 -SortByOrder
                Invoke-WPFUIElements -configVariable $sync.configs.crysisconfig -targetGridName "kaanconfigpanel" -columncount 2 -SortByOrder

                $result = @{}
                $result.MetaControl = $null -ne $sync["_meta"]
                # The column layout names a help link "<key>Link"; none may exist for these entries
                $entryKeys = @(foreach ($configName in "crysistweaks", "crysisconfig") { $sync.configs[$configName].PSObject.Properties.Name })
                $result.LinkControls = @($entryKeys | Where-Object { $null -ne $sync["$($_)Link"] } | ForEach-Object { "$($_)Link" })
                $result.Types = @{}
                foreach ($configName in "crysistweaks", "crysisconfig") {
                    foreach ($property in $sync.configs[$configName].PSObject.Properties) {
                        if ($property.Name.StartsWith("_")) { continue }
                        $control = $sync[$property.Name]
                        $result.Types[$property.Name] = if ($null -eq $control) { "<missing>" } else { $control.GetType().Name + "|" + $control.Name }
                    }
                }
                $result.TweaksRecords = $sync.KaanCrysisViews["KaanTweaks"].Records.Count
                $result.ConfigRecords = $sync.KaanCrysisViews["KaanConfig"].Records.Count
                # The panels are the standard ones: a border per config Panel, a plain label per category
                $result.ConfigColumns = @($sync["kaanconfigpanel"].Children | Where-Object { $_ -is [System.Windows.Controls.Border] }).Count
                $result.ConfigLabels = @($sync.KaanCrysisViews["KaanConfig"].Sections | ForEach-Object { $_.Label.GetType().Name } | Sort-Object -Unique)
                $result.ConfigSections = $sync.KaanCrysisViews["KaanConfig"].Sections.Count

                # Within a category the config's Order holds, checkboxes before buttons as on every tab
                $result.OrderViolations = @()
                foreach ($tab in "KaanTweaks", "KaanConfig") {
                    $tabConfig = if ($tab -eq "KaanTweaks") { $sync.configs.crysistweaks } else { $sync.configs.crysisconfig }
                    $lastSection = $null
                    $lastRank = 0
                    $lastOrder = 0
                    foreach ($record in $sync.KaanCrysisViews[$tab].Records) {
                        if (-not [object]::ReferenceEquals($record.Section, $lastSection)) {
                            $lastSection = $record.Section
                            $lastRank = -1
                            $lastOrder = -1
                        }
                        $rank = if ($record.Kind -eq "Button") { 1 } else { 0 }
                        $order = [int]$tabConfig.PSObject.Properties[$record.Name].Value.Order
                        if ($rank -lt $lastRank -or ($rank -eq $lastRank -and $order -lt $lastOrder)) {
                            $result.OrderViolations += $record.Name
                        }
                        $lastRank = $rank
                        $lastOrder = $order
                    }
                }

                # A button is as wide as its caption (the theme width would cut it), never narrower than the Config tab's
                $result.NarrowButtons = @($sync.KaanCrysisViews["KaanConfig"].Records | Where-Object {
                    $_.Kind -eq "Button" -and -not ([double]::IsNaN($_.Element.Width) -and $_.Element.MinWidth -ge 350)
                } | ForEach-Object { $_.Name })

                # Every entry says what it is before it is clicked or applied
                $result.CheckBoxTip = [string]$sync["WPFTweaksGameDVR"].ToolTip
                $result.ButtonTip = [string]$sync["WPFRunDnsLeakTest"].ToolTip

                # Only an entry described by registry or service fields has a place for 'Uygulandi'
                $result.StatusMismatch = @(foreach ($record in $sync.KaanCrysisViews["KaanTweaks"].Records) {
                    $declarative = $null -ne $record.Info.PSObject.Properties['registry'] -or $null -ne $record.Info.PSObject.Properties['service']
                    if (($null -ne $record.StatusText) -ne $declarative) { $record.Name }
                })
                Update-KaanCrysisStatusBadges -TabName "KaanTweaks"
                $tweaksView = $sync.KaanCrysisViews["KaanTweaks"]
                $result.AppliedAfterRefresh = $tweaksView.AppliedCount
                $result.AppliedShown = @($tweaksView.Records | Where-Object { $_.State -eq "Applied" }).Count
                $result.StatusShownOnlyWhenKnown = @($tweaksView.Records | Where-Object {
                    $null -ne $_.StatusText -and ($_.StatusText.Visibility -eq [System.Windows.Visibility]::Visible) -ne ($_.State -eq "Applied" -or $_.State -eq "Partial")
                } | ForEach-Object { $_.Name })

                # Select-all picks every checkbox of the tab and nothing else (buttons and the switch cannot be selected)
                Invoke-WPFCrysisSelectAll -Kind "Configs"
                $result.SelectAllConfigs = @($script:PresetKeys)
                Invoke-WPFCrysisSelectAll -Kind "Tweaks"
                $result.SelectAllTweaks = @($script:PresetKeys)

                # Checking a box goes through the selection handler and the counter
                $sync["WPFTweaksAsrTier1"].IsChecked = $true
                $result.CountAfterCheck = $sync["WPFKaanTweaksSelectedCount"].Text
                $result.TweaksSelection = @($sync.selectedCrysisTweaks)

                # Search, folded: capital dotless-I spelling finds the Turkish "Sizinti" entry
                $sync["SearchBar"].Text = "SIZINTI"
                Invoke-KaanCrysisSearch -TabName "KaanConfig"
                $result.SearchVisible = @($sync.KaanCrysisViews["KaanConfig"].Records | Where-Object { $_.Element.Visibility -eq [System.Windows.Visibility]::Visible } | ForEach-Object { $_.Name })
                $result.EmptyAfterSearch = [string]$sync["WPFKaanConfigEmpty"].Visibility
                $sync["SearchBar"].Text = "no-such-entry-anywhere"
                Invoke-KaanCrysisSearch -TabName "KaanConfig"
                $result.EmptyAfterMiss = [string]$sync["WPFKaanConfigEmpty"].Visibility
                $sync["SearchBar"].Text = ""
                Invoke-KaanCrysisSearch -TabName "KaanConfig"
                $result.VisibleAfterClear = @($sync.KaanCrysisViews["KaanConfig"].Records | Where-Object { $_.Element.Visibility -eq [System.Windows.Visibility]::Visible }).Count

                # A tile routes its click through Invoke-WPFButton by name
                $tile = $sync["WPFRunDnsLeakTest"]
                $tile.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent, $tile)))
                $result.ClickedButton = $script:ClickedButton
                $result.ButtonsRegistered = $sync.Buttons -contains "WPFRunDnsLeakTest"

                $result.VpnGuardIsChecked = $sync["WPFKaanVpnGuardToggle"].IsChecked
                return $result
            }).AddArgument($script:repoRoot)
            $output = $shell.Invoke()
            if ($shell.Streams.Error.Count -gt 0) {
                throw ($shell.Streams.Error | ForEach-Object { $_.ToString() + " " + $_.ScriptStackTrace } | Out-String)
            }
            return @($output)[-1]
        } finally {
            $shell.Dispose()
            $runspace.Dispose()
        }
    }
}

Describe "Crysis tabs in inputXML.xaml" {
    It "parses into a WPF window with every Crysis style" {
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = "STA"
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        try {
            [void]$shell.AddScript({
                param($Text)
                Add-Type -AssemblyName PresentationFramework
                [xml]$xml = $Text
                $form = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))
                $form.GetType().Name
                foreach ($key in @("KaanPrimaryButtonStyle")) {
                    [bool]$form.TryFindResource($key)
                }
            }).AddArgument($script:xamlText)
            $output = @($shell.Invoke())
            $shell.Streams.Error | Should -BeNullOrEmpty
        } finally {
            $shell.Dispose()
            $runspace.Dispose()
        }

        $output[0] | Should -Be "Window"
        @($output | Select-Object -Skip 1) | Should -Not -Contain $false
    }

    It "names every control the Crysis code reaches for" {
        $required = @(
            "WPFTab7", "WPFTab8", "WPFTab7BT", "WPFTab8BT", "kaanconfigpanel", "kaantweakspanel",
            "WPFKaanConfigClear", "WPFKaanConfigApplySelected",
            "WPFKaanTweaksClear", "WPFKaanTweaksApplySelected",
            "WPFKaanScoreValue", "WPFKaanScoreCaption", "WPFKaanTelemetrySummary"
        )
        # The layout table in the renderer is the other source of names
        $layoutNames = @([regex]::Matches($script:rendererText, '\b(?:Panel|Count|Summary|Empty)\s*=\s*"([A-Za-z0-9]+)"') | ForEach-Object { $_.Groups[1].Value })
        $layoutNames.Count | Should -BeGreaterOrEqual 8

        $missing = @(($required + $layoutNames) | Sort-Object -Unique | Where-Object { $script:xamlNames -notcontains $_ })
        $missing | Should -BeNullOrEmpty
    }

    It "keeps the DryRun switch and banner in the window header, outside every tab" {
        $toggle = $script:xaml.SelectSingleNode('//*[@Name="WPFToggleDryRun"]')
        $banner = $script:xaml.SelectSingleNode('//*[@Name="WPFDryRunBanner"]')

        $toggle | Should -Not -BeNullOrEmpty
        $banner | Should -Not -BeNullOrEmpty
        $toggle.LocalName | Should -Be "ToggleButton"
        $toggle.SelectSingleNode('ancestor::*[local-name()="TabItem"]') | Should -BeNullOrEmpty
        $banner.SelectSingleNode('ancestor::*[local-name()="TabItem"]') | Should -BeNullOrEmpty
    }

    It "draws no Effect on anything repeated per entry" {
        # The card styles are gone; nothing the renderer builds per entry may add an Effect
        $script:rendererText | Should -Not -Match 'DropShadowEffect|BlurEffect'
        foreach ($key in "CrysisCardCheckBoxStyle", "CrysisActionTileStyle", "CrysisSwitchTileStyle", "CrysisSectionExpanderStyle") {
            $script:xaml.SelectSingleNode("//*[local-name()='Style'][@*[local-name()='Key']='$key']") | Should -BeNullOrEmpty -Because "$key belonged to the removed card layout"
        }
    }

    It "resolves every theme token the Crysis layout uses in both themes" {
        $themes = Get-KaanTestConfig -Name "themes"
        $keys = @(
            [regex]::Matches(($script:xaml.SelectNodes("//*[local-name()='Style'][starts-with(@*[local-name()='Key'],'Kaan')]") | ForEach-Object { $_.OuterXml }) -join "", 'DynamicResource (\w+)') |
                ForEach-Object { $_.Groups[1].Value }
            [regex]::Matches($script:rendererText, '(?:ForegroundKey|ColorKey|Color)\s*=?\s*"(\w+Color)"') | ForEach-Object { $_.Groups[1].Value }
            [regex]::Matches($script:rendererText, 'SetResourceReference\([^,]+,\s*"(\w+)"\)') | ForEach-Object { $_.Groups[1].Value }
        ) | Sort-Object -Unique
        $keys.Count | Should -BeGreaterThan 10

        $themeNames = @($themes.PSObject.Properties.Name | Where-Object { $_ -ne "shared" } | Sort-Object)
        $themeNames.Count | Should -BeGreaterOrEqual 2
        foreach ($theme in $themeNames) {
            $missing = @($keys | Where-Object { $null -eq $themes.$theme.$_ -and $null -eq $themes.shared.$_ })
            $missing | Should -BeNullOrEmpty -Because "the $theme theme has to define every token"
        }
    }

    It "offers only themes the theme switch can apply" {
        $themes = Get-KaanTestConfig -Name "themes"
        $uiScript = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1") -Raw -Encoding UTF8
        $themeNames = @($themes.PSObject.Properties.Name | Where-Object { $_ -ne "shared" } | Sort-Object)
        $themeNames | Should -Contain "Dark"
        $themeNames | Should -Contain "Light"

        $popupMenuItems = @($script:xaml.SelectNodes('//*[local-name()="Popup"][@Name="ThemePopup"]//*[local-name()="MenuItem"][@Name]') | ForEach-Object { $_.GetAttribute("Name") })
        $popupMenuItems | Should -Contain "AutoThemeMenuItem"
        foreach ($themeName in $themeNames) {
            $menuName = "${themeName}ThemeMenuItem"
            $popupMenuItems | Should -Contain $menuName -Because "every theme in themes.json must have a ThemePopup menu item"
            $uiScript | Should -Match ([regex]::Escape($menuName)) -Because "$menuName must be wired in Start-WinUtilUserInterface.ps1"
        }
        foreach ($menuItem in $popupMenuItems) {
            if ($menuItem -eq "AutoThemeMenuItem") { continue }
            $expectedTheme = $menuItem -replace 'ThemeMenuItem$', ''
            $themeNames | Should -Contain $expectedTheme -Because "$menuItem must correspond to a real theme in themes.json"
        }
    }
}

Describe "Crysis tabs drawn by the standard renderer" {
    BeforeAll {
        $script:build = Invoke-KaanStaBuild
    }

    It "does not draw metadata keys such as _meta" {
        (Get-KaanTestConfig -Name "crysistweaks").PSObject.Properties["_meta"] | Should -Not -BeNullOrEmpty -Because "the fixture must still carry the metadata block"
        $script:build.MetaControl | Should -BeFalse
        $script:build.TweaksRecords | Should -Be @((Get-KaanTestConfig -Name "crysistweaks").PSObject.Properties | Where-Object { -not $_.Name.StartsWith("_") }).Count
        $script:build.ConfigRecords | Should -Be @((Get-KaanTestConfig -Name "crysisconfig").PSObject.Properties | Where-Object { -not $_.Name.StartsWith("_") }).Count
    }

    It "gives entries without a link no help control" {
        $linked = @(foreach ($name in "crysistweaks", "crysisconfig") {
            (Get-KaanTestConfig -Name $name).PSObject.Properties | Where-Object { $_.Value.link -or $_.Value.Link } | ForEach-Object { $_.Name }
        })
        $script:build.LinkControls | Should -BeNullOrEmpty
        $linked | Should -BeNullOrEmpty -Because "no Crysis entry carries a link, so none may have a (?) control"
    }

    It "builds each entry as the control its Type calls for, named after its key" {
        foreach ($name in "crysistweaks", "crysisconfig") {
            foreach ($property in (Get-KaanTestConfig -Name $name).PSObject.Properties) {
                if ($property.Name.StartsWith("_")) { continue }
                $expectedType = switch ([string]$property.Value.Type) {
                    "Button" { "Button" }
                    "ToggleButton" { "ToggleButton" }
                    default { "CheckBox" }
                }
                $script:build.Types[$property.Name] | Should -Be "$expectedType|$($property.Name)"
            }
        }
    }

    It "draws the same columns and plain category labels as the Tweaks tab" {
        # One border per Panel value in the config (0 and 1), no expanders or cards
        $script:build.ConfigColumns | Should -Be 2
        $script:build.ConfigLabels | Should -Be @("Label")
        $script:build.ConfigSections | Should -Be 4
    }

    It "keeps the config's Order inside a category, checkboxes before buttons" {
        $script:build.OrderViolations | Should -BeNullOrEmpty
    }

    It "makes a button as wide as its caption, never narrower than the Config tab's buttons" {
        $script:build.NarrowButtons | Should -BeNullOrEmpty
    }

    It "tells what an entry is in its tooltip, and that a button runs at once" {
        $script:build.CheckBoxTip | Should -Match 'Ayar anahtari: WPFTweaksGameDVR'
        $script:build.CheckBoxTip | Should -Match 'S\u0131n\u0131f: '
        $script:build.CheckBoxTip | Should -Not -Match 'hemen'
        $script:build.ButtonTip | Should -Match 'Ayar anahtari: WPFRunDnsLeakTest'
        $script:build.ButtonTip | Should -Match 'hemen'
    }

    It "has a place for 'Uygulandi' only on entries described by registry or service fields" {
        $script:build.StatusMismatch | Should -BeNullOrEmpty
        $script:build.StatusShownOnlyWhenKnown | Should -BeNullOrEmpty
        $script:build.AppliedAfterRefresh | Should -Be $script:build.AppliedShown
    }

    It "selects every checkbox of a tab with select-all, except pick-one ExclusiveGroup members, and only checkboxes" {
        foreach ($case in @(
            @{ Config = "crysisconfig"; Keys = $script:build.SelectAllConfigs },
            @{ Config = "crysistweaks"; Keys = $script:build.SelectAllTweaks }
        )) {
            $checkboxes = @((Get-KaanTestConfig -Name $case.Config).PSObject.Properties | Where-Object {
                -not $_.Name.StartsWith("_") -and [string]$_.Value.Type -eq "Checkbox"
            })
            # A group with two or more checkboxes is a pick-one set that Get-KaanSelectionPlan refuses together
            $rivalGroups = @($checkboxes | Where-Object { $_.Value.ExclusiveGroup } | Group-Object { [string]$_.Value.ExclusiveGroup } | Where-Object Count -gt 1 | ForEach-Object Name)
            $expected = @($checkboxes | Where-Object { [string]$_.Value.ExclusiveGroup -notin $rivalGroups } | ForEach-Object { $_.Name })
            $expected.Count | Should -BeGreaterThan 0
            @($case.Keys | Sort-Object) | Should -Be @($expected | Sort-Object)
        }
    }

    It "keeps a preselected entry and counts a newly checked one" {
        $script:build.TweaksSelection | Should -Be @("WPFTweaksGameDVR", "WPFTweaksAsrTier1")
        $script:build.CountAfterCheck | Should -Match '^2 '
    }

    It "filters by folded search text and shows the empty state only when nothing matches" {
        $script:build.SearchVisible | Should -Contain "WPFRunDnsLeakTest"
        $script:build.SearchVisible.Count | Should -BeLessThan 5
        $script:build.EmptyAfterSearch | Should -Be "Collapsed"
        $script:build.EmptyAfterMiss | Should -Be "Visible"
        $script:build.VisibleAfterClear | Should -Be $script:build.ConfigRecords
    }

    It "routes a button click through Invoke-WPFButton by its key" {
        $script:build.ClickedButton | Should -Be "WPFRunDnsLeakTest"
        $script:build.ButtonsRegistered | Should -BeTrue
    }

    It "starts the VPN Guard switch from a read, not from a default label" {
        $script:build.VpnGuardIsChecked | Should -BeOfType [bool]
    }
}

Describe "Crysis read-only state helpers" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Get-WinUtilEntryToolTip.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanCrysisEntryState.ps1")
        . (Join-Path $script:repoRoot "functions\private\Initialize-WPFCrysisTab.ps1")
        . $script:rendererPath
    }

    It "folds Turkish letters and case the same on a Turkish system" {
        $previous = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo("tr-TR")
            ConvertTo-KaanSearchFold -Text "SIZINTI" | Should -Be "sizinti"
            ConvertTo-KaanSearchFold -Text ("S" + [char]0x0131 + "z" + [char]0x0131 + "nt" + [char]0x0131) | Should -Be "sizinti"
            ConvertTo-KaanSearchFold -Text ([string][char]0x0130 + "nternet " + [char]0x015E + "ifreli " + [char]0x00C7 + "ekirdek") | Should -Be "internet sifreli cekirdek"
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $previous
        }
    }

    It "reads a registry value without writing and compares it by type" {
        # Present on every Windows 10 and 11: CurrentMajorVersionNumber = 10 (DWORD)
        Test-KaanRegistryEntryState -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -Name "CurrentMajorVersionNumber" -Expected 10 | Should -BeTrue
        Test-KaanRegistryEntryState -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -Name "CurrentMajorVersionNumber" -Expected "10" | Should -BeTrue
        Test-KaanRegistryEntryState -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -Name "CurrentMajorVersionNumber" -Expected 7 | Should -BeFalse
        Test-KaanRegistryEntryState -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -Name "CurrentMajorVersionNumber" -Expected "<RemoveEntry>" | Should -BeFalse
    }

    It "treats a missing key as removed and never creates it" {
        $missingKey = "HKCU:\Software\KaanUtilTest-" + [guid]::NewGuid().ToString("N")
        Test-KaanRegistryEntryState -Path $missingKey -Name "Anything" -Expected "<RemoveEntry>" | Should -BeTrue
        Test-KaanRegistryEntryState -Path $missingKey -Name "Anything" -Expected 1 | Should -BeFalse
        Test-Path -LiteralPath $missingKey | Should -BeFalse
    }

    It "reports a declarative entry as applied, partial or unknown" {
        $applied = [pscustomobject]@{ registry = @([pscustomobject]@{ Path = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"; Name = "CurrentMajorVersionNumber"; Value = 10 }) }
        $partial = [pscustomobject]@{ registry = @(
            [pscustomobject]@{ Path = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"; Name = "CurrentMajorVersionNumber"; Value = 10 },
            [pscustomobject]@{ Path = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"; Name = "CurrentMajorVersionNumber"; Value = 3 }
        ) }
        $scripted = [pscustomobject]@{ Content = "x"; function = "Invoke-KaanCrysisTweak" }

        Get-KaanCrysisEntryState -Info $applied | Should -Be "Applied"
        Get-KaanCrysisEntryState -Info $partial | Should -Be "Partial"
        Get-KaanCrysisEntryState -Info $scripted | Should -BeNullOrEmpty
    }

    It "leaves an entry with a hand-written handler branch unknown, even with registry fields" {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
        $sync = @{}
        $null = $sync
        try {
            $handWritten = Get-KaanCrysisHandWrittenKey
            $handWritten.Count | Should -BeGreaterThan 5
            $handWritten.Contains("WPFTweaksLsaProtection") | Should -BeTrue
            $handWritten.Contains("WPFTweaksGameDVR") | Should -BeFalse

            $withRegistry = [pscustomobject]@{ registry = @([pscustomobject]@{ Path = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion"; Name = "CurrentMajorVersionNumber"; Value = 10 }) }
            Get-KaanCrysisEntryState -Info $withRegistry -Key "WPFTweaksLsaProtection" | Should -BeNullOrEmpty
            Get-KaanCrysisEntryState -Info $withRegistry -Key "WPFTweaksGameDVR" | Should -Be "Applied"
        } finally {
            Remove-Variable -Name sync -ErrorAction SilentlyContinue
        }
    }

    It "keeps every hand-written crysistweaks branch free of registry and service fields" {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
        $sync = @{}
        $null = $sync
        try {
            $handWritten = Get-KaanCrysisHandWrittenKey
        } finally {
            Remove-Variable -Name sync -ErrorAction SilentlyContinue
        }
        $tweaks = Get-KaanTestConfig -Name "crysistweaks"
        $mixed = @(foreach ($property in $tweaks.PSObject.Properties) {
            if (-not $handWritten.Contains($property.Name)) { continue }
            $hasRegistry = $null -ne $property.Value.PSObject.Properties['registry'] -and @($property.Value.registry | Where-Object { $null -ne $_ }).Count -gt 0
            $hasService = $null -ne $property.Value.PSObject.Properties['service'] -and @($property.Value.service | Where-Object { $null -ne $_ }).Count -gt 0
            if ($hasRegistry -or $hasService) { $property.Name }
        })
        $mixed | Should -BeNullOrEmpty -Because "an applied-state text read from those fields would judge work the handler does elsewhere"
    }

    It "maps Risk and Tags to labels without calling an irreversible entry reversible" {
        # Turkish letters by code point: this file is read as ANSI by Windows PowerShell 5.1
        $irreversible = [regex]::Unescape('Geri al\u0131namaz')
        $labels = @(Get-KaanCrysisEntryLabels -Info ([pscustomobject]@{ Risk = "irreversible"; Tags = @("Security", "Reversible", "Irreversible") }))
        $labels | Should -Be @($irreversible)

        $labels = @(Get-KaanCrysisEntryLabels -Info ([pscustomobject]@{ Risk = "caution"; Tags = @("Reboot", "Internet", "Reversible") }))
        $labels | Should -Be @("Dikkat", [regex]::Unescape('Yeniden ba\u015flatma'), [regex]::Unescape('\u0130nternet gerekli'), [regex]::Unescape('Geri al\u0131nabilir'))
    }

    It "names an entry's class and marks an exclusive group" {
        Get-KaanCrysisClassName -Chip "Hardening" | Should -Be ([regex]::Unescape('Sertle\u015ftirme'))
        Get-KaanCrysisClassName -Chip "something-new" | Should -Be "Ayar"
        @(Get-KaanCrysisEntryLabels -Info ([pscustomobject]@{ Risk = "safe"; ExclusiveGroup = "DNS" })) | Should -Be @([regex]::Unescape('G\u00fcvenli'), [regex]::Unescape('Tek se\u00e7im'))
    }
}

Describe "Other GUI helpers" {
    It "renders <b> markup in Show-CustomDialog and adds the message once" {
        $dialog = [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\private\Show-CustomDialog.ps1"), [Text.Encoding]::UTF8)
        $dialog | Should -Match '<b>\(\.\*\?\)</b>'
        $dialog | Should -Match 'Windows\.Documents\.Bold'
        # The old fallback added the whole message a second time whenever it had no link
        $dialog | Should -Not -Match 'If no matches, add the entire message'
    }

    It "writes live telemetry only to controls the window has" {
        $telemetry = [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\public\Update-KaanLiveTelemetry.ps1"), [Text.Encoding]::UTF8)
        $generated = @(foreach ($name in "crysisconfig", "crysistweaks") { (Get-KaanTestConfig -Name $name).PSObject.Properties.Name })
        $referenced = @(
            [regex]::Matches($telemetry, '\$sync\[\s*"([A-Za-z0-9_]+)"\s*\]|\$sync\.([A-Za-z0-9_]+)') |
                ForEach-Object { if ($_.Groups[1].Success) { $_.Groups[1].Value } else { $_.Groups[2].Value } }
        ) | Where-Object { $_ -like "WPF*" -or $_ -like "*Text" } | Sort-Object -Unique

        $referenced | Should -Contain "WPFKaanScoreValue"
        $missing = @($referenced | Where-Object { $script:xamlNames -notcontains $_ -and $generated -notcontains $_ })
        $missing | Should -BeNullOrEmpty
        $telemetry | Should -Not -Match '\.GetNewClosure\(\)'
        $telemetry | Should -Not -Match 'Update-KaanUiDispatch -Action'
    }

    It "skips metadata keys in the column layout as well" {
        $script:rendererText | Should -Match "StartsWith\('_', \[System\.StringComparison\]::Ordinal\)"
    }
}
