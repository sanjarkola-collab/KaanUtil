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
    $gfxPath = "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers"
    $val = $null
    $disableOverlaysVal = $null
    $osBuild = [Environment]::OSVersion.Version.Build
    try {
        if (Test-Path -LiteralPath $dwmPath) {
            $val = (Get-ItemProperty -LiteralPath $dwmPath -Name "OverlayTestMode" -ErrorAction SilentlyContinue).OverlayTestMode
        }
        if (Test-Path -LiteralPath $gfxPath) {
            $disableOverlaysVal = (Get-ItemProperty -LiteralPath $gfxPath -Name "DisableOverlays" -ErrorAction SilentlyContinue).DisableOverlays
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "MpoState" -Message "DWM OverlayTestMode degeri okunamadi: $($_.Exception.Message)" }

    $is24H2Plus = ($osBuild -ge 26100)
    $hasOverlayTestMode = ($null -ne $val -and [int]$val -eq 5)
    $hasDisableOverlays = ($null -ne $disableOverlaysVal -and [int]$disableOverlaysVal -eq 1)
    $mpoDisabled = if ($is24H2Plus) { $hasDisableOverlays } else { $hasOverlayTestMode -or $hasDisableOverlays }

    $interpretation = if ($is24H2Plus -and $hasOverlayTestMode -and -not $hasDisableOverlays) {
        "Win11 24H2+ (Build $osBuild): OverlayTestMode=5 DWM tarafindan yoksayilir; MPO hala etkin (Tam kapatma icin DisableOverlays=1 gerekir)"
    } elseif ($mpoDisabled) {
        "MPO Devre Disi (Build $osBuild - Pencereli oyunlarda stutter/flicker engellendi)"
    } else {
        "MPO Etkin (Windows Varsayilani)"
    }

    $report = [pscustomobject]@{
        MpoDisabled     = $mpoDisabled
        OverlayTestMode = $val
        DisableOverlays = $disableOverlaysVal
        OsBuild         = $osBuild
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
        On Windows 11 24H2+ (Build >= 26100), DWM ignores OverlayTestMode=5; DisableOverlays=1 is required for full disable.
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
    $osBuild = [Environment]::OSVersion.Version.Build

    if ($Undo) {
        Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "MPO ayari Windows varsayilanina donduruluyor (DryRun=$isDryRun)..."
        return (Set-KaanRegistry -Path $dwmPath -Name "OverlayTestMode" -Type "DWord" -Value "<RemoveEntry>" -Owner "MpoTuning" -DryRun:$isDryRun)
    } else {
        if ($osBuild -ge 26100) {
            Write-KaanUiLog -Level "WARN" -Component "MPO" -Message "Win11 24H2+ (Build $osBuild) tespit edildi: DWM OverlayTestMode=5 degerini yoksayar; tam MPO devre disi birakma icin Multiplane Overlay combobox'indan 'Fully Disabled' (DisableOverlays=1) secin."
        }
        Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "MPO devre disi birakiliyor (OverlayTestMode=5, DryRun=$isDryRun)..."
        return (Set-KaanRegistry -Path $dwmPath -Name "OverlayTestMode" -Type "DWord" -Value 5 -Owner "MpoTuning" -DryRun:$isDryRun)
    }
}