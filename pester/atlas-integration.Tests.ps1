#===========================================================================
# Tests - Two-Layer AtlasOS v0.6.2+ Integration (Katman A + Katman B)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    . (Join-Path $script:repoRoot 'functions\private\Invoke-KaanPolicyLedger.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanAtlasProfile.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanAtlasManager.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Set-KaanWin32PrioritySeparation.ps1')
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
    function Invoke-KaanRestorePoint { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($Description, [switch]$DryRun) $null = $Description, $DryRun; return $true }
    function Invoke-KaanStateSnapshot { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param() return $true }
    function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($Path, $Name, $Type, $Value, $Owner, [switch]$DryRun) $null = $Path, $Name, $Type, $Value, $Owner, $DryRun; return $true }
    function Invoke-KaanCrysisTweak { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($TweakKey, [switch]$Undo, [switch]$DryRun) $null = $TweakKey, $Undo, $DryRun; return $true }
    function Invoke-KaanTweak { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($TweakId, [switch]$DryRun) $null = $TweakId, $DryRun; return $true }
    function Undo-KaanTweak { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($TweakId, [switch]$DryRun) $null = $TweakId, $DryRun; return $true }
    function Test-KaanIsMobileChassis { return $false }
    function Invoke-KaanNativeTool { param($FilePath, $Arguments, $Component, $What) $null = $FilePath, $Arguments, $Component, $What; return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' } }

    $script:atlasCfg = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\atlas_profile.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:tweaksCfg = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\tweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:kaanTweaksCfg = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaantweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:prevSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue
    function script:Reset-AtlasTestSync {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun  = $false
            Offline = $false
            configs = @{
                atlas_profile = $script:atlasCfg
                tweaks        = $script:tweaksCfg
                crysistweaks  = $script:kaanTweaksCfg
                kaantweaks    = $script:kaanTweaksCfg
            }
        }))
    }
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value $script:prevSync
}

Describe 'AtlasOS config single-owner contract & security defaults' {
    It 'keeps Microsoft Defender enabled and CPU Mitigations on default' {
        $script:atlasCfg._meta.securityDefaults.defenderDefault | Should -Be 'defender-enable'
        $script:atlasCfg._meta.securityDefaults.mitigationsDefault | Should -Be 'mitigations-default'
        $script:atlasCfg._meta.securityDefaults.vbsDisableRequiresExplicitOptIn | Should -BeTrue
        $script:atlasCfg.OptionalRiskyToggles.DisableVbsCoreIsolation.enabledByDefault | Should -BeFalse
    }

    It 'has zero overlapping registry Path|Name keys with tweaks.json or kaantweaks.json' {
        $existing = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($cfg in @($script:tweaksCfg, $script:kaanTweaksCfg)) {
            foreach ($prop in $cfg.PSObject.Properties) {
                if ($prop.Name -eq '_meta') { continue }
                foreach ($reg in @($prop.Value.registry)) {
                    if ($null -ne $reg -and $reg.Path -and $reg.Name) {
                        [void]$existing.Add((ConvertTo-KaanPolicyKey -Path ([string]$reg.Path) -Name ([string]$reg.Name)))
                    }
                }
            }
        }

        $collisions = @()
        foreach ($subProp in $script:atlasCfg.Submodules.PSObject.Properties) {
            foreach ($reg in @($subProp.Value.registry)) {
                if ($null -ne $reg -and $reg.Path -and $reg.Name) {
                    $k = ConvertTo-KaanPolicyKey -Path ([string]$reg.Path) -Name ([string]$reg.Name)
                    if ($existing.Contains($k)) { $collisions += "$($subProp.Name):$k" }
                }
            }
            foreach ($reg in @($subProp.Value.desktopOnlyRegistry)) {
                if ($null -ne $reg -and $reg.Path -and $reg.Name) {
                    $k = ConvertTo-KaanPolicyKey -Path ([string]$reg.Path) -Name ([string]$reg.Name)
                    if ($existing.Contains($k)) { $collisions += "$($subProp.Name):$k" }
                }
            }
            foreach ($reg in @($subProp.Value.securityUpdatesOnlyRegistry)) {
                if ($null -ne $reg -and $reg.Path -and $reg.Name) {
                    $k = ConvertTo-KaanPolicyKey -Path ([string]$reg.Path) -Name ([string]$reg.Name)
                    if ($existing.Contains($k)) { $collisions += "$($subProp.Name):$k" }
                }
            }
        }
        $collisions | Should -BeNullOrEmpty
    }
}

Describe 'Invoke-KaanAtlasProfile' {
    BeforeEach { Reset-AtlasTestSync }
    It 'performs zero writes in -DryRun mode and preserves Defender/Mitigations' {
        Mock Set-KaanRegistry { }
        Mock Set-KaanPolicyBundle { return $true }
        Mock Invoke-KaanNativeTool { return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' } }

        $res = Invoke-KaanAtlasProfile -DryRun

        $res.Success | Should -BeTrue
        $res.DryRun | Should -BeTrue
        $res.DefenderPreserved | Should -BeTrue
        $res.MitigationsKept | Should -BeTrue
        $res.VbsDisabled | Should -BeFalse
        Should -Invoke Set-KaanRegistry -Times 0 -Exactly
        Should -Invoke Invoke-KaanNativeTool -Times 0 -Exactly
    }

    It 'does not disable VBS/Core Isolation unless -ConfirmDisableVbs is passed' {
        Mock Set-KaanPolicyBundle { param($BundleName) $null = $BundleName; return $true }
        Mock Invoke-KaanNativeTool { return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' } }

        $res = Invoke-KaanAtlasProfile -Submodules @('AtlasUsability') -SkipBackup
        $res.VbsDisabled | Should -BeFalse
        Should -Invoke Set-KaanPolicyBundle -Times 0 -ParameterFilter { $BundleName -eq 'AtlasVbsDisable' }
    }

    It 'protects laptop battery by skipping desktop-only PowerThrottling' {
        Mock Test-KaanIsMobileChassis { return $true }
        Mock Set-KaanPolicyBundle { param($BundleName) $null = $BundleName; return $true }
        Mock Invoke-KaanNativeTool { return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' } }

        $res = Invoke-KaanAtlasProfile -Submodules @('AtlasLatencyHardware') -SkipBackup
        $res.IsLaptop | Should -BeTrue
        Should -Invoke Set-KaanPolicyBundle -Times 0 -ParameterFilter { $BundleName -eq 'AtlasPowerThrottling' }
    }
}

Describe 'Test-KaanAtlasPrerequisites build matrix and laptop/AV checks' {
    It 'blocks unsupported build <Build> and allows supported build <Build>' -ForEach @(
        @{ Build = 22631; Expected = $false }
        @{ Build = 26100; Expected = $false }
        @{ Build = 26200; Expected = $true }
        @{ Build = 26300; Expected = $true }
    ) {
        $res = Test-KaanAtlasPrerequisites -OsBuild $Build -IsMobile $false -OnAcPower $true -ThirdPartyAv @()
        $res.BuildSupported | Should -Be $Expected
        $res.Passed | Should -Be $Expected
    }

    It 'blocks when laptop is on battery and passes when plugged in' {
        $onBat = Test-KaanAtlasPrerequisites -OsBuild 26200 -IsMobile $true -OnAcPower $false -ThirdPartyAv @()
        $onBat.Passed | Should -BeFalse
        $onAc = Test-KaanAtlasPrerequisites -OsBuild 26200 -IsMobile $true -OnAcPower $true -ThirdPartyAv @()
        $onAc.Passed | Should -BeTrue
    }

    It 'warns and fails prerequisites when third-party AV is present' {
        $res = Test-KaanAtlasPrerequisites -OsBuild 26200 -IsMobile $false -OnAcPower $true -ThirdPartyAv @('ExampleAV')
        $res.Passed | Should -BeFalse
        ($res.Issues -join ' ') | Should -Match 'ExampleAV'
    }
}

Describe 'Get-KaanAtlasInstallationStatus' {
    It 'detects AtlasDesktop folder and returns conflicting KaanUtil tweaks' {
        $fakeWin = Join-Path $TestDrive 'WinAtlas'
        $null = New-Item -ItemType Directory -Path (Join-Path $fakeWin 'AtlasDesktop') -Force

        $st = Get-KaanAtlasInstallationStatus -WindowsDirectory $fakeWin
        $st.IsInstalled | Should -BeTrue
        $st.ConflictingTweaks.Count | Should -BeGreaterThan 0
        $st.BadgeText | Should -Match 'AtlasOS Kurulu'
    }

    It 'reports not installed when AtlasDesktop is absent' {
        $fakeWin = Join-Path $TestDrive 'WinClean'
        $null = New-Item -ItemType Directory -Path $fakeWin -Force

        $st = Get-KaanAtlasInstallationStatus -WindowsDirectory $fakeWin
        $st.IsInstalled | Should -BeFalse
    }

    It 'does not emit vTespit Edildi when AtlasDesktop exists without a version registry value' {
        $fakeWin = Join-Path $TestDrive 'WinAtlasNoReg'
        $null = New-Item -ItemType Directory -Path (Join-Path $fakeWin 'AtlasDesktop') -Force

        $st = Get-KaanAtlasInstallationStatus -WindowsDirectory $fakeWin
        $st.IsInstalled | Should -BeTrue
        $st.BadgeText | Should -Not -Match 'vTespit Edildi'
    }
}

Describe 'AtlasOS deep-audit regressions' {
    BeforeEach { Reset-AtlasTestSync }

    It 'completes full 4-submodule Apply and Undo in -DryRun with zero failures' {
        Mock Set-KaanPolicyBundle { return $true }
        Mock Restore-KaanPolicyBundle { return $true }
        Mock Invoke-KaanNativeTool { return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' } }

        $applyRes = Invoke-KaanAtlasProfile -DryRun
        $applyRes.Success | Should -BeTrue
        $applyRes.FailedSubmodules | Should -BeNullOrEmpty
        $applyRes.AppliedSubmodules.Count | Should -Be 4

        $undoRes = Invoke-KaanAtlasProfile -Undo -DryRun
        $undoRes.Success | Should -BeTrue
        $undoRes.FailedSubmodules | Should -BeNullOrEmpty
        $undoRes.AppliedSubmodules.Count | Should -Be 4
    }

    It 'treats Win32_Battery BatteryStatus=6 (Charging) as plugged in' {
        Mock Get-CimInstance { return [pscustomobject]@{ BatteryStatus = 6 } }
        $res = Test-KaanAtlasPrerequisites -OsBuild 26200 -IsMobile $true -ThirdPartyAv @()
        $res.PluggedIn | Should -BeTrue
        $res.Passed | Should -BeTrue
    }
}
