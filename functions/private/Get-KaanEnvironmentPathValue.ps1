function Get-KaanEnvironmentPathValue {
    <#
    .SYNOPSIS
        Reads the raw unexpanded User or Machine PATH registry string along with its RegistryValueKind.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('User', 'Machine')]
        [string]$Scope
    )

    $baseKey = if ($Scope -eq 'User') {
        [Microsoft.Win32.Registry]::CurrentUser
    } else {
        [Microsoft.Win32.Registry]::LocalMachine
    }
    $subPath = if ($Scope -eq 'User') {
        'Environment'
    } else {
        'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    }

    $rk = $baseKey.OpenSubKey($subPath, $false)
    if ($null -eq $rk) { return $null }
    try {
        $rawObj = $rk.GetValue('Path', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($null -eq $rawObj) { return $null }
        $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString
        try {
            $kind = $rk.GetValueKind('Path')
        } catch {
            $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString
        }
        return [pscustomobject]@{
            Scope     = $Scope
            Value     = [string]$rawObj
            ValueKind = $kind
        }
    } finally {
        $rk.Dispose()
    }
}
