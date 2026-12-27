#===========================================================================
# Tests - KaanUtil selection engine against the real config files
#===========================================================================
#
# Builds $sync from the real config/*.json the way the compiled script does (every app once,
# as WPFInstall<key>) and checks that routing, presets, import/export and toggle handling agree
# with what the configs declare. Nothing here touches the machine: every runner is a stub.

BeforeDiscovery {
    $discoveryRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $presetConfig = Get-Content -LiteralPath (Join-Path $discoveryRoot "config\preset.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:presetCases = @($presetConfig.PSObject.Properties | ForEach-Object { @{ PresetName = $_.Name } })
}

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    # Reset-WPFCheckBoxes and the import work on real CheckBox controls
    Add-Type -AssemblyName PresentationFramework
    Add-Type -AssemblyName PresentationCore
    Add-Type -AssemblyName WindowsBase

    . (Join-Path $script:repoRoot "functions\private\Update-WinUtilSelections.ps1")
    . (Join-Path $script:repoRoot "functions\private\Reset-WPFCheckBoxes.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFSelectedCheckboxesUpdate.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFPresets.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFImpex.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WinUtilAutoRun.ps1")
    # The headless Crysis steps share the tabs' plan and job
    . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistryGuard.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1")

    # Stubs so the mocks below have something to replace; the real ones live in other files
    # As in a headless run: there is no window, so a post to the interface thread does nothing
    function Invoke-WPFUIThread { param([scriptblock]$ScriptBlock, [hashtable]$Parameters, [switch]$Async, [switch]$PassThru) $null = $ScriptBlock, $Parameters, $Async, $PassThru  }
    function Write-WinUtilLog { param($Message, $Level, $Component, [switch]$Detail) $null = $Message, $Level, $Component, $Detail  }
    function Write-WinUtilErrorRecord { param($ErrorRecord, $Component, $Context, [switch]$DetailOnly) $null = $ErrorRecord, $Component, $Context, $DetailOnly  }
    function Write-WinUtilTimingSummary { param($Scope, $TotalMilliseconds) $null = $Scope, $TotalMilliseconds  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
    function Add-SelectedAppsMenuItem { param($name, $key) $null = $name, $key  }
    function Initialize-WinUtilTabContent { param([string]$TabName, [switch]$Yield) $null = $TabName, $Yield  }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Name, [scriptblock]$ScriptBlock, [hashtable]$Parameters, [string]$Description, [switch]$DisableAppList) $null = $Name, $ScriptBlock, $Parameters, $Description, $DisableAppList  }
    function Step-WinUtilJob { param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide  }
    function Stop-WinUtilActiveWork { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$NoWait) $null = $NoWait  }
    function Test-WinUtilActiveWorkRunning { return $false }
    function Clear-WinUtilActiveJob { param([string]$Token); $null = $Token;  return $true }
    function Invoke-WPFtweaksbutton { }
    function Invoke-WPFToggleSelections { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param() }
    function Invoke-WPFFeatureInstall { }
    function Invoke-WPFInstall { }
    function Invoke-WPFAppxRemoval { }
    function Invoke-KaanCrysisTweak { param([string]$TweakKey, [switch]$Undo, [switch]$DryRun) $null = $TweakKey, $Undo, $DryRun  }
    function Invoke-KaanCrysisConfigAction { param([string]$ActionKey, $ToggleState, [switch]$Undo, [switch]$DryRun) $null = $ActionKey, $ToggleState, $Undo, $DryRun  }

    function script:Read-KaanEngineConfig {
        param([string]$Name)
        Get-Content -LiteralPath (Join-Path $script:repoRoot "config\$Name.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    # The configs exactly as the compiled script holds them
    $script:configs = @{}
    foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "config") -Filter "*.json") {
        $script:configs[$file.BaseName] = Read-KaanEngineConfig -Name $file.BaseName
    }
    if ($script:configs.ContainsKey('kaanconfig') -and -not $script:configs.ContainsKey('crysisconfig')) { $script:configs['crysisconfig'] = $script:configs['kaanconfig'] }
    if ($script:configs.ContainsKey('kaantweaks') -and -not $script:configs.ContainsKey('crysistweaks')) { $script:configs['crysistweaks'] = $script:configs['kaantweaks'] }

    $prefixedApps = [ordered]@{}
    $script:configs.applicationsHashtable = [System.Collections.Hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($app in $script:configs.applications.PSObject.Properties) {
        $appKey = if ($app.Name.StartsWith("WPFInstall", [System.StringComparison]::Ordinal)) { $app.Name } else { "WPFInstall$($app.Name)" }
        $prefixedApps[$appKey] = $app.Value
        $script:configs.applicationsHashtable[$appKey] = $app.Value
    }
    $script:configs.applications = [pscustomobject]$prefixedApps

    $script:configs.appxHashtable = @{}
    foreach ($appx in $script:configs.appx.PSObject.Properties) {
        $script:configs.appxHashtable[$appx.Name] = $appx.Value
    }

    $script:listNames = @('selectedApps', 'selectedTweaks', 'selectedToggles', 'selectedFeatures', 'selectedAppx', 'selectedCrysisTweaks', 'selectedCrysisConfigs')

    function script:New-KaanEngineSync {
        param($Configs = $script:configs)

        $testSync = [hashtable]::Synchronized(@{ configs = $Configs })
        foreach ($listName in $script:listNames) {
            $testSync[$listName] = [System.Collections.Generic.List[string]]::new()
        }
        $script:sync = $testSync
        Set-Variable -Name 'sync' -Scope Global -Value ($testSync)
        $testSync
    }

    function script:Get-KaanEntryType {
        param($Value)
        if ($null -ne $Value -and $null -ne $Value.PSObject.Properties['Type']) { return [string]$Value.Type }
        return ''
    }

    # What each config file declares, independently of the engine: the list a key belongs to, or
    # $null for entries that cannot be selected (buttons, comboboxes, metadata)
    function script:Get-KaanExpectedList {
        param([string]$ConfigName, [string]$Key, $Value)

        $type = Get-KaanEntryType $Value
        $isCheckbox = [string]::IsNullOrEmpty($type) -or $type -eq 'Checkbox'
        switch ($ConfigName) {
            'tweaks' {
                if ($type -eq 'Toggle') { return 'selectedToggles' }
                if ($isCheckbox) { if ($Key -like 'WPFToggle*') { return 'selectedToggles' } else { return 'selectedTweaks' } }
                return $null
            }
            'crysistweaks' { if ($Key -like '_*' -or -not $isCheckbox) { return $null } else { return 'selectedCrysisTweaks' } }
            'crysisconfig' { if ($isCheckbox) { return 'selectedCrysisConfigs' } else { return $null } }
            'feature' { if ($isCheckbox) { return 'selectedFeatures' } else { return $null } }
            'appx' { return 'selectedAppx' }
            'applications' { return 'selectedApps' }
        }
    }

    function script:Get-KaanListsContaining {
        param([string]$Key)
        @($script:listNames | Where-Object { @($sync[$_]) -contains $Key })
    }

    function script:Get-KaanFirstSelectable {
        param([string]$ConfigName)
        foreach ($entry in $script:configs[$ConfigName].PSObject.Properties) {
            $expected = Get-KaanExpectedList -ConfigName $ConfigName -Key $entry.Name -Value $entry.Value
            if ($expected) { return [pscustomobject]@{ Key = $entry.Name; List = $expected } }
        }
    }

    New-KaanEngineSync | Out-Null
}

AfterAll {
    Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
}

Describe "Selection routing against the real configs" {
    BeforeEach {
        New-KaanEngineSync | Out-Null
    }

    It "routes every <ConfigName>.json key to the list its config declares" -ForEach @(
        @{ ConfigName = 'tweaks' },
        @{ ConfigName = 'crysistweaks' },
        @{ ConfigName = 'crysisconfig' },
        @{ ConfigName = 'feature' },
        @{ ConfigName = 'appx' },
        @{ ConfigName = 'applications' }
    ) {
        $problems = [System.Collections.Generic.List[string]]::new()
        $checked = 0

        foreach ($entry in $script:configs[$ConfigName].PSObject.Properties) {
            $key = $entry.Name
            $expected = Get-KaanExpectedList -ConfigName $ConfigName -Key $key -Value $entry.Value
            New-KaanEngineSync | Out-Null
            $checked++

            if ($expected) {
                try {
                    Update-WinUtilSelections -flatJson @($key) -Replace
                } catch {
                    $problems.Add("$key threw: $($_.Exception.Message)")
                    continue
                }
                $lists = @(Get-KaanListsContaining -Key $key)
                if ($lists.Count -ne 1 -or $lists[0] -ne $expected) {
                    $problems.Add("$key -> [$($lists -join ',')], expected $expected")
                }

                # The checkbox handler has to agree with the importer
                New-KaanEngineSync | Out-Null
                Invoke-WPFSelectedCheckboxesUpdate -type "Add" -checkboxName $key
                $lists = @(Get-KaanListsContaining -Key $key)
                if ($lists.Count -ne 1 -or $lists[0] -ne $expected) {
                    $problems.Add("checkbox $key -> [$($lists -join ',')], expected $expected")
                }
            } else {
                $threw = $false
                try { Update-WinUtilSelections -flatJson @($key) } catch { $threw = $true }
                if (-not $threw) { $problems.Add("$key is not selectable but was accepted") }
                $skipped = @(Update-WinUtilSelections -flatJson @($key) -SkipUnknown)
                if ($skipped -notcontains $key) { $problems.Add("$key was not handed back by -SkipUnknown") }
            }
        }

        $checked | Should -BeGreaterThan 0
        $problems | Should -BeNullOrEmpty
    }

    It "files the crysisconfig checkboxes by membership, whatever their prefix" {
        # Before the rename seven of them were called WPFInstall*; after it they are WPFCrysis*
        $crysisConfigBoxes = @($script:configs.crysisconfig.PSObject.Properties | Where-Object { (Get-KaanEntryType $_.Value) -in @('', 'Checkbox') })
        $crysisConfigBoxes.Count | Should -BeGreaterThan 0

        Update-WinUtilSelections -flatJson @($crysisConfigBoxes.Name) -Replace

        @($sync.selectedCrysisConfigs).Count | Should -Be $crysisConfigBoxes.Count
        @($sync.selectedApps).Count | Should -Be 0
    }

    It "accepts both the WPFInstall* and the WPFCrysis* spelling of a crysisconfig checkbox" {
        $configs = @{
            crysisconfig          = [pscustomobject]@{
                WPFInstallNextDnsStrict = [pscustomobject]@{ Type = "Checkbox" }
                WPFCrysisNextDnsDoH     = [pscustomobject]@{ Type = "Checkbox" }
            }
            applicationsHashtable = @{ WPFInstallgit = [pscustomobject]@{ Content = "Git" } }
        }
        New-KaanEngineSync -Configs $configs | Out-Null

        Invoke-WPFSelectedCheckboxesUpdate -type "Add" -checkboxName "WPFInstallNextDnsStrict"
        Update-WinUtilSelections -flatJson @("WPFCrysisNextDnsDoH", "WPFInstallgit")

        @($sync.selectedCrysisConfigs) | Should -Be @("WPFInstallNextDnsStrict", "WPFCrysisNextDnsDoH")
        @($sync.selectedApps) | Should -Be @("WPFInstallgit")
    }

    It "never selects the crysistweaks metadata block" {
        $script:configs.crysistweaks.PSObject.Properties['_meta'] | Should -Not -BeNullOrEmpty
        Invoke-WPFSelectedCheckboxesUpdate -type "Add" -checkboxName "_meta"

        foreach ($listName in $script:listNames) {
            @($sync[$listName]) | Should -Not -Contain "_meta"
        }
        { Update-WinUtilSelections -flatJson @("_meta") } | Should -Throw "Unsupported selection key '_meta'."
    }

    It "files a Type Toggle entry as a toggle even when its name says WPFTweaks" {
        $toggleNamedAsTweak = @($script:configs.tweaks.PSObject.Properties | Where-Object { (Get-KaanEntryType $_.Value) -eq 'Toggle' -and $_.Name -notlike 'WPFToggle*' })
        if ($toggleNamedAsTweak.Count -eq 0) {
            Set-ItResult -Skipped -Because "every Type Toggle entry is named WPFToggle*"
            return
        }

        foreach ($entry in $toggleNamedAsTweak) {
            New-KaanEngineSync | Out-Null
            Invoke-WPFSelectedCheckboxesUpdate -type "Add" -checkboxName $entry.Name
            @($sync.selectedToggles) | Should -Be @($entry.Name)
            @($sync.selectedTweaks) | Should -Be @()
        }
    }

    It "stores an app once, under the catalog key, whichever spelling arrives" {
        $canonical = @($script:configs.applicationsHashtable.Keys | Sort-Object)[0]
        $bare = $canonical.Substring("WPFInstall".Length)

        Update-WinUtilSelections -flatJson @($bare, "WPFInstall$canonical", $canonical.ToUpperInvariant(), $canonical)

        @($sync.selectedApps) | Should -Be @($canonical)
    }

    It "resolves app keys on Turkish Windows, where I and i are different letters" {
        $original = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')

            # A culture-aware hashtable, which is what @{} builds on Windows PowerShell 5.1, cannot
            # find the upper-cased key here
            $cultureCatalog = [System.Collections.Hashtable]::new([System.StringComparer]::CurrentCultureIgnoreCase)
            foreach ($appKey in $script:configs.applicationsHashtable.Keys) { $cultureCatalog[$appKey] = $script:configs.applicationsHashtable[$appKey] }
            $candidate = @($cultureCatalog.Keys | Where-Object { $_.Substring(10) -cmatch 'i' } | Sort-Object)[0]
            $candidate | Should -Not -BeNullOrEmpty
            $upper = $candidate.ToUpperInvariant()
            $cultureCatalog.ContainsKey($upper) | Should -BeFalse -Because "the precondition is a culture-aware comparer that misses '$upper'"

            $configs = @{} + $script:configs
            $configs.applicationsHashtable = $cultureCatalog
            New-KaanEngineSync -Configs $configs | Out-Null

            Update-WinUtilSelections -flatJson @($upper)

            @($sync.selectedApps) | Should -Be @($candidate)
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $original
        }
    }
}

Describe "Presets from preset.json" {
    BeforeEach {
        New-KaanEngineSync | Out-Null
        Mock Reset-WPFCheckBoxes { }
        Mock Show-WinUtilMessage { }
        Mock Write-WinUtilLog { }
    }

    It "selects every entry of '<PresetName>' without an unknown key" -ForEach $script:presetCases {
        $keys = @($script:configs.preset.$PresetName)
        $keys.Count | Should -BeGreaterThan 0

        { Update-WinUtilSelections -flatJson $keys } | Should -Not -Throw

        $missing = @($keys | Where-Object { (Get-KaanListsContaining -Key (Resolve-WinUtilSelectionKey -Key $_).Key).Count -ne 1 })
        $missing | Should -BeNullOrEmpty

        # The headless path steps over unknown entries; a preset must not have any
        New-KaanEngineSync | Out-Null
        @(Update-WinUtilSelections -flatJson $keys -SkipUnknown) | Should -BeNullOrEmpty
    }

    It "applies '<PresetName>' from its GUI button without throwing" -ForEach $script:presetCases {
        $keys = @($script:configs.preset.$PresetName)
        $lists = @($keys | ForEach-Object { (Resolve-WinUtilSelectionKey -Key $_).List } | Sort-Object -Unique)
        $pattern = if ($lists.Count -eq 1 -and $lists[0] -eq 'selectedApps') { "WPFInstall*" } elseif ($lists.Count -eq 1 -and $lists[0] -eq 'selectedAppx') { "WPFAppx*" } else { "WPFTweak*" }

        { Invoke-WPFPresets $PresetName -checkboxfilterpattern $pattern } | Should -Not -Throw

        foreach ($key in $keys) {
            $resolved = Resolve-WinUtilSelectionKey -Key $key
            @($sync[$resolved.List]) | Should -Contain $resolved.Key
        }
        Should -Invoke -CommandName Reset-WPFCheckBoxes -Times 1 -Exactly
        Should -Invoke -CommandName Show-WinUtilMessage -Times 0 -Exactly
    }

    It "selects only its own tab's entries from a Crysis tab's preset button" {
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')
        $sync.selectedCrysisConfigs.Add('WPFCrysisPublicDoH')
        $sync.selectedCrysisTweaks.Add('WPFTweaksDisableCpuParking')

        Invoke-WPFCrysisPreset -Kind "Tweaks" -Preset "Minimal"

        $expected = @($script:configs.preset.Minimal | Where-Object { (Resolve-WinUtilSelectionKey -Key $_).List -eq 'selectedCrysisTweaks' })
        $expected.Count | Should -BeGreaterThan 0
        @($sync.selectedCrysisTweaks | Sort-Object) | Should -Be @($expected | Sort-Object)
        @($sync.selectedTweaks) | Should -Be @('WPFTweaksTelemetry')
        @($sync.selectedCrysisConfigs) | Should -Be @('WPFCrysisPublicDoH')
    }

    It "replaces the tweak family but keeps the app selection" {
        $presetName = @($script:configs.preset.PSObject.Properties | Where-Object { @($_.Value) -contains 'WPFTweaksTelemetry' })[0].Name
        $presetName | Should -Not -BeNullOrEmpty
        $app = @($script:configs.applicationsHashtable.Keys | Sort-Object)[0]
        $staleTweak = @($script:configs.tweaks.PSObject.Properties | Where-Object {
                (Get-KaanExpectedList -ConfigName 'tweaks' -Key $_.Name -Value $_.Value) -eq 'selectedTweaks' -and
                @($script:configs.preset.$presetName) -notcontains $_.Name
            })[0].Name
        $sync.selectedApps.Add($app)
        $sync.selectedTweaks.Add($staleTweak)

        Invoke-WPFPresets $presetName -checkboxfilterpattern "WPFTweak*"

        @($sync.selectedApps) | Should -Be @($app)
        @($sync.selectedTweaks) | Should -Not -Contain $staleTweak
        @($sync.selectedTweaks) | Should -Contain 'WPFTweaksTelemetry'
    }

    It "names every unknown key and keeps the current selection" {
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')
        $app = @($script:configs.applicationsHashtable.Keys | Sort-Object)[0]
        $sync.selectedApps.Add($app)

        { Invoke-WPFPresets -preset @($app, 'WPFInstallNoSuchApp', 'WPFTweaksNoSuchTweak') -imported $true -checkboxfilterpattern "WPFInstall*" } |
            Should -Throw "*WPFInstallNoSuchApp, WPFTweaksNoSuchTweak*"

        @($sync.selectedApps) | Should -Be @($app)
        @($sync.selectedTweaks) | Should -Be @('WPFTweaksTelemetry')
        Should -Invoke -CommandName Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Message -like "*WPFInstallNoSuchApp*" }
        Should -Invoke -CommandName Reset-WPFCheckBoxes -Times 0 -Exactly
    }

    It "refuses a preset name preset.json does not have" {
        { Invoke-WPFPresets "NoSuchPreset" -checkboxfilterpattern "WPFTweak*" } | Should -Throw "There is no preset called 'NoSuchPreset'."
        Should -Invoke -CommandName Show-WinUtilMessage -Times 1 -Exactly
    }

    It "clears only the app selection when the install selection is cleared" {
        $app = @($script:configs.applicationsHashtable.Keys | Sort-Object)[0]
        $sync.selectedApps.Add($app)
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')

        Invoke-WPFPresets -imported $true -checkboxfilterpattern "WPFInstall*"

        @($sync.selectedApps) | Should -Be @()
        @($sync.selectedTweaks) | Should -Be @('WPFTweaksTelemetry')
    }
}

Describe "Import and export" {
    BeforeEach {
        New-KaanEngineSync | Out-Null
        Mock Show-WinUtilMessage { }
        Mock Write-WinUtilLog { }
        Mock Write-Error { }
        Mock Set-Clipboard { }
    }

    It "round-trips one selection of every kind, CrysisTweaks and CrysisConfig included" {
        $picks = @(
            Get-KaanFirstSelectable -ConfigName 'applications'
            Get-KaanFirstSelectable -ConfigName 'tweaks'
            Get-KaanFirstSelectable -ConfigName 'feature'
            Get-KaanFirstSelectable -ConfigName 'appx'
            Get-KaanFirstSelectable -ConfigName 'crysistweaks'
            Get-KaanFirstSelectable -ConfigName 'crysisconfig'
        )
        $toggle = @($script:configs.tweaks.PSObject.Properties | Where-Object { (Get-KaanEntryType $_.Value) -eq 'Toggle' })[0].Name
        Update-WinUtilSelections -flatJson (@($picks.Key) + $toggle)

        $before = @{}
        foreach ($listName in $script:listNames) { $before[$listName] = @($sync[$listName]) }
        @($before.selectedCrysisTweaks).Count | Should -Be 1
        @($before.selectedCrysisConfigs).Count | Should -Be 1
        @($before.selectedToggles).Count | Should -Be 1

        $exportPath = Join-Path $TestDrive "kaan-selection.json"
        Invoke-WPFImpex -type "export" -Config $exportPath
        Test-Path -LiteralPath $exportPath | Should -BeTrue

        New-KaanEngineSync | Out-Null
        Invoke-WPFImpex -type "import" -Config $exportPath

        foreach ($listName in $script:listNames) {
            @($sync[$listName]) | Should -Be $before[$listName] -Because "$listName must survive the round trip"
        }
        Should -Invoke -CommandName Write-Error -Times 0 -Exactly
    }

    It "writes a JSON array even for a single selection" {
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')
        $exportPath = Join-Path $TestDrive "single.json"

        Invoke-WPFImpex -type "export" -Config $exportPath

        (Get-Content -LiteralPath $exportPath -Raw).Trim() | Should -Match '^\['
        $parsed = Get-Content -LiteralPath $exportPath -Raw | ConvertFrom-Json
        @($parsed | ForEach-Object { $_ }) | Should -Be @('WPFTweaksTelemetry')
    }

    It "copies a local KaanUtil command line, never the upstream one-liner" {
        $sync.KaanRoot = $TestDrive
        Set-Content -LiteralPath (Join-Path $TestDrive "Start-KaanUtil.ps1") -Value "# stand-in"
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')
        $exportPath = Join-Path $TestDrive "clip.json"

        Invoke-WPFImpex -type "export" -Config $exportPath

        Should -Invoke -CommandName Set-Clipboard -Times 1 -Exactly -ParameterFilter {
            $Value -like "*Start-KaanUtil.ps1*" -and $Value -like "*-Config*clip.json*" -and $Value -notmatch 'christitus|irm '
        }
        Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-WPFImpex.ps1") -Raw | Should -Not -Match 'christitus'
    }

    It "gives a URL import a timeout and says the internet is needed when it fails" {
        Mock Invoke-WebRequest { throw "offline" }

        { Invoke-WPFImpex -type "import" -Config "https://example.invalid/selection.json" -ThrowOnError } | Should -Throw "*internet gerekli*"

        Should -Invoke -CommandName Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $TimeoutSec -gt 0 -and $UseBasicParsing }
    }

    It "switches on only the toggles the imported file names" {
        $sync.Form = [pscustomobject]@{}
        Mock Reset-WPFCheckBoxes { }
        $toggle = @($script:configs.tweaks.PSObject.Properties | Where-Object { (Get-KaanEntryType $_.Value) -eq 'Toggle' })[0].Name
        $importPath = Join-Path $TestDrive "toggle.json"
        ConvertTo-Json -InputObject @('WPFTweaksTelemetry', $toggle) | Set-Content -LiteralPath $importPath

        Invoke-WPFImpex -type "import" -Config $importPath

        Should -Invoke -CommandName Reset-WPFCheckBoxes -Times 1 -Exactly -ParameterFilter {
            $doToggles -eq $true -and @($ToggleKeys) -contains $toggle -and @($ToggleKeys).Count -eq 1
        }
    }

    It "writes no file and leaves the clipboard alone in DryRun" {
        $sync.DryRun = $true
        $sync.KaanRoot = $TestDrive
        Set-Content -LiteralPath (Join-Path $TestDrive "Start-KaanUtil.ps1") -Value "# stand-in"
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')
        $exportPath = Join-Path $TestDrive "dryrun-export.json"

        Invoke-WPFImpex -type "export" -Config $exportPath

        Test-Path -LiteralPath $exportPath | Should -BeFalse
        Should -Invoke -CommandName Set-Clipboard -Times 0 -Exactly
        Should -Invoke -CommandName Write-WinUtilLog -Times 1 -Exactly -ParameterFilter { $Message -match '^\[DryRun\] ' -and $Message -like "*dryrun-export.json*" }
        Should -Invoke -CommandName Write-Error -Times 0 -Exactly
    }

    It "refuses a file with a non-string entry and keeps the current selection" {
        $app = @($script:configs.applicationsHashtable.Keys | Sort-Object)[0]
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')
        $importPath = Join-Path $TestDrive "nonstring.json"
        Set-Content -LiteralPath $importPath -Value "[`"$app`", 5, true, {`"a`":1}]"

        { Invoke-WPFImpex -type "import" -Config $importPath -ThrowOnError } | Should -Throw "*metin olmayan 3 oge*"

        @($sync.selectedApps) | Should -Be @()
        @($sync.selectedTweaks) | Should -Be @('WPFTweaksTelemetry')

        # The window says the same and that nothing changed
        Invoke-WPFImpex -type "import" -Config $importPath
        Should -Invoke -CommandName Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Message -like "*metin olmayan*" -and $Message -like "*degistirilmedi*" }
    }

    It "does not claim the selection is unchanged once the lists were replaced" {
        $sync.Form = [pscustomobject]@{}
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')
        $app = @($script:configs.applicationsHashtable.Keys | Sort-Object)[0]
        $toggle = @($script:configs.tweaks.PSObject.Properties | Where-Object { (Get-KaanEntryType $_.Value) -eq 'Toggle' })[0].Name
        Mock Initialize-WinUtilTabContent { throw "tab build failed" }
        Mock Reset-WPFCheckBoxes { }
        $importPath = Join-Path $TestDrive "late-failure.json"
        ConvertTo-Json -InputObject @($app, $toggle) | Set-Content -LiteralPath $importPath

        Invoke-WPFImpex -type "import" -Config $importPath

        @($sync.selectedApps) | Should -Be @($app)
        Should -Invoke -CommandName Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Message -like "*tab build failed*" -and $Message -notlike "*degistirilmedi*" }
        # The boxes are brought in line with the new lists, and no toggle is switched on
        Should -Invoke -CommandName Reset-WPFCheckBoxes -Times 1 -Exactly -ParameterFilter { $doToggles -eq $false -and @($ToggleKeys | Where-Object { $_ }).Count -eq 0 }
    }

    It "still says nothing changed when validation refuses the file" {
        $sync.Form = [pscustomobject]@{}
        $sync.selectedTweaks.Add('WPFTweaksTelemetry')
        Mock Reset-WPFCheckBoxes { }
        $importPath = Join-Path $TestDrive "unknown.json"
        ConvertTo-Json -InputObject @('WPFTweaksTelemetry', 'WPFTweaksNoSuchTweak') | Set-Content -LiteralPath $importPath

        Invoke-WPFImpex -type "import" -Config $importPath

        @($sync.selectedTweaks) | Should -Be @('WPFTweaksTelemetry')
        Should -Invoke -CommandName Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Message -like "*degistirilmedi*" -and $Message -like "*WPFTweaksNoSuchTweak*" }
        Should -Invoke -CommandName Reset-WPFCheckBoxes -Times 0 -Exactly
    }
}

Describe "Reset-WPFCheckBoxes and toggles" {
    BeforeEach {
        New-KaanEngineSync | Out-Null
        $script:events = [System.Collections.Generic.List[string]]::new()

        $script:toggleKey = @($script:configs.tweaks.PSObject.Properties | Where-Object { (Get-KaanEntryType $_.Value) -eq 'Toggle' -and $_.Name -notlike 'WPFToggle*' } | ForEach-Object { $_.Name })[0]
        if (-not $script:toggleKey) {
            $script:toggleKey = @($script:configs.tweaks.PSObject.Properties | Where-Object { (Get-KaanEntryType $_.Value) -eq 'Toggle' } | ForEach-Object { $_.Name })[0]
        }
        # Must differ from toggleKey: once every toggle is named WPFToggle*, the fallback above picks
        # a WPFToggle* key too, and the two fixtures would collide on one control.
        $script:namedToggleKey = @($script:configs.tweaks.PSObject.Properties | Where-Object { (Get-KaanEntryType $_.Value) -eq 'Toggle' -and $_.Name -like 'WPFToggle*' -and $_.Name -ne $script:toggleKey } | ForEach-Object { $_.Name })[0]
        $script:crysisConfigKey = (Get-KaanFirstSelectable -ConfigName 'crysisconfig').Key
        $script:crysisTweakKey = (Get-KaanFirstSelectable -ConfigName 'crysistweaks').Key

        function script:New-KaanTrackedCheckBox {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidAssignmentToAutomaticVariable', '', Justification = 'Mock mirrors target function parameter name (-Profile).')]
            param([string]$Name, [bool]$IsChecked)
            # Tag rather than Name: WPF refuses some catalog keys as element names
            $checkBox = [System.Windows.Controls.CheckBox]::new()
            $checkBox.Tag = $Name
            $checkBox.IsChecked = $IsChecked
            $checkBox.Add_Checked({ param($evtSender) $script:events.Add("on:$($evtSender.Tag)") })
            $checkBox.Add_Unchecked({ param($evtSender) $script:events.Add("off:$($evtSender.Tag)") })
            $sync[$Name] = $checkBox
            $checkBox
        }
    }

    It "leaves toggles and non-selection boxes alone when a tab is built" {
        # The toggle is on because the machine has it on; nothing selected it
        New-KaanTrackedCheckBox -Name $script:toggleKey -IsChecked $true | Out-Null
        # A toggle the selection names but the machine has off
        New-KaanTrackedCheckBox -Name $script:namedToggleKey -IsChecked $false | Out-Null
        $sync.selectedToggles.Add($script:namedToggleKey)
        # Not a selection at all
        New-KaanTrackedCheckBox -Name "WPFWin11ISOInjectDrivers" -IsChecked $true | Out-Null
        # Selections whose boxes were just built unchecked
        New-KaanTrackedCheckBox -Name "WPFTweaksTelemetry" -IsChecked $false | Out-Null
        $sync.selectedTweaks.Add("WPFTweaksTelemetry")
        New-KaanTrackedCheckBox -Name $script:crysisConfigKey -IsChecked $false | Out-Null
        $sync.selectedCrysisConfigs.Add($script:crysisConfigKey)
        New-KaanTrackedCheckBox -Name $script:crysisTweakKey -IsChecked $false | Out-Null
        $sync.selectedCrysisTweaks.Add($script:crysisTweakKey)

        # What Initialize-WinUtilTabContent calls after every tab build
        Reset-WPFCheckBoxes -doToggles $true

        $sync[$script:toggleKey].IsChecked | Should -BeTrue
        $sync[$script:namedToggleKey].IsChecked | Should -BeFalse
        $sync["WPFWin11ISOInjectDrivers"].IsChecked | Should -BeTrue
        $sync["WPFTweaksTelemetry"].IsChecked | Should -BeTrue
        $sync[$script:crysisConfigKey].IsChecked | Should -BeTrue
        $sync[$script:crysisTweakKey].IsChecked | Should -BeTrue
        @($script:events) | Should -Not -Contain "off:$($script:toggleKey)"
        @($script:events) | Should -Not -Contain "on:$($script:namedToggleKey)"
    }

    It "switches on the toggles an import names, once" {
        New-KaanTrackedCheckBox -Name $script:namedToggleKey -IsChecked $false | Out-Null
        New-KaanTrackedCheckBox -Name $script:toggleKey -IsChecked $true | Out-Null

        Reset-WPFCheckBoxes -doToggles $true -ToggleKeys @($script:namedToggleKey, $script:toggleKey)

        $sync[$script:namedToggleKey].IsChecked | Should -BeTrue
        @($script:events | Where-Object { $_ -eq "on:$($script:namedToggleKey)" }).Count | Should -Be 1
        # Already on: nothing to apply again
        @($script:events | Where-Object { $_ -like "*:$($script:toggleKey)" }).Count | Should -Be 0
    }

    It "only logs the toggles an import names in DryRun" {
        $sync.DryRun = $true
        Mock Write-WinUtilLog { }
        New-KaanTrackedCheckBox -Name $script:namedToggleKey -IsChecked $false | Out-Null

        Reset-WPFCheckBoxes -doToggles $true -ToggleKeys @($script:namedToggleKey)

        $sync[$script:namedToggleKey].IsChecked | Should -BeFalse
        @($script:events) | Should -BeNullOrEmpty
        Should -Invoke -CommandName Write-WinUtilLog -Times 1 -Exactly -ParameterFilter { $Message -match '^\[DryRun\] ' -and $Message -like "*$($script:namedToggleKey)*" }
    }

    It "applies no toggle when a DryRun import or preset names one" {
        # The toggle wired the way Invoke-WPFUIElements wires it: switching it on applies the tweak
        $sync.DryRun = $true
        $sync.Form = [pscustomobject]@{}
        $script:applied = [System.Collections.Generic.List[string]]::new()
        Mock Write-WinUtilLog { }
        Mock Show-WinUtilMessage { }
        $toggle = New-KaanTrackedCheckBox -Name $script:toggleKey -IsChecked $false
        $toggle.Add_Checked({ param($evtSender) $script:applied.Add([string]$evtSender.Tag) })
        $importPath = Join-Path $TestDrive "dryrun-toggle.json"
        ConvertTo-Json -InputObject @($script:toggleKey) | Set-Content -LiteralPath $importPath

        Invoke-WPFImpex -type "import" -Config $importPath -ThrowOnError
        Invoke-WPFPresets -preset @($script:toggleKey) -imported $true -checkboxfilterpattern "WPFTweak*"

        $toggle.IsChecked | Should -BeFalse
        @($script:applied) | Should -BeNullOrEmpty
        Should -Invoke -CommandName Write-WinUtilLog -Times 2 -Exactly -ParameterFilter { $Message -match '^\[DryRun\] ' -and $Message -like "*$($script:toggleKey)*" }

        # The same import without DryRun does switch it on
        $sync.DryRun = $false
        Invoke-WPFImpex -type "import" -Config $importPath -ThrowOnError
        $toggle.IsChecked | Should -BeTrue
        @($script:applied) | Should -Be @($script:toggleKey)
    }

    It "does not untick a CrysisConfig box when the app selection is reset" {
        New-KaanTrackedCheckBox -Name $script:crysisConfigKey -IsChecked $true | Out-Null
        $sync.selectedCrysisConfigs.Add($script:crysisConfigKey)

        Reset-WPFCheckBoxes -checkboxfilterpattern "WPFInstall*"
        Reset-WPFCheckBoxes -checkboxfilterpattern "**"

        $sync[$script:crysisConfigKey].IsChecked | Should -BeTrue
    }

    It "ticks an app box once for the doubled key an older build registered" {
        $app = @($script:configs.applicationsHashtable.Keys | Sort-Object)[0]
        New-KaanTrackedCheckBox -Name $app -IsChecked $false | Out-Null
        $sync.selectedApps.Add("WPFInstall$app")

        Reset-WPFCheckBoxes -checkboxfilterpattern "WPFInstall*"

        $sync[$app].IsChecked | Should -BeTrue
    }
}

Describe "Headless run of Crysis selections" {
    BeforeEach {
        New-KaanEngineSync | Out-Null
        $sync.LoggedErrors = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
        $sync.ActiveJob = $null

        Mock Write-WinUtilLog { if ($Level -eq "ERROR") { $null = $sync.LoggedErrors.Add($Message) } }
        Mock Write-WinUtilTimingSummary { }
        Mock Start-WinUtilJob { & $ScriptBlock @Parameters }
        Mock Step-WinUtilJob { }
        Mock Write-WinUtilErrorRecord { $null = $sync.LoggedErrors.Add($Context) }
        Mock Invoke-KaanCrysisTweak { $true }
        Mock Invoke-KaanCrysisConfigAction { $true }
    }

    It "runs the CrysisTweaks and CrysisConfig selections a preset made" {
        $keys = @($script:configs.preset.Advanced)
        Update-WinUtilSelections -flatJson $keys

        $summary = Invoke-WinUtilAutoRun

        $crysisTweaks = @($sync.selectedCrysisTweaks)
        $crysisConfigs = @($sync.selectedCrysisConfigs)
        $crysisTweaks.Count | Should -BeGreaterThan 0
        $crysisConfigs.Count | Should -BeGreaterThan 0
        # What the shared plan keeps: conflicting registry writers and irreversible entries are
        # left out of an unattended run
        $planned = {
            param($Keys, $Component)
            $plan = Get-KaanSelectionPlan -SelectedKeys $Keys -Component $Component
            @(@($plan.Ordered) | Where-Object { @($plan.Irreversible) -notcontains $_ })
        }
        $tweakRuns = @(& $planned $crysisTweaks 'CrysisTweaks')
        $configRuns = @(& $planned $crysisConfigs 'CrysisConfig')
        $tweakRuns.Count | Should -BeGreaterThan 0
        Should -Invoke -CommandName Invoke-KaanCrysisTweak -Times $tweakRuns.Count -Exactly
        Should -Invoke -CommandName Invoke-KaanCrysisConfigAction -Times $configRuns.Count -Exactly
        @($summary.Steps.Name) | Should -Contain "CrysisTweaks"
        @($summary.Steps.Name) | Should -Contain "CrysisConfig"
        $summary.Failed | Should -Be 0
    }

    It "passes DryRun on to every Crysis entry" {
        $sync.DryRun = $true
        $crysisTweak = (Get-KaanFirstSelectable -ConfigName 'crysistweaks').Key
        $crysisConfig = (Get-KaanFirstSelectable -ConfigName 'crysisconfig').Key
        Update-WinUtilSelections -flatJson @($crysisTweak, $crysisConfig)

        Invoke-WinUtilAutoRun | Out-Null

        Should -Invoke -CommandName Invoke-KaanCrysisTweak -Times 1 -Exactly -ParameterFilter { $TweakKey -eq $crysisTweak -and $DryRun }
        Should -Invoke -CommandName Invoke-KaanCrysisConfigAction -Times 1 -Exactly -ParameterFilter { $ActionKey -eq $crysisConfig -and $DryRun }
    }

    It "counts a Crysis entry that reports failure against the run" {
        Mock Invoke-KaanCrysisConfigAction { $false }
        Update-WinUtilSelections -flatJson @((Get-KaanFirstSelectable -ConfigName 'crysisconfig').Key)

        $summary = Invoke-WinUtilAutoRun

        $summary.Failed | Should -Be 1
    }
}
