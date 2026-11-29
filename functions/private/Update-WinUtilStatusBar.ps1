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
