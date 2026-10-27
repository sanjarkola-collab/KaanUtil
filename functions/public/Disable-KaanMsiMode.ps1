function Disable-KaanMsiMode {
    <#
    .SYNOPSIS
        GPU, Ağ Kartı veya seçilen PCI aygıtlarında MSI modunu devre dışı bırakır (0 yazar).
    #>
    [CmdletBinding()]
    param(
        [string[]]$Categories = @('GPU', 'Network', 'USB'),
        [string[]]$DeviceIds,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "MSI Modu devre dışı bırakılıyor..."

    $devices = @(Get-KaanMsiDeviceList -ShowAll:$false)
    $targetDevices = @(if ($DeviceIds -and $DeviceIds.Count -gt 0) {
        $devices | Where-Object { $DeviceIds -contains $_.DeviceID }
    } else {
        $devices | Where-Object { $Categories -contains $_.Category }
    })

    if ($targetDevices.Count -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "Devre dışı bırakılacak aygıt bulunamadı."
        return $false
    }

    $successCount = 0
    foreach ($d in $targetDevices) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "[DryRun] $($d.Name) -> MSI: Disabled (0)"
            $successCount++
            continue
        }

        try {
            if (-not (Test-Path -LiteralPath $d.MsiRegPath)) {
                New-Item -Path $d.MsiRegPath -ItemType Directory -Force | Out-Null
            }
            Set-ItemProperty -Path $d.MsiRegPath -Name "MSISupported" -Value 0 -Type DWord -Force -ErrorAction Stop

            if (Test-Path -LiteralPath $d.AffinityRegPath) {
                Remove-ItemProperty -Path $d.AffinityRegPath -Name "DevicePriority" -ErrorAction SilentlyContinue
            }

            Write-KaanUiLog -Level "SUCCESS" -Component "MSI" -Message "MSI Devre Dışı Bırakıldı: $($d.Name)"
            $successCount++
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "MSI devre dışı bırakılamadı ($($d.Name)): $($_.Exception.Message)"
        }
    }

    return ($successCount -eq $targetDevices.Count)
}
