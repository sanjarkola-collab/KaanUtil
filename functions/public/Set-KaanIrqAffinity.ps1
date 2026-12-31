function Set-KaanIrqAffinity {
    <#
    .SYNOPSIS
        GPU ve birincil NIC aygitlarinin IRQ (kesme) benzesimini guvenli P-Core / cekirdek-0 disi
        maske sinirlariyla uygular ve tam yedekle geri alir.
    .DESCRIPTION
        Istege bagli (opt-in) ileri duzey ayar; hicbir varsayilan preset'e eklenmez.
        Mantiksal cekirdek sayisi < 4 ise cekirdek izolasyonu yapilmaz ve guvenli sekilde atlanir.
        DevicePolicy = 4 (IrqPolicySpecifiedProcessors) ve AssignmentSetOverride yedeklenerek yazilir.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateRange(1, 256)]
        [int]$LogicalProcessorCount = ([Environment]::ProcessorCount)
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $bundleName = 'IrqAffinity'

    if ($Undo) {
        if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess('GPU/NIC IRQ Affinity', 'Geri al')) { return $false }
        $pattern = '^HKLM:\\SYSTEM\\CurrentControlSet\\Enum\\PCI\\.+\\Device Parameters\\Interrupt Management\\Affinity Policy$'
        return [bool](Restore-KaanPolicyBundle -BundleName $bundleName -Component 'IRQ' -DryRun:$isDryRun -Values @(
            @{ PathPattern = $pattern; Name = 'DevicePolicy';          Type = 'DWord' }
            @{ PathPattern = $pattern; Name = 'AssignmentSetOverride'; Type = 'Binary' }
        ))
    }

    if ($LogicalProcessorCount -lt 4) {
        Write-KaanUiLog -Level 'WARN' -Component 'IRQ' -Message "Mantiksal cekirdek sayisi ($LogicalProcessorCount) < 4; IRQ benzesimi guvenlik nedeniyle atlandi."
        return $true
    }

    # Cekirdek 0 (sistem/DPC varsayilan) disinda guvenli tek-bit P-core maskeleri sec (ust sinir 63 bit).
    $maxBit = [Math]::Min($LogicalProcessorCount - 1, 62)
    $gpuCore = [Math]::Min(2, $maxBit)
    $nicCore = [Math]::Min(3, $maxBit)
    if ($nicCore -eq $gpuCore -and $maxBit -ge 1) { $nicCore = 1 }

    $targets = @()
    try {
        $pnpDevices = @(Get-CimInstance -ClassName 'Win32_PnPEntity' -ErrorAction Stop | Where-Object {
            $_.PNPDeviceID -like 'PCI\*' -and ($_.PNPClass -in @('Display', 'Net'))
        })
        foreach ($dev in $pnpDevices) {
            $coreIdx = if ($dev.PNPClass -eq 'Display') { $gpuCore } else { $nicCore }
            $mask = [uint64]1 -shl $coreIdx
            $maskBytes = [BitConverter]::GetBytes($mask)
            $affPath = "HKLM:\SYSTEM\CurrentControlSet\Enum\$($dev.PNPDeviceID)\Device Parameters\Interrupt Management\Affinity Policy"
            $targets += @{ Path = $affPath; Name = 'DevicePolicy';          Type = 'DWord';  Value = 4 }
            $targets += @{ Path = $affPath; Name = 'AssignmentSetOverride'; Type = 'Binary'; Value = $maskBytes }
        }
    } catch {
        Write-KaanUiLog -Level 'ERROR' -Component 'IRQ' -Message "PCI aygitlari okunamadi: $($_.Exception.Message)"
        return $false
    }

    if ($targets.Count -eq 0) {
        Write-KaanUiLog -Level 'INFO' -Component 'IRQ' -Message 'Uygun PCI GPU/NIC aygiti bulunamadi.'
        return $true
    }

    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("GPU core=$gpuCore, NIC core=$nicCore", 'IRQ benzesimini uygula')) {
        return $false
    }
    Write-KaanUiLog -Level 'INFO' -Component 'IRQ' -Message ("Guvenli IRQ benzesimi: GPU->CPU{0}, NIC->CPU{1} (toplam cekirdek={2})" -f $gpuCore, $nicCore, $LogicalProcessorCount)
    return [bool](Set-KaanPolicyBundle -BundleName $bundleName -Values $targets -Component 'IRQ' -DryRun:$isDryRun)
}
