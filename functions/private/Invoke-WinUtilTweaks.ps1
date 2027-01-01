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

    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        $CheckBox,
        $undo = $false,
        $KeepServiceStartup = $true
    )

    $action = if ($undo) { "Undo" } else { "Apply" }
    Write-WinUtilLog -Component "Tweaks" -Message "$action tweak: $CheckBox"
    # The counter lives in this runspace, so an error a concurrent job logs from its own
    # runspace cannot be charged to a toggle flipped on the UI thread
    $errorsBefore = [int](Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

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
        $tweakEntry = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks) {
            $sync.configs.tweaks.$CheckBox
        } else {
            $null
        }
        if ($null -ne $tweakEntry -and (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue)) {
            $osCompat = Test-KaanTweakOsCompatibility -TweakEntry $tweakEntry -TweakKey ([string]$CheckBox)
            $isCompat = if ($null -ne $osCompat -and $null -ne $osCompat.PSObject.Properties['Compatible']) {
                [bool]$osCompat.Compatible
            } elseif ($null -ne $osCompat -and $null -ne $osCompat.PSObject.Properties['IsCompatible']) {
                [bool]$osCompat.IsCompatible
            } else {
                $true
            }
            if (-not $isCompat) {
                Write-WinUtilLog -Level "WARN" -Component "Tweaks" -Message "Tweak skipped ($CheckBox): $($osCompat.Reason)"
                return
            }
        }

        $Values = @{
            Registry = "Value"
            Service = "StartupType"
            OriginalService = "OriginalType"
            ScriptType = "InvokeScript"
        }
    }

    $hasTxHelpers = [bool](Get-Command -Name 'Start-KaanRevertTransaction' -ErrorAction SilentlyContinue) -and
                    [bool](Get-Command -Name 'Add-KaanRevertStep' -ErrorAction SilentlyContinue) -and
                    [bool](Get-Command -Name 'Complete-KaanRevertTransaction' -ErrorAction SilentlyContinue)
    $hasActiveTx = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanActiveRevertTx']) -or ($null -ne $script:KaanActiveRevertTx)
    $localTx = $null
    if (-not $undo -and $hasTxHelpers -and -not $hasActiveTx) {
        try {
            $localTx = Start-KaanRevertTransaction -Name ([string]$CheckBox)
        } catch {
            $localTx = $null
        }
    }

    try {
    $tweakEntryProp = if ($null -ne $sync.configs -and $null -ne $sync.configs.tweaks) { $sync.configs.tweaks.PSObject.Properties[$CheckBox] } else { $null }
    $tweakEntryObj = if ($null -ne $tweakEntryProp) { $tweakEntryProp.Value } else { $null }
    if ($null -ne $tweakEntryObj -and $tweakEntryObj.PSObject.Properties['service'] -and $tweakEntryObj.service) {
        $safeCheckBox = ($CheckBox -creplace '[^A-Za-z0-9_.-]', '_')
        $serviceStateDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
            Get-KaanUnifiedBackupRoot
        } elseif ($null -ne $sync -and $sync.winutildir) {
            Join-Path $sync.winutildir 'backups'
        } else {
            Join-Path $env:LocalAppData 'winutil\backups'
        }
        $serviceStatePath = Join-Path $serviceStateDir ("ServiceState_{0}.json" -f $safeCheckBox)

        if ($undo) {
            if (-not (Test-Path -LiteralPath $serviceStatePath -PathType Leaf)) {
                $legacyDir = if (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue) {
                    Get-KaanLegacyBackupRoot
                } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
                    Join-Path $env:LocalAppData 'winutil\backups'
                } else {
                    $null
                }
                if (-not [string]::IsNullOrWhiteSpace($legacyDir)) {
                    $legacyPath = Join-Path $legacyDir ("ServiceState_{0}.json" -f $safeCheckBox)
                    if (Test-Path -LiteralPath $legacyPath -PathType Leaf) {
                        $serviceStatePath = $legacyPath
                    }
                }
            }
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

            $serviceRestoreErrors = 0
            $tweakEntryObj.service | ForEach-Object {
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
                    try {
                        Set-WinUtilService -Name $psitem.Name -StartupType $targetStartup
                    } catch {
                        $serviceRestoreErrors++
                        if (-not $_.Exception.Data["WinUtilErrorReported"]) {
                            Write-WinUtilErrorRecord -ErrorRecord $_ -Component "Tweaks" -Context "Undo tweak $CheckBox"
                        }
                    }
                }
            }

            if ($serviceRestoreErrors -eq 0 -and (Test-Path -LiteralPath $serviceStatePath -PathType Leaf)) {
                Remove-Item -LiteralPath $serviceStatePath -Force -ErrorAction SilentlyContinue
            }
        } else {
            $recordedServiceStates = [System.Collections.Generic.List[object]]::new()
            $tweakEntryObj.service | ForEach-Object {
                $changeservice = $true
                $recordedType = $null

                if ($KeepServiceStartup) {
                    # Check if the service exists. A typed catch on a missing service named a type
                    # .NET does not have, so a Home edition without CscService aborted the whole batch.
                    $service = Get-Service -Name $psitem.Name -ErrorAction SilentlyContinue
                    if ($null -eq $service) {
                        Write-Warning "Service $($psitem.Name) was not found."
                        $changeservice = $false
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
                    if ($hasTxHelpers) {
                        try { $null = Add-KaanRevertStep -TweakKey ([string]$CheckBox) -Type 'Service' -Name ([string]$psitem.Name) -OriginalStartType $recordedType } catch { Write-Verbose $_.Exception.Message }
                    }
                    try {
                        Set-WinUtilService -Name $psitem.Name -StartupType $psitem.$($values.Service)
                    } catch {
                        if (-not $_.Exception.Data["WinUtilErrorReported"]) {
                            Write-WinUtilErrorRecord -ErrorRecord $_ -Component "Tweaks" -Context "Apply tweak $CheckBox"
                        }
                    }
                }
            }

            if ($recordedServiceStates.Count -gt 0 -and -not (Test-Path -LiteralPath $serviceStatePath -PathType Leaf)) {
                try {
                    if (-not (Test-Path -LiteralPath $serviceStateDir -PathType Container)) {
                        New-Item -Path $serviceStateDir -ItemType Directory -Force | Out-Null
                    }
                    $svcJson = $recordedServiceStates | ConvertTo-Json -Depth 3
                    if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
                        Write-KaanAtomicTextFile -Path $serviceStatePath -Content $svcJson -Encoding ([System.Text.UTF8Encoding]::new($false))
                    } else {
                        $svcJson | Set-Content -LiteralPath $serviceStatePath -Encoding UTF8 -Force
                    }
                } catch {
                    Write-WinUtilLog -Level "WARN" -Component "Tweaks" -Message "Servis durum yedegi kaydedilemedi ($serviceStatePath): $($_.Exception.Message)"
                }
            }
        }
    }
    if ($sync.configs.tweaks.$CheckBox.registry) {
        $resolvedEditionCategory = ''
        if (-not $undo -and (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue)) {
            try {
                $sysProfile = Get-KaanSystemProfile
                if ($null -ne $sysProfile -and $null -ne $sysProfile.OS -and $null -ne $sysProfile.OS.PSObject.Properties['EditionCategory']) {
                    $resolvedEditionCategory = [string]$sysProfile.OS.EditionCategory
                }
            } catch {
                $resolvedEditionCategory = ''
            }
        }
        $sync.configs.tweaks.$CheckBox.registry | Where-Object { -not $psitem.Values } | ForEach-Object {
            # One refused value must not stop the remaining entries and tweaks. The error count
            # still marks this tweak and its job as failed.
            try {
                if (-not $undo -and $hasTxHelpers) {
                    $regType = if ($psitem.Type) { [string]$psitem.Type } else { 'DWord' }
                    try { $null = Add-KaanRevertStep -TweakKey ([string]$CheckBox) -Type 'Registry' -Path ([string]$psitem.Path) -Name ([string]$psitem.Name) -OriginalKind $regType } catch { Write-Verbose $_.Exception.Message }
                }
                $targetRegValue = $psitem.$($values.registry)
                if (-not $undo -and [string]::Equals([string]$psitem.Name, 'AllowTelemetry', [System.StringComparison]::OrdinalIgnoreCase) -and [string]$targetRegValue -eq '0') {
                    if ($resolvedEditionCategory -in @('Enterprise', 'Education', 'LTSC')) {
                        $targetRegValue = '0'
                    } elseif ($resolvedEditionCategory -in @('Home', 'Pro')) {
                        $targetRegValue = '1'
                        Write-WinUtilLog -Level "INFO" -Component "Tweaks" -Message "AllowTelemetry surumu ($resolvedEditionCategory) geregi 1 (Gerekli) olarak uygulaniyor (0 yalniz Enterprise/Education/LTSC icindir)."
                    }
                }
                Set-WinUtilRegistry -Name $psitem.Name -Path $psitem.Path -Type $psitem.Type -Value $targetRegValue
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
        if ($sync.configs.tweaks.$CheckBox.appx) {
            $hasAppxProtect = [bool](Get-Command -Name 'Test-KaanAppxProtected' -ErrorAction SilentlyContinue)
            $appxToRemove = [System.Collections.Generic.List[string]]::new()
            foreach ($pkgName in @($sync.configs.tweaks.$CheckBox.appx)) {
                if ([string]::IsNullOrWhiteSpace([string]$pkgName)) { continue }
                if ($hasAppxProtect -and (Test-KaanAppxProtected -PackageIdOrKey ([string]$pkgName))) {
                    Write-WinUtilLog -Level "WARN" -Component "Tweaks" -Message "Korumali AppX paketi atlandi: $pkgName"
                    continue
                }
                $appxToRemove.Add([string]$pkgName)
            }
            foreach ($pkgName in $appxToRemove) {
                Remove-WinUtilAPPX -Name $pkgName
            }
            if ($appxToRemove.Count -gt 0) {
                Remove-WinUtilProvisionedAPPX -PackageList @($appxToRemove)
            }
        }
    }
    } finally {
        if ($null -ne $localTx) {
            try {
                $null = Complete-KaanRevertTransaction -Transaction $localTx
            } catch {
                Write-WinUtilLog -Level "WARN" -Component "Backup" -Message "Anlik geri alma yedegi yazilamadi ($CheckBox): $($_.Exception.Message)"
            }
        }
    }
    # Ported from upstream WinUtil commit d0d39d64 (#5090): a failed step used to be followed by
    # "tweak completed"
    $errorCount = [int](Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) - $errorsBefore
    if ($errorCount -gt 0) {
        Write-WinUtilLog -Level "WARN" -Component "Tweaks" -Message "$action tweak finished with $errorCount error(s): $CheckBox"
    } else {
        Write-WinUtilLog -Component "Tweaks" -Message "$action tweak completed: $CheckBox"
    }
}
