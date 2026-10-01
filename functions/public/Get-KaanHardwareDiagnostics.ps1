function Get-KaanHardwareDiagnostics {
    <#
    .SYNOPSIS
        Donanim durumunu analiz eder (CPU, GPU, RAM, Disk).
    .DESCRIPTION
        WMI ve CIM kullanarak sistemin guncel donanim profilini okur.
    #>
    [CmdletBinding()]
    param ()
    process {
        $cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
        $gpu = Get-CimInstance -ClassName Win32_VideoController | Where-Object { $_.Availability -match "3|8" } | Select-Object -First 1
        $ram = Get-CimInstance -ClassName Win32_PhysicalMemory | Measure-Object -Property Capacity -Sum
        $disk = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DriveType=3" | Select-Object -First 1
        
        $ramGb = [math]::Round($ram.Sum / 1GB, 2)
        $diskFreeGb = [math]::Round($disk.FreeSpace / 1GB, 2)
        $diskTotalGb = [math]::Round($disk.Size / 1GB, 2)

        $result = [PSCustomObject]@{
            CPU = $cpu.Name
            Cores = $cpu.NumberOfLogicalProcessors
            GPU = if ($gpu) { $gpu.Name } else { "Bilinmiyor" }
            RAM_GB = $ramGb
            SystemDrive = $disk.DeviceID
            SystemDriveFree_GB = $diskFreeGb
            SystemDriveTotal_GB = $diskTotalGb
        }
        return $result
    }
}
