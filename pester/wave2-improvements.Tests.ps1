Describe "Wave 2 Improvements & Verified Tweaks" {
    BeforeAll {
        $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
        $script:tweaksJson = Get-Content (Join-Path $script:repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        $script:legacyMap = Get-KaanLegacyKeyMap
    }

    Context "Storage Sense Safe Policy (WPFTweaksStorageSense)" {
        It "exists with safe reversible policy and keeps Downloads untouched (32=0)" {
            $entry = $script:tweaksJson.WPFTweaksStorageSense
            $entry | Should -Not -BeNullOrEmpty
            $entry.Risk | Should -Be "safe"
            $entry.Reversible | Should -BeTrue

            $byName = @{}
            foreach ($r in $entry.registry) { $byName[$r.Name] = $r }
            $byName['01'].Value | Should -Be "1"
            $byName['04'].Value | Should -Be "1"
            $byName['08'].Value | Should -Be "1"
            $byName['256'].Value | Should -Be "30"
            $byName['32'].Value | Should -Be "0"
            $byName['2048'].Value | Should -Be "30"

            foreach ($r in $entry.registry) {
                $r.OriginalValue | Should -Not -BeNullOrEmpty
                $r.OriginalValue | Should -Not -Be $r.Value
            }
        }
    }

    Context "Independent File Explorer & Snap Assist Tweaks" {
        It "provides independent WPFToggleHideExplorerHome and WPFToggleHideExplorerGallery toggles" {
            $homeEntry = $script:tweaksJson.WPFToggleHideExplorerHome
            $galleryEntry = $script:tweaksJson.WPFToggleHideExplorerGallery
            $launchEntry = $script:tweaksJson.WPFTweaksExplorerLaunchToThisPC

            $homeEntry | Should -Not -BeNullOrEmpty
            $homeEntry.Type | Should -Be "Toggle"
            $homeEntry.MinBuild | Should -Be 22621
            $homeEntry.registry[0].Path | Should -Match 'f874310e-b6b7-47dc-bc84-b9e6b38f5903'
            $homeEntry.registry[0].Value | Should -Be "0"

            $galleryEntry | Should -Not -BeNullOrEmpty
            $galleryEntry.Type | Should -Be "Toggle"
            $galleryEntry.MinBuild | Should -Be 22621
            $galleryEntry.registry[0].Path | Should -Match 'e88865ea-0e1c-4e20-9aa6-edcd0212c87c'
            $galleryEntry.registry[0].Value | Should -Be "0"

            $launchEntry | Should -Not -BeNullOrEmpty
            $launchEntry.registry[0].Name | Should -Be "LaunchTo"
            $launchEntry.registry[0].Value | Should -Be "1"
        }

        It "provides WPFToggleSnapAssistFlyout for Win11 Maximize hover flyout" {
            $snapFlyout = $script:tweaksJson.WPFToggleSnapAssistFlyout
            $snapFlyout | Should -Not -BeNullOrEmpty
            $snapFlyout.Type | Should -Be "Toggle"
            $snapFlyout.MinBuild | Should -Be 22000
            $snapFlyout.registry[0].Name | Should -Be "EnableSnapAssistFlyout"
            $snapFlyout.registry[0].Value | Should -Be "1"
            $snapFlyout.registry[0].OriginalValue | Should -Be "0"
        }

        It "provides 4-mode WPFTaskbarSearchMode combobox" {
            $search = $script:tweaksJson.WPFTaskbarSearchMode
            $search | Should -Not -BeNullOrEmpty
            $search.Type | Should -Be "Combobox"
            $search.ComboItems | Should -Be "Gizli|Yalnizca Simge|Simge ve Etiket|Arama Kutusu"
            $vals = $search.registry[0].Values
            $vals.'Gizli' | Should -Be "0"
            $vals.'Yalnizca Simge' | Should -Be "1"
            $vals.'Simge ve Etiket' | Should -Be "2"
            $vals.'Arama Kutusu' | Should -Be "3"
        }
    }

    Context "Legacy Key Compatibility" {
        It "maps WPFToggleTaskbarSearch to WPFTaskbarSearchMode" {
            $script:legacyMap.ContainsKey('WPFToggleTaskbarSearch') | Should -BeTrue
            $mapped = $script:legacyMap['WPFToggleTaskbarSearch']
            $mapped.Keys | Should -Be @('WPFTaskbarSearchMode')
            $mapped.State | Should -Be 'Yalnizca Simge'
            $mapped.UndoState | Should -Be 'Gizli'
        }

        It "maps WPFTweaksRemoveHomeAndGallery to the three split owners" {
            $script:legacyMap.ContainsKey('WPFTweaksRemoveHomeAndGallery') | Should -BeTrue
            $mapped = $script:legacyMap['WPFTweaksRemoveHomeAndGallery']
            $mapped.Keys | Should -Be @('WPFToggleHideExplorerHome', 'WPFToggleHideExplorerGallery', 'WPFTweaksExplorerLaunchToThisPC')
        }
    }

    Context "UI Polish & Shortcuts" {
        It "handles Escape for popups, Ctrl+0 for font reset, and Turkish offline tooltip" {
            $uiPath = Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1"
            $uiText = Get-Content -LiteralPath $uiPath -Raw -Encoding UTF8
            $uiText | Should -Match 'anyPopupOpen'
            $uiText | Should -Match '"D0",\s*"NumPad0"'
            $uiText | Should -Not -Match 'Internet connection required for installing applications'
        }
    }

    Context "Behavioral DryRun & STA WPF Binding" {
        It "applies and undoes all Wave 2 tweaks and legacy split/combo keys in DryRun" {
            . (Join-Path $script:repoRoot "functions\public\Invoke-KaanTweak.ps1")
            . (Join-Path $script:repoRoot "functions\public\Undo-KaanTweak.ps1")
            . (Join-Path $script:repoRoot "functions\private\Resolve-KaanTweakId.ps1")
            . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
            . (Join-Path $script:repoRoot "functions\private\Invoke-KaanTweakScript.ps1")
            . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistry.ps1")
            . (Join-Path $script:repoRoot "functions\private\Set-KaanComboTweakState.ps1")
            . (Join-Path $script:repoRoot "functions\private\Set-WinUtilRegistryComboState.ps1")
            . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")
            . (Join-Path $script:repoRoot "functions\private\Set-WinUtilRegistry.ps1")
            . (Join-Path $script:repoRoot "functions\private\Write-WinUtilLog.ps1")

            function script:Write-KaanUiLog { param($Level, $Component, $Message) [void]$Level; [void]$Component; [void]$Message }
            Set-Variable -Name sync -Scope Global -Value ([hashtable]::Synchronized(@{
                DryRun  = $true
                configs = [pscustomobject]@{ tweaks = $script:tweaksJson }
            }))
            try {
                foreach ($id in @(
                    'WPFTweaksStorageSense',
                    'WPFToggleHideExplorerHome',
                    'WPFToggleHideExplorerGallery',
                    'WPFTweaksExplorerLaunchToThisPC',
                    'WPFToggleSnapAssistFlyout',
                    'WPFToggleTaskbarSearch',
                    'WPFTweaksRemoveHomeAndGallery'
                )) {
                    (Invoke-KaanTweak -TweakId $id -DryRun) | Should -BeTrue -Because "$id should apply in DryRun"
                    (Undo-KaanTweak -TweakId $id -DryRun) | Should -BeTrue -Because "$id should undo in DryRun"
                }
            } finally {
                Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            }
        }

        It "builds Wave 2 controls and 4-item WPFTaskbarSearchMode ComboBox in STA WPF" {
            $runspace = [runspacefactory]::CreateRunspace()
            $runspace.ApartmentState = "STA"
            $runspace.ThreadOptions = "ReuseThread"
            $runspace.Open()
            $shell = [powershell]::Create()
            $shell.Runspace = $runspace
            try {
                [void]$shell.AddScript({
                    param($RepoRoot)
                    $ErrorActionPreference = 'Stop'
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
                    $sync.configs = @{ tweaks = ([IO.File]::ReadAllText((Join-Path $RepoRoot "config\tweaks.json"), [Text.Encoding]::UTF8) | ConvertFrom-Json) }
                    $sync.Buttons = [System.Collections.Generic.List[PSObject]]::new()
                    $sync.selectedTweaks = [System.Collections.Generic.List[string]]::new()
                    $sync.ActiveJob = $null
                    foreach ($dir in @("private", "public")) {
                        Get-ChildItem -Path (Join-Path $RepoRoot "functions\$dir") -Filter "*.ps1" | ForEach-Object { . $_.FullName }
                    }
                    function Write-WinUtilLog { param($Message, $Level, $Component) [void]$Message; [void]$Level; [void]$Component }
                    Invoke-WPFUIElements -configVariable $sync.configs.tweaks -targetGridName "tweakspanel" -columncount 2
                    $cb = $sync["WPFTaskbarSearchMode"]
                    [pscustomobject]@{
                        HasStorageSense    = ($null -ne $sync["WPFTweaksStorageSense"])
                        HasExplorerHome    = ($null -ne $sync["WPFToggleHideExplorerHome"])
                        HasExplorerGallery = ($null -ne $sync["WPFToggleHideExplorerGallery"])
                        HasLaunchToThisPC  = ($null -ne $sync["WPFTweaksExplorerLaunchToThisPC"])
                        HasSnapFlyout      = ($null -ne $sync["WPFToggleSnapAssistFlyout"])
                        ComboType          = if ($cb) { $cb.GetType().Name } else { "MISSING" }
                        ComboCount         = if ($cb) { $cb.Items.Count } else { 0 }
                    }
                }).AddArgument($script:repoRoot)
                $res = $shell.Invoke() | Select-Object -Last 1
                $shell.HadErrors | Should -BeFalse
                $res.HasStorageSense | Should -BeTrue
                $res.HasExplorerHome | Should -BeTrue
                $res.HasExplorerGallery | Should -BeTrue
                $res.HasLaunchToThisPC | Should -BeTrue
                $res.HasSnapFlyout | Should -BeTrue
                $res.ComboType | Should -Be "ComboBox"
                $res.ComboCount | Should -Be 4
            } finally {
                $shell.Dispose()
                $runspace.Close()
                $runspace.Dispose()
            }
        }
    }
}
