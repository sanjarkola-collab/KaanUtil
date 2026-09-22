function Test-KaanAdminElevation {
    <#
    .SYNOPSIS
        Geçerli PowerShell oturumunun Yönetici (Administrator) yetkilerine sahip olup olmadığını doğrular.
    #>
    [CmdletBinding()]
    param()

    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}
