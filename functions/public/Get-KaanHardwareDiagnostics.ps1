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
        $disk = Get-CimInstance -ClassName 'Win32_LogicalDisk' -Filter 'DriveType=3' -ErrorAction Stop | Select-Object -First 1

        $cpuName = 'Bilinmiyor'
        $cores = 0
        $gpuName = 'Bilinmiyor'
        $ramGb = 0

        if (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) {
            $sysProfile = Get-KaanSystemProfile
            if ($null -ne $sysProfile) {
                if ($null -ne $sysProfile.CPU) {
                    if (-not [string]::IsNullOrWhiteSpace([string]$sysProfile.CPU.Name) -and $sysProfile.CPU.Name -ne 'Unknown') {
                        $cpuName = [string]$sysProfile.CPU.Name
                    }
                    $cores = [int]$sysProfile.CPU.LogicalProcessors
                }
                if ($null -ne $sysProfile.GPUs -and @($sysProfile.GPUs).Count -gt 0) {
                    $primaryGpu = @($sysProfile.GPUs | Where-Object { $_.IsPrimary } | Select-Object -First 1)
                    if ($primaryGpu.Count -eq 0) {
                        $primaryGpu = @($sysProfile.GPUs | Select-Object -First 1)
                    }
                    if ($primaryGpu.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace([string]$primaryGpu[0].Name) -and $primaryGpu[0].Name -ne 'Unknown') {
                        $gpuName = [string]$primaryGpu[0].Name
                    }
                }
                if ($null -ne $sysProfile.Memory) {
                    $ramGb = [double]$sysProfile.Memory.TotalGB
                }
            }
        } else {
            $useCached = $null -ne (Get-Command -Name 'Get-KaanCachedCimInstance' -ErrorAction SilentlyContinue)
            $cpu = if ($useCached) {
                Get-KaanCachedCimInstance -ClassName 'Win32_Processor' -ErrorAction Stop | Select-Object -First 1
            } else {
                Get-CimInstance -ClassName 'Win32_Processor' -ErrorAction Stop | Select-Object -First 1
            }
            $controllers = if ($useCached) {
                @(Get-KaanCachedCimInstance -ClassName 'Win32_VideoController' -ErrorAction SilentlyContinue)
            } else {
                @(Get-CimInstance -ClassName 'Win32_VideoController' -ErrorAction SilentlyContinue)
            }

            $virtualPattern = '(?i)Microsoft Basic|Remote Desktop|VMware|VirtualBox|Citrix|Parsec|Hyper-V|RDPDD'
            $physicalControllers = @($controllers | Where-Object {
                $null -ne $_ -and
                ([string]$_.Name -notmatch $virtualPattern) -and
                ([string]$_.PNPDeviceID -notmatch '^(?i)(ROOT|SWD)\\')
            })
            if ($physicalControllers.Count -eq 0) {
                $physicalControllers = @($controllers | Where-Object { $null -ne $_ })
            }

            $rankedControllers = @($physicalControllers | ForEach-Object {
                $pnp = [string]$_.PNPDeviceID
                $vRank = 0
                $isDiscrete = $false
                if ($pnp -match '(?i)VEN_10DE') { $vRank = 4; $isDiscrete = $true }
                elseif ($pnp -match '(?i)VEN_1002|VEN_1022') {
                    $vRank = 3
                    $isDiscrete = ([string]$_.Name -notmatch '(?i)^AMD Radeon(\(TM\))? Graphics$')
                }
                elseif ($pnp -match '(?i)VEN_5143|QCOM' -or [string]$_.Name -match '(?i)Qualcomm|Adreno') { $vRank = 2 }
                elseif ($pnp -match '(?i)VEN_8086') {
                    $vRank = 1
                    $isDiscrete = ([string]$_.Name -match '(?i)\bArc\b')
                }
                $vram = if ($null -ne $_.AdapterRAM -and [int64]$_.AdapterRAM -gt 0) { [int64]$_.AdapterRAM } else { [int64]0 }
                $isActive = ($_.Availability -in 3, 8 -or $_.Status -eq 'OK')
                [PSCustomObject]@{
                    Controller = $_
                    IsDiscrete = $isDiscrete
                    IsActive   = $isActive
                    VendorRank = $vRank
                    Vram       = $vram
                }
            } | Sort-Object -Property @(
                @{ Expression = { $_.IsDiscrete }; Descending = $true },
                @{ Expression = { $_.VendorRank }; Descending = $true },
                @{ Expression = { $_.IsActive }; Descending = $true },
                @{ Expression = { $_.Vram }; Descending = $true }
            ))

            $gpu = if ($rankedControllers.Count -gt 0) { $rankedControllers[0].Controller } else { $null }
            $ram = if ($useCached) {
                Get-KaanCachedCimInstance -ClassName 'Win32_PhysicalMemory' -ErrorAction SilentlyContinue | Measure-Object -Property Capacity -Sum
            } else {
                Get-CimInstance -ClassName 'Win32_PhysicalMemory' -ErrorAction SilentlyContinue | Measure-Object -Property Capacity -Sum
            }

            if ($cpu -and $cpu.Name) { $cpuName = $cpu.Name.Trim() }
            if ($cpu) { $cores = [int]$cpu.NumberOfLogicalProcessors }
            if ($gpu -and $gpu.Name) { $gpuName = $gpu.Name.Trim() }
            if ($ram -and $ram.Sum) { $ramGb = [math]::Round($ram.Sum / 1GB, 2) }
        }

        $diskFreeGb = if ($disk -and $disk.FreeSpace) { [math]::Round($disk.FreeSpace / 1GB, 2) } else { 0 }
        $diskTotalGb = if ($disk -and $disk.Size) { [math]::Round($disk.Size / 1GB, 2) } else { 0 }

        [PSCustomObject]@{
            CPU                  = $cpuName
            Cores                = $cores
            GPU                  = $gpuName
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
