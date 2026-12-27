function Get-KaanCachedCimInstance {
    <#
    .SYNOPSIS
        Session-scoped memoized CIM instance query helper.
    .DESCRIPTION
        Queries and caches CIM instances (such as Win32_Processor, Win32_VideoController,
        Win32_PhysicalMemory, Win32_OperatingSystem) in a session-scoped synchronized
        dictionary to avoid redundant and expensive WMI/CIM enumerations across tool
        tabs and diagnostic sweeps.
    .PARAMETER ClassName
        The WMI/CIM class name (e.g. 'Win32_Processor', 'Win32_OperatingSystem').
    .PARAMETER Namespace
        The CIM namespace. Defaults to 'root\cimv2'.
    .PARAMETER Filter
        An optional WQL filter expression.
    .PARAMETER Refresh
        Forces re-querying the CIM provider, updating the cached entry.
    .PARAMETER ErrorAction
        ErrorAction preference for CIM queries. Defaults to SilentlyContinue.
    .EXAMPLE
        $cpu = Get-KaanCachedCimInstance -ClassName 'Win32_Processor'
    .EXAMPLE
        $os = Get-KaanCachedCimInstance -ClassName 'Win32_OperatingSystem' -Refresh
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [AllowEmptyString()]
        [AllowNull()]
        [string]$ClassName,

        [Parameter(Mandatory = $false)]
        [string]$Namespace = 'root\cimv2',

        [Parameter(Mandatory = $false)]
        [string]$Filter = '',

        [Parameter(Mandatory = $false)]
        [string[]]$Property = @(),

        [Parameter(Mandatory = $false)]
        [Alias('Force')]
        [switch]$Refresh
    )

    if ([string]::IsNullOrWhiteSpace($ClassName)) {
        return $null
    }

    # Normalize namespace, class, filter
    $ns = if ([string]::IsNullOrWhiteSpace($Namespace)) { 'root\cimv2' } else { $Namespace.Trim() }
    $cls = $ClassName.Trim()
    $flt = if ([string]::IsNullOrWhiteSpace($Filter)) { '' } else { $Filter.Trim() }

    # Resolve thread-safe session cache container (prefer shared $sync across runspaces, fallback to $script:KaanCimCache)
    $hasSync = $false
    try {
        if ((Test-Path variable:sync) -and ($null -ne $sync) -and ($sync -is [System.Collections.IDictionary])) {
            $hasSync = $true
        }
    }
    catch {
        $hasSync = $false
    }

    $cimCache = if ($hasSync) {
        if ($null -eq $sync.KaanCimCache -or -not ($sync.KaanCimCache -is [System.Collections.IDictionary])) {
            $sync.KaanCimCache = [System.Collections.Hashtable]::Synchronized(@{})
        }
        $script:KaanCimCache = $sync.KaanCimCache
        $sync.KaanCimCache
    }
    else {
        if ($null -eq $script:KaanCimCache) {
            $script:KaanCimCache = [System.Collections.Hashtable]::Synchronized(@{})
        }
        $script:KaanCimCache
    }

    $propList = @($Property | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { $_.Trim() })
    $propKey = if ($propList.Count -gt 0) { ($propList | Sort-Object | ForEach-Object { $_.ToLowerInvariant() }) -join ',' } else { '' }
    $cacheKey = "$($ns.ToLowerInvariant()):$($cls.ToLowerInvariant()):$($flt.ToLowerInvariant()):$propKey"

    if (-not $Refresh -and $cimCache.ContainsKey($cacheKey)) {
        return $cimCache[$cacheKey]
    }

    try {
        $params = @{
            Namespace   = $ns
            ClassName   = $cls
            ErrorAction = if ($PSBoundParameters.ContainsKey('ErrorAction')) { $PSBoundParameters['ErrorAction'] } else { [System.Management.Automation.ActionPreference]::SilentlyContinue }
        }
        if (-not [string]::IsNullOrWhiteSpace($flt)) {
            $params['Filter'] = $flt
        }
        if ($propList.Count -gt 0) {
            $params['Property'] = $propList
        }

        $result = @(Get-CimInstance @params)
        $cimCache[$cacheKey] = $result
        return $result
    }
    catch {
        $ea = if ($PSBoundParameters.ContainsKey('ErrorAction')) { $PSBoundParameters['ErrorAction'] } else { $ErrorActionPreference }
        if ($ea -in 'Stop', [System.Management.Automation.ActionPreference]::Stop) {
            throw
        }
        return $null
    }
}
