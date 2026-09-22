function Get-KaanSysmonStatus {
    <#
    .SYNOPSIS
        Sistemdeki Sysmon (System Monitor) servis ve sürücü durumunu sorgular.
    .OUTPUTS
        [pscustomobject] Sysmon durum bilgileri
    #>
    [CmdletBinding()]
    param()

    $service = Get-Service -Name "Sysmon", "Sysmon64" -ErrorAction SilentlyContinue | Select-Object -First 1
    $isInstalled = ($null -ne $service)
    $isRunning = ($service -and $service.Status -eq "Running")

    $driver = Get-CimInstance Win32_SystemDriver -Filter "Name='SysmonDrv'" -ErrorAction SilentlyContinue
    $driverRunning = ($driver -and $driver.State -eq "Running")

    return [pscustomobject]@{
        Installed    = $isInstalled
        Running      = $isRunning
        ServiceName  = if ($service) { $service.Name } else { $null }
        DriverLoaded = $driverRunning
    }
}
