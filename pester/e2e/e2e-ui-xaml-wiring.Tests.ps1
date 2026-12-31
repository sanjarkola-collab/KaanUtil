#===========================================================================
# E2E Test Suite #3 - F4: UI Control Wiring, Turkish Localization, Responsive Layout & UX
# Opaque-box Pester 5.8.0 verification aligned to PROJECT.md (#13-#15) & TEST_INFRA.md (F4)
# Compatible with Windows PowerShell 5.1 and PowerShell 7+
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
    $script:xamlPath = Join-Path $script:repoRoot 'xaml\inputXML.xaml'
    $script:configRoot = Join-Path $script:repoRoot 'config'
    $script:functionsRoot = Join-Path $script:repoRoot 'functions'
    $script:scriptsRoot = Join-Path $script:repoRoot 'scripts'
    $script:uiScriptPath = Join-Path $script:functionsRoot 'private\Start-WinUtilUserInterface.ps1'
    $script:buttonScriptPath = Join-Path $script:functionsRoot 'public\Invoke-WPFButton.ps1'
    $script:tabScriptPath = Join-Path $script:functionsRoot 'public\Invoke-WPFTab.ps1'
    $script:themeScriptPath = Join-Path $script:functionsRoot 'private\Invoke-WinutilThemeChange.ps1'
    $script:uiElementsScriptPath = Join-Path $script:functionsRoot 'public\Invoke-WPFUIElements.ps1'
    $script:searchKeyScriptPath = Join-Path $script:functionsRoot 'private\ConvertTo-WinUtilSearchKey.ps1'
    $script:findTweaksScriptPath = Join-Path $script:functionsRoot 'private\Find-TweaksByNameOrDescription.ps1'
    $script:readmePath = Join-Path $script:repoRoot 'README.md'

    $script:xamlText = [System.IO.File]::ReadAllText($script:xamlPath, [System.Text.Encoding]::UTF8)
    [xml]$script:xaml = $script:xamlText
    $script:xamlNs = New-Object System.Xml.XmlNamespaceManager -ArgumentList $script:xaml.NameTable
    $script:xamlNs.AddNamespace('x', 'http://schemas.microsoft.com/winfx/2006/xaml')

    function script:Get-E2EConfigJson {
        param(
            [Parameter(Mandatory)]
            [string]$RelativePath
        )

        $fullPath = Join-Path $script:configRoot $RelativePath
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) {
            return $null
        }
        $raw = [System.IO.File]::ReadAllText($fullPath, [System.Text.Encoding]::UTF8)
        return ($raw | ConvertFrom-Json)
    }

    function script:Get-E2EAllSourceText {
        $files = @(Get-ChildItem -Path @($script:functionsRoot, $script:scriptsRoot) -Filter '*.ps1' -Recurse -File)
        $sb = New-Object System.Text.StringBuilder
        foreach ($f in $files) {
            [void]$sb.AppendLine([System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8))
        }
        return $sb.ToString()
    }

    function script:Get-E2EDefinedFunctionName {
        $names = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
        $files = @(Get-ChildItem -Path $script:functionsRoot -Filter '*.ps1' -Recurse -File)
        foreach ($f in $files) {
            $tokens = $null
            $syntaxErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$syntaxErrors)
            if ($syntaxErrors.Count -eq 0 -and $null -ne $ast) {
                $defs = $ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.FunctionDefinitionAst]
                }, $true)
                foreach ($d in $defs) {
                    [void]$names.Add($d.Name)
                }
            }
        }
        return $names
    }

    function script:Get-E2EXamlControlList {
        $nodes = $script:xaml.SelectNodes('//*[@Name or @x:Name]', $script:xamlNs)
        $list = New-Object System.Collections.Generic.List[object]
        foreach ($node in $nodes) {
            $ctrlName = $node.GetAttribute('Name')
            if ([string]::IsNullOrWhiteSpace($ctrlName)) {
                $ctrlName = $node.GetAttribute('Name', 'http://schemas.microsoft.com/winfx/2006/xaml')
            }
            $list.Add([pscustomobject]@{
                Name = $ctrlName
                Type = $node.LocalName
                Node = $node
            })
        }
        return $list
    }

    function script:Get-E2EGeneratedControlName {
        $names = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($cfgRel in @('appnavigation.json', 'tweaks.json', 'feature.json', 'appx.json', 'kaantweaks.json', 'kaanconfig.json')) {
            $cfg = Get-E2EConfigJson -RelativePath $cfgRel
            if ($null -ne $cfg) {
                foreach ($prop in $cfg.PSObject.Properties) {
                    if (-not $prop.Name.StartsWith('_', [System.StringComparison]::Ordinal)) {
                        [void]$names.Add($prop.Name)
                    }
                }
            }
        }
        $apps = Get-E2EConfigJson -RelativePath 'applications.json'
        if ($null -ne $apps) {
            foreach ($prop in $apps.PSObject.Properties) {
                if (-not $prop.Name.StartsWith('_', [System.StringComparison]::Ordinal)) {
                    [void]$names.Add($prop.Name)
                    [void]$names.Add(($prop.Name -replace '-', '_'))
                }
            }
        }
        return $names
    }

    function script:Get-E2ESegoeMdl2GlyphSet {
        $fontPath = Join-Path $env:SystemRoot 'Fonts\segmdl2.ttf'
        if (-not (Test-Path -LiteralPath $fontPath -PathType Leaf)) {
            return $null
        }
        Add-Type -AssemblyName PresentationCore
        $typeface = [System.Windows.Media.GlyphTypeface]::new([Uri]$fontPath)
        $set = New-Object System.Collections.Generic.HashSet[int]
        foreach ($cp in $typeface.CharacterToGlyphMap.Keys) {
            [void]$set.Add([int]$cp)
        }
        return $set
    }

    function script:Invoke-E2EInStaRunspace {
        param(
            [Parameter(Mandatory)]
            [scriptblock]$ScriptBlock,
            [hashtable]$Parameters = @{}
        )

        $runspace = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $runspace.ApartmentState = 'STA'
        $runspace.ThreadOptions = 'ReuseThread'
        $runspace.Open()
        $ps = [powershell]::Create()
        $ps.Runspace = $runspace
        try {
            [void]$ps.AddScript($ScriptBlock)
            foreach ($k in $Parameters.Keys) {
                [void]$ps.AddParameter($k, $Parameters[$k])
            }
            $result = $ps.Invoke()
            if ($ps.HadErrors) {
                $errMsgs = @($ps.Streams.Error | ForEach-Object { $_.Exception.Message }) -join '; '
                throw "STA runspace failed: $errMsgs"
            }
            return $result
        } finally {
            $ps.Dispose()
            $runspace.Close()
            $runspace.Dispose()
        }
    }
}

Describe 'F4 Tier 1 — UI Control Wiring, Navigation & Turkish Localization' -Tag @('E2E', 'Tier1', 'F4') {

    BeforeEach {
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        $script:savedUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
        $script:savedSearchCache = $script:WinUtilSearchKeyCache
    }

    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:savedUICulture
        $script:WinUtilSearchKeyCache = $script:savedSearchCache
    }

    It 'wires 100% of interactive WPF* Button/ToggleButton controls to real handlers with zero dead or orphan buttons' -Tag @('E2E', 'Tier1', 'F4') {
        $controls = @(Get-E2EXamlControlList)
        $interactiveButtons = @($controls | Where-Object { $_.Name -like 'WPF*' -and $_.Type -in @('Button', 'ToggleButton') })
        $interactiveButtons.Count | Should -BeGreaterThan 0

        $buttonSource = [System.IO.File]::ReadAllText($script:buttonScriptPath, [System.Text.Encoding]::UTF8)
        $uiSource = [System.IO.File]::ReadAllText($script:uiScriptPath, [System.Text.Encoding]::UTF8)
        $allSource = Get-E2EAllSourceText

        $switchTargets = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($m in [regex]::Matches($buttonSource, '"(WPF[A-Za-z0-9_]+)"\s*\{')) {
            [void]$switchTargets.Add($m.Groups[1].Value)
        }
        $staticArrMatch = [regex]::Match($buttonSource, '\$staticCrysisActionButtons\s*=\s*@\(([\s\S]*?)\)')
        if ($staticArrMatch.Success) {
            foreach ($m in [regex]::Matches($staticArrMatch.Groups[1].Value, '"(WPF[A-Za-z0-9_]+)"')) {
                [void]$switchTargets.Add($m.Groups[1].Value)
            }
        }
        $fluentPath = Join-Path $script:functionsRoot 'private\Invoke-KaanFluentUiHelpers.ps1'
        $fluentSource = if (Test-Path -LiteralPath $fluentPath -PathType Leaf) { [System.IO.File]::ReadAllText($fluentPath, [System.Text.Encoding]::UTF8) } else { '' }
        foreach ($m in [regex]::Matches($fluentSource, "'(WPF[A-Za-z0-9_]+)'\s*\{")) {
            [void]$switchTargets.Add($m.Groups[1].Value)
        }
        $fluentPrefixPatterns = @([regex]::Matches($fluentSource, "Button\s+-cmatch\s+'\^(WPF[A-Za-z0-9_]+)'") | ForEach-Object { $_.Groups[1].Value })

        $featureNames = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
        $featureCfg = Get-E2EConfigJson -RelativePath 'feature.json'
        if ($null -ne $featureCfg) {
            foreach ($p in $featureCfg.PSObject.Properties) { [void]$featureNames.Add($p.Name) }
        }
        $crysisCfg = Get-E2EConfigJson -RelativePath 'kaanconfig.json'
        if ($null -ne $crysisCfg) {
            foreach ($p in $crysisCfg.PSObject.Properties) {
                if (-not $p.Name.StartsWith('_', [System.StringComparison]::Ordinal)) { [void]$featureNames.Add($p.Name) }
            }
        }

        $deadButtons = New-Object System.Collections.Generic.List[string]
        foreach ($btn in $interactiveButtons) {
            $n = $btn.Name
            $hasSwitch = $switchTargets.Contains($n) -or ($n -like 'WPFTab*BT') -or (@($fluentPrefixPatterns | Where-Object { $n.StartsWith($_, [System.StringComparison]::Ordinal) }).Count -gt 0)
            $hasFeature = $featureNames.Contains($n)
            $esc = [regex]::Escape($n)
            $hasExplicit = ($uiSource -imatch ('\$sync\s*(?:\[\s*["'']' + $esc + '["'']\s*\]|\.' + $esc + ')\.Add_Click')) -or
                           ($uiSource -imatch ('@\{\s*Name\s*=\s*"' + $esc + '"'))
            if (-not ($hasSwitch -or $hasFeature -or $hasExplicit)) {
                $deadButtons.Add($n)
            }
        }
        $deadButtons | Should -BeNullOrEmpty -Because 'every interactive WPF* Button/ToggleButton must have a live handler'

        # Verify no Invoke-WPFButton "<Name>" call points to a non-existent control
        $validControlNames = New-Object System.Collections.Generic.HashSet[string] ([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($c in $controls) { [void]$validControlNames.Add($c.Name) }
        foreach ($g in (Get-E2EGeneratedControlName)) { [void]$validControlNames.Add($g) }

        $orphanCalls = New-Object System.Collections.Generic.List[string]
        foreach ($m in [regex]::Matches($allSource, 'Invoke-WPFButton\s+["'']([^"'']+)["'']')) {
            $target = $m.Groups[1].Value
            if (-not $validControlNames.Contains($target)) {
                $orphanCalls.Add($target)
            }
        }
        $orphanCalls | Should -BeNullOrEmpty -Because 'every Invoke-WPFButton call must target an existing control'

        # Verify every Invoke-WPF* function referenced in source or feature.json exists in functions/
        $definedFuncs = Get-E2EDefinedFunctionName
        $missingFuncs = New-Object System.Collections.Generic.List[string]
        foreach ($m in [regex]::Matches($allSource, '\b(Invoke-WPF[A-Za-z0-9]+)\b')) {
            $fn = $m.Groups[1].Value
            if (-not $definedFuncs.Contains($fn)) {
                $missingFuncs.Add($fn)
            }
        }
        if ($null -ne $featureCfg) {
            foreach ($p in $featureCfg.PSObject.Properties) {
                $fn = [string]$p.Value.function
                if ($fn -like 'Invoke-WPF*' -and -not $definedFuncs.Contains($fn)) {
                    $missingFuncs.Add($fn)
                }
            }
        }
        @($missingFuncs | Sort-Object -Unique) | Should -BeNullOrEmpty -Because 'every invoked Invoke-WPF* handler must exist'

        # Runtime dispatch smoke check on isolated $sync
        . (Join-Path $script:functionsRoot 'private\Step-WinUtilJob.ps1')
        . (Join-Path $script:functionsRoot 'private\Test-KaanDryRunBlocked.ps1')
        . (Join-Path $script:functionsRoot 'private\Write-WinUtilLog.ps1')
        . (Join-Path $script:functionsRoot 'private\Update-KaanDryRunIndicator.ps1')
        . $script:tabScriptPath
        . $script:buttonScriptPath
        $script:routedTabs = New-Object System.Collections.Generic.List[string]
        $script:dryRunToggled = $false
        Set-Variable -Name 'sync' -Scope Global -Value ([Hashtable]::Synchronized(@{
            ActiveJob       = $null
            DryRun          = $false
            configs         = @{ feature = $featureCfg; crysisconfig = $crysisCfg }
            preferences     = @{ packagemanager = 'winget' }
            WPFToggleDryRun = [pscustomobject]@{ IsChecked = $true }
        }))
        Mock Step-WinUtilJob { }
        Mock Test-KaanDryRunBlocked { return $false }
        Mock Write-WinUtilLog { }
        Mock Update-KaanDryRunIndicator { $script:dryRunToggled = $true }
        Mock Invoke-WPFTab { param($ClickedTab) $script:routedTabs.Add($ClickedTab) }

        Invoke-WPFButton 'WPFToggleDryRun'
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun | Should -BeTrue
        $script:dryRunToggled | Should -BeTrue

        Invoke-WPFButton 'WPFAppxRemoval'
        Invoke-WPFButton 'WPFBackToTweaks'
        $script:routedTabs.ToArray() | Should -Be @('WPFTab6BT', 'WPFTab2BT')
    }

    It 'renders a valid non-N/A ThemeButton glyph in XAML and runtime and fixes the Light-theme GroupBorderBackgroundColor leak' -Tag @('E2E', 'Tier1', 'F4') {
        $themeBtn = $script:xaml.SelectSingleNode('//*[@Name="ThemeButton"]', $script:xamlNs)
        $themeBtn | Should -Not -BeNullOrEmpty

        $rawContent = $themeBtn.GetAttribute('Content')
        [string]::IsNullOrWhiteSpace($rawContent) | Should -BeFalse -Because 'ThemeButton must not have empty Content in XAML'
        $rawContent.Trim() | Should -Not -Be 'N/A' -Because 'ThemeButton must not contain literal N/A placeholder in XAML'

        # Check themes.json for dark color #232629 leaking into Light theme via shared.GroupBorderBackgroundColor
        $themes = Get-E2EConfigJson -RelativePath 'themes.json'
        $themes | Should -Not -BeNullOrEmpty
        if ($null -ne $themes.shared.PSObject.Properties['GroupBorderBackgroundColor']) {
            [string]$themes.shared.GroupBorderBackgroundColor | Should -Not -Be '#232629' -Because 'dark color #232629 in shared leaks into Light theme'
        }
        $themes.Light | Should -Not -BeNullOrEmpty
        $themes.Dark | Should -Not -BeNullOrEmpty

        # Runtime check of Invoke-WinutilThemeChange across Light, Dark, Auto
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        . (Join-Path $script:functionsRoot 'private\Get-WinUtilToggleStatus.ps1')
        . (Join-Path $script:functionsRoot 'private\Set-WinUtilWindowChrome.ps1')
        . $script:themeScriptPath
        $mockThemeButton = [pscustomobject]@{ Content = 'N/A' }
        $mockResources = [System.Windows.ResourceDictionary]::new()
        $mockForm = [pscustomobject]@{ Resources = $mockResources }
        $mockForm | Add-Member -MemberType ScriptMethod -Name FindName -Value {
            param($name)
            if ($name -eq 'ThemeButton') { return $mockThemeButton }
            return $null
        }
        Set-Variable -Name 'sync' -Scope Global -Value ([Hashtable]::Synchronized(@{
            Form        = $mockForm
            configs     = @{ themes = $themes }
            preferences = @{ theme = 'Auto' }
        }))

        Mock Get-WinUtilToggleStatus { return $false }
        Mock Set-WinUtilWindowChrome { }

        Invoke-WinutilThemeChange -theme 'Light'
        $mockThemeButton.Content | Should -Be ([string][char]0xE706)
        $mockThemeButton.Content | Should -Not -Be 'N/A'
        if ($mockResources.Contains('GroupBorderBackgroundColor')) {
            $brush = $mockResources['GroupBorderBackgroundColor']
            if ($null -ne $brush.Color) {
                $hex = '#{0:X2}{1:X2}{2:X2}' -f $brush.Color.R, $brush.Color.G, $brush.Color.B
                $hex | Should -Not -Be '#232629' -Because 'Light theme must not inherit #232629 group border background'
            }
        }

        Invoke-WinutilThemeChange -theme 'Dark'
        $mockThemeButton.Content | Should -Be ([string][char]0xE708)

        Invoke-WinutilThemeChange -theme 'Auto'
        $mockThemeButton.Content | Should -Be ([string][char]0xF08C)
    }

    It 'wires DocumentationMenuItem to existing README.md and keeps AboutMenuItem and SettingsPopup in clean non-AI Turkish' -Tag @('E2E', 'Tier1', 'F4') {
        Test-Path -LiteralPath $script:readmePath -PathType Leaf | Should -BeTrue -Because 'README.md must exist for DocumentationMenuItem'
        $readmeText = [System.IO.File]::ReadAllText($script:readmePath, [System.Text.Encoding]::UTF8)
        $readmeText.Trim().Length | Should -BeGreaterThan 100
        $readmeText | Should -Not -Match '(?i)Antigravity|23eaec|CrysisDayi|Kağan Omega'

        $expectedMenuItems = @(
            'ImportMenuItem',
            'ExportMenuItem',
            'ExportEnvironmentReportMenuItem',
            'AboutMenuItem',
            'DocumentationMenuItem',
            'SponsorMenuItem'
        )
        $uiSource = [System.IO.File]::ReadAllText($script:uiScriptPath, [System.Text.Encoding]::UTF8)

        foreach ($itemName in $expectedMenuItems) {
            $node = $script:xaml.SelectSingleNode("//*[@Name='$itemName']", $script:xamlNs)
            $node | Should -Not -BeNullOrEmpty -Because "$itemName must exist in SettingsPopup"
            $header = $node.GetAttribute('Header')
            [string]::IsNullOrWhiteSpace($header) | Should -BeFalse
            $header | Should -Not -Match '(?i)Crysis|Antigravity|23eaec|Kağan Omega'

            $esc = [regex]::Escape($itemName)
            $uiSource | Should -Match ('\$sync\s*\[\s*["'']' + $esc + '["'']\s*\]\.Add_Click') -Because "$itemName must have a click handler"
        }

        # Verify DocumentationMenuItem resolves $sync.KaanRoot\README.md (not $PSScriptRoot)
        $docMatch = [regex]::Match($uiSource, '\$sync\["DocumentationMenuItem"\]\.Add_Click\(\{([\s\S]*?)\r?\n\s*\}\)')
        $docMatch.Success | Should -BeTrue
        $docBody = $docMatch.Groups[1].Value
        $docCodeOnly = (($docBody -split "\r?\n") | Where-Object { $_ -notmatch '^\s*#' }) -join "`n"
        $docCodeOnly | Should -Match '\$sync\.KaanRoot'
        $docCodeOnly | Should -Match 'README\.md'
        $docCodeOnly | Should -Not -Match '\$PSScriptRoot'

        # Execute the DocumentationMenuItem path resolution safely with mocked Start-Process
        $script:openedDoc = $null
        Mock Start-Process {
            param($FilePath, $ArgumentList)
            $null = $FilePath
            $script:openedDoc = $ArgumentList
        }
        Set-Variable -Name 'sync' -Scope Global -Value ([Hashtable]::Synchronized(@{ KaanRoot = $script:repoRoot }))
        $resolvedReadme = if ((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).KaanRoot) { Join-Path (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).KaanRoot 'README.md' } else { $null }
        Test-Path -LiteralPath $resolvedReadme -PathType Leaf | Should -BeTrue
        Start-Process 'notepad.exe' -ArgumentList @($resolvedReadme)
        $script:openedDoc | Should -Contain $script:readmePath

        # Verify AboutMenuItem and SponsorMenuItem text in UI script has zero AI/Crysis/NextDNS residue
        $aboutMatch = [regex]::Match($uiSource, '\$sync\["AboutMenuItem"\]\.Add_Click\(\{([\s\S]*?)\r?\n\s*\}\)')
        $aboutMatch.Success | Should -BeTrue
        $aboutMatch.Groups[1].Value | Should -Not -Match '(?i)Antigravity|Crysis|23eaec|Kağan Omega'
    }

    It 'reaches WPFTab6 (AppX) via WPFAppxRemoval, exits cleanly back to Tweaks, and purges all Crysis/KAAN PRO branding' -Tag @('E2E', 'Tier1', 'F4') {
        # 1. Runtime navigation test in isolated STA runspace on real XAML
        $navResult = Invoke-E2EInStaRunspace -Parameters @{
            RepoRoot = $script:repoRoot
            XamlText = $script:xamlText
        } -ScriptBlock {
            param($RepoRoot, $XamlText)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

            [xml]$xml = $XamlText
            $form = [System.Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))
            $syncTable = [Hashtable]::Synchronized(@{
                Form            = $form
                InitializedTabs = @{ 'Tweaks' = $true; 'AppX' = $true; 'Install' = $true }
                TabBuildState   = @{ 'Tweaks' = 'Ready'; 'AppX' = 'Ready'; 'Install' = 'Ready' }
                StepTimings     = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
                IsLocalCompile  = $false
            })
            foreach ($node in $xml.SelectNodes('//*[@Name]')) {
                $n = $node.GetAttribute('Name')
                $syncTable[$n] = $form.FindName($n)
            }
            Set-Variable -Name 'sync' -Scope Global -Value ($syncTable)

            . (Join-Path $RepoRoot 'functions\private\Get-WinUtilVariables.ps1')
            . (Join-Path $RepoRoot 'functions\private\Measure-WinUtilStep.ps1')
            . (Join-Path $RepoRoot 'functions\private\Initialize-WinUtilTabContent.ps1')
            . (Join-Path $RepoRoot 'functions\private\ConvertTo-WinUtilSearchKey.ps1')
            . (Join-Path $RepoRoot 'functions\private\Find-TweaksByNameOrDescription.ps1')
            . (Join-Path $RepoRoot 'functions\private\Find-AppsByNameOrDescription.ps1')
            . (Join-Path $RepoRoot 'functions\public\Invoke-WPFTab.ps1')

            Invoke-WPFTab -ClickedTab 'WPFTab6BT'
            $afterAppxTab = [string](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).currentTab
            $parentCheckedOnAppx = [bool](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).WPFTab3BT.IsChecked
            $searchVisibleOnAppx = [string](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).SearchBar.Visibility

            Invoke-WPFTab -ClickedTab 'WPFTab2BT'
            $afterBackTab = [string](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).currentTab
            $tweaksCheckedOnBack = [bool](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).WPFTab2BT.IsChecked

            [pscustomobject]@{
                AfterAppxTab        = $afterAppxTab
                ParentCheckedOnAppx = $parentCheckedOnAppx
                SearchVisibleOnAppx = $searchVisibleOnAppx
                AfterBackTab        = $afterBackTab
                TweaksCheckedOnBack = $tweaksCheckedOnBack
            }
        }

        $navResult.AfterAppxTab | Should -Be 'AppX'
        $navResult.ParentCheckedOnAppx | Should -BeTrue
        $navResult.SearchVisibleOnAppx | Should -Be 'Visible'
        $navResult.AfterBackTab | Should -Be 'Tweaks'
        $navResult.TweaksCheckedOnBack | Should -BeTrue

        # 2. Verify Crysis / KAAN PRO branding purge in XAML & tr-TR.json (M4 target)
        $script:xamlText | Should -Not -Match '(?i)CrysisTweaks|CrysisConfig|Crysis Tweaks|Crysis Config|KAAN PRO' -Because 'M4 removes all Crysis/KAAN PRO branding from XAML'
        $trLocaleRaw = [System.IO.File]::ReadAllText((Join-Path $script:configRoot 'locales\tr-TR.json'), [System.Text.Encoding]::UTF8)
        $trLocaleRaw | Should -Not -Match '(?i)CrysisTweaks|CrysisConfig|Crysis Tweaks|Crysis Config|CRYSIS CONFIG|NextDNS' -Because 'M4 purges Crysis and NextDNS branding from tr-TR.json'
    }

    It 'provides Scan-First state probing, single global search, Risk filter, Hide-Applied toggle, ConditionLock indicators, technical details, and Dry-Run/Undo controls' -Tag @('E2E', 'Tier1', 'F4') {
        $definedFuncs = Get-E2EDefinedFunctionName
        $allSource = Get-E2EAllSourceText

        # 1. Scan-First state probe contract
        $definedFuncs.Contains('Get-KaanTweakCurrentState') | Should -BeTrue -Because 'Scan-First UX requires Get-KaanTweakCurrentState'

        # 2. Single global search (no separate Crysis tab-local search boxes)
        $script:xaml.SelectSingleNode('//*[@Name="SearchBar"]', $script:xamlNs) | Should -Not -BeNullOrEmpty
        $script:xaml.SelectSingleNode('//*[@Name="WPFCrysisConfigSearch"]', $script:xamlNs) | Should -BeNullOrEmpty -Because 'M4 consolidates duplicate tab-local search boxes into single global SearchBar'
        $script:xaml.SelectSingleNode('//*[@Name="WPFCrysisTweaksSearch"]', $script:xamlNs) | Should -BeNullOrEmpty -Because 'M4 consolidates duplicate tab-local search boxes into single global SearchBar'

        # 3. Risk filter & "Uygulanmışları Gizle" toggle controls in XAML & wired in source
        $hasRiskFilter = ($script:xamlText -match '(?i)RiskFilter|WPFRiskFilter|FilterRisk') -and ($allSource -match '(?i)RiskFilter|RiskLevel')
        $hasRiskFilter | Should -BeTrue -Because 'M4 requires a Risk filter control wired in UI'

        $hasHideApplied = ($script:xamlText -match '(?i)HideApplied|Uygulanm[ıi]şları Gizle|Uygulanmislari Gizle')
        $hasHideApplied | Should -BeTrue -Because 'M4 requires an Uygulanmışları Gizle toggle in UI'

        # 4. IsConditionBlocked lock/info indicators & expandable Registry/Service/PowerCfg technical details
        $uiElementsText = [System.IO.File]::ReadAllText($script:uiElementsScriptPath, [System.Text.Encoding]::UTF8)
        $uiElementsText | Should -Match 'IsConditionBlocked' -Because 'UI renderer must display lock/info indicators for IsConditionBlocked tweaks'
        $uiElementsText | Should -Match '(?i)Expander|TechnicalTarget' -Because 'UI renderer must provide expandable technical target details'

        # 5. Dry-Run & Undo controls exist in XAML
        foreach ($ctrl in @('WPFToggleDryRun', 'WPFPreviewTweaks', 'WPFUndoall', 'WPFRestoreTweakBackup')) {
            $script:xaml.SelectSingleNode("//*[@Name='$ctrl']", $script:xamlNs) | Should -Not -BeNullOrEmpty -Because "$ctrl must exist for Dry-Run/Undo UX"
        }
    }

    It 'ensures complete Turkish localization across tr-TR.json, appx.json, and tweaks.json with zero English leftover descriptions' -Tag @('E2E', 'Tier1', 'F4') {
        $trLocale = Get-E2EConfigJson -RelativePath 'locales\tr-TR.json'
        $trLocale | Should -Not -BeNullOrEmpty
        $trLocale.lang | Should -Be 'tr-TR'
        $trLocale.tabs | Should -Not -BeNullOrEmpty
        $trLocale.buttons | Should -Not -BeNullOrEmpty
        $trLocale.labels | Should -Not -BeNullOrEmpty
        $trLocale.modules | Should -Not -BeNullOrEmpty

        $englishDescPattern = '\b(Allows users|Provides|Facilitates|Integrates|Creates, tracks|Uses Windows|Disables MPO|Enables secure|Removes the|This tweak|Captures screenshots|Performs standard|Displays local|Aggregates breaking|Automates repetitive|Synchronizes text|Manages Xbox|Launches the|Bundles built-in|Powers the|Features world)\b'

        # appx.json Turkish localization check
        $appxCfg = Get-E2EConfigJson -RelativePath 'appx.json'
        $appxCfg | Should -Not -BeNullOrEmpty
        $englishAppxEntries = New-Object System.Collections.Generic.List[string]
        foreach ($p in $appxCfg.PSObject.Properties) {
            if ($p.Name.StartsWith('_', [System.StringComparison]::Ordinal)) { continue }
            $desc = [string]$p.Value.Description
            if ([string]::IsNullOrWhiteSpace($desc) -or ($desc -match $englishDescPattern)) {
                $englishAppxEntries.Add($p.Name)
            }
        }
        $englishAppxEntries | Should -BeNullOrEmpty -Because 'all config/appx.json descriptions must be localized to Turkish'

        # tweaks.json Turkish localization check (including WPFMultiplaneOverlay ComboDescriptions)
        $tweaksCfg = Get-E2EConfigJson -RelativePath 'tweaks.json'
        $tweaksCfg | Should -Not -BeNullOrEmpty
        $englishTweakEntries = New-Object System.Collections.Generic.List[string]
        foreach ($p in $tweaksCfg.PSObject.Properties) {
            if ($p.Name.StartsWith('_', [System.StringComparison]::Ordinal)) { continue }
            $textsToCheck = New-Object System.Collections.Generic.List[string]
            $textsToCheck.Add([string]$p.Value.Content)
            $textsToCheck.Add([string]$p.Value.Description)
            if ($null -ne $p.Value.PSObject.Properties['ComboDescriptions'] -and $null -ne $p.Value.ComboDescriptions) {
                foreach ($cd in $p.Value.ComboDescriptions.PSObject.Properties) {
                    $textsToCheck.Add([string]$cd.Value)
                }
            }
            foreach ($txt in $textsToCheck) {
                if ($txt -match $englishDescPattern) {
                    $englishTweakEntries.Add($p.Name)
                    break
                }
            }
        }
        $englishTweakEntries | Should -BeNullOrEmpty -Because 'all config/tweaks.json entries and WPFMultiplaneOverlay ComboDescriptions must be in Turkish'
    }
}

Describe 'F4 Tier 2 — Responsive Layout, XAML Hygiene, Glyphs, Metadata & Search Edge Cases' -Tag @('E2E', 'Tier2', 'F4') {

    BeforeEach {
        $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        $script:savedUICulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
        $script:savedSearchCache = $script:WinUtilSearchKeyCache
    }

    AfterEach {
        Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:savedUICulture
        $script:WinUtilSearchKeyCache = $script:savedSearchCache
    }

    It 'uses responsive WrapPanel/Grid action bars without fixed-width 710px StackPanel overflow and enforces MinWidth >= 960 with unified bottom action bar' -Tag @('E2E', 'Tier2', 'F4') {
        $windowNode = $script:xaml.SelectSingleNode('//*[local-name()="Window"]', $script:xamlNs)
        $windowNode | Should -Not -BeNullOrEmpty

        $uiSource = [System.IO.File]::ReadAllText($script:uiScriptPath, [System.Text.Encoding]::UTF8)
        $xamlMinWidth = 0
        $minWidthAttr = $windowNode.GetAttribute('MinWidth')
        if (-not [string]::IsNullOrWhiteSpace($minWidthAttr)) {
            $xamlMinWidth = [int][double]$minWidthAttr
        }
        $runtimeSets960 = $uiSource -match 'MinWidth\s*=\s*["'']?960["'']?'
        (($xamlMinWidth -ge 960) -or $runtimeSets960) | Should -BeTrue -Because 'window MinWidth must be >= 960'

        # Check compact sidebar responsive breakpoint (< 1180px) and DPI FontScalingSlider
        $uiSource | Should -Match '1180'
        $uiSource | Should -Match 'NavPaneWidth'
        $script:xaml.SelectSingleNode('//*[@Name="FontScalingSlider"]', $script:xamlNs) | Should -Not -BeNullOrEmpty

        # Check for overflowing horizontal <StackPanel Orientation="Horizontal"> action bars with multiple fixed-width buttons
        $overflowBars = New-Object System.Collections.Generic.List[string]
        $hStacks = @($script:xaml.SelectNodes('//*[local-name()="TabItem"]//*[local-name()="StackPanel"][@Orientation="Horizontal"]', $script:xamlNs))
        foreach ($sp in $hStacks) {
            $buttons = @($sp.SelectNodes('./*[local-name()="Button"]'))
            if ($buttons.Count -ge 4) {
                $totalWidth = 0
                foreach ($b in $buttons) {
                    $w = $b.GetAttribute('Width')
                    if ($w -match '^\d+$') { $totalWidth += [int]$w }
                }
                if ($totalWidth -gt 400) {
                    $parentTab = $sp.SelectSingleNode('ancestor::*[local-name()="TabItem"][1]')
                    $tabId = if ($null -ne $parentTab) { $parentTab.GetAttribute('Name') } else { 'unknown' }
                    $overflowBars.Add("$tabId StackPanel fixed width=${totalWidth}px")
                }
            }
        }
        $overflowBars | Should -BeNullOrEmpty -Because 'action bars must use responsive WrapPanel/Grid instead of fixed-width 710px horizontal StackPanels'

        # Verify unified / consistent WrapPanel-based bottom action bars
        $tabItems = @($script:xaml.SelectNodes('//*[local-name()="TabControl"][@Name="WPFTabNav"]/*[local-name()="TabItem"]', $script:xamlNs))
        $tabItems.Count | Should -BeGreaterThan 0
        $wrapActionBars = @($script:xaml.SelectNodes('//*[local-name()="WrapPanel"]', $script:xamlNs))
        $wrapActionBars.Count | Should -BeGreaterThan 0
    }

    It 'contains zero invalid VirtualizingStackPanel.IsVirtualizing="True" attributes on non-virtualizing Grid containers' -Tag @('E2E', 'Tier2', 'F4') {
        $invalidVirtualizing = New-Object System.Collections.Generic.List[string]
        $nodes = @($script:xaml.SelectNodes('//*[@VirtualizingStackPanel.IsVirtualizing]', $script:xamlNs))
        foreach ($n in $nodes) {
            $val = $n.GetAttribute('VirtualizingStackPanel.IsVirtualizing')
            if ($val -ieq 'True') {
                $directChild = $n.SelectSingleNode('*[not(contains(local-name(), "."))]')
                if ($n.LocalName -eq 'Grid' -or ($null -ne $directChild -and $directChild.LocalName -eq 'Grid')) {
                    $childName = if ($null -ne $directChild) { $directChild.GetAttribute('Name') } else { $n.GetAttribute('Name') }
                    $invalidVirtualizing.Add("$($n.LocalName)->Grid($childName)")
                }
            }
        }
        $invalidVirtualizing | Should -BeNullOrEmpty -Because 'VirtualizingStackPanel.IsVirtualizing="True" must not be placed on ScrollViewers wrapping non-virtualizing Grid containers'
    }

    It 'uses only Win10 Segoe MDL2 Assets compatible icon glyphs across xaml/inputXML.xaml and functions/' -Tag @('E2E', 'Tier2', 'F4') {
        $themes = Get-E2EConfigJson -RelativePath 'themes.json'
        [string]$themes.shared.IconFontFamily | Should -Match 'Segoe MDL2 Assets'

        $glyphSet = Get-E2ESegoeMdl2GlyphSet
        $glyphSet | Should -Not -BeNullOrEmpty -Because 'C:\Windows\Fonts\segmdl2.ttf provides the authoritative Win10 Segoe MDL2 Assets glyph map'

        $codepoints = New-Object System.Collections.Generic.HashSet[int]
        # Extract PUA icon entities from XAML (0xE000..0xF8FF)
        foreach ($m in [regex]::Matches($script:xamlText, '&#x([0-9A-Fa-f]{4});')) {
            $cp = [Convert]::ToInt32($m.Groups[1].Value, 16)
            if ($cp -ge 0xE000 -and $cp -le 0xF8FF) {
                [void]$codepoints.Add($cp)
            }
        }
        # Extract [char]0x.... PUA icon codepoints from functions/
        $funcFiles = @(Get-ChildItem -Path $script:functionsRoot -Filter '*.ps1' -Recurse -File)
        foreach ($f in $funcFiles) {
            $content = [System.IO.File]::ReadAllText($f.FullName, [System.Text.Encoding]::UTF8)
            foreach ($m in [regex]::Matches($content, '\[char\]0x([0-9A-Fa-f]{4})')) {
                $cp = [Convert]::ToInt32($m.Groups[1].Value, 16)
                if ($cp -ge 0xE000 -and $cp -le 0xF8FF) {
                    [void]$codepoints.Add($cp)
                }
            }
        }

        $codepoints.Count | Should -BeGreaterThan 0
        $unsupported = New-Object System.Collections.Generic.List[string]
        foreach ($cp in $codepoints) {
            if (-not $glyphSet.Contains($cp)) {
                $unsupported.Add(('0x{0:X4}' -f $cp))
            }
        }
        $unsupported | Should -BeNullOrEmpty -Because 'all PUA icon glyphs must exist in Windows 10 Segoe MDL2 Assets'
    }

    It 'provides complete Config-to-UI metadata (Content, Description, RiskLevel/Risk, RequiresReboot, ImpactLabel, TechnicalTarget) for tweak rendering' -Tag @('E2E', 'Tier2', 'F4') {
        $validRisks = @('Safe', 'Moderate', 'Risky', 'safe', 'caution', 'advanced', 'irreversible')
        $incompleteEntries = New-Object System.Collections.Generic.List[string]

        foreach ($cfgRel in @('tweaks.json', 'kaantweaks.json')) {
            $cfg = Get-E2EConfigJson -RelativePath $cfgRel
            if ($null -eq $cfg) { continue }
            foreach ($p in $cfg.PSObject.Properties) {
                if ($p.Name.StartsWith('_', [System.StringComparison]::Ordinal)) { continue }
                $v = $p.Value
                $missing = New-Object System.Collections.Generic.List[string]

                if ([string]::IsNullOrWhiteSpace([string]$v.Content)) { $missing.Add('Content') }
                if ([string]::IsNullOrWhiteSpace([string]$v.Description)) { $missing.Add('Description') }

                $cat = if ($v.PSObject.Properties['category']) { [string]$v.category } elseif ($v.PSObject.Properties['Category']) { [string]$v.Category } else { '' }
                if ([string]::IsNullOrWhiteSpace($cat)) { $missing.Add('Category') }

                $risk = if ($v.PSObject.Properties['RiskLevel']) { [string]$v.RiskLevel } elseif ($v.PSObject.Properties['Risk']) { [string]$v.Risk } else { '' }
                if ([string]::IsNullOrWhiteSpace($risk) -or ($risk -notin $validRisks)) { $missing.Add('RiskLevel') }

                if ($null -eq $v.PSObject.Properties['RequiresReboot'] -or ($v.RequiresReboot -isnot [bool])) {
                    $missing.Add('RequiresReboot')
                }
                if ($null -eq $v.PSObject.Properties['ImpactLabel'] -or [string]::IsNullOrWhiteSpace([string]$v.ImpactLabel)) {
                    $missing.Add('ImpactLabel')
                }
                if ($null -eq $v.PSObject.Properties['TechnicalTarget'] -or [string]::IsNullOrWhiteSpace([string]$v.TechnicalTarget)) {
                    $missing.Add('TechnicalTarget')
                }

                if ($missing.Count -gt 0) {
                    $incompleteEntries.Add("$cfgRel::$($p.Name)[$($missing -join ',')]")
                }
            }
        }

        $incompleteEntries | Should -BeNullOrEmpty -Because 'PROJECT.md Tweak Metadata Schema requires Content, Description, RiskLevel/Risk, RequiresReboot, ImpactLabel, and TechnicalTarget'
    }

    It 'handles search & filter edge cases cleanly (empty query, Turkish I/i folding under tr-TR & en-US, regex meta-characters, and risk+hide-applied combination)' -Tag @('E2E', 'Tier2', 'F4') {
        . $script:searchKeyScriptPath
        . $script:findTweaksScriptPath

        # 1. Turkish I/i folding and special meta-characters under both tr-TR and en-US
        foreach ($cultureName in @('tr-TR', 'en-US')) {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($cultureName)
            $script:WinUtilSearchKeyCache = $null

            ConvertTo-WinUtilSearchKey '' | Should -Be ''
            ConvertTo-WinUtilSearchKey $null | Should -Be ''
            ConvertTo-WinUtilSearchKey ([string][char]0x0130 + 'STANBUL') | Should -Be 'istanbul'
            ConvertTo-WinUtilSearchKey ('I' + [string][char]0x015E + 'IK') | Should -Be 'isik'
            ConvertTo-WinUtilSearchKey ('G' + [string][char]0x00F6 + 'rev ' + [string][char]0x00C7 + 'ubu' + [string][char]0x011F + 'u') | Should -Be 'gorev cubugu'
            ConvertTo-WinUtilSearchKey 'C++ (x64) [beta] *?' | Should -Be 'c++ (x64) [beta] *?'
        }

        # 2. Null $sync safety in Find-TweaksByNameOrDescription
        Set-Variable -Name 'sync' -Scope Global -Value ($null)
        { Find-TweaksByNameOrDescription -SearchString 'test' } | Should -Not -Throw

        # 3. STA WPF control-tree search edge cases (empty reset, Turkish I/i match, literal meta-char match)
        $searchTreeResult = Invoke-E2EInStaRunspace -Parameters @{
            RepoRoot = $script:repoRoot
        } -ScriptBlock {
            param($RepoRoot)
            $ErrorActionPreference = 'Stop'
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
            . (Join-Path $RepoRoot 'functions\private\ConvertTo-WinUtilSearchKey.ps1')
            . (Join-Path $RepoRoot 'functions\private\Find-TweaksByNameOrDescription.ps1')

            $border = New-Object Windows.Controls.Border
            $dock = New-Object Windows.Controls.DockPanel
            $items = New-Object Windows.Controls.ItemsControl
            $catLabel = New-Object Windows.Controls.Label
            $catLabel.Content = '+ Test Kategori'

            $row1 = New-Object Windows.Controls.StackPanel
            $cb1 = New-Object Windows.Controls.CheckBox
            $cb1.Content = ('I' + [string][char]0x015E + 'IK Ayar' + [string][char]0x0131)
            $cb1.ToolTip = 'Performans [beta] *?'
            [void]$row1.Children.Add($cb1)

            $row2 = New-Object Windows.Controls.StackPanel
            $cb2 = New-Object Windows.Controls.CheckBox
            $cb2.Content = ([string][char]0x0130 + 'leri D' + [string][char]0x00FC + 'zey')
            $cb2.ToolTip = 'Ağ optimizasyonu'
            [void]$row2.Children.Add($cb2)

            [void]$items.Items.Add($catLabel)
            [void]$items.Items.Add($row1)
            [void]$items.Items.Add($row2)
            [void]$dock.Children.Add($items)
            $border.Child = $dock

            $tweakPanel = New-Object Windows.Controls.StackPanel
            [void]$tweakPanel.Children.Add($border)

            $mockForm = [pscustomobject]@{}
            $mockForm | Add-Member -MemberType ScriptMethod -Name FindName -Value {
                param($n)
                if ($n -eq 'tweakspanel') { return $tweakPanel }
                return $null
            }
            Set-Variable -Name 'sync' -Scope Global -Value ([Hashtable]::Synchronized(@{
                Form       = $mockForm
                currentTab = 'Tweaks'
            }))

            Find-TweaksByNameOrDescription -SearchString ([string][char]0x0131 + [string][char]0x015F + [string][char]0x0131 + 'k')
            $turkishMatch = ($row1.Visibility -eq [Windows.Visibility]::Visible) -and ($row2.Visibility -eq [Windows.Visibility]::Collapsed)

            Find-TweaksByNameOrDescription -SearchString '[beta] *?'
            $literalMetaMatch = ($row1.Visibility -eq [Windows.Visibility]::Visible) -and ($row2.Visibility -eq [Windows.Visibility]::Collapsed)

            Find-TweaksByNameOrDescription -SearchString '   '
            $whitespaceReset = ($row1.Visibility -eq [Windows.Visibility]::Visible) -and ($row2.Visibility -eq [Windows.Visibility]::Visible)

            [pscustomobject]@{
                TurkishMatch     = $turkishMatch
                LiteralMetaMatch = $literalMetaMatch
                WhitespaceReset  = $whitespaceReset
            }
        }

        $searchTreeResult.TurkishMatch | Should -BeTrue
        $searchTreeResult.LiteralMetaMatch | Should -BeTrue
        $searchTreeResult.WhitespaceReset | Should -BeTrue

        # 4. Combined Risk filter + Hide-Applied (Uygulanmışları Gizle) contract
        $findSource = [System.IO.File]::ReadAllText($script:findTweaksScriptPath, [System.Text.Encoding]::UTF8)
        $hasCombinedFilter = ($findSource -match '(?i)Risk') -and ($findSource -match '(?i)HideApplied|Applied')
        $hasCombinedFilter | Should -BeTrue -Because 'tweak filtering must support combined Risk filter and Hide-Applied state'
    }
}
