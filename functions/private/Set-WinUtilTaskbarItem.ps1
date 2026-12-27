function Set-WinUtilTaskbarItem {
    <#

    .SYNOPSIS
        Modifies the Taskbaritem of the WPF Form

    .PARAMETER value
        Value can be between 0 and 1, 0 being no progress done yet and 1 being fully completed
        Value does not affect item without setting the state to 'Normal', 'Error' or 'Paused'
        Set-WinUtilTaskbarItem -value 0.5

    .PARAMETER state
        State can be 'None' > No progress, 'Indeterminate' > inf. loading gray, 'Normal' > Gray, 'Error' > Red, 'Paused' > Yellow
        no value needed:
        - Set-WinUtilTaskbarItem -state "None"
        - Set-WinUtilTaskbarItem -state "Indeterminate"
        value needed:
        - Set-WinUtilTaskbarItem -state "Error"
        - Set-WinUtilTaskbarItem -state "Normal"
        - Set-WinUtilTaskbarItem -state "Paused"

    .PARAMETER overlay
        Overlay icon to display on the taskbar item, there are the presets 'None', 'logo' and 'checkmark' or you can specify a path/link to an image file.
        CTT logo preset:
        - Set-WinUtilTaskbarItem -overlay "logo"
        Checkmark preset:
        - Set-WinUtilTaskbarItem -overlay "checkmark"
        Warning preset:
        - Set-WinUtilTaskbarItem -overlay "warning"
        No overlay:
        - Set-WinUtilTaskbarItem -overlay "None"
        Custom icon (needs to be supported by WPF):
        - Set-WinUtilTaskbarItem -overlay "C:\path\to\icon.png"

    .PARAMETER description
        Description to display on the taskbar item preview
        Set-WinUtilTaskbarItem -description "This is a description"
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param (
        [string]$state,
        [double]$value,
        [string]$overlay,
        [string]$description
    )

    if ($null -eq $sync -or $null -eq $sync["Form"] -or $null -eq $sync["Form"].TaskbarItemInfo) {
        return
    }

    if (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) {
        if (-not (Test-WinUtilUIAlive)) {
            return
        }
    }

    $dispatcher = $sync["Form"].Dispatcher
    if ($null -ne $dispatcher -and -not $dispatcher.CheckAccess()) {
        if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
            $params = @{}
            if ($PSBoundParameters.ContainsKey('state')) { $params['state'] = $state }
            if ($PSBoundParameters.ContainsKey('value')) { $params['value'] = $value }
            if ($PSBoundParameters.ContainsKey('overlay')) { $params['overlay'] = $overlay }
            if ($PSBoundParameters.ContainsKey('description')) { $params['description'] = $description }
            Invoke-WPFUIThread -Parameters $params -ScriptBlock {
                param($state, $value, $overlay, $description)
                Set-WinUtilTaskbarItem @PSBoundParameters
            }
            return
        }
    }

    if ($value) {
        $sync["Form"].taskbarItemInfo.ProgressValue = $value
    }

    if ($state) {
        switch ($state) {
            'None' { $sync["Form"].taskbarItemInfo.ProgressState = "None" }
            'Indeterminate' { $sync["Form"].taskbarItemInfo.ProgressState = "Indeterminate" }
            'Normal' { $sync["Form"].taskbarItemInfo.ProgressState = "Normal" }
            'Error' { $sync["Form"].taskbarItemInfo.ProgressState = "Error" }
            'Paused' { $sync["Form"].taskbarItemInfo.ProgressState = "Paused" }
            default { throw "[Set-WinUtilTaskbarItem] Invalid state" }
        }
    }

    if ($overlay) {
        switch ($overlay) {
            'logo' {
                if (-not $sync["logorender"]) {
                    Initialize-WinUtilTaskbarOverlayAssets -IncludeLogo $true -IncludeStatusAssets $false
                }
                $sync["Form"].taskbarItemInfo.Overlay = $sync["logorender"]
            }
            'checkmark' {
                if (-not $sync["checkmarkrender"]) {
                    Initialize-WinUtilTaskbarOverlayAssets -IncludeLogo $false -IncludeStatusAssets $true
                }
                $sync["Form"].taskbarItemInfo.Overlay = $sync["checkmarkrender"]
            }
            'warning' {
                if (-not $sync["warningrender"]) {
                    Initialize-WinUtilTaskbarOverlayAssets -IncludeLogo $false -IncludeStatusAssets $true
                }
                $sync["Form"].taskbarItemInfo.Overlay = $sync["warningrender"]
            }
            'None' {
                $sync["Form"].taskbarItemInfo.Overlay = $null
            }
            default {
                if (Test-Path $overlay) {
                    $sync["Form"].taskbarItemInfo.Overlay = $overlay
                }
            }
        }
    }

    if ($description) {
        $sync["Form"].taskbarItemInfo.Description = $description
    }
}
