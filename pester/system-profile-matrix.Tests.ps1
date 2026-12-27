#===========================================================================
# Tests - System Profile, Hardware/OS Matrix, SmartOptimizer & DriverManager
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Get-KaanSystemProfile.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanSmartOptimizer.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanTweakOsCompatibility.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Invoke-KaanCrysisTweak { param($TweakKey, [switch]$Undo, [switch]$DryRun); $null = $TweakKey, $Undo, $DryRun;  $true }
    function Get-KaanCachedCimInstance {
        param([string]$ClassName, [string]$Namespace = 'root\cimv2', [string]$Filter = '', [switch]$Refresh); $null = $Filter, $Refresh;
        return @(Get-CimInstance -ClassName $ClassName -Namespace $Namespace -ErrorAction SilentlyContinue)
    }
}

Describe "Get-KaanSystemProfile Hardware & OS Matrix" {
    BeforeEach {
        $script:KaanSystemProfileCache = $null
        if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) {
            Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        }
    }

    It "returns MockProfile directly when -MockProfile is specified" {
        $mock = [pscustomobject]@{
            OS  = [pscustomobject]@{ BuildNumber = 26100; EditionCategory = 'LTSC' }
            CPU = [pscustomobject]@{ Vendor = 'AMD'; IsAmdX3dDualCcd = $true }
        }
        $res = Get-KaanSystemProfile -MockProfile $mock
        $res.OS.EditionCategory | Should -Be 'LTSC'
        $res.CPU.IsAmdX3dDualCcd | Should -BeTrue
    }

    It "detects AMD Ryzen 9 7950X3D Dual-CCD + amd3dvcache + dynamic GPU ClassPath + QWord VRAM" {
        Mock Get-CimInstance {
            param($ClassName, $Namespace); $null = $Namespace;
            switch ($ClassName) {
                'Win32_ComputerSystem' { return @([pscustomobject]@{ Manufacturer = 'ASUS'; PartOfDomain = $false; TotalPhysicalMemory = 64GB }) }
                'Win32_Processor' { return @([pscustomobject]@{ Name = 'AMD Ryzen 9 7950X3D 16-Core Processor'; Manufacturer = 'AuthenticAMD'; NumberOfCores = 16; NumberOfLogicalProcessors = 32 }) }
                'Win32_VideoController' {
                    return @(
                        [pscustomobject]@{ Name = 'Microsoft Basic Display Adapter'; PNPDeviceID = 'ROOT\DISPLAY\0000'; AdapterRAM = 0 },
                        [pscustomobject]@{ Name = 'AMD Radeon(TM) Graphics'; PNPDeviceID = 'PCI\VEN_1002&DEV_164E&SUBSYS_0000'; AdapterRAM = 512MB },
                        [pscustomobject]@{ Name = 'NVIDIA GeForce RTX 4090'; PNPDeviceID = 'PCI\VEN_10DE&DEV_2684&SUBSYS_1234'; AdapterRAM = 4GB }
                    )
                }
                'Win32_SystemEnclosure' { return @([pscustomobject]@{ ChassisTypes = @(3) }) }
                'Win32_Battery' { return @() }
                'Win32_PhysicalMemory' { return @([pscustomobject]@{ Capacity = 32GB }, [pscustomobject]@{ Capacity = 32GB }) }
                'MSFT_PhysicalDisk' { return @([pscustomobject]@{ FriendlyName = 'Samsung 990 PRO'; BusType = 17; MediaType = 4; Size = 2000GB }) }
                default { return @() }
            }
        }
        Mock Get-Service {
            param($Name)
            if ($Name -like 'amd3dvcache*') { return @([pscustomobject]@{ Name = 'amd3dvcacheSvc'; Status = 'Running' }) }
            return @()
        }
        Mock Get-ItemProperty {
            param($LiteralPath, $Name); $null = $Name;
            if ($LiteralPath -eq 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion') {
                return [pscustomobject]@{ CurrentBuildNumber = '26100'; UBR = 2605; DisplayVersion = '24H2'; EditionID = 'Professional'; ProductName = 'Windows 11 Pro' }
            }
            if ($LiteralPath -eq 'HKLM:\SYSTEM\CurrentControlSet\Enum\PCI\VEN_10DE&DEV_2684&SUBSYS_1234') {
                return [pscustomobject]@{ Driver = '{4d36e968-e325-11ce-bfc1-08002be10318}\0002' }
            }
            if ($LiteralPath -eq 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0002') {
                return [pscustomobject]@{ 'HardwareInformation.qwMemorySize' = [int64]25769803776 }
            }
            return $null
        }
        Mock powercfg {
            @(
                'The following sleep states are available on this system:',
                '    Standby (S3)',
                'The following sleep states are not available on this system:',
                '    Standby (S0 Low Power Idle)'
            )
        }

        $p = Get-KaanSystemProfile -Refresh

        $p.OS.IsWin11 | Should -BeTrue
        $p.OS.Is24H2Plus | Should -BeTrue
        $p.OS.EditionCategory | Should -Be 'Pro'
        $p.CPU.Vendor | Should -Be 'AMD'
        $p.CPU.IsAmdX3d | Should -BeTrue
        $p.CPU.IsAmdX3dDualCcd | Should -BeTrue
        $p.CPU.HasAmd3dVCacheDriver | Should -BeTrue
        $p.GPUs.Count | Should -Be 2
        $p.GPUs[0].Vendor | Should -Be 'NVIDIA'
        $p.GPUs[0].IsPrimary | Should -BeTrue
        $p.GPUs[0].IsDiscrete | Should -BeTrue
        $p.GPUs[0].DisplayClassKeyPath | Should -Be 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}\0002'
        $p.GPUs[0].DedicatedVramBytes | Should -Be 25769803776
        $p.GPUs[1].DisplayClassKeyPath | Should -BeNullOrEmpty
        $p.Chassis.DeviceKind | Should -Be 'Desktop'
        $p.Chassis.OemVendor | Should -Be 'ASUS'
        $p.Chassis.SupportsS3Sleep | Should -BeTrue
        $p.Chassis.SupportsS0ModernStandby | Should -BeFalse
        $p.Memory.TotalGB | Should -Be 64
        $p.Storage.HasNVMe | Should -BeTrue
        $p.Storage.HasSSD | Should -BeTrue
    }

    It "detects Intel Non-HT Hybrid N100 Laptop with Turkish localized powercfg /a and Win10 Home" {
        Mock Get-CimInstance {
            param($ClassName)
            switch ($ClassName) {
                'Win32_ComputerSystem' { return @([pscustomobject]@{ Manufacturer = 'Monster'; PartOfDomain = $false; TotalPhysicalMemory = 16GB }) }
                'Win32_Processor' { return @([pscustomobject]@{ Name = 'Intel(R) Processor N100'; Manufacturer = 'GenuineIntel'; NumberOfCores = 4; NumberOfLogicalProcessors = 4 }) }
                'Win32_VideoController' { return @([pscustomobject]@{ Name = 'Intel(R) UHD Graphics'; PNPDeviceID = 'PCI\VEN_8086&DEV_46D1'; AdapterRAM = 1GB }) }
                'Win32_SystemEnclosure' { return @([pscustomobject]@{ ChassisTypes = @(10) }) }
                'Win32_Battery' { return @([pscustomobject]@{ Name = 'Internal Battery' }) }
                'Win32_PhysicalMemory' { return @([pscustomobject]@{ Capacity = 16GB }) }
                default { return @() }
            }
        }
        Mock Get-ItemProperty {
            param($LiteralPath)
            if ($LiteralPath -eq 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion') {
                return [pscustomobject]@{ CurrentBuildNumber = '19045'; UBR = 5000; DisplayVersion = '22H2'; EditionID = 'Core'; ProductName = 'Windows 10 Home' }
            }
            return $null
        }
        Mock powercfg {
            @(
                'Sisteminizde aşağıdaki uyku durumları kullanılabilir:',
                '    Bekleme (S0 Düşük Güç Boşta) Ağ Bağlantılı',
                'Sisteminizde aşağıdaki uyku durumları kullanılamıyor:',
                '    Bekleme (S3)'
            )
        }

        $p = Get-KaanSystemProfile -Refresh

        $p.OS.IsWin10 | Should -BeTrue
        $p.OS.IsWin11 | Should -BeFalse
        $p.OS.Is22H2Plus | Should -BeTrue
        $p.OS.EditionCategory | Should -Be 'Home'
        $p.CPU.Vendor | Should -Be 'Intel'
        $p.CPU.IsIntelHybrid | Should -BeTrue
        $p.CPU.IsNonHtHybrid | Should -BeTrue
        $p.Chassis.DeviceKind | Should -Be 'Laptop'
        $p.Chassis.HasBattery | Should -BeTrue
        $p.Chassis.OemVendor | Should -Be 'Monster'
        $p.Chassis.SupportsS0ModernStandby | Should -BeTrue
        $p.Chassis.SupportsS3Sleep | Should -BeFalse
    }

    It "detects Qualcomm Snapdragon + VEN_5143 GPU and EnterpriseS LTSC Edition" {
        Mock Get-CimInstance {
            param($ClassName)
            switch ($ClassName) {
                'Win32_ComputerSystem' { return @([pscustomobject]@{ Manufacturer = 'Lenovo'; PartOfDomain = $true; TotalPhysicalMemory = 32GB }) }
                'Win32_Processor' { return @([pscustomobject]@{ Name = 'Snapdragon(R) X Elite - X1E78100 - Qualcomm(R) Oryon(TM) CPU'; Manufacturer = 'Qualcomm Technologies Inc'; NumberOfCores = 12; NumberOfLogicalProcessors = 12 }) }
                'Win32_VideoController' { return @([pscustomobject]@{ Name = 'Qualcomm(R) Adreno(TM) X1-85 GPU'; PNPDeviceID = 'PCI\VEN_5143&DEV_0001'; AdapterRAM = 2GB }) }
                'Win32_SystemEnclosure' { return @([pscustomobject]@{ ChassisTypes = @(31) }) }
                'Win32_Battery' { return @([pscustomobject]@{ Name = 'Battery' }) }
                'Win32_PhysicalMemory' { return @([pscustomobject]@{ Capacity = 32GB }) }
                default { return @() }
            }
        }
        Mock Get-ItemProperty {
            param($LiteralPath)
            if ($LiteralPath -eq 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion') {
                return [pscustomobject]@{ CurrentBuildNumber = '26100'; UBR = 1742; DisplayVersion = '24H2'; EditionID = 'EnterpriseS'; ProductName = 'Windows 11 Enterprise LTSC' }
            }
            return $null
        }

        $p = Get-KaanSystemProfile -Refresh

        $p.OS.EditionCategory | Should -Be 'LTSC'
        $p.OS.PartOfDomain | Should -BeTrue
        $p.CPU.Vendor | Should -Be 'Qualcomm'
        $p.GPUs[0].Vendor | Should -Be 'Qualcomm'
        $p.GPUs[0].PciVendorId | Should -Be '5143'
        $p.Chassis.DeviceKind | Should -Be 'Laptop'
    }

    It "caches profile in sync dictionary when available and bypasses on -Refresh" {
        $script:sync = [Hashtable]::Synchronized(@{})
        Mock Get-CimInstance { @() }

        $first = Get-KaanSystemProfile
        $script:sync.KaanSystemProfileCache | Should -Not -BeNullOrEmpty

        $second = Get-KaanSystemProfile
        [object]::ReferenceEquals($first, $second) | Should -BeTrue

        $refreshed = Get-KaanSystemProfile -Refresh
        [object]::ReferenceEquals($first, $refreshed) | Should -BeFalse
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }
}

Describe "Invoke-KaanSmartOptimizer Hardware Matrix Integration" {
    BeforeEach {
        $script:KaanSystemProfileCache = $null
        $script:sync = [Hashtable]::Synchronized(@{ Offline = $true; DryRun = $true })
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "skips CpuParking and PowerThrottling for AMD X3D Dual-CCD and omits obsolete WPFTweaksDisableMpo/blind LsaProtection" {
        Mock Get-KaanSystemProfile {
            [pscustomobject]@{
                OS         = [pscustomobject]@{ BuildNumber = 26100; IsWin11 = $true; Is24H2Plus = $true; EditionCategory = 'Pro'; PartOfDomain = $false }
                CPU        = [pscustomobject]@{ Name = 'AMD Ryzen 9 7950X3D'; Vendor = 'AMD'; Cores = 16; LogicalProcessors = 32; IsIntelHybrid = $false; IsNonHtHybrid = $false; IsAmdX3d = $true; IsAmdX3dDualCcd = $true; HasAmd3dVCacheDriver = $true }
                GPUs       = @([pscustomobject]@{ Name = 'RTX 4090'; Vendor = 'NVIDIA'; IsPrimary = $true })
                Chassis    = [pscustomobject]@{ DeviceKind = 'Desktop'; OemVendor = 'ASUS' }
                Memory     = [pscustomobject]@{ TotalGB = 64 }
                Storage    = [pscustomobject]@{ HasNVMe = $true; HasSSD = $true; HasHDD = $false }
            }
        }
        Mock Get-CimInstance { @() }

        $res = Invoke-KaanSmartOptimizer -DryRun
        $res.IsAmdX3dDualCcd | Should -BeTrue
        $res.RecommendedTweaks | Should -Not -Contain 'WPFTweaksDisableMpo'
        $res.RecommendedTweaks | Should -Not -Contain 'WPFTweaksLsaProtection'
        $res.RecommendedTweaks | Should -Not -Contain 'WPFTweaksDisableCpuParking'
        $res.RecommendedTweaks | Should -Not -Contain 'WPFTweaksPowerThrottling'
        $res.RecommendedTweaks | Should -Contain 'WPFTweaksDeepAiDisable'
    }

    It "skips CpuParking and PowerThrottling on Intel Non-HT Hybrid N100" {
        Mock Get-KaanSystemProfile {
            [pscustomobject]@{
                OS         = [pscustomobject]@{ BuildNumber = 22631; IsWin11 = $true; Is24H2Plus = $false; EditionCategory = 'Home'; PartOfDomain = $false }
                CPU        = [pscustomobject]@{ Name = 'Intel(R) Processor N100'; Vendor = 'Intel'; Cores = 4; LogicalProcessors = 4; IsIntelHybrid = $true; IsNonHtHybrid = $true; IsAmdX3d = $false; IsAmdX3dDualCcd = $false; HasAmd3dVCacheDriver = $false }
                GPUs       = @([pscustomobject]@{ Name = 'Intel UHD'; Vendor = 'Intel'; IsPrimary = $true })
                Chassis    = [pscustomobject]@{ DeviceKind = 'Desktop'; OemVendor = 'MiniPC' }
                Memory     = [pscustomobject]@{ TotalGB = 16 }
                Storage    = [pscustomobject]@{ HasNVMe = $true; HasSSD = $true; HasHDD = $false }
            }
        }
        Mock Get-CimInstance { @() }

        $res = Invoke-KaanSmartOptimizer -DryRun
        $res.IsNonHtHybrid | Should -BeTrue
        $res.RecommendedTweaks | Should -Not -Contain 'WPFTweaksDisableCpuParking'
        $res.RecommendedTweaks | Should -Not -Contain 'WPFTweaksPowerThrottling'
    }
}

Describe "DriverManager OEM, Qualcomm & LocalAppData State Verification" {
    It "uses LocalAppData\KaanUtil\DriverManager for Logs/Reports/State and removes Get-WmiObject" {
        $dmPath = Join-Path $script:repoRoot 'tools\DriverManager.ps1'
        $dmModDir = Join-Path $script:repoRoot 'tools\drivermanager'
        $dmParts = @(Get-Content -LiteralPath $dmPath -Raw -Encoding UTF8)
        if (Test-Path -LiteralPath $dmModDir -PathType Container) {
            foreach ($mf in (Get-ChildItem -LiteralPath $dmModDir -Filter '*.ps1' -File | Sort-Object Name)) {
                $dmParts += Get-Content -LiteralPath $mf.FullName -Raw -Encoding UTF8
            }
        }
        $dmRaw = $dmParts -join "`n"

        $dmRaw | Should -Match "KaanUtil\\DriverManager"
        $dmRaw | Should -Not -Match '\bGet-WmiObject\b'
        $dmRaw | Should -Match "'5143',\s*'Qualcomm'"
        $dmRaw | Should -Match "GpuVendorUrls\['Qualcomm'\]"

        foreach ($oem in @('Monster', 'Casper', 'Samsung', 'Huawei', 'Razer', 'Framework', 'BIOSTAR', 'LG', 'Dynabook')) {
            $dmRaw | Should -Match ([regex]::Escape($oem))
        }
    }

    It "checks LocalAppData DriverManager state path first in scripts/driverguncelle.ps1" {
        $dgPath = Join-Path $script:repoRoot 'scripts\driverguncelle.ps1'
        $dgRaw = Get-Content -LiteralPath $dgPath -Raw -Encoding UTF8

        $dgRaw | Should -Match "KaanUtil\\DriverManager\\State\\DriverManager-state\.json"
        $dgRaw | Should -Match "KaanUtil\\DriverManager\\ProfileBackups"
    }
}
