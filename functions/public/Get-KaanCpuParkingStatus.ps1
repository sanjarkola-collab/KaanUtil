function Get-KaanCpuParkingStatus {
    <#
    .SYNOPSIS
        Mevcut güç planında CPU çekirdek park etme (Core Parking) ve EPP durumunu sorgular.
    .OUTPUTS
        [pscustomobject] Core parking ve EPP değerleri
    #>
    [CmdletBinding()]
    param()

    function Get-PowerSettingValueInternal($Setting) {
        try {
            $raw = powercfg -query SCHEME_CURRENT SUB_PROCESSOR $Setting 2>$null |
                Select-String "Current AC Power Setting Index"
            if ($raw) {
                $valStr = $raw.ToString().Split(':')[1].Trim()
                return [Convert]::ToInt32($valStr, 16)
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "Power" -Message "powercfg sorgusu basarisiz ($Setting): $($_.Exception.Message)" }
        return $null
    }

    $cpMinCores = Get-PowerSettingValueInternal "CPMINCORES"
    $cpMinCores1 = Get-PowerSettingValueInternal "CPMINCORES1"
    $perfEpp = Get-PowerSettingValueInternal "PERFEPP"
    $perfEpp1 = Get-PowerSettingValueInternal "PERFEPP1"

    $isParkingDisabled = ($cpMinCores -eq 100) -and ($null -eq $cpMinCores1 -or $cpMinCores1 -eq 100)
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
