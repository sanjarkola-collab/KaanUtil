function Set-KaanEnvironmentPathValue {
    <#
    .SYNOPSIS
        Writes User or Machine PATH directly to the Registry preserving REG_EXPAND_SZ (ExpandString)
        and broadcasts WM_SETTINGCHANGE so running Explorer/shells pick up the update.
    .DESCRIPTION
        [Environment]::SetEnvironmentVariable('Path', ..., Target) unconditionally writes REG_SZ (String)
        in .NET Framework and .NET, which breaks %SystemRoot% and %USERPROFILE% expansion on Windows.
        This helper preserves ExpandString whenever the original value was ExpandString or the new
        value contains '%' tokens.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('User', 'Machine')]
        [string]$Scope,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Value,

        [Microsoft.Win32.RegistryValueKind]$ValueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString,

        [string]$SubKeyPath,

        [switch]$SkipBroadcast
    )

    $effectiveKind = if ($ValueKind -eq [Microsoft.Win32.RegistryValueKind]::ExpandString -or $Value.Contains('%')) {
        [Microsoft.Win32.RegistryValueKind]::ExpandString
    } else {
        [Microsoft.Win32.RegistryValueKind]::String
    }

    if (-not $PSCmdlet.ShouldProcess("$Scope PATH ($effectiveKind)", "Registry Path degerini guncelle")) {
        return $false
    }

    $baseKey = if ($Scope -eq 'User') {
        [Microsoft.Win32.Registry]::CurrentUser
    } else {
        [Microsoft.Win32.Registry]::LocalMachine
    }
    $subPath = if (-not [string]::IsNullOrWhiteSpace($SubKeyPath)) {
        $SubKeyPath
    } elseif ($Scope -eq 'User') {
        'Environment'
    } else {
        'SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    }

    $rk = $baseKey.OpenSubKey($subPath, $true)
    if ($null -eq $rk) {
        throw "Registry environment key could not be opened for writing: $Scope\$subPath"
    }
    try {
        $rk.SetValue('Path', $Value, $effectiveKind)
    } finally {
        $rk.Dispose()
    }

    if (-not $SkipBroadcast) {
        try {
            if (-not ('KaanEnvBroadcast' -as [type])) {
                Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class KaanEnvBroadcast {
    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = false)]
    public static extern IntPtr SendMessageTimeoutW(
        IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam,
        uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
}
"@ -ErrorAction SilentlyContinue
            }
            if ('KaanEnvBroadcast' -as [type]) {
                $outRes = [UIntPtr]::Zero
                $null = [KaanEnvBroadcast]::SendMessageTimeoutW([IntPtr]0xFFFF, 0x001A, [UIntPtr]::Zero, 'Environment', 0x0002, 5000, [ref]$outRes)
            }
        } catch {
            Write-Verbose "WM_SETTINGCHANGE broadcast skipped: $($_.Exception.Message)"
        }
    }

    return $true
}
