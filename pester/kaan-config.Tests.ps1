#===========================================================================
# Tests - KaanUtil config ownership, presets and handler wiring
#===========================================================================
#
# Guards the "one owner per setting" rule and the wiring between config/*.json and the
# functions that apply it. Everything runs against the real config files; the DryRun checks
# mock every command that could change the machine and assert it was never called.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:configRoot = Join-Path $script:repoRoot "config"

    function script:Read-KaanConfigFile {
        param([string]$Name)
        Get-Content -LiteralPath (Join-Path $script:configRoot "$Name.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    $script:configs = @{}
    foreach ($file in Get-ChildItem -LiteralPath $script:configRoot -Filter "*.json") {
        $script:configs[$file.BaseName] = Read-KaanConfigFile -Name $file.BaseName
    }
    if ($script:configs.ContainsKey('kaanconfig') -and -not $script:configs.ContainsKey('crysisconfig')) { $script:configs['crysisconfig'] = $script:configs['kaanconfig'] }
    if ($script:configs.ContainsKey('kaantweaks') -and -not $script:configs.ContainsKey('crysistweaks')) { $script:configs['crysistweaks'] = $script:configs['kaantweaks'] }

    function script:ConvertTo-KaanRegistryTarget {
        # Normalises a registry path + value name so HKLM:\X, HKEY_LOCAL_MACHINE\x and
        # Registry::HKLM\X all compare equal. Culture-free: ToLowerInvariant, never ToLower.
        param([string]$Path, [string]$Name)

        $text = ([string]$Path).Trim() -replace '^(?i)Microsoft\.PowerShell\.Core\\Registry::', '' -replace '^(?i)Registry::', ''
        $hiveMatch = [regex]::Match($text, '^(?<hive>[A-Za-z_]+):?\\(?<rest>.*)$')
        $hive = ''
        $rest = $text
        if ($hiveMatch.Success) {
            $hive = $hiveMatch.Groups['hive'].Value.ToUpperInvariant()
            $rest = $hiveMatch.Groups['rest'].Value
        }
        $hiveAliases = @{
            'HKEY_LOCAL_MACHINE'  = 'HKLM'
            'HKEY_CURRENT_USER'   = 'HKCU'
            'HKEY_USERS'          = 'HKU'
            'HKEY_CLASSES_ROOT'   = 'HKCR'
            'HKEY_CURRENT_CONFIG' = 'HKCC'
        }
        if ($hiveAliases.ContainsKey($hive)) { $hive = $hiveAliases[$hive] }
        $rest = ($rest -replace '\\+', '\').Trim('\').ToLowerInvariant()
        return ('{0}\{1}|{2}' -f $hive, $rest, ([string]$Name).ToLowerInvariant())
    }

    function script:Get-KaanRegistryWriters {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        # Every registry value a config file writes, with the entry that owns it.
        $writers = [System.Collections.Generic.List[object]]::new()
        foreach ($source in @('tweaks', 'crysistweaks', 'security')) {
            foreach ($entry in $script:configs[$source].PSObject.Properties) {
                if ($entry.Name.StartsWith('_')) { continue }
                if ($null -eq $entry.Value -or $null -eq $entry.Value.PSObject.Properties['registry']) { continue }
                $group = [string]$entry.Value.ExclusiveGroup
                foreach ($item in @($entry.Value.registry)) {
                    if ($null -eq $item) { continue }
                    $writers.Add([pscustomobject]@{
                        Owner  = "$source/$($entry.Name)"
                        Target = ConvertTo-KaanRegistryTarget -Path $item.Path -Name $item.Name
                        ExclusiveGroup = $group
                        Item   = $item
                        Type   = [string]$entry.Value.Type
                    })
                }
            }
        }
        return , $writers
    }

    function script:Get-KaanSwitchLabels {
        # String labels of the switch over $<Variable> inside a function (the dispatch table).
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
        param([string]$RelativePath, [string]$FunctionName, [string]$Variable); $null = $Variable;

        $tokens = $null
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot $RelativePath), [ref]$tokens, [ref]$parseErrors)
        if (@($parseErrors).Count -gt 0) { throw ($parseErrors | Out-String) }

        $function = $ast.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $FunctionName
            }, $true)
        if ($null -eq $function) { throw "$FunctionName not found in $RelativePath" }

        $switches = $function.Body.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.SwitchStatementAst] -and
                $node.Condition.Extent.Text -match ('^\(?\$' + [regex]::Escape($Variable) + '\)?$')
            }, $true)
        foreach ($switchAst in $switches) {
            foreach ($clause in $switchAst.Clauses) {
                if ($clause.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    $clause.Item1.Value
                }
            }
        }
    }

    function script:Get-KaanSelectableKeys {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        # Mirrors Get-WinUtilSelectionIndex: checkboxes (no Type or Type Checkbox) and toggles
        # can be selected; buttons, comboboxes and '_' metadata cannot.
        $keys = [System.Collections.Generic.List[string]]::new()
        foreach ($source in @('tweaks', 'crysistweaks', 'crysisconfig', 'feature')) {
            foreach ($entry in $script:configs[$source].PSObject.Properties) {
                if ($entry.Name.StartsWith('_')) { continue }
                $type = [string]$entry.Value.Type
                if ([string]::IsNullOrEmpty($type) -or $type -eq 'Checkbox' -or ($source -eq 'tweaks' -and $type -eq 'Toggle')) {
                    $keys.Add($entry.Name)
                }
            }
        }
        foreach ($entry in $script:configs['appx'].PSObject.Properties) { $keys.Add($entry.Name) }
        foreach ($entry in $script:configs['applications'].PSObject.Properties) { $keys.Add("WPFInstall$($entry.Name)") }
        return , $keys
    }

    function script:Get-KaanFunctionIndex {
        # Every function definition under functions\, by name
        $index = @{}
        foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "functions") -Recurse -Filter "*.ps1") {
            $tokens = $null
            $parseErrors = $null
            $fileAst = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
            foreach ($definition in $fileAst.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
                $index[$definition.Name] = $definition
            }
        }
        return $index
    }

    function script:Get-KaanHandlerWrites {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        # What the functions behind the Invoke-KaanCrysisTweak switch branches write from literal
        # tables: registry values (@{ Path = ...; Name = ... }, a Path may be a variable assigned a
        # string in the same function) and AppX packages removed by literal name. Attributed to
        # the branch's crysistweaks key, so the one-owner checks see writes made in code too.
        $functionIndex = Get-KaanFunctionIndex
        $tokens = $null
        $parseErrors = $null
        $dispatchAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1"), [ref]$tokens, [ref]$parseErrors)
        $dispatcher = $dispatchAst.Find({
                param($node)
                $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Invoke-KaanCrysisTweak'
            }, $true)
        $switchAst = $dispatcher.Body.Find({ param($node) $node -is [System.Management.Automation.Language.SwitchStatementAst] }, $true)

        $unwrap = {
            param($valueAst)
            while ($true) {
                if ($valueAst -is [System.Management.Automation.Language.PipelineAst] -and $valueAst.PipelineElements.Count -eq 1) {
                    $valueAst = $valueAst.PipelineElements[0]
                } elseif ($valueAst -is [System.Management.Automation.Language.CommandExpressionAst]) {
                    $valueAst = $valueAst.Expression
                } else {
                    return $valueAst
                }
            }
        }

        $registryWrites = [System.Collections.Generic.List[object]]::new()
        $appxRemovals = [System.Collections.Generic.List[object]]::new()
        foreach ($clause in $switchAst.Clauses) {
            if ($clause.Item1 -isnot [System.Management.Automation.Language.StringConstantExpressionAst]) { continue }
            $owner = "crysistweaks/$($clause.Item1.Value)"
            $clauseEntry = $script:configs['crysistweaks'].PSObject.Properties[$clause.Item1.Value]
            $clauseGroup = if ($null -ne $clauseEntry) { [string]$clauseEntry.Value.ExclusiveGroup } else { '' }
            $commandNames = @($clause.Item2.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true) |
                    ForEach-Object { $_.GetCommandName() } | Where-Object { $_ } | Sort-Object -Unique)
            foreach ($commandName in $commandNames) {
                if (-not $functionIndex.ContainsKey($commandName)) { continue }
                $body = $functionIndex[$commandName].Body

                $stringVariables = @{}
                foreach ($assignment in $body.FindAll({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true)) {
                    $right = & $unwrap $assignment.Right
                    if ($assignment.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and $right -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                        $stringVariables[$assignment.Left.VariablePath.UserPath] = $right.Value
                    }
                }

                foreach ($table in $body.FindAll({ param($node) $node -is [System.Management.Automation.Language.HashtableAst] }, $true)) {
                    $fields = @{}
                    foreach ($pair in $table.KeyValuePairs) {
                        $fieldName = $pair.Item1.Extent.Text.Trim('"', "'")
                        $valueAst = & $unwrap $pair.Item2
                        if ($valueAst -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                            $fields[$fieldName] = $valueAst.Value
                        } elseif ($valueAst -is [System.Management.Automation.Language.VariableExpressionAst] -and $stringVariables.ContainsKey($valueAst.VariablePath.UserPath)) {
                            $fields[$fieldName] = $stringVariables[$valueAst.VariablePath.UserPath]
                        }
                    }
                    if ($fields.ContainsKey('Path') -and $fields.ContainsKey('Name')) {
                        $registryWrites.Add([pscustomobject]@{
                                Owner          = $owner
                                Via            = $commandName
                                Target         = ConvertTo-KaanRegistryTarget -Path $fields['Path'] -Name $fields['Name']
                                ExclusiveGroup = $clauseGroup
                            })
                    }
                }

                $commands = @($body.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))

                # Also follow Get-KaanAiPolicyCatalog -Section '<Name>' calls so shared catalog handlers
                # stay under the same single-owner registry audit as inline value tables.
                $catalogPath = Join-Path $script:repoRoot "functions\private\Get-KaanAiPolicyCatalog.ps1"
                if (Test-Path -LiteralPath $catalogPath) {
                    if (-not (Get-Command -Name 'Get-KaanAiPolicyCatalog' -ErrorAction SilentlyContinue)) {
                        . $catalogPath
                    }
                    foreach ($catCall in @($commands | Where-Object { $_.GetCommandName() -eq 'Get-KaanAiPolicyCatalog' })) {
                        $catElems = @($catCall.CommandElements)
                        $sectionName = $null
                        for ($ci = 1; $ci -lt $catElems.Count; $ci++) {
                            if ($catElems[$ci] -is [System.Management.Automation.Language.CommandParameterAst] -and
                                $catElems[$ci].ParameterName -eq 'Section' -and ($ci + 1) -lt $catElems.Count -and
                                $catElems[$ci + 1] -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                                $sectionName = $catElems[$ci + 1].Value
                                break
                            }
                        }
                        if (-not [string]::IsNullOrWhiteSpace($sectionName)) {
                            foreach ($catEntry in @(Get-KaanAiPolicyCatalog -Section $sectionName)) {
                                if ($catEntry -and $catEntry.Path -and $catEntry.Name) {
                                    $registryWrites.Add([pscustomobject]@{
                                            Owner          = $owner
                                            Via            = "$commandName->Get-KaanAiPolicyCatalog($sectionName)"
                                            Target         = ConvertTo-KaanRegistryTarget -Path $catEntry.Path -Name $catEntry.Name
                                            ExclusiveGroup = $clauseGroup
                                        })
                                }
                            }
                        }
                    }
                }

                if (@($commands | Where-Object { $_.GetCommandName() -eq 'Remove-AppxPackage' }).Count -eq 0) { continue }
                foreach ($query in @($commands | Where-Object { $_.GetCommandName() -eq 'Get-AppxPackage' })) {
                    $elements = @($query.CommandElements)
                    for ($i = 1; $i -lt $elements.Count; $i++) {
                        $isNameArgument = ($i -eq 1 -and $elements[$i] -is [System.Management.Automation.Language.StringConstantExpressionAst]) -or
                            ($i -gt 1 -and $elements[$i - 1] -is [System.Management.Automation.Language.CommandParameterAst] -and $elements[$i - 1].ParameterName -eq 'Name')
                        if ($isNameArgument -and $elements[$i] -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                            $appxRemovals.Add([pscustomobject]@{ Owner = $owner; Via = $commandName; Package = $elements[$i].Value })
                        }
                    }
                }
            }
        }

        return [pscustomobject]@{ Registry = $registryWrites.ToArray(); Appx = $appxRemovals.ToArray() }
    }

    function script:Get-KaanOwnerMap {
        # target -> owners and ExclusiveGroups, from config registry blocks, handler value
        # tables, appx.json and handler AppX removals
        $handlerWrites = Get-KaanHandlerWrites
        $owners = @{}
        $groups = @{}
        $addOwner = {
            param([string]$Target, [string]$Owner, [string]$Group)
            if (-not $owners.ContainsKey($Target)) {
                $owners[$Target] = [System.Collections.Generic.SortedSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                $groups[$Target] = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            }
            [void]$owners[$Target].Add($Owner)
            [void]$groups[$Target].Add($Group)
        }
        foreach ($writer in (Get-KaanRegistryWriters)) { & $addOwner $writer.Target $writer.Owner $writer.ExclusiveGroup }
        foreach ($writer in $handlerWrites.Registry) { & $addOwner $writer.Target $writer.Owner $writer.ExclusiveGroup }
        foreach ($entry in $script:configs['appx'].PSObject.Properties) {
            & $addOwner ("appx|" + ([string]$entry.Value.PackageId).ToLowerInvariant()) "appx/$($entry.Name)" ''
        }
        foreach ($removal in $handlerWrites.Appx) { & $addOwner ("appx|" + $removal.Package.ToLowerInvariant()) $removal.Owner '' }
        return [pscustomobject]@{ Owners = $owners; Groups = $groups }
    }

    # One-owner violations whose fix is handed off to the owner of the handler file. Each line
    # is target => owners. A listed overlap that is gone marks a test inconclusive, so the list
    # is trimmed once the handler changes.
    $script:pendingOwnerHandoffs = @{}
}

Describe "Config JSON" {
    It "parses in Windows PowerShell 5.1" {
        $failures = [System.Collections.Generic.List[string]]::new()
        $files = @(Get-ChildItem -LiteralPath $script:configRoot -Filter "*.json")
        if ($PSVersionTable.PSVersion.Major -le 5) {
            foreach ($file in $files) {
                try {
                    Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop | Out-Null
                } catch {
                    $failures.Add("$($file.Name): $($_.Exception.Message)")
                }
            }
        } else {
            # Windows PowerShell 5.1 rejects things PowerShell 7 accepts (keys differing only
            # by case, for one), so the check runs in 5.1 even when Pester runs in 7.
            $windowsPowerShell = Get-Command -Name powershell.exe -ErrorAction SilentlyContinue
            if ($null -eq $windowsPowerShell) {
                Set-ItResult -Skipped -Because "powershell.exe (5.1) is not available"
                return
            }
            $pathList = ($files.FullName | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ','
            $probe = 'foreach ($p in @(' + $pathList + ')) { try { Get-Content -LiteralPath $p -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop | Out-Null } catch { "{0}: {1}" -f $p, $_.Exception.Message } }'
            $output = @(& $windowsPowerShell.Source -NoProfile -NonInteractive -Command $probe)
            foreach ($line in $output) { if (-not [string]::IsNullOrWhiteSpace([string]$line)) { $failures.Add([string]$line) } }
        }
        $failures | Should -BeNullOrEmpty
    }

    It "has no help link into the upstream winutil documentation" {
        $hits = foreach ($file in Get-ChildItem -LiteralPath $script:configRoot -Filter "*.json") {
            $text = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8
            if ($text.IndexOf('christitus.com', [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { $file.Name }
        }
        $hits | Should -BeNullOrEmpty
    }
}

Describe "One owner per registry value" {
    It "never lets two entries write the same value unless they share an ExclusiveGroup" {
        $writers = Get-KaanRegistryWriters
        $problems = foreach ($group in ($writers | Group-Object -Property Target)) {
            $owners = @($group.Group | Select-Object -ExpandProperty Owner)
            $distinctOwners = @($owners | Sort-Object -Unique)
            if ($owners.Count -ne $distinctOwners.Count) {
                "$($group.Name) is written more than once by $($distinctOwners -join ', ')"
            }
            if ($distinctOwners.Count -gt 1) {
                $groups = @($group.Group | ForEach-Object { $_.ExclusiveGroup } | Sort-Object -Unique)
                if ($groups.Count -ne 1 -or [string]::IsNullOrWhiteSpace($groups[0])) {
                    "$($group.Name) is written by $($distinctOwners -join ', ')"
                }
            }
        }
        $problems | Should -BeNullOrEmpty
    }

    It "finds the value tables of the CrysisTweaks handlers" {
        # Guards the scan below: if it silently found nothing, the next test would pass vacuously.
        $handlerWrites = Get-KaanHandlerWrites
        @($handlerWrites.Registry | Where-Object { $_.Owner -eq 'crysistweaks/WPFTweaksOfgbAds' }).Count | Should -BeGreaterThan 10
        @($handlerWrites.Registry | Where-Object { $_.Owner -eq 'crysistweaks/WPFTweaksDeepAiDisable' }).Count | Should -BeGreaterThan 5
    }

    It "never lets a handler write a value or remove an AppX package that another entry owns" {
        $ownerMap = Get-KaanOwnerMap
        $problems = foreach ($target in $ownerMap.Owners.Keys) {
            $ownerList = @($ownerMap.Owners[$target])
            if ($ownerList.Count -lt 2) { continue }
            $groupList = @($ownerMap.Groups[$target])
            if ($groupList.Count -eq 1 -and -not [string]::IsNullOrWhiteSpace($groupList[0])) { continue }
            $ownerText = $ownerList -join ', '
            if ($script:pendingOwnerHandoffs.ContainsKey($target) -and $script:pendingOwnerHandoffs[$target] -eq $ownerText) { continue }
            "$target is written by $ownerText"
        }
        $problems | Should -BeNullOrEmpty
    }

    It "lists only handed-off overlaps that still exist" {
        # Inconclusive rather than failed: the handler fix lands in another file, and the run
        # must not break when it does. The message says which line to delete.
        $ownerMap = Get-KaanOwnerMap
        $stale = foreach ($target in $script:pendingOwnerHandoffs.Keys) {
            $current = if ($ownerMap.Owners.ContainsKey($target)) { @($ownerMap.Owners[$target]) -join ', ' } else { '' }
            if ($current -ne $script:pendingOwnerHandoffs[$target]) { "'$target' is now owned by '$current'" }
        }
        if (@($stale).Count -gt 0) {
            Set-ItResult -Inconclusive -Because ("remove fixed entries from `$script:pendingOwnerHandoffs: " + (@($stale) -join '; '))
        }
    }

    It "keeps AppX removal out of tweaks and CrysisTweaks entries" {
        # config/appx.json owns AppX removal; the declarative engines no longer remove packages.
        $owners = foreach ($source in @('tweaks', 'crysistweaks')) {
            foreach ($entry in $script:configs[$source].PSObject.Properties) {
                if ($null -ne $entry.Value -and $null -ne $entry.Value.PSObject.Properties['appx']) { "$source/$($entry.Name)" }
            }
        }
        $owners | Should -BeNullOrEmpty
    }

    It "declares no combobox scripts the GUI would not run" {
        $withScripts = foreach ($entry in $script:configs['tweaks'].PSObject.Properties) {
            if ($null -ne $entry.Value -and $null -ne $entry.Value.PSObject.Properties['ComboScripts']) { $entry.Name }
        }
        $withScripts | Should -BeNullOrEmpty
    }

    It "names a registry value with a wildcard character only in CrysisTweaks" {
        # Remove-ItemProperty reads '*' as a wildcard. Only Invoke-KaanDeclarativeTweak removes
        # such a value literally; Set-WinUtilRegistry and Set-KaanRegistry would empty the key.
        $wildcardNames = foreach ($writer in (Get-KaanRegistryWriters)) {
            if ($writer.Owner -notlike 'crysistweaks/*' -and [System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters([string]$writer.Item.Name)) {
                "$($writer.Owner): $($writer.Item.Name)"
            }
        }
        $wildcardNames | Should -BeNullOrEmpty
    }

    It "has an undo value that differs from the applied value" {
        # A toggle's OriginalValue is its 'off' state and may equal the 'on' value on purpose
        # (for example a policy that must stay 0 either way); everything else must restore.
        $noOps = foreach ($writer in (Get-KaanRegistryWriters)) {
            if ($writer.Type -eq 'Toggle' -or $null -ne $writer.Item.Values) { continue }
            if ($null -eq $writer.Item.PSObject.Properties['OriginalValue']) {
                "$($writer.Owner): $($writer.Target) has no OriginalValue"
                continue
            }
            if ([string]$writer.Item.Value -eq [string]$writer.Item.OriginalValue) {
                "$($writer.Owner): $($writer.Target) Value equals OriginalValue ($($writer.Item.Value))"
            }
        }
        $noOps | Should -BeNullOrEmpty
    }
}

Describe "Presets" {
    It "reference only selectable entries" {
        $selectable = Get-KaanSelectableKeys
        $missing = foreach ($preset in $script:configs['preset'].PSObject.Properties) {
            foreach ($key in @($preset.Value)) {
                if ($selectable -notcontains $key) { "$($preset.Name) -> $key" }
            }
        }
        $missing | Should -BeNullOrEmpty
    }

    It "never select two entries of one ExclusiveGroup" {
        $groupOf = @{}
        foreach ($source in @('tweaks', 'crysistweaks', 'crysisconfig')) {
            foreach ($entry in $script:configs[$source].PSObject.Properties) {
                if (-not [string]::IsNullOrWhiteSpace([string]$entry.Value.ExclusiveGroup)) {
                    $groupOf[$entry.Name] = [string]$entry.Value.ExclusiveGroup
                }
            }
        }
        $clashes = foreach ($preset in $script:configs['preset'].PSObject.Properties) {
            $grouped = @($preset.Value | Where-Object { $groupOf.ContainsKey($_) } | Group-Object -Property { $groupOf[$_] })
            foreach ($group in $grouped) {
                if ($group.Count -gt 1) { "$($preset.Name): $($group.Name) -> $($group.Group -join ', ')" }
            }
        }
        $clashes | Should -BeNullOrEmpty
    }

    It "uses DoHPolicy 3 only through the explicit strict keys" {
        $crysisConfigSource = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisConfigAction.ps1") -Raw -Encoding UTF8
        $strictCalls = [regex]::Matches($crysisConfigSource, '-DoHPolicy\s+3')
        $strictCalls.Count | Should -Be 1
        $crysisConfigSource | Should -Match '"WPFCrysisNextDnsStrict"\s*\{\s*Set-KaanNextDnsDoH\s+-DoHPolicy\s+3'
    }

    It "installs Python 3.13, not 3.12, in <Preset>" -TestCases @(
        @{ Preset = 'KaanDeveloper' },
        @{ Preset = 'KaanSecurity' }
    ) {
        $keys = @($script:configs['preset'].$Preset)
        $keys | Should -Contain 'WPFInstallpython313'
        $keys | Should -Not -Contain 'WPFInstallpython312'
    }
}

Describe "Handler wiring" {
    It "has a switch branch or declarative data for every CrysisTweak" {
        $labels = @(Get-KaanSwitchLabels -RelativePath "functions\public\Invoke-KaanCrysisTweak.ps1" -FunctionName "Invoke-KaanCrysisTweak" -Variable "TweakKey")
        $declarativeFields = @('registry', 'service', 'ScheduledTask')
        $unhandled = foreach ($entry in $script:configs['crysistweaks'].PSObject.Properties) {
            if ($entry.Name.StartsWith('_')) { continue }
            if ($labels -contains $entry.Name) { continue }
            $isDeclarative = $false
            foreach ($field in $declarativeFields) {
                $property = $entry.Value.PSObject.Properties[$field]
                if ($property -and @($property.Value).Count -gt 0) { $isDeclarative = $true }
            }
            if (-not $isDeclarative) { $entry.Name }
        }
        $unhandled | Should -BeNullOrEmpty
    }

    It "has no CrysisTweak switch branch without a config entry (or explicit legacy-undo handler)" {
        $keys = @(
            $script:configs['crysistweaks'].PSObject.Properties | Where-Object { -not $_.Name.StartsWith('_') } | ForEach-Object Name
            $script:configs['crysisconfig'].PSObject.Properties | Where-Object { -not $_.Name.StartsWith('_') -and [string]$_.Value.function -eq 'Invoke-KaanCrysisTweak' } | ForEach-Object Name
            'WPFTweaksClearDefenderExclusions'
        ) | Sort-Object -Unique
        $labels = @(Get-KaanSwitchLabels -RelativePath "functions\public\Invoke-KaanCrysisTweak.ps1" -FunctionName "Invoke-KaanCrysisTweak" -Variable "TweakKey")
        @($labels | Where-Object { $keys -notcontains $_ }) | Should -BeNullOrEmpty
    }

    It "has a switch branch for every Invoke-KaanCrysisConfigAction entry and static Tab7 action button" {
        $actionKeys = @(
            $script:configs['crysisconfig'].PSObject.Properties |
                Where-Object { -not $_.Name.StartsWith('_') -and [string]$_.Value.function -eq 'Invoke-KaanCrysisConfigAction' } |
                ForEach-Object Name
        )
        $btnSrc = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1") -Raw -Encoding UTF8
        $staticBlock = [regex]::Match($btnSrc, '\$staticCrysisActionButtons\s*=\s*@\(([\s\S]*?)\)')
        $staticKeys = @(
            if ($staticBlock.Success) {
                [regex]::Matches($staticBlock.Groups[1].Value, '"(WPF[A-Za-z0-9_]+)"') |
                    ForEach-Object { if ($_.Groups[1].Value -eq 'WPFDriverRepairNow') { 'WPFRunDriverRepair' } else { $_.Groups[1].Value } }
            }
        )
        $actionSrc = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisConfigAction.ps1") -Raw -Encoding UTF8
        $preSwitchKeys = @([regex]::Matches($actionSrc, '\$ActionKey\s*-eq\s*"(WPF[A-Za-z0-9_]+)"') | ForEach-Object { $_.Groups[1].Value })
        $labels = @(@(Get-KaanSwitchLabels -RelativePath "functions\public\Invoke-KaanCrysisConfigAction.ps1" -FunctionName "Invoke-KaanCrysisConfigAction" -Variable "ActionKey") + $preSwitchKeys | Sort-Object -Unique)
        @($actionKeys | Where-Object { $labels -notcontains $_ }) | Should -BeNullOrEmpty
        @($staticKeys | Where-Object { $labels -notcontains $_ }) | Should -BeNullOrEmpty
        $tweakLabels = @(Get-KaanSwitchLabels -RelativePath "functions\public\Invoke-KaanCrysisTweak.ps1" -FunctionName "Invoke-KaanCrysisTweak" -Variable "TweakKey")
        $configTweaks = @($script:configs['crysisconfig'].PSObject.Properties | Where-Object { -not $_.Name.StartsWith('_') -and [string]$_.Value.function -eq 'Invoke-KaanCrysisTweak' })
        $missingConfigTweaks = @(foreach ($ct in $configTweaks) {
            if (-not $ct.Value.registry -and $tweakLabels -notcontains $ct.Name) { $ct.Name }
        })
        $missingConfigTweaks | Should -BeNullOrEmpty
    }

    It "keeps CrysisConfig keys out of the app key namespace" {
        @($script:configs['crysisconfig'].PSObject.Properties.Name | Where-Object { $_ -like 'WPFInstall*' }) | Should -BeNullOrEmpty
    }

    It "names every tweaks.json toggle WPFToggle* and nothing else" {
        $wrong = foreach ($entry in $script:configs['tweaks'].PSObject.Properties) {
            $isToggle = ([string]$entry.Value.Type -eq 'Toggle')
            $hasToggleName = $entry.Name.StartsWith('WPFToggle', [System.StringComparison]::Ordinal)
            if ($isToggle -ne $hasToggleName) { "$($entry.Name) (Type '$($entry.Value.Type)')" }
        }
        $wrong | Should -BeNullOrEmpty
    }

    It "never renders or selects the CrysisTweaks metadata block" {
        $meta = $script:configs['crysistweaks'].PSObject.Properties['_meta']
        $meta | Should -Not -BeNullOrEmpty
        $meta.Value.PSObject.Properties['Type'] | Should -BeNullOrEmpty
        $meta.Value.PSObject.Properties['function'] | Should -BeNullOrEmpty
    }

    It "takes the ASR tiers from config/security.json" {
        $tiers = @($script:configs['security'].AsrRules.PSObject.Properties | Group-Object -Property { [int]$_.Value.tier } | ForEach-Object { $_.Name })
        ($tiers | Sort-Object) | Should -Be @('1', '2')
        $source = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1") -Raw -Encoding UTF8
        # No second copy of a rule list in code
        $source | Should -Not -Match '"BlockLsassCredentialTheft"'
    }
}

Describe "Tweak ID resolution and DryRun" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Undo-KaanTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanDeclarativeTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisConfigAction.ps1")
        . (Join-Path $script:repoRoot "functions\private\Resolve-KaanTweakId.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        . (Join-Path $script:repoRoot "functions\private\Invoke-KaanTweakFunction.ps1")
        . (Join-Path $script:repoRoot "functions\private\Invoke-KaanTweakScript.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanComboTweakState.ps1")
        . (Join-Path $script:repoRoot "functions\private\Clear-KaanTempFiles.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistry.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanService.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanRecallShield.ps1")
        . (Join-Path $script:repoRoot "functions\public\Undo-KaanRecallShield.ps1")
        . (Join-Path $script:repoRoot "functions\public\Set-KaanMpoState.ps1")

        $script:logLines = [System.Collections.Generic.List[string]]::new()
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Component; $script:logLines.Add("[$Level] $Message") }
        function Set-KaanPolicyBundle {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
            param($BundleName, $Values, $Component, [switch]$DryRun)
            $null = $BundleName
            if ($DryRun) {
                foreach ($v in @($Values)) { Write-KaanUiLog -Level "INFO" -Component $Component -Message "[DryRun] $($v.Path)\$($v.Name) -> $($v.Value)" }
            }
            $true
        }

        # Anything that could change the machine; the DryRun tests assert none is reached.
        function Invoke-KaanGuardedRegistryWrite { param($Path, $Name, $Owner, [scriptblock]$Write) $null = $Path, $Name, $Owner, $Write; throw "registry write reached in DryRun" }
        function Remove-WinUtilAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name) $null = $Name; throw "AppX removal reached in DryRun" }
        function Remove-WinUtilProvisionedAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($PackageList) $null = $PackageList; throw "AppX removal reached in DryRun" }
        function Get-AppxPackage { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name, [switch]$AllUsers) $null = $Name, $AllUsers; throw "AppX query reached in DryRun" }
        function Set-WinUtilRegistryComboState { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Registry, $State) $null = $Registry, $State; throw "combobox write reached in DryRun" }
        function Invoke-KaanFeatureInstall { param($FeatureKey, [switch]$Uninstall, [switch]$DryRun) $null = $FeatureKey, $Uninstall; if (-not $DryRun) { throw "feature install reached without DryRun" } return $true }
        function Invoke-KaanRestorePoint { param($Description, [switch]$DryRun) $null = $Description, $DryRun; throw "restore point reached in DryRun" }
        # Handlers in Invoke-KaanWindowsPolish.ps1; the tests that reach them mock them.
        function Set-KaanClickToDoState { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun) $null = $Undo, $DryRun; throw "handler reached" }
        function Set-KaanCopilotState { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun) $null = $Undo, $DryRun; throw "handler reached" }
        function Set-KaanAppAiFeatureState { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun) $null = $Undo, $DryRun; throw "handler reached" }
        function Set-KaanDeepAiFeatureState { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun) $null = $Undo, $DryRun; throw "handler reached" }
        function Set-KaanWindowsAdsState { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun) $null = $Undo, $DryRun; throw "handler reached" }

        $script:testSync = [hashtable]::Synchronized(@{})
        $script:testSync.configs = [pscustomobject]@{
            tweaks       = $script:configs['tweaks']
            crysistweaks = $script:configs['crysistweaks']
            crysisconfig = $script:configs['crysisconfig']
            feature      = $script:configs['feature']
            appx         = $script:configs['appx']
            security     = $script:configs['security']
        }
        $script:testSync.DryRun = $true
        Set-Variable -Name 'sync' -Scope Global -Value ($script:testSync)

        $resolverText = (Get-Command Resolve-KaanTweakId).Definition
        $script:shortIdPairs = @([regex]::Matches($resolverText, '@\("(?<alias>[^"]+)", "(?<target>[^"]+)"\)') | ForEach-Object {
                [pscustomobject]@{ Alias = $_.Groups['alias'].Value; Target = $_.Groups['target'].Value }
            })

        $script:liveKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($source in @('tweaks', 'crysistweaks', 'crysisconfig', 'feature', 'appx')) {
            foreach ($entry in $script:configs[$source].PSObject.Properties) { [void]$script:liveKeys.Add($entry.Name) }
        }
        foreach ($entry in $script:configs['applications'].PSObject.Properties) { [void]$script:liveKeys.Add("WPFInstall$($entry.Name)") }
    }

    AfterAll {
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $script:logLines.Clear()
        $script:testSync.DryRun = $true
        Mock Set-ItemProperty { throw "Set-ItemProperty reached in DryRun" }
        Mock Remove-ItemProperty { throw "Remove-ItemProperty reached in DryRun" }
        Mock New-Item { throw "New-Item reached in DryRun" }
        Mock Set-Service { throw "Set-Service reached in DryRun" }
        Mock Stop-Service { throw "Stop-Service reached in DryRun" }
        Mock Start-Process { throw "Start-Process reached in DryRun" }
    }

    It "resolves every short ID exactly as its target" {
        $script:shortIdPairs.Count | Should -BeGreaterThan 20
        $broken = foreach ($pair in $script:shortIdPairs) {
            $fromAlias = @(Resolve-KaanTweakId -TweakId $pair.Alias | ForEach-Object { $_.Key })
            $fromTarget = @(Resolve-KaanTweakId -TweakId $pair.Target | ForEach-Object { $_.Key })
            if ($fromAlias.Count -eq 0 -or ($fromAlias -join ',') -ne ($fromTarget -join ',')) { "$($pair.Alias) -> $($pair.Target)" }
            if (-not (Get-KaanLegacyKeyMap).ContainsKey($pair.Target) -and $fromAlias -notcontains $pair.Target) { "$($pair.Alias) does not reach $($pair.Target)" }
        }
        $broken | Should -BeNullOrEmpty
    }

    It "keeps legacy keys out of the live configs and points them at live entries" {
        $legacyMap = Get-KaanLegacyKeyMap
        $legacyMap.Count | Should -BeGreaterThan 20
        $problems = foreach ($legacyKey in $legacyMap.Keys) {
            $legacy = $legacyMap[$legacyKey]
            if ($script:liveKeys.Contains($legacyKey)) { "$legacyKey is still a live key and would shadow its new owner" }
            foreach ($ownerKey in @($legacy.Keys)) {
                if (-not $script:liveKeys.Contains($ownerKey)) { "$legacyKey -> $ownerKey does not exist" }
                if ($legacyMap.ContainsKey($ownerKey)) { "$legacyKey -> $ownerKey is itself a legacy key" }
            }
            if ($null -ne $legacy.State) {
                if (@($legacy.Keys).Count -ne 1) { "$legacyKey sets a combobox state but has several owners" }
                $combo = $script:configs['tweaks'].PSObject.Properties[@($legacy.Keys)[0]]
                $items = if ($null -ne $combo) { @(([string]$combo.Value.ComboItems) -split '\|') } else { @() }
                if ($items -notcontains $legacy.State) { "$legacyKey state '$($legacy.State)' is not an item of $(@($legacy.Keys)[0])" }
                if ($items -notcontains $legacy.UndoState) { "$legacyKey undo state '$($legacy.UndoState)' is not an item of $(@($legacy.Keys)[0])" }
            }
            $resolved = @(Resolve-KaanTweakId -TweakId $legacyKey | ForEach-Object { $_.Key })
            if (($resolved -join ',') -ne (@($legacy.Keys) -join ',')) { "$legacyKey resolves to '$($resolved -join ',')'" }
        }
        $problems | Should -BeNullOrEmpty
    }

    It "resolves legacy combobox key WPFTweaksIPv46 to a real state and maps WPFTweaksDisableMpo to WPFMultiplaneOverlay" {
        $resolved = Resolve-KaanTweakId -TweakId 'WPFTweaksIPv46'
        $resolved.Key | Should -Be 'WPFTweaksIPv6Mode'
        $states = @($resolved.Entry.registry[0].Values.PSObject.Properties.Name)
        $states | Should -Contain $resolved.State
        $states | Should -Contain $resolved.UndoState

        $mpo = Resolve-KaanTweakId -TweakId 'WPFTweaksDisableMpo'
        $mpo.Key | Should -Be 'WPFMultiplaneOverlay'
        $mpo.ConfigName | Should -Be 'crysistweaks'
    }

    It "maps retired WPFTweaksTeredo and legacy WPFTweaksDisableIPv6 to WPFTweaksIPv6Mode" {
        $teredo = Resolve-KaanTweakId -TweakId 'WPFTweaksTeredo'
        $teredo.ConfigName | Should -Be 'tweaks'
        $teredo.Key | Should -Be 'WPFTweaksIPv6Mode'
        $teredo.State | Should -Be 'Tuneller Kapali'

        $resolved = Resolve-KaanTweakId -TweakId 'WPFTweaksDisableIPv6'
        $resolved.ConfigName | Should -Be 'tweaks'
        $resolved.Key | Should -Be 'WPFTweaksIPv6Mode'
        $resolved.State | Should -Be 'IPv6 Kapali'
    }

    It "resolves IDs case-insensitively without the culture" {
        $culture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            (Resolve-KaanTweakId -TweakId 'disabletelemetry').Key | Should -Be 'WPFTweaksTelemetry'
            (Resolve-KaanTweakId -TweakId 'WPFTWEAKSLSAPROTECTION').Key | Should -Be 'WPFTweaksLsaProtection'
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $culture
        }
    }

    It "resolves every literal tweak ID other functions pass to the tweak engines" {
        $engineCommands = @('Invoke-KaanTweak', 'Undo-KaanTweak', 'Invoke-KaanCrysisTweak')
        $functionIndex = Get-KaanFunctionIndex
        $ids = [System.Collections.Generic.List[object]]::new()
        foreach ($definition in $functionIndex.Values) {
            $calls = @($definition.Body.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $engineCommands -contains $node.GetCommandName() }, $true))
            foreach ($call in $calls) {
                $elements = @($call.CommandElements)
                for ($i = 2; $i -lt $elements.Count; $i++) {
                    if ($elements[$i - 1] -is [System.Management.Automation.Language.CommandParameterAst] -and @('TweakId', 'TweakKey') -contains $elements[$i - 1].ParameterName -and
                        $elements[$i] -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                        $ids.Add([pscustomobject]@{ Id = $elements[$i].Value; Where = $definition.Name })
                    }
                }
            }
            if ($calls.Count -eq 0) { continue }
            # Lists a loop hands to an engine: foreach ($tw in @("A", "B")) or over a variable the
            # same function assigned such a list.
            foreach ($loop in @($definition.Body.FindAll({ param($node) $node -is [System.Management.Automation.Language.ForEachStatementAst] }, $true))) {
                $loopCalls = @($loop.Body.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] -and $engineCommands -contains $node.GetCommandName() }, $true))
                if ($loopCalls.Count -eq 0) { continue }
                $listAst = $loop.Condition
                if ($listAst -is [System.Management.Automation.Language.PipelineAst] -and $listAst.PipelineElements.Count -eq 1 -and $listAst.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst]) {
                    $listAst = $listAst.PipelineElements[0].Expression
                }
                if ($listAst -is [System.Management.Automation.Language.VariableExpressionAst]) {
                    $variableName = $listAst.VariablePath.UserPath
                    $listAst = @($definition.Body.FindAll({
                                param($node)
                                $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                                $node.Left -is [System.Management.Automation.Language.VariableExpressionAst] -and
                                $node.Left.VariablePath.UserPath -eq $variableName
                            }, $true) | Select-Object -Last 1 | ForEach-Object { $_.Right })
                    $listAst = if ($listAst.Count -gt 0) { $listAst[0] } else { $null }
                }
                if ($null -eq $listAst -or $null -eq $listAst.Find({ param($node) $node -is [System.Management.Automation.Language.ArrayExpressionAst] -or $node -is [System.Management.Automation.Language.ArrayLiteralAst] }, $true)) { continue }
                # Only the list's own quoted elements, not command names or arguments inside it
                $elements = @($listAst.FindAll({
                            param($node)
                            $node -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
                            $node.StringConstantType -ne [System.Management.Automation.Language.StringConstantType]::BareWord -and
                            ($node.Parent -is [System.Management.Automation.Language.ArrayLiteralAst] -or
                                ($node.Parent -is [System.Management.Automation.Language.CommandExpressionAst] -and $node.Parent.Parent -is [System.Management.Automation.Language.PipelineAst]))
                        }, $true))
                foreach ($constant in $elements) {
                    $ids.Add([pscustomobject]@{ Id = $constant.Value; Where = $definition.Name })
                }
            }
            # The Smart Optimizer's recipe: RecommendedTweaks.Add("...")
            foreach ($member in @($definition.Body.FindAll({ param($node) $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $node.Member.Extent.Text -eq 'Add' -and $node.Expression.Extent.Text -like '*RecommendedTweaks' }, $true))) {
                foreach ($argument in @($member.Arguments)) {
                    if ($argument -is [System.Management.Automation.Language.StringConstantExpressionAst]) { $ids.Add([pscustomobject]@{ Id = $argument.Value; Where = $definition.Name }) }
                }
            }
        }
        $ids.Count | Should -BeGreaterThan 20
        $unresolved = foreach ($item in $ids) {
            if (@(Resolve-KaanTweakId -TweakId $item.Id).Count -eq 0) { "$($item.Where): $($item.Id)" }
        }
        @($unresolved | Sort-Object -Unique) | Should -BeNullOrEmpty
    }

    It "applies and undoes every tweaks.json checkbox and toggle in DryRun without touching the machine" {
        $failures = foreach ($entry in $script:configs['tweaks'].PSObject.Properties) {
            if (@('Button', 'Combobox') -contains [string]$entry.Value.Type) { continue }
            $applied = Invoke-KaanTweak -TweakId $entry.Name -DryRun
            if ($applied -ne $true) { "apply $($entry.Name)" }
            $hasUndo = $entry.Value.registry -or $entry.Value.service -or $entry.Value.UndoScript
            if ($hasUndo) {
                $undone = Undo-KaanTweak -TweakId $entry.Name -DryRun
                if ($undone -ne $true) { "undo $($entry.Name)" }
            }
        }
        $failures | Should -BeNullOrEmpty
        Should -Invoke -CommandName Set-ItemProperty -Times 0 -Exactly
        Should -Invoke -CommandName Set-Service -Times 0 -Exactly
    }

    It "applies and undoes every declarative CrysisTweak in DryRun without touching the machine" {
        $labels = @(Get-KaanSwitchLabels -RelativePath "functions\public\Invoke-KaanCrysisTweak.ps1" -FunctionName "Invoke-KaanCrysisTweak" -Variable "TweakKey")
        $failures = foreach ($entry in $script:configs['crysistweaks'].PSObject.Properties) {
            if ($entry.Name.StartsWith('_') -or $labels -contains $entry.Name) { continue }
            if ((Invoke-KaanCrysisTweak -TweakKey $entry.Name -DryRun) -ne $true) { "apply $($entry.Name)" }
            if ((Invoke-KaanCrysisTweak -TweakKey $entry.Name -Undo -DryRun) -ne $true) { "undo $($entry.Name)" }
        }
        $failures | Should -BeNullOrEmpty
    }

    It "applies legacy keys in DryRun through their current owners" {
        (Invoke-KaanTweak -TweakId 'WPFTweaksDisableMpo' -DryRun) | Should -BeTrue
        (Undo-KaanTweak -TweakId 'WPFTweaksIPv46' -DryRun) | Should -BeTrue
        ($script:logLines -join "`n") | Should -Match 'OverlayTestMode|DisableOverlays|MultiplaneOverlay'
        ($script:logLines -join "`n") | Should -Match 'DisabledComponents -> <RemoveEntry>'
    }

    It "undoes a live kaanconfig tweak (WPFTweaksAsrTier1) through Invoke-KaanCrysisTweak -Undo" {
        Mock Invoke-KaanCrysisTweak { $true }

        Undo-KaanTweak -TweakId 'WPFTweaksAsrTier1' | Should -BeTrue

        Should -Invoke Invoke-KaanCrysisTweak -Times 1 -Exactly -ParameterFilter { $TweakKey -eq 'WPFTweaksAsrTier1' -and $Undo }
    }

    It "applies a split legacy key through every owner" {
        (Invoke-KaanTweak -TweakId 'WPFTweaksRemoveStoreBloat' -DryRun) | Should -BeTrue
        @($script:logLines | Where-Object { $_ -match '\[DryRun\] AppX paketi kaldirilacak' }).Count | Should -Be 5
        # Removed AppX packages cannot come back, so undo is not reported as done.
        (Undo-KaanTweak -TweakId 'WPFTweaksRemoveStoreBloat' -DryRun) | Should -BeFalse
    }

    It "runs every owner of the old AI debloat key the Smart Optimizer still names" {
        foreach ($handler in @('Set-KaanDeepAiFeatureState', 'Set-KaanWindowsAdsState')) {
            Mock $handler { $true }
        }
        (Invoke-KaanTweak -TweakId 'WPFTweaksAiRecallDebloat' -DryRun) | Should -BeTrue
        foreach ($handler in @('Set-KaanDeepAiFeatureState', 'Set-KaanWindowsAdsState')) {
            Should -Invoke -CommandName $handler -Times 1 -Exactly -ParameterFilter { $DryRun -and -not $Undo }
        }
    }

    It "does not run a feature function that ignores DryRun" {
        function Invoke-KaanTestFeatureWithoutDryRun { throw "ran for real" }
        (Invoke-KaanTweakFunction -Name 'Invoke-KaanTestFeatureWithoutDryRun' -DryRun) | Should -BeTrue
        ($script:logLines -join "`n") | Should -Match '\[DryRun\] Invoke-KaanTestFeatureWithoutDryRun'
    }

    It "reports unknown IDs and non-selectable comboboxes as failures" {
        (Invoke-KaanTweak -TweakId 'NoSuchTweakAnywhere' -DryRun) | Should -BeFalse
        (Invoke-KaanTweak -TweakId 'WPFchangedns' -DryRun) | Should -BeFalse
    }

    It "treats arrays and failed result objects as failures" {
        Test-KaanActionFailed @($true, $false) | Should -BeTrue
        Test-KaanActionFailed ([pscustomobject]@{ Success = $false }) | Should -BeTrue
        Test-KaanActionFailed @{ Success = $false } | Should -BeTrue
        Test-KaanActionFailed ([pscustomobject]@{ Success = $true }) | Should -BeFalse
        Test-KaanActionFailed @([pscustomobject]@{ Domain = 'x' }) | Should -BeFalse
        Test-KaanActionFailed $true | Should -BeFalse
        Test-KaanActionFailed $null | Should -BeFalse
    }

    It "removes a registry value named '*' literally and never through Remove-ItemProperty" {
        $script:guardedWrites = [System.Collections.Generic.List[object]]::new()
        Mock Invoke-KaanGuardedRegistryWrite {
            $script:guardedWrites.Add([pscustomobject]@{ Name = $Name; Body = $Write.ToString() })
            return $true
        }
        $syntheticKey = 'WPFTweaksSyntheticWildcardTest'
        $syntheticEntry = [pscustomobject]@{
            Content  = 'Synthetic Wildcard Undo Test'
            Type     = 'Checkbox'
            function = 'Invoke-KaanCrysisTweak'
            registry = @(
                [pscustomobject]@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging\ModuleNames'; Name = '*'; Type = 'String'; Value = '*'; OriginalValue = '<RemoveEntry>' }
                [pscustomobject]@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging'; Name = 'EnableModuleLogging'; Type = 'DWord'; Value = '1'; OriginalValue = '0' }
                [pscustomobject]@{ Path = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging'; Name = 'EnableScriptBlockLogging'; Type = 'DWord'; Value = '1'; OriginalValue = '0' }
            )
        }
        $script:testSync.configs.crysistweaks | Add-Member -MemberType NoteProperty -Name $syntheticKey -Value $syntheticEntry -Force
        try {
            $script:testSync.DryRun = $false
            (Invoke-KaanCrysisTweak -TweakKey $syntheticKey -Undo) | Should -BeTrue
            $starWrites = @($script:guardedWrites | Where-Object { $_.Name -eq '*' })
            $starWrites.Count | Should -Be 1
            $starWrites[0].Body | Should -Match 'DeleteValue'
            $starWrites[0].Body | Should -Not -Match 'Remove-ItemProperty'
            @($script:guardedWrites | Where-Object { $_.Name -ne '*' }).Count | Should -Be 2
        } finally {
            $script:testSync.configs.crysistweaks.PSObject.Properties.Remove($syntheticKey)
        }
    }
}

Describe "Tweak steps outside DryRun" {
    # Nothing here changes the machine: the scripts are harmless and every system command is a
    # stub. It checks the verdicts, which DryRun never reaches.
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Undo-KaanTweak.ps1")
        . (Join-Path $script:repoRoot "functions\private\Resolve-KaanTweakId.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        . (Join-Path $script:repoRoot "functions\private\Invoke-KaanTweakScript.ps1")

        $script:logLines = [System.Collections.Generic.List[string]]::new()
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Component; $script:logLines.Add("[$Level] $Message") }
        function Remove-WinUtilAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name) $null = $Name }
        function Remove-WinUtilProvisionedAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($PackageList) $null = $PackageList }
        function Get-AppxPackage { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name, [switch]$AllUsers) $null = $Name, $AllUsers }
        function Invoke-KaanRestorePoint { param($Description, [switch]$DryRun) $null = $Description, $DryRun }

        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
                DryRun  = $false
                configs = [pscustomobject]@{
                    tweaks = [pscustomobject]@{
                        WPFTweaksRestorePoint  = $script:configs['tweaks'].WPFTweaksRestorePoint
                        WPFTweaksKaanHarmless  = [pscustomobject]@{ Content = 'Harmless'; InvokeScript = @('$null = 1'); UndoScript = @('$null = 2') }
                        WPFTweaksKaanWritesErr = [pscustomobject]@{ Content = 'Writes an error'; InvokeScript = @('Write-Error "kaan-test"; $null = 1') }
                    }
                    appx   = $script:configs['appx']
                }
            }))
    }

    AfterAll {
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach { $script:logLines.Clear() }

    It "judges a script by what it did, not by what the runner returned" {
        Invoke-KaanTweakScript -ScriptText '$null = 1' -Name 'Harmless' | Should -BeTrue
        Invoke-KaanTweakScript -ScriptText 'throw "kaan-test"' -Name 'Throws' | Should -BeFalse
        Invoke-KaanTweakScript -ScriptText 'Write-Error "kaan-test"; $null = 1' -Name 'Writes an error' | Should -BeFalse
        Invoke-KaanTweakScript -ScriptText 'cmd.exe /d /c "echo kaan-test 1>&2"' -Name 'Native stderr' | Should -BeFalse
        Invoke-KaanTweakScript -ScriptText 'if (' -Name 'Does not parse' | Should -BeFalse
    }

    It "reports a script-only tweak as applied and undone when its scripts succeed" {
        Invoke-KaanTweak -TweakId 'WPFTweaksKaanHarmless' | Should -BeTrue
        Undo-KaanTweak -TweakId 'WPFTweaksKaanHarmless' | Should -BeTrue
        Invoke-KaanTweak -TweakId 'WPFTweaksKaanWritesErr' | Should -BeFalse
    }

    It "reports the restore point tweak by the restore point's result" {
        Mock Invoke-KaanRestorePoint { [pscustomobject]@{ Success = $true } }
        Invoke-KaanTweak -TweakId 'WPFTweaksRestorePoint' | Should -BeTrue
        Mock Invoke-KaanRestorePoint { [pscustomobject]@{ Success = $false } }
        Invoke-KaanTweak -TweakId 'WPFTweaksRestorePoint' | Should -BeFalse
    }

    It "reports an AppX entry as removed only when the package is gone" {
        Mock Remove-WinUtilAPPX { }
        Mock Remove-WinUtilProvisionedAPPX { }
        Mock Get-AppxPackage { }
        Invoke-KaanTweak -TweakId 'WPFAppxMicrosoft_Copilot' | Should -BeTrue
        Mock Get-AppxPackage { [pscustomobject]@{ PackageFullName = 'Microsoft.Copilot_1.0.0.0_x64__8wekyb3d8bbwe' } }
        Invoke-KaanTweak -TweakId 'WPFAppxMicrosoft_Copilot' | Should -BeFalse
        Should -Invoke -CommandName Remove-WinUtilAPPX -Times 2 -Exactly -ParameterFilter { $Name -eq 'Microsoft.Copilot' }
        Should -Invoke -CommandName Remove-WinUtilProvisionedAPPX -Times 2 -Exactly
    }
}

Describe "Deep-audit routing and call-graph regressions" {
    BeforeAll {
        $script:regSyncPrev = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Undo-KaanTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanDeclarativeTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Get-KaanTweakDiffPreview.ps1")
        . (Join-Path $script:repoRoot "functions\private\Resolve-KaanTweakId.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistry.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanService.ps1")
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
        function Invoke-KaanEndpointHardening { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($AsrRuleKeys, [switch]$DryRun) $null = $AsrRuleKeys, $DryRun; return $true }
        function Undo-KaanEndpointHardening { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($AsrRuleKeys, [switch]$DryRun) $null = $AsrRuleKeys, $DryRun; return $true }
        function Restore-KaanEndpointState { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param([switch]$IncludeLsa, [switch]$IncludeExclusions, [switch]$DryRun) $null = $IncludeLsa, $IncludeExclusions, $DryRun; return $true }
        function Set-KaanNetworkAdapterPolicy { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($Mode, [switch]$Undo, [switch]$DryRun) $null = $Mode, $Undo, $DryRun; return $true }
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun  = $true
            configs = [pscustomobject]@{
                tweaks       = $script:configs['tweaks']
                crysistweaks = $script:configs['crysistweaks']
                crysisconfig = $script:configs['crysisconfig']
                appx         = $script:configs['appx']
                security     = $script:configs['security']
            }
        }))
    }

    AfterAll {
        Set-Variable -Name 'sync' -Scope Global -Value $script:regSyncPrev
    }

    It "routes all 13 config/kaanconfig.json entries cleanly on Apply and Undo in -DryRun" {
        $kc = $script:configs['crysisconfig']
        $failures = @()
        foreach ($p in $kc.PSObject.Properties) {
            if ($p.Name.StartsWith('_', [StringComparison]::Ordinal)) { continue }
            $applyOk = Invoke-KaanTweak -TweakId $p.Name -DryRun
            $undoOk = Undo-KaanTweak -TweakId $p.Name -DryRun
            if ($applyOk -ne $true -or $undoOk -ne $true) {
                $failures += "$($p.Name) (Apply=$applyOk, Undo=$undoOk)"
            }
        }
        $failures | Should -BeNullOrEmpty
    }

    It "resolves crysisconfig and crysistweaks entries in Get-KaanTweakDiffPreview" {
        $preview = Get-KaanTweakDiffPreview -TweakKeys @('WPFTweaksDefenderPuaProtection', 'WPFTweaksWin32PrioritySeparation', 'WPFNoSuchKey_999')
        ($preview.Items | Where-Object { $_.Key -eq 'WPFTweaksDefenderPuaProtection' }).Status | Should -Not -Be 'Unknown'
        ($preview.Items | Where-Object { $_.Key -eq 'WPFTweaksWin32PrioritySeparation' }).Status | Should -Not -Be 'Unknown'
        ($preview.Items | Where-Object { $_.Key -eq 'WPFNoSuchKey_999' }).Status | Should -Be 'Unknown'
    }

    It "has zero dangling *-Kaan*, *-WinUtil*, or *-WPF* function calls across functions/ and scripts/" {
        $defined = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $srcFiles = @(Get-ChildItem -Path @(
            (Join-Path $script:repoRoot 'functions'),
            (Join-Path $script:repoRoot 'scripts'),
            (Join-Path $script:repoRoot 'tools')
        ) -Filter '*.ps1' -Recurse -File)
        foreach ($f in $srcFiles) {
            $ast = [Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
            foreach ($fn in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
                [void]$defined.Add(($fn.Name -replace '^(global|script|local|private):', ''))
            }
        }
        $dangling = @()
        foreach ($f in $srcFiles) {
            $ast = [Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$null)
            $rel = $f.FullName.Substring($script:repoRoot.Length + 1)
            foreach ($cmd in $ast.FindAll({ param($n) $n -is [Management.Automation.Language.CommandAst] }, $true)) {
                $cn = $cmd.GetCommandName()
                if ($cn -and $cn -match '^[A-Za-z]+-(Kaan|WinUtil|WPF)[A-Za-z0-9]+$' -and -not $defined.Contains($cn)) {
                    $dangling += "${rel}:$($cmd.Extent.StartLineNumber) -> $cn"
                }
            }
        }
        $dangling | Should -BeNullOrEmpty
    }
}
