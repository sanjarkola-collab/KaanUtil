function Disable-KaanOsTelemetry {
    <#
    .SYNOPSIS
        Windows Telemetri ve Veri Toplama (DiagTrack, dmwappushservice) servislerini kapatir.
    .DESCRIPTION
        Sistem seviyesindeki OS telemetri servislerini devre disi birakir ve Kernel seviyesi veri toplayicilarini engeller.
    #>
    [CmdletBinding()]
    param (
        [switch]$Undo
    )
    process {
        if ($Undo) {
            Set-WinUtilService -Name "DiagTrack" -StartupType "Automatic"
            Set-WinUtilService -Name "dmwappushservice" -StartupType "Manual"
            Set-WinUtilRegistry -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" -Name "AllowTelemetry" -Type "DWord" -Value 3
            Write-KaanUiLog -Level "INFO" -Component "Telemetry" -Message "Windows OS Telemetrisi standart duzeye getirildi (Geri alindi)."
        } else {
            Set-WinUtilService -Name "DiagTrack" -StartupType "Disabled"
            Set-WinUtilService -Name "dmwappushservice" -StartupType "Disabled"
            Set-WinUtilRegistry -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" -Name "AllowTelemetry" -Type "DWord" -Value 0
            Write-KaanUiLog -Level "SUCCESS" -Component "Telemetry" -Message "Windows OS Telemetrisi guvenli sekilde engellendi."
        }
    }
}
