function Restore-KaanPowerThrottling {
    <#
    .SYNOPSIS
        Power Throttling ayarlarini Windows varsayilanina geri yukler.
    .DESCRIPTION
        Invoke-KaanPowerThrottling tarafindan yapilan kayit defteri degisikliklerini
        kaldirir (<RemoveEntry>) ve sistemi varsayilan Windows Scheduler ECOQoS
        davranisina dondurur.
    .PARAMETER DryRun
        Sisteme yazmadan yapilacak degisiklikleri simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Power Throttling varsayilana donduruluyor..."

    $targets = @(
        @{
            Path  = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling"
            Name  = "PowerThrottlingOff"
            Owner = "PowerThrottling"
        },
        @{
            Path  = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System"
            Name  = "PowerThrottlingOff"
            Owner = "PowerThrottling"
        }
    )

    $success = $true
    foreach ($target in $targets) {
        $res = Set-KaanRegistry -Path $target.Path -Name $target.Name -Value "<RemoveEntry>" -Owner $target.Owner -DryRun:$isDryRun
        if (-not $res) {
            $success = $false
            Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Power Throttling kaydi kaldirilamadi: $($target.Path)\$($target.Name)"
        }
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Power" -Message "Power Throttling kayitlari temizlendi; Windows varsayilan ECOQoS politikasina donuldu."
        return $true
    }
    return $false
}
