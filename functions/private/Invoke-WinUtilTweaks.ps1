function Invoke-WinUtilTweaks {
    <#

    .SYNOPSIS
        Invokes the function associated with each provided checkbox

    .PARAMETER CheckBox
        The checkbox to invoke

    .PARAMETER undo
        Indicates whether to undo the operation contained in the checkbox

    .PARAMETER KeepServiceStartup
        Indicates whether to override the startup of a service with the one given from WinUtil,
        or to keep the startup of said service, if it was changed by the user, or another program, from its default value.
    #>

    param(
        $CheckBox,
        $undo = $false,
        $KeepServiceStartup = $true
    )

    $action = if ($undo) { "Undo" } else { "Apply" }
    Write-WinUtilLog -Component "Tweaks" -Message "$action tweak: $CheckBox"
    # The counter lives in this runspace, so an error a concurrent job logs from its own
    # runspace cannot be charged to a toggle flipped on the UI thread
    $errorsBefore = [int]$global:WinUtilJobErrorCount

    # Every tweak path meets here: the Tweaks button, Undo all, toggle switches and selected
    # toggles. None of them honoured DryRun before.
    if (Test-KaanDryRunBlocked -Action "$action tweak: $CheckBox") {
        # A toggle switch has already moved when its handler calls this; put it back so it keeps
        # showing the machine's state. ImportInProgress makes the handler skip the tweak.
        $entry = $sync.configs.tweaks.$CheckBox
        if ($null -ne $entry -and [string]$entry.Type -eq "Toggle" -and (Test-WinUtilUIAlive)) {
            Invoke-WPFUIThread -Async -Parameters @{ ToggleName = [string]$CheckBox; State = [bool]$undo } -ScriptBlock {
                param($ToggleName, $State)
                $toggle = $sync[$ToggleName]
                if ($null -ne $toggle -and ($toggle.IsChecked -eq $true) -ne $State) {
                    $wasImporting = $sync.ImportInProgress
                    $sync.ImportInProgress = $true
                    try {
                        $toggle.IsChecked = $State
                    } finally {
                        $sync.ImportInProgress = $wasImporting
                    }
                }
            }
        }
        return
    }

    if ($undo) {
        $Values = @{
            Registry = "OriginalValue"
            Service = "OriginalType"
            ScriptType = "UndoScript"
        }

    } else {
        $Values = @{
            Registry = "Value"
            Service = "StartupType"
            OriginalService = "OriginalType"
            ScriptType = "InvokeScript"
        }
    }
    if ($sync.configs.tweaks.$CheckBox.service) {
        $sync.configs.tweaks.$CheckBox.service | ForEach-Object {
            $changeservice = $true

        # The check for !($undo) is required, without it the script will throw an error for accessing unavailable member, which's the 'OriginalService' Property
            if ($KeepServiceStartup -AND !($undo)) {
                # Check if the service exists. A typed catch on a missing service named a type
                # .NET does not have, so a Home edition without CscService aborted the whole batch.
                $service = Get-Service -Name $psitem.Name -ErrorAction SilentlyContinue
                if ($null -eq $service) {
                    Write-Warning "Service $($psitem.Name) was not found."
                } elseif(!($service.StartType.ToString() -eq $psitem.$($values.OriginalService))) {
                    $changeservice = $false
                }
            }

            if ($changeservice) {
                Set-WinUtilService -Name $psitem.Name -StartupType $psitem.$($values.Service)
            }
        }
    }
    if ($sync.configs.tweaks.$CheckBox.registry) {
        $sync.configs.tweaks.$CheckBox.registry | Where-Object { -not $psitem.Values } | ForEach-Object {
            # One refused value must not stop the remaining entries and tweaks. The error count
            # still marks this tweak and its job as failed.
            try {
                Set-WinUtilRegistry -Name $psitem.Name -Path $psitem.Path -Type $psitem.Type -Value $psitem.$($values.registry)
            } catch {
                if ($_.Exception.Data["WinUtilErrorReported"] -ne $true) {
                    Write-WinUtilErrorRecord -ErrorRecord $_ -Component "Tweaks" -Context "$action tweak $CheckBox"
                }
            }
        }
    }
    if ($sync.configs.tweaks.$CheckBox.$($values.ScriptType)) {
        $sync.configs.tweaks.$CheckBox.$($values.ScriptType) | ForEach-Object {
            $Scriptblock = [scriptblock]::Create($psitem)
            Invoke-WinUtilScript -ScriptBlock $scriptblock -Name $CheckBox
        }
    }

    if (!$undo) {
        if($sync.configs.tweaks.$CheckBox.appx) {
            $sync.configs.tweaks.$CheckBox.appx | ForEach-Object {
                Remove-WinUtilAPPX -Name $psitem
            }
            Remove-WinUtilProvisionedAPPX -PackageList $sync.configs.tweaks.$CheckBox.appx
        }
    }
    # Ported from upstream WinUtil commit d0d39d64 (#5090): a failed step used to be followed by
    # "tweak completed"
    $errorCount = [int]$global:WinUtilJobErrorCount - $errorsBefore
    if ($errorCount -gt 0) {
        Write-WinUtilLog -Level "WARN" -Component "Tweaks" -Message "$action tweak finished with $errorCount error(s): $CheckBox"
    } else {
        Write-WinUtilLog -Component "Tweaks" -Message "$action tweak completed: $CheckBox"
    }
}
