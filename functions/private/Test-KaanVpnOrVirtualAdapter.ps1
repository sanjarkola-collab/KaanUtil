function Test-KaanVpnOrVirtualAdapter {
    <#
    .SYNOPSIS
        Determines whether a network adapter is a VPN, tunnel, or virtual adapter.
    .DESCRIPTION
        Uses culture-invariant case-insensitive regex matching so Turkish tr-TR locale
        casing never misses WireGuard/Wintun/Virtual adapters.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [object]$Adapter
    )

    if ($null -eq $Adapter) { return $false }

    if ($Adapter.PSObject.Properties['Virtual'] -and $Adapter.Virtual -eq $true) {
        return $true
    }

    $pattern = 'ProtonVPN|wgproton|WireGuard|Wintun|TAP-Windows|OpenVPN|NordLynx|Mullvad|Tailscale|ZeroTier|Hyper-V|vEthernet|\bVirtual\b|VirtualBox|VMware|Npcap|Loopback|Container|\bWSL\b'
    $options = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant

    $name = if ($Adapter.PSObject.Properties['Name']) { [string]$Adapter.Name } else { '' }
    $desc = if ($Adapter.PSObject.Properties['InterfaceDescription']) { [string]$Adapter.InterfaceDescription } else { '' }

    if (-not [string]::IsNullOrWhiteSpace($name) -and [System.Text.RegularExpressions.Regex]::IsMatch($name, $pattern, $options)) {
        return $true
    }
    if (-not [string]::IsNullOrWhiteSpace($desc) -and [System.Text.RegularExpressions.Regex]::IsMatch($desc, $pattern, $options)) {
        return $true
    }

    return $false
}
