function Get-KaanCpuParkingStatus {
    <#
    .SYNOPSIS
        Mevcut güç planında CPU çekirdek park etme (Core Parking) ve EPP durumunu sorgular.
    .OUTPUTS
        [pscustomobject] Core parking ve EPP değerleri
    #>
    [CmdletBinding()]
    param()

    function Get-KaanPowerSettingValueInternal($Setting) {
        try {
            # The 'Current AC Power Setting Index' label is a powercfg.exe.mui string and is
            # translated on other display languages, where matching it found nothing. A single
            # setting's query always ends with the AC index line and then the DC index line.
            $hexLines = @(powercfg -query SCHEME_CURRENT SUB_PROCESSOR $Setting 2>$null |
                ForEach-Object { [string]$_ } | Where-Object { $_ -match ':\s*0x[0-9a-fA-F]+\s*$' })
            if ($hexLines.Count -ge 2) {
                $valStr = ($hexLines[-2] -split ':')[-1].Trim()
                return [Convert]::ToInt32($valStr, 16)
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "Power" -Message "powercfg sorgusu basarisiz ($Setting): $($_.Exception.Message)" }
        return $null
    }

    $cpMinCores = Get-KaanPowerSettingValueInternal "0cc5b647-c1df-4637-891a-dec35c318583"
    $cpMinCores1 = Get-KaanPowerSettingValueInternal "0cc5b647-c1df-4637-891a-dec35c318584"
    $perfEpp = Get-KaanPowerSettingValueInternal "36687f9e-e3a5-4dbf-b1dc-15eb381c6863"
    $perfEpp1 = Get-KaanPowerSettingValueInternal "36687f9e-e3a5-4dbf-b1dc-15eb381c6864"

    $isAmdX3dDualCcd = $false
    try {
        $cpuInfo = Get-CimInstance -ClassName 'Win32_Processor' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpuInfo -and $cpuInfo.Name -match 'AMD' -and $cpuInfo.Name -match 'X3D|3D' -and [int]$cpuInfo.NumberOfCores -gt 8) {
            $isAmdX3dDualCcd = $true
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "Power" -Message "CPU bilgisi okunamadi: $($_.Exception.Message)"
    }

    $isParkingDisabled = if ($isAmdX3dDualCcd) {
        ($cpMinCores -eq 100) -and ($null -eq $cpMinCores1 -or $cpMinCores1 -eq 0 -or $cpMinCores1 -eq 100)
    } else {
        ($cpMinCores -eq 100) -and ($null -eq $cpMinCores1 -or $cpMinCores1 -eq 100)
    }
    $isMaxPerfEpp = ($perfEpp -eq 0) -and ($null -eq $perfEpp1 -or $perfEpp1 -eq 0)

    return [pscustomobject]@{
        ParkingDisabled = $isParkingDisabled
        MaxPerformanceEpp = $isMaxPerfEpp
        CpMinCores      = $cpMinCores
        CpMinCores1     = $cpMinCores1
        PerfEpp         = $perfEpp
        PerfEpp1        = $perfEpp1
        IsHybridCpu     = ($null -ne $cpMinCores1 -or $null -ne $perfEpp1)
    }
}
