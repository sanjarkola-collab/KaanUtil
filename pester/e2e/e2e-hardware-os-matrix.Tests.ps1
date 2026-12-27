#===========================================================================
# E2E Test Suite #4 - F5 (Universal OS, Edition & OEM Hardware Detection),
#                     F8 (PS 5.1/7+ Cross-Engine Compat & Turkish Locale),
#                     Tier 3 Hardware/OS Matrix
# Opaque-box Pester 5.8.0 verification for Windows PowerShell 5.1 & PowerShell 7+
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\..')).Path
    $script:utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $script:utf8Bom = New-Object System.Text.UTF8Encoding($true)
    $script:windowsPowerShell = (Get-Command -Name 'powershell.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    $pwshCmd = Get-Command -Name 'pwsh.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $script:pwshExe = if ($pwshCmd) { $pwshCmd.Source } else { $null }

    function script:Resolve-KaanFunctionFile-E2E {
        param(
            [Parameter(Mandatory = $true)]
            [string]$Name
        )

        foreach ($sub in @('private', 'public')) {
            $candidate = Join-Path $script:repoRoot ("functions\{0}\{1}.ps1" -f $sub, $Name)
            if (Test-Path -LiteralPath $candidate -PathType Leaf) {
                return $candidate
            }
        }
        return $null
    }

    function script:Invoke-KaanProcess-E2E {
        param(
            [Parameter(Mandatory = $true)]
            [string]$FileName,
            [Parameter(Mandatory = $true)]
            [string]$Arguments,
            [string]$WorkingDirectory = $script:repoRoot,
            [hashtable]$Environment = @{},
            [int]$TimeoutMs = 60000
        )

        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FileName
        $psi.Arguments = $Arguments
        $psi.WorkingDirectory = $WorkingDirectory
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.RedirectStandardInput = $true
        $psi.CreateNoWindow = $true
        foreach ($entry in $Environment.GetEnumerator()) {
            if ($null -eq $entry.Value) {
                if ($psi.EnvironmentVariables.ContainsKey([string]$entry.Key)) {
                    $psi.EnvironmentVariables.Remove([string]$entry.Key)
                }
            } else {
                $psi.EnvironmentVariables[[string]$entry.Key] = [string]$entry.Value
            }
        }

        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $proc = [System.Diagnostics.Process]::Start($psi)
        try {
            $proc.StandardInput.Close()
            $outTask = $proc.StandardOutput.ReadToEndAsync()
            $errText = $proc.StandardError.ReadToEnd()
            if (-not $proc.WaitForExit($TimeoutMs)) {
                try { $proc.Kill() } catch { Write-Verbose 'Process kill skipped' }
                throw "Process timed out after ${TimeoutMs}ms: $FileName $Arguments"
            }
            $sw.Stop()
            $outText = $outTask.GetAwaiter().GetResult()
            return [pscustomobject]@{
                ExitCode  = $proc.ExitCode
                StdOut    = $outText
                StdErr    = $errText
                Combined  = ($outText + "`r`n" + $errText)
                ElapsedMs = $sw.ElapsedMilliseconds
            }
        } finally {
            $proc.Dispose()
        }
    }

    function script:Clear-KaanSystemCache-E2E {
        $script:KaanCimCache = $null
        $script:KaanSystemProfile = $null
        $script:KaanSystemProfileCache = $null
        if ($null -ne (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) -and ((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) -is [System.Collections.IDictionary])) {
            foreach ($cacheKey in @('KaanCimCache', 'KaanSystemProfile', 'KaanSystemProfileCache', 'SystemProfile')) {
                if ((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Contains($cacheKey)) {
                    (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Remove($cacheKey)
                }
            }
        }
    }

    function script:New-KaanHardwareFixture-E2E {
        param(
            [int]$BuildNumber = 26100,
            [int]$UBR = 2033,
            [string]$DisplayVersion = '24H2',
            [string]$EditionId = 'Professional',
            [string]$ProductName = 'Windows 11 Pro',
            [string]$Caption = 'Microsoft Windows 11 Pro',
            [string]$Architecture = 'AMD64',
            [bool]$PartOfDomain = $false,
            [string]$OemManufacturer = 'ASUS',
            [string]$Model = 'ROG',
            [string]$CpuName = 'AMD Ryzen 7 7800X3D 8-Core Processor',
            [string]$CpuManufacturer = 'AuthenticAMD',
            [int]$Cores = 8,
            [int]$LogicalProcessors = 16,
            [bool]$HasAmd3dVCacheDriver = $false,
            [object[]]$Gpus = @(),
            [int[]]$ChassisTypes = @(3),
            [bool]$HasBattery = $false,
            [string]$PowerCfgAvailableText = "The following sleep states are available on this system:`r`n    Standby (S3)`r`n    Hibernate",
            [uint64]$TotalMemoryBytes = 17179869184,
            [object[]]$Disks = @(
                @{ FriendlyName = 'Samsung SSD 990 PRO'; BusType = 'NVMe'; MediaType = 'SSD'; Size = 1000204886016 }
            ),
            [bool]$ThrowOnCim = $false,
            [bool]$EmptyCim = $false
        )

        return @{
            BuildNumber             = $BuildNumber
            UBR                     = $UBR
            DisplayVersion          = $DisplayVersion
            EditionId               = $EditionId
            ProductName             = $ProductName
            Caption                 = $Caption
            Architecture            = $Architecture
            PartOfDomain            = $PartOfDomain
            OemManufacturer         = $OemManufacturer
            Model                   = $Model
            CpuName                 = $CpuName
            CpuManufacturer         = $CpuManufacturer
            Cores                   = $Cores
            LogicalProcessors       = $LogicalProcessors
            HasAmd3dVCacheDriver    = $HasAmd3dVCacheDriver
            Gpus                    = $Gpus
            ChassisTypes            = $ChassisTypes
            HasBattery              = $HasBattery
            PowerCfgAvailableText   = $PowerCfgAvailableText
            TotalMemoryBytes        = $TotalMemoryBytes
            Disks                   = $Disks
            ThrowOnCim              = $ThrowOnCim
            EmptyCim                = $EmptyCim
        }
    }

    function script:Set-KaanHardwareMock-E2E {
        param(
            [Parameter(Mandatory = $true)]
            [hashtable]$Fixture
        )

        $script:activeHardwareFixture = $Fixture
        $env:PROCESSOR_ARCHITECTURE = $Fixture.Architecture
        $env:PROCESSOR_ARCHITEW6432 = ''

        Mock Get-CimInstance {
            param($ClassName, $Namespace, $Filter)
            $null = $Namespace
            $null = $Filter
            $fx = $script:activeHardwareFixture
            if ($fx.ThrowOnCim) {
                throw 'Simulated CIM provider failure'
            }
            if ($fx.EmptyCim) {
                return @()
            }

            switch ($ClassName) {
                'Win32_OperatingSystem' {
                    return @([pscustomobject]@{
                        Caption        = $fx.Caption
                        BuildNumber    = [string]$fx.BuildNumber
                        OSArchitecture = $fx.Architecture
                        Version        = ('10.0.{0}' -f $fx.BuildNumber)
                    })
                }
                'Win32_ComputerSystem' {
                    return @([pscustomobject]@{
                        Manufacturer        = $fx.OemManufacturer
                        Model               = $fx.Model
                        PartOfDomain        = $fx.PartOfDomain
                        TotalPhysicalMemory = $fx.TotalMemoryBytes
                    })
                }
                'Win32_BaseBoard' {
                    return @([pscustomobject]@{
                        Manufacturer = $fx.OemManufacturer
                        Product      = $fx.Model
                    })
                }
                'Win32_Processor' {
                    return @([pscustomobject]@{
                        Name                      = $fx.CpuName
                        Manufacturer              = $fx.CpuManufacturer
                        NumberOfCores             = $fx.Cores
                        NumberOfLogicalProcessors = $fx.LogicalProcessors
                        Architecture              = if ($fx.Architecture -eq 'ARM64') { 12 } else { 9 }
                    })
                }
                'Win32_VideoController' {
                    return @(
                        foreach ($g in @($fx.Gpus)) {
                            [pscustomobject]@{
                                Name               = $g.Name
                                PNPDeviceID        = $g.PnpDeviceId
                                AdapterRAM         = if ($null -ne $g.AdapterRAM) { $g.AdapterRAM } else { 4293918720 }
                                AdapterDACType     = $g.AdapterDACType
                                VideoProcessor     = $g.Name
                            }
                        }
                    )
                }
                'Win32_SystemEnclosure' {
                    return @([pscustomobject]@{
                        ChassisTypes = $fx.ChassisTypes
                        Manufacturer = $fx.OemManufacturer
                    })
                }
                'Win32_Battery' {
                    if ($fx.HasBattery) {
                        return @([pscustomobject]@{ Name = 'Primary Battery'; BatteryStatus = 2 })
                    }
                    return @()
                }
                'Win32_PhysicalMemory' {
                    if ($fx.TotalMemoryBytes -gt 0) {
                        return @([pscustomobject]@{ Capacity = $fx.TotalMemoryBytes })
                    }
                    return @()
                }
                'Win32_SystemDriver' {
                    if ($fx.HasAmd3dVCacheDriver) {
                        return @([pscustomobject]@{ Name = 'amd3dvcache'; State = 'Running'; Status = 'OK' })
                    }
                    return @()
                }
                'MSFT_PhysicalDisk' {
                    return @(
                        foreach ($d in @($fx.Disks)) {
                            [pscustomobject]@{
                                FriendlyName = $d.FriendlyName
                                BusType      = $d.BusType
                                MediaType    = $d.MediaType
                                Size         = $d.Size
                            }
                        }
                    )
                }
                default {
                    return @()
                }
            }
        }

        Mock Test-Path -ParameterFilter {
            $t = if ($LiteralPath) { [string]$LiteralPath } else { [string]$Path }
            ($t -like '*Windows NT\CurrentVersion*') -or
            ($t -like '*CurrentControlSet\Enum\*') -or
            ($t -like '*4d36e968-e325-11ce-bfc1-08002be10318*') -or
            ($t -like '*CurrentControlSet\Services*') -or
            ($t -like '*CentralProcessor\0*')
        } {
            param($Path, $LiteralPath)
            $t = if ($LiteralPath) { [string]$LiteralPath } else { [string]$Path }
            $fx = $script:activeHardwareFixture
            if ($fx.EmptyCim -or $fx.ThrowOnCim) {
                if ($t -like '*CurrentControlSet\Enum\*') { return $false }
                if ($t -like '*4d36e968-e325-11ce-bfc1-08002be10318*') { return $false }
                if ($t -like '*CurrentControlSet\Services*') { return $false }
                if ($t -like '*CentralProcessor\0*') { return $false }
            }
            if ($t -like '*Windows NT\CurrentVersion*') { return $true }
            if ($t -like '*CentralProcessor\0*') { return $true }
            if ($t -like '*Services\amd3dvcache*') { return [bool]$fx.HasAmd3dVCacheDriver }
            if ($t -like '*CurrentControlSet\Services*') { return [bool]$fx.HasAmd3dVCacheDriver }
            foreach ($g in @($fx.Gpus)) {
                if ($g.PnpDeviceId -and $g.DriverSubKey) {
                    $normPnp = ($g.PnpDeviceId -replace '\\\\', '\')
                    if ($t.IndexOf($normPnp, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                        return $true
                    }
                    if ($t.IndexOf($g.DriverSubKey, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                        return $true
                    }
                }
            }
            return $false
        }

        Mock Get-ItemProperty -ParameterFilter {
            $t = if ($LiteralPath) { [string]$LiteralPath } else { [string]$Path }
            ($t -like '*Windows NT\CurrentVersion*') -or
            ($t -like '*CurrentControlSet\Enum\*') -or
            ($t -like '*4d36e968-e325-11ce-bfc1-08002be10318*') -or
            ($t -like '*Services\amd3dvcache*') -or
            ($t -like '*CentralProcessor\0*')
        } {
            param($Path, $LiteralPath, $Name)
            $null = $Name
            $t = if ($LiteralPath) { [string]$LiteralPath } else { [string]$Path }
            $fx = $script:activeHardwareFixture
            if ($t -like '*CentralProcessor\0*') {
                if ($fx.EmptyCim -or $fx.ThrowOnCim) { return $null }
                return [pscustomobject]@{
                    ProcessorNameString = $fx.CpuName
                    VendorIdentifier    = $fx.CpuManufacturer
                }
            }
            if ($t -like '*Windows NT\CurrentVersion*') {
                if ($fx.EmptyCim -or $fx.ThrowOnCim) { return $null }
                return [pscustomobject]@{
                    CurrentBuildNumber = [string]$fx.BuildNumber
                    UBR                = $fx.UBR
                    DisplayVersion     = $fx.DisplayVersion
                    EditionID          = $fx.EditionId
                    ProductName        = $fx.ProductName
                }
            }
            if ($t -like '*CurrentControlSet\Enum\*') {
                foreach ($g in @($fx.Gpus)) {
                    if ($g.PnpDeviceId -and $g.DriverSubKey) {
                        $normPnp = ($g.PnpDeviceId -replace '\\\\', '\')
                        if ($t.IndexOf($normPnp, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                            return [pscustomobject]@{
                                Driver = ('{4d36e968-e325-11ce-bfc1-08002be10318}\' + $g.DriverSubKey)
                            }
                        }
                    }
                }
                return $null
            }
            if ($t -like '*4d36e968-e325-11ce-bfc1-08002be10318*') {
                foreach ($g in @($fx.Gpus)) {
                    if ($g.DriverSubKey -and ($t.IndexOf($g.DriverSubKey, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)) {
                        $obj = [pscustomobject]@{
                            DriverDesc = $g.Name
                        }
                        if ($null -ne $g.QwMemorySize) {
                            $obj | Add-Member -NotePropertyName 'HardwareInformation.qwMemorySize' -NotePropertyValue ([uint64]$g.QwMemorySize)
                        }
                        return $obj
                    }
                }
                return $null
            }
            if ($t -like '*Services\amd3dvcache*') {
                if ($fx.HasAmd3dVCacheDriver) {
                    return [pscustomobject]@{ Start = 3; DisplayName = 'AMD 3D V-Cache Performance Optimizer' }
                }
                return $null
            }
            return $null
        }

        Mock Get-Service -ParameterFilter { $Name -like '*amd3dvcache*' } {
            $fx = $script:activeHardwareFixture
            if ($fx.HasAmd3dVCacheDriver) {
                return @([pscustomobject]@{ Name = 'amd3dvcache'; Status = 'Running'; StartType = 'Manual' })
            }
            return @()
        }

        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments)
            $null = $Arguments
            if ($FilePath -like '*powercfg*') {
                return [pscustomobject]@{
                    Success  = $true
                    ExitCode = 0
                    Output   = $script:activeHardwareFixture.PowerCfgAvailableText
                }
            }
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' }
        }

        Mock powercfg {
            return ($script:activeHardwareFixture.PowerCfgAvailableText -split "`r?`n")
        }

        Mock Get-ChildItem -ParameterFilter {
            $t = if ($LiteralPath) { [string]$LiteralPath } else { [string]$Path }
            $t -like '*CurrentControlSet\Services*'
        } {
            if ($script:activeHardwareFixture.HasAmd3dVCacheDriver) {
                return @([pscustomobject]@{ PSChildName = 'amd3dvcache' })
            }
            return @()
        }
    }

    function script:New-KaanMockProfileObject-E2E {
        param(
            [bool]$IsWin10 = $false,
            [bool]$IsWin11 = $true,
            [int]$BuildNumber = 26100,
            [int]$UBR = 2033,
            [string]$DisplayVersion = '24H2',
            [string]$EditionId = 'Professional',
            [string]$EditionCategory = 'Pro',
            [string]$Architecture = 'AMD64',
            [bool]$PartOfDomain = $false,
            [string]$CpuVendor = 'AMD',
            [string]$CpuName = 'AMD Ryzen 7 7800X3D',
            [int]$Cores = 8,
            [int]$LogicalProcessors = 16,
            [bool]$IsIntelHybrid = $false,
            [bool]$IsNonHtHybrid = $false,
            [bool]$IsAmdX3d = $false,
            [bool]$IsAmdX3dDualCcd = $false,
            [bool]$HasAmd3dVCacheDriver = $false,
            [object[]]$GPUs = @(),
            [string]$DeviceKind = 'Desktop',
            [int[]]$ChassisTypes = @(3),
            [bool]$HasBattery = $false,
            [bool]$SupportsS0ModernStandby = $false,
            [bool]$SupportsS3Sleep = $true,
            [string]$OemVendor = 'ASUS',
            [double]$TotalGB = 32.0,
            [bool]$HasNVMe = $true,
            [bool]$HasSSD = $true,
            [bool]$HasHDD = $false,
            [object[]]$Disks = @()
        )

        return [pscustomobject]@{
            OS = [pscustomobject]@{
                IsWin10         = $IsWin10
                IsWin11         = $IsWin11
                BuildNumber     = $BuildNumber
                UBR             = $UBR
                DisplayVersion  = $DisplayVersion
                EditionId       = $EditionId
                EditionCategory = $EditionCategory
                Architecture    = $Architecture
                PartOfDomain    = $PartOfDomain
                Is22H2Plus      = ($BuildNumber -ge 22621 -or ($IsWin10 -and $BuildNumber -ge 19045))
                Is24H2Plus      = ($BuildNumber -ge 26100)
            }
            CPU = [pscustomobject]@{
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
            GPUs = @($GPUs)
            Chassis = [pscustomobject]@{
                DeviceKind              = $DeviceKind
                ChassisTypes            = $ChassisTypes
                HasBattery              = $HasBattery
                SupportsS0ModernStandby = $SupportsS0ModernStandby
                SupportsS3Sleep         = $SupportsS3Sleep
                OemVendor               = $OemVendor
            }
            Memory = [pscustomobject]@{
                TotalGB = $TotalGB
            }
            Storage = [pscustomobject]@{
                HasNVMe = $HasNVMe
                HasSSD  = $HasSSD
                HasHDD  = $HasHDD
                Disks   = @($Disks)
            }
            PowerShell = [pscustomobject]@{
                Edition = $PSVersionTable.PSEdition
                Version = $PSVersionTable.PSVersion.ToString()
                IsAdmin = $false
            }
        }
    }

    # Dot-source core helpers safely if present
    foreach ($helperName in @(
        'Write-KaanUiLog',
        'Write-WinUtilLog',
        'New-KaanResult',
        'Test-KaanDryRunBlocked',
        'Get-KaanCachedCimInstance',
        'Invoke-KaanNativeTool',
        'Get-KaanOriginalBackupFile',
        'Set-KaanRegistry',
        'Resolve-KaanTweakId',
        'Get-KaanLegacyKeyMap',
        'Test-WinUtilWindowsPowerShellHost',
        'Invoke-WinUtilWindowsPowerShell',
        'Unblock-KaanZoneIdentifier',
        'Get-KaanSystemProfile',
        'Test-KaanTweakOsCompatibility',
        'Get-WinUtilInstalledAPPX',
        'Install-WinUtilAPPX',
        'Remove-WinUtilAPPX',
        'Remove-WinUtilProvisionedAPPX',
        'Install-WinUtilWinget',
        'Test-WinUtilPackageManager',
        'Set-WinUtilDNS',
        'Install-KaanGoodbyeDpi',
        'Disable-KaanCpuParking',
        'Get-KaanMsiDeviceList',
        'Enable-KaanMsiMode',
        'Invoke-KaanRestorePoint',
        'Invoke-WinUtilISO',
        'Invoke-WPFFixesWinget'
    )) {
        $resolved = Resolve-KaanFunctionFile-E2E -Name $helperName
        if ($resolved) {
            . $resolved
        }
    }

    function script:Remove-WinPSCompatProxyModules-E2E {
        $proxyMods = @(Get-Module | Where-Object {
            ($_.Name -like 'remoteIpMoProxy_*') -or
            ($null -ne $_.Path -and $_.Path -like '*remoteIpMoProxy_*')
        })
        foreach ($pm in $proxyMods) {
            Remove-Module -ModuleInfo $pm -Force -ErrorAction SilentlyContinue
        }
    }

    # Shadow CDXML / WinPS-only cmdlets in test scope so Pester 5.8.0 Mock works cleanly on PS 5.1 & PS 7+
    # without triggering WinPSCompat proxy module creation in $TestDrive during PS 7+ runs.
    if ($PSVersionTable.PSEdition -eq 'Core') {
        function Enable-ComputerRestore { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Drive) $null = $Drive }
        function Checkpoint-Computer { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Description, $RestorePointType) $null = $Description; $null = $RestorePointType }
    }
    function Get-PhysicalDisk { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() return @() }
    function Get-NetAdapter { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() return @() }
    function Get-NetAdapterBinding { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name, $ComponentID) $null = $Name; $null = $ComponentID; return @() }
    function Get-NetIPInterface { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($InterfaceIndex, $AddressFamily) $null = $InterfaceIndex; $null = $AddressFamily; return @() }
    function Set-DnsClientServerAddress { [CmdletBinding(SupportsShouldProcess = $true)] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($InterfaceIndex, $ServerAddresses, [switch]$ResetServerAddresses) $null = $InterfaceIndex, $ServerAddresses, $ResetServerAddresses, $PSCmdlet.ShouldProcess("$InterfaceIndex", 'Set-DnsClientServerAddress') }
    function Add-DnsClientDohServerAddress { param($ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade) $null = $ServerAddress; $null = $DohTemplate; $null = $AllowFallbackToUdp; $null = $AutoUpgrade }
    function Set-DnsClientDohServerAddress { [CmdletBinding(SupportsShouldProcess = $true)] param($ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade) $null = $ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade, $PSCmdlet.ShouldProcess("$ServerAddress", 'Set-DnsClientDohServerAddress') }
    function Get-DnsClientDohServerAddress { param($ServerAddress) $null = $ServerAddress; return $null }
    function Remove-DnsClientDohServerAddress {
        [CmdletBinding(SupportsShouldProcess = $true)]
        param($ServerAddress)
        $null = $ServerAddress, $PSCmdlet.ShouldProcess("$ServerAddress", 'Remove-DnsClientDohServerAddress')
    }
    function Clear-DnsClientCache { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }
    function powercfg { param([Parameter(ValueFromRemainingArguments = $true)]$Arguments) $null = $Arguments; return @() }
}

Describe 'E2E - Hardware, OS Matrix and Cross-Engine Compatibility' -Tag 'E2E' {

BeforeEach {
    $script:savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
    $script:savedUiCulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
    $script:savedLocalAppData = $env:LOCALAPPDATA
    $script:savedTemp = $env:TEMP
    $script:savedTmp = $env:TMP
    $script:savedArch = $env:PROCESSOR_ARCHITECTURE
    $script:savedArchW6432 = $env:PROCESSOR_ARCHITEW6432

    $script:testRunRoot = Join-Path $TestDrive ('e2e_hw_' + [guid]::NewGuid().ToString('N'))
    $script:testLocalAppData = Join-Path $script:testRunRoot 'LocalAppData'
    $script:testTemp = Join-Path $script:testRunRoot 'Temp'
    New-Item -ItemType Directory -Path $script:testRunRoot, $script:testLocalAppData, $script:testTemp -Force | Out-Null

    $env:LOCALAPPDATA = $script:testLocalAppData

    Set-Variable -Name 'sync' -Scope Global -Value ([System.Collections.Hashtable]::Synchronized(@{
        KaanRoot   = $script:repoRoot
        winutildir = (Join-Path $script:testLocalAppData 'winutil')
        DryRun     = $false
        Offline    = $false
        configs    = @{}
    }))
    Clear-KaanSystemCache-E2E

    if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
        Mock Write-KaanUiLog { }
    }
    if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
        Mock Write-WinUtilLog { }
    }
}

AfterEach {
    Remove-WinPSCompatProxyModules-E2E
    Clear-KaanSystemCache-E2E
    [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
    [System.Threading.Thread]::CurrentThread.CurrentUICulture = $script:savedUiCulture
    $env:LOCALAPPDATA = $script:savedLocalAppData
    $env:TEMP = $script:savedTemp
    $env:TMP = $script:savedTmp
    $env:PROCESSOR_ARCHITECTURE = $script:savedArch
    $env:PROCESSOR_ARCHITEW6432 = $script:savedArchW6432
    Set-Variable -Name 'sync' -Scope Global -Value ($script:savedSync)
}

#===========================================================================
# F5 Tier 1 (>= 6): Universal OS, Edition & OEM Hardware Detection
#===========================================================================
Describe 'F5 Tier 1 - Universal OS, Edition and OEM Hardware Detection' -Tag 'E2E', 'Tier1', 'F5' {

    It 'returns complete Get-KaanSystemProfile schema, caches by default, refreshes with -Refresh, and honors -MockProfile' -Tag 'E2E', 'Tier1', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty -Because 'F5 requires Get-KaanSystemProfile'

        $script:cimProbeCount = 0
        $gpu = @{
            Name         = 'NVIDIA GeForce RTX 4080'
            PnpDeviceId  = 'PCI\VEN_10DE&DEV_2704&SUBSYS_12341043&REV_A1\4&1234&0&0008'
            DriverSubKey = '0001'
            QwMemorySize = [uint64]17179869184
        }
        $fx = New-KaanHardwareFixture-E2E -Gpus @($gpu)
        Set-KaanHardwareMock-E2E -Fixture $fx
        Mock Get-CimInstance {
            param($ClassName, $Namespace, $Filter)
            $null = $Namespace
            $null = $Filter
            $script:cimProbeCount++
            if ($ClassName -eq 'Win32_OperatingSystem') {
                return @([pscustomobject]@{ Caption = 'Microsoft Windows 11 Pro'; BuildNumber = '26100'; OSArchitecture = 'AMD64'; Version = '10.0.26100' })
            }
            if ($ClassName -eq 'Win32_ComputerSystem') {
                return @([pscustomobject]@{ Manufacturer = 'ASUS'; Model = 'ROG'; PartOfDomain = $false; TotalPhysicalMemory = [uint64]34359738368 })
            }
            if ($ClassName -eq 'Win32_Processor') {
                return @([pscustomobject]@{ Name = 'AMD Ryzen 7 7800X3D'; Manufacturer = 'AuthenticAMD'; NumberOfCores = 8; NumberOfLogicalProcessors = 16 })
            }
            return @()
        }

        $first = Get-KaanSystemProfile
        $first | Should -Not -BeNullOrEmpty
        foreach ($topKey in @('OS', 'CPU', 'GPUs', 'Chassis', 'Memory', 'Storage', 'PowerShell')) {
            $first.PSObject.Properties.Name | Should -Contain $topKey
        }
        foreach ($osProp in @('IsWin10', 'IsWin11', 'BuildNumber', 'UBR', 'DisplayVersion', 'EditionId', 'EditionCategory', 'Architecture', 'PartOfDomain', 'Is22H2Plus', 'Is24H2Plus')) {
            $first.OS.PSObject.Properties.Name | Should -Contain $osProp
        }
        foreach ($cpuProp in @('Vendor', 'Name', 'Cores', 'LogicalProcessors', 'IsIntelHybrid', 'IsNonHtHybrid', 'IsAmdX3d', 'IsAmdX3dDualCcd', 'HasAmd3dVCacheDriver')) {
            $first.CPU.PSObject.Properties.Name | Should -Contain $cpuProp
        }
        foreach ($chProp in @('DeviceKind', 'ChassisTypes', 'HasBattery', 'SupportsS0ModernStandby', 'SupportsS3Sleep', 'OemVendor')) {
            $first.Chassis.PSObject.Properties.Name | Should -Contain $chProp
        }
        $first.Memory.PSObject.Properties.Name | Should -Contain 'TotalGB'
        foreach ($stProp in @('HasNVMe', 'HasSSD', 'HasHDD', 'Disks')) {
            $first.Storage.PSObject.Properties.Name | Should -Contain $stProp
        }
        foreach ($psProp in @('Edition', 'Version', 'IsAdmin')) {
            $first.PowerShell.PSObject.Properties.Name | Should -Contain $psProp
        }

        $probesAfterFirst = $script:cimProbeCount
        $probesAfterFirst | Should -BeGreaterThan 0

        $second = Get-KaanSystemProfile
        $script:cimProbeCount | Should -Be $probesAfterFirst -Because 'Repeated Get-KaanSystemProfile without -Refresh must use cache'
        $second.OS.BuildNumber | Should -Be $first.OS.BuildNumber

        $null = Get-KaanSystemProfile -Refresh
        $script:cimProbeCount | Should -BeGreaterThan $probesAfterFirst -Because '-Refresh must re-query CIM'

        $override = New-KaanMockProfileObject-E2E -BuildNumber 19045 -IsWin10 $true -IsWin11 $false -EditionCategory 'Home' -CpuVendor 'Intel'
        $mockOut = Get-KaanSystemProfile -MockProfile $override
        $mockOut.OS.BuildNumber | Should -Be 19045
        $mockOut.OS.EditionCategory | Should -Be 'Home'
        $mockOut.CPU.Vendor | Should -Be 'Intel'
    }

    It 'detects Win10 22H2 (19045) and Win11 22H2-24H2+ (26100), EditionCategory, PartOfDomain, and Architecture' -Tag 'E2E', 'Tier1', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $cases = @(
            @{ Build = 19045; DV = '22H2'; Edition = 'CoreSingleLanguage'; Prod = 'Windows 10 Home Single Language'; Cat = 'Home'; Domain = $false; Arch = 'AMD64'; W10 = $true; W11 = $false; H22 = $true; H24 = $false },
            @{ Build = 22621; DV = '22H2'; Edition = 'Professional'; Prod = 'Windows 11 Pro'; Cat = 'Pro'; Domain = $false; Arch = 'AMD64'; W10 = $false; W11 = $true; H22 = $true; H24 = $false },
            @{ Build = 26100; DV = '24H2'; Edition = 'Enterprise'; Prod = 'Windows 11 Enterprise'; Cat = 'Enterprise'; Domain = $true; Arch = 'AMD64'; W10 = $false; W11 = $true; H22 = $true; H24 = $true },
            @{ Build = 26100; DV = '24H2'; Edition = 'Education'; Prod = 'Windows 11 Education'; Cat = 'Education'; Domain = $false; Arch = 'AMD64'; W10 = $false; W11 = $true; H22 = $true; H24 = $true },
            @{ Build = 26100; DV = '24H2'; Edition = 'EnterpriseS'; Prod = 'Windows 11 Enterprise LTSC'; Cat = 'LTSC'; Domain = $true; Arch = 'ARM64'; W10 = $false; W11 = $true; H22 = $true; H24 = $true }
        )

        foreach ($c in $cases) {
            Clear-KaanSystemCache-E2E
            $fx = New-KaanHardwareFixture-E2E -BuildNumber $c.Build -DisplayVersion $c.DV -EditionId $c.Edition -ProductName $c.Prod -Caption ('Microsoft ' + $c.Prod) -PartOfDomain $c.Domain -Architecture $c.Arch
            Set-KaanHardwareMock-E2E -Fixture $fx
            $prof = Get-KaanSystemProfile -Refresh

            $prof.OS.BuildNumber | Should -Be $c.Build
            $prof.OS.IsWin10 | Should -Be $c.W10
            $prof.OS.IsWin11 | Should -Be $c.W11
            $prof.OS.EditionCategory | Should -Be $c.Cat
            $prof.OS.PartOfDomain | Should -Be $c.Domain
            $prof.OS.Architecture | Should -Match $c.Arch
            $prof.OS.Is22H2Plus | Should -Be $c.H22
            $prof.OS.Is24H2Plus | Should -Be $c.H24
        }
    }

    It 'detects AMD, Intel, Qualcomm CPUs along with IsIntelHybrid, IsNonHtHybrid, IsAmdX3d, IsAmdX3dDualCcd, and HasAmd3dVCacheDriver' -Tag 'E2E', 'Tier1', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        # 1. AMD Ryzen 9 7950X3D (Dual-CCD + driver)
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -CpuName 'AMD Ryzen 9 7950X3D 16-Core Processor' -CpuManufacturer 'AuthenticAMD' -Cores 16 -LogicalProcessors 32 -HasAmd3dVCacheDriver $true)
        $pX3dDual = Get-KaanSystemProfile -Refresh
        $pX3dDual.CPU.Vendor | Should -Be 'AMD'
        $pX3dDual.CPU.IsAmdX3d | Should -BeTrue
        $pX3dDual.CPU.IsAmdX3dDualCcd | Should -BeTrue
        $pX3dDual.CPU.HasAmd3dVCacheDriver | Should -BeTrue

        # 2. Intel Hybrid P+E (i9-14900K)
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -CpuName 'Intel(R) Core(TM) i9-14900K' -CpuManufacturer 'GenuineIntel' -Cores 24 -LogicalProcessors 32)
        $pHybrid = Get-KaanSystemProfile -Refresh
        $pHybrid.CPU.Vendor | Should -Be 'Intel'
        $pHybrid.CPU.IsIntelHybrid | Should -BeTrue
        $pHybrid.CPU.IsNonHtHybrid | Should -BeFalse

        # 3. Intel Non-HT Hybrid (N100 4C/4T)
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -CpuName 'Intel(R) Processor N100' -CpuManufacturer 'GenuineIntel' -Cores 4 -LogicalProcessors 4)
        $pN100 = Get-KaanSystemProfile -Refresh
        $pN100.CPU.Vendor | Should -Be 'Intel'
        $pN100.CPU.IsIntelHybrid | Should -BeTrue
        $pN100.CPU.IsNonHtHybrid | Should -BeTrue

        # 4. Qualcomm Snapdragon
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -CpuName 'Snapdragon(R) X Elite - X1E80100 - Qualcomm(R) Oryon(TM) CPU' -CpuManufacturer 'Qualcomm' -Cores 12 -LogicalProcessors 12 -Architecture 'ARM64')
        $pQcom = Get-KaanSystemProfile -Refresh
        $pQcom.CPU.Vendor | Should -Be 'Qualcomm'
    }

    It 'detects GPU PCI Vendor IDs (10DE/1002/8086/5143), prioritizes dGPU as IsPrimary, filters software adapters, and resolves dynamic DisplayClassKeyPath and QWord VRAM' -Tag 'E2E', 'Tier1', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $gpus = @(
            @{
                Name         = 'Microsoft Basic Display Driver'
                PnpDeviceId  = 'ROOT\BASICDISPLAY\0000'
                DriverSubKey = '0000'
                QwMemorySize = [uint64]0
            },
            @{
                Name         = 'Intel(R) UHD Graphics 770'
                PnpDeviceId  = 'PCI\VEN_8086&DEV_A780&SUBSYS_88821043&REV_04\3&11583659&0&10'
                DriverSubKey = '0002'
                QwMemorySize = [uint64]134217728
            },
            @{
                Name         = 'NVIDIA GeForce RTX 4070 Ti SUPER'
                PnpDeviceId  = 'PCI\VEN_10DE&DEV_2705&SUBSYS_411B1458&REV_A1\4&2A3B4C5D&0&0008'
                DriverSubKey = '0003'
                QwMemorySize = [uint64]17179869184
            }
        )

        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -Gpus $gpus)
        $prof = Get-KaanSystemProfile -Refresh

        @($prof.GPUs | Where-Object { $_.Name -like '*Basic Display*' }).Count | Should -Be 0
        @($prof.GPUs).Count | Should -Be 2

        $nvidia = @($prof.GPUs | Where-Object { $_.Vendor -eq 'NVIDIA' })[0]
        $intel = @($prof.GPUs | Where-Object { $_.Vendor -eq 'Intel' })[0]

        $nvidia | Should -Not -BeNullOrEmpty
        $nvidia.PciVendorId | Should -Match '10DE'
        $nvidia.IsDiscrete | Should -BeTrue
        $nvidia.IsPrimary | Should -BeTrue
        $nvidia.DedicatedVramBytes | Should -Be ([uint64]17179869184)
        $nvidia.DisplayClassKeyPath | Should -Match '\{4d36e968-e325-11ce-bfc1-08002be10318\}\\0003$'

        $intel | Should -Not -BeNullOrEmpty
        $intel.PciVendorId | Should -Match '8086'
        $intel.IsPrimary | Should -BeFalse
        $intel.DisplayClassKeyPath | Should -Match '\{4d36e968-e325-11ce-bfc1-08002be10318\}\\0002$'

        # Also validate AMD (1002) and Qualcomm (5143 / QCOM)
        Clear-KaanSystemCache-E2E
        $amdQcomGpus = @(
            @{ Name = 'AMD Radeon RX 7900 XTX'; PnpDeviceId = 'PCI\VEN_1002&DEV_744C\4&1111&0&0008'; DriverSubKey = '0004'; QwMemorySize = [uint64]25769803776 },
            @{ Name = 'Qualcomm(R) Adreno(TM) X1-85 GPU'; PnpDeviceId = 'ACPI\QCOM0D12\0'; DriverSubKey = '0005'; QwMemorySize = [uint64]4294967296 },
            @{ Name = 'Qualcomm PCI Adreno'; PnpDeviceId = 'PCI\VEN_5143&DEV_1234\4&2222&0&0000'; DriverSubKey = '0006'; QwMemorySize = [uint64]4294967296 }
        )
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -Gpus $amdQcomGpus)
        $prof2 = Get-KaanSystemProfile -Refresh
        @($prof2.GPUs | Where-Object { $_.Vendor -eq 'AMD' }).Count | Should -Be 1
        @($prof2.GPUs | Where-Object { $_.Vendor -eq 'Qualcomm' }).Count | Should -Be 2
    }

    It 'detects Chassis (Laptop vs Desktop), S0/S3 power capabilities, OEM vendor, Storage (NVMe/SSD/HDD), and Memory TotalGB' -Tag 'E2E', 'Tier1', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $s0Power = "The following sleep states are available on this system:`r`n    Standby (S0 Low Power Idle) Network Connected`r`n    Hibernate"
        $disks = @(
            @{ FriendlyName = 'WD Black SN850X'; BusType = 'NVMe'; MediaType = 'SSD'; Size = 1000204886016 },
            @{ FriendlyName = 'Seagate Barracuda'; BusType = 'SATA'; MediaType = 'HDD'; Size = 2000398934016 }
        )
        $fxLaptop = New-KaanHardwareFixture-E2E -ChassisTypes @(10) -HasBattery $true -OemManufacturer 'LENOVO' -PowerCfgAvailableText $s0Power -TotalMemoryBytes 17179869184 -Disks $disks
        Set-KaanHardwareMock-E2E -Fixture $fxLaptop

        $prof = Get-KaanSystemProfile -Refresh
        $prof.Chassis.DeviceKind | Should -Be 'Laptop'
        $prof.Chassis.HasBattery | Should -BeTrue
        $prof.Chassis.OemVendor | Should -Match 'LENOVO'
        $prof.Chassis.SupportsS0ModernStandby | Should -BeTrue
        $prof.Chassis.SupportsS3Sleep | Should -BeFalse
        $prof.Storage.HasNVMe | Should -BeTrue
        $prof.Storage.HasSSD | Should -BeTrue
        $prof.Storage.HasHDD | Should -BeTrue
        $prof.Memory.TotalGB | Should -BeGreaterOrEqual 15.9
        $prof.Memory.TotalGB | Should -BeLessOrEqual 16.1
    }

    It 'verifies tools/DriverManager.ps1 covers required OEM vendors plus Qualcomm GPU and writes state under %LocalAppData%\KaanUtil\DriverManager' -Tag 'E2E', 'Tier1', 'F5' {
        $dmSource = Join-Path $script:repoRoot 'tools\DriverManager.ps1'
        $dmModDir = Join-Path $script:repoRoot 'tools\drivermanager'
        Test-Path -LiteralPath $dmSource -PathType Leaf | Should -BeTrue

        $dmTextParts = @([System.IO.File]::ReadAllText($dmSource, $script:utf8NoBom))
        if (Test-Path -LiteralPath $dmModDir -PathType Container) {
            foreach ($mf in (Get-ChildItem -LiteralPath $dmModDir -Filter '*.ps1' -File | Sort-Object Name)) {
                $dmTextParts += [System.IO.File]::ReadAllText($mf.FullName, $script:utf8NoBom)
            }
        }
        $dmText = $dmTextParts -join "`n"
        foreach ($vendor in @('Monster', 'Casper', 'Excalibur', 'Samsung', 'Huawei', 'Razer', 'Framework', 'Biostar', 'Dynabook', 'Qualcomm')) {
            ([regex]::IsMatch($dmText, [regex]::Escape($vendor), [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeTrue -Because "DriverManager.ps1 must support vendor $vendor"
        }
        ([regex]::IsMatch($dmText, '\bLG\b', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)) | Should -BeTrue -Because 'DriverManager.ps1 must support LG OEM'

        # Execute an isolated copy in $TestDrive under DryRun/Offline/NoElevate with redirected LOCALAPPDATA
        $dmCopyRoot = Join-Path $script:testRunRoot 'dm_isolated\tools'
        New-Item -ItemType Directory -Path $dmCopyRoot -Force | Out-Null
        $dmCopyPath = Join-Path $dmCopyRoot 'DriverManager.ps1'
        Copy-Item -LiteralPath $dmSource -Destination $dmCopyPath -Force
        if (Test-Path -LiteralPath $dmModDir -PathType Container) {
            Copy-Item -LiteralPath $dmModDir -Destination (Join-Path $dmCopyRoot 'drivermanager') -Recurse -Force
        }

        $engine = if ($script:pwshExe) { $script:pwshExe } else { $script:windowsPowerShell }
        $res = Invoke-KaanProcess-E2E -FileName $engine `
            -Arguments ('-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $dmCopyPath + '" -Mode DryRun -Offline -NoElevate') `
            -WorkingDirectory $dmCopyRoot `
            -Environment @{ LOCALAPPDATA = $script:testLocalAppData; TEMP = $script:testTemp; TMP = $script:testTemp } `
            -TimeoutMs 60000

        $res.ExitCode | Should -Be 0 -Because $res.Combined
        foreach ($legacyDir in @('Logs', 'Reports', 'State')) {
            Test-Path -LiteralPath (Join-Path $dmCopyRoot $legacyDir) | Should -BeFalse -Because "DriverManager.ps1 must not write $legacyDir under tools\"
        }
        $expectedStateRoot = Join-Path $script:testLocalAppData 'KaanUtil\DriverManager'
        Test-Path -LiteralPath $expectedStateRoot -PathType Container | Should -BeTrue -Because 'DriverManager.ps1 must store runtime state under %LocalAppData%\KaanUtil\DriverManager\'
    }
}

#===========================================================================
# F5 Tier 2 (>= 6): Fail-Open & Hardware/OS Detection Boundary Cases
#===========================================================================
Describe 'F5 Tier 2 - Hardware Detection Fail-Open and Boundary Cases' -Tag 'E2E', 'Tier2', 'F5' {

    It 'fails open without throwing when CIM queries throw or return empty, and sets DisplayClassKeyPath to $null when Driver key is missing' -Tag 'E2E', 'Tier2', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        # Case A: CIM throws
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -ThrowOnCim $true)
        $script:thrownProfile = $null
        { $script:thrownProfile = Get-KaanSystemProfile -Refresh } | Should -Not -Throw
        $script:thrownProfile | Should -Not -BeNullOrEmpty
        $script:thrownProfile.CPU.Vendor | Should -Be 'Unknown'
        @($script:thrownProfile.GPUs).Count | Should -Be 0
        $script:thrownProfile.Chassis.DeviceKind | Should -Be 'Unknown'
        $script:thrownProfile.Memory.TotalGB | Should -Be 0

        # Case B: GPU present in CIM, but Enum\<PNPDeviceID>\Driver key missing -> DisplayClassKeyPath MUST be $null (no hardcoded 0000 fallback)
        Clear-KaanSystemCache-E2E
        $gpuMissingReg = @{
            Name         = 'NVIDIA GeForce RTX 3060'
            PnpDeviceId  = 'PCI\VEN_10DE&DEV_2504\4&MISSING&0&0008'
            DriverSubKey = $null
            QwMemorySize = $null
        }
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -Gpus @($gpuMissingReg))
        $missingRegProfile = Get-KaanSystemProfile -Refresh
        @($missingRegProfile.GPUs).Count | Should -Be 1
        $missingRegProfile.GPUs[0].Vendor | Should -Be 'NVIDIA'
        $missingRegProfile.GPUs[0].DisplayClassKeyPath | Should -BeNullOrEmpty
    }

    It 'avoids 32-bit AdapterRAM overflow for >= 4 GB VRAM GPUs via 64-bit QWord registry VRAM' -Tag 'E2E', 'Tier2', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        # Win32_VideoController.AdapterRAM overflows / caps near 4GB (or negative signed Int32) while QWord holds 24 GB
        $gpu24gb = @{
            Name         = 'NVIDIA GeForce RTX 4090'
            PnpDeviceId  = 'PCI\VEN_10DE&DEV_2684\4&9999&0&0008'
            DriverSubKey = '0007'
            AdapterRAM   = 4293918720
            QwMemorySize = [uint64]25769803776
        }
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -Gpus @($gpu24gb))
        $prof = Get-KaanSystemProfile -Refresh

        @($prof.GPUs).Count | Should -Be 1
        [uint64]$prof.GPUs[0].DedicatedVramBytes | Should -Be ([uint64]25769803776)
        [uint64]$prof.GPUs[0].DedicatedVramBytes | Should -BeGreaterThan ([uint64]4294967296)
    }

    It 'prioritizes discrete GPU over integrated GPU in hybrid laptops and excludes virtual/RDP display adapters' -Tag 'E2E', 'Tier2', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $hybridLaptopGpus = @(
            @{ Name = 'Citrix Indirect Display Adapter'; PnpDeviceId = 'ROOT\DISPLAY\0001'; DriverSubKey = '0000'; QwMemorySize = [uint64]0 },
            @{ Name = 'RDPDD Chained DD'; PnpDeviceId = 'ROOT\RDP_MOU\0000'; DriverSubKey = '0000'; QwMemorySize = [uint64]0 },
            @{ Name = 'AMD Radeon(TM) Graphics'; PnpDeviceId = 'PCI\VEN_1002&DEV_164E\4&AAA&0&0041'; DriverSubKey = '0001'; AdapterRAM = 536870912; QwMemorySize = [uint64]536870912 },
            @{ Name = 'NVIDIA GeForce RTX 4060 Laptop GPU'; PnpDeviceId = 'PCI\VEN_10DE&DEV_28A0\4&BBB&0&0008'; DriverSubKey = '0002'; AdapterRAM = 4293918720; QwMemorySize = [uint64]8589934592 }
        )
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -ChassisTypes @(10) -HasBattery $true -Gpus $hybridLaptopGpus)
        $prof = Get-KaanSystemProfile -Refresh

        @($prof.GPUs).Count | Should -Be 2
        $primary = @($prof.GPUs | Where-Object { $_.IsPrimary })
        $primary.Count | Should -Be 1
        $primary[0].Vendor | Should -Be 'NVIDIA'
        $primary[0].IsDiscrete | Should -BeTrue
    }

    It 'distinguishes Non-HT Hybrid (N100-N305 Cores == LogicalProcessors) from Intel P+E HT and AMD X3D Dual-CCD boundary' -Tag 'E2E', 'Tier2', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        # N200 4C/4T -> Non-HT Hybrid
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -CpuName 'Intel(R) N200' -CpuManufacturer 'GenuineIntel' -Cores 4 -LogicalProcessors 4)
        $n200 = Get-KaanSystemProfile -Refresh
        $n200.CPU.IsIntelHybrid | Should -BeTrue
        $n200.CPU.IsNonHtHybrid | Should -BeTrue

        # i5-13600K 14C/20T -> Intel P+E HT (NOT Non-HT Hybrid)
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -CpuName '13th Gen Intel(R) Core(TM) i5-13600K' -CpuManufacturer 'GenuineIntel' -Cores 14 -LogicalProcessors 20)
        $i5 = Get-KaanSystemProfile -Refresh
        $i5.CPU.IsIntelHybrid | Should -BeTrue
        $i5.CPU.IsNonHtHybrid | Should -BeFalse

        # Ryzen 7 7800X3D 8C/16T -> X3D single CCD
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -CpuName 'AMD Ryzen 7 7800X3D 8-Core Processor' -CpuManufacturer 'AuthenticAMD' -Cores 8 -LogicalProcessors 16)
        $r7 = Get-KaanSystemProfile -Refresh
        $r7.CPU.IsAmdX3d | Should -BeTrue
        $r7.CPU.IsAmdX3dDualCcd | Should -BeFalse

        # Ryzen 9 7900X3D 12C/24T -> X3D Dual-CCD
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -CpuName 'AMD Ryzen 9 7900X3D 12-Core Processor' -CpuManufacturer 'AuthenticAMD' -Cores 12 -LogicalProcessors 24)
        $r9 = Get-KaanSystemProfile -Refresh
        $r9.CPU.IsAmdX3d | Should -BeTrue
        $r9.CPU.IsAmdX3dDualCcd | Should -BeTrue
    }

    It 'resolves chassis ambiguity safely: unknown chassis + no battery is non-Laptop, unknown chassis + battery is Laptop' -Tag 'E2E', 'Tier2', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -ChassisTypes @(2) -HasBattery $false)
        $noBat = Get-KaanSystemProfile -Refresh
        $noBat.Chassis.HasBattery | Should -BeFalse
        $noBat.Chassis.DeviceKind | Should -BeIn @('Unknown', 'Desktop')

        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -ChassisTypes @(2) -HasBattery $true)
        $withBat = Get-KaanSystemProfile -Refresh
        $withBat.Chassis.HasBattery | Should -BeTrue
        $withBat.Chassis.DeviceKind | Should -Be 'Laptop'
    }

    It 'detects exact RAM (12.0 vs 12.1 GB) and OS Build (19044, 19045, 22000, 22621, 26100) boundaries' -Tag 'E2E', 'Tier2', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        # 12.0 GB = 12884901888 bytes
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -BuildNumber 19044 -DisplayVersion '21H2' -EditionId 'EnterpriseS' -TotalMemoryBytes ([uint64]12884901888))
        $p120 = Get-KaanSystemProfile -Refresh
        $p120.Memory.TotalGB | Should -BeLessOrEqual 12.0
        $p120.OS.IsWin10 | Should -BeTrue
        $p120.OS.IsWin11 | Should -BeFalse

        # 12.1 GB = 12992276070 bytes
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -BuildNumber 22000 -DisplayVersion '21H2' -TotalMemoryBytes ([uint64]12992276070))
        $p121 = Get-KaanSystemProfile -Refresh
        $p121.Memory.TotalGB | Should -BeGreaterThan 12.0
        $p121.OS.IsWin11 | Should -BeTrue
        $p121.OS.Is24H2Plus | Should -BeFalse

        # 22621 vs 26100
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -BuildNumber 22621 -DisplayVersion '22H2')
        $p22621 = Get-KaanSystemProfile -Refresh
        $p22621.OS.Is22H2Plus | Should -BeTrue
        $p22621.OS.Is24H2Plus | Should -BeFalse

        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -BuildNumber 26100 -DisplayVersion '24H2')
        $p26100 = Get-KaanSystemProfile -Refresh
        $p26100.OS.Is24H2Plus | Should -BeTrue
    }
}

#===========================================================================
# F8 Tier 1 (>= 6): PS 5.1/7+ Cross-Engine Compat & Turkish Locale Determinism
#===========================================================================
Describe 'F8 Tier 1 - PS 5.1/7+ Cross-Engine Compat and Turkish Locale Determinism' -Tag 'E2E', 'Tier1', 'F8' {

    It 'contains zero Get-WmiObject or gwmi command AST invocations across functions/ and scripts/' -Tag 'E2E', 'Tier1', 'F8' {
        $psFiles = @(
            Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'functions') -Recurse -Filter '*.ps1' -File
            Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'scripts') -Recurse -Filter '*.ps1' -File
        )
        $psFiles.Count | Should -BeGreaterThan 0

        $offenders = New-Object System.Collections.Generic.List[string]
        foreach ($f in $psFiles) {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
            @($errors).Count | Should -Be 0 -Because "AST parse must succeed for $($f.FullName)"
            $wmiCalls = @($ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst]
            }, $true) | Where-Object {
                $cmdName = $_.GetCommandName()
                ($null -ne $cmdName) -and (
                    [string]::Equals($cmdName, 'Get-WmiObject', [System.StringComparison]::OrdinalIgnoreCase) -or
                    [string]::Equals($cmdName, 'gwmi', [System.StringComparison]::OrdinalIgnoreCase)
                )
            })
            if ($wmiCalls.Count -gt 0) {
                $offenders.Add($f.FullName)
            }
        }
        $offenders | Should -BeNullOrEmpty -Because 'All WMI queries must use Get-CimInstance rather than Get-WmiObject'
    }

    It 'saves all functions/ and scripts/ .ps1 modules with UTF-8 BOM and pins InvariantCulture in start.ps1 and main.ps1' -Tag 'E2E', 'Tier1', 'F8' {
        $psFiles = @(
            Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'functions') -Recurse -Filter '*.ps1' -File
            Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'scripts') -Recurse -Filter '*.ps1' -File
        )
        $missingBom = @(
            foreach ($f in $psFiles) {
                $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
                if (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)) {
                    $f.FullName
                }
            }
        )
        $missingBom | Should -BeNullOrEmpty -Because ("All module .ps1 files must carry UTF-8 BOM for PS 5.1 safety. Missing: " + ($missingBom -join ', '))

        $startText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'scripts\start.ps1'), $script:utf8NoBom)
        $mainText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'scripts\main.ps1'), $script:utf8NoBom)
        $startText | Should -Match 'InvariantCulture'
        $mainText | Should -Match 'InvariantCulture'
    }

    It 'configures Tls12/Tls13 in start.ps1, provides Zone.Identifier unblocking, and surfaces PartOfDomain GPO awareness' -Tag 'E2E', 'Tier1', 'F8' {
        $startText = [System.IO.File]::ReadAllText((Join-Path $script:repoRoot 'scripts\start.ps1'), $script:utf8NoBom)
        $startText | Should -Match 'Tls12'
        $startText | Should -Match 'Tls13'

        # Verify Zone.Identifier unblocking helper in functions/
        (Get-Command -Name 'Unblock-KaanZoneIdentifier' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty -Because 'F8 requires Unblock-KaanZoneIdentifier for downloaded/extracted files'

        $zoneDir = Join-Path $script:testRunRoot 'zone_unblock'
        New-Item -ItemType Directory -Path $zoneDir -Force | Out-Null
        $sampleFile = Join-Path $zoneDir 'motw_sample.ps1'
        [System.IO.File]::WriteAllText($sampleFile, "# test`r`n", $script:utf8Bom)
        Set-Content -Path ($sampleFile + ':Zone.Identifier') -Value "[ZoneTransfer]`r`nZoneId=3" -Encoding ASCII
        $unblockRes = Unblock-KaanZoneIdentifier -Path $zoneDir
        $unblockRes.BlockedCount | Should -BeGreaterOrEqual 1
        $unblockRes.UnblockedCount | Should -BeGreaterOrEqual 1
        (Get-Item -Path ($sampleFile + ':Zone.Identifier') -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty

        # PartOfDomain GPO awareness in Get-KaanSystemProfile
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        Clear-KaanSystemCache-E2E
        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -PartOfDomain $true)
        $domainProfile = Get-KaanSystemProfile -Refresh
        $domainProfile.OS.PartOfDomain | Should -BeTrue
    }

    It 'routes AppX operations through PS 5.1 compatibility layer (Invoke-WinUtilWindowsPowerShell or -UseWindowsPowerShell) across all AppX helpers' -Tag 'E2E', 'Tier1', 'F8' {
        foreach ($fnName in @('Get-WinUtilInstalledAPPX', 'Install-WinUtilAPPX', 'Remove-WinUtilAPPX', 'Remove-WinUtilProvisionedAPPX')) {
            $path = Resolve-KaanFunctionFile-E2E -Name $fnName
            $path | Should -Not -BeNullOrEmpty -Because "$fnName.ps1 must exist"
            $text = [System.IO.File]::ReadAllText($path, $script:utf8NoBom)
            $usesCompat = [regex]::IsMatch($text, 'Invoke-WinUtilWindowsPowerShell|-UseWindowsPowerShell', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $usesCompat | Should -BeTrue -Because "$fnName must not rely on bare PS 7+ AppX auto-loading"
        }

        # Runtime check of Get-WinUtilInstalledAPPX routing through Invoke-WinUtilWindowsPowerShell
        Mock Invoke-WinUtilWindowsPowerShell {
            return [pscustomobject]@{
                Success = $true
                Output  = @('Microsoft.WindowsCalculator', 'Microsoft.XboxGamingOverlay')
            }
        }
        $installed = @(Get-WinUtilInstalledAPPX)
        $installed | Should -Contain 'Microsoft.XboxGamingOverlay'
        Should -Invoke Invoke-WinUtilWindowsPowerShell -Times 1 -Exactly
    }

    It 'supports CIM ROOT\default:SystemRestore fallback in Invoke-KaanRestorePoint and restores throttling key in finally' -Tag 'E2E', 'Tier1', 'F8' {
        (Get-Command -Name 'Invoke-KaanRestorePoint' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $rpText = [System.IO.File]::ReadAllText((Resolve-KaanFunctionFile-E2E -Name 'Invoke-KaanRestorePoint'), $script:utf8NoBom)
        ([regex]::IsMatch($rpText, 'root\\default', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeTrue -Because 'Invoke-KaanRestorePoint must reference root\default CIM namespace for SystemRestore fallback'
        ([regex]::IsMatch($rpText, 'CreateRestorePoint', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeTrue -Because 'Invoke-KaanRestorePoint must support CreateRestorePoint via CIM fallback'

        # Ensure DryRun returns non-mutating success object
        $dryRes = Invoke-KaanRestorePoint -Description 'E2E_DryRun_Check' -DryRun
        $dryRes.Success | Should -BeTrue
        $dryRes.Changed | Should -BeFalse

        # Behavioral test: when Checkpoint-Computer throws, fallback to CIM root\default:SystemRestore and clean up throttling key
        if ($PSVersionTable.PSEdition -eq 'Core') {
            if (-not (Get-Command -Name 'Enable-ComputerRestore' -CommandType Function -ErrorAction SilentlyContinue)) {
                function script:Enable-ComputerRestore { param($Drive) $null = $Drive }
            }
            if (-not (Get-Command -Name 'Checkpoint-Computer' -CommandType Function -ErrorAction SilentlyContinue)) {
                function script:Checkpoint-Computer { param($Description, $RestorePointType) $null = $Description; $null = $RestorePointType }
            }
        } else {
            if (-not (Get-Command -Name 'Enable-ComputerRestore' -ErrorAction SilentlyContinue)) {
                function script:Enable-ComputerRestore { param($Drive) $null = $Drive }
            }
            if (-not (Get-Command -Name 'Checkpoint-Computer' -ErrorAction SilentlyContinue)) {
                function script:Checkpoint-Computer { param($Description, $RestorePointType) $null = $Description; $null = $RestorePointType }
            }
        }

        Mock Enable-ComputerRestore { }
        Mock Checkpoint-Computer { throw 'Checkpoint-Computer unavailable on Core' }
        Mock Test-Path -ParameterFilter { $Path -like '*CurrentVersion\SystemRestore*' -or $LiteralPath -like '*CurrentVersion\SystemRestore*' } { $true }
        Mock Get-ItemProperty -ParameterFilter { $Path -like '*CurrentVersion\SystemRestore*' -or $LiteralPath -like '*CurrentVersion\SystemRestore*' } { $null }
        Mock Set-ItemProperty -ParameterFilter { $Path -like '*CurrentVersion\SystemRestore*' -or $LiteralPath -like '*CurrentVersion\SystemRestore*' } { }
        Mock Remove-ItemProperty -ParameterFilter { $Path -like '*CurrentVersion\SystemRestore*' -or $LiteralPath -like '*CurrentVersion\SystemRestore*' } { }
        Mock Invoke-CimMethod {
            param($Namespace, $ClassName, $MethodName, $Arguments)
            $null = $Namespace; $null = $ClassName; $null = $MethodName; $null = $Arguments
            return [pscustomobject]@{ ReturnValue = 0 }
        }

        $fbRes = Invoke-KaanRestorePoint -Description 'E2E_CimFallback'
        $fbRes.Success | Should -BeTrue
        Should -Invoke Invoke-CimMethod -Times 1 -ParameterFilter { ($Namespace -eq 'root\default') -and ($ClassName -eq 'SystemRestore') -and ($MethodName -eq 'CreateRestorePoint') }
        Should -Invoke Remove-ItemProperty -Times 1 -ParameterFilter { ($Path -like '*CurrentVersion\SystemRestore*' -or $LiteralPath -like '*CurrentVersion\SystemRestore*') -and ($Name -eq 'SystemRestorePointCreationFrequency') }
    }

    It 'provides Repair-WinGetPackageManager fresh-PC bootstrap in Install-WinUtilWinget and Invoke-WPFFixesWinget' -Tag 'E2E', 'Tier1', 'F8' {
        (Get-Command -Name 'Install-WinUtilWinget' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Invoke-WPFFixesWinget' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        function script:Install-PackageProvider {
            [CmdletBinding(SupportsShouldProcess = $true)]
            param($Name, $MinimumVersion, [switch]$Force)
            $null = $Name, $MinimumVersion, $Force, $PSCmdlet.ShouldProcess("$Name", 'Install-PackageProvider')
        }
        function script:Install-Module {
            [CmdletBinding(SupportsShouldProcess = $true)]
            param($Name, $Scope, [switch]$Force, [switch]$AllowClobber)
            $null = $Name, $Scope, $Force, $AllowClobber, $PSCmdlet.ShouldProcess("$Name", 'Install-Module')
        }
        function script:Repair-WinGetPackageManager {
            [CmdletBinding(SupportsShouldProcess = $true)]
            param([switch]$AllUsers)
            $null = $AllUsers, $PSCmdlet.ShouldProcess('WinGet', 'Repair-WinGetPackageManager')
        }
        function script:Step-WinUtilJob { param($Status, $State) $null = $Status, $State }

        Mock Test-WinUtilPackageManager { return 'not-installed' }
        Mock Write-Host { }
        Mock Install-PackageProvider { }
        Mock Install-Module { }
        Mock Import-Module -ParameterFilter { $Name -eq 'Microsoft.WinGet.Client' } { }
        Mock Repair-WinGetPackageManager { }
        Mock Step-WinUtilJob { }
        Mock Invoke-WebRequest { throw 'E2E test must not download aka.ms/getwinget when Repair-WinGetPackageManager succeeds' }

        Install-WinUtilWinget
        Should -Invoke Install-PackageProvider -Times 1 -Exactly
        Should -Invoke Install-Module -Times 1 -Exactly
        Should -Invoke Repair-WinGetPackageManager -Times 1 -Exactly

        Invoke-WPFFixesWinget
        Should -Invoke Repair-WinGetPackageManager -Times 2 -Exactly
    }
}

#===========================================================================
# F8 Tier 2 (>= 5): Cross-Engine Edge Cases, Guards & Turkish Culture Parity
#===========================================================================
Describe 'F8 Tier 2 - Cross-Engine Edge Cases, Guards and Turkish Culture Parity' -Tag 'E2E', 'Tier2', 'F8' {

    It 'executes case-insensitive hardware/tweak/CIM resolution identically under forced tr-TR culture in BOTH PS 5.1 and PS 7+' -Tag 'E2E', 'Tier2', 'F8' {
        $script:windowsPowerShell | Should -Not -BeNullOrEmpty
        $script:pwshExe | Should -Not -BeNullOrEmpty

        $childScript = @'
$ErrorActionPreference = 'Stop'
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
[System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')

$repo = $env:KAAN_E2E_REPO
. (Join-Path $repo 'functions\private\Write-KaanUiLog.ps1')
. (Join-Path $repo 'functions\private\Get-KaanCachedCimInstance.ps1')
. (Join-Path $repo 'functions\private\Get-KaanLegacyKeyMap.ps1')
. (Join-Path $repo 'functions\private\Resolve-KaanTweakId.ps1')

$global:sync = [System.Collections.Hashtable]::Synchronized(@{
    configs = @{
        tweaks = [pscustomobject]@{
            WPFMultiplaneOverlay = [pscustomobject]@{ Content = 'MPO' }
        }
    }
})

# Lowercase/uppercase Turkish 'I'/'i' trap test
$legacyMap = Get-KaanLegacyKeyMap
$resolved = @(Resolve-KaanTweakId -TweakId 'wpftweaksdisablempo')
if ($resolved.Count -lt 1 -or $resolved[0].Key -ne 'WPFMultiplaneOverlay') {
    throw "Resolve-KaanTweakId failed under tr-TR: $($resolved | Out-String)"
}
if (-not $legacyMap.ContainsKey('WPFTWEAKSDISABLEMPO')) {
    throw 'LegacyKeyMap OrdinalIgnoreCase lookup failed under tr-TR'
}

$invOk = [regex]::IsMatch('PCI\VEN_10DE&DEV_2684\INTEL_IRISH', 'intel_irish', 'IgnoreCase, CultureInvariant')
if (-not $invOk) { throw 'CultureInvariant regex failed under tr-TR' }
Write-Output ("OK:" + $PSVersionTable.PSEdition)
exit 0
'@
        $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($childScript))
        $envMap = @{ KAAN_E2E_REPO = $script:repoRoot }

        $res5 = Invoke-KaanProcess-E2E -FileName $script:windowsPowerShell `
            -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded" `
            -Environment $envMap
        $res5.ExitCode | Should -Be 0 -Because ("PS 5.1 tr-TR failure: " + $res5.Combined)
        $res5.StdOut | Should -Match 'OK:Desktop'

        $res7 = Invoke-KaanProcess-E2E -FileName $script:pwshExe `
            -Arguments "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $encoded" `
            -Environment $envMap
        $res7.ExitCode | Should -Be 0 -Because ("PS 7+ tr-TR failure: " + $res7.Combined)
        $res7.StdOut | Should -Match 'OK:Core'
    }

    It 'guards Install-KaanGoodbyeDpi on ARM64 and avoids $Profile automatic variable shadowing via $DpiProfile' -Tag 'E2E', 'Tier2', 'F8' {
        $gdpiPath = Resolve-KaanFunctionFile-E2E -Name 'Install-KaanGoodbyeDpi'
        $gdpiPath | Should -Not -BeNullOrEmpty

        $tokens = $null
        $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($gdpiPath, [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0

        $shadowingParams = @($ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.ParameterAst] -and
            [string]::Equals($node.Name.VariablePath.UserPath, 'Profile', [System.StringComparison]::OrdinalIgnoreCase)
        }, $true))
        $shadowingParams.Count | Should -Be 0 -Because 'GoodbyeDPI functions must use $DpiProfile and never shadow PowerShell automatic $Profile'

        $gdpiSource = [System.IO.File]::ReadAllText($gdpiPath, $script:utf8NoBom)
        $gdpiSource | Should -Match '\$DpiProfile'

        # Runtime ARM64 guard check
        $env:PROCESSOR_ARCHITECTURE = 'ARM64'
        Mock Get-KaanGoodbyeDpiBinary { throw 'ARM64 guard failed: binary download/extraction must not execute on ARM64' }
        $resArm = Install-KaanGoodbyeDpi -DryRun:$false
        $resArm | Should -BeFalse
        Should -Invoke Get-KaanGoodbyeDpiBinary -Times 0 -Exactly
    }

    It 'guards Set-WinUtilDNS when IPv6 binding is disabled on an active adapter so IPv4 DNS succeeds cleanly' -Tag 'E2E', 'Tier2', 'F8' {
        (Get-Command -Name 'Set-WinUtilDNS' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs = @{
            dns = @{
                Cloudflare = [pscustomobject]@{
                    Primary     = '1.1.1.1'
                    Secondary   = '1.0.0.1'
                    Primary6    = '2606:4700:4700::1111'
                    Secondary6  = '2606:4700:4700::1001'
                    DohTemplate = 'https://cloudflare-dns.com/dns-query'
                }
            }
        }

        Mock Get-NetAdapter {
            @([pscustomobject]@{
                Name          = 'Ethernet'
                Status        = 'Up'
                ifIndex       = 12
                InterfaceGuid = '{AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE}'
            })
        }
        Mock Get-NetAdapterBinding {
            param($Name, $ComponentID)
            $null = $Name
            if ($ComponentID -eq 'ms_tcpip6') {
                return [pscustomobject]@{ ComponentID = 'ms_tcpip6'; Enabled = $false }
            }
            return [pscustomobject]@{ ComponentID = 'ms_tcpip'; Enabled = $true }
        }
        Mock Get-NetIPInterface {
            param($InterfaceIndex, $AddressFamily)
            $null = $InterfaceIndex
            if ($AddressFamily -eq 'IPv6') { return @() }
            return @([pscustomobject]@{ InterfaceIndex = 12; AddressFamily = 'IPv4' })
        }
        Mock Add-DnsClientDohServerAddress { }
        Mock Get-DnsClientDohServerAddress { return $null }
        Mock Clear-DnsClientCache { }
        Mock Test-Path -ParameterFilter { $Path -like '*Dnscache*' -or $LiteralPath -like '*Dnscache*' } { $true }
        Mock New-Item -ParameterFilter { $Path -like '*Dnscache*' } { }
        Mock New-ItemProperty -ParameterFilter { $Path -like '*Dnscache*' } { }
        Mock Set-DnsClientServerAddress {
            param($InterfaceIndex, $ServerAddresses)
            $null = $InterfaceIndex
            foreach ($addr in @($ServerAddresses)) {
                if ([string]$addr -like '*:*') {
                    throw 'IPv6 is disabled on this adapter'
                }
            }
        }

        $dnsRes = Set-WinUtilDNS -DNSProvider 'Cloudflare'
        $dnsRes | Should -BeTrue -Because 'Set-WinUtilDNS must detect disabled IPv6 binding and skip IPv6 DNS assignment without failing'
        Should -Invoke Set-DnsClientServerAddress -Times 1 -Exactly -ParameterFilter { $ServerAddresses -contains '1.1.1.1' }
    }

    It 'guards Disable-KaanCpuParking on IsNonHtHybrid and X3D Dual-CCD and sets Enable-KaanMsiMode default Priority to Undefined/Normal' -Tag 'E2E', 'Tier2', 'F8' {
        (Get-Command -Name 'Enable-KaanMsiMode' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Disable-KaanCpuParking' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        # 1. Enable-KaanMsiMode parameter default MUST be Undefined or Normal (never High)
        $msiPath = Resolve-KaanFunctionFile-E2E -Name 'Enable-KaanMsiMode'
        $tokens = $null
        $errors = $null
        $msiAst = [System.Management.Automation.Language.Parser]::ParseFile($msiPath, [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0
        $priorityParam = $msiAst.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.ParameterAst] -and
            $node.Name.VariablePath.UserPath -eq 'Priority'
        }, $true) | Select-Object -First 1
        $priorityParam | Should -Not -BeNullOrEmpty
        $defaultExpr = if ($priorityParam.DefaultValue) { $priorityParam.DefaultValue.Extent.Text.Trim("'", '"') } else { '' }
        $defaultExpr | Should -BeIn @('Undefined', 'Normal') -Because 'Enable-KaanMsiMode must not default Priority to High'

        # 2. Disable-KaanCpuParking handles Non-HT Hybrid N100 (4C/4T) and X3D Dual-CCD safely
        $cpuParkText = [System.IO.File]::ReadAllText((Resolve-KaanFunctionFile-E2E -Name 'Disable-KaanCpuParking'), $script:utf8NoBom)
        ([regex]::IsMatch($cpuParkText, 'IsNonHtHybrid|N100|N200|N300|N305|NumberOfLogicalProcessors\s*-eq', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeTrue -Because 'Disable-KaanCpuParking must guard non-HT E-core hybrid CPUs (N100-N305)'

        Mock Invoke-KaanNativeTool {
            param($FilePath, $Arguments)
            $null = $FilePath
            $null = $Arguments
            return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' }
        }
        Mock Set-KaanRegistry { return $true }
        Mock Get-KaanOriginalBackupFile { return [pscustomobject]@{ Name = 'PowerScheme_existing.pow'; FullName = (Join-Path $script:testTemp 'PowerScheme_existing.pow') } }
        Mock Get-CimInstance {
            param($ClassName)
            if ($ClassName -eq 'Win32_Processor') {
                return @([pscustomobject]@{ Name = 'AMD Ryzen 9 7950X3D 16-Core Processor'; NumberOfCores = 16; NumberOfLogicalProcessors = 32 })
            }
            if ($ClassName -eq 'Win32_SystemEnclosure') {
                return @([pscustomobject]@{ ChassisTypes = @(3) })
            }
            return @()
        }

        $resPark = Disable-KaanCpuParking -DryRun
        $resPark | Should -BeTrue
        Should -Invoke Invoke-KaanNativeTool -Times 1 -ParameterFilter { ($Arguments -contains '0cc5b647-c1df-4637-891a-dec35c318584') -and ($Arguments -contains '0') } -Because 'Dual-CCD X3D must keep CCD1 parked (CPMINCORES1=0)'
    }

    It 'supports both Windows 10 and Windows 11 in Invoke-WinUtilISO and Get-WinUtilEditionIdFromName' -Tag 'E2E', 'Tier2', 'F8' {
        $isoPath = Resolve-KaanFunctionFile-E2E -Name 'Invoke-WinUtilISO'
        $isoPath | Should -Not -BeNullOrEmpty

        (Get-WinUtilEditionIdFromName -EditionName 'Windows 11 Pro') | Should -Be 'Professional'
        (Get-WinUtilEditionIdFromName -EditionName 'Windows 10 Pro') | Should -Be 'Professional'
        (Get-WinUtilEditionIdFromName -EditionName 'Windows 10 Home Single Language') | Should -Be 'CoreSingleLanguage'
        (Get-WinUtilEditionIdFromName -EditionName 'Windows 10 Enterprise LTSC') | Should -Be 'EnterpriseS'

        $isoText = [System.IO.File]::ReadAllText($isoPath, $script:utf8NoBom)
        ([regex]::IsMatch($isoText, 'Windows\s*10', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeTrue -Because 'Invoke-WinUtilISO must accept Windows 10 ISOs as well as Windows 11'
    }

    It 'validates tools/autounattend.xml as strict XML safe for ARM64, offline media, and Windows Home without forced Education or unguarded BitLocker/OneDrive' -Tag 'E2E', 'Tier2', 'F8' {
        $xmlPath = Join-Path $script:repoRoot 'tools\autounattend.xml'
        Test-Path -LiteralPath $xmlPath -PathType Leaf | Should -BeTrue

        $xmlRaw = [System.IO.File]::ReadAllText($xmlPath, $script:utf8NoBom)
        $settings = New-Object System.Xml.XmlReaderSettings
        $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $sr = New-Object System.IO.StringReader($xmlRaw)
        $xr = [System.Xml.XmlReader]::Create($sr, $settings)
        $doc = New-Object System.Xml.XmlDocument
        $doc.XmlResolver = $null
        try {
            { $doc.Load($xr) } | Should -Not -Throw
        } finally {
            $xr.Dispose()
            $sr.Dispose()
        }

        ([regex]::IsMatch($xmlRaw, 'ViVeTool.*Invoke-WebRequest|Invoke-WebRequest.*ViVe', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse -Because 'autounattend.xml must be offline-safe and never download ViVeTool from internet'
        ([regex]::IsMatch($xmlRaw, 'IsEducationEnvironment\s+/t\s+REG_DWORD\s+/d\s+1', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeFalse -Because 'autounattend.xml must not force Education environment policy'
        if ([regex]::IsMatch($xmlRaw, 'Disable-BitLocker', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
            ([regex]::IsMatch($xmlRaw, 'Get-Command\s+.*(Get-BitLockerVolume|Disable-BitLocker)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeTrue -Because 'Disable-BitLocker must be guarded for Windows Home safety'
        }
        if ([regex]::IsMatch($xmlRaw, 'OneDriveSetup\.exe', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
            ([regex]::IsMatch($xmlRaw, '(?is)(?:Test-Path[^\r\n]{0,120}OneDriveSetup\.exe|OneDriveSetup\.exe.{0,250}Test-Path)', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) | Should -BeTrue -Because 'OneDriveSetup.exe execution must be guarded with Test-Path'
        }
    }
}

#===========================================================================
# Tier 3 (>= 10): Canonical Hardware & OS Compatibility Matrix (P1..P10)
#===========================================================================
Describe 'Tier 3 - Canonical Hardware and OS Compatibility Matrix' -Tag 'E2E', 'Tier3', 'F5' {

    It 'P1: Win10 22H2 (19045) Home Desktop Intel 10th Gen + NVIDIA 8GB allows <=12GB tweaks and blocks Win11/Enterprise tweaks' -Tag 'E2E', 'Tier3', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $p1Fx = New-KaanHardwareFixture-E2E -BuildNumber 19045 -DisplayVersion '22H2' -EditionId 'Core' -ProductName 'Windows 10 Home' -Caption 'Microsoft Windows 10 Home' `
            -CpuName 'Intel(R) Core(TM) i5-10400F CPU @ 2.90GHz' -CpuManufacturer 'GenuineIntel' -Cores 6 -LogicalProcessors 12 `
            -Gpus @(@{ Name = 'NVIDIA GeForce GTX 1660 Super'; PnpDeviceId = 'PCI\VEN_10DE&DEV_21C4\4&1&0&0008'; DriverSubKey = '0001'; QwMemorySize = [uint64]6442450944 }) `
            -ChassisTypes @(3) -HasBattery $false -TotalMemoryBytes ([uint64]8589934592)
        Set-KaanHardwareMock-E2E -Fixture $p1Fx
        $prof = Get-KaanSystemProfile -Refresh

        $prof.OS.IsWin10 | Should -BeTrue
        $prof.OS.EditionCategory | Should -Be 'Home'
        $prof.Chassis.DeviceKind | Should -Be 'Desktop'
        $prof.GPUs[0].Vendor | Should -Be 'NVIDIA'

        $svcHostTweak = [pscustomobject]@{ MaxRamGB = 12 }
        $win11Tweak = [pscustomobject]@{ MinBuild = 22000 }
        $telemetryZeroTweak = [pscustomobject]@{ SupportedEditions = @('Enterprise', 'Education', 'LTSC') }

        (Test-KaanTweakOsCompatibility -TweakEntry $svcHostTweak -TweakKey 'SvcHostSplit' -SystemProfile $prof).IsCompatible | Should -BeTrue
        $rWin11 = Test-KaanTweakOsCompatibility -TweakEntry $win11Tweak -TweakKey 'Win11Only' -SystemProfile $prof
        $rWin11.IsCompatible | Should -BeFalse
        $rWin11.IsConditionBlocked | Should -BeTrue
        $rTel = Test-KaanTweakOsCompatibility -TweakEntry $telemetryZeroTweak -TweakKey 'TelZero' -SystemProfile $prof
        $rTel.IsCompatible | Should -BeFalse
        $rTel.IsConditionBlocked | Should -BeTrue
    }

    It 'P2: Win11 24H2 (26100) Pro Desktop Ryzen 9 7950X3D Dual-CCD + AMD dGPU 32GB blocks >12GB and blind Ultimate Performance' -Tag 'E2E', 'Tier3', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $p2Fx = New-KaanHardwareFixture-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'Professional' -ProductName 'Windows 11 Pro' -Caption 'Microsoft Windows 11 Pro' `
            -CpuName 'AMD Ryzen 9 7950X3D 16-Core Processor' -CpuManufacturer 'AuthenticAMD' -Cores 16 -LogicalProcessors 32 -HasAmd3dVCacheDriver $true `
            -Gpus @(@{ Name = 'AMD Radeon RX 7900 XT'; PnpDeviceId = 'PCI\VEN_1002&DEV_744C\4&2&0&0008'; DriverSubKey = '0002'; QwMemorySize = [uint64]21474836480 }) `
            -ChassisTypes @(3) -HasBattery $false -TotalMemoryBytes ([uint64]34359738368)
        Set-KaanHardwareMock-E2E -Fixture $p2Fx
        $prof = Get-KaanSystemProfile -Refresh

        $prof.OS.Is24H2Plus | Should -BeTrue
        $prof.CPU.IsAmdX3dDualCcd | Should -BeTrue
        $prof.CPU.HasAmd3dVCacheDriver | Should -BeTrue
        $prof.GPUs[0].Vendor | Should -Be 'AMD'
        $prof.GPUs[0].DisplayClassKeyPath | Should -Match '\{4d36e968-e325-11ce-bfc1-08002be10318\}\\0002$'

        $svcHostTweak = [pscustomobject]@{ MaxRamGB = 12 }
        $ultPerfTweak = [pscustomobject]@{ ExcludedCpuTraits = @('AmdX3dDualCcd'); RequiredChassis = @('Desktop') }
        $amdGpuTweak = [pscustomobject]@{ RequiredGpuVendors = @('AMD') }

        (Test-KaanTweakOsCompatibility -TweakEntry $svcHostTweak -TweakKey 'SvcHostSplit' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $ultPerfTweak -TweakKey 'UltimatePerf' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $amdGpuTweak -TweakKey 'AmdGpu' -SystemProfile $prof).IsCompatible | Should -BeTrue
    }

    It 'P3: Win11 24H2 Home Laptop OEM (ASUS, S0 Modern Standby, no S3) Intel Hybrid 14th Gen + NVIDIA dGPU + Intel iGPU 16GB' -Tag 'E2E', 'Tier3', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $s0Only = "The following sleep states are available on this system:`r`n    Standby (S0 Low Power Idle) Network Connected`r`n    Hibernate"
        $p3Gpus = @(
            @{ Name = 'Intel(R) UHD Graphics'; PnpDeviceId = 'PCI\VEN_8086&DEV_A78B\3&1&0&10'; DriverSubKey = '0000'; QwMemorySize = [uint64]134217728 },
            @{ Name = 'NVIDIA GeForce RTX 4070 Laptop GPU'; PnpDeviceId = 'PCI\VEN_10DE&DEV_2860\4&2&0&0008'; DriverSubKey = '0001'; QwMemorySize = [uint64]8589934592 }
        )
        $p3Fx = New-KaanHardwareFixture-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'Core' -ProductName 'Windows 11 Home' `
            -OemManufacturer 'ASUSTeK COMPUTER INC.' -ChassisTypes @(10) -HasBattery $true -PowerCfgAvailableText $s0Only `
            -CpuName 'Intel(R) Core(TM) i9-14900HX' -CpuManufacturer 'GenuineIntel' -Cores 24 -LogicalProcessors 32 `
            -Gpus $p3Gpus -TotalMemoryBytes ([uint64]17179869184)
        Set-KaanHardwareMock-E2E -Fixture $p3Fx
        $prof = Get-KaanSystemProfile -Refresh

        $prof.Chassis.DeviceKind | Should -Be 'Laptop'
        $prof.Chassis.SupportsS0ModernStandby | Should -BeTrue
        $prof.Chassis.SupportsS3Sleep | Should -BeFalse
        $prof.CPU.IsIntelHybrid | Should -BeTrue
        (@($prof.GPUs | Where-Object { $_.IsPrimary })[0]).Vendor | Should -Be 'NVIDIA'

        $s3Tweak = [pscustomobject]@{ RequiresS3 = $true }
        $desktopOnly = [pscustomobject]@{ RequiredChassis = @('Desktop') }
        (Test-KaanTweakOsCompatibility -TweakEntry $s3Tweak -TweakKey 'WPFToggleS3Sleep' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $desktopOnly -TweakKey 'DesktopPower' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
    }

    It 'P4: Win11 Enterprise/LTSC Domain-Joined (PartOfDomain=$true) Unknown/Virtual GPU 64GB permits Telemetry=0 and safely blocks GPU vendor writes' -Tag 'E2E', 'Tier3', 'F5', 'F8' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $p4Fx = New-KaanHardwareFixture-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'EnterpriseS' -ProductName 'Windows 11 Enterprise LTSC' `
            -PartOfDomain $true -OemManufacturer 'Dell Inc.' -TotalMemoryBytes ([uint64]68719476736) `
            -Gpus @(@{ Name = 'Microsoft Remote Display Adapter'; PnpDeviceId = 'ROOT\DISPLAY\0000'; DriverSubKey = $null; QwMemorySize = $null })
        Set-KaanHardwareMock-E2E -Fixture $p4Fx
        $prof = Get-KaanSystemProfile -Refresh

        $prof.OS.PartOfDomain | Should -BeTrue
        $prof.OS.EditionCategory | Should -Be 'LTSC'
        $prof.Memory.TotalGB | Should -BeGreaterThan 60

        $telZero = [pscustomobject]@{ SupportedEditions = @('Enterprise', 'Education', 'LTSC') }
        $nvidiaOnly = [pscustomobject]@{ RequiredGpuVendors = @('NVIDIA') }
        (Test-KaanTweakOsCompatibility -TweakEntry $telZero -TweakKey 'TelZero' -SystemProfile $prof).IsCompatible | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $nvidiaOnly -TweakKey 'NvidiaReg' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
    }

    It 'P5: Win10 LTSC 2021 (19044) Desktop Intel 12th+ Hybrid HDD+NVMe 16GB blocks Win11 tweaks and preserves mixed storage' -Tag 'E2E', 'Tier3', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $p5Disks = @(
            @{ FriendlyName = 'Samsung 980 PRO'; BusType = 'NVMe'; MediaType = 'SSD'; Size = 1000204886016 },
            @{ FriendlyName = 'WDC WD20EZBX'; BusType = 'SATA'; MediaType = 'HDD'; Size = 2000398934016 }
        )
        $p5Fx = New-KaanHardwareFixture-E2E -BuildNumber 19044 -DisplayVersion '21H2' -EditionId 'EnterpriseS' -ProductName 'Windows 10 Enterprise LTSC 2021' `
            -CpuName '12th Gen Intel(R) Core(TM) i7-12700K' -CpuManufacturer 'GenuineIntel' -Cores 12 -LogicalProcessors 20 `
            -Disks $p5Disks -TotalMemoryBytes ([uint64]17179869184)
        Set-KaanHardwareMock-E2E -Fixture $p5Fx
        $prof = Get-KaanSystemProfile -Refresh

        $prof.OS.IsWin10 | Should -BeTrue
        $prof.OS.EditionCategory | Should -Be 'LTSC'
        $prof.CPU.IsIntelHybrid | Should -BeTrue
        $prof.Storage.HasNVMe | Should -BeTrue
        $prof.Storage.HasHDD | Should -BeTrue

        $recall24h2 = [pscustomobject]@{ MinBuild = 26100 }
        $ltscAllowed = [pscustomobject]@{ SupportedEditions = @('Enterprise', 'Education', 'LTSC') }
        (Test-KaanTweakOsCompatibility -TweakEntry $recall24h2 -TweakKey 'WPFTweaksDisableRecallPolicy' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $ltscAllowed -TweakKey 'TelZero' -SystemProfile $prof).IsCompatible | Should -BeTrue
    }

    It 'P6: Win11 24H2 Education Laptop AMD Ryzen Mobile + AMD iGPU exact 12.0 GB RAM permits <=12GB rule and Education tweaks' -Tag 'E2E', 'Tier3', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $p6Fx = New-KaanHardwareFixture-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'Education' -ProductName 'Windows 11 Education' `
            -ChassisTypes @(9) -HasBattery $true -OemManufacturer 'HP' `
            -CpuName 'AMD Ryzen 7 7840U w/ Radeon 780M Graphics' -CpuManufacturer 'AuthenticAMD' -Cores 8 -LogicalProcessors 16 `
            -Gpus @(@{ Name = 'AMD Radeon 780M Graphics'; PnpDeviceId = 'PCI\VEN_1002&DEV_15BF\4&1&0&0041'; DriverSubKey = '0000'; QwMemorySize = [uint64]2147483648 }) `
            -TotalMemoryBytes ([uint64]12884901888)
        Set-KaanHardwareMock-E2E -Fixture $p6Fx
        $prof = Get-KaanSystemProfile -Refresh

        $prof.OS.EditionCategory | Should -Be 'Education'
        $prof.Chassis.DeviceKind | Should -Be 'Laptop'
        $prof.CPU.Vendor | Should -Be 'AMD'
        $prof.GPUs[0].Vendor | Should -Be 'AMD'
        $prof.Memory.TotalGB | Should -BeLessOrEqual 12.0

        $svcHostTweak = [pscustomobject]@{ MaxRamGB = 12 }
        $eduTweak = [pscustomobject]@{ SupportedEditions = @('Enterprise', 'Education', 'LTSC') }
        $desktopTweak = [pscustomobject]@{ RequiredChassis = @('Desktop') }
        (Test-KaanTweakOsCompatibility -TweakEntry $svcHostTweak -TweakKey 'SvcHostSplit' -SystemProfile $prof).IsCompatible | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $eduTweak -TweakKey 'TelZero' -SystemProfile $prof).IsCompatible | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $desktopTweak -TweakKey 'DesktopOnly' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
    }

    It 'P7: Fail-Open Unknown profile allows general tweaks while safely blocking vendor-specific GPU/CPU targets' -Tag 'E2E', 'Tier3', 'F5' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        Set-KaanHardwareMock-E2E -Fixture (New-KaanHardwareFixture-E2E -EmptyCim $true)
        $prof = Get-KaanSystemProfile -Refresh

        $prof.CPU.Vendor | Should -Be 'Unknown'
        @($prof.GPUs).Count | Should -Be 0
        $prof.Chassis.DeviceKind | Should -Be 'Unknown'

        $generalTweak = [pscustomobject]@{ Content = 'General UI Tweak' }
        $gpuVendorTweak = [pscustomobject]@{ RequiredGpuVendors = @('NVIDIA') }
        $cpuVendorTweak = [pscustomobject]@{ RequiredCpuVendors = @('AMD') }

        $rGen = Test-KaanTweakOsCompatibility -TweakEntry $generalTweak -TweakKey 'General' -SystemProfile $prof
        $rGen.IsCompatible | Should -BeTrue
        $rGen.IsConditionBlocked | Should -BeFalse

        (Test-KaanTweakOsCompatibility -TweakEntry $gpuVendorTweak -TweakKey 'NvidiaSpecific' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $cpuVendorTweak -TweakKey 'AmdSpecific' -SystemProfile $prof).IsConditionBlocked | Should -BeTrue
    }

    It 'P8: enforces exact RAM (12.0 vs 12.1 GB) and Build (19045 vs 22000 vs 22621 vs 26100) off-by-one boundary transitions' -Tag 'E2E', 'Tier3', 'F5' {
        (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $ram120 = New-KaanMockProfileObject-E2E -TotalGB 12.0 -BuildNumber 26100
        $ram121 = New-KaanMockProfileObject-E2E -TotalGB 12.1 -BuildNumber 26100
        $maxRamRule = [pscustomobject]@{ MaxRamGB = 12 }

        (Test-KaanTweakOsCompatibility -TweakEntry $maxRamRule -TweakKey 'RamBoundary' -SystemProfile $ram120).IsCompatible | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $maxRamRule -TweakKey 'RamBoundary' -SystemProfile $ram121).IsConditionBlocked | Should -BeTrue

        $b19045 = New-KaanMockProfileObject-E2E -IsWin10 $true -IsWin11 $false -BuildNumber 19045
        $b22000 = New-KaanMockProfileObject-E2E -IsWin10 $false -IsWin11 $true -BuildNumber 22000
        $b22621 = New-KaanMockProfileObject-E2E -IsWin10 $false -IsWin11 $true -BuildNumber 22621
        $b26100 = New-KaanMockProfileObject-E2E -IsWin10 $false -IsWin11 $true -BuildNumber 26100

        $min22000 = [pscustomobject]@{ MinBuild = 22000 }
        $min22621 = [pscustomobject]@{ MinBuild = 22621 }
        $min26100 = [pscustomobject]@{ MinBuild = 26100 }

        (Test-KaanTweakOsCompatibility -TweakEntry $min22000 -TweakKey 'B22000' -SystemProfile $b19045).IsConditionBlocked | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $min22000 -TweakKey 'B22000' -SystemProfile $b22000).IsCompatible | Should -BeTrue

        (Test-KaanTweakOsCompatibility -TweakEntry $min22621 -TweakKey 'B22621' -SystemProfile $b22000).IsConditionBlocked | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $min22621 -TweakKey 'B22621' -SystemProfile $b22621).IsCompatible | Should -BeTrue

        (Test-KaanTweakOsCompatibility -TweakEntry $min26100 -TweakKey 'B26100' -SystemProfile $b22621).IsConditionBlocked | Should -BeTrue
        (Test-KaanTweakOsCompatibility -TweakEntry $min26100 -TweakKey 'B26100' -SystemProfile $b26100).IsCompatible | Should -BeTrue
    }

    It 'P9: Qualcomm Snapdragon ARM64 (VEN_5143/QCOM) profile detects ARM64/Qualcomm and blocks x86/x64 GoodbyeDPI driver install' -Tag 'E2E', 'Tier3', 'F5', 'F8' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Install-KaanGoodbyeDpi' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $p9Fx = New-KaanHardwareFixture-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'Core' -ProductName 'Windows 11 Home' -Architecture 'ARM64' `
            -OemManufacturer 'LENOVO' -ChassisTypes @(10) -HasBattery $true `
            -CpuName 'Snapdragon(R) X Plus - X1P64100 - Qualcomm(R) Oryon(TM) CPU' -CpuManufacturer 'Qualcomm' -Cores 10 -LogicalProcessors 10 `
            -Gpus @(@{ Name = 'Qualcomm(R) Adreno(TM) X1-45 GPU'; PnpDeviceId = 'PCI\VEN_5143&DEV_1000\4&1&0&0000'; DriverSubKey = '0000'; QwMemorySize = [uint64]4294967296 })
        Set-KaanHardwareMock-E2E -Fixture $p9Fx
        $prof = Get-KaanSystemProfile -Refresh

        $prof.OS.Architecture | Should -Match 'ARM64'
        $prof.CPU.Vendor | Should -Be 'Qualcomm'
        $prof.GPUs[0].Vendor | Should -Be 'Qualcomm'

        $env:PROCESSOR_ARCHITECTURE = 'ARM64'
        Mock Get-KaanGoodbyeDpiBinary { throw 'Must not install x86/x64 WinDivert on ARM64' }
        (Install-KaanGoodbyeDpi -DryRun:$false) | Should -BeFalse
    }

    It 'P10: Intel N100-N305 Non-HT Hybrid profile sets IsNonHtHybrid=$true and guards Disable-KaanCpuParking' -Tag 'E2E', 'Tier3', 'F5', 'F8' {
        (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        (Get-Command -Name 'Disable-KaanCpuParking' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

        $p10Fx = New-KaanHardwareFixture-E2E -BuildNumber 26100 -DisplayVersion '24H2' -EditionId 'Professional' -ProductName 'Windows 11 Pro' `
            -OemManufacturer 'Beelink' -ChassisTypes @(35) -HasBattery $false `
            -CpuName 'Intel(R) Core(TM) i3-N305' -CpuManufacturer 'GenuineIntel' -Cores 8 -LogicalProcessors 8 `
            -Gpus @(@{ Name = 'Intel(R) UHD Graphics'; PnpDeviceId = 'PCI\VEN_8086&DEV_46D0\3&1&0&10'; DriverSubKey = '0000'; QwMemorySize = [uint64]134217728 })
        Set-KaanHardwareMock-E2E -Fixture $p10Fx
        $prof = Get-KaanSystemProfile -Refresh

        $prof.CPU.Vendor | Should -Be 'Intel'
        $prof.CPU.IsIntelHybrid | Should -BeTrue
        $prof.CPU.IsNonHtHybrid | Should -BeTrue
        $prof.CPU.Cores | Should -Be $prof.CPU.LogicalProcessors

        Mock Invoke-KaanNativeTool { return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' } }
        Mock Set-KaanRegistry { return $true }
        Mock Get-KaanOriginalBackupFile { return [pscustomobject]@{ Name = 'PowerScheme_existing.pow'; FullName = (Join-Path $script:testTemp 'PowerScheme_existing.pow') } }
        { Disable-KaanCpuParking -DryRun } | Should -Not -Throw
    }
}

AfterAll {
    Remove-WinPSCompatProxyModules-E2E
}
}
