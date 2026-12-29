#===========================================================================
# E2E Tests - F6 (Compatibility Gate, Catalog Fixes & Myth Removal)
#             F7 (Scan-First State Probe, Dry-Run Diff & Atomic LIFO Revert)
# Tiers: Tier 1 (Feature Coverage) & Tier 2 (Boundary & Corner Cases)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

    $functionFiles = @(
        'functions\private\Write-KaanUiLog.ps1',
        'functions\private\Write-WinUtilLog.ps1',
        'functions\private\Write-WinUtilErrorRecord.ps1',
        'functions\private\Test-KaanActionFailed.ps1',
        'functions\private\Test-KaanDryRunBlocked.ps1',
        'functions\private\Show-WinUtilMessage.ps1',
        'functions\public\Invoke-WPFUIThread.ps1',
        'functions\private\Write-WinUtilConsoleProgress.ps1',
        'functions\private\Start-WinUtilJob.ps1',
        'functions\private\Step-WinUtilJob.ps1',
        'functions\private\Get-KaanCachedCimInstance.ps1',
        'functions\private\Get-KaanSystemProfile.ps1',
        'functions\public\Get-KaanSystemProfile.ps1',
        'functions\private\Test-KaanTweakOsCompatibility.ps1',
        'functions\private\Test-KaanAppxProtected.ps1',
        'functions\private\Import-KaanAppxCompatModule.ps1',
        'functions\private\Get-KaanLegacyKeyMap.ps1',
        'functions\private\Resolve-KaanTweakId.ps1',
        'functions\private\Set-KaanRegistryGuard.ps1',
        'functions\private\Set-KaanRegistry.ps1',
        'functions\private\Set-WinUtilRegistry.ps1',
        'functions\private\Set-KaanService.ps1',
        'functions\private\Set-WinUtilService.ps1',
        'functions\private\Invoke-KaanTweakFunction.ps1',
        'functions\private\Invoke-KaanTweakScript.ps1',
        'functions\private\Set-KaanComboTweakState.ps1',
        'functions\private\Clear-KaanTempFiles.ps1',
        'functions\private\Remove-WinUtilAPPX.ps1',
        'functions\private\Remove-WinUtilProvisionedAPPX.ps1',
        'functions\private\Get-KaanOriginalBackupFile.ps1',
        'functions\private\Save-KaanTweakBackup.ps1',
        'functions\private\Get-KaanBackupRoot.ps1',
        'functions\private\Invoke-WinUtilTweaks.ps1',
        'functions\private\Get-KaanIspProfile.ps1',
        'functions\private\Set-KaanUpdateTaskState.ps1',
        'functions\private\Get-KaanTweakCurrentState.ps1',
        'functions\public\Get-KaanTweakCurrentState.ps1',
        'functions\public\Get-KaanTweakDiffPreview.ps1',
        'functions\public\Invoke-WPFRestoreTweakBackup.ps1',
        'functions\public\Invoke-KaanTweak.ps1',
        'functions\public\Undo-KaanTweak.ps1',
        'functions\public\Invoke-KaanCrysisTweak.ps1',
        'functions\public\Invoke-KaanDeclarativeTweak.ps1',
        'functions\public\Invoke-KaanSmartOptimizer.ps1',
        'functions\public\Set-KaanMpoState.ps1',
        'functions\public\Invoke-KaanPersistenceScan.ps1',
        'functions\public\Set-KaanGamingQoS.ps1'
    )

    foreach ($relPath in $functionFiles) {
        $fullPath = Join-Path $script:repoRoot $relPath
        if (Test-Path -LiteralPath $fullPath -PathType Leaf) {
            . $fullPath
        }
    }

    function script:Import-KaanE2ECatalog {
        $cfgDir = Join-Path $script:repoRoot 'config'
        $configs = @{}
        foreach ($name in @('tweaks', 'kaantweaks', 'kaanconfig', 'crysistweaks', 'crysisconfig', 'feature', 'appx', 'appx_allowlist', 'preset', 'security')) {
            $jsonPath = Join-Path $cfgDir "$name.json"
            if (Test-Path -LiteralPath $jsonPath -PathType Leaf) {
                $raw = [System.IO.File]::ReadAllText($jsonPath, [System.Text.Encoding]::UTF8)
                $configs[$name] = $raw | ConvertFrom-Json -ErrorAction Stop
            }
        }
        if ($configs.ContainsKey('kaanconfig') -and -not $configs.ContainsKey('crysisconfig')) { $configs['crysisconfig'] = $configs['kaanconfig'] }
        if ($configs.ContainsKey('kaantweaks') -and -not $configs.ContainsKey('crysistweaks')) { $configs['crysistweaks'] = $configs['kaantweaks'] }
        return $configs
    }

    function script:New-KaanE2ESystemProfile {
        param(
            [int]$BuildNumber = 26100,
            [string]$EditionCategory = 'Pro',
            [string]$Architecture = 'AMD64',
            [bool]$PartOfDomain = $false,
            [string]$CpuVendor = 'AMD',
            [string]$CpuName = 'AMD Ryzen 7 7800X3D 8-Core Processor',
            [int]$Cores = 8,
            [int]$LogicalProcessors = 16,
            [bool]$IsIntelHybrid = $false,
            [bool]$IsNonHtHybrid = $false,
            [bool]$IsAmdX3d = $false,
            [bool]$IsAmdX3dDualCcd = $false,
            [bool]$HasAmd3dVCacheDriver = $false,
            [string]$GpuVendor = 'NVIDIA',
            [string]$PciVendorId = 'VEN_10DE',
            [string]$DisplayClassKeyPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0000',
            [object[]]$GpusOverride = $null,
            [string]$DeviceKind = 'Desktop',
            [bool]$HasBattery = $false,
            [bool]$SupportsS0ModernStandby = $false,
            [bool]$SupportsS3Sleep = $true,
            [string]$OemVendor = 'ASUS',
            [double]$TotalGB = 16.0
        )

        $isWin11 = ($BuildNumber -ge 22000)
        $isWin10 = (-not $isWin11)
        $gpus = if ($null -ne $GpusOverride) {
            $GpusOverride
        } else {
            @(
                [PSCustomObject]@{
                    Name                = "$GpuVendor Graphics"
                    Vendor              = $GpuVendor
                    PciVendorId         = $PciVendorId
                    PnpDeviceId         = "PCI\$PciVendorId&DEV_0001"
                    DisplayClassKeyPath = $DisplayClassKeyPath
                    DedicatedVramBytes  = [int64]8589934592
                    IsDiscrete          = ($GpuVendor -in @('NVIDIA', 'AMD'))
                    IsPrimary           = $true
                }
            )
        }

        $chassisTypes = if ($DeviceKind -eq 'Laptop') { @(10) } elseif ($DeviceKind -eq 'Desktop') { @(3) } else { @() }

        return [PSCustomObject]@{
            OS = [PSCustomObject]@{
                IsWin10         = $isWin10
                IsWin11         = $isWin11
                BuildNumber     = $BuildNumber
                UBR             = 1000
                DisplayVersion  = if ($BuildNumber -ge 26100) { '24H2' } elseif ($isWin11) { '23H2' } else { '22H2' }
                EditionId       = $EditionCategory
                EditionCategory = $EditionCategory
                Architecture    = $Architecture
                PartOfDomain    = $PartOfDomain
                Is22H2Plus      = ($BuildNumber -ge 19045)
                Is24H2Plus      = ($BuildNumber -ge 26100)
            }
            CPU = [PSCustomObject]@{
                Vendor                = $CpuVendor
                Name                  = $CpuName
                Cores                 = $Cores
                LogicalProcessors     = $LogicalProcessors
                IsIntelHybrid         = $IsIntelHybrid
                IsNonHtHybrid         = $IsNonHtHybrid
                IsAmdX3d              = $IsAmdX3d
                IsAmdX3dDualCcd       = $IsAmdX3dDualCcd
                HasAmd3dVCacheDriver  = $HasAmd3dVCacheDriver
            }
            GPUs = @($gpus)
            Chassis = [PSCustomObject]@{
                DeviceKind              = $DeviceKind
                ChassisTypes            = $chassisTypes
                HasBattery              = $HasBattery
                SupportsS0ModernStandby = $SupportsS0ModernStandby
                SupportsS3Sleep         = $SupportsS3Sleep
                OemVendor               = $OemVendor
            }
            Memory = [PSCustomObject]@{
                TotalGB = $TotalGB
            }
            Storage = [PSCustomObject]@{
                HasNVMe = $true
                HasSSD  = $true
                HasHDD  = $false
                Disks   = @()
            }
            PowerShell = [PSCustomObject]@{
                Edition = $PSVersionTable.PSEdition
                Version = $PSVersionTable.PSVersion.ToString()
                IsAdmin = $false
            }
        }
    }

    function script:New-KaanE2ERegistryRoot {
        $id = [guid]::NewGuid().ToString('N')
        $regPath = "HKCU:\Software\KaanUtilE2ETest_$id"
        if (-not (Test-Path -LiteralPath $regPath)) {
            New-Item -Path $regPath -Force | Out-Null
        }
        $script:e2eRegRoots.Add($regPath)
        return $regPath
    }

    function script:Test-KaanE2ECommand {
        param([Parameter(Mandatory = $true)][string]$CommandName)
        $cmd = Get-Command -Name $CommandName -ErrorAction SilentlyContinue
        $cmd | Should -Not -BeNullOrEmpty -Because "$CommandName must be implemented per PROJECT.md interface contract"
        return $cmd
    }
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync)
}

Describe 'E2E F6 & F7: Compatibility Gate, Catalog Contracts, Scan-First Probe & Atomic LIFO Revert' {

    BeforeEach {
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        $script:savedUiCulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
        $script:savedLocalAppData = $env:LocalAppData
        $script:savedTemp = $env:TEMP
        $script:savedTmp = $env:TMP
        $script:e2eRegRoots = [System.Collections.Generic.List[string]]::new()

        $script:workRoot = Join-Path $TestDrive ("e2e_" + [guid]::NewGuid().ToString('N'))
        $script:localAppDataRoot = Join-Path $script:workRoot 'LocalAppData'
        $script:tempRoot = Join-Path $script:workRoot 'Temp'
        New-Item -ItemType Directory -Path $script:localAppDataRoot -Force | Out-Null
        New-Item -ItemType Directory -Path $script:tempRoot -Force | Out-Null

        $env:LocalAppData = $script:localAppDataRoot
        $env:TEMP = $script:tempRoot
        $env:TMP = $script:tempRoot

        $loadedConfigs = Import-KaanE2ECatalog
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun            = $false
            Offline           = $true
            winutildir        = (Join-Path $script:localAppDataRoot 'winutil')
            KaanRoot          = $script:repoRoot
            configs           = ([PSCustomObject]$loadedConfigs)
            KaanCimCache      = @{}
            LoggedErrors      = 0
            UIUnhandledErrors = 0
        }))
        $script:KaanCimCache = @{}

        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Mock Write-KaanUiLog { }
        }
        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Mock Write-WinUtilLog { }
        }
    }

    AfterEach {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:savedUiCulture
        $env:LocalAppData = $script:savedLocalAppData
        $env:TEMP = $script:savedTemp
        $env:TMP = $script:savedTmp

        foreach ($regRoot in $script:e2eRegRoots) {
            if ((-not [string]::IsNullOrWhiteSpace($regRoot)) -and (Test-Path -LiteralPath $regRoot)) {
                Remove-Item -LiteralPath $regRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync)
        $script:KaanCimCache = @{}
    }

    Context 'F6 Tier 1: Compatibility Gate, Catalog Bug Fixes, Blacklist & SmartOptimizer' {

        It 'Test-KaanTweakOsCompatibility evaluates full condition schema and is wired across all execution and preview paths' -Tag 'E2E', 'Tier1', 'F6' {
            $compatCmd = Test-KaanE2ECommand -CommandName 'Test-KaanTweakOsCompatibility'
            $compatCmd.Parameters.ContainsKey('SystemProfile') | Should -BeTrue -Because 'PROJECT.md requires Test-KaanTweakOsCompatibility to accept optional -SystemProfile'

            $matchingProfile = New-KaanE2ESystemProfile -BuildNumber 26100 -EditionCategory 'Pro' -DeviceKind 'Desktop' `
                -CpuVendor 'AMD' -GpuVendor 'NVIDIA' -IsAmdX3dDualCcd $false -TotalGB 16.0 -SupportsS3Sleep $true -SupportsS0ModernStandby $false

            $fullConditionEntry = [PSCustomObject]@{
                MinBuild           = 22000
                MaxBuild           = 26200
                SupportedEditions  = @('Pro', 'Enterprise')
                ExcludedEditions   = @('Home')
                RequiredChassis    = @('Desktop')
                RequiredCpuVendors = @('AMD')
                RequiredGpuVendors = @('NVIDIA')
                ExcludedCpuTraits  = @('AmdX3dDualCcd')
                MaxRamGB           = 32
                RequiresS3         = $true
                RequiresS0         = $false
            }

            $passResult = Test-KaanTweakOsCompatibility -TweakEntry $fullConditionEntry -TweakKey 'E2EFullCond' -SystemProfile $matchingProfile
            $passResult.PSObject.Properties.Name | Should -Contain 'IsCompatible'
            $passResult.PSObject.Properties.Name | Should -Contain 'IsConditionBlocked'
            $passResult.PSObject.Properties.Name | Should -Contain 'Reason'
            $passResult.PSObject.Properties.Name | Should -Contain 'BlockCode'
            $passResult.IsCompatible | Should -BeTrue
            $passResult.IsConditionBlocked | Should -BeFalse

            $blockedProfile = New-KaanE2ESystemProfile -BuildNumber 26100 -EditionCategory 'Home' -DeviceKind 'Laptop' `
                -CpuVendor 'Intel' -GpuVendor 'Intel' -SupportsS3Sleep $false -SupportsS0ModernStandby $true
            $failResult = Test-KaanTweakOsCompatibility -TweakEntry $fullConditionEntry -TweakKey 'E2EFullCond' -SystemProfile $blockedProfile
            $failResult.IsCompatible | Should -BeFalse
            $failResult.IsConditionBlocked | Should -BeTrue
            $failResult.Reason | Should -Not -BeNullOrEmpty
            $failResult.BlockCode | Should -Not -BeNullOrEmpty

            $wiredTargets = @(
                'functions\private\Invoke-WinUtilTweaks.ps1',
                'functions\public\Invoke-KaanCrysisTweak.ps1',
                'functions\public\Invoke-KaanTweak.ps1',
                'functions\public\Invoke-KaanDeclarativeTweak.ps1',
                'functions\public\Get-KaanTweakDiffPreview.ps1'
            )
            foreach ($rel in $wiredTargets) {
                $text = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $rel), [System.Text.Encoding]::UTF8)
                $text | Should -Match 'Test-KaanTweakOsCompatibility' -Because "$rel must enforce Test-KaanTweakOsCompatibility"
            }

            # Runtime gate enforcement: declarative tweak blocked by MinBuild must not mutate throwaway HKCU
            $regRoot = New-KaanE2ERegistryRoot
            $blockedKey = 'E2EBlockedDecl'
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.crysistweaks | Add-Member -MemberType NoteProperty -Name $blockedKey -Value ([PSCustomObject]@{
                Content  = 'E2E Blocked Build Tweak'
                MinBuild = 99999
                registry = @([PSCustomObject]@{
                    Path          = $regRoot
                    Name          = 'ShouldNotWrite'
                    Type          = 'DWord'
                    Value         = 1
                    OriginalValue = '<RemoveEntry>'
                })
            }) -Force

            $declCompat = Test-KaanTweakOsCompatibility -TweakEntry (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.crysistweaks.$blockedKey -TweakKey $blockedKey
            $declCompat.IsCompatible | Should -BeFalse
            $declCompat.IsConditionBlocked | Should -BeTrue

            $declResult = Invoke-KaanDeclarativeTweak -TweakKey $blockedKey
            $declResult | Should -BeTrue -Because 'Blocked declarative tweaks skip safely with WARN and return $true without aborting batch runs'
            Should -Invoke Write-KaanUiLog -Times 1 -ParameterFilter { $Level -eq 'WARN' -and $Message -like "*Tweak skipped*$blockedKey*" }
            (Get-ItemProperty -LiteralPath $regRoot -Name 'ShouldNotWrite' -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        }

        It 'Catalog bug fixes: Activity, HiddenFiles, WSAIFabricSvc, MpoState, Telemetry edition-gating, StandbyFix, S3Sleep, Services, DayiBatch honesty, and unused parameter wiring' -Tag 'E2E', 'Tier1', 'F6' {
            $tweaks = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks

            # 1. WPFTweaksActivity -> EnableActivityFeed = 0
            $activityFeed = @($tweaks.WPFTweaksActivity.registry | Where-Object { $_.Name -eq 'EnableActivityFeed' })
            $activityFeed.Count | Should -BeGreaterThan 0
            [string]$activityFeed[0].Value | Should -Be '0' -Because 'WPFTweaksActivity must disable EnableActivityFeed (0), not enable it (1)'

            # 2. WPFToggleHiddenFiles -> OriginalValue = 2
            $hiddenReg = @($tweaks.WPFToggleHiddenFiles.registry | Where-Object { $_.Name -eq 'Hidden' })
            $hiddenReg.Count | Should -BeGreaterThan 0
            [string]$hiddenReg[0].OriginalValue | Should -Be '2' -Because 'Windows Explorer Hidden=2 hides hidden files; 0 is invalid'

            # 3. WPFTweaksServices -> WSAIFabricSvc Manual, no SharedAccess, SvcHostSplitThresholdInKB gated <=12GB
            $wsaiSvc = @($tweaks.WPFTweaksServices.service | Where-Object { $_.Name -eq 'WSAIFabricSvc' })
            if ($wsaiSvc.Count -gt 0) {
                [string]$wsaiSvc[0].StartupType | Should -Be 'Manual' -Because 'WSAIFabricSvc must not be set to Disabled'
            }
            $sharedAccessSvc = @($tweaks.WPFTweaksServices.service | Where-Object { $_.Name -eq 'SharedAccess' })
            $sharedAccessSvc.Count | Should -Be 0 -Because 'SharedAccess (ICS) must not be disabled by WPFTweaksServices'
            $svcHostInServices = @($tweaks.WPFTweaksServices.registry | Where-Object { $_.Name -eq 'SvcHostSplitThresholdInKB' })
            $svcHostInServices.Count | Should -Be 0 -Because 'SvcHostSplitThresholdInKB must be separated and gated to <=12GB RAM, not unconditionally inside WPFTweaksServices'

            # 4. WPFToggleStandbyFix -> HKLM + both ACSettingIndex & DCSettingIndex
            $standbyRegs = @($tweaks.WPFToggleStandbyFix.registry)
            @($standbyRegs | Where-Object { $_.Path -like 'HKCU:*' }).Count | Should -Be 0 -Because 'Standby power policy belongs under HKLM, not HKCU'
            @($standbyRegs | Where-Object { $_.Name -eq 'ACSettingIndex' -and $_.Path -like 'HKLM:*' }).Count | Should -BeGreaterThan 0
            @($standbyRegs | Where-Object { $_.Name -eq 'DCSettingIndex' -and $_.Path -like 'HKLM:*' }).Count | Should -BeGreaterThan 0

            # 5. WPFToggleS3Sleep -> S3 probe / RequiresS3 + caution/Moderate risk
            [bool]$tweaks.WPFToggleS3Sleep.RequiresS3 | Should -BeTrue -Because 'WPFToggleS3Sleep must require S3 sleep capability'
            $s3Risk = if ($tweaks.WPFToggleS3Sleep.PSObject.Properties['RiskLevel']) { [string]$tweaks.WPFToggleS3Sleep.RiskLevel } else { [string]$tweaks.WPFToggleS3Sleep.Risk }
            $s3Risk | Should -BeIn @('caution', 'advanced', 'Moderate', 'Risky')

            # 6. AllowTelemetry edition-gating (0 Ent/Edu/LTSC vs 1 Home/Pro)
            $telemetryEntries = @($tweaks.PSObject.Properties | Where-Object {
                $_.Name -like '*Telemetry*' -and $_.Value.registry
            } | ForEach-Object { $_.Value })
            $hasEditionGatedTelemetry = $false
            foreach ($te in $telemetryEntries) {
                $allowZero = @($te.registry | Where-Object { $_.Name -eq 'AllowTelemetry' -and [string]$_.Value -eq '0' })
                if (($allowZero.Count -gt 0) -and ($te.PSObject.Properties['SupportedEditions'] -or $te.PSObject.Properties['MaxAllowTelemetryHomePro'])) {
                    if (@($te.SupportedEditions) -contains 'Enterprise' -and @($te.SupportedEditions) -notcontains 'Home') {
                        $hasEditionGatedTelemetry = $true
                    }
                }
            }
            $telemetryCode = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Invoke-WinUtilTweaks.ps1'), [System.Text.Encoding]::UTF8)
            $hasCodeEditionGating = ($telemetryCode -match 'AllowTelemetry') -and (
                ($telemetryCode -match 'EditionCategory|SupportedEditions') -or
                ($telemetryCode -match 'Enterprise|Education|LTSC')
            )
            ($hasEditionGatedTelemetry -or $hasCodeEditionGating) | Should -BeTrue -Because 'AllowTelemetry=0 must be edition-gated for Enterprise/Education/LTSC vs 1 for Home/Pro'

            # 7. Set-KaanMpoState -> -DisableMpo wired & DisableOverlays=1 on >=26100
            $mpoPath = Join-Path $script:repoRoot 'functions\public\Set-KaanMpoState.ps1'
            $mpoAst = [System.Management.Automation.Language.Parser]::ParseFile($mpoPath, [ref]$null, [ref]$null)
            $mpoFn = $mpoAst.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Set-KaanMpoState' }, $true)
            $disableMpoRefs = @($mpoFn.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.VariablePath.UserPath -eq 'DisableMpo' }, $true))
            $disableMpoRefs.Count | Should -BeGreaterThan 0 -Because 'Set-KaanMpoState -DisableMpo parameter must be wired in the function body'

            $null = Test-KaanE2ECommand -CommandName 'Get-KaanSystemProfile'
            Mock Get-KaanSystemProfile { New-KaanE2ESystemProfile -BuildNumber 26100 }
            Mock Set-KaanRegistry { $true }
            $null = Set-KaanMpoState -DisableMpo
            Should -Invoke Set-KaanRegistry -Times 1 -ParameterFilter { $Name -eq 'DisableOverlays' -and [string]$Value -eq '1' }

            # 8. Invoke-KaanCrysisDayiBatch honest text
            $batchText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanCrysisDayiBatch.ps1'), [System.Text.Encoding]::UTF8)
            $batchText | Should -Not -Match '19 Defender ASR'
            $batchText | Should -Not -Match 'Dynamic Tick Devre'

            # 9. Unused parameter wiring checks
            $paramChecks = @(
                @{ Rel = 'functions\public\Invoke-KaanPersistenceScan.ps1'; Fn = 'Invoke-KaanPersistenceScan'; Param = 'DryRun' },
                @{ Rel = 'functions\public\Set-KaanGamingQoS.ps1';           Fn = 'Set-KaanGamingQoS';           Param = 'Enable' },
                @{ Rel = 'functions\private\Get-KaanIspProfile.ps1';         Fn = 'Get-KaanIspProfile';          Param = 'TimeoutMs' },
                @{ Rel = 'functions\private\Set-KaanUpdateTaskState.ps1';    Fn = 'Set-KaanUpdateTaskState';     Param = 'TaskPaths' }
            )
            foreach ($pc in $paramChecks) {
                $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot $pc.Rel), [ref]$null, [ref]$null)
                $fn = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $pc.Fn }, $true)
                $refs = @($fn.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] -and $n.VariablePath.UserPath -eq $pc.Param }, $true))
                $refs.Count | Should -BeGreaterThan 0 -Because "$($pc.Fn) -$($pc.Param) must be wired in the function body"
            }
        }

        It 'Myth and harmful tweak blacklist: rejects placebo, destructive, and obsolete settings across configs and functions' -Tag 'E2E', 'Tier1', 'F6' {
            $blacklistedKeys = @(
                'WPFTweaksDisableWarningForUnsignedRdp',
                'WPFTweaksRevertStartMenu',
                'WPFTweaksRazerBlock',
                'WPFTweaksDisableSysMainSSD',
                'WPFTweaksTcpNoDelayThrottling',
                'WPFTweaksDisableGameBarPresenceWriter',
                'WPFPagefileOptimize'
            )

            foreach ($cfgName in @('tweaks', 'crysistweaks', 'crysisconfig')) {
                $cfg = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.$cfgName
                $propNames = @($cfg.PSObject.Properties.Name)
                foreach ($badKey in $blacklistedKeys) {
                    $propNames | Should -Not -Contain $badKey -Because "$badKey is harmful/myth and must be removed from $cfgName.json"
                }
            }

            $allConfigText = (@('tweaks', 'kaantweaks', 'kaanconfig') | ForEach-Object {
                [System.IO.File]::ReadAllText((Join-Path $script:repoRoot "config\$_.json"), [System.Text.Encoding]::UTF8)
            }) -join "`n"

            $allConfigText | Should -Not -Match 'useplatformclock\s+true'
            $allConfigText | Should -Not -Match 'disabledynamictick\s+yes'
            $allConfigText | Should -Not -Match 'autotuninglevel\s*=\s*disabled'
            $allConfigText | Should -Not -Match '"Name"\s*:\s*"NetworkThrottlingIndex"'
            $allConfigText | Should -Not -Match '"Name"\s*:\s*"DisablePagingExecutive"'
            $allConfigText | Should -Not -Match '"Name"\s*:\s*"WaaSMedicSvc"'
            $allConfigText | Should -Not -Match '"Name"\s*:\s*"NoLazyMode"'
            $allConfigText | Should -Not -Match 'MicrosoftWindows\.Client\.WebExperience|Microsoft\.Windows\.WebExperience|WidgetsPlatformRuntime'

            $fnFiles = Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'functions') -Recurse -File -Filter '*.ps1'
            foreach ($f in $fnFiles) {
                $codeLines = ([System.IO.File]::ReadAllLines($f.FullName, [System.Text.Encoding]::UTF8) | Where-Object { $_ -notmatch '^\s*#' }) -join "`n"
                $codeLines | Should -Not -Match 'bcdedit[^\r\n]*useplatformclock\s+true' -Because "$($f.Name) must not force HPET useplatformclock=true"
                $codeLines | Should -Not -Match 'bcdedit[^\r\n]*disabledynamictick\s+yes' -Because "$($f.Name) must not force disabledynamictick=yes"
                $codeLines | Should -Not -Match 'autotuninglevel\s*=\s*disabled' -Because "$($f.Name) must not disable TCP autotuning"
                $codeLines | Should -Not -Match 'NoLazyMode\D+1' -Because "$($f.Name) must not set NoLazyMode=1"
                $codeLines | Should -Not -Match 'DisablePagingExecutive' -Because "$($f.Name) must not set DisablePagingExecutive"
            }

            # Hibernate: no blind powercfg -h off on laptops
            if ((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks.PSObject.Properties['WPFTweaksHiber']) {
                $hiber = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks.WPFTweaksHiber
                $hiberJson = $hiber | ConvertTo-Json -Depth 10
                if ($hiberJson -match 'powercfg(?:\.exe)?\s+[/-]h(?:ibernate)?\s+off') {
                    @($hiber.RequiredChassis) | Should -Contain 'Desktop' -Because 'Blind powercfg -h off must be restricted to Desktop chassis via RequiredChassis'
                }
            }

            # Ultimate Performance activation gated against Laptop (Desktop only) and Dual-CCD X3D
            $ultProps = @((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.crysistweaks.PSObject.Properties + (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks.PSObject.Properties | Where-Object {
                $_.Name -eq 'WPFAddUltPerf' -or (
                    ($_.Name -notmatch 'Remove|Disable') -and
                    ($_.Name -match 'Ultimate|UltPerf' -or ($_.Value.Content -match 'Nihai Performans|Ultimate Performance')) -and
                    ($_.Value.Content -notmatch 'Devre Dışı|Remove|Disable')
                )
            })
            foreach ($up in $ultProps) {
                $entry = $up.Value
                @($entry.RequiredChassis) | Should -Contain 'Desktop' -Because "$($up.Name) must restrict Ultimate Performance activation to Desktop chassis"
                @($entry.ExcludedCpuTraits) | Should -Contain 'AmdX3dDualCcd' -Because "$($up.Name) must exclude AmdX3dDualCcd"
            }
        }

        It 'Catalog deduplication, 3-profile preset simplification, crysistweaks build metadata, and AppX allowlist enforcement' -Tag 'E2E', 'Tier1', 'F6' {
            $tweaksNames = @((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks.PSObject.Properties.Name)
            $crysisNames = @((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.crysistweaks.PSObject.Properties.Name)
            $combined = @($tweaksNames + $crysisNames)

            # Deduplication checks
            (($combined -contains 'WPFTweaksDisablePowerThrottling') -and ($combined -contains 'WPFTweaksPowerThrottling')) | Should -BeFalse -Because 'PowerThrottling duplicate entries must be consolidated'
            (($combined -contains 'WPFTweaksDisableIPv6') -and ($combined -contains 'WPFTweaksIPv6Mode')) | Should -BeFalse -Because 'IPv6 duplicate entries must be consolidated'
            (($combined -contains 'WPFTweaksDisableRecallPolicy') -and ($combined -contains 'WPFTweaksRecallAiDisable')) | Should -BeFalse -Because 'Recall duplicate entries must be consolidated'

            # preset.json simplified to 3 clean tweak profiles + no WPFTweaksRemoveEdge in KaanUtil
            $preset = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.preset
            $tweakPresetKeys = @($preset.PSObject.Properties.Name | Where-Object {
                $_ -notlike 'Appx*' -and $_ -notlike 'KaanDeveloper' -and $_ -notlike 'KaanGamer' -and $_ -notlike 'KaanSecurity' -and $_ -notlike 'KaanOffice' -and (-not $_.StartsWith('_'))
            })
            $tweakPresetKeys.Count | Should -Be 3 -Because 'preset.json must simplify 7 overlapping tweak presets to 3 clean safe profiles'
            if ($preset.PSObject.Properties['KaanUtil']) {
                @($preset.KaanUtil) | Should -Not -Contain 'WPFTweaksRemoveEdge'
            }

            # crysistweaks build metadata
            $hasBuildMetadata = @((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.crysistweaks.PSObject.Properties | Where-Object {
                (-not $_.Name.StartsWith('_')) -and ($null -ne $_.Value.PSObject.Properties['MinBuild'] -or $null -ne $_.Value.PSObject.Properties['MaxBuild'])
            })
            $hasBuildMetadata.Count | Should -BeGreaterThan 0 -Because 'crysistweaks.json must carry MinBuild/MaxBuild metadata on OS-gated tweaks'

            # appx_allowlist includes Microsoft.XboxGamingOverlay & Invoke-KaanTweak enforces Test-KaanAppxProtected
            @((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.appx_allowlist.ProtectedPackages) | Should -Contain 'Microsoft.XboxGamingOverlay'
            Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.XboxGamingOverlay' | Should -BeTrue
            $invokeTweakText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanTweak.ps1'), [System.Text.Encoding]::UTF8)
            $invokeTweakText | Should -Match 'Test-KaanAppxProtected'
        }

        It 'Invoke-KaanSmartOptimizer uses Get-KaanSystemProfile (incl. Qualcomm VEN_5143) and omits broken or blind recommendations' -Tag 'E2E', 'Tier1', 'F6' {
            $null = Test-KaanE2ECommand -CommandName 'Get-KaanSystemProfile'
            $smartOptText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanSmartOptimizer.ps1'), [System.Text.Encoding]::UTF8)
            $smartOptText | Should -Match 'Get-KaanSystemProfile' -Because 'Invoke-KaanSmartOptimizer must consume unified Get-KaanSystemProfile'

            Mock Get-KaanSystemProfile {
                New-KaanE2ESystemProfile -BuildNumber 26100 -EditionCategory 'Home' -Architecture 'ARM64' -DeviceKind 'Laptop' `
                    -HasBattery $true -SupportsS0ModernStandby $true -SupportsS3Sleep $false -CpuVendor 'Qualcomm' `
                    -CpuName 'Snapdragon X Elite' -GpuVendor 'Qualcomm' -PciVendorId 'VEN_5143'
            }
            $qcomPlan = Invoke-KaanSmartOptimizer -DryRun
            @($qcomPlan.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksDisableMpo'
            @($qcomPlan.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksLsaProtection'
            @($qcomPlan.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksDisableCpuParking'

            Mock Get-KaanSystemProfile {
                New-KaanE2ESystemProfile -BuildNumber 26100 -EditionCategory 'Home' -DeviceKind 'Desktop' `
                    -CpuVendor 'AMD' -CpuName 'AMD Ryzen 9 7950X3D' -Cores 16 -LogicalProcessors 32 `
                    -IsAmdX3d $true -IsAmdX3dDualCcd $true -HasAmd3dVCacheDriver $true -GpuVendor 'NVIDIA' -PciVendorId 'VEN_10DE' -TotalGB 32.0
            }
            $x3dPlan = Invoke-KaanSmartOptimizer -DryRun
            @($x3dPlan.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksDisableMpo'
            @($x3dPlan.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksLsaProtection'
            @($x3dPlan.RecommendedTweaks) | Should -Not -Contain 'WPFTweaksPowerThrottling'
        }

        It 'Tweak Metadata Schema completeness across tweaks.json, crysistweaks.json, and crysisconfig.json' -Tag 'E2E', 'Tier1', 'F6' {
            $missingList = [System.Collections.Generic.List[string]]::new()
            foreach ($cfgName in @('tweaks', 'crysistweaks', 'crysisconfig')) {
                $cfg = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.$cfgName
                foreach ($prop in $cfg.PSObject.Properties) {
                    if ($prop.Name.StartsWith('_', [System.StringComparison]::Ordinal)) { continue }
                    $entry = $prop.Value
                    if ([string]::IsNullOrWhiteSpace([string]$entry.Content)) { $missingList.Add("$cfgName.$($prop.Name):Content") }
                    if ([string]::IsNullOrWhiteSpace([string]$entry.Description)) { $missingList.Add("$cfgName.$($prop.Name):Description") }
                    $hasRisk = (-not [string]::IsNullOrWhiteSpace([string]$entry.RiskLevel)) -or (-not [string]::IsNullOrWhiteSpace([string]$entry.Risk))
                    if (-not $hasRisk) { $missingList.Add("$cfgName.$($prop.Name):RiskLevel") }
                    if ($null -eq $entry.PSObject.Properties['RequiresReboot'] -or ($entry.RequiresReboot -isnot [bool])) {
                        $missingList.Add("$cfgName.$($prop.Name):RequiresReboot")
                    }
                    if ([string]::IsNullOrWhiteSpace([string]$entry.ImpactLabel)) { $missingList.Add("$cfgName.$($prop.Name):ImpactLabel") }
                    if ([string]::IsNullOrWhiteSpace([string]$entry.TechnicalTarget)) { $missingList.Add("$cfgName.$($prop.Name):TechnicalTarget") }
                }
            }
            ($missingList | Select-Object -First 10) | Should -BeNullOrEmpty -Because "All config entries must fulfill PROJECT.md Tweak Metadata Schema (missing: $($missingList.Count))"
        }
    }

    Context 'F6 Tier 2: Compatibility Boundaries, Fail-Open, AppX Guard & Legacy Alias Resolution' {

        It 'Fail-Open compatibility on Unknown hardware traits and safe skip for unresolved GPU DisplayClassKeyPath' -Tag 'E2E', 'Tier2', 'F6' {
            $compatCmd = Test-KaanE2ECommand -CommandName 'Test-KaanTweakOsCompatibility'
            $compatCmd.Parameters.ContainsKey('SystemProfile') | Should -BeTrue

            $unknownProfile = New-KaanE2ESystemProfile -BuildNumber 26100 -EditionCategory 'Unknown' -DeviceKind 'Unknown' `
                -CpuVendor 'Unknown' -CpuName 'Unknown' -TotalGB 0 -GpusOverride @(
                    [PSCustomObject]@{
                        Name                = 'Microsoft Basic Display Adapter'
                        Vendor              = 'Unknown'
                        PciVendorId         = ''
                        PnpDeviceId         = 'ROOT\BASICDISPLAY\0000'
                        DisplayClassKeyPath = $null
                        DedicatedVramBytes  = 0
                        IsDiscrete          = $false
                        IsPrimary           = $true
                    }
                )

            $generalTweak = [PSCustomObject]@{ MinBuild = 19045; Content = 'General Safe Tweak' }
            $generalRes = Test-KaanTweakOsCompatibility -TweakEntry $generalTweak -TweakKey 'E2EGeneral' -SystemProfile $unknownProfile
            $generalRes.IsCompatible | Should -BeTrue
            $generalRes.IsConditionBlocked | Should -BeFalse

            $gpuSpecificTweak = [PSCustomObject]@{ RequiredGpuVendors = @('NVIDIA'); Content = 'NVIDIA Driver Tweak' }
            $gpuRes = Test-KaanTweakOsCompatibility -TweakEntry $gpuSpecificTweak -TweakKey 'E2EGpu' -SystemProfile $unknownProfile
            $gpuRes.IsCompatible | Should -BeFalse
            $gpuRes.IsConditionBlocked | Should -BeTrue
        }

        It 'Exact boundary transitions for MaxRamGB (12.0 vs 12.1) and MinBuild/MaxBuild (26099 vs 26100)' -Tag 'E2E', 'Tier2', 'F6' {
            $compatCmd = Test-KaanE2ECommand -CommandName 'Test-KaanTweakOsCompatibility'
            $compatCmd.Parameters.ContainsKey('SystemProfile') | Should -BeTrue

            $ramTweak = [PSCustomObject]@{ MaxRamGB = 12 }
            $p12 = New-KaanE2ESystemProfile -TotalGB 12.0
            $p121 = New-KaanE2ESystemProfile -TotalGB 12.1

            (Test-KaanTweakOsCompatibility -TweakEntry $ramTweak -TweakKey 'E2ERam' -SystemProfile $p12).IsCompatible | Should -BeTrue
            $ramBlocked = Test-KaanTweakOsCompatibility -TweakEntry $ramTweak -TweakKey 'E2ERam' -SystemProfile $p121
            $ramBlocked.IsCompatible | Should -BeFalse
            $ramBlocked.IsConditionBlocked | Should -BeTrue

            $minBuildTweak = [PSCustomObject]@{ MinBuild = 26100 }
            $maxBuildTweak = [PSCustomObject]@{ MaxBuild = 26099 }
            $p26099 = New-KaanE2ESystemProfile -BuildNumber 26099
            $p26100 = New-KaanE2ESystemProfile -BuildNumber 26100

            (Test-KaanTweakOsCompatibility -TweakEntry $minBuildTweak -TweakKey 'E2EMin' -SystemProfile $p26099).IsCompatible | Should -BeFalse
            (Test-KaanTweakOsCompatibility -TweakEntry $minBuildTweak -TweakKey 'E2EMin' -SystemProfile $p26100).IsCompatible | Should -BeTrue
            (Test-KaanTweakOsCompatibility -TweakEntry $maxBuildTweak -TweakKey 'E2EMax' -SystemProfile $p26099).IsCompatible | Should -BeTrue
            (Test-KaanTweakOsCompatibility -TweakEntry $maxBuildTweak -TweakKey 'E2EMax' -SystemProfile $p26100).IsCompatible | Should -BeFalse
        }

        It 'ExcludedCpuTraits AmdX3dDualCcd blocks Ultimate Performance while permitting Balanced and XboxGamingOverlay' -Tag 'E2E', 'Tier2', 'F6' {
            $compatCmd = Test-KaanE2ECommand -CommandName 'Test-KaanTweakOsCompatibility'
            $compatCmd.Parameters.ContainsKey('SystemProfile') | Should -BeTrue

            $x3dDualCcd = New-KaanE2ESystemProfile -CpuVendor 'AMD' -CpuName 'AMD Ryzen 9 7950X3D' -IsAmdX3d $true -IsAmdX3dDualCcd $true -HasAmd3dVCacheDriver $true
            $ultimateEntry = [PSCustomObject]@{ ExcludedCpuTraits = @('AmdX3dDualCcd'); Content = 'Ultimate Performance' }
            $balancedEntry = [PSCustomObject]@{ MinBuild = 19045; Content = 'Balanced Power Plan' }

            $ultRes = Test-KaanTweakOsCompatibility -TweakEntry $ultimateEntry -TweakKey 'E2EUltimate' -SystemProfile $x3dDualCcd
            $ultRes.IsCompatible | Should -BeFalse
            $ultRes.IsConditionBlocked | Should -BeTrue

            $balRes = Test-KaanTweakOsCompatibility -TweakEntry $balancedEntry -TweakKey 'E2EBalanced' -SystemProfile $x3dDualCcd
            $balRes.IsCompatible | Should -BeTrue
            $balRes.IsConditionBlocked | Should -BeFalse

            Test-KaanAppxProtected -PackageIdOrKey 'Microsoft.XboxGamingOverlay' | Should -BeTrue
        }

        It 'RequiresS3 blocks on S0-only Modern Standby laptops and SupportedEditions gates AllowTelemetry=0 on Home/Pro' -Tag 'E2E', 'Tier2', 'F6' {
            $compatCmd = Test-KaanE2ECommand -CommandName 'Test-KaanTweakOsCompatibility'
            $compatCmd.Parameters.ContainsKey('SystemProfile') | Should -BeTrue

            $s0Laptop = New-KaanE2ESystemProfile -DeviceKind 'Laptop' -HasBattery $true -SupportsS0ModernStandby $true -SupportsS3Sleep $false
            $s3Tweak = [PSCustomObject]@{ RequiresS3 = $true; Content = 'S3 Classical Sleep' }
            $s3Res = Test-KaanTweakOsCompatibility -TweakEntry $s3Tweak -TweakKey 'WPFToggleS3Sleep' -SystemProfile $s0Laptop
            $s3Res.IsCompatible | Should -BeFalse
            $s3Res.IsConditionBlocked | Should -BeTrue

            $telZeroEntry = [PSCustomObject]@{ SupportedEditions = @('Enterprise', 'Education', 'LTSC'); Content = 'AllowTelemetry=0' }
            foreach ($ed in @('Home', 'Pro')) {
                $prof = New-KaanE2ESystemProfile -EditionCategory $ed
                $res = Test-KaanTweakOsCompatibility -TweakEntry $telZeroEntry -TweakKey 'AllowTelemetry0' -SystemProfile $prof
                $res.IsCompatible | Should -BeFalse
                $res.IsConditionBlocked | Should -BeTrue
            }
            $entRes = Test-KaanTweakOsCompatibility -TweakEntry $telZeroEntry -TweakKey 'AllowTelemetry0' -SystemProfile (New-KaanE2ESystemProfile -EditionCategory 'Enterprise')
            $entRes.IsCompatible | Should -BeTrue
        }

        It 'Invoke-KaanTweak blocks removing protected AppX Microsoft.XboxGamingOverlay even when invoked directly' -Tag 'E2E', 'Tier2', 'F6' {
            Mock Remove-WinUtilAPPX { }
            Mock Remove-WinUtilProvisionedAPPX { }
            if (-not (Get-Command -Name 'Get-AppxPackage' -ErrorAction SilentlyContinue)) {
                function script:Get-AppxPackage { @() }
            }
            Mock Get-AppxPackage { @() }

            $targetKey = 'WPFAppxMicrosoft_XboxGamingOverlay'
            if (-not (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.appx.PSObject.Properties[$targetKey]) {
                (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.appx | Add-Member -MemberType NoteProperty -Name $targetKey -Value ([PSCustomObject]@{
                    Content      = 'Xbox Game Bar'
                    PackageId    = 'Microsoft.XboxGamingOverlay'
                    SafeToRemove = $false
                }) -Force
            }

            $res = Invoke-KaanTweak -TweakId $targetKey
            $res | Should -BeFalse
            Should -Invoke Remove-WinUtilAPPX -Times 0 -Exactly
            Should -Invoke Remove-WinUtilProvisionedAPPX -Times 0 -Exactly
        }

        It 'Resolve-KaanTweakId and Get-KaanLegacyKeyMap resolve legacy aliases and handle null or unknown IDs under tr-TR culture' -Tag 'E2E', 'Tier2', 'F6' {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')

            $legacyMap = Get-KaanLegacyKeyMap
            $legacyMap.ContainsKey('WPFTweaksDisableMpo') | Should -BeTrue
            $mpoAlias = $legacyMap['WPFTweaksDisableMpo']
            @($mpoAlias.Keys) | Should -Contain 'WPFMultiplaneOverlay'

            $resolved = @(Resolve-KaanTweakId -TweakId 'WPFTweaksDisableMpo')
            $resolved.Count | Should -Be 1
            $resolved[0].Key | Should -Be 'WPFMultiplaneOverlay'
            $resolved[0].ConfigName | Should -Be 'tweaks'

            @(Resolve-KaanTweakId -TweakId $null).Count | Should -Be 0
            @(Resolve-KaanTweakId -TweakId '').Count | Should -Be 0
            @(Resolve-KaanTweakId -TweakId '   ').Count | Should -Be 0
            @(Resolve-KaanTweakId -TweakId 'WPFNonExistentTweak_E2E_999').Count | Should -Be 0
        }
    }

    Context 'F7 Tier 1: Scan-First State Probe, Read-Only Diff Preview & Atomic LIFO Revert' {

        It 'Get-KaanTweakCurrentState returns Applied and NotApplied accurately against isolated throwaway HKCU keys' -Tag 'E2E', 'Tier1', 'F7' {
            $null = Test-KaanE2ECommand -CommandName 'Get-KaanTweakCurrentState'
            $regRoot = New-KaanE2ERegistryRoot
            Set-ItemProperty -LiteralPath $regRoot -Name 'ProbeDword' -Type DWord -Value 0 -Force

            $tweakKey = 'E2EStateProbe'
            $entry = [PSCustomObject]@{
                Content  = 'E2E Probe'
                Type     = 'Toggle'
                registry = @([PSCustomObject]@{
                    Path          = $regRoot
                    Name          = 'ProbeDword'
                    Type          = 'DWord'
                    Value         = '1'
                    OriginalValue = '0'
                })
            }
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name $tweakKey -Value $entry -Force

            $sysProfile = New-KaanE2ESystemProfile
            (Get-KaanTweakCurrentState -TweakEntry $entry -TweakKey $tweakKey -SystemProfile $sysProfile) | Should -Be 'NotApplied'

            Set-ItemProperty -LiteralPath $regRoot -Name 'ProbeDword' -Type DWord -Value 1 -Force
            (Get-KaanTweakCurrentState -TweakEntry $entry -TweakKey $tweakKey -SystemProfile $sysProfile) | Should -Be 'Applied'
        }

        It 'Get-KaanTweakDiffPreview is strictly read-only and accurately reports WillApply, AlreadyApplied, IncompatibleOs, and Summary' -Tag 'E2E', 'Tier1', 'F7' {
            $regRoot = New-KaanE2ERegistryRoot
            Set-ItemProperty -LiteralPath $regRoot -Name 'AppliedKey' -Type DWord -Value 1 -Force
            Set-ItemProperty -LiteralPath $regRoot -Name 'PendingKey' -Type DWord -Value 0 -Force

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2EDiffApplied' -Value ([PSCustomObject]@{
                Content  = 'E2E Applied'
                Risk     = 'safe'
                registry = @([PSCustomObject]@{ Path = $regRoot; Name = 'AppliedKey'; Type = 'DWord'; Value = '1'; OriginalValue = '0' })
            }) -Force
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2EDiffPending' -Value ([PSCustomObject]@{
                Content  = 'E2E Pending'
                Risk     = 'caution'
                registry = @([PSCustomObject]@{ Path = $regRoot; Name = 'PendingKey'; Type = 'DWord'; Value = '1'; OriginalValue = '0' })
            }) -Force
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2EDiffFuture' -Value ([PSCustomObject]@{
                Content  = 'E2E Future OS'
                Risk     = 'safe'
                MinBuild = 99999
                registry = @([PSCustomObject]@{ Path = $regRoot; Name = 'FutureKey'; Type = 'DWord'; Value = '1'; OriginalValue = '<RemoveEntry>' })
            }) -Force

            $preview = Get-KaanTweakDiffPreview -TweakKeys @('E2EDiffApplied', 'E2EDiffPending', 'E2EDiffFuture')
            $preview.Summary.Total | Should -Be 3
            $preview.Summary.AlreadyApplied | Should -Be 1
            $preview.Summary.WillApply | Should -Be 1
            $preview.Summary.IncompatibleOs | Should -Be 1

            # Verify zero host/HKCU mutation
            (Get-ItemProperty -LiteralPath $regRoot -Name 'PendingKey').PendingKey | Should -Be 0
            (Get-ItemProperty -LiteralPath $regRoot -Name 'FutureKey' -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        }

        It 'Save-KaanTweakBackup writes atomic JSON ledger with Steps[], OriginalKind, __ABSENT__, SHA-256, and zero leftover .tmp files' -Tag 'E2E', 'Tier1', 'F7' {
            $regRoot = New-KaanE2ERegistryRoot
            Set-ItemProperty -LiteralPath $regRoot -Name 'ExistingDw' -Type DWord -Value 42 -Force
            Set-ItemProperty -LiteralPath $regRoot -Name 'ExistingStr' -Type String -Value 'before' -Force

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2EBackupLedger' -Value ([PSCustomObject]@{
                Content  = 'E2E Backup Ledger'
                registry = @(
                    [PSCustomObject]@{ Path = $regRoot; Name = 'ExistingDw';  Type = 'DWord';  Value = 99 },
                    [PSCustomObject]@{ Path = $regRoot; Name = 'ExistingStr'; Type = 'String'; Value = 'after' },
                    [PSCustomObject]@{ Path = $regRoot; Name = 'AbsentVal';   Type = 'DWord';  Value = 1 }
                )
            }) -Force

            $bk = Save-KaanTweakBackup -TweakKeys @('E2EBackupLedger')
            $bk.Success | Should -BeTrue
            $bk.Sha256 | Should -Match '^[0-9a-f]{64}$'
            Test-Path -LiteralPath $bk.Path -PathType Leaf | Should -BeTrue
            $bk.Path.StartsWith($script:localAppDataRoot, [System.StringComparison]::OrdinalIgnoreCase) | Should -BeTrue

            $backupDir = Split-Path -Path $bk.Path -Parent
            @(Get-ChildItem -LiteralPath $backupDir -Filter '*.tmp' -ErrorAction SilentlyContinue).Count | Should -Be 0

            $envelope = [System.IO.File]::ReadAllText($bk.Path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            $state = if ($envelope.PSObject.Properties['StateJson']) {
                ([string]$envelope.StateJson) | ConvertFrom-Json
            } else {
                $envelope
            }

            $state.PSObject.Properties.Name | Should -Contain 'Steps' -Because 'PROJECT.md Atomic Revert Ledger requires ordered Steps[]'
            $steps = @($state.Steps)
            $steps.Count | Should -BeGreaterOrEqual 3

            $dwStep = @($steps | Where-Object { $_.Target -like '*ExistingDw' })[0]
            $dwStep.OriginalKind | Should -Be 'DWord'
            [int]$dwStep.OriginalValue | Should -Be 42
            [bool]$dwStep.Existed | Should -BeTrue

            $strStep = @($steps | Where-Object { $_.Target -like '*ExistingStr' })[0]
            $strStep.OriginalKind | Should -Be 'String'
            [string]$strStep.OriginalValue | Should -Be 'before'
            [bool]$strStep.Existed | Should -BeTrue

            $absStep = @($steps | Where-Object { $_.Target -like '*AbsentVal' })[0]
            [string]$absStep.OriginalValue | Should -Be '__ABSENT__'
            [bool]$absStep.Existed | Should -BeFalse
        }

        It 'Restore-KaanTweakBackup and Invoke-WPFRestoreTweakBackup restore DWord/String/QWord and remove __ABSENT__ entries cleanly' -Tag 'E2E', 'Tier1', 'F7' {
            $regRoot = New-KaanE2ERegistryRoot
            Set-ItemProperty -LiteralPath $regRoot -Name 'DwKey'  -Type DWord  -Value 7 -Force
            Set-ItemProperty -LiteralPath $regRoot -Name 'StrKey' -Type String -Value 'origText' -Force
            Set-ItemProperty -LiteralPath $regRoot -Name 'QwKey'  -Type QWord  -Value ([int64]5000000000) -Force

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2ERestoreTypes' -Value ([PSCustomObject]@{
                Content  = 'E2E Restore Types'
                registry = @(
                    [PSCustomObject]@{ Path = $regRoot; Name = 'DwKey';     Type = 'DWord';  Value = 99 },
                    [PSCustomObject]@{ Path = $regRoot; Name = 'StrKey';    Type = 'String'; Value = 'changedText' },
                    [PSCustomObject]@{ Path = $regRoot; Name = 'QwKey';     Type = 'QWord';  Value = 1 },
                    [PSCustomObject]@{ Path = $regRoot; Name = 'NewAbsent'; Type = 'DWord';  Value = 1 }
                )
            }) -Force

            $bk = Save-KaanTweakBackup -TweakKeys @('E2ERestoreTypes')
            $bk.Success | Should -BeTrue

            # Mutate throwaway HKCU keys
            Set-ItemProperty -LiteralPath $regRoot -Name 'DwKey'     -Type DWord  -Value 99 -Force
            Set-ItemProperty -LiteralPath $regRoot -Name 'StrKey'    -Type String -Value 'changedText' -Force
            Set-ItemProperty -LiteralPath $regRoot -Name 'QwKey'     -Type QWord  -Value ([int64]1) -Force
            Set-ItemProperty -LiteralPath $regRoot -Name 'NewAbsent' -Type DWord  -Value 1 -Force

            $restoreRes = Restore-KaanTweakBackup -BackupPath $bk.Path
            $restoreRes.Success | Should -BeTrue

            $rk = Get-Item -LiteralPath $regRoot
            [int]$rk.GetValue('DwKey') | Should -Be 7
            [string]$rk.GetValueKind('DwKey') | Should -Be 'DWord'
            [string]$rk.GetValue('StrKey') | Should -Be 'origText'
            [string]$rk.GetValueKind('StrKey') | Should -Be 'String'
            [int64]$rk.GetValue('QwKey') | Should -Be ([int64]5000000000)
            [string]$rk.GetValueKind('QwKey') | Should -Be 'QWord'
            ($rk.GetValueNames() -contains 'NewAbsent') | Should -BeFalse

            # Also verify Invoke-WPFRestoreTweakBackup honors the overridden backup root when invoked
            if (Get-Command -Name 'Show-WinUtilMessage' -ErrorAction SilentlyContinue) {
                Mock Show-WinUtilMessage { 'Yes' }
            }
            if (Get-Command -Name 'Start-WinUtilJob' -ErrorAction SilentlyContinue) {
                Mock Start-WinUtilJob {
                    param($Name, $Description, $Parameters, $ScriptBlock)
                    $null = $Name
                    $null = $Description
                    & $ScriptBlock $Parameters.BackupPath
                }
            }
            Set-ItemProperty -LiteralPath $regRoot -Name 'DwKey' -Type DWord -Value 88 -Force
            Invoke-WPFRestoreTweakBackup
            [int](Get-ItemProperty -LiteralPath $regRoot -Name 'DwKey').DwKey | Should -Be 7
        }

        It 'Unified backup root honors $env:LocalAppData and $sync.winutildir overrides without ProgramData vs LocalAppData split' -Tag 'E2E', 'Tier1', 'F7' {
            $regRoot = New-KaanE2ERegistryRoot
            Set-ItemProperty -LiteralPath $regRoot -Name 'RootTest' -Type DWord -Value 1 -Force

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2ERootCheck' -Value ([PSCustomObject]@{
                Content  = 'E2E Root Check'
                registry = @([PSCustomObject]@{ Path = $regRoot; Name = 'RootTest'; Type = 'DWord'; Value = 2 })
            }) -Force

            $null = Test-KaanE2ECommand -CommandName 'Get-KaanUnifiedBackupRoot'
            $expectedEnvRoot = Join-Path $script:localAppDataRoot 'winutil\backups'
            (Get-KaanUnifiedBackupRoot) | Should -Be $expectedEnvRoot

            $bk = Save-KaanTweakBackup -TweakKeys @('E2ERootCheck')
            $bk.Success | Should -BeTrue
            $bk.Path.StartsWith($expectedEnvRoot, [System.StringComparison]::OrdinalIgnoreCase) | Should -BeTrue
            $bk.Path | Should -Not -Match 'ProgramData\\KaanToolbox\\backups'

            # Verify $sync.winutildir override is honored identically by Save-KaanTweakBackup and Invoke-WPFRestoreTweakBackup
            $customWinUtilDir = Join-Path $script:workRoot 'CustomWinUtilRoot'
            $expectedCustomRoot = Join-Path $customWinUtilDir 'backups'
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).winutildir = $customWinUtilDir
            (Get-KaanUnifiedBackupRoot) | Should -Be $expectedCustomRoot

            $bkCustom = Save-KaanTweakBackup -TweakKeys @('E2ERootCheck')
            $bkCustom.Success | Should -BeTrue
            $bkCustom.Path.StartsWith($expectedCustomRoot, [System.StringComparison]::OrdinalIgnoreCase) | Should -BeTrue
            $bkCustom.Path | Should -Not -Match 'ProgramData\\KaanToolbox\\backups'

            Set-ItemProperty -LiteralPath $regRoot -Name 'RootTest' -Type DWord -Value 2 -Force
            $script:capturedRestoreBackupPath = $null
            Mock Show-WinUtilMessage { 'Yes' }
            Mock Start-WinUtilJob {
                param($Name, $Description, $Parameters, $ScriptBlock)
                $null = $Name
                $null = $Description
                $script:capturedRestoreBackupPath = $Parameters.BackupPath
                & $ScriptBlock $Parameters.BackupPath
            }
            Invoke-WPFRestoreTweakBackup
            $script:capturedRestoreBackupPath | Should -Be $bkCustom.Path
            [int](Get-ItemProperty -LiteralPath $regRoot -Name 'RootTest').RootTest | Should -Be 1

            $unifiedConsumers = @(
                'functions\private\ConvertTo-KaanRegExportContent.ps1',
                'functions\public\Invoke-WPFRestoreTweakBackup.ps1',
                'functions\private\Invoke-WinUtilTweaks.ps1',
                'functions\public\Invoke-KaanCrysisTweak.ps1'
            )
            foreach ($rel in $unifiedConsumers) {
                $content = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot $rel), [System.Text.Encoding]::UTF8)
                $content | Should -Match 'Get-KaanUnifiedBackupRoot' -Because "$rel must wire Get-KaanUnifiedBackupRoot"
            }

            $origHelperText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Get-KaanOriginalBackupFile.ps1'), [System.Text.Encoding]::UTF8)
            $origHelperText | Should -Match 'function\s+Get-KaanUnifiedBackupRoot'
            $origHelperText | Should -Match 'Get-KaanBackupRoot'
        }
    }

    Context 'F7 Tier 2: State Edge Cases, Dry-Run, Tamper Detection & LIFO Ordering' {

        It 'Get-KaanTweakCurrentState returns Blocked for incompatible tweaks and Unknown for script-only entries' -Tag 'E2E', 'Tier2', 'F7' {
            $null = Test-KaanE2ECommand -CommandName 'Get-KaanTweakCurrentState'
            $sysProfile = New-KaanE2ESystemProfile -BuildNumber 19045

            $blockedEntry = [PSCustomObject]@{
                Content  = 'Blocked Win11 Tweak'
                MinBuild = 26100
                registry = @([PSCustomObject]@{ Path = 'HKCU:\Software\KaanUtilE2ETest_Unused'; Name = 'X'; Value = '1' })
            }
            (Get-KaanTweakCurrentState -TweakEntry $blockedEntry -TweakKey 'E2EBlocked' -SystemProfile $sysProfile) | Should -Be 'Blocked'

            $scriptOnlyEntry = [PSCustomObject]@{
                Content      = 'Script Only Tweak'
                InvokeScript = @('Write-Output "noop"')
            }
            (Get-KaanTweakCurrentState -TweakEntry $scriptOnlyEntry -TweakKey 'E2EScriptOnly' -SystemProfile $sysProfile) | Should -Be 'Unknown'
        }

        It 'Save-KaanTweakBackup -DryRun and Restore-KaanTweakBackup -DryRun perform zero disk and registry mutations' -Tag 'E2E', 'Tier2', 'F7' {
            $regRoot = New-KaanE2ERegistryRoot
            Set-ItemProperty -LiteralPath $regRoot -Name 'DryVal' -Type DWord -Value 15 -Force

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2EDryBackup' -Value ([PSCustomObject]@{
                Content  = 'E2E Dry Backup'
                registry = @([PSCustomObject]@{ Path = $regRoot; Name = 'DryVal'; Type = 'DWord'; Value = 99 })
            }) -Force

            $dryDir = Join-Path $script:workRoot 'DryBackups'
            New-Item -ItemType Directory -Path $dryDir -Force | Out-Null

            $saveDry = Save-KaanTweakBackup -TweakKeys @('E2EDryBackup') -BackupDir $dryDir -DryRun
            $saveDry.Success | Should -BeTrue
            $saveDry.DryRun | Should -BeTrue
            @(Get-ChildItem -LiteralPath $dryDir -File).Count | Should -Be 0

            $realBk = Save-KaanTweakBackup -TweakKeys @('E2EDryBackup') -BackupDir $dryDir
            Set-ItemProperty -LiteralPath $regRoot -Name 'DryVal' -Type DWord -Value 99 -Force

            $restDry = Restore-KaanTweakBackup -BackupPath $realBk.Path -DryRun
            $restDry.Success | Should -BeTrue
            $restDry.DryRun | Should -BeTrue
            [int](Get-ItemProperty -LiteralPath $regRoot -Name 'DryVal').DryVal | Should -Be 99
        }

        It 'Restore-KaanTweakBackup rejects tampered SHA-256 and malformed JSON without partial throwaway HKCU mutation' -Tag 'E2E', 'Tier2', 'F7' {
            $regRoot = New-KaanE2ERegistryRoot
            Set-ItemProperty -LiteralPath $regRoot -Name 'TamperVal' -Type DWord -Value 10 -Force

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2ETamper' -Value ([PSCustomObject]@{
                Content  = 'E2E Tamper'
                registry = @([PSCustomObject]@{ Path = $regRoot; Name = 'TamperVal'; Type = 'DWord'; Value = 77 })
            }) -Force

            $bk = Save-KaanTweakBackup -TweakKeys @('E2ETamper')
            Set-ItemProperty -LiteralPath $regRoot -Name 'TamperVal' -Type DWord -Value 77 -Force

            $tamperedPath = Join-Path $script:workRoot 'tampered.json'
            $envObj = [System.IO.File]::ReadAllText($bk.Path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            $envObj.Sha256 = ('0' * 64)
            [System.IO.File]::WriteAllText($tamperedPath, ($envObj | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))

            { Restore-KaanTweakBackup -BackupPath $tamperedPath } | Should -Throw
            [int](Get-ItemProperty -LiteralPath $regRoot -Name 'TamperVal').TamperVal | Should -Be 77

            $corruptPath = Join-Path $script:workRoot 'corrupt.json'
            [System.IO.File]::WriteAllText($corruptPath, '{ "corrupt": [ ', [System.Text.UTF8Encoding]::new($false))
            { Restore-KaanTweakBackup -BackupPath $corruptPath } | Should -Throw
            [int](Get-ItemProperty -LiteralPath $regRoot -Name 'TamperVal').TamperVal | Should -Be 77
        }

        It 'LIFO rollback executes multi-step overlapping target mutations in exact descending Index order' -Tag 'E2E', 'Tier2', 'F7' {
            $regRoot = New-KaanE2ERegistryRoot
            Set-ItemProperty -LiteralPath $regRoot -Name 'OverlapVal' -Type DWord -Value 999 -Force

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks | Add-Member -MemberType NoteProperty -Name 'E2ELifo' -Value ([PSCustomObject]@{
                Content  = 'E2E LIFO'
                registry = @([PSCustomObject]@{ Path = $regRoot; Name = 'OverlapVal'; Type = 'DWord'; Value = 500 })
            }) -Force

            $bk = Save-KaanTweakBackup -TweakKeys @('E2ELifo')
            $envelope = [System.IO.File]::ReadAllText($bk.Path, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
            $state = ([string]$envelope.StateJson) | ConvertFrom-Json
            $state.PSObject.Properties.Name | Should -Contain 'Steps' -Because 'LIFO rollback requires ordered Steps[] ledger'

            $targetPath = "$regRoot\OverlapVal"
            $lifoSteps = @(
                [ordered]@{ Index = 1; Type = 'Registry'; Target = $targetPath; Path = $regRoot; Name = 'OverlapVal'; OriginalValue = 10; OriginalKind = 'DWord'; Existed = $true },
                [ordered]@{ Index = 2; Type = 'Registry'; Target = $targetPath; Path = $regRoot; Name = 'OverlapVal'; OriginalValue = 20; OriginalKind = 'DWord'; Existed = $true }
            )
            $state | Add-Member -MemberType NoteProperty -Name 'Steps' -Value $lifoSteps -Force
            if ($state.PSObject.Properties['Registry']) {
                $state.Registry = @()
            }
            $newStateJson = $state | ConvertTo-Json -Depth 10 -Compress
            $sha = [System.Security.Cryptography.SHA256]::Create()
            try {
                $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($newStateJson))
                $newHash = [BitConverter]::ToString($hashBytes).Replace('-', '').ToLowerInvariant()
            } finally {
                $sha.Dispose()
            }
            $envelope.StateJson = $newStateJson
            $envelope.Sha256 = $newHash

            $lifoPath = Join-Path $script:workRoot 'lifo_overlap.json'
            [System.IO.File]::WriteAllText($lifoPath, ($envelope | ConvertTo-Json -Depth 10), [System.Text.UTF8Encoding]::new($false))

            $restoreRes = Restore-KaanTweakBackup -BackupPath $lifoPath
            $restoreRes.Success | Should -BeTrue
            [int](Get-ItemProperty -LiteralPath $regRoot -Name 'OverlapVal').OverlapVal | Should -Be 10 -Because 'Descending Index LIFO must apply Index=2 (20) first and Index=1 (10) last'
        }

        It 'Get-KaanTweakCurrentState and Get-KaanTweakDiffPreview handle missing parent HKCU keys, empty TweakKeys, and unknown IDs gracefully' -Tag 'E2E', 'Tier2', 'F7' {
            $null = Test-KaanE2ECommand -CommandName 'Get-KaanTweakCurrentState'
            $regRoot = New-KaanE2ERegistryRoot
            $missingParent = Join-Path $regRoot 'MissingParentKey'

            $missingEntry = [PSCustomObject]@{
                Content  = 'E2E Missing Parent'
                registry = @([PSCustomObject]@{ Path = $missingParent; Name = 'SomeDword'; Type = 'DWord'; Value = '1' })
            }
            $sysProfile = New-KaanE2ESystemProfile
            (Get-KaanTweakCurrentState -TweakEntry $missingEntry -TweakKey 'E2EMissingParent' -SystemProfile $sysProfile) | Should -Be 'NotApplied'

            $emptyPreview = Get-KaanTweakDiffPreview -TweakKeys @()
            $emptyPreview.Summary.Total | Should -Be 0

            $unknownPreview = Get-KaanTweakDiffPreview -TweakKeys @('', 'WPFNonExistent_E2E_000')
            $unknownPreview.Summary.Total | Should -Be 1
            $unknownPreview.Items[0].Status | Should -Be 'Unknown'
        }
    }
}
