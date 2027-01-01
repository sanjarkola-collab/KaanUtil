function Invoke-KaanPowerThrottling {
    <#
    .SYNOPSIS
        Windows Power Throttling (ECOQoS) ozelligini devre disi birakir.
    .DESCRIPTION
        Windows Zamanlayicisinin (NT Scheduler) oyunlar, OBS/Discord gibi yayin
        yazilimlari ve yuksek oncelikli is parcaciklarini ECOQoS (Verimlilik Modu)
        altina zorlamasini engeller. Hem Sistem Guc Kontrol politikasini hem de
        Grup Ilkesi (System Group Policy) kayitlarini yapilandirir.
    .PARAMETER DryRun
        Sisteme yazmadan yapilacak degisiklikleri simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Power Throttling (ECOQoS) kapatma islemi baslatiliyor..."

    $targets = @(
        @{
            Path  = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling"
            Name  = "PowerThrottlingOff"
            Value = 1
            Type  = "DWord"
            Owner = "PowerThrottling"
            Description = "Kernel Power Throttling Subsystem"
        },
        @{
            Path  = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System"
            Name  = "PowerThrottlingOff"
            Value = 1
            Type  = "DWord"
            Owner = "PowerThrottling"
            Description = "Group Policy System PowerThrottlingOff"
        }
    )

    $success = $true
    foreach ($target in $targets) {
        $res = Set-KaanRegistry -Path $target.Path -Name $target.Name -Type $target.Type -Value $target.Value -Owner $target.Owner -DryRun:$isDryRun
        if (-not $res) {
            $success = $false
            Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Power Throttling kaydi ayarlanamadi: $($target.Path)\$($target.Name)"
        }
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Power" -Message "Power Throttling tum sistem ve grup ilkelerinde basariyla devre disi birakildi."
        return $true
    }
    return $false
}
