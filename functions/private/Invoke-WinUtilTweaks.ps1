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
        $safeCheckBox = ($CheckBox -replace '[^A-Za-z0-9_.-]', '_')
        $serviceStateDir = Join-Path $env:LocalAppData 'winutil\backups'
        $serviceStatePath = Join-Path $serviceStateDir ("ServiceState_{0}.json" -f $safeCheckBox)

        if ($undo) {
            $savedServiceStates = @{}
            if (Test-Path -LiteralPath $serviceStatePath -PathType Leaf) {
                try {
                    $parsedStates = @(Get-Content -LiteralPath $serviceStatePath -Raw -Encoding UTF8 | ConvertFrom-Json)
                    foreach ($st in $parsedStates) {
                        if ($st -and $st.Name) { $savedServiceStates[[string]$st.Name] = $st }
                    }
                } catch {
                    Write-WinUtilLog -Level "WARN" -Component "Tweaks" -Message "Servis durum yedegi okunamadi ($serviceStatePath): $($_.Exception.Message)"
                }
            }

            $sync.configs.tweaks.$CheckBox.service | ForEach-Object {
                $changeservice = $true
                $targetStartup = $psitem.$($values.Service)
                if ($savedServiceStates.ContainsKey([string]$psitem.Name)) {
                    $recorded = $savedServiceStates[[string]$psitem.Name]
                    if ($recorded.Untouched -eq $true) {
                        $changeservice = $false
                        Write-WinUtilLog -Component "Tweaks" -Message "Skipping service $($psitem.Name) on undo because KeepServiceStartup left it untouched."
                    } elseif (-not [string]::IsNullOrWhiteSpace([string]$recorded.OriginalType)) {
                        $targetStartup = [string]$recorded.OriginalType
                    }
                }

                if ($changeservice) {
                    Set-WinUtilService -Name $psitem.Name -StartupType $targetStartup
                }
            }

            if (Test-Path -LiteralPath $serviceStatePath -PathType Leaf) {
                Remove-Item -LiteralPath $serviceStatePath -Force -ErrorAction SilentlyContinue
            }
        } else {
            $recordedServiceStates = [System.Collections.Generic.List[object]]::new()
            $sync.configs.tweaks.$CheckBox.service | ForEach-Object {
                $changeservice = $true
                $recordedType = $null

                if ($KeepServiceStartup) {
                    # Check if the service exists. A typed catch on a missing service named a type
                    # .NET does not have, so a Home edition without CscService aborted the whole batch.
                    $service = Get-Service -Name $psitem.Name -ErrorAction SilentlyContinue
                    if ($null -eq $service) {
                        Write-Warning "Service $($psitem.Name) was not found."
                    } else {
                        $actualStartType = [string]$service.StartType
                        if (($PSVersionTable.PSVersion.Major -lt 7) -and ($actualStartType -eq "Automatic")) {
                            $svcReg = "HKLM:\SYSTEM\CurrentControlSet\Services\$($psitem.Name)"
                            if (Test-Path -LiteralPath $svcReg) {
                                $delayedProp = Get-ItemProperty -LiteralPath $svcReg -Name "DelayedAutoStart" -ErrorAction SilentlyContinue
                                if ($null -ne $delayedProp -and [int]$delayedProp.DelayedAutoStart -eq 1) {
                                    $actualStartType = "AutomaticDelayedStart"
                                }
                            }
                        }
                        $recordedType = $actualStartType
                        if (-not ($actualStartType -eq $psitem.$($values.OriginalService))) {
                            $changeservice = $false
                        }
                    }
                } else {
                    $recordedType = [string]$psitem.$($values.OriginalService)
                }

                $recordedServiceStates.Add([pscustomobject]@{
                    Name         = [string]$psitem.Name
                    Untouched    = (-not $changeservice)
                    OriginalType = $recordedType
                })

                if ($changeservice) {
                    Set-WinUtilService -Name $psitem.Name -StartupType $psitem.$($values.Service)
                }
            }

            if ($recordedServiceStates.Count -gt 0 -and -not (Test-Path -LiteralPath $serviceStatePath -PathType Leaf)) {
                try {
                    if (-not (Test-Path -LiteralPath $serviceStateDir -PathType Container)) {
                        New-Item -Path $serviceStateDir -ItemType Directory -Force | Out-Null
                    }
                    $recordedServiceStates | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $serviceStatePath -Encoding UTF8 -Force
                } catch {
                    Write-WinUtilLog -Level "WARN" -Component "Tweaks" -Message "Servis durum yedegi kaydedilemedi ($serviceStatePath): $($_.Exception.Message)"
                }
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

        $comboEntries = @($sync.configs.tweaks.$CheckBox.registry | Where-Object { $null -ne $psitem.Values })
        if ($comboEntries.Count -gt 0 -and $undo) {
            try {
                Set-WinUtilRegistryComboState -Registry $comboEntries -Undo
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
