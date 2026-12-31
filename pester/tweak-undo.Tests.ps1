#===========================================================================
# Tests - tweaks.json one-way effects: WindowsAI undo, Widget reinstall, NewOutlook original value
#===========================================================================
# The WindowsAI scripts run for real here, with every system cmdlet mocked and the state file
# redirected into TestDrive; nothing touches the machine.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:tweaks = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
}

Describe "tweaks.json entries with one-way effects" {
    It "gives every tweak that removes AppX packages or changes services an UndoScript or an explicit irreversibility note" {
        $gaps = foreach ($entry in $script:tweaks.PSObject.Properties) {
            $invoke = @($entry.Value.InvokeScript) -join "`n"
            if ($invoke -notmatch 'Remove-AppxPackage|Remove-AppxProvisionedPackage|Set-Service|Stop-Service|Disable-WindowsOptionalFeature|Disable-ScheduledTask') { continue }
            $hasUndo = [bool]$entry.Value.UndoScript
            $statesIrreversible = [string]$entry.Value.Description -match '(?i)geri al[i\u0131]namaz'
            if (-not $hasUndo -and -not $statesIrreversible) { $entry.Name }
        }
        $gaps | Should -BeNullOrEmpty
    }

    It "uses a safe policy-only TaskbarDa toggle without removing WebExperience or running winget" {
        $reg = @($script:tweaks.WPFTweaksWidget.registry)
        $reg.Count | Should -BeGreaterThan 0
        @($reg | Where-Object { $_.Name -eq 'TaskbarDa' -and $_.Value -eq '0' -and $_.OriginalValue -eq '1' }).Count | Should -Be 1
        @($script:tweaks.WPFTweaksWidget.InvokeScript) | Should -BeNullOrEmpty
        @($script:tweaks.WPFTweaksWidget.UndoScript) | Should -BeNullOrEmpty
    }

    It "removes DoNewOutlookAutoMigration on undo, because the policy does not exist by default" {
        $entry = @($script:tweaks.WPFToggleNewOutlook.registry | Where-Object { $_.Name -eq 'DoNewOutlookAutoMigration' })
        $entry.Count | Should -Be 1
        $entry[0].OriginalValue | Should -Be '<RemoveEntry>'
        $entry[0].Value | Should -Be '0'
    }
}

Describe "Undo values that match stock Windows" {
    BeforeAll {
        $script:tweaksConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:crysisTweaksConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    It "excludes SharedAccess from WPFTweaksServices to preserve Internet Connection Sharing" {
        $service = @($script:tweaksConfig.PSObject.Properties | ForEach-Object { @($_.Value.service) } | Where-Object { $_.Name -eq 'SharedAccess' })
        $service | Should -BeNullOrEmpty
    }

    It "writes the Control Panel mouse, keyboard and StickyKeys values as REG_SZ, as Windows keeps them" {
        $items = @($script:tweaksConfig.PSObject.Properties | ForEach-Object { @($_.Value.registry) } |
            Where-Object { $_.Path -match '^HKCU:\\Control Panel\\(Mouse|Keyboard|Accessibility\\StickyKeys)$' -and $_.Name -in @('MouseSpeed', 'MouseThreshold1', 'MouseThreshold2', 'KeyboardDelay', 'Flags') })
        $items.Count | Should -Be 5
        @($items | Where-Object { $_.Type -ne 'String' } | ForEach-Object { $_.Name }) | Should -BeNullOrEmpty
    }

    It "removes HwSchMode on undo instead of switching hardware GPU scheduling off" {
        $entry = @($script:crysisTweaksConfig.PSObject.Properties | ForEach-Object { @($_.Value.registry) } | Where-Object { $_.Name -eq 'HwSchMode' })
        $entry.Count | Should -Be 1
        $entry[0].OriginalValue | Should -Be '<RemoveEntry>'
    }
}
