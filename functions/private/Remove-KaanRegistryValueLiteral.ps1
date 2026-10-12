function Remove-KaanRegistryValueLiteral {
    <#
    .SYNOPSIS
        Removes exactly one registry value, taking its name literally.

    .DESCRIPTION
        Get-ItemProperty and Remove-ItemProperty read the value name as a wildcard pattern, even
        with -LiteralPath (that only covers the key). For a value named '*', which
        ModuleLogging\ModuleNames uses for "every module", the presence test matched any value
        and the removal deleted every value of the key. This goes through the registry API, so
        only the named value is touched. A key or value that is already gone counts as removed.

    .PARAMETER Path
        The key, as HKLM:\... or HKCU:\...

    .PARAMETER Name
        The value name, taken literally.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name
    )

    $hiveMatch = [regex]::Match($Path, '^(?i)(?<hive>HKLM|HKCU):\\(?<subKey>.+)$')
    if (-not $hiveMatch.Success) {
        throw "Desteklenmeyen kayit defteri yolu: $Path"
    }
    $baseKey = if ($hiveMatch.Groups['hive'].Value -ieq 'HKLM') { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }

    $key = $baseKey.OpenSubKey($hiveMatch.Groups['subKey'].Value.TrimEnd('\'), $true)
    if ($null -eq $key) {
        return
    }
    try {
        $key.DeleteValue($Name, $false)
        if (@($key.GetValueNames() | Where-Object { [string]::Equals($_, $Name, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) {
            throw "Registry degeri silinemedi: $Path\$Name"
        }
    } finally {
        $key.Dispose()
    }
}
