#===========================================================================
# Tests - XAML Control Wiring

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:configRoot = Join-Path $script:repoRoot "config"
    $script:functionRoot = Join-Path $script:repoRoot "functions"
    $script:scriptsRoot = Join-Path $script:repoRoot "scripts"
    $script:xamlPath = Join-Path $script:repoRoot "xaml\inputXML.xaml"
    $script:uiScriptPath = Join-Path $script:functionRoot "private\Start-WinUtilUserInterface.ps1"
    $script:buttonScriptPath = Join-Path $script:functionRoot "public\Invoke-WPFButton.ps1"
    # UTF-8 explicitly: the XAML has no BOM, and Windows PowerShell 5.1 would read its Turkish text as ANSI
    $script:xamlText = Get-Content -Path $script:xamlPath -Raw -Encoding UTF8
    $script:xaml = [xml]$script:xamlText
    $script:xamlNamespace = New-Object System.Xml.XmlNamespaceManager -ArgumentList $script:xaml.NameTable
    $script:xamlNamespace.AddNamespace("x", "http://schemas.microsoft.com/winfx/2006/xaml")

    function script:Get-WinUtilConfigObject {
        param([string]$Name)

        Get-Content -Path (Join-Path $script:configRoot "$Name.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    function script:Get-WinUtilSourceText {
        Get-ChildItem -Path @($script:functionRoot, $script:scriptsRoot) -Filter *.ps1 -Recurse |
            ForEach-Object { Get-Content -Path $_.FullName -Raw -Encoding UTF8 } |
            Out-String
    }

    function script:Get-WinUtilTopLevelFunctionNames {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        Get-ChildItem -Path $script:functionRoot -Filter *.ps1 -Recurse | ForEach-Object {
            $tokens = $null
            $syntaxErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$tokens, [ref]$syntaxErrors)
            if ($syntaxErrors.Count -ne 0) {
                throw ($syntaxErrors | Out-String)
            }

            $ast.EndBlock.Statements |
                Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] } |
                ForEach-Object { $_.Name }
        } | Sort-Object -Unique
    }

    function script:Get-WinUtilXamlNamedControls {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        $nodes = $script:xaml.SelectNodes("//*[@Name or @x:Name]", $script:xamlNamespace)
        foreach ($node in $nodes) {
            $controlName = $node.GetAttribute("Name")
            if ([string]::IsNullOrWhiteSpace($controlName)) {
                $controlName = $node.GetAttribute("Name", "http://schemas.microsoft.com/winfx/2006/xaml")
            }

            [pscustomobject]@{
                Name = $controlName
                Type = $node.LocalName
            }
        }
    }

    function script:Get-WinUtilXamlRuntimeNamedControls {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        $nodes = $script:xaml.SelectNodes("//*[@Name]")
        foreach ($node in $nodes) {
            [pscustomobject]@{
                Name = $node.GetAttribute("Name")
                Type = $node.LocalName
            }
        }
    }

    function script:Get-WinUtilGeneratedControlNames {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        $names = New-Object System.Collections.Generic.List[string]
        # The Crysis tabs are generated from their JSON by Invoke-WPFUIElements like the others
        foreach ($configName in @("appnavigation", "tweaks", "feature", "appx", "kaantweaks", "kaanconfig")) {
            $config = Get-WinUtilConfigObject -Name $configName
            foreach ($entry in $config.PSObject.Properties.Name) {
                $names.Add($entry)
            }
        }

        $applications = Get-WinUtilConfigObject -Name "applications"
        foreach ($entry in $applications.PSObject.Properties.Name) {
            $names.Add($entry)
            $names.Add(($entry -replace "-", "_"))
        }

        $names | Sort-Object -Unique
    }

    function script:Get-WinUtilButtonSwitchNames {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        $buttonSource = Get-Content -Path $script:buttonScriptPath -Raw -Encoding UTF8
        $fluentPath = Join-Path $script:functionRoot "private\Invoke-KaanFluentUiHelpers.ps1"
        $fluentSource = if (Test-Path -LiteralPath $fluentPath) { Get-Content -Path $fluentPath -Raw -Encoding UTF8 } else { '' }
        $names = New-Object System.Collections.Generic.List[string]
        foreach ($m in [regex]::Matches($buttonSource, '"(WPF[A-Za-z0-9_]+)"\s*\{')) { $names.Add($m.Groups[1].Value) }
        $staticBlock = [regex]::Match($buttonSource, '\$staticCrysisActionButtons\s*=\s*@\(([\s\S]*?)\)')
        if ($staticBlock.Success) {
            foreach ($m in [regex]::Matches($staticBlock.Groups[1].Value, '"(WPF[A-Za-z0-9_]+)"')) { $names.Add($m.Groups[1].Value) }
        }
        foreach ($m in [regex]::Matches($fluentSource, "'(WPF[A-Za-z0-9_]+)'\s*\{")) { $names.Add($m.Groups[1].Value) }
        $names | Sort-Object -Unique
    }

    function script:Test-WinUtilNameInSet {
        param(
            [Parameter(Mandatory)]
            [string]$Name,

            [Parameter(Mandatory)]
            [string[]]$Set
        )

        foreach ($item in $Set) {
            if ($item -ieq $Name) {
                return $true
            }
        }

        return $false
    }
}

Describe "Interface startup failures" {
    BeforeAll {
        function Measure-WinUtilStep { param($Scope, $Name, $ScriptBlock) $null = $Scope, $Name; & $ScriptBlock }
        function Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
        function Set-WinUtilToolTipDuration { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param() }
    }

    BeforeEach {
        . $script:uiScriptPath
        $script:sync = [Hashtable]::Synchronized(@{
            StepTimings = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
            preferences = @{ theme = "Auto" }
        })
        $script:inputXML = '<NotAWindow xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" />'

        Mock Measure-WinUtilStep { & $ScriptBlock }
        Mock Write-WinUtilLog { }
        Mock Write-Host { }
    }

    It "throws when the XAML cannot create the window" {
        { Start-WinUtilUserInterface } | Should -Throw "Failed to parse the XAML content*"

        Should -Invoke Write-WinUtilLog -Times 1 -Exactly -ParameterFilter {
            $Level -eq "ERROR" -and $Component -eq "UI"
        }
    }

    It "exits a direct file process but returns to an in-memory caller after an interface failure" {
        $mainScript = Get-Content -Path (Join-Path $script:scriptsRoot "main.ps1") -Raw

        $mainScript | Should -Match '\$uiFailed = \$true[\s\S]*if \(\$uiFailed\) \{\s*\$global:LASTEXITCODE = 1\s*if \(\$script:WinUtilIsFileProcess\) \{ exit 1 \}\s*return 1'
    }
}

Describe "XAML document" {
    It "loads inputXML.xaml as a WPF window XML document" {
        $script:xaml.DocumentElement.LocalName | Should -Be "Window"
    }

    It "uses WindowStyle=None and GlassFrameThickness=-1 to prevent WindowChrome ghost caption buttons" {
        $script:xaml.DocumentElement.GetAttribute("WindowStyle") | Should -Be "None"
        $script:xaml.DocumentElement.GetAttribute("AllowsTransparency") | Should -Be "False"
        $chrome = $script:xaml.SelectSingleNode('//*[local-name()="WindowChrome"]')
        $chrome | Should -Not -BeNullOrEmpty
        $chrome.GetAttribute("GlassFrameThickness") | Should -Be "-1"
        [int]$chrome.GetAttribute("CaptionHeight") | Should -BeGreaterThan 0
    }

    It "contains expected core controls" {
        $xamlNames = @(Get-WinUtilXamlRuntimeNamedControls | ForEach-Object { $_.Name })
        $requiredControls = @(
            "WPFMainGrid",
            "NavDockPanel",
            "GridBesideNavDockPanel",
            "WPFTabNav",
            "WPFTab1",
            "WPFTab2",
            "WPFTab3",
            "WPFTab4",
            "WPFTab5",
            "WPFTab6",
            "WPFTab7",
            "WPFTab8",
            "WPFTab9",
            "WPFTab1BT",
            "WPFTab2BT",
            "WPFTab3BT",
            "WPFTab7BT",
            "WPFTab8BT",
            "WPFTab9BT",
            "WPFDpiEngineCombo",
            "WPFDpiProfileCombo",
            "WPFDnsProviderCombo",
            "WPFAtlasModPowerTimer",
            "WPFAtlasLaunchManager",
            "WPFWin32PriorityCombo",
            "SearchBar",
            "SearchBarIcon",
            "SearchBarClearButton",
            "WPFSearchChips",
            "WPFSearchChipAll",
            "WPFSearchChipBrowsers",
            "WPFSearchChipCommunications",
            "WPFSearchChipDevelopment",
            "WPFSearchChipDocument",
            "WPFSearchChipGames",
            "WPFSearchChipMicrosoftTools",
            "WPFSearchChipMultimediaTools",
            "WPFSearchChipProTools",
            "WPFSearchChipSelfhostedTools",
            "WPFSearchChipUtilities",
            "appscategory",
            "appspanel",
            "tweakspanel",
            "featurespanel",
            "appxpanel",
            "WPFstandard",
            "WPFminimal",
            "WPFAdvanced",
            "WPFClearTweaksSelection",
            "WPFGetInstalledTweaks",
            "WPFAppxRemoval",
            "WPFTweaksbutton",
            "WPFUndoall",
            "WPFUpdatesdefault",
            "WPFUpdatessecurity",
            "WPFUpdatesdisable",
            "WPFDefaultAppxSelection",
            "WPFGetInstalledAppx",
            "WPFSelectAllAppx",
            "WPFClearAppxSelection",
            "WPFBackToTweaks",
            "WPFInstallSelectedAppx",
            "WPFRemoveSelectedAppx"
        )

        $missingControls = @($requiredControls | Where-Object { -not (Test-WinUtilNameInSet -Name $_ -Set $xamlNames) })
        if ($missingControls.Count -gt 0) {
            throw ($missingControls -join "`n")
        }
    }



    It "presents the three Updates profiles with accurate action labels" {
        $updatesTab = $script:xaml.SelectSingleNode('//*[local-name()="TabItem"][@Name="WPFTab4"]')
        $profileGrid = $updatesTab.SelectSingleNode('.//*[local-name()="UniformGrid"]')
        # KaanUtil's interface is Turkish; these are the labels the Updates tab shows
        $expectedButtons = @{
            WPFUpdatessecurity = "Önerilen Ayarları Uygula"
            WPFUpdatesdefault = "Varsayılanlara Sıfırla"
            WPFUpdatesdisable = "Güncellemeleri Tamamen Kapat"
        }

        $profileGrid.GetAttribute("Columns") | Should -Be "3"
        foreach ($buttonName in $expectedButtons.Keys) {
            $button = $updatesTab.SelectSingleNode(".//*[local-name()='Button'][@Name='$buttonName']")
            $button.GetAttribute("Content") | Should -Be $expectedButtons[$buttonName]
        }
        $updatesTab.SelectSingleNode('.//*[@Name="updatespanel"]') | Should -BeNullOrEmpty
    }

    It "contains Win11 Creator controls used by the ISO workflow" {
        $xamlNames = @(Get-WinUtilXamlRuntimeNamedControls | ForEach-Object { $_.Name })
        $requiredControls = @(
            "Win11ISOPanel",
            "WPFWin11ISOSelectSection",
            "WPFWin11ISOPath",
            "WPFWin11ISOBrowseButton",
            "WPFWin11ISOFileInfo",
            "WPFWin11ISODownloadLink",
            "WPFWin11ISOMountSection",
            "WPFWin11ISOMountButton",
            "WPFWin11ISOInjectDrivers",
            "WPFWin11ISOVerifyResultPanel",
            "WPFWin11ISOMountDriveLetter",
            "WPFWin11ISOArchLabel",
            "WPFWin11ISOEditionComboBox",
            "WPFWin11ISOModifySection",
            "WPFWin11ISOModifyButton",
            "WPFWin11ISOOutputSection",
            "WPFWin11ISOCleanResetButton",
            "WPFWin11ISOChooseISOButton",
            "WPFWin11ISOChooseUSBButton",
            "WPFWin11ISOOptionUSB",
            "WPFWin11ISOUSBDriveComboBox",
            "WPFWin11ISORefreshUSBButton",
            "WPFWin11ISOWriteUSBButton",
            "WPFWin11ISOStatusLog"
        )

        $missingControls = @($requiredControls | Where-Object { -not (Test-WinUtilNameInSet -Name $_ -Set $xamlNames) })
        if ($missingControls.Count -gt 0) {
            throw ($missingControls -join "`n")
        }
    }

    It "defines core tabs in the expected order" {
        $tabItems = @($script:xaml.SelectNodes('//*[local-name()="TabControl"][@Name="WPFTabNav"]/*[local-name()="TabItem"]'))
        $actualTabs = @($tabItems | ForEach-Object { "$($_.GetAttribute("Name")):$($_.GetAttribute("Header"))" })
        $expectedTabs = @(
            "WPFTab1:Install",
            "WPFTab2:Tweaks",
            "WPFTab3:Config",
            "WPFTab4:Updates",
            "WPFTab5:Win11ISO",
            "WPFTab6:AppX",
            "WPFTab7:KaanConfig",
            "WPFTab8:KaanTweaks",
            "WPFTab9:Settings"
        )

        if (@($actualTabs).Count -ne $expectedTabs.Count) {
            throw "Expected $($expectedTabs.Count) tabs but found $(@($actualTabs).Count): $($actualTabs -join ', ')"
        }

        for ($index = 0; $index -lt $expectedTabs.Count; $index++) {
            if ($actualTabs[$index] -ne $expectedTabs[$index]) {
                throw "Tab order mismatch at index ${index}: expected $($expectedTabs[$index]), found $($actualTabs[$index])"
            }
        }
    }



    It "stacks the navigation pane from the top and centers title bar controls vertically" {
        $navPanel = $script:xaml.SelectSingleNode('//*[local-name()="StackPanel"][@Name="NavDockPanel"]')
        $minimizeButton = $script:xaml.SelectSingleNode('//*[local-name()="Button"][@Name="WPFMinimizeButton"]')
        $actionPanel = $minimizeButton.ParentNode
        $topBarButtonNames = @(
            "ThemeButton",
            "FontScalingButton",
            "SettingsButton",
            "WPFMinimizeButton",
            "WPFMaximizeButton",
            "WPFCloseButton"
        )

        # The tabs live in a vertical navigation pane on the left; the title bar keeps the actions
        $navPanel.GetAttribute("Orientation") | Should -Be "Vertical"
        $navPanel.GetAttribute("VerticalAlignment") | Should -Be "Top"
        $navPanel.SelectSingleNode('ancestor::*[@Name="GridBesideNavDockPanel"]') | Should -BeNullOrEmpty
        $actionPanel.SelectSingleNode('ancestor::*[@Name="GridBesideNavDockPanel"]') | Should -Not -BeNullOrEmpty
        $actionPanel.GetAttribute("VerticalAlignment") | Should -Be "Center"

        foreach ($buttonName in $topBarButtonNames) {
            $button = $script:xaml.SelectSingleNode("//*[local-name()='Button'][@Name='$buttonName']")
            $button.GetAttribute("VerticalAlignment") | Should -Be "Center"
        }
    }





    It "names each navigation item's Alt shortcut in its tooltip and routes that letter to it" {
        $uiScript = Get-Content -Path $script:uiScriptPath -Raw
        $navButtons = @($script:xaml.SelectNodes('//*[local-name()="StackPanel"][@Name="NavDockPanel"]/*[local-name()="ToggleButton"]'))
        $navButtons.Count | Should -Be 6

        foreach ($navButton in $navButtons) {
            $name = $navButton.GetAttribute("Name")
            $navButton.GetAttribute("Tag") | Should -Not -BeNullOrEmpty -Because "$name shows its glyph from Tag"
            $navButton.GetAttribute("AutomationProperties.Name") | Should -Not -BeNullOrEmpty -Because "$name has to be announced on the icon rail"
            $tooltip = $navButton.GetAttribute("ToolTip")
            $shortcut = [regex]::Match($tooltip, '\(Alt\+([A-Z])\)$')
            $shortcut.Success | Should -BeTrue -Because "$name's tooltip names its shortcut: $tooltip"

            # The letter the tooltip promises is the one the key handler routes to this tab
            $letter = $shortcut.Groups[1].Value
            $route = '(?m)^\s*(?:"' + $letter + '"|\{\s*\$_\s+-in\s+[^}]*"' + $letter + '"[^}]*\})\s*\{\s*(?:if\s*\([^)]*\.IsEnabled\)\s*\{\s*)?Invoke-(?:WPFButton|WPFTab)\s+"' + $name + '"'
            $uiScript | Should -Match $route -Because "Alt+$letter has to open $name"
        }
    }

    It "scopes toggle button styles without leaking into combo boxes" {
        $resources = $script:xaml.SelectSingleNode('//*[local-name()="Window.Resources"]')
        $implicitToggleStyles = @($resources.SelectNodes('./*[local-name()="Style"][@TargetType="ToggleButton" or @TargetType="{x:Type ToggleButton}"][not(@x:Key)]', $script:xamlNamespace))
        $tabStyle = $resources.SelectSingleNode('./*[local-name()="Style"][@x:Key="TabToggleButton"]', $script:xamlNamespace)
        $comboToggleStyle = $resources.SelectSingleNode('./*[local-name()="Style"][@x:Key="ComboBoxToggleButtonStyle"]', $script:xamlNamespace)
        $comboStyle = $resources.SelectSingleNode('./*[local-name()="Style"][@TargetType="ComboBox"]')
        $comboToggle = $comboStyle.SelectSingleNode('.//*[local-name()="ToggleButton"][@Name="ToggleButton"]')
        $comboItemStyle = $resources.SelectSingleNode('./*[local-name()="Style"][@TargetType="ComboBoxItem"]')
        $navButtons = @($script:xaml.SelectNodes('//*[local-name()="StackPanel"][@Name="NavDockPanel"]/*[local-name()="ToggleButton"]'))

        $implicitToggleStyles | Should -BeNullOrEmpty
        $tabStyle | Should -Not -BeNullOrEmpty
        $comboToggleStyle | Should -Not -BeNullOrEmpty
        $comboToggle.GetAttribute("Style") | Should -Be "{StaticResource ComboBoxToggleButtonStyle}"
        $comboItemStyle | Should -Not -BeNullOrEmpty
        # 6 primary Fluent sidebar tabs (Tools groups Config/AppX/Updates/ISO via sub-nav)
        $navButtons.Count | Should -Be 6
        foreach ($navButton in $navButtons) {
            $navButton.GetAttribute("Style") | Should -Be "{StaticResource TabToggleButton}"
        }
    }

    It "uses state-aware maximize and restore icons" {
        $themes = Get-WinUtilConfigObject -Name "themes"
        $minimizeButton = $script:xaml.SelectSingleNode('//*[local-name()="Button"][@Name="WPFMinimizeButton"]')
        $maximizeButton = $script:xaml.SelectSingleNode('//*[local-name()="Button"][@Name="WPFMaximizeButton"]')
        $closeButton = $script:xaml.SelectSingleNode('//*[local-name()="Button"][@Name="WPFCloseButton"]')
        $maximizeStyle = $maximizeButton.SelectSingleNode('./*[local-name()="Button.Style"]/*[local-name()="Style"]')
        $maximizeIcon = $maximizeStyle.SelectSingleNode('./*[local-name()="Setter"][@Property="Content"]')
        $maximizedTrigger = $maximizeStyle.SelectSingleNode('./*[local-name()="Style.Triggers"]/*[local-name()="DataTrigger"][@Value="Maximized"]')
        $restoreIcon = $maximizedTrigger.SelectSingleNode('./*[local-name()="Setter"][@Property="Content"]')

        foreach ($button in @($minimizeButton, $maximizeButton, $closeButton)) {
            $button.GetAttribute("FontFamily") | Should -Be "{DynamicResource IconFontFamily}"
            $button.GetAttribute("FontSize") | Should -Be "{DynamicResource CloseIconFontSize}"
            $button.GetAttribute("Margin") | Should -BeIn @("0", "0,0,0,0")
        }

        $minimizeButton.GetAttribute("Content") | Should -Be ([string][char]0xE921)
        $maximizeIcon.GetAttribute("Value") | Should -Be ([string][char]0xE922)
        $restoreIcon.GetAttribute("Value") | Should -Be ([string][char]0xE923)
        $closeButton.GetAttribute("Content") | Should -Be ([string][char]0xE8BB)
        $maximizeStyle.GetAttribute("BasedOn") | Should -Be "{StaticResource HoverButtonStyle}"
        [int]$themes.shared.CloseIconFontSize | Should -BeLessThan ([int]$themes.shared.SettingsIconFontSize)
    }
}

Describe "XAML and sync wiring" {
    It "wires generated config panels to existing target grids" {
        $xamlNames = @(Get-WinUtilXamlRuntimeNamedControls | ForEach-Object { $_.Name })
        $uiLines = Get-Content -Path $script:uiScriptPath
        $invalidTargets = New-Object System.Collections.Generic.List[string]

        foreach ($line in $uiLines) {
            if ($line.TrimStart().StartsWith("#")) {
                continue
            }

            $match = [regex]::Match(
                $line,
                'Invoke-WPFUIElements\s+-configVariable\s+\$sync\.configs\.([A-Za-z0-9_]+)\s+-targetGridName\s+"([^"]+)"'
            )
            if (-not $match.Success) {
                continue
            }

            $configName = $match.Groups[1].Value
            $targetGridName = $match.Groups[2].Value
            if (-not (Test-Path -Path (Join-Path $script:configRoot "$configName.json"))) {
                $invalidTargets.Add("$configName references missing config file")
            }

            if (-not (Test-WinUtilNameInSet -Name $targetGridName -Set $xamlNames)) {
                $invalidTargets.Add("$configName target grid '$targetGridName' was not found in XAML")
            }
        }

        if ($invalidTargets.Count -gt 0) {
            throw ($invalidTargets -join "`n")
        }
    }

    It "references only XAML, generated, or intentionally dynamic sync members" {
        $sourceText = Get-WinUtilSourceText
        $xamlNames = @(Get-WinUtilXamlRuntimeNamedControls | ForEach-Object { $_.Name })
        $generatedNames = @(Get-WinUtilGeneratedControlNames)
        $dynamicStateNames = @(
            "Form",
            "configs",
            "preferences",
            "runspace",
            "Buttons",
            "PSScriptRoot",
            "version",
            "IsLocalCompile",
            "winutildir",
            "logPath",
            "transcriptPath",
            "ActiveJob",
            "ActiveJobToken",
            "LastJobResult",
            # Intrinsic to the synchronized hashtable rather than WinUtil state; the job layer
            # locks on it to claim and release the active job slot
            "SyncRoot",
            "UIRunspace",
            "UIDispatchDelegate",
            "StepTimings",
            "LoggedErrors",
            "StartedAt",
            "SessionState",
            "TabWarmupQueue",
            "BackgroundQueues",
            "ConsoleProgressState",
            "LastInputAt",
            "ActiveShells",
            "RunspacePoolLock",
            "AssetRenderLock",
            "ShuttingDown",
            "ForceClose",
            "FinishInConsole",
            "PendingCloseWork",
            "StopWatchdogTimer",
            "IconFetchRunning",
            # Cache of the keys Invoke-KaanCrysisTweak handles by hand, read once from its switch
            "KaanCrysisHandWrittenKeys",
            "selected",
            "selectedAppx",
            "selectedApps",
            "selectedTweaks",
            "selectedToggles",
            "selectedFeatures",
            "currentTab",
            "selectedAppsStackPanel",
            "selectedAppsstackPanel",
            "selectedAppsPopup",
            "appPopup",
            "appPopupSelectedApp",
            "ItemsControl",
            "ImportInProgress",
            "ScriptsInstallPrograms",
            "keys",
            "ContainsKey",
            "GetEnumerator",
            "Remove",
            "logorender",
            "checkmarkrender",
            "warningrender",
            "InitializedTabs",
            # Tab build states (Building/Ready), the activations a click left to a running build,
            # and how many interface exceptions the dispatcher shield has absorbed
            "TabBuildState",
            "TabActivationPending",
            "UIUnhandledErrors",
            "AppCategoryChips",
            "SelectedAppCategories",
            "AppCategoryAutoExpanded",
            "WPFBundlesDropdownToggle",
            "WPFBundlesDropdownPopup",
            "RenderedAssetCache",
            "ToggleStatusCache",
            "ToggleStatusPrefetch",
            "ToggleStatusPrefetchStarted",
            "ToggleStatusPrefetchWaits",
            "InstallAppRenderQueue",
            "InstallAppEntriesRendered",
            "PreloadedAppIcons",
            "FontScaleFactor",
            "Win11ISOImageInfo",
            "Win11ISODriveLetter",
            "Win11ISOWimPath",
            "Win11ISOImagePath",
            "Win11ISOWorkDir",
            "Win11ISOContentsDir",
            "Win11ISOExistingWorkRetryPending",
            "Win11ISOUSBDisks",
            # KaanUtil session state, set by scripts\start.ps1, main.ps1 or the compiled prelude
            "DryRun",
            "Offline",
            "OfflineSource",
            # When an offline-found-by-probe session last looked again (Test-WinUtilOfflineBlocked)
            "OfflineProbeAt",
            "StartTab",
            "Unattended",
            "KaanRoot",
            "KaanRunMode",
            "KaanEmbeddedScripts",
            "KaanOfflineManifest",
            "KaanRegistryOwners",
            "Language",
            "Locale",
            "selectedCrysisTweaks",
            "selectedCrysisConfigs",
            # Per-tab state of the Crysis tabs (search index, sections, search timer)
            "KaanCrysisViews",
            # Written by the live telemetry measurement
            "KaanLastSnapshot",
            "KaanTelemetryBusy",
            # Driver panel: one background refresh at a time, and when it last ran
            "KaanDriverStatusBusy",
            "KaanDriverStatusAt",
            # Filled by the compiled runspace cleanup callback (Invoke-WPFRunspace)
            "RunspaceErrors",
            # Optional override a user may set; Get-KaanRepoHubPath only reads it
            "KaanRepoHub",
            # Shared CIM memoization cache (Feature 9)
            "KaanCimCache",
            # Cached hardware/OS compatibility profile (Get-KaanSystemProfile)
            "KaanSystemProfileCache",
            # Async profile warmup & deferred hardware-compatibility entries (Invoke-WPFUIElements)
            "DeferredCompatEntries",
            "KaanSystemProfileWarmupStarted",
            # Active atomic revert transaction state (Save-KaanTweakBackup)
            "KaanActiveRevertTx",
            # Interactive user SID cache for Split-UAC HKCU redirection (Resolve-KaanRegistryTarget)
            "KaanInteractiveUserSid",
            # Background timer resolution state
            "KaanTimerState",
            # Structured tweak execution summary (Invoke-WPFtweaksbutton)
            "LastTweakRunReport"
        )
        $allowedNames = @($xamlNames + $generatedNames + $dynamicStateNames) | Sort-Object -Unique
        $bracketReferences = @(
            [regex]::Matches($sourceText, '\$sync\[\s*["'']([A-Za-z_][A-Za-z0-9_]*)["'']\s*\]') |
                ForEach-Object { $_.Groups[1].Value }
        )
        $dotReferences = @(
            [regex]::Matches($sourceText, '\$sync\.([A-Za-z_][A-Za-z0-9_]*)') |
                ForEach-Object { $_.Groups[1].Value }
        )
        $literalReferences = @($bracketReferences + $dotReferences) | Sort-Object -Unique

        $invalidReferences = @(
            $literalReferences | Where-Object { -not (Test-WinUtilNameInSet -Name $_ -Set $allowedNames) }
        )
        if ($invalidReferences.Count -gt 0) {
            throw ($invalidReferences -join "`n")
        }
    }
}

Describe "WPF handler wiring" {
    It "calls only defined Invoke-WPF functions" {
        $sourceText = Get-WinUtilSourceText
        $functionNames = @(Get-WinUtilTopLevelFunctionNames)
        $featureFunctions = @(
            (Get-WinUtilConfigObject -Name "feature").PSObject.Properties |
                Where-Object { $_.Value.function -and $_.Value.function -like "Invoke-WPF*" } |
                ForEach-Object { $_.Value.function }
        )
        $invokedFunctions = @(
            [regex]::Matches($sourceText, '\b(Invoke-WPF[A-Za-z0-9]+)\b') |
                ForEach-Object { $_.Groups[1].Value }
            $featureFunctions
        ) | Sort-Object -Unique

        $missingFunctions = @(
            $invokedFunctions | Where-Object { -not (Test-WinUtilNameInSet -Name $_ -Set $functionNames) }
        )
        if ($missingFunctions.Count -gt 0) {
            throw ($missingFunctions -join "`n")
        }
    }

    It "routes static WPF buttons through Invoke-WPFButton or explicit handlers" {
        $runtimeControls = @(Get-WinUtilXamlRuntimeNamedControls)
        $buttonControls = @(
            $runtimeControls |
                Where-Object { $_.Name -like "WPF*" -and $_.Type -in @("Button", "ToggleButton") }
        )
        $buttonSwitchNames = @(Get-WinUtilButtonSwitchNames)
        $featureNames = @((Get-WinUtilConfigObject -Name "feature").PSObject.Properties.Name)
        $uiScript = Get-Content -Path $script:uiScriptPath -Raw
        $unhandledButtons = New-Object System.Collections.Generic.List[string]

        foreach ($button in $buttonControls) {
            $hasSwitchHandler = (Test-WinUtilNameInSet -Name $button.Name -Set $buttonSwitchNames) -or ($button.Name -like "WPFTab?BT") -or ($button.Name -cmatch '^WPFToolsNav(Features|Appx|Updates|Iso)')
            $hasFeatureHandler = Test-WinUtilNameInSet -Name $button.Name -Set $featureNames
            $escapedName = [regex]::Escape($button.Name)
            $explicitHandlerPattern = '\$sync\s*(?:\[\s*["'']' + $escapedName + '["'']\s*\]|\.' + $escapedName + ')\.Add_(Click|Checked)'
            $hasExplicitHandler = $uiScript -imatch $explicitHandlerPattern

            # The category chips share one handler, wired from the list that names them
            $hasChipHandler = $uiScript -imatch ('@\{\s*Name\s*=\s*"' + $escapedName + '"')

            if (-not ($hasSwitchHandler -or $hasFeatureHandler -or $hasExplicitHandler -or $hasChipHandler)) {
                $unhandledButtons.Add($button.Name)
            }
        }

        if ($unhandledButtons.Count -gt 0) {
            throw ($unhandledButtons -join "`n")
        }
    }

    It "invokes existing WPF button names" {
        $sourceText = Get-WinUtilSourceText
        $xamlNames = @(Get-WinUtilXamlRuntimeNamedControls | ForEach-Object { $_.Name })
        $generatedNames = @(Get-WinUtilGeneratedControlNames)
        $validButtonNames = @($xamlNames + $generatedNames) | Sort-Object -Unique
        $buttonNames = @(
            [regex]::Matches($sourceText, 'Invoke-WPFButton\s+["'']([^"'']+)["'']') |
                ForEach-Object { $_.Groups[1].Value }
        ) | Sort-Object -Unique

        $missingButtons = @(
            $buttonNames | Where-Object { -not (Test-WinUtilNameInSet -Name $_ -Set $validButtonNames) }
        )
        if ($missingButtons.Count -gt 0) {
            throw ($missingButtons -join "`n")
        }
    }
}

Describe "Advanced tab layout" {
    BeforeAll {
        function script:Get-CrysisXamlNode {
            param([string]$Name)
            $script:xaml.SelectSingleNode("//*[@Name='$Name']", $script:xamlNamespace)
        }
    }

    It "removes the legacy PowerShell profile button and exposes CrysisDayi + AtlasOS controls in WPFTab8" {
        Get-CrysisXamlNode -Name "WPFKaanTweaksInstallProfile" | Should -BeNullOrEmpty
        Get-CrysisXamlNode -Name "WPFCrysisTweaksSearch" | Should -BeNullOrEmpty
        $tab8 = Get-CrysisXamlNode -Name "WPFTab8"
        $tab8.SelectSingleNode(".//*[@Name='WPFWin32PriorityCombo']") | Should -Not -BeNullOrEmpty
        $tab8.SelectSingleNode(".//*[@Name='WPFAtlasModPowerTimer']") | Should -Not -BeNullOrEmpty
        $tab8.SelectSingleNode(".//*[@Name='WPFAtlasLaunchManager']") | Should -Not -BeNullOrEmpty
    }

    It "removes the legacy Security HUD/score panel and relocates driver status into WPFTab3 without stale measuring text" {
        Get-CrysisXamlNode -Name "WPFSecurityHudPanel" | Should -BeNullOrEmpty
        Get-CrysisXamlNode -Name "WPFSecurityHudSummary" | Should -BeNullOrEmpty
        Get-CrysisXamlNode -Name "WPFKaanScoreValue" | Should -BeNullOrEmpty
        $tab3 = Get-CrysisXamlNode -Name "WPFTab3"
        $driver = $tab3.SelectSingleNode(".//*[@Name='WPFDriverStatusPanel']")
        $driver | Should -Not -BeNullOrEmpty
        $netText = Get-CrysisXamlNode -Name "WPFDriverNetText"
        $netText.GetAttribute("Text") | Should -Not -Be "Ağ ölçülüyor..."
    }

    It "<Tab>: every direct child of the root grid sits in a row that exists" -TestCases @(
        @{ Tab = "WPFTab7" }
        @{ Tab = "WPFTab8" }
    ) {
        $root = (Get-CrysisXamlNode -Name $Tab).SelectSingleNode("*[local-name()='Grid']")
        $rowCount = @($root.SelectNodes("*[local-name()='Grid.RowDefinitions']/*")).Count
        $rowCount | Should -BeGreaterThan 0

        foreach ($child in $root.SelectNodes("*[not(contains(local-name(), '.'))]")) {
            if ($child.HasAttribute("Grid.Row")) {
                [int]$child.GetAttribute("Grid.Row") | Should -BeLessThan $rowCount -Because "$($child.LocalName) $($child.GetAttribute('Name'))"
            }
        }
    }

    It "<Tab>: keeps a compact action bar with selected counter and right-aligned actions" -TestCases @(
        @{ Tab = "WPFTab7"; Count = "WPFKaanConfigSelectedCount"; Apply = "WPFKaanConfigApplySelected" }
        @{ Tab = "WPFTab8"; Count = "WPFKaanTweaksSelectedCount"; Apply = "WPFKaanTweaksApplySelected" }
    ) {
        $selectedCount = Get-CrysisXamlNode -Name $Count
        $bar = $selectedCount.ParentNode
        $bar.LocalName | Should -Be "DockPanel"
        $actions = $bar.SelectSingleNode("*[@Name='$Apply']")
        $actions | Should -BeNullOrEmpty
        $bar.SelectSingleNode(".//*[@Name='$Apply']") | Should -Not -BeNullOrEmpty
        $selectedCount.GetAttribute("Text") | Should -Not -Match '^\s'
    }
}
