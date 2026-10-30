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

    # Thread-safe session cache initialization
    if ($null -eq $script:KaanCimCache) {
        $script:KaanCimCache = [System.Collections.Hashtable]::Synchronized(@{})
    }

    $cacheKey = "$($ns.ToLowerInvariant()):$($cls.ToLowerInvariant()):$($flt.ToLowerInvariant())"

    if (-not $Refresh -and $script:KaanCimCache.ContainsKey($cacheKey)) {
        return , $script:KaanCimCache[$cacheKey]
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

        $result = @(Get-CimInstance @params)
        $script:KaanCimCache[$cacheKey] = $result
        return , $result
    }
    catch {
        return $null
    }
}
