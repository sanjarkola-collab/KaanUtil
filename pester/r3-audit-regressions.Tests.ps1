#===========================================================================
# Tests - R3 Audit Regressions (Packages, SettingsPageVisibility, Batch Polarity, Retired Tweaks)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:configRoot = Join-Path $script:repoRoot "config"
    $script:functionsRoot = Join-Path $script:repoRoot "functions"

    function script:Read-Utf8Json {
        param([string]$RelativePath)
        $fullPath = Join-Path $script:repoRoot $RelativePath
        return ([IO.File]::ReadAllText($fullPath, [Text.Encoding]::UTF8) | ConvertFrom-Json)
    }

    function script:Read-Utf8Text {
        param([string]$RelativePath)
        return [IO.File]::ReadAllText((Join-Path $script:repoRoot $RelativePath), [Text.Encoding]::UTF8)
    }

    function script:Backup-GlobalStubTargets {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
        param([string[]]$Names)
        $snap = @{}
        foreach ($n in $Names) {
            $item = Get-Item -LiteralPath ("Function:\" + $n) -ErrorAction SilentlyContinue
            $snap[$n] = if ($null -ne $item) { $item.ScriptBlock } else { $null }
        }
        return $snap
    }

    function script:Restore-GlobalStubTargets {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
        param([hashtable]$Snapshot)
        if ($null -eq $Snapshot) { return }
        foreach ($entry in $Snapshot.GetEnumerator()) {
            $fnName = [string]$entry.Key
            $fnPath = "Function:\" + $fnName
            Remove-Item -LiteralPath $fnPath -Force -ErrorAction SilentlyContinue
            if ($null -ne $entry.Value) {
                $restoreScript = [scriptblock]::Create(('param($__sb) ${function:global:' + $fnName + '} = $__sb'))
                & $restoreScript $entry.Value
            }
        }
    }
}

Describe "R3-3 applications.json and Get-WinUtilSelectedPackages" {
    BeforeAll {
        $script:r33StubSnapshot = Backup-GlobalStubTargets -Names @('Step-WinUtilJob')
        $script:apps = Read-Utf8Json "config\applications.json"
        . (Join-Path $script:functionsRoot "private\Get-WinUtilSelectedPackages.ps1")
        function global:Step-WinUtilJob { param($State) $null = $State  }
    }

    AfterAll {
        Restore-GlobalStubTargets -Snapshot $script:r33StubSnapshot
    }

    It "has zero semicolons in any choco, winget, or scoop package ID" {
        $badIds = [System.Collections.Generic.List[string]]::new()
        foreach ($prop in $script:apps.PSObject.Properties) {
            if ($prop.Name.StartsWith("_")) { continue }
            foreach ($mgr in @("choco", "winget", "scoop")) {
                $val = [string]$prop.Value.$mgr
                if ($val -like "*;*") {
                    $badIds.Add("$($prop.Name).$mgr=$val")
                }
            }
        }
        $badIds | Should -BeNullOrEmpty
    }

    It "fixes deprecated/broken package IDs and removes Ghostty.Ghostty" {
        $script:apps.PSObject.Properties.Name | Should -Not -Contain "ghostty"
        $rawApps = Read-Utf8Text "config\applications.json"
        $rawApps | Should -Not -Match "Ghostty\.Ghostty"
        $rawApps | Should -Not -Match "git;github-desktop"
        $rawApps | Should -Not -Match '"teamviewer9"'

        $script:apps.teams.winget | Should -Be "Microsoft.Teams"
        $script:apps.githubdesktop.choco | Should -Be "github-desktop"
        $script:apps."mpc-qt".choco | Should -Be "mpc-qt"
        $script:apps.teamviewer.choco | Should -Be "teamviewer"
    }

    It "never places a choco package ID into Packages.Scoop under Scoop preference" {
        $pkgs = @(
            [pscustomobject]@{ scoop = "git"; choco = "git.install"; winget = "Git.Git" },
            [pscustomobject]@{ scoop = "na"; choco = "github-desktop"; winget = "GitHub.GitHubDesktop" },
            [pscustomobject]@{ scoop = ""; choco = "na"; winget = "Microsoft.Teams" }
        )
        $selected = Get-WinUtilSelectedPackages -PackageList $pkgs -Preference "Scoop"

        @($selected.Scoop) | Should -Be @("git")
        @($selected.Scoop) | Should -Not -Contain "github-desktop"
        @($selected.Choco) | Should -Be @("github-desktop")
        @($selected.Winget) | Should -Be @("Microsoft.Teams")
    }
}

Describe "R3-1 SettingsPageVisibility token safety" {
    BeforeAll {
        $script:r31StubSnapshot = Backup-GlobalStubTargets -Names @(
            'Write-KaanUiLog',
            'Write-WinUtilLog',
            'Set-KaanWindowsUpdateService',
            'Restore-KaanUpdateTaskState'
        )
        $script:tweaks = Read-Utf8Json "config\tweaks.json"
        . (Join-Path $script:functionsRoot "private\Set-KaanSettingsPageVisibility.ps1")
        . (Join-Path $script:functionsRoot "public\Invoke-WPFUpdatesdefault.ps1")
        function global:Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
        function global:Write-WinUtilLog { param($Component, $Message, $Level) $null = $Component, $Message, $Level  }
        function global:Set-KaanWindowsUpdateService { param($Name, $StartupType, [switch]$Start); $null = $Name, $StartupType, $Start;  $true }
        function global:Restore-KaanUpdateTaskState { param($TaskPaths); $null = $TaskPaths;  $true }
    }

    AfterAll {
        Restore-GlobalStubTargets -Snapshot $script:r31StubSnapshot
    }

    It "removes raw SettingsPageVisibility registry blocks and show: tokens from WPFToggleHideSettingsHome and WPFTweaksWindowsAI" {
        foreach ($key in @("WPFToggleHideSettingsHome", "WPFTweaksWindowsAI")) {
            $entry = $script:tweaks.$key
            $regEntries = @($entry.registry | Where-Object { $_.Name -eq "SettingsPageVisibility" })
            $regEntries | Should -BeNullOrEmpty

            $scriptsText = (@($entry.InvokeScript) + @($entry.UndoScript)) -join "`n"
            $scriptsText | Should -Not -Match "show:[A-Za-z]"
            $scriptsText | Should -Match "Set-KaanSettingsPageVisibility"
        }
    }

    It "merges hide tokens cleanly, stays idempotent, and removes the property when empty" {
        $script:fakeReg = @{}

        Mock Test-Path {
            param($Path, $LiteralPath)
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            return $script:fakeReg.ContainsKey($p)
        }
        Mock New-Item {
            param($Path, [switch]$Force, $ErrorAction); $null = $Force, $ErrorAction;
            if (-not $script:fakeReg.ContainsKey($Path)) { $script:fakeReg[$Path] = @{} }
        }
        Mock Get-ItemProperty {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $Name, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) {
                return [pscustomobject]$script:fakeReg[$p]
            }
            return $null
        }
        Mock Set-ItemProperty {
            param($Path, $LiteralPath, $Name, $Type, $Value, [switch]$Force, $ErrorAction); $null = $Type, $Force, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if (-not $script:fakeReg.ContainsKey($p)) { $script:fakeReg[$p] = @{} }
            $script:fakeReg[$p][$Name] = $Value
        }
        Mock Remove-ItemProperty {
            param($Path, $LiteralPath, $Name, [switch]$Force); $null = $Force;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) {
                foreach ($n in @($Name)) {
                    $script:fakeReg[$p].Remove([string]$n)
                }
            }
        }

        $hklm = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"
        $hkcu = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
        $script:fakeReg[$hkcu] = @{ SettingsPageVisibility = "show:home" }

        Set-KaanSettingsPageVisibility -Page "home" -Action Hide | Should -BeTrue
        $script:fakeReg[$hklm]["SettingsPageVisibility"] | Should -Be "hide:home"
        $script:fakeReg[$hkcu].ContainsKey("SettingsPageVisibility") | Should -BeFalse

        Set-KaanSettingsPageVisibility -Page "aicomponents" -Action Hide | Should -BeTrue
        $script:fakeReg[$hklm]["SettingsPageVisibility"] | Should -Be "hide:home;aicomponents"

        # Idempotent re-hide
        Set-KaanSettingsPageVisibility -Page "HOME" -Action Hide | Should -BeTrue
        $script:fakeReg[$hklm]["SettingsPageVisibility"] | Should -Be "hide:home;aicomponents"

        # Remove one token
        Set-KaanSettingsPageVisibility -Page "home" -Action Show | Should -BeTrue
        $script:fakeReg[$hklm]["SettingsPageVisibility"] | Should -Be "hide:aicomponents"

        # Remove last token -> property removed, never writes show:
        Set-KaanSettingsPageVisibility -Page "aicomponents" -Action Show | Should -BeTrue
        $script:fakeReg[$hklm].ContainsKey("SettingsPageVisibility") | Should -BeFalse
    }

    It "preserves showonly: policies and refuses to empty showonly: completely" {
        $script:fakeReg = @{
            "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" = @{
                SettingsPageVisibility = "showonly:privacy;about"
            }
        }

        Mock Test-Path {
            param($Path, $LiteralPath)
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            return $script:fakeReg.ContainsKey($p)
        }
        Mock Get-ItemProperty {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $Name, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) { return [pscustomobject]$script:fakeReg[$p] }
            return $null
        }
        Mock Set-ItemProperty {
            param($Path, $LiteralPath, $Name, $Type, $Value, [switch]$Force, $ErrorAction); $null = $Type, $Force, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if (-not $script:fakeReg.ContainsKey($p)) { $script:fakeReg[$p] = @{} }
            $script:fakeReg[$p][$Name] = $Value
        }

        $hklm = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"
        Set-KaanSettingsPageVisibility -Page "privacy" -Action Hide | Should -BeTrue
        $script:fakeReg[$hklm]["SettingsPageVisibility"] | Should -Be "showonly:about"

        # Removing the last remaining showonly page keeps valid non-empty state
        Set-KaanSettingsPageVisibility -Page "about" -Action Hide | Should -BeTrue
        $script:fakeReg[$hklm]["SettingsPageVisibility"] | Should -Be "showonly:about"

        # Adding a page back to showonly
        Set-KaanSettingsPageVisibility -Page "network" -Action Show | Should -BeTrue
        $script:fakeReg[$hklm]["SettingsPageVisibility"] | Should -Be "showonly:about;network"
    }

    It "evaluates Test-KaanSettingsPageHidden accurately for hide: and showonly: policies" {
        $script:fakeReg = @{
            "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" = @{
                SettingsPageVisibility = "hide:home;aicomponents"
            }
        }

        Mock Test-Path {
            param($Path, $LiteralPath)
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            return $script:fakeReg.ContainsKey($p)
        }
        Mock Get-ItemProperty {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $Name, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) { return [pscustomobject]$script:fakeReg[$p] }
            return $null
        }

        Test-KaanSettingsPageHidden -Page "Home" | Should -BeTrue
        Test-KaanSettingsPageHidden -Page "aicomponents" | Should -BeTrue
        Test-KaanSettingsPageHidden -Page "privacy" | Should -BeFalse

        $script:fakeReg["HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"]["SettingsPageVisibility"] = "showonly:privacy"
        Test-KaanSettingsPageHidden -Page "privacy" | Should -BeFalse
        Test-KaanSettingsPageHidden -Page "home" | Should -BeTrue
    }

    It "strips only windowsupdate in Invoke-WPFUpdatesdefault while preserving other tokens" {
        $hklm = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"
        $script:fakeReg = @{
            $hklm = @{ SettingsPageVisibility = "hide:privacy;windowsupdate" }
        }

        Mock Write-Host { }
        Mock Get-ItemProperty {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $Name, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) { return [pscustomobject]$script:fakeReg[$p] }
            return $null
        }
        Mock Set-ItemProperty {
            param($Path, $LiteralPath, $Name, $Type, $Value, [switch]$Force, $ErrorAction); $null = $Type, $Force, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if (-not $script:fakeReg.ContainsKey($p)) { $script:fakeReg[$p] = @{} }
            $script:fakeReg[$p][$Name] = $Value
        }
        Mock Remove-ItemProperty {
            param($Path, $LiteralPath, $Name, [switch]$Force); $null = $Force;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) {
                foreach ($n in @($Name)) {
                    $script:fakeReg[$p].Remove([string]$n)
                }
            }
        }

        Invoke-WPFUpdatesdefault
        $script:fakeReg[$hklm]["SettingsPageVisibility"] | Should -Be "hide:privacy"

        $script:fakeReg[$hklm]["SettingsPageVisibility"] = "hide:windowsupdate"
        Invoke-WPFUpdatesdefault
        $script:fakeReg[$hklm].ContainsKey("SettingsPageVisibility") | Should -BeFalse
    }

    It "cleans up HKCU hide:home on Show and preserves remaining HKCU hide tokens" {
        $script:fakeReg = @{}

        Mock Test-Path {
            param($Path, $LiteralPath)
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            return $script:fakeReg.ContainsKey($p)
        }
        Mock Get-ItemProperty {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $Name, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) { return [pscustomobject]$script:fakeReg[$p] }
            return $null
        }
        Mock Set-ItemProperty {
            param($Path, $LiteralPath, $Name, $Type, $Value, [switch]$Force, $ErrorAction); $null = $Type, $Force, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if (-not $script:fakeReg.ContainsKey($p)) { $script:fakeReg[$p] = @{} }
            $script:fakeReg[$p][$Name] = $Value
        }
        Mock Remove-ItemProperty {
            param($Path, $LiteralPath, $Name, [switch]$Force); $null = $Force;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) {
                foreach ($n in @($Name)) {
                    $script:fakeReg[$p].Remove([string]$n)
                }
            }
        }

        $hkcu = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
        $script:fakeReg[$hkcu] = @{ SettingsPageVisibility = "hide:home" }
        Set-KaanSettingsPageVisibility -Page "home" -Action Show | Should -BeTrue
        $script:fakeReg[$hkcu].ContainsKey("SettingsPageVisibility") | Should -BeFalse

        $script:fakeReg[$hkcu] = @{ SettingsPageVisibility = "hide:home;privacy" }
        Set-KaanSettingsPageVisibility -Page "home" -Action Show | Should -BeTrue
        $script:fakeReg[$hkcu]["SettingsPageVisibility"] | Should -Be "hide:privacy"
    }

    It "succeeds under Set-StrictMode -Version Latest with no sync variable for visibility, current state, and diff preview" {
        . (Join-Path $script:functionsRoot "private\Test-KaanTweakOsCompatibility.ps1")
        . (Join-Path $script:functionsRoot "public\Get-KaanTweakCurrentState.ps1")
        . (Join-Path $script:functionsRoot "public\Get-KaanTweakDiffPreview.ps1")

        $script:fakeReg = @{}
        Mock Test-Path -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -match '^HK(LM|CU):\\'
        } {
            param($Path, $LiteralPath)
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            return $script:fakeReg.ContainsKey($p)
        }
        Mock Get-ItemProperty -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -match '^HK(LM|CU):\\'
        } {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $Name, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) { return [pscustomobject]$script:fakeReg[$p] }
            return $null
        }
        function Get-WindowsOptionalFeature {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
            param([switch]$Online, [string]$FeatureName); $null = $Online;
            return [pscustomobject]@{ FeatureName = $FeatureName; State = 'Disabled' }
        }

        $syntheticProfile = [pscustomobject]@{
            OS = [pscustomobject]@{
                IsWin10         = $false
                IsWin11         = $true
                BuildNumber     = 26100
                EditionCategory = 'Pro'
                PartOfDomain    = $false
            }
            Chassis = [pscustomobject]@{ DeviceKind = 'Desktop'; HasBattery = $false; SupportsS0ModernStandby = $false }
            CPU     = [pscustomobject]@{ Vendor = 'AMD'; IsIntelHybrid = $false; IsNonHtHybrid = $false; IsAmdX3d = $false; IsAmdX3dDualCcd = $false }
            Memory  = [pscustomobject]@{ TotalGB = 32 }
        }

        $savedSync = if (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
        $hadSync = Test-Path 'variable:global:sync'
        try {
            Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            $strictOutcome = & {
                Set-StrictMode -Version Latest
                Remove-Variable -Name sync -Scope Local -ErrorAction SilentlyContinue
                $visOk = Set-KaanSettingsPageVisibility -Page 'home' -Action Show -DryRun
                $curState = Get-KaanTweakCurrentState -TweakEntry $script:tweaks.WPFToggleHideSettingsHome -SystemProfile $syntheticProfile
                $diffRes = Get-KaanTweakDiffPreview -TweakKeys @('WPFToggleHideSettingsHome') -SystemProfile $syntheticProfile
                return [pscustomobject]@{
                    VisOk    = $visOk
                    CurState = $curState
                    DiffRes  = $diffRes
                }
            }
            $strictOutcome.VisOk | Should -BeTrue
            $strictOutcome.CurState | Should -Be 'Applied'
            $strictOutcome.DiffRes | Should -Not -BeNullOrEmpty
            $strictOutcome.DiffRes.Items.Count | Should -Be 1
            $strictOutcome.DiffRes.Items[0].Status | Should -Be 'Unknown'
        } finally {
            if ($hadSync) {
                Set-Variable -Name 'sync' -Scope Global -Value ($savedSync)
            } else {
                Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            }
        }
    }

    It "resolves WPFToggleHideSettingsHome and WPFTweaksWindowsAI via Get-KaanTweakCurrentState -TweakEntry without -TweakKey" {
        . (Join-Path $script:functionsRoot "private\Test-KaanTweakOsCompatibility.ps1")
        . (Join-Path $script:functionsRoot "public\Get-KaanTweakCurrentState.ps1")

        $script:fakeReg = @{}
        Mock Test-Path -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -match '^HK(LM|CU):\\'
        } {
            param($Path, $LiteralPath)
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            return $script:fakeReg.ContainsKey($p)
        }
        Mock Get-ItemProperty -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -match '^HK(LM|CU):\\'
        } {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $Name, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) { return [pscustomobject]$script:fakeReg[$p] }
            return $null
        }
        function Get-WindowsOptionalFeature {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
            param([switch]$Online, [string]$FeatureName); $null = $Online;
            return [pscustomobject]@{ FeatureName = $FeatureName; State = 'Disabled' }
        }

        $syntheticProfile = [pscustomobject]@{
            OS = [pscustomobject]@{
                IsWin10         = $false
                IsWin11         = $true
                BuildNumber     = 26100
                EditionCategory = 'Pro'
                PartOfDomain    = $false
            }
            Chassis = [pscustomobject]@{ DeviceKind = 'Desktop'; HasBattery = $false; SupportsS0ModernStandby = $false }
            CPU     = [pscustomobject]@{ Vendor = 'AMD'; IsIntelHybrid = $false; IsNonHtHybrid = $false; IsAmdX3d = $false; IsAmdX3dDualCcd = $false }
            Memory  = [pscustomobject]@{ TotalGB = 32 }
        }

        $homeDefault = Get-KaanTweakCurrentState -TweakEntry $script:tweaks.WPFToggleHideSettingsHome -SystemProfile $syntheticProfile
        $aiDefault = Get-KaanTweakCurrentState -TweakEntry $script:tweaks.WPFTweaksWindowsAI -SystemProfile $syntheticProfile
        $homeDefault | Should -Be 'Applied'
        $aiDefault | Should -Be 'NotApplied'

        $hklm = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"
        $script:fakeReg[$hklm] = @{ SettingsPageVisibility = "hide:home;aicomponents" }

        $homeHidden = Get-KaanTweakCurrentState -TweakEntry $script:tweaks.WPFToggleHideSettingsHome -SystemProfile $syntheticProfile
        $aiHidden = Get-KaanTweakCurrentState -TweakEntry $script:tweaks.WPFTweaksWindowsAI -SystemProfile $syntheticProfile
        $homeHidden | Should -Be 'NotApplied'
        $aiHidden | Should -Not -Be 'Unknown'
        $aiHidden | Should -BeIn @('Applied', 'NotApplied')
    }

    It "agrees between Get-KaanTweakDiffPreview and Get-KaanTweakCurrentState for WPFTweaksWindowsAI when SettingsPageVisibility is hide:aicomponents and Recall is Enabled" {
        . (Join-Path $script:functionsRoot "private\Test-KaanTweakOsCompatibility.ps1")
        . (Join-Path $script:functionsRoot "public\Get-KaanTweakCurrentState.ps1")
        . (Join-Path $script:functionsRoot "public\Get-KaanTweakDiffPreview.ps1")

        $hklm = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"
        $script:fakeReg = @{
            $hklm = @{ SettingsPageVisibility = "hide:aicomponents" }
        }
        Mock Test-Path -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -match '^HK(LM|CU):\\'
        } {
            param($Path, $LiteralPath)
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            return $script:fakeReg.ContainsKey($p)
        }
        Mock Get-ItemProperty -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -match '^HK(LM|CU):\\'
        } {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $Name, $ErrorAction;
            $p = if ($LiteralPath) { $LiteralPath } else { $Path }
            if ($script:fakeReg.ContainsKey($p)) { return [pscustomobject]$script:fakeReg[$p] }
            return $null
        }
        function Get-WindowsOptionalFeature {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
            param([switch]$Online, [string]$FeatureName); $null = $Online;
            return [pscustomobject]@{ FeatureName = $FeatureName; State = 'Enabled' }
        }

        $syntheticProfile = [pscustomobject]@{
            OS = [pscustomobject]@{
                IsWin10         = $false
                IsWin11         = $true
                BuildNumber     = 26100
                EditionCategory = 'Pro'
                PartOfDomain    = $false
            }
            Chassis = [pscustomobject]@{ DeviceKind = 'Desktop'; HasBattery = $false; SupportsS0ModernStandby = $false }
            CPU     = [pscustomobject]@{ Vendor = 'AMD'; IsIntelHybrid = $false; IsNonHtHybrid = $false; IsAmdX3d = $false; IsAmdX3dDualCcd = $false }
            Memory  = [pscustomobject]@{ TotalGB = 32 }
        }

        $savedSync = if (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
        $hadSync = Test-Path 'variable:global:sync'
        try {
            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
                configs = @{ tweaks = $script:tweaks }
            }))
            $state = Get-KaanTweakCurrentState -TweakEntry $script:tweaks.WPFTweaksWindowsAI -TweakKey 'WPFTweaksWindowsAI' -SystemProfile $syntheticProfile
            $preview = Get-KaanTweakDiffPreview -TweakKeys @('WPFTweaksWindowsAI') -SystemProfile $syntheticProfile

            $state | Should -Be 'NotApplied'
            $preview.Items.Count | Should -Be 1
            $preview.Items[0].Status | Should -Be 'WillApply'
            @($preview.Items[0].Changes | Where-Object { $_.Kind -eq 'Feature' -and $_.Name -eq 'Recall' }).Count | Should -Be 1
        } finally {
            if ($hadSync) {
                Set-Variable -Name 'sync' -Scope Global -Value ($savedSync)
            } else {
                Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe "R3-2 DisableBingSearch polarity and CrysisDayi CPU parking gate" {
    It "never invokes Invoke-KaanTweak -TweakId DisableBingSearch in batch or CLI callers" {
        $filesToCheck = @(
            "functions\public\Invoke-KaanCrysisDayiBatch.ps1",
            "functions\public\Undo-KaanCrysisDayiBatch.ps1",
            "functions\public\Invoke-KaanApplyAll.ps1",
            "functions\public\Show-KaanTweaksMenu.ps1",
            "functions\public\Show-KaanCustomBatchMenu.ps1"
        )
        foreach ($rel in $filesToCheck) {
            $content = Read-Utf8Text $rel
            $content | Should -Not -Match 'Invoke-KaanTweak\s+-TweakId\s+["'']DisableBingSearch["'']' -Because "$rel must not enable Bing via Invoke-KaanTweak DisableBingSearch"
            $content | Should -Not -Match '-TweakId\s+["'']DisableBingSearch["'']' -Because "$rel must not pass DisableBingSearch as -TweakId"
        }

        foreach ($rel in @("functions\public\Invoke-KaanUndoAll.ps1", "functions\public\Show-KaanRollbackMenu.ps1")) {
            $content = Read-Utf8Text $rel
            $content | Should -Not -Match '-TweakId\s+["'']DisableBingSearch["'']' -Because "$rel must not pass DisableBingSearch as -TweakId"
        }
    }

    It "gates Disable-KaanCpuParking behind hybrid/X3D/laptop hardware checks in Invoke-KaanCrysisDayiBatch" {
        $batchPath = Join-Path $script:functionsRoot "public\Invoke-KaanCrysisDayiBatch.ps1"
        $batchText = [IO.File]::ReadAllText($batchPath, [Text.Encoding]::UTF8)
        $batchText | Should -Match "IsIntelHybrid"
        $batchText | Should -Match "IsNonHtHybrid"
        $batchText | Should -Match "IsAmdX3dDualCcd"
        $batchText | Should -Match "DeviceKind\s*-eq\s*'Laptop'"

        $r32StubSnapshot = Backup-GlobalStubTargets -Names @(
            'Write-KaanUiLog',
            'Show-KaanBanner',
            'Invoke-KaanRestorePoint',
            'Set-KaanPagefile',
            'Invoke-KaanStealerSentry',
            'Set-KaanHostsShield',
            'Set-KaanNextDnsDoH',
            'Invoke-KaanEndpointHardening',
            'Invoke-KaanAiDebloat',
            'Invoke-KaanTweak',
            'Install-KaanGoodbyeDpi',
            'Disable-KaanCpuParking',
            'Set-KaanUltimatePowerPlan',
            'Set-KaanTimerResolutionBcd',
            'Set-KaanTcpGlobalTuning',
            'Set-KaanNicLatencyTuning',
            'Set-KaanGamingLatency',
            'Optimize-KaanNetworkLatency',
            'Get-KaanSystemProfile'
        )
        . (Join-Path $script:functionsRoot "private\Test-KaanActionFailed.ps1")
        . $batchPath
        try {
            function global:Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
            function global:Show-KaanBanner { param($SubTitle) $null = $SubTitle  }
            function global:Invoke-KaanRestorePoint { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Set-KaanPagefile { param([switch]$Auto, [switch]$DryRun); $null = $Auto, $DryRun;  $true }
            function global:Invoke-KaanStealerSentry { param([switch]$MonitorAll, [switch]$DryRun); $null = $MonitorAll, $DryRun;  $true }
            function global:Set-KaanHostsShield { param($Variant, [switch]$DryRun); $null = $Variant, $DryRun;  $true }
            function global:Set-KaanNextDnsDoH { param($Provider, $DoHPolicy, $AllowFallbackToUdp, [switch]$SaveState, [switch]$DryRun); $null = $Provider, $DoHPolicy, $AllowFallbackToUdp, $SaveState, $DryRun;  $true }
            function global:Invoke-KaanEndpointHardening { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Invoke-KaanAiDebloat { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Invoke-KaanTweak { param($TweakId, [switch]$DryRun); $null = $TweakId, $DryRun;  $true }
            function global:Install-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidAssignmentToAutomaticVariable', '', Justification = 'Mock mirrors target function parameter name (-Profile).')] param($Profile, [switch]$EnableVpnGuard, [switch]$DryRun); $null = $Profile, $EnableVpnGuard, $DryRun;  $true }
            function global:Disable-KaanCpuParking { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Set-KaanUltimatePowerPlan { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Set-KaanTimerResolutionBcd { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Set-KaanTcpGlobalTuning { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Set-KaanNicLatencyTuning { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Set-KaanGamingLatency { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Optimize-KaanNetworkLatency { param([switch]$DryRun); $null = $DryRun;  $true }
            function global:Get-KaanSystemProfile {
                return [pscustomobject]@{
                    Chassis = [pscustomobject]@{ DeviceKind = 'Laptop' }
                    CPU     = [pscustomobject]@{ IsIntelHybrid = $true; IsNonHtHybrid = $false; IsAmdX3dDualCcd = $false }
                }
            }

            Mock Write-Host { }
            Mock Disable-KaanCpuParking { $true }
            Invoke-KaanCrysisDayiBatch -DryRun | Should -BeTrue
            Should -Invoke Disable-KaanCpuParking -Times 0 -Exactly
        } finally {
            Restore-GlobalStubTargets -Snapshot $r32StubSnapshot
        }
    }
}

Describe "R3-4 Cleaned and retired settings" {
    BeforeAll {
        $script:tweaks = Read-Utf8Json "config\tweaks.json"
        $script:preset = Read-Utf8Json "config\preset.json"
        . (Join-Path $script:functionsRoot "private\Get-KaanLegacyKeyMap.ps1")
    }

    It "retires WPFTweaksDisableStoreSearch from tweaks.json and preset.json and maps it in Get-KaanLegacyKeyMap" {
        $script:tweaks.PSObject.Properties.Name | Should -Not -Contain "WPFTweaksDisableStoreSearch"
        foreach ($p in $script:preset.PSObject.Properties) {
            if ($p.Name.StartsWith("_")) { continue }
            @($p.Value) | Should -Not -Contain "WPFTweaksDisableStoreSearch"
        }
        $legacyMap = Get-KaanLegacyKeyMap
        $legacyMap.ContainsKey("WPFTweaksDisableStoreSearch") | Should -BeTrue
        @($legacyMap["WPFTweaksDisableStoreSearch"].Keys) | Should -Contain "WPFTweaksOfgbAds"
    }

    It "removes StorSvc from WPFTweaksServices and TaskbarMn from WPFTweaksDisplay" {
        @($script:tweaks.WPFTweaksServices.service | Where-Object { $_.Name -eq "StorSvc" }) | Should -BeNullOrEmpty
        @($script:tweaks.WPFTweaksDisplay.registry | Where-Object { $_.Name -eq "TaskbarMn" }) | Should -BeNullOrEmpty
    }

    It "removes obsolete Cortana/Search keys from Set-KaanWindowsAdsState and leaves exactly 15 active keys" {
        $polishPath = Join-Path $script:functionsRoot "public\Invoke-KaanWindowsPolish.ps1"
        $r34StubSnapshot = Backup-GlobalStubTargets -Names @('Set-KaanPolicyBundle', 'Write-KaanUiLog')
        . $polishPath

        $ast = [System.Management.Automation.Language.Parser]::ParseFile($polishPath, [ref]$null, [ref]$null)
        $fnAst = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq "Set-KaanWindowsAdsState" }, $true) | Select-Object -First 1
        $fnAst | Should -Not -BeNullOrEmpty
        $fnAst.Extent.Text | Should -Not -Match "AllowCortana|CortanaConsent|ConnectedSearchUseWeb"

        try {
            function global:Set-KaanPolicyBundle { param($BundleName, $Component, $Values, [switch]$DryRun); $null = $BundleName, $Component, $Values, $DryRun;  $true }
            function global:Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
            $script:capturedCount = 0
            $script:capturedNames = @()
            Mock Set-KaanPolicyBundle {
                $script:capturedCount = @($Values).Count
                $script:capturedNames = @($Values | ForEach-Object { $_.Name })
                $true
            }

            Set-KaanWindowsAdsState -DryRun | Should -BeTrue
            $script:capturedCount | Should -Be 15
            $script:capturedNames | Should -Contain "IsStoreSuggestionsEnabled"
            $script:capturedNames | Should -Not -Contain "AllowCortana"
            $script:capturedNames | Should -Not -Contain "CortanaConsent"
            $script:capturedNames | Should -Not -Contain "ConnectedSearchUseWeb"
        } finally {
            Restore-GlobalStubTargets -Snapshot $r34StubSnapshot
        }
    }

    It "removes stale NetworkThrottlingIndex and NtSetTimerResolution 0.5ms claims from locales" {
        foreach ($locPath in @("config\locales\tr-TR.json", "config\locales\en-US.json")) {
            $loc = Read-Utf8Json $locPath
            $mmcss = [string]$loc.modules.gaming.mmcss
            $timer = [string]$loc.modules.gaming.timer
            $timerBtn = [string]$loc.buttons.TimerRes

            $mmcss | Should -Not -Match "Network Throttling|NetworkThrottlingIndex"
            $timer | Should -Not -Match "NtSetTimerResolution|0\.5\s*ms"
            $timerBtn | Should -Not -Match "NtSetTimerResolution|0\.5\s*ms"
        }
    }
}
