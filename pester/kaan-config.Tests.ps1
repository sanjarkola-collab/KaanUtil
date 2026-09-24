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
        param([string]$RelativePath, [string]$FunctionName, [string]$Variable)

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

    It "uses DoHPolicy 3 only through the explicit strict key" {
        $crysisConfigSource = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisConfigAction.ps1") -Raw -Encoding UTF8
        $strictCalls = [regex]::Matches($crysisConfigSource, '-DoHPolicy\s+3')
        $strictCalls.Count | Should -Be 1
        $crysisConfigSource | Should -Match '"WPFCrysisNextDnsStrict"\s*\{\s*Set-KaanNextDnsDoH\s+-DoHPolicy\s+3'
    }
}

Describe "Handler wiring" {
    It "has a switch branch or declarative data for every CrysisTweak" {
        $labels = @(Get-KaanSwitchLabels -RelativePath "functions\public\Invoke-KaanCrysisTweak.ps1" -FunctionName "Invoke-KaanCrysisTweak" -Variable "TweakKey")
        $declarativeFields = @('registry', 'service', 'ScheduledTask', 'appx')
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

    It "has no CrysisTweak switch branch without a config entry" {
        $keys = @($script:configs['crysistweaks'].PSObject.Properties.Name)
        $labels = @(Get-KaanSwitchLabels -RelativePath "functions\public\Invoke-KaanCrysisTweak.ps1" -FunctionName "Invoke-KaanCrysisTweak" -Variable "TweakKey")
        @($labels | Where-Object { $keys -notcontains $_ }) | Should -BeNullOrEmpty
    }

    It "has a switch branch for every CrysisConfig entry and no branch without one" {
        $keys = @($script:configs['crysisconfig'].PSObject.Properties.Name)
        $labels = @(Get-KaanSwitchLabels -RelativePath "functions\public\Invoke-KaanCrysisConfigAction.ps1" -FunctionName "Invoke-KaanCrysisConfigAction" -Variable "ActionKey")
        @($keys | Where-Object { $labels -notcontains $_ }) | Should -BeNullOrEmpty
        @($labels | Where-Object { $keys -notcontains $_ }) | Should -BeNullOrEmpty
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
        . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistry.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanService.ps1")

        $script:logLines = [System.Collections.Generic.List[string]]::new()
        function Write-KaanUiLog { param($Level, $Component, $Message) $script:logLines.Add("[$Level] $Message") }

        # Anything that could change the machine; the DryRun tests assert none is reached.
        function Invoke-KaanGuardedRegistryWrite { param($Path, $Name, $Owner, [scriptblock]$Write) throw "registry write reached in DryRun" }
        function Invoke-WinUtilScript { param($Name, [scriptblock]$ScriptBlock) throw "script runner reached in DryRun" }
        function Remove-WinUtilAPPX { param($Name) throw "AppX removal reached in DryRun" }
        function Remove-WinUtilProvisionedAPPX { param($PackageList) throw "AppX removal reached in DryRun" }
        function Set-WinUtilRegistryComboState { param($Registry, $State) throw "combobox write reached in DryRun" }
        function Invoke-KaanFeatureInstall { param($FeatureKey, [switch]$Uninstall, [switch]$DryRun) if (-not $DryRun) { throw "feature install reached without DryRun" } return $true }

        $script:testSync = [hashtable]::Synchronized(@{})
        $script:testSync.configs = [pscustomobject]@{
            tweaks       = $script:configs['tweaks']
            crysistweaks = $script:configs['crysistweaks']
            crysisconfig = $script:configs['crysisconfig']
            feature      = $script:configs['feature']
            security     = $script:configs['security']
        }
        $script:testSync.DryRun = $true
        $global:sync = $script:testSync

        $resolverText = (Get-Command Resolve-KaanTweakId).Definition
        $script:aliasPairs = @([regex]::Matches($resolverText, '@\("(?<alias>[^"]+)", "(?<target>[^"]+)"\)') | ForEach-Object {
                [pscustomobject]@{ Alias = $_.Groups['alias'].Value; Target = $_.Groups['target'].Value }
            })
    }

    AfterAll {
        Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
    }

    BeforeEach {
        $script:logLines.Clear()
        Mock Set-ItemProperty { throw "Set-ItemProperty reached in DryRun" }
        Mock Remove-ItemProperty { throw "Remove-ItemProperty reached in DryRun" }
        Mock New-Item { throw "New-Item reached in DryRun" }
        Mock Set-Service { throw "Set-Service reached in DryRun" }
        Mock Stop-Service { throw "Stop-Service reached in DryRun" }
        Mock Start-Process { throw "Start-Process reached in DryRun" }
    }

    It "resolves every alias to an existing entry" {
        $script:aliasPairs.Count | Should -BeGreaterThan 20
        $broken = foreach ($pair in $script:aliasPairs) {
            $resolved = Resolve-KaanTweakId -TweakId $pair.Alias
            if ($null -eq $resolved -or $resolved.Key -ne $pair.Target) { "$($pair.Alias) -> $($pair.Target)" }
        }
        $broken | Should -BeNullOrEmpty
    }

    It "resolves legacy combobox keys to a real state" -TestCases @(
        @{ Legacy = 'WPFTweaksDisableMpo'; Key = 'WPFMultiplaneOverlay' }
        @{ Legacy = 'WPFTweaksIPv46'; Key = 'WPFTweaksIPv6Mode' }
        @{ Legacy = 'WPFTweaksTeredo'; Key = 'WPFTweaksIPv6Mode' }
        @{ Legacy = 'WPFTweaksDisableIPv6'; Key = 'WPFTweaksIPv6Mode' }
    ) {
        param($Legacy, $Key)
        $resolved = Resolve-KaanTweakId -TweakId $Legacy
        $resolved.Key | Should -Be $Key
        $states = @($resolved.Entry.registry[0].Values.PSObject.Properties.Name)
        $states | Should -Contain $resolved.State
        $states | Should -Contain $resolved.UndoState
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

    It "applies a legacy combobox key in DryRun through the combobox definition" {
        (Invoke-KaanTweak -TweakId 'WPFTweaksDisableMpo' -DryRun) | Should -BeTrue
        (Undo-KaanTweak -TweakId 'WPFTweaksDisableIPv6' -DryRun) | Should -BeTrue
        ($script:logLines -join "`n") | Should -Match 'OverlayTestMode -> 5'
        ($script:logLines -join "`n") | Should -Match 'DisabledComponents -> <RemoveEntry>'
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
}
