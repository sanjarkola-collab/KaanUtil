#===========================================================================
# Tests - every tweak can be undone, and every tweak script parses
#===========================================================================
# Tweaks are data, not WPFTweak* functions: config\tweaks.json, crysistweaks.json and security.json
# describe registry values, services and scripts, and Invoke-WinUtilTweaks applies or undoes them.
# The undo path is therefore part of each entry: a registry item names the value to restore
# (OriginalValue, or "<RemoveEntry>"), a Combobox maps every choice including the Windows default,
# a service names its original startup type, and a script has an UndoScript. A few one-shot
# maintenance actions have nothing to undo; they are listed below with the reason, so a new tweak
# without an undo path fails here instead of being let through. Every script is parsed with the
# PowerShell parser of the edition running the tests (5.1 and 7 in CI and locally).

BeforeDiscovery {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:tweakEntries = foreach ($file in 'tweaks.json', 'crysistweaks.json', 'security.json') {
        $json = Get-Content -LiteralPath (Join-Path $repoRoot "config\$file") -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($property in $json.PSObject.Properties) {
            if ($property.Value -isnot [pscustomobject]) { continue }
            [pscustomobject]@{ File = $file; Name = $property.Name; Entry = $property.Value }
        }
    }
    $script:scriptCases = foreach ($tweak in $script:tweakEntries) {
        foreach ($kind in 'InvokeScript', 'UndoScript') {
            if ($tweak.Entry.$kind) {
                @{ File = $tweak.File; Name = $tweak.Name; Kind = $kind; Text = (@($tweak.Entry.$kind) -join "`n") }
            }
        }
    }
}

BeforeAll {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:entries = foreach ($file in 'tweaks.json', 'crysistweaks.json', 'security.json') {
        $json = Get-Content -LiteralPath (Join-Path $repoRoot "config\$file") -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($property in $json.PSObject.Properties) {
            if ($property.Value -isnot [pscustomobject]) { continue }
            [pscustomobject]@{ File = $file; Name = $property.Name; Entry = $property.Value }
        }
    }

    # Nothing to undo: these create a restore point or delete disposable files
    $script:oneShotActions = @{
        'WPFTweaksRestorePoint'    = 'creates a restore point, the safety net for the other tweaks'
        'WPFTweaksDiskCleanup'     = 'runs Disk Cleanup; removed update files cannot be put back'
        'WPFTweaksDeleteTempFiles' = 'deletes temporary files; there is nothing to restore'
    }
}

Describe "Tweak undo coverage" {
    It "finds tweaks to check in every config file" {
        foreach ($file in 'tweaks.json', 'crysistweaks.json', 'security.json') {
            @($script:entries | Where-Object File -eq $file).Count | Should -BeGreaterThan 0 -Because $file
        }
    }

    It "records the value to restore for every registry change" {
        $gaps = foreach ($tweak in $script:entries) {
            if ($tweak.Entry.Type -eq 'Combobox') { continue }
            foreach ($item in @($tweak.Entry.registry)) {
                if ($null -eq $item) { continue }
                $original = $item.PSObject.Properties['OriginalValue']
                if ($null -eq $original -or [string]::IsNullOrEmpty([string]$original.Value)) { "$($tweak.File) $($tweak.Name): $($item.Path)\$($item.Name)" }
            }
        }
        $gaps | Should -BeNullOrEmpty
    }

    It "maps every choice of a Combobox registry tweak, the first (Windows default) included" {
        $gaps = foreach ($tweak in @($script:entries | Where-Object { $_.Entry.Type -eq 'Combobox' -and $_.Entry.registry })) {
            $choices = @([string]$tweak.Entry.ComboItems -split '\|' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            if ($choices.Count -lt 2) { "$($tweak.Name): fewer than two choices"; continue }
            foreach ($item in @($tweak.Entry.registry)) {
                foreach ($choice in $choices) {
                    if ($null -eq $item.Values -or $null -eq $item.Values.PSObject.Properties[$choice]) { "$($tweak.Name): $($item.Name) has no value for '$choice'" }
                }
            }
        }
        $gaps | Should -BeNullOrEmpty
    }

    It "records the original startup type for every service change" {
        $gaps = foreach ($tweak in $script:entries) {
            foreach ($service in @($tweak.Entry.service)) {
                if ($service -and [string]::IsNullOrWhiteSpace([string]$service.OriginalType)) { "$($tweak.File) $($tweak.Name): $($service.Name)" }
            }
        }
        $gaps | Should -BeNullOrEmpty
    }

    It "gives every script tweak an UndoScript, except the listed one-shot actions" {
        $gaps = foreach ($tweak in $script:entries) {
            if ($tweak.Entry.InvokeScript -and -not $tweak.Entry.UndoScript -and -not $script:oneShotActions.ContainsKey($tweak.Name)) {
                "$($tweak.File) $($tweak.Name)"
            }
        }
        $gaps | Should -BeNullOrEmpty
    }

    It "lists only one-shot actions that still exist and still have no undo" {
        foreach ($name in $script:oneShotActions.Keys) {
            $tweak = $script:entries | Where-Object Name -eq $name | Select-Object -First 1
            $tweak | Should -Not -BeNullOrEmpty -Because "$name is on the one-shot list"
            $tweak.Entry.InvokeScript | Should -Not -BeNullOrEmpty
            $tweak.Entry.UndoScript | Should -BeNullOrEmpty -Because "$name has an undo now; take it off the list"
        }
    }

    It "parses <File> <Name> <Kind> without errors" -ForEach $script:scriptCases {
        $tokens = $null
        $errors = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($Text, [ref]$tokens, [ref]$errors)
        @($errors | ForEach-Object { "$($_.Extent.StartLineNumber): $($_.Message)" }) | Should -BeNullOrEmpty
    }

    It "gives every CrysisTweaks entry an undo: a branch of Invoke-KaanCrysisTweak that reads `$Undo, or declarative data" {
        $path = Join-Path (Resolve-Path (Join-Path $PSScriptRoot "..")).Path "functions\public\Invoke-KaanCrysisTweak.ps1"
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$null, [ref]$null)
        $function = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Invoke-KaanCrysisTweak' }, $true)
        $switch = $function.Find({ param($n) $n -is [System.Management.Automation.Language.SwitchStatementAst] -and $n.Condition.Extent.Text -match '\$TweakKey' }, $true)
        $switch | Should -Not -BeNullOrEmpty

        $branches = @{}
        foreach ($clause in $switch.Clauses) {
            $key = [string]$clause.Item1.Value
            $readsUndo = $null -ne $clause.Item2.Find({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.VariablePath.UserPath -eq 'Undo' }, $true)
            $branches[$key] = $readsUndo
        }
        @($branches.Keys | Where-Object { -not $branches[$_] }) | Should -BeNullOrEmpty -Because "every hand-written branch must apply and undo"

        $gaps = foreach ($tweak in @($script:entries | Where-Object { $_.File -eq 'crysistweaks.json' -and $_.Name -ne '_meta' })) {
            if ($branches.ContainsKey($tweak.Name)) { continue }
            $declarative = $false
            foreach ($field in 'registry', 'service', 'ScheduledTask') {
                if (@($tweak.Entry.$field | Where-Object { $null -ne $_ }).Count -gt 0) { $declarative = $true }
            }
            if (-not $declarative) { $tweak.Name }
        }
        $gaps | Should -BeNullOrEmpty
    }

    It "pairs every UndoScript with an InvokeScript" {
        $orphans = foreach ($tweak in $script:entries) {
            if ($tweak.Entry.UndoScript -and -not $tweak.Entry.InvokeScript -and -not $tweak.Entry.registry -and -not $tweak.Entry.service) { "$($tweak.File) $($tweak.Name)" }
        }
        $orphans | Should -BeNullOrEmpty
    }
}
