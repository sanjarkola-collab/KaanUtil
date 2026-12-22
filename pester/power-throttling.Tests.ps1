#===========================================================================
# Dedicated Test Suite - R2 Power Throttling Engine & Reversibility
# Pester 5.8.0 Syntax
#===========================================================================

Describe "Power Throttling Engine Suite" -Tag "PowerThrottling" {
    BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:configRoot = Join-Path $script:repoRoot "config"

    # Dot-source required functions
    . (Join-Path $script:repoRoot "functions\private\Write-WinUtilLog.ps1")
    . (Join-Path $script:repoRoot "functions\private\Write-KaanUiLog.ps1")
    . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistry.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
    . (Join-Path $script:repoRoot "functions\private\Resolve-KaanTweakId.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanPowerThrottling.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanPowerThrottling.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")

    # Load configuration files for schema and resolution tests
    function script:Read-KaanConfigFile {
        param([string]$Name)
        $path = Join-Path $script:configRoot "$Name.json"
        if (Test-Path -LiteralPath $path) {
            Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        }
    }

    $script:configs = @{}
    foreach ($file in Get-ChildItem -LiteralPath $script:configRoot -Filter "*.json") {
        $script:configs[$file.BaseName] = Read-KaanConfigFile -Name $file.BaseName
    }
    if ($script:configs.ContainsKey('kaanconfig') -and -not $script:configs.ContainsKey('crysisconfig')) { $script:configs['crysisconfig'] = $script:configs['kaanconfig'] }
    if ($script:configs.ContainsKey('kaantweaks') -and -not $script:configs.ContainsKey('crysistweaks')) { $script:configs['crysistweaks'] = $script:configs['kaantweaks'] }

    $script:kernelPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling"
    $script:gpoPath    = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System"
}

    Context "Power Throttling Engine - Configuration Schema Integrity" -Tag "Config", "Schema" {
    It "config/tweaks.json deduplicates WPFTweaksDisablePowerThrottling into WPFTweaksPowerThrottling via legacy alias" {
        $tweaks = $script:configs["tweaks"]
        $tweaks | Should -Not -BeNullOrEmpty
        $tweaks.PSObject.Properties["WPFTweaksDisablePowerThrottling"] | Should -BeNullOrEmpty

        $prevSync = Get-Variable -Name sync -Scope Global -ValueOnly -ErrorAction SilentlyContinue
        try {
            $global:sync = [hashtable]::Synchronized(@{ configs = $script:configs })
            $resolved = Resolve-KaanTweakId -TweakId "WPFTweaksDisablePowerThrottling"
            $resolved.Key | Should -Be "WPFTweaksPowerThrottling"
            $resolved.ConfigName | Should -Be "crysistweaks"
        } finally {
            if ($null -eq $prevSync) {
                Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            } else {
                $global:sync = $prevSync
            }
        }
    }

    It "config/crysistweaks.json contains valid WPFTweaksPowerThrottling definition" {
        $crysis = $script:configs["crysistweaks"]
        $crysis | Should -Not -BeNullOrEmpty
        $entry = $crysis.WPFTweaksPowerThrottling
        $entry | Should -Not -BeNullOrEmpty

        $entry.Content | Should -Not -BeNullOrEmpty
        $entry.Description | Should -Not -BeNullOrEmpty
        $entry.function | Should -Be "Invoke-KaanCrysisTweak"
        $entry.Type | Should -Be "Checkbox"
        $entry.ExclusiveGroup | Should -Be "PowerThrottling"
        $entry.Risk | Should -Be "safe"
        $entry.Tags | Should -Contain "Kernel"
        $entry.Tags | Should -Contain "Latency"
        $entry.Tags | Should -Contain "Reversible"
    }

    It "config/preset.json omits WPFTweaksPowerThrottling from Standard and Advanced presets to preserve Win11 Thread Director EcoQoS" {
        $preset = $script:configs["preset"]
        $preset | Should -Not -BeNullOrEmpty

        $standardPreset = $preset.Standard
        $standardPreset | Should -Not -BeNullOrEmpty
        $standardPreset | Should -Not -Contain "WPFTweaksPowerThrottling"

        $advancedPreset = $preset.Advanced
        $advancedPreset | Should -Not -BeNullOrEmpty
        $advancedPreset | Should -Not -Contain "WPFTweaksPowerThrottling"
    }
}

    Context "Power Throttling Engine - Execution & Registry Mutator" -Tag "Execution", "Registry" {
    BeforeEach {
        $script:regCalls = [System.Collections.Generic.List[hashtable]]::new()
        $script:mockRegResult = $true

        Mock Set-KaanRegistry {
            param($Path, $Name, $Type, $Value, $Owner, $DryRun)
            $script:regCalls.Add(@{
                Path   = $Path
                Name   = $Name
                Type   = $Type
                Value  = $Value
                Owner  = $Owner
                DryRun = $DryRun
            })
            return $script:mockRegResult
        }

        $script:savedSync = $global:sync
        $global:sync = [hashtable]::Synchronized(@{
            DryRun  = $false
            configs = $script:configs
        })
    }

    AfterEach {
        $global:sync = $script:savedSync
    }

    It "Invoke-KaanPowerThrottling sets PowerThrottlingOff=1 in Kernel and GPO paths" {
        $result = Invoke-KaanPowerThrottling -DryRun:$false
        $result | Should -BeTrue

        $script:regCalls.Count | Should -Be 2

        $kernel = $script:regCalls | Where-Object { $_.Path -eq $script:kernelPath }
        $kernel | Should -Not -BeNullOrEmpty
        $kernel.Name | Should -Be "PowerThrottlingOff"
        $kernel.Value | Should -Be 1
        $kernel.Type | Should -Be "DWord"
        $kernel.Owner | Should -Be "PowerThrottling"
        $kernel.DryRun | Should -BeFalse

        $gpo = $script:regCalls | Where-Object { $_.Path -eq $script:gpoPath }
        $gpo | Should -Not -BeNullOrEmpty
        $gpo.Name | Should -Be "PowerThrottlingOff"
        $gpo.Value | Should -Be 1
        $gpo.Type | Should -Be "DWord"
        $gpo.Owner | Should -Be "PowerThrottling"
        $gpo.DryRun | Should -BeFalse
    }

    It "Invoke-KaanPowerThrottling -DryRun passes DryRun=True without performing real mutations" {
        $result = Invoke-KaanPowerThrottling -DryRun
        $result | Should -BeTrue

        $script:regCalls.Count | Should -Be 2
        foreach ($call in $script:regCalls) {
            $call.DryRun | Should -BeTrue
        }
    }

    It "Invoke-KaanPowerThrottling respects sync.DryRun = True when switch is not explicitly passed" {
        $global:sync.DryRun = $true
        $result = Invoke-KaanPowerThrottling
        $result | Should -BeTrue

        $script:regCalls.Count | Should -Be 2
        foreach ($call in $script:regCalls) {
            $call.DryRun | Should -BeTrue
        }
    }

    It "Invoke-KaanPowerThrottling returns False if registry configuration fails" {
        $script:mockRegResult = $false
        $result = Invoke-KaanPowerThrottling -DryRun:$false
        $result | Should -BeFalse
    }

    It "Restore-KaanPowerThrottling removes PowerThrottlingOff via <RemoveEntry> from both paths" {
        $result = Restore-KaanPowerThrottling -DryRun:$false
        $result | Should -BeTrue

        $script:regCalls.Count | Should -Be 2

        $kernel = $script:regCalls | Where-Object { $_.Path -eq $script:kernelPath }
        $kernel | Should -Not -BeNullOrEmpty
        $kernel.Name | Should -Be "PowerThrottlingOff"
        $kernel.Value | Should -Be "<RemoveEntry>"
        $kernel.Owner | Should -Be "PowerThrottling"
        $kernel.DryRun | Should -BeFalse

        $gpo = $script:regCalls | Where-Object { $_.Path -eq $script:gpoPath }
        $gpo | Should -Not -BeNullOrEmpty
        $gpo.Name | Should -Be "PowerThrottlingOff"
        $gpo.Value | Should -Be "<RemoveEntry>"
        $gpo.Owner | Should -Be "PowerThrottling"
        $gpo.DryRun | Should -BeFalse
    }

    It "Restore-KaanPowerThrottling -DryRun passes DryRun=True without mutating registry" {
        $result = Restore-KaanPowerThrottling -DryRun
        $result | Should -BeTrue

        $script:regCalls.Count | Should -Be 2
        foreach ($call in $script:regCalls) {
            $call.DryRun | Should -BeTrue
        }
    }

    It "Restore-KaanPowerThrottling returns False if registry removal fails" {
        $script:mockRegResult = $false
        $result = Restore-KaanPowerThrottling -DryRun:$false
        $result | Should -BeFalse
    }
}

    Context "Power Throttling Engine - Alias Resolution via Resolve-KaanTweakId" -Tag "Resolution" {
    BeforeAll {
        $script:savedSync = $global:sync
        $global:sync = [hashtable]::Synchronized(@{
            configs = $script:configs
            DryRun  = $false
        })
    }

    AfterAll {
        $global:sync = $script:savedSync
    }

    It "Resolves alias 'PowerThrottling' to WPFTweaksPowerThrottling in crysistweaks" {
        $resolved = Resolve-KaanTweakId -TweakId "PowerThrottling"
        $resolved | Should -Not -BeNullOrEmpty
        @($resolved).Count | Should -Be 1
        $resolved[0].Key | Should -Be "WPFTweaksPowerThrottling"
        $resolved[0].ConfigName | Should -Be "crysistweaks"
    }

    It "Resolves alias 'DisablePowerThrottling' to WPFTweaksPowerThrottling in crysistweaks" {
        $resolved = Resolve-KaanTweakId -TweakId "DisablePowerThrottling"
        $resolved | Should -Not -BeNullOrEmpty
        @($resolved).Count | Should -Be 1
        $resolved[0].Key | Should -Be "WPFTweaksPowerThrottling"
        $resolved[0].ConfigName | Should -Be "crysistweaks"
    }

    It "Resolves canonical key 'WPFTweaksPowerThrottling' directly" {
        $resolved = Resolve-KaanTweakId -TweakId "WPFTweaksPowerThrottling"
        $resolved | Should -Not -BeNullOrEmpty
        @($resolved).Count | Should -Be 1
        $resolved[0].Key | Should -Be "WPFTweaksPowerThrottling"
        $resolved[0].ConfigName | Should -Be "crysistweaks"
    }

    It "Resolves aliases with case insensitivity (ordinal ignore case)" {
        $resolvedUpper = Resolve-KaanTweakId -TweakId "POWERTHROTTLING"
        $resolvedUpper | Should -Not -BeNullOrEmpty
        $resolvedUpper[0].Key | Should -Be "WPFTweaksPowerThrottling"

        $resolvedLower = Resolve-KaanTweakId -TweakId "disablepowerthrottling"
        $resolvedLower | Should -Not -BeNullOrEmpty
        $resolvedLower[0].Key | Should -Be "WPFTweaksPowerThrottling"
    }

    It "Returns nothing when TweakId is empty, null or whitespace" {
        $resNull = Resolve-KaanTweakId -TweakId $null
        $resNull | Should -BeNullOrEmpty

        $resEmpty = Resolve-KaanTweakId -TweakId ""
        $resEmpty | Should -BeNullOrEmpty

        $resWs = Resolve-KaanTweakId -TweakId "   "
        $resWs | Should -BeNullOrEmpty
    }
}

    Context "Power Throttling Engine - Invoke-KaanCrysisTweak Dispatch & Undo" -Tag "Dispatch" {
    BeforeEach {
        $script:applyCalled = $false
        $script:applyDryRun = $false
        $script:applyReturn = $true

        $script:undoCalled  = $false
        $script:undoDryRun  = $false
        $script:undoReturn  = $true

        Mock Invoke-KaanPowerThrottling {
            param([switch]$DryRun)
            $script:applyCalled = $true
            $script:applyDryRun = [bool]$DryRun
            return $script:applyReturn
        }

        Mock Restore-KaanPowerThrottling {
            param([switch]$DryRun)
            $script:undoCalled = $true
            $script:undoDryRun = [bool]$DryRun
            return $script:undoReturn
        }

        $script:savedSync = $global:sync
        $global:sync = [hashtable]::Synchronized(@{
            configs = $script:configs
            DryRun  = $false
        })
    }

    AfterEach {
        $global:sync = $script:savedSync
    }

    It "Invoke-KaanCrysisTweak executes Invoke-KaanPowerThrottling when applying WPFTweaksPowerThrottling" {
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksPowerThrottling" -DryRun:$false
        $res | Should -BeTrue
        $script:applyCalled | Should -BeTrue
        $script:applyDryRun | Should -BeFalse
        $script:undoCalled | Should -BeFalse
    }

    It "Invoke-KaanCrysisTweak with -Undo executes Restore-KaanPowerThrottling" {
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksPowerThrottling" -Undo -DryRun:$false
        $res | Should -BeTrue
        $script:undoCalled | Should -BeTrue
        $script:undoDryRun | Should -BeFalse
        $script:applyCalled | Should -BeFalse
    }

    It "Invoke-KaanCrysisTweak forwards -DryRun flag to Invoke-KaanPowerThrottling" {
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksPowerThrottling" -DryRun
        $res | Should -BeTrue
        $script:applyCalled | Should -BeTrue
        $script:applyDryRun | Should -BeTrue
    }

    It "Invoke-KaanCrysisTweak forwards -DryRun flag to Restore-KaanPowerThrottling on -Undo" {
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksPowerThrottling" -Undo -DryRun
        $res | Should -BeTrue
        $script:undoCalled | Should -BeTrue
        $script:undoDryRun | Should -BeTrue
    }

    It "Invoke-KaanCrysisTweak returns False when Invoke-KaanPowerThrottling fails" {
        $script:applyReturn = $false
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksPowerThrottling" -DryRun:$false
        $res | Should -BeFalse
    }

    It "Invoke-KaanCrysisTweak returns False when Restore-KaanPowerThrottling fails on -Undo" {
        $script:undoReturn = $false
        $res = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksPowerThrottling" -Undo -DryRun:$false
        $res | Should -BeFalse
    }
}
}
