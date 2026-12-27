function Update-WinUtilStatusBar {
    <#
    .SYNOPSIS
        Fills the status bar's fixed facts: Windows edition, version and build, the privilege the
        window runs with, and the KaanUtil version.

    .DESCRIPTION
        Read-only. The facts come from the registry (HKLM\...\Windows NT\CurrentVersion) and the
        process token, so this costs a few milliseconds and needs no WMI. The ready/running state
        on the left of the bar is not set here: the XAML follows the taskbar progress state that
        the job layer already maintains.

        Runs on the interface thread; without a window, or without the status bar controls, it
        does nothing.

    .EXAMPLE
        Update-WinUtilStatusBar
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()

    if ($null -eq $sync -or $null -eq $sync.WPFStatusSystem) {
        return
    }

    try {
        $currentVersion = Get-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion" -ErrorAction Stop
        $build = 0
        [void][int]::TryParse([string]$currentVersion.CurrentBuild, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$build)
        # ProductName still says "Windows 10" on Windows 11; the build number is what tells them apart
        $product = if ($build -ge 22000) { "Windows 11" } else { "Windows 10" }
        $edition = switch ([string]$currentVersion.EditionID) {
            "Professional" { "Pro" }
            "ProfessionalWorkstation" { "Pro for Workstations" }
            "Core" { "Home" }
            "CoreSingleLanguage" { "Home Tek Dil" }
            "" { "" }
            default { [string]$currentVersion.EditionID }
        }
        $parts = @(("$product $edition").Trim())
        if ($currentVersion.DisplayVersion) {
            $parts += [string]$currentVersion.DisplayVersion
        }
        if ($build -gt 0) {
            $buildText = if ($null -ne $currentVersion.UBR) { "$build.$($currentVersion.UBR)" } else { "$build" }
            $parts += "Derleme $buildText"
        }
        # Never invoke cold WMI/CIM on the UI thread; use cached profile only and refresh once the worker finishes
        $sysProf = if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) { $sync['KaanSystemProfileCache'] } else { $null }
        if ($null -ne $sysProf) {
            if ($null -ne $sysProf.CPU -and -not [string]::IsNullOrWhiteSpace([string]$sysProf.CPU.Vendor) -and $sysProf.CPU.Vendor -ne 'Unknown') {
                $parts += [string]$sysProf.CPU.Vendor
            }
            if ($null -ne $sysProf.GPUs -and @($sysProf.GPUs).Count -gt 0) {
                $primaryGpu = @($sysProf.GPUs | Where-Object { $_.IsPrimary -eq $true } | Select-Object -First 1)[0]
                if ($null -eq $primaryGpu) { $primaryGpu = @($sysProf.GPUs)[0] }
                if ($null -ne $primaryGpu -and -not [string]::IsNullOrWhiteSpace([string]$primaryGpu.Vendor) -and $primaryGpu.Vendor -ne 'Unknown') {
                    $parts += [string]$primaryGpu.Vendor
                }
            }
            if ($null -ne $sysProf.Chassis -and -not [string]::IsNullOrWhiteSpace([string]$sysProf.Chassis.DeviceKind) -and $sysProf.Chassis.DeviceKind -ne 'Unknown') {
                $parts += $(if ($sysProf.Chassis.DeviceKind -eq 'Laptop') { 'Dizüstü' } else { 'Masaüstü' })
            }
        }
        $sync.WPFStatusSystem.Text = $parts -join " · "
    } catch {
        $sync.WPFStatusSystem.Text = "Windows"
    }

    $isAdmin = $false
    try {
        $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
        $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        $isAdmin = $false
    }
    if ($null -ne $sync.WPFStatusPrivilege) {
        $sync.WPFStatusPrivilege.Text = if ($isAdmin) { "Yönetici" } else { "Standart kullanıcı" }
    }

    if ($null -ne $sync.WPFStatusVersion) {
        $sync.WPFStatusVersion.Text = if ($sync.version) { "KaanUtil Pro $($sync.version)" } else { "KaanUtil Pro" }
    }
}
