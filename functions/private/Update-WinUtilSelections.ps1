function Get-WinUtilSelectionIndex {
    <#
    .SYNOPSIS
        Returns the lookup that maps every selectable key to its selection list

    .DESCRIPTION
        Built from config membership, never from the key's prefix: the crysisconfig entries named
        WPFInstall* are CrysisConfig selections, not apps, and WPFTweaksDisableLockscreen is a
        toggle. Every lookup is OrdinalIgnoreCase, because the default @{} comparer follows the
        current culture and on Turkish Windows 'I' and 'i' are different letters.

        Apps are indexed under their canonical 'WPFInstall<key>' spelling and also answer to the
        bare key and to the doubled 'WPFInstallWPFInstall<key>' form older builds registered and
        exported.

        Cached per runspace and rebuilt whenever a config object is replaced or a catalog
        hashtable changes size, so a fresh $sync (tests, a reloaded config) never sees stale
        entries.
    #>

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $configs = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) {
        $syncRef['configs']
    } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['configs']) {
        $syncRef.configs
    } else {
        $null
    }

    $sourceNames = @('crysistweaks', 'crysisconfig', 'tweaks', 'feature', 'appxHashtable', 'appx', 'applicationsHashtable', 'applications')
    $sources = @(foreach ($sourceName in $sourceNames) {
        if ($null -eq $configs) {
            $null
        } elseif ($configs -is [System.Collections.IDictionary]) {
            $configs[$sourceName]
        } elseif ($null -ne $configs.PSObject.Properties[$sourceName]) {
            $configs.$sourceName
        } else {
            $null
        }
    })
    $counts = @(foreach ($source in $sources) { if ($source -is [System.Collections.IDictionary]) { $source.Count } else { -1 } })

    $cached = if (Test-Path 'variable:script:WinUtilSelectionIndexCache') { $script:WinUtilSelectionIndexCache } else { $null }
    if ($null -ne $cached) {
        $isCurrent = $true
        for ($i = 0; $i -lt $sources.Count; $i++) {
            if (-not [object]::ReferenceEquals($cached.Sources[$i], $sources[$i]) -or $cached.Counts[$i] -ne $counts[$i]) {
                $isCurrent = $false
                break
            }
        }
        if ($isCurrent) {
            return $cached
        }
    }

    $sourceOf = @{}
    for ($i = 0; $i -lt $sourceNames.Count; $i++) {
        $sourceOf[$sourceNames[$i]] = $sources[$i]
    }

    $ordinal = [System.StringComparison]::OrdinalIgnoreCase
    $comparer = [System.StringComparer]::OrdinalIgnoreCase
    $index = [pscustomobject]@{
        Sources  = $sources
        Counts   = $counts
        # alias -> selection list name
        ListOf   = [System.Collections.Generic.Dictionary[string, string]]::new($comparer)
        # alias -> the key the catalog, the controls and the runners use
        KeyOf    = [System.Collections.Generic.Dictionary[string, string]]::new($comparer)
        # entries that exist but are not selections (buttons, comboboxes, metadata)
        Rejected = [System.Collections.Generic.HashSet[string]]::new($comparer)
    }

    # Config files arrive as PSCustomObjects, the catalogs as hashtables; both become one list
    $entriesOf = {
        param($Container)
        $entries = [System.Collections.Generic.List[System.Collections.DictionaryEntry]]::new()
        if ($Container -is [System.Collections.IDictionary]) {
            foreach ($entryKey in @($Container.Keys)) {
                $entries.Add([System.Collections.DictionaryEntry]::new([string]$entryKey, $Container[$entryKey]))
            }
        } elseif ($null -ne $Container) {
            foreach ($property in $Container.PSObject.Properties) {
                $entries.Add([System.Collections.DictionaryEntry]::new([string]$property.Name, $property.Value))
            }
        }
        return , $entries
    }

    foreach ($source in @(
            @{ Name = 'crysistweaks'; List = 'selectedCrysisTweaks' },
            @{ Name = 'crysisconfig'; List = 'selectedCrysisConfigs' },
            @{ Name = 'tweaks'; List = 'selectedTweaks' },
            @{ Name = 'feature'; List = 'selectedFeatures' }
        )) {
        foreach ($entry in (& $entriesOf $sourceOf[$source.Name])) {
            $name = [string]$entry.Key
            $value = $entry.Value
            $type = if ($value -is [System.Collections.IDictionary]) {
                [string]$value['Type']
            } elseif ($null -ne $value -and $null -ne $value.PSObject.Properties['Type']) {
                [string]$value.PSObject.Properties['Type'].Value
            } else {
                ''
            }

            $list = $null
            if ($name.StartsWith('_', [System.StringComparison]::Ordinal)) {
                $list = $null
            } elseif ($source.Name -eq 'tweaks' -and [string]::Equals($type, 'Toggle', $ordinal)) {
                # Type decides, not the name: WPFTweaksDisableLockscreen is a toggle
                $list = 'selectedToggles'
            } elseif ([string]::IsNullOrEmpty($type) -or [string]::Equals($type, 'Checkbox', $ordinal)) {
                # A missing Type means a checkbox, the only other kind a user can select
                $list = $source.List
                if ($source.Name -eq 'tweaks' -and $name.StartsWith('WPFToggle', $ordinal)) {
                    $list = 'selectedToggles'
                }
            }

            if (-not $list) {
                [void]$index.Rejected.Add($name)
            } elseif (-not $index.ListOf.ContainsKey($name)) {
                $index.ListOf[$name] = $list
                $index.KeyOf[$name] = $name
            }
        }
    }

    $appxSource = $sourceOf['appxHashtable']
    if ($null -eq $appxSource) { $appxSource = $sourceOf['appx'] }
    foreach ($entry in (& $entriesOf $appxSource)) {
        $name = [string]$entry.Key
        if (-not $index.ListOf.ContainsKey($name)) {
            $index.ListOf[$name] = 'selectedAppx'
            $index.KeyOf[$name] = $name
        }
    }

    $appSource = $sourceOf['applicationsHashtable']
    if ($null -eq $appSource) { $appSource = $sourceOf['applications'] }
    $appPrefix = 'WPFInstall'
    foreach ($entry in (& $entriesOf $appSource)) {
        $bare = [string]$entry.Key
        while ($bare.Length -gt $appPrefix.Length -and $bare.StartsWith($appPrefix, $ordinal)) {
            $bare = $bare.Substring($appPrefix.Length)
        }
        $canonical = $appPrefix + $bare
        foreach ($alias in @($canonical, $bare, ($appPrefix + $canonical))) {
            if (-not $index.ListOf.ContainsKey($alias)) {
                $index.ListOf[$alias] = 'selectedApps'
                $index.KeyOf[$alias] = $canonical
            }
        }
    }

    $script:WinUtilSelectionIndexCache = $index
    return $index
}

function Resolve-WinUtilSelectionKey {
    <#
    .SYNOPSIS
        Says which selection list a key belongs to and how the catalog spells it

    .OUTPUTS
        An object with Key (the canonical key, or the input when unresolved), List (the
        selection list name, or $null) and Reason ($null when resolved, 'Unknown' for a key that
        looks like an entry but is not in this version, 'Unsupported' for anything else,
        including buttons and other entries that cannot be selected).
    #>
    param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$Key
    )

    $trimmed = if ($null -eq $Key) { '' } else { $Key.Trim() }
    $index = Get-WinUtilSelectionIndex

    $list = $null
    if ($trimmed -and $index.ListOf.TryGetValue($trimmed, [ref]$list)) {
        return [pscustomobject]@{ Key = $index.KeyOf[$trimmed]; List = $list; Reason = $null }
    }

    $reason = 'Unsupported'
    if ($trimmed -and -not $index.Rejected.Contains($trimmed)) {
        foreach ($family in @('WPFInstall', 'WPFTweaks', 'WPFToggle', 'WPFFeature', 'WPFAppx', 'WPFCrysis')) {
            if ($trimmed.StartsWith($family, [System.StringComparison]::OrdinalIgnoreCase)) {
                $reason = 'Unknown'
                break
            }
        }
    }

    return [pscustomobject]@{ Key = $trimmed; List = $null; Reason = $reason }
}

function Update-WinUtilSelections {
    <#
    .SYNOPSIS
        Puts a flat list of keys (a preset, an imported file) into the selection lists

    .DESCRIPTION
        Every key is validated before any list changes, so a bad key leaves the current
        selection as it was. Without -SkipUnknown the first bad key throws; with it, bad keys are
        written to the output and the rest is applied (the headless path).

        -Replace replaces every list except selectedToggles: toggles mirror switches that are
        live on the machine, and an import can switch one on but never off. -ReplaceLists
        replaces only the named lists and adds to the rest.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [AllowNull()]
        [string[]]$flatJson,

        [switch]$Replace,

        [string[]]$ReplaceLists = @(),

        [switch]$SkipUnknown
    )

    $sync = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    if ($null -eq $sync) { return }

    $listNames = @('selectedApps', 'selectedTweaks', 'selectedToggles', 'selectedFeatures', 'selectedAppx', 'selectedCrysisTweaks', 'selectedCrysisConfigs')
    $nextSelections = @{}
    foreach ($listName in $listNames) {
        $nextSelections[$listName] = [System.Collections.Generic.List[string]]::new()
    }

    $validSelectionCount = 0
    foreach ($cbkey in @($flatJson)) {
        if ([string]::IsNullOrWhiteSpace($cbkey)) {
            continue
        }

        $resolved = Resolve-WinUtilSelectionKey -Key $cbkey
        if (-not $resolved.List) {
            if ($SkipUnknown) {
                $cbkey
                continue
            }
            throw "$($resolved.Reason) selection key '$cbkey'."
        }

        if (-not $nextSelections[$resolved.List].Contains($resolved.Key)) {
            $nextSelections[$resolved.List].Add($resolved.Key)
            $validSelectionCount++
        }
    }

    if ($SkipUnknown -and $validSelectionCount -eq 0) {
        return
    }

    foreach ($listName in $listNames) {
        $replaceThis = ($Replace -and $listName -ne 'selectedToggles')
        foreach ($requestedList in @($ReplaceLists)) {
            if ([string]::Equals($requestedList, $listName, [System.StringComparison]::OrdinalIgnoreCase)) {
                $replaceThis = $true
            }
        }

        if ($replaceThis) {
            $sync[$listName] = $nextSelections[$listName]
            continue
        }

        if ($nextSelections[$listName].Count -eq 0) {
            continue
        }

        if ($null -eq $sync[$listName]) {
            $sync[$listName] = [System.Collections.Generic.List[string]]::new()
        }

        # Appending, so the same entry can already be there: a preset and a config that both
        # name it would otherwise select it twice
        $existing = [System.Collections.Generic.HashSet[string]]::new([string[]]@($sync[$listName]), [System.StringComparer]::OrdinalIgnoreCase)
        foreach ($cbkey in $nextSelections[$listName]) {
            if ($existing.Add($cbkey)) {
                [void]$sync[$listName].Add($cbkey)
            }
        }
    }
}
