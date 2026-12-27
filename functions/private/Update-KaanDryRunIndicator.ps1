function Update-KaanDryRunIndicator {
    <#
    .SYNOPSIS
        Makes the DryRun switch and banner show $sync.DryRun.

    .DESCRIPTION
        $sync.DryRun is the only state; the window just shows it. The switch
        (WPFToggleDryRun) is set to it and the banner (WPFDryRunBanner) is shown while it is on,
        so a -DryRun launch, a refused change and a click all end with the window telling the
        truth.

        Does nothing, silently, without a window or when either control is missing: the
        -Preset and -Config paths run before the form exists, and a window built without these
        controls has nothing to show.

        Setting IsChecked from code raises no Click, so this cannot re-enter the switch handler.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()

    if ($null -eq $sync -or -not (Test-WinUtilUIAlive)) {
        return
    }

    Invoke-WPFUIThread -Parameters @{ IsDryRun = ($sync.DryRun -eq $true) } -ScriptBlock {
        param($IsDryRun)

        $toggle = $sync["WPFToggleDryRun"]
        if ($null -ne $toggle -and $null -ne $toggle.PSObject.Properties['IsChecked'] -and ($toggle.IsChecked -eq $true) -ne $IsDryRun) {
            $toggle.IsChecked = $IsDryRun
        }

        $banner = $sync["WPFDryRunBanner"]
        if ($null -ne $banner -and $null -ne $banner.PSObject.Properties['Visibility']) {
            $banner.Visibility = if ($IsDryRun) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Collapsed }
        }
    }
}
