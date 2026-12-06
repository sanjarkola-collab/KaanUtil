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
}
