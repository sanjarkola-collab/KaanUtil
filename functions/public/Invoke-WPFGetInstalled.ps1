function Invoke-WPFGetInstalled {
    <#
    .SYNOPSIS
        Detects what is already installed or applied and ticks the matching boxes

    .PARAMETER checkbox
        Indicates whether to check for installed 'winget' programs or applied 'tweaks'

    #>
    param($checkbox)

    if (($checkbox -eq "winget") -and ($sync.ChocoRadioButton.IsChecked -eq $false) -and ((Test-WinUtilPackageManager -winget) -eq "not-installed")) {
        return
    }

    Start-WinUtilJob -Name "Detect installed" -Description "Checking what is already installed" -Parameters @{
        Checkbox = $checkbox
        ManagerPreference = $sync.preferences.packagemanager
    } -ScriptBlock {
        param($Checkbox, $ManagerPreference)

        Step-WinUtilJob -Status "Checking what is already installed" -State "Indeterminate"

        $found = @()
        if ($Checkbox -eq "winget") {
            $source = if ($ManagerPreference -eq "Choco") { "choco" } else { $Checkbox }
            $found = @(Invoke-WinUtilCurrentSystem -CheckBox $source)
        } elseif ($Checkbox -eq "tweaks") {
            # The toggle cache holds what was read when the tab was built; a switch the user turned
            # off since then would come back as applied
            $found = @(Invoke-WinUtilCurrentSystem -CheckBox $Checkbox -BypassToggleStatusCache)
        }

        Write-WinUtilLog -Component "Install" -Message "Detected $($found.Count) existing item(s) for $Checkbox."

        # Ticking boxes touches the controls, so it happens on the interface thread
        Invoke-WPFUIThread -Parameters @{ Checkbox = $Checkbox; Found = $found } -ScriptBlock {
            param($Checkbox, $Found)

            if ($Checkbox -eq "winget") {
                foreach ($name in $Found) {
                    if (-not $sync.selectedApps.Contains($name)) {
                        $sync.selectedApps.Add($name)
                    }
                }
                Reset-WPFCheckBoxes -checkboxfilterpattern "WPFInstall*"
            } else {
                # Ticking a switch fires its Checked handler, which applies the tweak; marking what
                # is already applied must not apply anything
                $previousImport = $sync.ImportInProgress
                $sync.ImportInProgress = $true
                try {
                    foreach ($name in $Found) {
                        if ($sync.ContainsKey($name) -and $null -ne $sync[$name]) {
                            $sync[$name].ischecked = $true
                        }
                    }
                } finally {
                    $sync.ImportInProgress = $previousImport
                }
            }
        }
    }
}
