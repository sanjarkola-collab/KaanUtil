function Invoke-WPFButton {

    <#

    .SYNOPSIS
        Routes a button press, deciding whether it is interface work or a job

    .DESCRIPTION
        This is the one place that classifies a button. Anything that changes the system runs
        through Start-WinUtilJob, which means it gets the busy flag, the progress bar, the
        taskbar item, the console banner and the log lines without each workflow arranging that
        for itself. Anything that only changes what the interface is showing runs here and now,
        because pushing it onto a worker would just make it slower.

    .PARAMETER Button
        The name of the button that was clicked

    #>

    Param ([string]$Button)

    # Clear the progress left behind by the previous job, but never while one is running
    if (-not $sync.ActiveJob) {
        Step-WinUtilJob -Hide
    }

    # Switch-driven buttons that change the system. Anything in feature.json counts too. The
    # WPFPanel* entries are the exception only when they hand off to a Windows applet, which is
    # what a missing function means; the two that carry one change the system themselves and
    # would otherwise run their waits on the interface thread with nothing reporting them.
    #
    # This is a whitelist on purpose: window chrome and popup toggles also reach here, because
    # every Button in $sync gets wired to this function, and they must not become jobs.
    $workButtons = @(
        "WPFInstallUpgrade", "WPFAddUltPerf", "WPFRemoveUltPerf",
        "WPFUpdatesdefault", "WPFUpdatesdisable", "WPFUpdatessecurity",
        "WPFGetInstalledAppx"
    )

    $featureEntry = $sync.configs.feature.$Button
    $crysisEntry = if ($sync.configs.crysisconfig) { $sync.configs.crysisconfig.$Button } else { $null }
    # Feature installation owns its selection validation and snapshots the selection before it
    # starts a job. Wrapping it here would turn its "nothing selected" return into job success.
    $isConfigWork = $featureEntry -and $Button -ne "WPFFeatureInstall" -and
        ($Button -notlike "WPFPanel*" -or $featureEntry.function)
    $isCrysisWork = $crysisEntry -and $crysisEntry.Type -eq "Button"

    if ($isConfigWork -or $isCrysisWork -or $workButtons -contains $Button) {
        $updatesDisableConfirmed = $false
        if ($Button -eq "WPFUpdatesdisable") {
            $updatesDisableConfirmed = Confirm-WPFUpdatesdisable
            if (-not $updatesDisableConfirmed) {
                return
            }
        }

        Start-WinUtilJob -Name (Get-WinUtilButtonLabel -Button $Button) -Parameters @{
            Button = $Button
            UpdatesDisableConfirmed = $updatesDisableConfirmed
        } -ScriptBlock {
            param($Button, $UpdatesDisableConfirmed)

            Invoke-WPFButtonAction -Button $Button -UpdatesDisableConfirmed:$UpdatesDisableConfirmed
        }
        return
    }

    # A handler that throws on the interface thread would otherwise reach the user as a bare
    # message with no indication of which control produced it
    try {
        Invoke-WPFButtonAction -Button $Button
    } catch {
        Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Button '$Button'"
    }
}

function Get-WinUtilButtonLabel {
    <#
    .SYNOPSIS
        Returns the name a button's job should be reported under.

    .DESCRIPTION
        Whatever the button says is what the progress bar, the banner and the log say, so the
        wording never drifts from the interface and there is no second list to maintain. Falls
        back to the button name when there is nothing to read.
    #>
    param([string]$Button)

    $content = if ($sync.configs.feature.$Button) {
        $sync.configs.feature.$Button.Content
    } elseif ($sync.configs.crysisconfig -and $sync.configs.crysisconfig.$Button) {
        $sync.configs.crysisconfig.$Button.Content
    } else {
        $null
    }
    if (-not [string]::IsNullOrWhiteSpace($content)) {
        return $content
    }

    $control = $sync.$Button
    if ($control -and $control.Content) {
        $text = if ($control.Content -is [string]) { $control.Content } else { $control.Content.Text }
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            return ([string]$text).Trim()
        }
    }

    $fallback = ($Button -replace '^WPF', '')
    if ([string]::IsNullOrWhiteSpace($fallback)) {
        return "WinUtil"
    }
    return $fallback
}

function Invoke-WPFButtonAction {

    <#

    .SYNOPSIS
        Invokes the function associated with the clicked button

    .DESCRIPTION
        The work itself. Called by Invoke-WPFButton, either directly or from inside a job, so it
        must not concern itself with progress, busy state or banners.

    .PARAMETER Button
        The name of the button that was clicked

    #>

    Param (
        [string]$Button,
        [switch]$UpdatesDisableConfirmed
    )

    # Check if button is defined in feature config with function or InvokeScript
    if ($sync.configs.feature.$Button) {
        $buttonConfig = $sync.configs.feature.$Button

        # If button has a function defined, call it
        if ($buttonConfig.function) {
            $functionName = $buttonConfig.function
            if (Get-Command $functionName -ErrorAction SilentlyContinue) {
                & $functionName
                return
            }
        }

        # If button has InvokeScript defined, execute the scripts
        if ($buttonConfig.InvokeScript -and $buttonConfig.InvokeScript.Count -gt 0) {
            foreach ($script in $buttonConfig.InvokeScript) {
                if (-not [string]::IsNullOrWhiteSpace($script)) {
                    Invoke-Command -ScriptBlock ([scriptblock]::Create($script)) -ErrorAction Stop
                }
            }
            return
        }
    }

    # Check if button is defined in crysisconfig with function or handled by Invoke-KaanCrysisConfigAction
    if ($sync.configs.crysisconfig -and $sync.configs.crysisconfig.$Button) {
        $crysisConfig = $sync.configs.crysisconfig.$Button
        $funcName = if ($crysisConfig.function) { $crysisConfig.function } else { "Invoke-KaanCrysisConfigAction" }
        if (Get-Command $funcName -ErrorAction SilentlyContinue) {
            & $funcName -ActionKey $Button
            return
        }
    }

    # Fallback to hard-coded switch for buttons not in feature.json
    Switch -Wildcard ($Button) {
        "WPFTab*BT" {Invoke-WPFTab $Button}
        "WPFCrysisConfigClear" {
            if ($sync.selectedCrysisConfigs) {
                $sync.selectedCrysisConfigs.ToArray() | ForEach-Object {
                    if ($sync.ContainsKey($_) -and $sync.$_) { $sync.$_.IsChecked = $false }
                }
                $sync.selectedCrysisConfigs.Clear()
            }
        }
        "WPFCrysisConfigApplySelected" {
            $selected = if ($sync.selectedCrysisConfigs) { @($sync.selectedCrysisConfigs.ToArray()) } else { @() }
            if ($selected.Count -eq 0) {
                Write-Host "Uygulanacak CrysisConfig secimi bulunamadi." -ForegroundColor Yellow
                return
            }
            Start-WinUtilJob -Name "CrysisConfig Uygulaniyor" -Parameters @{ Actions = $selected; DryRun = [bool]$sync.DryRun } -ScriptBlock {
                param($Actions, $DryRun)
                Step-WinUtilJob -Percent 5 -Label "CrysisConfig baslatiliyor..."
                $total = $Actions.Count
                $i = 0
                foreach ($act in $Actions) {
                    $i++
                    $pct = [Math]::Round(($i / $total) * 90) + 5
                    Step-WinUtilJob -Percent $pct -Label "Uygulaniyor: $act"
                    Invoke-KaanCrysisConfigAction -ActionKey $act -DryRun:$DryRun
                }
                Step-WinUtilJob -Percent 100 -Label "CrysisConfig islemleri tamamlandi."
            }
        }
        "WPFCrysisTweaksClear" {
            if ($sync.selectedCrysisTweaks) {
                $sync.selectedCrysisTweaks.ToArray() | ForEach-Object {
                    if ($sync.ContainsKey($_) -and $sync.$_) { $sync.$_.IsChecked = $false }
                }
                $sync.selectedCrysisTweaks.Clear()
            }
        }
        "WPFCrysisTweaksApplySelected" {
            $selected = if ($sync.selectedCrysisTweaks) { @($sync.selectedCrysisTweaks.ToArray()) } else { @() }
            if ($selected.Count -eq 0) {
                Write-Host "Uygulanacak CrysisTweak secimi bulunamadi." -ForegroundColor Yellow
                return
            }
            Start-WinUtilJob -Name "CrysisTweaks Uygulaniyor" -Parameters @{ Tweaks = $selected; DryRun = [bool]$sync.DryRun } -ScriptBlock {
                param($Tweaks, $DryRun)
                Step-WinUtilJob -Percent 5 -Label "CrysisTweaks baslatiliyor..."
                $total = $Tweaks.Count
                $i = 0
                foreach ($twk in $Tweaks) {
                    $i++
                    $pct = [Math]::Round(($i / $total) * 90) + 5
                    Step-WinUtilJob -Percent $pct -Label "Uygulaniyor: $twk"
                    Invoke-KaanCrysisTweak -TweakKey $twk -DryRun:$DryRun
                }
                Step-WinUtilJob -Percent 100 -Label "CrysisTweaks tamamlandi."
            }
        }
        "WPFInstall" {Invoke-WPFInstall}
        "WPFUninstall" {Invoke-WPFUnInstall}
        "WPFInstallUpgrade" {Invoke-WPFInstallUpgrade}
        "WPFCollapseAllCategories" {Invoke-WPFToggleAllCategories -Action "Collapse"}
        "WPFExpandAllCategories" {Invoke-WPFToggleAllCategories -Action "Expand"}
        "WPFStandard" {Invoke-WPFPresets "Standard" -checkboxfilterpattern "WPFTweak*"}
        "WPFMinimal" {Invoke-WPFPresets "Minimal" -checkboxfilterpattern "WPFTweak*"}
        "WPFAdvanced" {Invoke-WPFPresets "Advanced" -checkboxfilterpattern "WPFTweak*"}
        "WPFClearInstallSelection" {Invoke-WPFPresets -imported $true -checkboxfilterpattern "WPFInstall*"}
        "WPFKaanAppsSelect" {Invoke-WPFKaanAppsSelect}
        "WPFBundleLicensed" {Invoke-WPFPresets -preset @("WPFInstallrevouninstaller", "WPFInstallwinrar", "WPFInstallinternetdownloadmanager", "WPFInstallofficec2r", "WPFInstallacrobatpro", "WPFInstallsysteminformer", "WPFInstalleverything", "WPFInstallunigetui") -imported $true -checkboxfilterpattern "WPFInstall*"}
        "WPFApplyLicensesNow" {
            $licRes = Install-KaanLicenses
            if ($null -ne $sync.Form) {
                if ($licRes) {
                    Show-WinUtilMessage -Message "WinRAR ve Revo Uninstaller Pro lisanslari basariyla uygulandi ve etkinlestirildi!" -Title "Kaan Lisans Motoru" -Button "OK" -Icon "Information"
                } else {
                    Show-WinUtilMessage -Message "Lisans dosyalari uygulanamadi. Lutfen 'Belgeler\Licenses' klasorunde rarreg.key veya revouninstallerpro5.lic dosyalarinizin bulundugundan emin olun." -Title "Lisans Uyarisi" -Button "OK" -Icon "Warning"
                }
            }
        }
        "WPFBundleDeveloper" {Invoke-WPFPresets -preset @("WPFInstallVSCode", "WPFInstallGit", "WPFInstallDockerDesktop", "WPFInstallNodeJS", "WPFInstallPython312", "WPFInstallBun", "WPFInstallWindowsTerminal", "WPFInstallDBeaver", "WPFInstallGitHubDesktop", "WPFInstallPostman") -imported $true -checkboxfilterpattern "WPFInstall*"}
        "WPFBundleGamer" {Invoke-WPFPresets -preset @("WPFInstallSteam", "WPFInstallDiscord", "WPFInstallOBSStudio", "WPFInstallVLC", "WPFInstall7zip", "WPFInstallSpotify", "WPFInstallBrave", "WPFInstallEpicGamesLauncher") -imported $true -checkboxfilterpattern "WPFInstall*"}
        "WPFBundleSecurity" {Invoke-WPFPresets -preset @("WPFInstallWireshark", "WPFInstallNmap", "WPFInstallSysinternals", "WPFInstallSystemInformer", "WPFInstallGit", "WPFInstallPython312", "WPFInstallPuTTY", "WPFInstall7zip") -imported $true -checkboxfilterpattern "WPFInstall*"}
        "WPFBundleOffice" {Invoke-WPFPresets -preset @("WPFInstallGoogleChrome", "WPFInstallLibreOffice", "WPFInstallSumatraPDF", "WPFInstall7zip", "WPFInstallTelegram", "WPFInstallWhatsApp") -imported $true -checkboxfilterpattern "WPFInstall*"}
        "WPFtweaksbutton" {Invoke-WPFtweaksbutton}
        "WPFOOSUbutton" {Invoke-WPFOOSU}
        "WPFAddUltPerf" {Invoke-WPFUltimatePerformance -Enable}
        "WPFRemoveUltPerf" {Invoke-WPFUltimatePerformance}
        "WPFundoall" {Invoke-WPFundoall}
        "WPFUpdatesdefault" {Invoke-WPFUpdatesdefault}
        "WPFUpdatesdisable" {Invoke-WPFUpdatesdisable -Confirmed:$UpdatesDisableConfirmed}
        "WPFUpdatessecurity" {Invoke-WPFUpdatessecurity}
        "WPFGetInstalled" {Invoke-WPFGetInstalled -CheckBox "winget"}
        "WPFGetInstalledTweaks" {Invoke-WPFGetInstalled -CheckBox "tweaks"}
        "WPFAppxRemoval" {Invoke-WPFTab "WPFTab6BT"}
        "WPFBackToTweaks" {Invoke-WPFTab "WPFTab2BT"}
        "WPFInstallSelectedAppx" {Invoke-WPFAppxInstall}
        "WPFRemoveSelectedAppx" {Invoke-WPFAppxRemoval}
        "WPFDefaultAppxSelection" {Invoke-WPFPresets "AppxDefault" -checkboxfilterpattern "WPFAppx*"}
        "WPFSelectAllAppx" {
            $sync.configs.appxHashtable.Keys | ForEach-Object {$sync.$_.IsChecked = $true}
        }
        "WPFClearAppxSelection" {
            $sync.configs.appxHashtable.Keys | ForEach-Object {$sync.$_.IsChecked = $false}
        }
        "WPFGetInstalledAppx" {
            $installedAppxPackages = Get-WinUtilInstalledAPPX
            Invoke-WPFUIThread -Parameters @{ Installed = $installedAppxPackages } -ScriptBlock {
                param($Installed)
                foreach ($appx in $sync.configs.appxHashtable.GetEnumerator()) {
                    if ($appx.Value.PackageId -in $Installed) {
                        $sync.$($appx.Key).IsChecked = $true
                    }
                }
            }
        }
        # Closing may be declined, or leave a job running that outlives the window, so the
        # goodbye belongs at the point the process actually ends rather than here
        "WPFCloseButton" {$sync.Form.Close()}
        "WPFMinimizeButton" {[Windows.SystemCommands]::MinimizeWindow($sync.Form)}
        "WPFMaximizeButton" {
            if ($sync.Form.WindowState -eq [Windows.WindowState]::Normal) {
                [Windows.SystemCommands]::MaximizeWindow($sync.Form)
            } else {
                [Windows.SystemCommands]::RestoreWindow($sync.Form)
            }
        }
        "WPFselectedAppsButton" {$sync.selectedAppsPopup.IsOpen = -not $sync.selectedAppsPopup.IsOpen}
    }
}
