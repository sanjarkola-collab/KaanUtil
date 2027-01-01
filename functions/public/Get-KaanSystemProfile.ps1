function Get-KaanSystemProfile {
    <#
    .SYNOPSIS
        Detects Windows OS, CPU, GPU, Chassis/Power, Memory, Storage, and PowerShell runtime profile.
    .DESCRIPTION
        Provides a session-cached, Fail-Open hardware and OS profile using Get-KaanCachedCimInstance
        (with Get-CimInstance fallback) and registry/powercfg probes. Never uses Get-WmiObject and
        never hardcodes GPU display class indices (\0000).
    .PARAMETER Refresh
        Forces re-probing all hardware/OS telemetry and refreshes the session cache.
    .PARAMETER MockProfile
        Optional mocked profile object returned directly for unit/matrix testing (bypasses cache).
    .OUTPUTS
        [PSCustomObject]
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [switch]$Refresh,
        [PSObject]$MockProfile
    )

    if ($PSBoundParameters.ContainsKey('MockProfile') -and $null -ne $MockProfile) {
        return $MockProfile
    }

    $hasSync = $false
    try {
        if ((Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) -and ($null -ne $sync) -and ($sync -is [System.Collections.IDictionary])) {
            $hasSync = $true
        }
    } catch {
        $hasSync = $false
    }

    if (-not $Refresh) {
        if ($hasSync -and $null -ne $sync['KaanSystemProfileCache']) {
            return $sync['KaanSystemProfileCache']
        }
        if (-not $hasSync -and $null -ne $script:KaanSystemProfileCache) {
            return $script:KaanSystemProfileCache
        }
    }

    $useCachedCim = Test-Path -LiteralPath 'Function:\Get-KaanCachedCimInstance'
    $queryCim = {
        param(
            [string]$ClassName,
            [string]$Namespace = 'root\cimv2',
            [string[]]$Property = @()
        )
        try {
            $cimArgs = @{
                ClassName   = $ClassName
                Namespace   = $Namespace
                ErrorAction = 'SilentlyContinue'
            }
            if ($null -ne $Property -and $Property.Count -gt 0) {
                $cimArgs['Property'] = $Property
            }
            if ($useCachedCim) {
                if ($Refresh) { $cimArgs['Refresh'] = $true }
                return @(Get-KaanCachedCimInstance @cimArgs | Where-Object { $null -ne $_ })
            }
            return @(Get-CimInstance @cimArgs | Where-Object { $null -ne $_ })
        } catch {
            Write-Verbose "CIM query failed ($Namespace/$ClassName): $($_.Exception.Message)"
            return @()
        }
    }

    # --- 1. OS Probe ---
    $buildNumber = 0
    $ubr = 0
    $displayVersion = ''
    $editionId = ''
    $productName = ''
    try {
        $cvPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        $cvProps = Get-ItemProperty -LiteralPath $cvPath -ErrorAction SilentlyContinue
        if ($null -ne $cvProps) {
            if ($null -ne $cvProps.PSObject.Properties['CurrentBuildNumber']) {
                [void][int]::TryParse([string]$cvProps.CurrentBuildNumber, [ref]$buildNumber)
            }
            if ($null -ne $cvProps.PSObject.Properties['UBR']) {
                [void][int]::TryParse([string]$cvProps.UBR, [ref]$ubr)
            }
            if ($null -ne $cvProps.PSObject.Properties['DisplayVersion']) {
                $displayVersion = [string]$cvProps.DisplayVersion
            }
            if ($null -ne $cvProps.PSObject.Properties['EditionID']) {
                $editionId = [string]$cvProps.EditionID
            }
            if ($null -ne $cvProps.PSObject.Properties['ProductName']) {
                $productName = [string]$cvProps.ProductName
            }
        }
    } catch {
        Write-Verbose "CurrentVersion probe failed: $($_.Exception.Message)"
    }
    if ($buildNumber -le 0) {
        try {
            $buildNumber = [int][Environment]::OSVersion.Version.Build
        } catch {
            $buildNumber = 0
        }
    }

    $isWin11 = ($buildNumber -ge 22000)
    $isWin10 = ($buildNumber -gt 0 -and -not $isWin11)
    $is22H2Plus = ($isWin11 -and $buildNumber -ge 22621) -or ($isWin10 -and $buildNumber -ge 19045)
    $is24H2Plus = ($buildNumber -ge 26100)

    $rxCI = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
    $rxCIM = $rxCI -bor [System.Text.RegularExpressions.RegexOptions]::Multiline

    $editionCategory = 'Unknown'
    $editionCheck = if (-not [string]::IsNullOrWhiteSpace($editionId)) { $editionId.Trim() } else { $productName.Trim() }
    if (-not [string]::IsNullOrWhiteSpace($editionCheck)) {
        if ([regex]::IsMatch($editionCheck, '^(EnterpriseS|EnterpriseSN|IoTEnterpriseS|IoTEnterpriseSN)|LTSC|LTSB', $rxCI)) {
            $editionCategory = 'LTSC'
        } elseif ([regex]::IsMatch($editionCheck, '^(Core|Home)|\bHome\b', $rxCI)) {
            $editionCategory = 'Home'
        } elseif ([regex]::IsMatch($editionCheck, '^(ProfessionalEducation|Education|EducationN)|\bEducation\b', $rxCI)) {
            $editionCategory = 'Education'
        } elseif ([regex]::IsMatch($editionCheck, '^(Professional|Pro)|\bPro\b', $rxCI)) {
            $editionCategory = 'Pro'
        } elseif ([regex]::IsMatch($editionCheck, '^(Enterprise|IoTEnterprise|Server)|\bEnterprise\b', $rxCI)) {
            $editionCategory = 'Enterprise'
        }
    }

    $architecture = 'Unknown'
    try {
        if (-not [string]::IsNullOrWhiteSpace($env:PROCESSOR_ARCHITEW6432)) {
            $architecture = [string]$env:PROCESSOR_ARCHITEW6432
        } elseif (-not [string]::IsNullOrWhiteSpace($env:PROCESSOR_ARCHITECTURE)) {
            $architecture = [string]$env:PROCESSOR_ARCHITECTURE
        }
    } catch {
        Write-Verbose "Architecture probe failed: $($_.Exception.Message)"
    }

    $computerSystem = $null
    try {
        $computerSystem = & $queryCim -ClassName 'Win32_ComputerSystem' | Select-Object -First 1
    } catch {
        $computerSystem = $null
    }

    $partOfDomain = $false
    try {
        if ($null -ne $computerSystem -and $null -ne $computerSystem.PSObject.Properties['PartOfDomain']) {
            $partOfDomain = [bool]$computerSystem.PartOfDomain
        }
    } catch {
        $partOfDomain = $false
    }

    $osObj = [PSCustomObject]@{
        IsWin10         = $isWin10
        IsWin11         = $isWin11
        BuildNumber     = $buildNumber
        UBR             = $ubr
        DisplayVersion  = $displayVersion
        EditionId       = $editionId
        EditionCategory = $editionCategory
        Architecture    = $architecture
        PartOfDomain    = $partOfDomain
        Is22H2Plus      = $is22H2Plus
        Is24H2Plus      = $is24H2Plus
    }

    # --- 2. CPU Probe ---
    $cpuVendor = 'Unknown'
    $cpuName = ''
    $cpuCores = 0
    $cpuLogical = 0
    $cpuManufacturer = ''
    try {
        $cpuCim = & $queryCim -ClassName 'Win32_Processor' -Property @('Name', 'Manufacturer', 'NumberOfCores', 'NumberOfLogicalProcessors') | Select-Object -First 1
        if ($null -ne $cpuCim) {
            if ($null -ne $cpuCim.PSObject.Properties['Name'] -and $cpuCim.Name) {
                $cpuName = ([string]$cpuCim.Name).Trim()
            }
            if ($null -ne $cpuCim.PSObject.Properties['Manufacturer'] -and $cpuCim.Manufacturer) {
                $cpuManufacturer = ([string]$cpuCim.Manufacturer).Trim()
            }
            if ($null -ne $cpuCim.PSObject.Properties['NumberOfCores'] -and $null -ne $cpuCim.NumberOfCores) {
                $cpuCores = [int]$cpuCim.NumberOfCores
            }
            if ($null -ne $cpuCim.PSObject.Properties['NumberOfLogicalProcessors'] -and $null -ne $cpuCim.NumberOfLogicalProcessors) {
                $cpuLogical = [int]$cpuCim.NumberOfLogicalProcessors
            }
        }
    } catch {
        Write-Verbose "Win32_Processor probe failed: $($_.Exception.Message)"
    }

    $regCpuVendorId = ''
    try {
        $cpuReg = Get-ItemProperty -LiteralPath 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0' -ErrorAction SilentlyContinue
        if ($null -ne $cpuReg) {
            if ([string]::IsNullOrWhiteSpace($cpuName) -and $null -ne $cpuReg.PSObject.Properties['ProcessorNameString']) {
                $cpuName = ([string]$cpuReg.ProcessorNameString).Trim()
            }
            if ($null -ne $cpuReg.PSObject.Properties['VendorIdentifier']) {
                $regCpuVendorId = ([string]$cpuReg.VendorIdentifier).Trim()
            }
        }
    } catch {
        Write-Verbose "CentralProcessor registry probe failed: $($_.Exception.Message)"
    }

    $cpuHint = "$cpuManufacturer $cpuName"
    if ([regex]::IsMatch($cpuHint, 'AuthenticAMD|\bAMD\b|Ryzen|EPYC|Threadripper|Athlon', $rxCI)) {
        $cpuVendor = 'AMD'
    } elseif ([regex]::IsMatch($cpuHint, 'GenuineIntel|\bIntel\b|Core\(TM\)|Pentium|Celeron|Xeon', $rxCI)) {
        $cpuVendor = 'Intel'
    } elseif ([regex]::IsMatch($cpuHint, 'Qualcomm|Snapdragon|\bQCOM\b|Oryon', $rxCI)) {
        $cpuVendor = 'Qualcomm'
    } elseif (-not [string]::IsNullOrWhiteSpace($regCpuVendorId)) {
        if ([regex]::IsMatch($regCpuVendorId, 'AuthenticAMD', $rxCI)) { $cpuVendor = 'AMD' }
        elseif ([regex]::IsMatch($regCpuVendorId, 'GenuineIntel', $rxCI)) { $cpuVendor = 'Intel' }
        elseif ([regex]::IsMatch($regCpuVendorId, 'QCOM|Qualcomm', $rxCI)) { $cpuVendor = 'Qualcomm' }
    }

    $isNonHtHybrid = $false
    $isIntelHybrid = $false
    if ($cpuVendor -eq 'Intel') {
        $isNonHtAtom = [regex]::IsMatch($cpuName, '\bN(?:95|97|100|150|200|250|300|305)\b', $rxCI)
        $isNonHtCoreUltra = ([regex]::IsMatch($cpuName, 'Core\s+Ultra', $rxCI) -and $cpuCores -gt 0 -and $cpuLogical -eq $cpuCores)
        if ($isNonHtAtom -or $isNonHtCoreUltra) {
            $isNonHtHybrid = $true
        }
        $isAsymmetricThreads = ($cpuCores -gt 0 -and $cpuLogical -gt $cpuCores -and $cpuLogical -ne ($cpuCores * 2))
        $isModernIntelHybridName = [regex]::IsMatch($cpuName, 'i[3579]-(1[2-9]|2[0-9])[0-9]{3}|Core\s+Ultra', $rxCI)
        if ($cpuCores -gt 0 -and $cpuLogical -gt 0) {
            if ($isNonHtHybrid -or $isAsymmetricThreads) {
                $isIntelHybrid = $true
            }
        } elseif ($isNonHtHybrid -or $isModernIntelHybridName) {
            $isIntelHybrid = $true
        }
    }

    $isAmdX3d = ($cpuVendor -eq 'AMD' -and [regex]::IsMatch($cpuName, 'X3D|3D\s*V-Cache', $rxCI))
    $isAmdX3dDualCcd = ($isAmdX3d -and $cpuCores -gt 8)

    $hasAmd3dVCacheDriver = $false
    if ($cpuVendor -eq 'AMD') {
        try {
            $svcMatches = @(Get-Service -Name 'amd3dvcache*' -ErrorAction SilentlyContinue)
            if ($svcMatches.Count -gt 0) {
                $hasAmd3dVCacheDriver = $true
            } elseif (Test-Path -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services' -ErrorAction SilentlyContinue) {
                $regSvcMatches = @(Get-ChildItem -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services' -ErrorAction SilentlyContinue |
                    Where-Object { $_.PSChildName -like 'amd3dvcache*' })
                if ($regSvcMatches.Count -gt 0) {
                    $hasAmd3dVCacheDriver = $true
                }
            }
        } catch {
            $hasAmd3dVCacheDriver = $false
        }
    }

    $cpuObj = [PSCustomObject]@{
        Vendor                = $cpuVendor
        Name                  = if ([string]::IsNullOrWhiteSpace($cpuName)) { 'Unknown' } else { $cpuName }
        Cores                 = $cpuCores
        LogicalProcessors     = $cpuLogical
        IsIntelHybrid         = $isIntelHybrid
        IsNonHtHybrid         = $isNonHtHybrid
        IsAmdX3d              = $isAmdX3d
        IsAmdX3dDualCcd       = $isAmdX3dDualCcd
        HasAmd3dVCacheDriver  = $hasAmd3dVCacheDriver
    }

    # --- 3. GPU Probe ---
    $gpuItems = [System.Collections.Generic.List[object]]::new()
    $virtualPattern = 'Microsoft Basic|Remote Desktop|VMware|VirtualBox|Citrix|Parsec|Hyper-V|RDPDD'
    $displayClassPattern = '^\{4d36e968-e325-11ce-bfc1-08002be10318\}\\\d{4}$'
    $vendorRankMap = @{ 'NVIDIA' = 4; 'AMD' = 3; 'Qualcomm' = 2; 'Intel' = 1; 'Unknown' = 0 }

    try {
        $rawGpus = @(& $queryCim -ClassName 'Win32_VideoController')
        foreach ($g in $rawGpus) {
            if ($null -eq $g) { continue }
            $gName = if ($null -ne $g.PSObject.Properties['Name'] -and $g.Name) { ([string]$g.Name).Trim() } else { '' }
            $pnpId = if ($null -ne $g.PSObject.Properties['PNPDeviceID'] -and $g.PNPDeviceID) { ([string]$g.PNPDeviceID).Trim() } else { '' }

            if ((-not [string]::IsNullOrWhiteSpace($gName) -and [regex]::IsMatch($gName, $virtualPattern, $rxCI)) -or
                (-not [string]::IsNullOrWhiteSpace($pnpId) -and [regex]::IsMatch($pnpId, '^(ROOT|SWD)\\', $rxCI))) {
                continue
            }

            $pciVendorId = ''
            $gVendor = 'Unknown'
            $venMatch = [regex]::Match($pnpId, 'VEN_([0-9A-Fa-f]{4})', $rxCI)
            if ($venMatch.Success) {
                $pciVendorId = $venMatch.Groups[1].Value.ToUpperInvariant()
                switch ($pciVendorId) {
                    '10DE' { $gVendor = 'NVIDIA' }
                    '1002' { $gVendor = 'AMD' }
                    '1022' { $gVendor = 'AMD' }
                    '8086' { $gVendor = 'Intel' }
                    '5143' { $gVendor = 'Qualcomm' }
                }
            } elseif ([regex]::IsMatch($pnpId, 'QCOM|VEN_QCOM', $rxCI) -or [regex]::IsMatch($gName, 'Qualcomm|Adreno', $rxCI)) {
                $pciVendorId = 'QCOM'
                $gVendor = 'Qualcomm'
            }

            if ($gVendor -eq 'Unknown') {
                $compatText = "$gName $(if ($null -ne $g.PSObject.Properties['AdapterCompatibility']) { $g.AdapterCompatibility })"
                if ([regex]::IsMatch($compatText, '\bNVIDIA\b|GeForce|RTX|GTX|Quadro', $rxCI)) { $gVendor = 'NVIDIA' }
                elseif ([regex]::IsMatch($compatText, '\bAMD\b|\bATI\b|Radeon', $rxCI)) { $gVendor = 'AMD' }
                elseif ([regex]::IsMatch($compatText, '\bIntel\b|Arc|UHD|Iris', $rxCI)) { $gVendor = 'Intel' }
                elseif ([regex]::IsMatch($compatText, 'Qualcomm|Adreno', $rxCI)) { $gVendor = 'Qualcomm' }
            }

            $displayClassKeyPath = $null
            if (-not [string]::IsNullOrWhiteSpace($pnpId)) {
                try {
                    $enumPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$pnpId"
                    $enumProps = Get-ItemProperty -LiteralPath $enumPath -Name 'Driver' -ErrorAction SilentlyContinue
                    if ($null -ne $enumProps -and $null -ne $enumProps.PSObject.Properties['Driver']) {
                        $driverVal = ([string]$enumProps.Driver).Trim()
                        if ([regex]::IsMatch($driverVal, $displayClassPattern, $rxCI)) {
                            $displayClassKeyPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\$driverVal"
                        }
                    }
                } catch {
                    $displayClassKeyPath = $null
                }
            }

            [int64]$dedicatedVram = 0
            if ($null -ne $displayClassKeyPath) {
                try {
                    $classProps = Get-ItemProperty -LiteralPath $displayClassKeyPath -Name 'HardwareInformation.qwMemorySize' -ErrorAction SilentlyContinue
                    if ($null -ne $classProps -and $null -ne $classProps.PSObject.Properties['HardwareInformation.qwMemorySize']) {
                        $rawQw = $classProps.PSObject.Properties['HardwareInformation.qwMemorySize'].Value
                        if ($rawQw -is [byte[]] -and $rawQw.Length -ge 8) {
                            $dedicatedVram = [BitConverter]::ToInt64($rawQw, 0)
                        } elseif ($null -ne $rawQw) {
                            $dedicatedVram = [int64]$rawQw
                        }
                    }
                } catch {
                    $dedicatedVram = 0
                }
            }

            if ($dedicatedVram -le 0 -and $null -ne $g.PSObject.Properties['AdapterRAM'] -and $null -ne $g.AdapterRAM) {
                try {
                    $adapterRam = [int64]$g.AdapterRAM
                    if ($adapterRam -gt 0) {
                        $dedicatedVram = $adapterRam
                    }
                } catch {
                    $dedicatedVram = 0
                }
            }

            $isDiscrete = switch ($gVendor) {
                'NVIDIA' { $true }
                'AMD' {
                    if ([regex]::IsMatch($gName, '^AMD Radeon(\(TM\))? Graphics$', $rxCI) -and $dedicatedVram -gt 0 -and $dedicatedVram -lt 2147483648) { $false }
                    else { $true }
                }
                'Intel' { [regex]::IsMatch($gName, '\bArc\b', $rxCI) }
                'Qualcomm' { $false }
                default { $false }
            }

            $gpuItems.Add([PSCustomObject]@{
                Name                = if ([string]::IsNullOrWhiteSpace($gName)) { 'Unknown' } else { $gName }
                Vendor              = $gVendor
                PciVendorId         = $pciVendorId
                PnpDeviceId         = $pnpId
                DisplayClassKeyPath = $displayClassKeyPath
                DedicatedVramBytes  = $dedicatedVram
                IsDiscrete          = [bool]$isDiscrete
                IsPrimary           = $false
                _VendorRank         = [int]$vendorRankMap[$gVendor]
            })
        }
    } catch {
        Write-Verbose "GPU probe failed: $($_.Exception.Message)"
    }

    $sortedGpus = @($gpuItems | Sort-Object -Property @(
        @{ Expression = { $_.IsDiscrete }; Descending = $true },
        @{ Expression = { $_._VendorRank }; Descending = $true },
        @{ Expression = { $_.DedicatedVramBytes }; Descending = $true }
    ))

    $finalGpus = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $sortedGpus.Count; $i++) {
        $item = $sortedGpus[$i]
        $finalGpus.Add([PSCustomObject]@{
            Name                = $item.Name
            Vendor              = $item.Vendor
            PciVendorId         = $item.PciVendorId
            PnpDeviceId         = $item.PnpDeviceId
            DisplayClassKeyPath = $item.DisplayClassKeyPath
            DedicatedVramBytes  = $item.DedicatedVramBytes
            IsDiscrete          = $item.IsDiscrete
            IsPrimary           = ($i -eq 0)
        })
    }

    # --- 4. Chassis & Power Probe ---
    $chassisTypes = @()
    $hasBattery = $false
    $deviceKind = 'Unknown'
    $oemVendor = 'Unknown'
    $laptopChassis = @(8, 9, 10, 11, 14, 30, 31, 32)
    $desktopChassis = @(3, 4, 5, 6, 7, 12, 13, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 33, 34, 35, 36)

    try {
        $enclosure = & $queryCim -ClassName 'Win32_SystemEnclosure' | Select-Object -First 1
        if ($null -ne $enclosure -and $null -ne $enclosure.PSObject.Properties['ChassisTypes'] -and $null -ne $enclosure.ChassisTypes) {
            $chassisTypes = @($enclosure.ChassisTypes | ForEach-Object { [int]$_ })
        }
    } catch {
        $chassisTypes = @()
    }

    try {
        $batteries = @(& $queryCim -ClassName 'Win32_Battery' | Where-Object {
            if ($null -eq $_) { return $false }
            $bName = if ($null -ne $_.PSObject.Properties['Name']) { [string]$_.Name } else { '' }
            $bDesc = if ($null -ne $_.PSObject.Properties['Description']) { [string]$_.Description } else { '' }
            return (-not [regex]::IsMatch("$bName $bDesc", '\bUPS\b|Uninterruptible|Back-UPS|Smart-UPS', $rxCI))
        })
        if ($batteries.Count -gt 0) {
            $hasBattery = $true
        }
    } catch {
        $hasBattery = $false
    }

    $matchedLaptop = $false
    $matchedDesktop = $false
    foreach ($ct in $chassisTypes) {
        if ($laptopChassis -contains $ct) { $matchedLaptop = $true; break }
        if ($desktopChassis -contains $ct) { $matchedDesktop = $true }
    }
    if ($matchedLaptop) { $deviceKind = 'Laptop' }
    elseif ($matchedDesktop) { $deviceKind = 'Desktop' }
    elseif ($hasBattery) { $deviceKind = 'Laptop' }

    $genericOemPattern = '^(System manufacturer|To Be Filled By O\.?E\.?M\.?|Default string|Not Specified|Unknown)$'
    try {
        if ($null -ne $computerSystem -and $null -ne $computerSystem.PSObject.Properties['Manufacturer']) {
            $csMfg = ([string]$computerSystem.Manufacturer).Trim()
            if (-not [string]::IsNullOrWhiteSpace($csMfg) -and -not [regex]::IsMatch($csMfg, $genericOemPattern, $rxCI)) {
                $oemVendor = $csMfg
            }
        }
        if ($oemVendor -eq 'Unknown') {
            $baseBoard = & $queryCim -ClassName 'Win32_BaseBoard' | Select-Object -First 1
            if ($null -ne $baseBoard -and $null -ne $baseBoard.PSObject.Properties['Manufacturer']) {
                $bbMfg = ([string]$baseBoard.Manufacturer).Trim()
                if (-not [string]::IsNullOrWhiteSpace($bbMfg) -and -not [regex]::IsMatch($bbMfg, $genericOemPattern, $rxCI)) {
                    $oemVendor = $bbMfg
                }
            }
        }
    } catch {
        Write-Verbose "OEM vendor probe failed: $($_.Exception.Message)"
    }

    [Nullable[bool]]$supportsS0 = $null
    [Nullable[bool]]$supportsS3 = $null
    try {
        $powerOut = @(powercfg /a 2>$null)
        $powerText = ($powerOut -join "`n")
        if (-not [string]::IsNullOrWhiteSpace($powerText)) {
            $availSection = ([regex]::Split($powerText, '^.*(?:not available|kullan.{1,2}lam.{1,2}yor|kullanilamiyor).*$', $rxCIM))[0]
            if (-not [string]::IsNullOrWhiteSpace($availSection)) {
                $supportsS3 = [regex]::IsMatch($availSection, '\bS3\b', $rxCIM)
                $supportsS0 = [regex]::IsMatch($availSection, '\bS0\b|Modern\s*Standby|Low Power Idle|D.{1,2}.{1,2}k G.{1,2} Bo.{1,2}ta|Dusuk Guc Bosta', $rxCIM)
            } else {
                $supportsS3 = $false
                $supportsS0 = $false
            }
        }
    } catch {
        $supportsS0 = $null
        $supportsS3 = $null
    }

    $chassisObj = [PSCustomObject]@{
        DeviceKind              = $deviceKind
        ChassisTypes            = [int[]]$chassisTypes
        HasBattery              = $hasBattery
        SupportsS0ModernStandby = $supportsS0
        SupportsS3Sleep         = $supportsS3
        OemVendor               = $oemVendor
    }

    # --- 5. Memory Probe ---
    [double]$totalRamGb = 0
    try {
        $dimms = @(& $queryCim -ClassName 'Win32_PhysicalMemory')
        $dimmSum = [int64]0
        foreach ($d in $dimms) {
            if ($null -ne $d -and $null -ne $d.PSObject.Properties['Capacity'] -and $null -ne $d.Capacity) {
                $dimmSum += [int64]$d.Capacity
            }
        }
        if ($dimmSum -gt 0) {
            $totalRamGb = [math]::Round($dimmSum / 1GB, 2)
        } elseif ($null -ne $computerSystem -and $null -ne $computerSystem.PSObject.Properties['TotalPhysicalMemory'] -and $null -ne $computerSystem.TotalPhysicalMemory) {
            $csMem = [int64]$computerSystem.TotalPhysicalMemory
            if ($csMem -gt 0) {
                $totalRamGb = [math]::Round($csMem / 1GB, 2)
            }
        }
    } catch {
        $totalRamGb = 0
    }

    $memoryObj = [PSCustomObject]@{
        TotalGB = $totalRamGb
    }

    # --- 6. Storage Probe ---
    $hasNvme = $false
    $hasSsd = $false
    $hasHdd = $false
    $diskList = [System.Collections.Generic.List[object]]::new()

    try {
        $physDisks = @(& $queryCim -ClassName 'MSFT_PhysicalDisk' -Namespace 'root\Microsoft\Windows\Storage')
        foreach ($pd in $physDisks) {
            if ($null -eq $pd) { continue }
            $busVal = [string]$pd.BusType
            $mediaVal = [string]$pd.MediaType
            $sizeVal = if ($null -ne $pd.PSObject.Properties['Size'] -and $null -ne $pd.Size) { [math]::Round(([int64]$pd.Size) / 1GB, 2) } else { 0 }

            $busLabel = switch ($busVal) {
                '17' { 'NVMe' }
                '11' { 'SATA' }
                '7'  { 'USB' }
                '8'  { 'RAID' }
                default { $busVal }
            }
            $mediaLabel = switch ($mediaVal) {
                '4' { 'SSD' }
                '3' { 'HDD' }
                '5' { 'SCM' }
                default { $mediaVal }
            }

            if ($busLabel -eq 'NVMe') {
                $hasNvme = $true
                $hasSsd = $true
            }
            if ($mediaLabel -eq 'SSD') { $hasSsd = $true }
            if ($mediaLabel -eq 'HDD') { $hasHdd = $true }

            $diskList.Add([PSCustomObject]@{
                FriendlyName = if ($pd.FriendlyName) { ([string]$pd.FriendlyName).Trim() } else { 'Disk' }
                BusType      = $busLabel
                MediaType    = $mediaLabel
                SizeGB       = $sizeVal
            })
        }
    } catch {
        Write-Verbose "MSFT_PhysicalDisk probe failed: $($_.Exception.Message)"
    }

    if ($diskList.Count -eq 0) {
        try {
            $winDisks = @(& $queryCim -ClassName 'Win32_DiskDrive')
            foreach ($wd in $winDisks) {
                if ($null -eq $wd) { continue }
                $iface = [string]$wd.InterfaceType
                $model = [string]$wd.Model
                $mType = [string]$wd.MediaType
                $sizeVal = if ($null -ne $wd.PSObject.Properties['Size'] -and $null -ne $wd.Size) { [math]::Round(([int64]$wd.Size) / 1GB, 2) } else { 0 }

                $busLabel = if ([regex]::IsMatch($model, 'NVMe', $rxCI) -or [regex]::IsMatch($iface, 'NVMe', $rxCI)) { 'NVMe' } else { $iface }
                $mediaLabel = if ($busLabel -eq 'NVMe' -or [regex]::IsMatch($model, 'SSD', $rxCI)) { 'SSD' } elseif ([regex]::IsMatch($mType, 'Fixed hard disk', $rxCI)) { 'Unknown' } else { 'Unknown' }

                if ($busLabel -eq 'NVMe') {
                    $hasNvme = $true
                    $hasSsd = $true
                } elseif ($mediaLabel -eq 'SSD') {
                    $hasSsd = $true
                }

                $diskList.Add([PSCustomObject]@{
                    FriendlyName = if (-not [string]::IsNullOrWhiteSpace($model)) { $model.Trim() } else { 'Disk' }
                    BusType      = $busLabel
                    MediaType    = $mediaLabel
                    SizeGB       = $sizeVal
                })
            }
        } catch {
            Write-Verbose "Win32_DiskDrive fallback probe failed: $($_.Exception.Message)"
        }
    }

    $storageObj = [PSCustomObject]@{
        HasNVMe = $hasNvme
        HasSSD  = $hasSsd
        HasHDD  = $hasHdd
        Disks   = $diskList.ToArray()
    }

    # --- 7. PowerShell Runtime Probe ---
    $isAdmin = $false
    try {
        $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
        $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        $isAdmin = $false
    }

    $runtimeEdition = if ($PSVersionTable.PSEdition) { [string]$PSVersionTable.PSEdition } else { 'Desktop' }
    $psObj = [PSCustomObject]@{
        Edition = $runtimeEdition
        Version = [string]$PSVersionTable.PSVersion
        IsAdmin = $isAdmin
    }

    $profileObj = [PSCustomObject]@{
        OS         = $osObj
        CPU        = $cpuObj
        GPUs       = $finalGpus.ToArray()
        Chassis    = $chassisObj
        Memory     = $memoryObj
        Storage    = $storageObj
        PowerShell = $psObj
    }

    if ($hasSync) {
        $sync['KaanSystemProfileCache'] = $profileObj
    } else {
        $script:KaanSystemProfileCache = $profileObj
    }

    return $profileObj
}
