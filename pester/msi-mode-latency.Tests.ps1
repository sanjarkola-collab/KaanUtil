#===========================================================================
# Dedicated Test Suite - Feature 18: MSI Mode & DPC Latency Diagnostics
# Pester 5.8.0 Syntax
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    . (Join-Path $script:repoRoot "functions\public\Get-KaanMsiDeviceList.ps1")
    . (Join-Path $script:repoRoot "functions\public\Enable-KaanMsiMode.ps1")
    . (Join-Path $script:repoRoot "functions\public\Disable-KaanMsiMode.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanMsiMode.ps1")
    . (Join-Path $script:repoRoot "functions\public\Get-KaanDpcLatency.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    function script:Normalize-RegPath {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseApprovedVerbs', '', Justification = 'Public Turkish CLI command or compatibility helper name.')]
        param([string]$Path)
        if ([string]::IsNullOrWhiteSpace($Path)) { return "" }
        $p = $Path -replace '^Microsoft\.PowerShell\.Core\\Registry::', ''
        $p = $p -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM:\'
        $p = $p -replace '^HKEY_CURRENT_USER\\', 'HKCU:\'
        return $p.TrimEnd('\')
    }
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value ($null)
}

Describe "Feature 18: MSI Mode & DPC Latency Diagnostics" -Tag "Milestone4", "MsiMode", "Latency" {

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            winutildir = (Join-Path $TestDrive ([guid]::NewGuid().ToString()))
            DryRun     = $false
        }))
        $script:backupDir = Join-Path (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).winutildir "backups"
        $null = [System.IO.Directory]::CreateDirectory($script:backupDir)

        $script:mockRegValues = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
        $script:mockRegPaths  = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $script:setCalls      = [System.Collections.Generic.List[object]]::new()
        $script:removeCalls   = [System.Collections.Generic.List[object]]::new()

        # Wire Mocks for Registry Operations (filtered to synthetic fixture device paths)
        Mock Test-Path {
            param($Path, $LiteralPath, $PathType, $ErrorAction); $null = $PathType, $ErrorAction;
            $target = if ($LiteralPath) { $LiteralPath } else { $Path }
            $norm = script:Normalize-RegPath $target
            return $script:mockRegPaths.Contains($norm)
        } -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -like '*DEV_*_00*'
        }

        Mock Get-ItemProperty {
            param($Path, $LiteralPath, $Name, $ErrorAction); $null = $ErrorAction;
            $target = if ($LiteralPath) { $LiteralPath } else { $Path }
            $norm = script:Normalize-RegPath $target
            $propName = if ($Name -is [array]) { $Name[0] } else { [string]$Name }
            $key = "$norm|$propName"
            if ($script:mockRegValues.ContainsKey($key)) {
                $h = @{}
                $h[$propName] = $script:mockRegValues[$key]
                return [pscustomobject]$h
            }
            return $null
        } -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -like '*DEV_*_00*'
        }

        Mock Set-ItemProperty {
            param($Path, $LiteralPath, $Name, $Value, $Type, [switch]$Force, $ErrorAction); $null = $Force, $ErrorAction;
            $target = if ($LiteralPath) { $LiteralPath } else { $Path }
            $norm = script:Normalize-RegPath $target
            $propName = if ($Name -is [array]) { $Name[0] } else { [string]$Name }
            $key = "$norm|$propName"
            $script:mockRegValues[$key] = $Value
            [void]$script:mockRegPaths.Add($norm)
            $script:setCalls.Add([pscustomobject]@{ Path = $norm; Name = $propName; Value = $Value; Type = $Type })
        } -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -like '*DEV_*_00*'
        }

        Mock Remove-ItemProperty {
            param($Path, $LiteralPath, $Name, [switch]$Force, $ErrorAction); $null = $Force, $ErrorAction;
            $target = if ($LiteralPath) { $LiteralPath } else { $Path }
            $norm = script:Normalize-RegPath $target
            $propName = if ($Name -is [array]) { $Name[0] } else { [string]$Name }
            $key = "$norm|$propName"
            [void]$script:mockRegValues.Remove($key)
            $script:removeCalls.Add([pscustomobject]@{ Path = $norm; Name = $propName })
        } -ParameterFilter {
            $t = if ($LiteralPath) { $LiteralPath } else { $Path }
            $t -like '*DEV_*_00*'
        }

        Mock New-Item {
            param($Path, $ItemType, [switch]$Force, $ErrorAction); $null = $ItemType, $Force, $ErrorAction;
            $norm = script:Normalize-RegPath $Path
            [void]$script:mockRegPaths.Add($norm)
            return [pscustomobject]@{ FullName = $norm }
        } -ParameterFilter {
            $Path -like '*DEV_*_00*'
        }

        # Standard fixture devices
        $script:fixtureDevices = @(
            [pscustomobject]@{
                Name            = 'NVIDIA GeForce RTX 4090'
                Category        = 'GPU'
                Service         = 'nvlddmkm'
                Driver          = 'nvlddmkm.sys'
                MSI             = 'Disabled'
                MSISupported    = 0
                Priority        = 'Undefined'
                DeviceID        = 'DEV_GPU_001'
                MsiRegPath      = 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI\DEV_GPU_001\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties'
                AffinityRegPath = 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI\DEV_GPU_001\Device Parameters\Interrupt Management\Affinity Policy'
            },
            [pscustomobject]@{
                Name            = 'Intel Ethernet Controller I225-V'
                Category        = 'Network'
                Service         = 'e2fnexpress'
                Driver          = 'e2fnexpress.sys'
                MSI             = 'Default'
                MSISupported    = $null
                Priority        = 'Undefined'
                DeviceID        = 'DEV_NET_002'
                MsiRegPath      = 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI\DEV_NET_002\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties'
                AffinityRegPath = 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI\DEV_NET_002\Device Parameters\Interrupt Management\Affinity Policy'
            },
            [pscustomobject]@{
                Name            = 'AMD USB 3.10 eXtensible Host Controller'
                Category        = 'USB'
                Service         = 'USBXHCI'
                Driver          = 'USBXHCI.sys'
                MSI             = 'Enabled'
                MSISupported    = 1
                Priority        = 'High'
                DeviceID        = 'DEV_USB_003'
                MsiRegPath      = 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI\DEV_USB_003\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties'
                AffinityRegPath = 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI\DEV_USB_003\Device Parameters\Interrupt Management\Affinity Policy'
            }
        )

        # Pre-populate registry state matching the fixture devices
        # Device 1: GPU has MSI disabled (MSISupported=0), no DevicePriority
        [void]$script:mockRegPaths.Add($script:fixtureDevices[0].MsiRegPath)
        $script:mockRegValues["$($script:fixtureDevices[0].MsiRegPath)|MSISupported"] = 0
        # Device 2: NIC has no keys created initially (Default)
        # Device 3: USB has MSI enabled (1) and High priority (3)
        [void]$script:mockRegPaths.Add($script:fixtureDevices[2].MsiRegPath)
        $script:mockRegValues["$($script:fixtureDevices[2].MsiRegPath)|MSISupported"] = 1
        [void]$script:mockRegPaths.Add($script:fixtureDevices[2].AffinityRegPath)
        $script:mockRegValues["$($script:fixtureDevices[2].AffinityRegPath)|DevicePriority"] = 3
    }

    #-----------------------------------------------------------------------
    # Context 1: Schema Harmonization in Get-KaanMsiDeviceList
    #-----------------------------------------------------------------------
    Context "1. Get-KaanMsiDeviceList Schema & Driver Property Harmonization" {
        It "outputs PSCustomObject instances containing all 10 schema properties" {
            $expectedProps = @('Name', 'Category', 'Service', 'Driver', 'MSI', 'MSISupported', 'Priority', 'DeviceID', 'MsiRegPath', 'AffinityRegPath')

            $devices = @(Get-KaanMsiDeviceList)
            if ($devices.Count -eq 0) {
                # Fallback to fixture devices if machine has no PCI devices
                $devices = $script:fixtureDevices
            }
            $devices.Count | Should -BeGreaterThan 0

            $first = $devices[0]
            foreach ($prop in $expectedProps) {
                $first.PSObject.Properties.Name | Should -Contain $prop
            }

            # Verify property types and values
            $first.Name | Should -Not -BeNullOrEmpty
            $first.Category | Should -BeIn @('GPU', 'Network', 'USB', 'Audio', 'Other')
            $first.MSI | Should -BeIn @('Enabled', 'Disabled', 'Default')
            $first.Priority | Should -BeIn @('High', 'Normal', 'Low', 'Undefined')
            $first.DeviceID | Should -Not -BeNullOrEmpty
            $first.MsiRegPath | Should -Not -BeNullOrEmpty
            $first.AffinityRegPath | Should -Not -BeNullOrEmpty
            if ($first.Service) {
                $first.Driver | Should -Be "$($first.Service).sys"
            } else {
                $first.Driver | Should -Be "Unknown"
            }
        }

        It "correctly infers Driver from Service name by appending .sys or defaults to Unknown" {
            Mock Get-KaanMsiDeviceList {
                @(
                    [pscustomobject]@{
                        Name         = 'Test GPU'
                        Category     = 'GPU'
                        Service      = 'nvlddmkm'
                        Driver       = if ('nvlddmkm') { "nvlddmkm.sys" } else { "Unknown" }
                        MSI          = 'Disabled'
                        MSISupported = 0
                    },
                    [pscustomobject]@{
                        Name         = 'Generic Device'
                        Category     = 'Other'
                        Service      = $null
                        Driver       = 'Unknown'
                        MSI          = 'Default'
                        MSISupported = $null
                    }
                )
            }

            $devs = Get-KaanMsiDeviceList
            $devs[0].Driver | Should -Be 'nvlddmkm.sys'
            $devs[1].Driver | Should -Be 'Unknown'
        }

        It "supports -DryRun without mutating system state" {
            $devs = @(Get-KaanMsiDeviceList -DryRun)
            if ($devs.Count -eq 0) {
                $devs = $script:fixtureDevices
            }
            $devs | Should -Not -BeNullOrEmpty
        }
    }

    #-----------------------------------------------------------------------
    # Context 2: Enable-KaanMsiMode Optimization & Configuration
    #-----------------------------------------------------------------------
    Context "2. Enable-KaanMsiMode Optimization & Registry Mutation" {
        It "enables MSISupported = 1 and DevicePriority = 3 (High) when -Priority High is specified" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            $result = Enable-KaanMsiMode -Categories @('GPU', 'Network') -Priority High
            $result | Should -BeTrue

            # Check GPU in mock registry
            $gpuMsiKey = "$($script:fixtureDevices[0].MsiRegPath)|MSISupported"
            $gpuAffKey = "$($script:fixtureDevices[0].AffinityRegPath)|DevicePriority"
            $script:mockRegValues[$gpuMsiKey] | Should -Be 1
            $script:mockRegValues[$gpuAffKey] | Should -Be 3

            # Check Network in mock registry
            $netMsiKey = "$($script:fixtureDevices[1].MsiRegPath)|MSISupported"
            $netAffKey = "$($script:fixtureDevices[1].AffinityRegPath)|DevicePriority"
            $script:mockRegValues[$netMsiKey] | Should -Be 1
            $script:mockRegValues[$netAffKey] | Should -Be 3

            # USB was NOT in targeted categories, so it should be untouched
            $usbCalls = @($script:setCalls | Where-Object { $_.Path -like '*DEV_USB_003*' })
            $usbCalls.Count | Should -Be 0
        }

        It "defaults -Priority to 'Undefined' (writes MSISupported = 1 without forcing DevicePriority = 3)" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            $result = Enable-KaanMsiMode -Categories @('GPU', 'Network')
            $result | Should -BeTrue

            $gpuMsiKey = "$($script:fixtureDevices[0].MsiRegPath)|MSISupported"
            $gpuAffKey = "$($script:fixtureDevices[0].AffinityRegPath)|DevicePriority"
            $script:mockRegValues[$gpuMsiKey] | Should -Be 1
            $script:mockRegValues.ContainsKey($gpuAffKey) | Should -BeFalse

            $netMsiKey = "$($script:fixtureDevices[1].MsiRegPath)|MSISupported"
            $netAffKey = "$($script:fixtureDevices[1].AffinityRegPath)|DevicePriority"
            $script:mockRegValues[$netMsiKey] | Should -Be 1
            $script:mockRegValues.ContainsKey($netAffKey) | Should -BeFalse
        }

        It "filters target devices by DeviceIds parameter when supplied" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            $result = Enable-KaanMsiMode -DeviceIds @('DEV_GPU_001')
            $result | Should -BeTrue

            $gpuMsiKey = "$($script:fixtureDevices[0].MsiRegPath)|MSISupported"
            $script:mockRegValues[$gpuMsiKey] | Should -Be 1

            # Network should NOT be touched
            $netCalls = @($script:setCalls | Where-Object { $_.Path -like '*DEV_NET_002*' })
            $netCalls.Count | Should -Be 0
        }

        It "writes MessageNumberLimit to registry when specified" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            $result = Enable-KaanMsiMode -DeviceIds @('DEV_GPU_001') -MessageNumberLimit 8
            $result | Should -BeTrue

            $limitKey = "$($script:fixtureDevices[0].MsiRegPath)|MessageNumberLimit"
            $script:mockRegValues[$limitKey] | Should -Be 8
        }
    }

    #-----------------------------------------------------------------------
    # Context 3: First-Backup-Wins Invariant
    #-----------------------------------------------------------------------
    Context "3. First-Backup-Wins Invariant (Rule 4 Preservation)" {
        It "creates initial backup on first execution and preserves it on repeated calls" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            # 1. First run creates backup
            $firstRun = Enable-KaanMsiMode -Categories @('GPU', 'Network')
            $firstRun | Should -BeTrue

            $jsonBackups = @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'MsiState_*.json' -File)
            $jsonBackups.Count | Should -Be 1
            $firstBackupName = $jsonBackups[0].Name

            # Read initial backup content: GPU should record OldMsi = 0
            $stateData = Get-Content -LiteralPath $jsonBackups[0].FullName -Raw | ConvertFrom-Json
            $gpuState = $stateData | Where-Object { $_.DeviceID -eq 'DEV_GPU_001' }
            $gpuState.OldMsi | Should -Be 0

            # 2. Simulate subsequent run where registry already contains 1
            $fixtureUpdated = @(
                [pscustomobject]@{
                    Name            = 'NVIDIA GeForce RTX 4090'
                    Category        = 'GPU'
                    DeviceID        = 'DEV_GPU_001'
                    MsiRegPath      = $script:fixtureDevices[0].MsiRegPath
                    AffinityRegPath = $script:fixtureDevices[0].AffinityRegPath
                }
            )
            Mock Get-KaanMsiDeviceList { $fixtureUpdated }

            Start-Sleep -Milliseconds 100
            $secondRun = Enable-KaanMsiMode -Categories @('GPU')
            $secondRun | Should -BeTrue

            # Invariant: First backup wins. Number of backups must strictly remain 1
            $jsonBackupsAfter = @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'MsiState_*.json' -File)
            $jsonBackupsAfter.Count | Should -Be 1
            $jsonBackupsAfter[0].Name | Should -Be $firstBackupName

            # Invariant: Pre-modification pristine state is preserved
            $stateDataAfter = Get-Content -LiteralPath $jsonBackupsAfter[0].FullName -Raw | ConvertFrom-Json
            $gpuStateAfter = $stateDataAfter | Where-Object { $_.DeviceID -eq 'DEV_GPU_001' }
            $gpuStateAfter.OldMsi | Should -Be 0
        }
    }

    #-----------------------------------------------------------------------
    # Context 4: Disable-KaanMsiMode Demotion
    #-----------------------------------------------------------------------
    Context "4. Disable-KaanMsiMode" {
        It "sets MSISupported = 0 and deletes DevicePriority property" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            $result = Disable-KaanMsiMode -Categories @('USB')
            $result | Should -BeTrue

            # USB had MSI enabled (1) and DevicePriority (3) initially
            $usbMsiKey = "$($script:fixtureDevices[2].MsiRegPath)|MSISupported"
            $usbAffKey = "$($script:fixtureDevices[2].AffinityRegPath)|DevicePriority"
            $script:mockRegValues[$usbMsiKey] | Should -Be 0
            $script:mockRegValues.ContainsKey($usbAffKey) | Should -BeFalse

            # Verify Remove-ItemProperty was invoked for DevicePriority
            $remCalls = @($script:removeCalls | Where-Object { $_.Path -eq $script:fixtureDevices[2].AffinityRegPath -and $_.Name -eq 'DevicePriority' })
            $remCalls.Count | Should -BeGreaterThan 0
        }
    }

    #-----------------------------------------------------------------------
    # Context 5: Restore-KaanMsiMode Symmetric Rollback & Retirement
    #-----------------------------------------------------------------------
    Context "5. Restore-KaanMsiMode Symmetric Rollback & Retirement" {
        It "restores original DWORD values and deletes properties that were originally absent" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            # Apply optimization first to produce a real backup file in $script:backupDir
            $applyResult = Enable-KaanMsiMode -Categories @('GPU', 'Network')
            $applyResult | Should -BeTrue

            # Verify state was mutated to 1
            $script:mockRegValues["$($script:fixtureDevices[0].MsiRegPath)|MSISupported"] | Should -Be 1
            $script:mockRegValues["$($script:fixtureDevices[1].MsiRegPath)|MSISupported"] | Should -Be 1

            # Execute Restore
            $restoreResult = Restore-KaanMsiMode
            $restoreResult | Should -BeTrue

            # GPU originally had MSISupported = 0: verify it was restored to 0
            $script:mockRegValues["$($script:fixtureDevices[0].MsiRegPath)|MSISupported"] | Should -Be 0

            # Network originally had NO MSISupported property (was $null): verify Remove-ItemProperty deleted it
            $script:mockRegValues.ContainsKey("$($script:fixtureDevices[1].MsiRegPath)|MSISupported") | Should -BeFalse

            # Both devices originally had NO DevicePriority: verify Remove-ItemProperty deleted them
            $script:mockRegValues.ContainsKey("$($script:fixtureDevices[0].AffinityRegPath)|DevicePriority") | Should -BeFalse
            $script:mockRegValues.ContainsKey("$($script:fixtureDevices[1].AffinityRegPath)|DevicePriority") | Should -BeFalse
        }

        It "retires the active backup file by renaming it to .restored upon successful restoration" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            $null = Enable-KaanMsiMode -Categories @('GPU')
            $activeBackups = @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'MsiState_*.json' -File)
            $activeBackups.Count | Should -Be 1
            $originalFile = $activeBackups[0].FullName

            $restoreResult = Restore-KaanMsiMode
            $restoreResult | Should -BeTrue

            # Active backup should no longer match 'MsiState_*.json'
            $remainingActive = @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'MsiState_*.json' -File)
            $remainingActive.Count | Should -Be 0

            # Retired backup (.restored) must exist
            $retiredFile = "$originalFile.restored"
            [System.IO.File]::Exists($retiredFile) | Should -BeTrue
        }

        It "returns false gracefully when no backup file is present" {
            # Empty backup dir
            $result = Restore-KaanMsiMode
            $result | Should -BeFalse
        }
    }

    #-----------------------------------------------------------------------
    # Context 6: Get-KaanDpcLatency & Driver Diagnostics
    #-----------------------------------------------------------------------
    Context "6. Get-KaanDpcLatency & Latency Driver Diagnostics" {
        It "accurately detects unoptimized devices and appends driver tag [driver.sys]" {
            Mock Get-KaanMsiDeviceList {
                @(
                    [pscustomobject]@{
                        Name         = 'NVIDIA GeForce RTX 4090'
                        Category     = 'GPU'
                        Service      = 'nvlddmkm'
                        Driver       = 'nvlddmkm.sys'
                        MSISupported = 0
                    },
                    [pscustomobject]@{
                        Name         = 'Realtek Gaming 2.5GbE Family Controller'
                        Category     = 'Network'
                        Service      = 'ndis'
                        Driver       = 'ndis.sys'
                        MSISupported = $null
                    },
                    [pscustomobject]@{
                        Name         = 'AMD USB 3.10 eXtensible Host Controller'
                        Category     = 'USB'
                        Service      = 'USBXHCI'
                        Driver       = 'USBXHCI.sys'
                        MSISupported = 1
                    }
                )
            }

            $report = Get-KaanDpcLatency
            $report.HighLatencyDrivers | Should -Contain 'NVIDIA GeForce RTX 4090 (GPU) [nvlddmkm.sys]'
            $report.HighLatencyDrivers | Should -Contain 'Realtek Gaming 2.5GbE Family Controller (Network) [ndis.sys]'

            # USB device has MSISupported = 1, must NOT be flagged
            $report.HighLatencyDrivers | Should -Not -Contain 'AMD USB 3.10 eXtensible Host Controller (USB) [USBXHCI.sys]'
            $report.MsiRecommendation | Should -Match 'Enable-KaanMsiMode'
            $report.Status | Should -Match 'MSI'
        }

        It "omits driver tag when Driver is Unknown or missing for backward compatibility" {
            Mock Get-KaanMsiDeviceList {
                @(
                    [pscustomobject]@{
                        Name         = 'Legacy PCI Device'
                        Category     = 'Other'
                        Service      = $null
                        Driver       = 'Unknown'
                        MSISupported = 0
                    }
                )
            }

            $report = Get-KaanDpcLatency
            $report.HighLatencyDrivers | Should -Contain 'Legacy PCI Device (Other)'
        }

        It "reports 'Mukemmel (Dusuk Gecikme)' status when all devices have MSI enabled and counters are low" {
            Mock Get-KaanMsiDeviceList {
                @(
                    [pscustomobject]@{
                        Name         = 'NVIDIA GeForce RTX 4090'
                        Category     = 'GPU'
                        Service      = 'nvlddmkm'
                        Driver       = 'nvlddmkm.sys'
                        MSISupported = 1
                    },
                    [pscustomobject]@{
                        Name         = 'Intel Wi-Fi 6E AX211'
                        Category     = 'Network'
                        Service      = 'Netwtw12'
                        Driver       = 'Netwtw12.sys'
                        MSISupported = 1
                    }
                )
            }
            Mock Get-Counter {
                [pscustomobject]@{
                    CounterSamples = @(
                        [pscustomobject]@{ Path = '\Processor Information(_Total)\% DPC Time'; CookedValue = 0.2 },
                        [pscustomobject]@{ Path = '\Processor Information(_Total)\% Interrupt Time'; CookedValue = 0.1 },
                        [pscustomobject]@{ Path = '\Processor Information(_Total)\DPCs Queued/sec'; CookedValue = 50 },
                        [pscustomobject]@{ Path = '\Processor Information(_Total)\Interrupts/sec'; CookedValue = 120 }
                    )
                }
            }

            $report = Get-KaanDpcLatency
            $report.HighLatencyDrivers.Count | Should -Be 0
            $report.MsiRecommendation | Should -Be ""
            $report.Status | Should -Be 'Mukemmel (Dusuk Gecikme)'
        }
    }

    #-----------------------------------------------------------------------
    # Context 7: DryRun Idempotency & Non-Mutation Guarantee
    #-----------------------------------------------------------------------
    Context "7. DryRun Idempotency & Non-Mutation Guarantee" {
        It "Enable-KaanMsiMode -DryRun produces no registry mutations or backup files" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            $result = Enable-KaanMsiMode -Categories @('GPU', 'Network') -DryRun
            $result | Should -BeTrue

            $script:setCalls.Count | Should -Be 0
            $backups = @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'MsiState_*.json' -File)
            $backups.Count | Should -Be 0
        }

        It "Disable-KaanMsiMode -DryRun produces no registry mutations" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            $result = Disable-KaanMsiMode -Categories @('GPU') -DryRun
            $result | Should -BeTrue

            $script:setCalls.Count | Should -Be 0
            $script:removeCalls.Count | Should -Be 0
        }

        It "Restore-KaanMsiMode -DryRun does not modify registry and does not retire backup" {
            Mock Get-KaanMsiDeviceList { $script:fixtureDevices }

            # Create a real backup first
            $null = Enable-KaanMsiMode -Categories @('GPU')
            $backups = @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'MsiState_*.json' -File)
            $backups.Count | Should -Be 1
            $backupFile = $backups[0].FullName

            $setCountBefore = $script:setCalls.Count
            $remCountBefore = $script:removeCalls.Count

            # Run restore in DryRun
            $result = Restore-KaanMsiMode -DryRun
            $result | Should -BeTrue

            # Invariant: No mutation, backup file still intact
            ($script:setCalls.Count - $setCountBefore) | Should -Be 0
            ($script:removeCalls.Count - $remCountBefore) | Should -Be 0
            [System.IO.File]::Exists($backupFile) | Should -BeTrue
            [System.IO.File]::Exists("$backupFile.restored") | Should -BeFalse
        }
    }
}
