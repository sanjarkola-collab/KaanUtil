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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][AllowEmptyString()][string]$Name
    )

    $hiveMatch = [regex]::Match($Path, '^(?:Microsoft\.PowerShell\.Core\\Registry::)?(?:(?<hive>HKLM|HKCU):\\|HKEY_USERS\\(?<sid>S-1-5-[0-9-]+)\\)(?<subKey>.+)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
    if (-not $hiveMatch.Success) {
        throw "Desteklenmeyen kayit defteri yolu: $Path"
    }
    $subKey = $hiveMatch.Groups['subKey'].Value.TrimEnd('\')
    if ($hiveMatch.Groups['sid'].Success) {
        $baseKey = [Microsoft.Win32.Registry]::Users
        $subKey = $hiveMatch.Groups['sid'].Value + '\' + $subKey
    } else {
        $baseKey = if ([string]::Equals($hiveMatch.Groups['hive'].Value, 'HKLM', [StringComparison]::OrdinalIgnoreCase)) { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
    }

    $key = $baseKey.OpenSubKey($subKey, $true)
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
