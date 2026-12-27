BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Get-KaanSystemProfile.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanTweakOsCompatibility.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilTweaks.ps1")
    . (Join-Path $script:repoRoot "functions\public\Get-KaanTweakDiffPreview.ps1")

    function Set-WinUtilService { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $StartupType) $null = $Name, $StartupType  }
    function Set-WinUtilRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $Path, $Type, $Value) $null = $Name, $Path, $Type, $Value  }
    function Invoke-WinUtilScript { param($Name, [scriptblock]$ScriptBlock) $null = $Name, $ScriptBlock  }
    function Remove-WinUtilAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name) $null = $Name  }
    function Remove-WinUtilProvisionedAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($PackageList) $null = $PackageList  }
    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Write-WinUtilErrorRecord { param($ErrorRecord, $Component, $Context, [switch]$DetailOnly) $null = $ErrorRecord, $Component, $Context, $DetailOnly  }
    function Test-WinUtilUIAlive { $false }
}

Describe "OS/Build compatibility engine" {
    It "detects Windows 10 vs Windows 11 from build number" {
        $w10 = Get-KaanOsBuildInfo -BuildNumber 19045
        $w10.IsWin11 | Should -BeFalse
        $w10.MajorVersion | Should -Be 10

        $w11 = Get-KaanOsBuildInfo -BuildNumber 26100
        $w11.IsWin11 | Should -BeTrue
        $w11.MajorVersion | Should -Be 11
    }

    It "evaluates MinBuild and MaxBuild across Win10 and Win11 builds" {
        $entry = [pscustomobject]@{ MinBuild = 26100; MaxBuild = 26200 }

        (Test-KaanTweakOsCompatibility -TweakEntry $entry -TweakKey 'TestTweak' -BuildNumber 19045).Compatible | Should -BeFalse
        (Test-KaanTweakOsCompatibility -TweakEntry $entry -TweakKey 'TestTweak' -BuildNumber 22621).Compatible | Should -BeFalse
        (Test-KaanTweakOsCompatibility -TweakEntry $entry -TweakKey 'TestTweak' -BuildNumber 26100).Compatible | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $entry -TweakKey 'TestTweak' -BuildNumber 26200).Compatible | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $entry -TweakKey 'TestTweak' -BuildNumber 27000).Compatible | Should -BeFalse
    }

    It "includes WPFTweaksDeepAiDisable (crysistweaks) and WPFTweaksDisableStartAccountNotifications (tweaks) with undo/build metadata" {
        $crysisTweaks = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $tweaks = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $crysisTweaks.WPFTweaksDeepAiDisable | Should -Not -BeNullOrEmpty
        @($crysisTweaks.WPFTweaksDeepAiDisable.Tags) | Should -Contain 'Reversible'

        $tweaks.WPFTweaksDisableStartAccountNotifications | Should -Not -BeNullOrEmpty
        $tweaks.WPFTweaksDisableStartAccountNotifications.MinBuild | Should -Be 22621
        $tweaks.WPFTweaksDisableStartAccountNotifications.Reversible | Should -BeTrue
        $tweaks.WPFTweaksDisableStartAccountNotifications.registry[0].OriginalValue | Should -Be '1'
    }

    It "skips incompatible tweaks in Invoke-WinUtilTweaks without modifying registry" {
        $script:sync = [Hashtable]::Synchronized(@{
            configs = @{
                tweaks = [pscustomobject]@{
                    WPFTweaksWin11Only = [pscustomobject]@{
                        MinBuild = 99999
                        registry = @(
                            [pscustomobject]@{ Path = 'HKCU:\Software\KaanTest'; Name = 'Foo'; Type = 'DWord'; Value = '1'; OriginalValue = '0' }
                        )
                    }
                }
            }
        })

        Mock Set-WinUtilRegistry { }
        Mock Write-WinUtilLog { }

        Invoke-WinUtilTweaks -CheckBox 'WPFTweaksWin11Only'

        Should -Invoke Set-WinUtilRegistry -Times 0 -Exactly
        Should -Invoke Write-WinUtilLog -Times 1 -ParameterFilter { $Level -eq 'WARN' -and $Message -like '*skipped*' }
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "evaluates Edition, Chassis, CPU, GPU, ExcludedCpuTraits, MaxRamGB, and S0/S3 conditions" {
        $amdDualCcdDesktop = [pscustomobject]@{
            OS      = [pscustomobject]@{ BuildNumber = 26100; IsWin11 = $true; EditionCategory = 'Pro' }
            CPU     = [pscustomobject]@{ Vendor = 'AMD'; IsIntelHybrid = $false; IsNonHtHybrid = $false; IsAmdX3d = $true; IsAmdX3dDualCcd = $true }
            GPUs    = @([pscustomobject]@{ Vendor = 'NVIDIA'; IsPrimary = $true })
            Chassis = [pscustomobject]@{ DeviceKind = 'Desktop'; SupportsS0ModernStandby = $false; SupportsS3Sleep = $true }
            Memory  = [pscustomobject]@{ TotalGB = 32 }
        }

        $resEd = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{ SupportedEditions = @('Enterprise', 'LTSC') }) -TweakKey 'EntOnly' -SystemProfile $amdDualCcdDesktop
        $resEd.Compatible | Should -BeFalse
        $resEd.IsCompatible | Should -BeFalse
        $resEd.IsConditionBlocked | Should -BeTrue
        $resEd.BlockCode | Should -Be 'OS_EDITION_UNSUPPORTED'

        $resExEd = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{ ExcludedEditions = @('Pro') }) -TweakKey 'NoPro' -SystemProfile $amdDualCcdDesktop
        $resExEd.IsConditionBlocked | Should -BeTrue
        $resExEd.BlockCode | Should -Be 'OS_EDITION_EXCLUDED'

        $resChassis = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{ RequiredChassis = @('Laptop') }) -TweakKey 'LaptopOnly' -SystemProfile $amdDualCcdDesktop
        $resChassis.IsConditionBlocked | Should -BeTrue
        $resChassis.BlockCode | Should -Be 'CHASSIS_MISMATCH'

        $resCpu = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{ RequiredCpuVendors = @('Intel') }) -TweakKey 'IntelOnly' -SystemProfile $amdDualCcdDesktop
        $resCpu.IsConditionBlocked | Should -BeTrue
        $resCpu.BlockCode | Should -Be 'CPU_VENDOR_MISMATCH'

        $resGpu = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{ RequiredGpuVendors = @('AMD') }) -TweakKey 'AmdGpuOnly' -SystemProfile $amdDualCcdDesktop
        $resGpu.IsConditionBlocked | Should -BeTrue
        $resGpu.BlockCode | Should -Be 'GPU_VENDOR_MISMATCH'

        $resTrait = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{ ExcludedCpuTraits = @('AmdX3dDualCcd') }) -TweakKey 'NoDualCcd' -SystemProfile $amdDualCcdDesktop
        $resTrait.IsConditionBlocked | Should -BeTrue
        $resTrait.BlockCode | Should -Be 'CPU_TRAIT_EXCLUDED'

        $resRam = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{ MaxRamGB = 12 }) -TweakKey 'LowRamOnly' -SystemProfile $amdDualCcdDesktop
        $resRam.IsConditionBlocked | Should -BeTrue
        $resRam.BlockCode | Should -Be 'RAM_EXCEEDS_MAX'

        $resS0 = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{ RequiresS0 = $true }) -TweakKey 'S0Only' -SystemProfile $amdDualCcdDesktop
        $resS0.IsConditionBlocked | Should -BeTrue
        $resS0.BlockCode | Should -Be 'S0_NOT_SUPPORTED'

        $resOk = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{
            MinBuild = 26100; SupportedEditions = @('Pro'); RequiredChassis = @('Desktop');
            RequiredCpuVendors = @('AMD'); RequiredGpuVendors = @('NVIDIA'); RequiresS3 = $true
        }) -TweakKey 'AllMatch' -SystemProfile $amdDualCcdDesktop
        $resOk.Compatible | Should -BeTrue
        $resOk.IsConditionBlocked | Should -BeFalse
        $resOk.BlockCode | Should -Be ''
    }

    It "fails open for general traits when Unknown/null/empty, and safely blocks vendor-specific GPU/CPU targets" {
        $unknownProfile = [pscustomobject]@{
            OS      = [pscustomobject]@{ BuildNumber = 22631; IsWin11 = $true; EditionCategory = 'Unknown' }
            CPU     = [pscustomobject]@{ Vendor = 'Unknown'; IsIntelHybrid = $false; IsNonHtHybrid = $false; IsAmdX3d = $false; IsAmdX3dDualCcd = $false }
            GPUs    = @()
            Chassis = [pscustomobject]@{ DeviceKind = 'Unknown'; SupportsS0ModernStandby = $null; SupportsS3Sleep = $null }
            Memory  = [pscustomobject]@{ TotalGB = 0 }
        }

        $res = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{
            SupportedEditions  = @('Pro')
            RequiredChassis    = @('Laptop')
            MaxRamGB           = 12
            RequiresS3         = $true
            RequiresS0         = $true
        }) -TweakKey 'UnknownFailOpen' -SystemProfile $unknownProfile

        $res.Compatible | Should -BeTrue
        $res.IsConditionBlocked | Should -BeFalse

        $resCpuTarget = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{
            RequiredCpuVendors = @('Intel')
        }) -TweakKey 'CpuVendorTarget' -SystemProfile $unknownProfile
        $resCpuTarget.Compatible | Should -BeFalse
        $resCpuTarget.IsConditionBlocked | Should -BeTrue
        $resCpuTarget.BlockCode | Should -Be 'CPU_VENDOR_MISMATCH'

        $resGpuTarget = Test-KaanTweakOsCompatibility -TweakEntry ([pscustomobject]@{
            RequiredGpuVendors = @('NVIDIA')
        }) -TweakKey 'GpuVendorTarget' -SystemProfile $unknownProfile
        $resGpuTarget.Compatible | Should -BeFalse
        $resGpuTarget.IsConditionBlocked | Should -BeTrue
        $resGpuTarget.BlockCode | Should -Be 'GPU_VENDOR_MISMATCH'
    }

    It "passes SystemProfile and maps IsConditionBlocked/BlockCode in Get-KaanTweakDiffPreview" {
        $script:sync = [Hashtable]::Synchronized(@{
            configs = @{
                tweaks = [pscustomobject]@{
                    TweakDesktopOnly = [pscustomobject]@{
                        Content = 'Desktop Only Tweak'
                        RequiredChassis = @('Desktop')
                        Risk = 'safe'
                        registry = @()
                    }
                }
            }
        })
        $laptopProfile = [pscustomobject]@{
            OS      = [pscustomobject]@{ BuildNumber = 26100; IsWin11 = $true; EditionCategory = 'Home' }
            CPU     = [pscustomobject]@{ Vendor = 'Intel' }
            GPUs    = @()
            Chassis = [pscustomobject]@{ DeviceKind = 'Laptop' }
            Memory  = [pscustomobject]@{ TotalGB = 16 }
        }

        $preview = Get-KaanTweakDiffPreview -TweakKeys @('TweakDesktopOnly') -SystemProfile $laptopProfile
        $preview.Summary.IncompatibleOs | Should -Be 1
        $preview.Items[0].Status | Should -Be 'IncompatibleOs'
        $preview.Items[0].IsConditionBlocked | Should -BeTrue
        $preview.Items[0].BlockCode | Should -Be 'CHASSIS_MISMATCH'

        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "has baseline Win11 MinBuild metadata on Win11-only crysistweaks.json entries" {
        $crysis = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $crysis.WPFTweaksClassicContextMenu.MinBuild | Should -Be 22000
        $crysis.WPFTweaksOptimizeTimerBcd.MinBuild | Should -Be 22621
        $crysis.WPFTweaksOfgbAds.MinBuild | Should -Be 22000
    }
}

