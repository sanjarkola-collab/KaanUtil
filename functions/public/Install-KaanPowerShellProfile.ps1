function Install-KaanPowerShellProfile {
    <#
    .SYNOPSIS
        KaanUtil gelismis PowerShell profilini (assets\KaanProfile.ps1) PowerShell 7 ve Windows PowerShell profillerine yukler.
    .DESCRIPTION
        KaanUtil ile birlikte gelen optimize edilmis KaanProfile.ps1 dosyasini PowerShell 7 ($PROFILE)
        ve Windows PowerShell 5.1 profillerine guvenli sekilde yukler. Mevcut profilleri .bak uzantisiyla yedekler.
    .EXAMPLE
        Install-KaanPowerShellProfile
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    return Invoke-WinUtilInstallPSProfile -DryRun:$DryRun
}
