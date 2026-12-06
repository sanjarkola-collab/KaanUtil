function Get-KaanOsBuildInfo {
    <#
    .SYNOPSIS
        Returns current Windows OS build and edition metadata for compatibility filtering.
    .PARAMETER BuildNumber
        Optional build number override for testing or simulation.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Nullable[int]]$BuildNumber = $null
    )

    $displayVersion = ""
    $productName = ""
    $ubr = 0
    $regBuild = 0

    try {
        $cvPath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
        if (Test-Path -LiteralPath $cvPath) {
            $props = Get-ItemProperty -LiteralPath $cvPath -ErrorAction SilentlyContinue
            if ($null -ne $props) {
                if ($null -ne $props.PSObject.Properties['CurrentBuildNumber']) {
                    [void][int]::TryParse([string]$props.CurrentBuildNumber, [ref]$regBuild)
                }
                if ($null -ne $props.PSObject.Properties['DisplayVersion']) {
                    $displayVersion = [string]$props.DisplayVersion
                }
                if ($null -ne $props.PSObject.Properties['ProductName']) {
                    $productName = [string]$props.ProductName
                }
                if ($null -ne $props.PSObject.Properties['UBR']) {
                    [void][int]::TryParse([string]$props.UBR, [ref]$ubr)
                }
            }
        }
    } catch {
        Write-Verbose "CurrentVersion registry okunamadi: $($_.Exception.Message)"
    }

    $resolvedBuild = if ($null -ne $BuildNumber) {
        [int]$BuildNumber
    } elseif ($regBuild -gt 0) {
        $regBuild
    } else {
        [int][Environment]::OSVersion.Version.Build
    }

    $isWin11 = ($resolvedBuild -ge 22000)
    $majorVersion = if ($isWin11) { 11 } else { 10 }

    return [PSCustomObject]@{
        Build          = $resolvedBuild
        UBR            = $ubr
        IsWin11        = $isWin11
        MajorVersion   = $majorVersion
        DisplayVersion = $displayVersion
        ProductName    = $productName
    }
}

function Test-KaanTweakOsCompatibility {
    <#
    .SYNOPSIS
        Checks whether a declarative tweak entry is compatible with the current Windows build and hardware/OS profile.
    .PARAMETER TweakEntry
        The tweak configuration object from tweaks.json or crysistweaks.json.
    .PARAMETER TweakKey
        Optional tweak identifier for diagnostic messages.
    .PARAMETER BuildNumber
        Optional build number override for testing.
    .PARAMETER SystemProfile
        Optional Get-KaanSystemProfile object for hardware/OS condition evaluation.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        $TweakEntry,

        [string]$TweakKey = "",

        [Nullable[int]]$BuildNumber = $null,

        [PSObject]$SystemProfile = $null
    )

    $resolvedProfile = $SystemProfile
    if ($null -eq $resolvedProfile -and (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue)) {
        try {
            $resolvedProfile = Get-KaanSystemProfile
        } catch {
            $resolvedProfile = $null
        }
    }

    $currentBuild = 0
    if ($null -ne $BuildNumber) {
        $currentBuild = [int]$BuildNumber
    } elseif ($null -ne $resolvedProfile -and $null -ne $resolvedProfile.OS -and [int]$resolvedProfile.OS.BuildNumber -gt 0) {
        $currentBuild = [int]$resolvedProfile.OS.BuildNumber
    } else {
        $osInfo = Get-KaanOsBuildInfo -BuildNumber $BuildNumber
        $currentBuild = [int]$osInfo.Build
    }

    $getProp = {
        param($Obj, [string]$Name)
        if ($null -eq $Obj) { return $null }
        if ($Obj -is [System.Collections.IDictionary]) {
            if ($Obj.Contains($Name)) { return $Obj[$Name] }
            return $null
        }
        $p = $Obj.PSObject.Properties[$Name]
        if ($null -ne $p) { return $p.Value }
        return $null
    }

    $minBuild = $null
    $maxBuild = $null
    $rawMin = & $getProp $TweakEntry 'MinBuild'
    if ($null -ne $rawMin) {
        $parsedMin = 0
        if ([int]::TryParse([string]$rawMin, [ref]$parsedMin)) {
            $minBuild = $parsedMin
        }
    }

    $rawMax = & $getProp $TweakEntry 'MaxBuild'
    if ($null -ne $rawMax) {
        $parsedMax = 0
        if ([int]::TryParse([string]$rawMax, [ref]$parsedMax)) {
            $maxBuild = $parsedMax
        }
    }

    $compatible = $true
    $blockCode = ""
    $reason = ""

    if ($null -ne $minBuild -and $currentBuild -lt $minBuild) {
        $compatible = $false
        $blockCode = 'OS_MIN_BUILD'
        $minLabel = if ($minBuild -ge 22000) { "Windows 11 (Build $minBuild+)" } else { "Build $minBuild+" }
        $reason = "Bu ayar en az $minLabel gerektirir (mevcut Build: $currentBuild)."
    } elseif ($null -ne $maxBuild -and $currentBuild -gt $maxBuild) {
        $compatible = $false
        $blockCode = 'OS_MAX_BUILD'
        $reason = "Bu ayar en fazla Build $maxBuild surumunu destekler (mevcut Build: $currentBuild)."
    }

    # Edition checks (SupportedEditions / ExcludedEditions)
    $editionCategory = if ($null -ne $resolvedProfile -and $null -ne $resolvedProfile.OS -and $resolvedProfile.OS.PSObject.Properties['EditionCategory']) {
        [string]$resolvedProfile.OS.EditionCategory
    } else {
        ''
    }

    if ($compatible) {
        $supportedEditions = @(& $getProp $TweakEntry 'SupportedEditions' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        if ($supportedEditions.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($editionCategory) -and $editionCategory -ne 'Unknown') {
            $matchedEdition = $false
            foreach ($se in $supportedEditions) {
                if ([string]::Equals(([string]$se).Trim(), $editionCategory, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $matchedEdition = $true
                    break
                }
            }
            if (-not $matchedEdition) {
                $compatible = $false
                $blockCode = 'OS_EDITION_UNSUPPORTED'
                $reason = "Bu ayar yalnizca $($supportedEditions -join ', ') surumlerini destekler (mevcut: $editionCategory)."
            }
        }
    }

    if ($compatible) {
        $excludedEditions = @(& $getProp $TweakEntry 'ExcludedEditions' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        if ($excludedEditions.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($editionCategory) -and $editionCategory -ne 'Unknown') {
            foreach ($ee in $excludedEditions) {
                if ([string]::Equals(([string]$ee).Trim(), $editionCategory, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $compatible = $false
                    $blockCode = 'OS_EDITION_EXCLUDED'
                    $reason = "Bu ayar $editionCategory surumunde desteklenmez."
                    break
                }
            }
        }
    }

    # Chassis check (RequiredChassis)
    if ($compatible) {
        $requiredChassis = @(& $getProp $TweakEntry 'RequiredChassis' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        $deviceKind = if ($null -ne $resolvedProfile -and $null -ne $resolvedProfile.Chassis -and $resolvedProfile.Chassis.PSObject.Properties['DeviceKind']) {
            [string]$resolvedProfile.Chassis.DeviceKind
        } else {
            ''
        }
        if ($requiredChassis.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($deviceKind) -and $deviceKind -ne 'Unknown') {
            $matchedChassis = $false
            foreach ($rc in $requiredChassis) {
                if ([string]::Equals(([string]$rc).Trim(), $deviceKind, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $matchedChassis = $true
                    break
                }
            }
            if (-not $matchedChassis) {
                $compatible = $false
                $blockCode = 'CHASSIS_MISMATCH'
                $reason = "Bu ayar yalnizca $($requiredChassis -join ', ') cihazlar icindir (mevcut: $deviceKind)."
            }
        }
    }

    # CPU vendor check (RequiredCpuVendors — vendor-specific target blocks when vendor is missing/Unknown)
    if ($compatible) {
        $requiredCpuVendors = @(& $getProp $TweakEntry 'RequiredCpuVendors' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        if ($requiredCpuVendors.Count -gt 0 -and $null -ne $resolvedProfile) {
            $cpuVendor = if ($null -ne $resolvedProfile.CPU -and $resolvedProfile.CPU.PSObject.Properties['Vendor']) {
                [string]$resolvedProfile.CPU.Vendor
            } else {
                ''
            }
            $matchedCpu = $false
            if (-not [string]::IsNullOrWhiteSpace($cpuVendor) -and $cpuVendor -ne 'Unknown') {
                foreach ($rcv in $requiredCpuVendors) {
                    if ([string]::Equals(([string]$rcv).Trim(), $cpuVendor, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $matchedCpu = $true
                        break
                    }
                }
            }
            if (-not $matchedCpu) {
                $compatible = $false
                $blockCode = 'CPU_VENDOR_MISMATCH'
                $dispCpu = if ([string]::IsNullOrWhiteSpace($cpuVendor)) { 'Unknown' } else { $cpuVendor }
                $reason = "Bu ayar yalnizca $($requiredCpuVendors -join ', ') islemcileri destekler (mevcut: $dispCpu)."
            }
        }
    }

    # GPU vendor check (RequiredGpuVendors — vendor-specific target blocks when target GPU is missing/Unknown)
    if ($compatible) {
        $requiredGpuVendors = @(& $getProp $TweakEntry 'RequiredGpuVendors' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        if ($requiredGpuVendors.Count -gt 0 -and $null -ne $resolvedProfile) {
            $knownGpuVendors = if ($null -ne $resolvedProfile.PSObject.Properties['GPUs'] -and $null -ne $resolvedProfile.GPUs) {
                @($resolvedProfile.GPUs | Where-Object {
                    $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_.Vendor) -and $_.Vendor -ne 'Unknown'
                } | ForEach-Object { [string]$_.Vendor })
            } else {
                @()
            }

            $matchedGpu = $false
            foreach ($rgv in $requiredGpuVendors) {
                foreach ($kgv in $knownGpuVendors) {
                    if ([string]::Equals(([string]$rgv).Trim(), $kgv, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $matchedGpu = $true
                        break
                    }
                }
                if ($matchedGpu) { break }
            }
            if (-not $matchedGpu) {
                $compatible = $false
                $blockCode = 'GPU_VENDOR_MISMATCH'
                $dispGpus = if ($knownGpuVendors.Count -gt 0) { $knownGpuVendors -join ', ' } else { 'Unknown' }
                $reason = "Bu ayar yalnizca $($requiredGpuVendors -join ', ') ekran karti gerektirir (mevcut: $dispGpus)."
            }
        }
    }

    # Excluded CPU traits (AmdX3dDualCcd, NonHtHybrid, IntelHybrid, AmdX3d)
    if ($compatible) {
        $excludedTraits = @(& $getProp $TweakEntry 'ExcludedCpuTraits' | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        if ($excludedTraits.Count -gt 0 -and $null -ne $resolvedProfile -and $null -ne $resolvedProfile.CPU) {
            foreach ($trait in $excludedTraits) {
                $tName = ([string]$trait).Trim()
                $hasTrait = switch ($tName.ToLowerInvariant()) {
                    'amdx3ddualccd' { [bool]$resolvedProfile.CPU.IsAmdX3dDualCcd }
                    'nonhthybrid'   { [bool]$resolvedProfile.CPU.IsNonHtHybrid }
                    'intelhybrid'   { [bool]$resolvedProfile.CPU.IsIntelHybrid }
                    'amdx3d'        { [bool]$resolvedProfile.CPU.IsAmdX3d }
                    default         { $false }
                }
                if ($hasTrait) {
                    $compatible = $false
                    $blockCode = 'CPU_TRAIT_EXCLUDED'
                    $reason = "Bu ayar mevcut islemci mimarisi ($tName) ile uyumsuzdur."
                    break
                }
            }
        }
    }

    # MaxRamGB check
    if ($compatible) {
        $rawMaxRam = & $getProp $TweakEntry 'MaxRamGB'
        if ($null -ne $rawMaxRam) {
            [double]$maxRamVal = 0
            if ([double]::TryParse([string]$rawMaxRam, [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$maxRamVal) -and $maxRamVal -gt 0) {
                $currentRam = if ($null -ne $resolvedProfile -and $null -ne $resolvedProfile.Memory -and $null -ne $resolvedProfile.Memory.TotalGB) {
                    [double]$resolvedProfile.Memory.TotalGB
                } else {
                    0
                }
                if ($currentRam -gt 0 -and $currentRam -gt $maxRamVal) {
                    $compatible = $false
                    $blockCode = 'RAM_EXCEEDS_MAX'
                    $reason = "Bu ayar en fazla $maxRamVal GB RAM sistemler icindir (mevcut: $currentRam GB)."
                }
            }
        }
    }

    # Sleep state checks (RequiresS3 / RequiresS0)
    if ($compatible) {
        $requiresS3 = & $getProp $TweakEntry 'RequiresS3'
        if ($requiresS3 -eq $true -and $null -ne $resolvedProfile -and $null -ne $resolvedProfile.Chassis -and $null -ne $resolvedProfile.Chassis.SupportsS3Sleep) {
            if ($resolvedProfile.Chassis.SupportsS3Sleep -eq $false) {
                $compatible = $false
                $blockCode = 'S3_NOT_SUPPORTED'
                $reason = "Bu ayar S3 uyku destegi gerektirir (sistem yalnizca Modern Standby S0 destekliyor)."
            }
        }
    }

    if ($compatible) {
        $requiresS0 = & $getProp $TweakEntry 'RequiresS0'
        if ($requiresS0 -eq $true -and $null -ne $resolvedProfile -and $null -ne $resolvedProfile.Chassis -and $null -ne $resolvedProfile.Chassis.SupportsS0ModernStandby) {
            if ($resolvedProfile.Chassis.SupportsS0ModernStandby -eq $false) {
                $compatible = $false
                $blockCode = 'S0_NOT_SUPPORTED'
                $reason = "Bu ayar Modern Standby (S0) destegi gerektirir."
            }
        }
    }

    return [PSCustomObject]@{
        TweakKey           = $TweakKey
        Compatible         = $compatible
        IsCompatible       = $compatible
        IsConditionBlocked = (-not $compatible)
        BlockCode          = $blockCode
        CurrentBuild       = $currentBuild
        MinBuild           = $minBuild
        MaxBuild           = $maxBuild
        Reason             = $reason
    }
}
