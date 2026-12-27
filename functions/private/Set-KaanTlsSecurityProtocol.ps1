function Set-KaanTlsSecurityProtocol {
    <#
    .SYNOPSIS
        Enables TLS 1.2 (and TLS 1.3 when supported by the runtime) for .NET web requests.
    .DESCRIPTION
        Windows PowerShell 5.1 can default to legacy SSL/TLS protocols rejected by GitHub,
        PowerShell Gallery, Chocolatey, Scoop, and WinGet endpoints. Bitwise-ORs Tls12 and
        Tls13 (when available in System.Net.SecurityProtocolType) without dropping existing flags.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()

    try {
        $protocol = [System.Net.ServicePointManager]::SecurityProtocol -bor [System.Net.SecurityProtocolType]::Tls12
        if ([System.Enum]::GetNames([System.Net.SecurityProtocolType]) -contains 'Tls13') {
            $protocol = $protocol -bor [System.Net.SecurityProtocolType]::Tls13
        }
        [System.Net.ServicePointManager]::SecurityProtocol = $protocol
    } catch {
        Write-Verbose "TLS 1.2/1.3 protokol ayari uygulanamadi: $($_.Exception.Message)"
    }
}
