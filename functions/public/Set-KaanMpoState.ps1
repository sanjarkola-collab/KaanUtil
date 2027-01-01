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
    $osBuild = 0
    if (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) {
        try {
            $sysProf = Get-KaanSystemProfile
            if ($null -ne $sysProf -and $null -ne $sysProf.OS -and [int]$sysProf.OS.BuildNumber -gt 0) {
                $osBuild = [int]$sysProf.OS.BuildNumber
            }
        } catch {
            Write-Verbose $_.Exception.Message
        }
    }
    if ($osBuild -le 0) {
        $osBuild = [Environment]::OSVersion.Version.Build
    }
    try {
        if (Test-Path -LiteralPath $dwmPath) {
            $dwmObj = Get-ItemProperty -LiteralPath $dwmPath -Name "OverlayTestMode" -ErrorAction SilentlyContinue
            if ($null -ne $dwmObj -and $null -ne $dwmObj.PSObject.Properties["OverlayTestMode"]) { $val = $dwmObj.OverlayTestMode }
        }
        if (Test-Path -LiteralPath $gfxPath) {
            $gfxObj = Get-ItemProperty -LiteralPath $gfxPath -Name "DisableOverlays" -ErrorAction SilentlyContinue
            if ($null -ne $gfxObj -and $null -ne $gfxObj.PSObject.Properties["DisableOverlays"]) { $disableOverlaysVal = $gfxObj.DisableOverlays }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "MpoState" -Message "DWM OverlayTestMode degeri okunamadi: $($_.Exception.Message)" }

    $is24H2Plus = ($osBuild -ge 26100)
    $hasOverlayTestMode = $false
    if ($null -ne $val) {
        try { $hasOverlayTestMode = ([int]$val -eq 5) } catch { $hasOverlayTestMode = $false }
    }
    $hasDisableOverlays = $false
    if ($null -ne $disableOverlaysVal) {
        try { $hasDisableOverlays = ([int]$disableOverlaysVal -eq 1) } catch { $hasDisableOverlays = $false }
    }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$DisableMpo,
        [switch]$Undo,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    $dwmPath = "HKLM:\SOFTWARE\Microsoft\Windows\Dwm"
    $osBuild = 0
    if (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) {
        try {
            $sysProf = Get-KaanSystemProfile
            if ($null -ne $sysProf -and $null -ne $sysProf.OS -and [int]$sysProf.OS.BuildNumber -gt 0) {
                $osBuild = [int]$sysProf.OS.BuildNumber
            }
        } catch {
            Write-Verbose $_.Exception.Message
        }
    }
    if ($osBuild -le 0) {
        $osBuild = [Environment]::OSVersion.Version.Build
    }

    $gfxPath = "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers"
    $shouldUndo = $Undo -or ($PSBoundParameters.ContainsKey('DisableMpo') -and -not $DisableMpo)
    if ($shouldUndo) {
        Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "MPO ayari Windows varsayilanina donduruluyor (DryRun=$isDryRun)..."
        $r1 = Set-KaanRegistry -Path $dwmPath -Name "OverlayTestMode" -Type "DWord" -Value "<RemoveEntry>" -Owner "MpoTuning" -DryRun:$isDryRun
        $r2 = Set-KaanRegistry -Path $gfxPath -Name "DisableOverlays" -Type "DWord" -Value "<RemoveEntry>" -Owner "MpoTuning" -DryRun:$isDryRun
        return ($r1 -and $r2)
    } else {
        if ($DisableMpo) {
            Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "MPO devre disi birakma istendi (-DisableMpo, Build=$osBuild, DryRun=$isDryRun)..."
        }
        if ($osBuild -ge 26100) {
            Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "Win11 24H2+ (Build $osBuild) algilandi: DisableOverlays=1 ve OverlayTestMode=5 yaziliyor (DryRun=$isDryRun)..."
            $rGfx = Set-KaanRegistry -Path $gfxPath -Name "DisableOverlays" -Type "DWord" -Value 1 -Owner "MpoTuning" -DryRun:$isDryRun
            $rDwm = Set-KaanRegistry -Path $dwmPath -Name "OverlayTestMode" -Type "DWord" -Value 5 -Owner "MpoTuning" -DryRun:$isDryRun
            return ($rGfx -and $rDwm)
        }
        Write-KaanUiLog -Level "INFO" -Component "MPO" -Message "MPO devre disi birakiliyor (OverlayTestMode=5, DryRun=$isDryRun)..."
        return (Set-KaanRegistry -Path $dwmPath -Name "OverlayTestMode" -Type "DWord" -Value 5 -Owner "MpoTuning" -DryRun:$isDryRun)
    }
}