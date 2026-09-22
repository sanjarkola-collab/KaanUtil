function Get-KaanMpoStatus {
    <#
    .SYNOPSIS
        Queries the current Multi-Plane Overlay (MPO) configuration status in DWM.
    .DESCRIPTION
        Inspects HKLM:\SOFTWARE\Microsoft\Windows\Dwm\OverlayTestMode to determine
        if Multi-Plane Overlay is active (default) or disabled (anti-stutter fix).
    .OUTPUTS
        [pscustomobject] MpoDisabled (bool), OverlayTestMode (int/null), Interpretation (string)
    #>
    [CmdletBinding()]
    param()

    $dwmPath = "HKLM:\SOFTWARE\Microsoft\Windows\Dwm"
    $val = $null
    try {
        if (Test-Path -LiteralPath $dwmPath) {
            $val = (Get-ItemProperty -LiteralPath $dwmPath -Name "OverlayTestMode" -ErrorAction SilentlyContinue).OverlayTestMode
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "MpoState" -Message "DWM OverlayTestMode degeri okunamadi: $($_.Exception.Message)" }

    $mpoDisabled = ($null -ne $val -and [int]$val -eq 5)
    $interpretation = if ($mpoDisabled) {
        "MPO Devre Disi (OverlayTestMode=5 - Pencereli oyunlarda stutter/flicker engellendi)"
    } else {
        "MPO Etkin (Windows Varsayilani)"
    }

    $report = [pscustomobject]@{
        MpoDisabled     = $mpoDisabled
        OverlayTestMode = $val
        Interpretation  = $interpretation
    }

    Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "MPO Durumu: $interpretation"
    return $report
}

function Set-KaanMpoState {
    <#
    .SYNOPSIS
        Enables or disables Multi-Plane Overlay (MPO) to resolve GPU micro-stuttering and flickering.
    .DESCRIPTION
        Sets HKLM:\SOFTWARE\Microsoft\Windows\Dwm\OverlayTestMode to 5 (Disabled) or restores default.
        Tested across NVIDIA (RTX 30/40/50 series) and AMD (RX 6000/7000 series) drivers.
    .PARAMETER DisableMpo
        If specified, disables MPO by setting OverlayTestMode = 5.
    .PARAMETER Undo
        If specified, removes the OverlayTestMode entry and restores Windows default MPO behavior.
    .PARAMETER DryRun
        Simulates the registry change without modifying system state.
    #>
    [CmdletBinding()]
    param(
        [switch]$DisableMpo,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $dwmPath = "HKLM:\SOFTWARE\Microsoft\Windows\Dwm"

    if ($Undo) {
        Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "MPO ayari Windows varsayilanina donduruluyor (DryRun=$isDryRun)..."
        return (Set-KaanRegistry -Path $dwmPath -Name "OverlayTestMode" -Type "DWord" -Value "<RemoveEntry>" -Owner "MpoTuning" -DryRun:$isDryRun)
    } else {
        Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "MPO devre disi birakiliyor (OverlayTestMode=5, DryRun=$isDryRun)..."
        return (Set-KaanRegistry -Path $dwmPath -Name "OverlayTestMode" -Type "DWord" -Value 5 -Owner "MpoTuning" -DryRun:$isDryRun)
    }
}