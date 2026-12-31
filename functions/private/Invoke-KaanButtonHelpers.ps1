function Invoke-WPFCrysisButton {
    <#
    .SYNOPSIS
        Runs one CrysisConfig action (a button or a switch) as a job.

    .DESCRIPTION
        A switch has already moved when this runs; its new state is read here, on the interface
        thread, and handed to the action as -ToggleState. A switch that cannot run (another job
        is busy, the user declined) is put back where it was, so it keeps showing the machine's
        state.

        An entry marked Risk 'irreversible' asks first, outside DryRun.

    .PARAMETER Button
        The control that was clicked.

    .PARAMETER ActionKey
        The crysisconfig.json entry to run. The button itself unless it is an alias.
    #>
    param(
        [Parameter(Mandatory)][string]$Button,
        [Parameter(Mandatory)][string]$ActionKey
    )

    $entry = if ($sync.configs.crysisconfig) { $sync.configs.crysisconfig.$ActionKey } else { $null }
    $toggleStates = @{}
    $control = $sync[$Button]
    $isSwitch = $null -ne $entry -and $entry.Type -eq "ToggleButton" -and
        $null -ne $control -and $null -ne $control.PSObject.Properties['IsChecked']
    if ($isSwitch) {
        $toggleStates[$ActionKey] = $control.IsChecked -eq $true
    }

    $putSwitchBack = {
        if ($isSwitch) {
            $control.IsChecked = -not $toggleStates[$ActionKey]
        }
    }

    # Nothing can start beside a running job; saying so here, before the job layer refuses,
    # is what lets a switch be put back
    if ($sync.ActiveJob) {
        & $putSwitchBack
        Show-WinUtilMessage -Message "$($sync.ActiveJob) hala calisiyor. Baska bir islem baslatmadan once bitmesini bekleyin." -Title "KaanUtil" -Button "OK" -Icon "Warning" | Out-Null
        return
    }

    $label = Get-WinUtilButtonLabel -Button $Button
    if ($null -ne $entry -and [string]$entry.Risk -eq "irreversible" -and -not ($sync.DryRun -eq $true)) {
        $answer = Show-WinUtilMessage -Message "'$label' GERI ALINAMAZ; KaanUtil onceki durumu geri getiremez. Devam edilsin mi?" -Title "KaanUtil - geri alinamaz islem" -Button "YesNo" -Icon "Warning"
        if ("$answer" -ne "Yes") {
            & $putSwitchBack
            Write-WinUtilLog -Component "CrysisConfig" -Message "'$label' kullanici tarafindan iptal edildi."
            return
        }
    }

    Start-KaanCrysisApplyJob -Kind "Configs" -Keys @($ActionKey) -Name $label -ToggleStates $toggleStates
}

function Invoke-WPFCrysisPreset {
    <#
    .SYNOPSIS
        Selects the CrysisTweaks or CrysisConfig entries of a preset on that tab.

    .DESCRIPTION
        The Standart, Minimal and Gelismis buttons on the Crysis tabs read the same preset.json
        lists as the Tweaks tab's buttons, but take only their own tab's entries. That tab's
        selection is replaced; the other tabs keep theirs. Nothing is applied until
        'Secilenleri Uygula' is pressed.

    .PARAMETER Kind
        Tweaks for the CrysisTweaks tab, Configs for the CrysisConfig tab.

    .PARAMETER Preset
        The preset name in preset.json.
    #>
    param(
        [Parameter(Mandatory)][ValidateSet("Tweaks", "Configs")][string]$Kind,
        [Parameter(Mandatory)][string]$Preset
    )

    $listName = if ($Kind -eq "Tweaks") { "selectedCrysisTweaks" } else { "selectedCrysisConfigs" }
    $presetProperty = if ($null -ne $sync.configs.preset) { $sync.configs.preset.PSObject.Properties[$Preset] } else { $null }
    if ($null -eq $presetProperty) {
        Show-WinUtilMessage -Message "'$Preset' adli hazir ayar preset.json icinde yok. Mevcut secim degistirilmedi." -Title "KaanUtil - Hazir Ayar" -Button "OK" -Icon "Warning" | Out-Null
        throw "There is no preset called '$Preset'."
    }
    $keys = @($presetProperty.Value | Where-Object { (Resolve-WinUtilSelectionKey -Key ([string]$_)).List -eq $listName })

    # Replace this tab's selection, as the Tweaks tab's preset buttons replace theirs
    if ($sync[$listName]) {
        $sync[$listName].ToArray() | ForEach-Object {
            if ($sync.ContainsKey($_) -and $sync.$_) { $sync.$_.IsChecked = $false }
        }
        $sync[$listName].Clear()
    }
    if ($keys.Count -gt 0) {
        Invoke-WPFPresets -preset $keys -imported $true -checkboxfilterpattern "**"
    }
    if (Get-Command Update-KaanCrysisSelectionCount -ErrorAction SilentlyContinue) {
        Update-KaanCrysisSelectionCount -TabName $(if ($Kind -eq "Tweaks") { "CrysisTweaks" } else { "CrysisConfig" })
    }
    Write-WinUtilLog -Component "Presets" -Message "'$($presetProperty.Name)' hazir ayarindan $($keys.Count) Crysis$Kind ogesi secildi."
}

function Invoke-WPFCrysisSelectAll {
    <#
    .SYNOPSIS
        Selects all checkbox entries on the CrysisTweaks or CrysisConfig tab that can be applied together.

    .DESCRIPTION
        An ExclusiveGroup is a pick-one set (GoodbyeDPI profiles, DNS provider, Sysmon rule set):
        its entries undo each other, and Get-KaanSelectionPlan refuses a run that holds two of
        them. Selecting every member would make the next 'Secilenleri Uygula' always refused, so
        the entries of a group with more than one checkbox on the tab are left for the user to
        choose from. An entry that is alone in its group has no rival and is still selected.
    #>
    param(
        [Parameter(Mandatory)][ValidateSet("Tweaks", "Configs")][string]$Kind
    )

    $configData = if ($Kind -eq "Tweaks") { $sync.configs.crysistweaks } else { $sync.configs.crysisconfig }
    if ($null -eq $configData) { return }

    # The Crysis configs are flat: one entry per key, with its Category and Panel inside it. A key
    # starting with '_' is metadata, and only an entry drawn as a checkbox can be selected.
    $candidates = [System.Collections.Generic.List[object]]::new()
    $groupSizes = [System.Collections.Hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($entryProp in $configData.PSObject.Properties) {
        $itemKey = $entryProp.Name
        if ($itemKey.StartsWith('_', [System.StringComparison]::Ordinal)) { continue }
        if ($sync.ContainsKey($itemKey) -and ($sync.$itemKey -is [System.Windows.Controls.CheckBox])) {
            $groupProperty = $entryProp.Value.PSObject.Properties['ExclusiveGroup']
            $group = if ($null -ne $groupProperty) { [string]$groupProperty.Value } else { '' }
            $candidates.Add([pscustomobject]@{ Key = $itemKey; Group = $group })
            if (-not [string]::IsNullOrWhiteSpace($group)) { $groupSizes[$group] = 1 + [int]$groupSizes[$group] }
        }
    }

    # Same rule as Get-KaanSelectionPlan: a group is only a conflict with two or more members
    $keys = [System.Collections.Generic.List[string]]::new()
    $skipped = 0
    foreach ($candidate in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($candidate.Group) -and $groupSizes[$candidate.Group] -gt 1) {
            $skipped++
            continue
        }
        $keys.Add($candidate.Key)
    }

    if ($keys.Count -gt 0) {
        Invoke-WPFPresets -preset $keys -imported $true -checkboxfilterpattern "**"
    }
    if (Get-Command Update-KaanCrysisSelectionCount -ErrorAction SilentlyContinue) {
        Update-KaanCrysisSelectionCount -TabName $(if ($Kind -eq "Tweaks") { "CrysisTweaks" } else { "CrysisConfig" })
    }
    $skippedNote = if ($skipped -gt 0) { "; birbirini dislayan $skipped oge (ExclusiveGroup) secilmedi, bunlardan birini siz secin" } else { "" }
    Write-WinUtilLog -Component "Presets" -Message "Crysis$Kind sekmesindeki $($keys.Count) oge secildi$skippedNote."
}

function Invoke-WPFCrysisApply {
    <#
    .SYNOPSIS
        Plans, confirms and starts the CrysisTweaks or CrysisConfig selection.

    .DESCRIPTION
        Runs on the interface thread before any job starts, so every refusal is a message and
        nothing has changed:
          - two entries of one ExclusiveGroup refuse the whole run; the second would undo the
            first (Get-KaanSelectionPlan);
          - an entry that writes a registry value another selected entry writes differently is
            left out of this run and logged;
          - entries run DNS first, GoodbyeDPI second, the rest after;
          - Risk 'irreversible' entries are confirmed outside DryRun: Yes runs them, No runs the
            rest without them, Cancel runs nothing.
        The selection itself is never changed.

        With -Undo the selection is reversed instead: CrysisConfig entries that have no undo
        (Get-KaanCrysisConfigUndoKind) are named and left out, and nothing is confirmed,
        since an undo puts back what an earlier run changed.

    .PARAMETER Kind
        Tweaks for $sync.selectedCrysisTweaks, Configs for $sync.selectedCrysisConfigs.

    .PARAMETER Undo
        Reverse the selected entries rather than apply them.
    #>
    param(
        [Parameter(Mandatory)]
        [ValidateSet("Tweaks", "Configs")]
        [string]$Kind,

        [switch]$Undo
    )

    $listName = if ($Kind -eq "Tweaks") { "selectedCrysisTweaks" } else { "selectedCrysisConfigs" }
    $title = if ($Kind -eq "Tweaks") { "CrysisTweaks" } else { "CrysisConfig" }
    $selected = @(@($sync[$listName]) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { [string]$_ })

    if ($selected.Count -eq 0) {
        Write-WinUtilLog -Level "WARN" -Component $title -Message "Uygulanacak $title secimi yok."
        Show-WinUtilMessage -Message "Once $title sekmesinden en az bir oge secin." -Title "KaanUtil - $title" -Button "OK" -Icon "Information" | Out-Null
        return
    }

    if ($Undo) {
        $keys = $selected
        if ($Kind -eq "Configs") {
            $noUndo = @($selected | Where-Object { $null -eq (Get-KaanCrysisConfigUndoKind -ActionKey $_) })
            if ($noUndo.Count -gt 0) {
                $keys = @($selected | Where-Object { $noUndo -notcontains $_ })
                $noUndoText = (@($noUndo) | ForEach-Object { "- $(Get-WinUtilButtonLabel -Button $_)" }) -join "`r`n"
                Write-WinUtilLog -Level "WARN" -Component $title -Message "Geri almasi olmayan secimler atlandi: $($noUndo -join ', ')"
                Show-WinUtilMessage -Message "Asagidaki secimlerin geri almasi yok; atlanacak:`r`n`r`n$noUndoText" -Title "KaanUtil - $title geri alma" -Button "OK" -Icon "Information" | Out-Null
            }
        }
        if ($keys.Count -eq 0) {
            Write-WinUtilLog -Level "WARN" -Component $title -Message "Geri alinacak oge kalmadi."
            return
        }
        Start-KaanCrysisApplyJob -Kind $Kind -Keys $keys -Name "$title geri alma" -Undo
        return
    }

    $plan = Get-KaanSelectionPlan -SelectedKeys $selected -Component $title

    if (@($plan.Exclusive).Count -gt 0) {
        $detail = (@($plan.Exclusive) | ForEach-Object { "- $($_.Group): " + (@($_.Labels) -join " / ") }) -join "`r`n"
        Write-WinUtilLog -Level "WARN" -Component $title -Message "Ayni gruptan birden fazla secim, hicbir sey uygulanmadi: $((@($plan.Exclusive) | ForEach-Object { "$($_.Group) ($(@($_.Keys) -join ', '))" }) -join '; ')"
        Show-WinUtilMessage -Message "Ayni gruptan yalniz BIR oge secilebilir; ard arda calisirlarsa sonuncusu digerini geri alir. Catisan secimler:`r`n`r`n$detail`r`n`r`nHicbir sey uygulanmadi." -Title "KaanUtil - catisan secim" -Button "OK" -Icon "Warning" | Out-Null
        return
    }

    $keys = @($plan.Ordered)
    $irreversible = @($plan.Irreversible)
    if ($irreversible.Count -gt 0 -and -not ($sync.DryRun -eq $true)) {
        $listText = (@($irreversible) | ForEach-Object { "- $($plan.Labels[$_])" }) -join "`r`n"
        $answer = Show-WinUtilMessage -Message "Asagidaki ayarlar GERI ALINAMAZ; KaanUtil onceki durumu geri getiremez:`r`n`r`n$listText`r`n`r`nEvet: hepsini uygula`r`nHayir: bunlari atla, digerlerini uygula`r`nIptal: hicbirini uygulama" -Title "KaanUtil - geri alinamaz islem" -Button "YesNoCancel" -Icon "Warning"
        switch ("$answer") {
            "Yes" {
                Write-WinUtilLog -Component $title -Message "Geri alinamaz ayarlar onaylandi: $($irreversible -join ', ')"
            }
            "No" {
                $keys = @($keys | Where-Object { $irreversible -notcontains $_ })
                Write-WinUtilLog -Component $title -Message "Geri alinamaz ayarlar atlandi: $($irreversible -join ', ')"
            }
            default {
                Write-WinUtilLog -Component $title -Message "$title uygulamasi kullanici tarafindan iptal edildi."
                return
            }
        }
    }

    if ($keys.Count -eq 0) {
        Write-WinUtilLog -Level "WARN" -Component $title -Message "Plandan sonra uygulanacak oge kalmadi."
        return
    }

    Start-KaanCrysisApplyJob -Kind $Kind -Keys $keys -Name $title
}

function Start-KaanCrysisApplyJob {
    <#
    .SYNOPSIS
        Runs CrysisTweaks or CrysisConfig entries as one job, each isolated from the others.

    .DESCRIPTION
        Every entry runs in its own try/catch, so one that throws cannot skip the rest. An entry
        whose handler returns $false or throws is logged as an error and counted against the
        job (Test-KaanActionFailed: a $false, or a result object whose Success is $false);
        when the handler already logged its own ERROR the entry is not counted a second
        time. If any entry failed the job ends failed, naming each one, rather than with a
        checkmark.

        DryRun is read once here and handed to every handler as -DryRun, so it cannot change
        halfway through. A switch whose action failed, or ran in DryRun, is put back to the
        state it showed before, since nothing changed.

    .PARAMETER Kind
        Tweaks runs Invoke-KaanCrysisTweak, Configs runs Invoke-KaanCrysisConfigAction (or the
        entry's own "function").

    .PARAMETER Keys
        The entries, in the order they should run.

    .PARAMETER Name
        What the job is reported as.

    .PARAMETER ToggleStates
        For switches: entry -> the state the user switched it to. Passed as -ToggleState.

    .PARAMETER Undo
        Passed to every handler as -Undo.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("Tweaks", "Configs")]
        [string]$Kind,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Keys,

        [string]$Name,

        [hashtable]$ToggleStates = @{},

        [switch]$Undo
    )

    if ([string]::IsNullOrWhiteSpace($Name)) {
        $Name = if ($Kind -eq "Tweaks") { "CrysisTweaks" } else { "CrysisConfig" }
    }
    $keyList = @($Keys | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($keyList.Count -eq 0) {
        Write-WinUtilLog -Level "WARN" -Component $Name -Message "Uygulanacak oge yok."
        return
    }

    $isDryRun = ($null -ne $sync -and $sync.DryRun -eq $true)
    $modeText = if ($isDryRun) { " [DryRun]" } else { "" }
    $verb = if ($Undo) { "geri alinacak" } else { "uygulanacak" }
    Write-WinUtilLog -Component $Name -Message "$($keyList.Count) oge sirayla $verb$($modeText): $($keyList -join ', ')"

    Start-WinUtilJob -Name $Name -Description "$Name calisiyor$modeText" -Parameters @{
        Keys = $keyList
        Kind = $Kind
        JobTitle = $Name
        DryRun = $isDryRun
        ToggleStates = $ToggleStates
        Undo = [bool]$Undo
    } -ScriptBlock {
        param($Keys, $Kind, $JobTitle, $DryRun, $ToggleStates, $Undo)

        $total = @($Keys).Count
        $done = 0
        $succeededCount = 0
        $failed = New-Object System.Collections.Generic.List[string]
        $source = if ($Kind -eq "Tweaks") { $sync.configs.crysistweaks } else { $sync.configs.crysisconfig }
        $defaultHandler = if ($Kind -eq "Tweaks") { "Invoke-KaanCrysisTweak" } else { "Invoke-KaanCrysisConfigAction" }

        $batchTx = $null
        $batchTxCompleted = $false
        $hasTxHelpers = (Test-Path -LiteralPath 'Function:\Start-KaanRevertTransaction') -and
                        (Test-Path -LiteralPath 'Function:\Complete-KaanRevertTransaction')
        if (-not $DryRun -and -not $Undo -and $hasTxHelpers) {
            try {
                $batchTx = Start-KaanRevertTransaction -Name $JobTitle -DryRun:$false
            } catch {
                $batchTx = $null
            }
        }

        try {
            $stepVerb = if ($Undo) { "Geri aliniyor" } else { "Uygulaniyor" }
            foreach ($key in @($Keys)) {
                Step-WinUtilJob -Status "$($stepVerb): $key ($($done + 1)/$total)" -Percent ([int](($done / $total) * 100))

                $entry = if ($null -ne $source) { $source.PSObject.Properties[$key] } else { $null }
                $handler = if ($null -ne $entry -and -not [string]::IsNullOrWhiteSpace([string]$entry.Value.function)) { [string]$entry.Value.function } else { $defaultHandler }
                $hasToggleState = $null -ne $ToggleStates -and $ToggleStates.ContainsKey($key)

                $arguments = @{ DryRun = [bool]$DryRun }
                if ($Undo) { $arguments.Undo = $true }
                if ($Kind -eq "Tweaks" -or $handler -eq "Invoke-KaanCrysisTweak") { $arguments.TweakKey = $key } else { $arguments.ActionKey = $key }
                if ($hasToggleState) { $arguments.ToggleState = [bool]$ToggleStates[$key] }

                $errorsBefore = [int](Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
                $succeeded = $true
                try {
                    $output = @(& $handler @arguments)
                    # $false anywhere, or a result object with Success = $false (New-KaanResult)
                    if (Test-KaanActionFailed $output) {
                        $succeeded = $false
                        # A handler that logged its own ERROR has already been counted
                        $alreadyCounted = [int](Get-Variable -Name 'WinUtilJobErrorCount' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) -gt $errorsBefore
                        Write-WinUtilLog -Level "ERROR" -Detail:$alreadyCounted -Component $JobTitle -Message "$key basarisiz oldu."
                    }
                } catch {
                    $succeeded = $false
                    $alreadyReported = $_.Exception.Data["WinUtilErrorReported"] -eq $true
                    Write-WinUtilErrorRecord -ErrorRecord $_ -Component $JobTitle -Context $key -DetailOnly:$alreadyReported
                }

                if (-not $succeeded) {
                    $failed.Add($key)
                } else {
                    $succeededCount++
                }

                if ($hasToggleState -and (-not $succeeded -or $DryRun)) {
                    Invoke-WPFUIThread -Async -Parameters @{ ControlName = $key; State = -not [bool]$ToggleStates[$key] } -ScriptBlock {
                        param($ControlName, $State)
                        $control = $sync[$ControlName]
                        if ($null -ne $control -and $null -ne $control.PSObject.Properties['IsChecked']) {
                            $control.IsChecked = $State
                        }
                    }
                }

                $done++
                Step-WinUtilJob -Percent ([int](($done / $total) * 100))
            }

            if ($null -ne $batchTx) {
                try {
                    if ($succeededCount -gt 0 -or $batchTx.Steps.Count -gt 0) {
                        $null = Complete-KaanRevertTransaction -Transaction $batchTx
                    } else {
                        $null = Complete-KaanRevertTransaction -Transaction $batchTx -Cancel
                    }
                } catch {
                    Write-WinUtilLog -Level "WARN" -Component $JobTitle -Message "Toplu geri alma yedegi kaydedilemedi: $($_.Exception.Message)"
                } finally {
                    $batchTxCompleted = $true
                }
            }
        } finally {
            if ($null -ne $batchTx -and -not $batchTxCompleted -and (Test-Path -LiteralPath 'Function:\Complete-KaanRevertTransaction')) {
                try {
                    $null = Complete-KaanRevertTransaction -Transaction $batchTx -Cancel
                } catch {
                    Write-Verbose $_.Exception.Message
                }
            }
        }

        # The cards' "Uygulandi" badges and the summary were re-read only when the tab was entered
        # again, so an apply or undo left them showing the old state. DryRun changed nothing.
        if (-not $DryRun) {
            Invoke-WPFUIThread -Async -Parameters @{ TabName = $(if ($Kind -eq "Tweaks") { "CrysisTweaks" } else { "CrysisConfig" }) } -ScriptBlock {
                param($TabName)
                Update-KaanCrysisStatusBadges -TabName $TabName
            }
        }

        if ($failed.Count -gt 0) {
            $failure = [System.InvalidOperationException]::new("$($failed.Count)/$total oge basarisiz: $($failed -join ', ')")
            # Every entry above was logged and counted already; the job layer only reports this
            $failure.Data["WinUtilErrorReported"] = $true
            throw $failure
        }
    }
}
