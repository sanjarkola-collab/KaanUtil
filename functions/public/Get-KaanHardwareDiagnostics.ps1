function Get-KaanHardwareDiagnostics {
    <#
    .SYNOPSIS
        Donanim durumunu ozetler (CPU, GPU, RAM, Sistem Surucusu).
    .DESCRIPTION
        CIM kullanir; her sorgu null-guvenlidir. SMART ve gecikme metrikleri
        ayri fonksiyonlardadir (Get-KaanHardwareLatencyMetrics, Invoke-KaanSystemDoctor).
    .OUTPUTS
        [PSCustomObject]
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param()

    try {
        $cpu = Get-KaanCachedCimInstance -ClassName 'Win32_Processor' -ErrorAction SilentlyContinue | Select-Object -First 1
        $controllers = @(Get-KaanCachedCimInstance -ClassName 'Win32_VideoController' -ErrorAction SilentlyContinue)
        $gpu = $controllers | Where-Object { $_.Availability -in 3, 8 -or $_.Status -eq 'OK' } | Select-Object -First 1
        if (-not $gpu -and $controllers.Count -gt 0) {
            $gpu = $controllers[0]
        }
        $ram = Get-KaanCachedCimInstance -ClassName 'Win32_PhysicalMemory' -ErrorAction SilentlyContinue |
               Measure-Object -Property Capacity -Sum
        $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue | Select-Object -First 1

        $ramGb = if ($ram -and $ram.Sum) { [math]::Round($ram.Sum / 1GB, 2) } else { 0 }
        $diskFreeGb = if ($disk -and $disk.FreeSpace) { [math]::Round($disk.FreeSpace / 1GB, 2) } else { 0 }
        $diskTotalGb = if ($disk -and $disk.Size) { [math]::Round($disk.Size / 1GB, 2) } else { 0 }

        [PSCustomObject]@{
            CPU                  = if ($cpu -and $cpu.Name) { $cpu.Name.Trim() } else { 'Bilinmiyor' }
            Cores                = if ($cpu) { [int]$cpu.NumberOfLogicalProcessors } else { 0 }
            GPU                  = if ($gpu -and $gpu.Name) { $gpu.Name.Trim() } else { 'Bilinmiyor' }
            RAM_GB               = $ramGb
            SystemDrive          = if ($disk) { $disk.DeviceID } else { 'C:' }
            SystemDriveFree_GB   = $diskFreeGb
            SystemDriveTotal_GB  = $diskTotalGb
        }
    } catch {
        Write-KaanUiLog -Level 'ERROR' -Component 'HardwareDiag' -Message "Donanim okuma hatasi: $($_.Exception.Message)"
        [PSCustomObject]@{
            CPU                  = 'Hata'
            Cores                = 0
            GPU                  = 'Hata'
            RAM_GB               = 0
            SystemDrive          = 'C:'
            SystemDriveFree_GB   = 0
            SystemDriveTotal_GB  = 0
        }
    }
}
