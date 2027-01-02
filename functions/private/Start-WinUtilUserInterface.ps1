function Start-WinUtilUserInterface {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
    <#
        .SYNOPSIS
            Builds the WinUtil window, wires its event handlers and runs it to completion

        .DESCRIPTION
            This is the whole interface. It runs on the dedicated STA interface runspace that
            main.ps1 starts, so the thread that owns the window does nothing but paint and
            dispatch: every long operation goes to the worker pool through Start-WinUtilJob.

            The call blocks until the window is closed, and the interface runspace is the only
            place that is allowed to touch controls directly.
    #>

    $buildClock = [System.Diagnostics.Stopwatch]::StartNew()

    Measure-WinUtilStep -Scope "UI" -Name "load WPF assemblies" -ScriptBlock {
        [void][System.Reflection.Assembly]::LoadWithPartialName('presentationframework')
    }
    # Before any control exists: an open tooltip with the default duration stops every timer
    Set-WinUtilToolTipDuration

    [xml]$XAML = $inputXML

    # Read the XAML file
    $readerOperationSuccessful = $false # There's more cases of failure then success.
    $readerFailure = $null
    $reader = (New-Object System.Xml.XmlNodeReader $xaml)
    try {
        Measure-WinUtilStep -Scope "UI" -Name "parse XAML" -ScriptBlock {
            $sync["Form"] = [Windows.Markup.XamlReader]::Load( $reader )
        }
        $readerOperationSuccessful = $true
    } catch [System.Management.Automation.MethodInvocationException] {
        $readerFailure = $_
        Write-Host "We ran into a problem with the XAML code.  Check the syntax for this control..." -ForegroundColor Red
        Write-Host $error[0].Exception.Message -ForegroundColor Red

        If ($error[0].Exception.Message -like "*button*") {
            write-Host "Ensure your &lt;button in the `$inputXML does NOT have a Click=ButtonClick property.  PS can't handle this`n`n`n`n" -ForegroundColor Red
        }
    } catch {
        $readerFailure = $_
        Write-Host "Unable to load Windows.Markup.XamlReader. Double-check syntax and ensure .net is installed." -ForegroundColor Red
    }

    if (-NOT ($readerOperationSuccessful)) {
        Write-Host "Failed to parse xaml content using Windows.Markup.XamlReader's Load Method." -ForegroundColor Red
        Write-Host "Quitting WinUtil..." -ForegroundColor Red
        Write-WinUtilLog -Level "ERROR" -Component "UI" -Message "Failed to parse the XAML content. WinUtil cannot start."
        throw [System.InvalidOperationException]::new("Failed to parse the XAML content. WinUtil cannot start.", $readerFailure.Exception)
    }

    # Registered before any handler can run: an exception no handler catches is logged and the
    # window stays open, instead of ShowDialog rethrowing it and the session ending
    Register-WinUtilDispatcherCrashShield -Dispatcher $sync.Form.Dispatcher

    # Setup the Window to listen for Windows Theme Change events and update the KaanUtil theme.
    # State lives in Start-WinUtilUserInterface's scope (active throughout ShowDialog) because
    # PowerShell scriptblocks do not capture local variables from an exited helper function.
    $themeState = @{ LastChange = [datetime]::MinValue }
    $debounceInterval = [timespan]::FromSeconds(2)
    function Register-WinUtilThemeMessageHook {
        $sync.Form.Add_Loaded({
            $interopHelper = New-Object System.Windows.Interop.WindowInteropHelper $sync.Form
            $hwndSource = [System.Windows.Interop.HwndSource]::FromHwnd($interopHelper.Handle)
            if ($null -eq $hwndSource) { return }
            $hwndSource.AddHook({
                param([System.IntPtr]$hwnd, [int]$msg, [System.IntPtr]$wParam, [System.IntPtr]$lParam, [ref]$handled)
                $null = $hwnd, $wParam, $lParam
                try {
                    if (($msg -eq 0x001A) -and $null -ne $sync.ThemeButton -and $sync.ThemeButton.Content -eq [char]0xF08C) {
                        $currentTime = [datetime]::Now
                        if ($currentTime - $themeState.LastChange -gt $debounceInterval) {
                            Invoke-WinutilThemeChange -theme "Auto"
                            $themeState.LastChange = $currentTime
                            $handled.Value = $true
                        }
                    }
                } catch {
                    Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Window theme message hook"
                }
                return 0
            })
        })
    }
    Register-WinUtilThemeMessageHook

    if ($null -eq $sync.preferences -or -not ($sync.preferences -is [System.Collections.IDictionary])) {
        $sync.preferences = @{ theme = "Dark" }
    } elseif (-not $sync.preferences.Contains("theme") -or [string]::IsNullOrWhiteSpace([string]$sync.preferences["theme"])) {
        $sync.preferences["theme"] = "Dark"
    }
    $sync.preferences["restoringUiPreferences"] = $true
    try {
        $themeExplicit = ($sync.preferences.Contains("themeExplicit") -and [bool]$sync.preferences["themeExplicit"])
        if (Get-Command -Name "Get-KaanUiPreference" -ErrorAction SilentlyContinue) {
            try {
                $validThemes = @("Auto")
                if ($null -ne $sync.configs -and $null -ne $sync.configs.themes) {
                    $validThemes += @($sync.configs.themes.PSObject.Properties.Name | Where-Object { $_ -ne "shared" })
                }
                $savedUiPref = Get-KaanUiPreference -ValidThemes $validThemes
                if ($null -ne $savedUiPref) {
                    if (-not $themeExplicit -and -not [string]::IsNullOrWhiteSpace([string]$savedUiPref.Theme)) {
                        $sync.preferences.theme = [string]$savedUiPref.Theme
                    }
                    if ($null -ne $savedUiPref.FontScale) {
                        $restoredScale = [double]$savedUiPref.FontScale
                        if (-not [double]::IsNaN($restoredScale) -and -not [double]::IsInfinity($restoredScale) -and $restoredScale -ge 0.75 -and $restoredScale -le 2.0) {
                            $sync.FontScaleFactor = [math]::Round($restoredScale, 2)
                        }
                    }
                }
            } catch {
                if (Get-Command -Name "Write-WinUtilLog" -ErrorAction SilentlyContinue) {
                    Write-WinUtilLog -Level "WARN" -Component "UI" -Message "Saved UI preferences could not be restored: $($_.Exception.Message)"
                }
            }
        }

        Measure-WinUtilStep -Scope "UI" -Name "apply theme" -ScriptBlock {
            Invoke-WinutilThemeChange -theme $sync.preferences.theme
        }

        # No tab content is built before first paint. Invoke-WPFTab builds whichever tab it
        # activates, and ContentRendered activates the default one.
        $sync.InitializedTabs = @{}

        #===========================================================================
        # Store Form Objects In PowerShell
        #===========================================================================

        Measure-WinUtilStep -Scope "UI" -Name "map named controls" -ScriptBlock {
            $xaml.SelectNodes("//*[@Name]") | ForEach-Object {
                $foundControl = $sync["Form"].FindName($psitem.Name)
                if ($null -ne $foundControl) {
                    $sync["$($psitem.Name)"] = $foundControl
                }
            }
        }

        if ($sync.ContainsKey("FontScaleFactor") -and $null -ne $sync.FontScaleFactor -and [double]$sync.FontScaleFactor -ne 1.0) {
            if ($sync.ContainsKey("FontScalingSlider") -and $null -ne $sync["FontScalingSlider"]) {
                $sync["FontScalingSlider"].Value = [double]$sync.FontScaleFactor
            }
            if ($sync.ContainsKey("FontScalingValue") -and $null -ne $sync["FontScalingValue"]) {
                $sync["FontScalingValue"].Text = "$([math]::Round([double]$sync.FontScaleFactor * 100))%"
            }
        }
    } finally {
        if ($null -ne $sync.preferences -and $sync.preferences -is [System.Collections.IDictionary]) {
            $sync.preferences["restoringUiPreferences"] = $false
        }
    }

    # Built here so it carries this runspace's session state: posted work then runs as ordinary
    # interface code, not a much slower cross-runspace nested pipeline. Invoke-WPFUIThread is the
    # caller-facing side.
    $sync.UIDispatchDelegate = [System.Func[object, object]]{
        param($Work)

        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
        try {
            $body = [scriptblock]::Create($Work.Body)
            $parameters = $Work.Parameters
            if ($parameters -and $parameters.Count -gt 0) {
                & $body @parameters
            } else {
                & $body
            }
        } catch {
            if ($Work.PropagateErrors) {
                throw
            }
            # Fire-and-forget work has no waiting caller to report its failure.
            Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Interface work"
        }
    }

    Measure-WinUtilStep -Scope "UI" -Name "wire static button clicks" -ScriptBlock {
        # CheckBox and RadioButton also derive from ButtonBase, so the exact type name is what
        # decides, not -is
        $clickableTypes = [System.Collections.Generic.HashSet[string]]::new([string[]]@("Button", "ToggleButton"), [StringComparer]::OrdinalIgnoreCase)
        $alreadyWired = [System.Collections.Generic.HashSet[string]]::new([string[]]@($sync.Buttons), [StringComparer]::OrdinalIgnoreCase)
        $explicitClickControls = [System.Collections.Generic.HashSet[string]]::new([string[]]@(
            "SearchBarClearButton", "ThemeButton", "FontScalingButton", "FontScalingResetButton",
            "FontScalingApplyButton", "SettingsButton", "WPFHideAppliedToggle",
            "WPFKaanConfigHideApplied", "WPFKaanTweaksHideApplied",
            "WPFSearchChipAll", "WPFSearchChipBrowsers", "WPFSearchChipCommunications",
            "WPFSearchChipDevelopment", "WPFSearchChipDocument", "WPFSearchChipGames",
            "WPFSearchChipMicrosoftTools", "WPFSearchChipMultimediaTools", "WPFSearchChipProTools",
            "WPFSearchChipSelfhostedTools", "WPFSearchChipUtilities",
            "WPFWin11ISOBrowseButton", "WPFWin11ISODownloadLink", "WPFWin11ISOMountButton",
            "WPFWin11ISOModifyButton", "WPFWin11ISOCleanResetButton", "WPFWin11ISOChooseISOButton",
            "WPFWin11ISOChooseUSBButton", "WPFWin11ISORefreshUSBButton", "WPFWin11ISOWriteUSBButton"
        ), [StringComparer]::OrdinalIgnoreCase)

        $clickHandler = {
            [System.Object]$Sender = $args[0]
            Invoke-WPFButton $Sender.name
        }

        foreach ($entry in @($sync.GetEnumerator())) {
            $control = $entry.Value
            if ($null -eq $control -or -not $clickableTypes.Contains($control.GetType().Name)) {
                continue
            }
            if ($explicitClickControls.Contains([string]$entry.Key)) {
                continue
            }
            if (-not $alreadyWired.Add([string]$entry.Key)) {
                continue
            }

            $control.Add_Click($clickHandler)
            $sync.Buttons.Add($entry.Key) | Out-Null
        }
    }

    #===========================================================================
    # Setup and Show the Form
    #===========================================================================

    # Progress bar in taskbaritem > Set-WinUtilProgressbar
    $sync["Form"].TaskbarItemInfo = New-Object System.Windows.Shell.TaskbarItemInfo
    Set-WinUtilTaskbarItem -state "None"

    # Wired before the window is shown, so work queued during startup already knows to stand
    # aside for anything the user does
    Register-WinUtilInputWatch

    # Set the titlebar
    $sync["Form"].title = $sync["Form"].title + " " + $sync.version
    # Set the commands that will run when the form is closed
    $sync["Form"].Add_Closing({
        param($eventSender, $closingArgs)
        $null = $eventSender

        # The pool cannot be torn down under work that is still running: the runspace error that
        # follows is unhandled and ends the process
        if ($sync.ActiveJob -and -not $sync.ForceClose) {
            $closingArgs.Cancel = $true
            Invoke-WinUtilCloseRequest -RunningJob $sync.ActiveJob
            return
        }

        # Work that is meant to outlive the window needs the pool it is running on. main.ps1
        # waits for it and shuts the pool down once it is done.
        if ($sync.FinishInConsole) {
            Write-WinUtilLog -Component "UI" -Message "Window closing, leaving $($sync.ActiveJob) to finish in the console."
            return
        }

        # main.ps1 owns pool shutdown after the window has finished closing. Doing it from this
        # dispatcher callback can deadlock with a worker that is in its UI-thread cleanup block.
        Write-WinUtilLog -Component "UI" -Message "Window closing; the main thread will shut down the worker pool."
    })

    # Attach the event handler to the Click event
    $sync.SearchBarClearButton.Add_Click({
        $sync.SearchBar.Text = ""
        $sync.SearchBarClearButton.Visibility = "Collapsed"

        # Focus the search bar after clearing the text
        $sync.SearchBar.Focus()
        $sync.SearchBar.SelectAll()
    })

    # add some shortcuts for people that don't like clicking
    function Invoke-WinUtilFontScaleStep([double]$Step) {
        $baseScale = if ($sync.ContainsKey("FontScalingSlider") -and $null -ne $sync["FontScalingSlider"]) {
            [double]$sync["FontScalingSlider"].Value
        } elseif ($sync.ContainsKey("FontScaleFactor") -and $null -ne $sync["FontScaleFactor"]) {
            [double]$sync["FontScaleFactor"]
        } else {
            1.0
        }
        $nextScale = [math]::Round([math]::Max(0.75, [math]::Min(2.0, $baseScale + $Step)), 2)
        $currentApplied = if ($sync.ContainsKey("FontScaleFactor") -and $null -ne $sync["FontScaleFactor"]) { [math]::Round([double]$sync["FontScaleFactor"], 2) } else { 1.0 }
        if ($nextScale -eq [math]::Round($baseScale, 2) -and $nextScale -eq $currentApplied) {
            return
        }
        if ($sync.ContainsKey("FontScalingSlider") -and $null -ne $sync["FontScalingSlider"]) {
            $sync["FontScalingSlider"].Value = $nextScale
        }
        Invoke-WinUtilFontScaling -ScaleFactor $nextScale
        if (Get-Command -Name "Save-KaanUiPreference" -ErrorAction SilentlyContinue) {
            [void](Save-KaanUiPreference -FontScale $nextScale)
        }
    }

    $commonKeyEvents = {
        $keyEventArgs = $_
        $modifiers = $keyEventArgs.KeyboardDevice.Modifiers

        # Diagnostics, help, and open-popup dismissal remain responsive even while a background job runs
        if ($modifiers -eq [Windows.Input.ModifierKeys]::None -and $keyEventArgs.Key -eq "F1") {
            if (Get-Command -Name "Show-KaanShortcutsDialog" -ErrorAction SilentlyContinue) {
                Show-KaanShortcutsDialog
            }
            $keyEventArgs.Handled = $true
            return
        }
        if ($modifiers -eq [Windows.Input.ModifierKeys]::Control -and $keyEventArgs.Key -eq "L") {
            if (Get-Command -Name "Show-KaanSessionLogDialog" -ErrorAction SilentlyContinue) {
                Show-KaanSessionLogDialog
            }
            $keyEventArgs.Handled = $true
            return
        }

        if ($modifiers -eq [Windows.Input.ModifierKeys]::None -and $keyEventArgs.Key -eq "Escape") {
            $anyPopupOpen = ($null -ne $sync.SettingsPopup -and $sync.SettingsPopup.IsOpen) -or
                            ($null -ne $sync.ThemePopup -and $sync.ThemePopup.IsOpen) -or
                            ($null -ne $sync.FontScalingPopup -and $sync.FontScalingPopup.IsOpen)
            if ($anyPopupOpen) {
                Invoke-WPFPopup -Action "Hide" -Popups @("Settings", "Theme", "FontScaling")
                $keyEventArgs.Handled = $true
                return
            }
        }

        if ($sync.ActiveJob) {
            return
        }

        # Clear search text on Escape when no popup is open
        if ($modifiers -eq [Windows.Input.ModifierKeys]::None -and $keyEventArgs.Key -eq "Escape" -and $null -ne $sync.SearchBar -and -not [string]::IsNullOrEmpty($sync.SearchBar.Text)) {
            $sync.SearchBar.Text = ""
            $keyEventArgs.Handled = $true
            return
        }

        # Handle Alt key combinations for navigation. The letter is the first one of the Turkish
        # label each tab's tooltip names (Uygulamalar, Optimizasyon, Yapilandirma, Guncellemeler,
        # Windows ISO, Ag & Guvenlik, Ileri Optimizasyon); I, T, D and K stay as aliases.
        # Handled also suppresses the Windows warning sound.
        if ($modifiers -eq [Windows.Input.ModifierKeys]::Alt) {
            switch ($keyEventArgs.SystemKey) {
                { $_ -in "U", "I" } { if ($null -eq $sync.WPFTab1BT -or $sync.WPFTab1BT.IsEnabled) { Invoke-WPFButton "WPFTab1BT" }; $keyEventArgs.Handled = $true } # Uygulamalar (Install)
                { $_ -in "O", "T" } { Invoke-WPFButton "WPFTab2BT"; $keyEventArgs.Handled = $true } # Optimizasyon (Tweaks)
                "Y" { Invoke-WPFButton "WPFTab3BT"; $keyEventArgs.Handled = $true } # Yapilandirma (Config)
                "G" { Invoke-WPFTab "WPFTab4BT"; $keyEventArgs.Handled = $true } # Guncellemeler (Updates)
                "W" { Invoke-WPFTab "WPFTab5BT"; $keyEventArgs.Handled = $true } # Windows ISO
                { $_ -in "A", "D" } { Invoke-WPFButton "WPFTab7BT"; $keyEventArgs.Handled = $true } # Ag & Guvenlik (KaanConfig)
                { $_ -in "C", "K" } { Invoke-WPFButton "WPFTab8BT"; $keyEventArgs.Handled = $true } # Ileri Optimizasyon (KaanTweaks)
                "S" { Invoke-WPFButton "WPFTab9BT"; $keyEventArgs.Handled = $true } # Ayarlar (Settings)
            }
        }
        # Handle Ctrl key combinations for specific actions
        if ($modifiers -eq [Windows.Input.ModifierKeys]::Control) {
            switch ($keyEventArgs.Key) {
                { $_ -in "F", "K" } {
                    if ($null -ne $sync.SearchBar -and $sync.SearchBar.Visibility -eq [System.Windows.Visibility]::Visible) {
                        [void]$sync.SearchBar.Focus()
                        $sync.SearchBar.SelectAll()
                    }
                    $keyEventArgs.Handled = $true
                }
                { $_ -in "D1", "NumPad1" } {
                    if ($null -eq $sync.WPFTab1BT -or $sync.WPFTab1BT.IsEnabled) { Invoke-WPFButton "WPFTab1BT" }
                    $keyEventArgs.Handled = $true
                }
                { $_ -in "D2", "NumPad2" } { Invoke-WPFButton "WPFTab2BT"; $keyEventArgs.Handled = $true }
                { $_ -in "D3", "NumPad3" } { Invoke-WPFButton "WPFTab3BT"; $keyEventArgs.Handled = $true }
                { $_ -in "D4", "NumPad4" } { Invoke-WPFTab "WPFTab4BT"; $keyEventArgs.Handled = $true }
                { $_ -in "D5", "NumPad5" } { Invoke-WPFTab "WPFTab5BT"; $keyEventArgs.Handled = $true }
                { $_ -in "D6", "NumPad6" } { Invoke-WPFTab "WPFTab6BT"; $keyEventArgs.Handled = $true }
                { $_ -in "D7", "NumPad7" } { Invoke-WPFButton "WPFTab7BT"; $keyEventArgs.Handled = $true }
                { $_ -in "D8", "NumPad8" } { Invoke-WPFButton "WPFTab8BT"; $keyEventArgs.Handled = $true }
                { $_ -in "D9", "NumPad9" } { Invoke-WPFButton "WPFTab9BT"; $keyEventArgs.Handled = $true }
                "Q" { $this.Close(); $keyEventArgs.Handled = $true } # Close the application
                { $_ -in "D0", "NumPad0" } {
                    if ($sync.ContainsKey("FontScalingSlider") -and $null -ne $sync["FontScalingSlider"]) {
                        $sync["FontScalingSlider"].Value = 1.0
                    }
                    Invoke-WinUtilFontScaling -ScaleFactor 1.0
                    if (Get-Command -Name "Save-KaanUiPreference" -ErrorAction SilentlyContinue) {
                        [void](Save-KaanUiPreference -FontScale 1.0)
                    }
                    $keyEventArgs.Handled = $true
                }
            }
        }
        $ctrlShiftModifiers = [Windows.Input.ModifierKeys]::Control -bor [Windows.Input.ModifierKeys]::Shift
        if ($modifiers -eq $ctrlShiftModifiers -and $keyEventArgs.Key -eq "T") {
            $cycleOrder = @("Auto", "Dark", "Light", "Midnight", "Catppuccin", "Nord", "Emerald", "Obsidian", "Sepia")
            $curTheme = if ($null -ne $sync.preferences -and -not [string]::IsNullOrWhiteSpace([string]$sync.preferences.theme)) { [string]$sync.preferences.theme } else { "Auto" }
            $curIdx = -1
            for ($ti = 0; $ti -lt $cycleOrder.Count; $ti++) {
                if ([string]::Equals($cycleOrder[$ti], $curTheme, [StringComparison]::OrdinalIgnoreCase)) { $curIdx = $ti; break }
            }
            $nextTheme = $cycleOrder[($curIdx + 1) % $cycleOrder.Count]
            Invoke-WinutilThemeChange -theme $nextTheme
            if (Get-Command -Name "Save-KaanUiPreference" -ErrorAction SilentlyContinue) {
                [void](Save-KaanUiPreference -Theme $nextTheme)
            }
            $keyEventArgs.Handled = $true
        }
        if ($modifiers -eq [Windows.Input.ModifierKeys]::Control -or $modifiers -eq $ctrlShiftModifiers) {
            switch ($keyEventArgs.Key) {
                { $_ -in "OemPlus", "Add" } { Invoke-WinUtilFontScaleStep 0.05; $keyEventArgs.Handled = $true }
                { $_ -in "OemMinus", "Subtract" } { Invoke-WinUtilFontScaleStep -0.05; $keyEventArgs.Handled = $true }
            }
        }
    }
    $sync["Form"].Add_PreViewKeyDown($commonKeyEvents)
    $sync["Form"].Add_PreviewMouseWheel({
        if ([Windows.Input.Keyboard]::Modifiers -eq [Windows.Input.ModifierKeys]::Control) { Invoke-WinUtilFontScaleStep $(if ($_.Delta -gt 0) { 0.05 } else { -0.05 }); $_.Handled = $true }
    })

    $sync["Form"].Add_MouseLeftButtonDown({
        Invoke-WPFPopup -Action "Hide" -Popups @("Settings", "Theme", "FontScaling")
    })

    if ($sync.ContainsKey("WPFAdvViewCrysis") -and $null -ne $sync["WPFAdvViewCrysis"]) {
        $sync["WPFAdvViewCrysis"].Add_Checked({
            if ($sync["WPFCrysisViewContainer"]) { $sync["WPFCrysisViewContainer"].Visibility = [System.Windows.Visibility]::Visible }
            if ($sync["WPFAtlasViewContainer"]) { $sync["WPFAtlasViewContainer"].Visibility = [System.Windows.Visibility]::Collapsed }
            if ($sync["WPFKaanTweaksActionBar"]) { $sync["WPFKaanTweaksActionBar"].Visibility = [System.Windows.Visibility]::Visible }
        })
    }
    if ($sync.ContainsKey("WPFAdvViewAtlas") -and $null -ne $sync["WPFAdvViewAtlas"]) {
        $sync["WPFAdvViewAtlas"].Add_Checked({
            if ($sync["WPFCrysisViewContainer"]) { $sync["WPFCrysisViewContainer"].Visibility = [System.Windows.Visibility]::Collapsed }
            if ($sync["WPFAtlasViewContainer"]) { $sync["WPFAtlasViewContainer"].Visibility = [System.Windows.Visibility]::Visible }
            if ($sync["WPFKaanTweaksActionBar"]) { $sync["WPFKaanTweaksActionBar"].Visibility = [System.Windows.Visibility]::Collapsed }
            if (Get-Command -Name 'Update-KaanAtlasStatusBadges' -ErrorAction SilentlyContinue) {
                $null = Update-KaanAtlasStatusBadges
            }
        })
    }
    if ($sync.ContainsKey("WPFDpiEngineCombo") -and $null -ne $sync["WPFDpiEngineCombo"]) {
        $sync["WPFDpiEngineCombo"].Add_SelectionChanged({
            $engItem = $sync["WPFDpiEngineCombo"].SelectedItem
            $engTag = if ($null -ne $engItem) { [string]$engItem.Tag } else { 'GoodbyeDPI' }
            $profCombo = $sync["WPFDpiProfileCombo"]
            if ($null -eq $profCombo) { return }
            $profCombo.Items.Clear()
            $profiles = if ($engTag -eq 'Zapret') {
                @(
                    @{ Label = "Türkiye Genel (Önerilen — multisplit + QUIC)"; Tag = "TurkiyeGenel" },
                    @{ Label = "Türk Telekom / TTNET (TTL=3 multidisorder)"; Tag = "TurkTelekom" },
                    @{ Label = "Superonline (TTL'siz multidisorder)"; Tag = "Superonline" },
                    @{ Label = "Agresif (Son Çare — fake TLS)"; Tag = "Aggressive" },
                    @{ Label = "Otomatik ISS Algıla"; Tag = "Auto-Select" }
                )
            } else {
                @(
                    @{ Label = "Türkiye Genel (Önerilen)"; Tag = "TurkiyeGenel" },
                    @{ Label = "Türk Telekom / TTNET (E-Devlet Uyumlu)"; Tag = "TurkTelekom" },
                    @{ Label = "Superonline Alternatif 1 (TTL'siz + Quad9)"; Tag = "SuperonlineAlt1" },
                    @{ Label = "Superonline Alternatif 2 (Sade)"; Tag = "SuperonlineAlt2" },
                    @{ Label = "Agresif (Son Çare, QUIC Kapalı)"; Tag = "Aggressive" },
                    @{ Label = "Otomatik ISS Algıla"; Tag = "Auto-Select" }
                )
            }
            foreach ($p in $profiles) {
                $ci = [System.Windows.Controls.ComboBoxItem]::new()
                $ci.Content = $p.Label
                $ci.Tag = $p.Tag
                [void]$profCombo.Items.Add($ci)
            }
            if ($profCombo.Items.Count -gt 0) { $profCombo.SelectedIndex = 0 }
        })
    }
    if ($sync.ContainsKey("WPFSettingsThemeCombo") -and $null -ne $sync["WPFSettingsThemeCombo"]) {
        $activeTheme = if ($sync.preferences -and $sync.preferences.theme) { [string]$sync.preferences.theme } else { 'Dark' }
        foreach ($ti in $sync["WPFSettingsThemeCombo"].Items) {
            if ([string]::Equals([string]$ti.Tag, $activeTheme, [StringComparison]::OrdinalIgnoreCase)) {
                $sync["WPFSettingsThemeCombo"].SelectedItem = $ti
                break
            }
        }
        $sync["WPFSettingsThemeCombo"].Add_SelectionChanged({
            $item = $sync["WPFSettingsThemeCombo"].SelectedItem
            if ($null -ne $item -and -not [string]::IsNullOrWhiteSpace([string]$item.Tag)) {
                Invoke-WinutilThemeChange -theme ([string]$item.Tag)
                if (Get-Command -Name 'Save-KaanUiPreference' -ErrorAction SilentlyContinue) {
                    [void](Save-KaanUiPreference -Theme ([string]$item.Tag))
                }
            }
        })
    }
    if ($sync.ContainsKey("WPFSettingsLanguageCombo") -and $null -ne $sync["WPFSettingsLanguageCombo"]) {
        $activeLang = if ($sync.Language) { [string]$sync.Language } elseif ($sync.preferences -and $sync.preferences.locale) { [string]$sync.preferences.locale } else { 'tr-TR' }
        foreach ($li in $sync["WPFSettingsLanguageCombo"].Items) {
            if ([string]::Equals([string]$li.Tag, $activeLang, [StringComparison]::OrdinalIgnoreCase)) {
                $sync["WPFSettingsLanguageCombo"].SelectedItem = $li
                break
            }
        }
        $sync["WPFSettingsLanguageCombo"].Add_SelectionChanged({
            $item = $sync["WPFSettingsLanguageCombo"].SelectedItem
            if ($null -ne $item -and -not [string]::IsNullOrWhiteSpace([string]$item.Tag)) {
                $langTag = [string]$item.Tag
                $sync.preferences.locale = $langTag
                if (Get-Command -Name 'Set-KaanLanguage' -ErrorAction SilentlyContinue) {
                    $null = Set-KaanLanguage -Language $langTag
                }
            }
        })
    }

    if ($sync.ContainsKey("GridBesideNavDockPanel") -and $null -ne $sync["GridBesideNavDockPanel"]) {
        $sync["GridBesideNavDockPanel"].Add_MouseLeftButtonDown({
            param($titleBarSender, $e)
            $null = $titleBarSender
            $src = $e.OriginalSource -as [System.Windows.DependencyObject]
            while ($null -ne $src) {
                if ($src -is [System.Windows.Controls.Primitives.ButtonBase] -or
                    $src -is [System.Windows.Controls.Primitives.TextBoxBase] -or
                    $src -is [System.Windows.Controls.Slider] -or
                    $src -is [System.Windows.Controls.ComboBox]) {
                    return
                }
                $src = [System.Windows.Media.VisualTreeHelper]::GetParent($src)
            }
            if ($e.ClickCount -eq 2) {
                if ($sync["Form"].WindowState -eq [Windows.WindowState]::Normal) {
                    [Windows.SystemCommands]::MaximizeWindow($sync.Form)
                } else {
                    [Windows.SystemCommands]::RestoreWindow($sync.Form)
                }
                return
            }
            if ([System.Windows.Input.Mouse]::LeftButton -eq [System.Windows.Input.MouseButtonState]::Pressed) {
                try { $sync["Form"].DragMove() } catch { $null = $_ }
            }
        })
    }

    $sync["Form"].Add_Deactivated({
        Invoke-WPFPopup -Action "Hide" -Popups @("Settings", "Theme", "FontScaling")
    })

    $sync["Form"].Add_StateChanged({
        if ($null -eq $sync["WPFMainGrid"]) { return }
        if ($sync["Form"].WindowState -eq [System.Windows.WindowState]::Maximized) {
            $borderThickness = [System.Windows.SystemParameters]::WindowResizeBorderThickness
            $sync["WPFMainGrid"].Margin = [System.Windows.Thickness]::new(
                $borderThickness.Left + 4,
                $borderThickness.Top + 4,
                $borderThickness.Right + 4,
                $borderThickness.Bottom + 4
            )
        } else {
            $sync["WPFMainGrid"].Margin = [System.Windows.Thickness]::new(0)
        }
    })

    $clampWindowToWorkArea = {
        if ($null -eq $sync -or $null -eq $sync.Form) { return }
        $workArea = [System.Windows.SystemParameters]::WorkArea
        if ($workArea.Width -le 0 -or $workArea.Height -le 0) { return }
        $sync.Form.MinWidth = [Math]::Min([double]$sync.Form.MinWidth, $workArea.Width)
        $sync.Form.MinHeight = [Math]::Min([double]$sync.Form.MinHeight, $workArea.Height)

        if ($sync.Form.WindowState -eq [System.Windows.WindowState]::Maximized) {
            if ($null -ne $sync["WPFMainGrid"]) {
                $borderThickness = [System.Windows.SystemParameters]::WindowResizeBorderThickness
                $sync["WPFMainGrid"].Margin = [System.Windows.Thickness]::new(
                    $borderThickness.Left + 4,
                    $borderThickness.Top + 4,
                    $borderThickness.Right + 4,
                    $borderThickness.Bottom + 4
                )
            }
        } else {
            if ($sync.Form.ActualWidth -gt $workArea.Width -or $sync.Form.Width -gt $workArea.Width) {
                $sync.Form.Width = $workArea.Width
                $sync.Form.Left = $workArea.Left
            }
            if ($sync.Form.ActualHeight -gt $workArea.Height -or $sync.Form.Height -gt $workArea.Height) {
                $sync.Form.Height = $workArea.Height
                $sync.Form.Top = $workArea.Top
            }
            if ($sync.Form.Left -lt $workArea.Left) { $sync.Form.Left = $workArea.Left }
            if ($sync.Form.Top -lt $workArea.Top) { $sync.Form.Top = $workArea.Top }
            if (($sync.Form.Top + $sync.Form.ActualHeight) -gt $workArea.Bottom) {
                $sync.Form.Top = [Math]::Max($workArea.Top, $workArea.Bottom - $sync.Form.ActualHeight)
            }
            if (($sync.Form.Left + $sync.Form.ActualWidth) -gt $workArea.Right) {
                $sync.Form.Left = [Math]::Max($workArea.Left, $workArea.Right - $sync.Form.ActualWidth)
            }
        }
    }

    $displayChangedHandler = [System.EventHandler]{
        param($dispSender, $dispArgs)
        $null = $dispSender, $dispArgs
        if ($null -ne $sync -and $null -ne $sync.Form -and $sync.Form.Dispatcher) {
            $null = $sync.Form.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [Action]{
                try { & $clampWindowToWorkArea } catch { Write-Verbose $_.Exception.Message }
            })
        }
    }
    try {
        [Microsoft.Win32.SystemEvents]::add_DisplaySettingsChanged($displayChangedHandler)
        $sync["Form"].Add_Closed({
            try { [Microsoft.Win32.SystemEvents]::remove_DisplaySettingsChanged($displayChangedHandler) } catch { Write-Verbose $_.Exception.Message }
        })
    } catch {
        Write-Verbose "DisplaySettingsChanged hook unavailable: $($_.Exception.Message)"
    }

    $sync["Form"].Add_ContentRendered({
        # WPF native primary work-area dimensions in DIPs (excludes Windows taskbar, High-DPI safe)
        & $clampWindowToWorkArea

        if ($PARAM_OFFLINE) {
            # Show offline banner
            $sync.WPFOfflineBanner.Visibility = [System.Windows.Visibility]::Visible

            # Disable the install tab
            $sync.WPFTab1BT.IsEnabled = $false
            $sync.WPFTab1BT.Opacity = 0.5
            $sync.WPFTab1BT.ToolTip = "Uygulama kurulumu için internet bağlantısı gereklidir."

            # The install action buttons are generated with the Install tab, so
            # Initialize-WinUtilInstallTabControls disables them when that tab is built

            # Show offline indicator
            Write-Host "Offline mode detected - Install tab disabled." -ForegroundColor Yellow

            # Optionally switch to a different tab if install tab was going to be default
            # A start tab that fails to build must not skip the rest of startup below (the
            # DryRun banner, the status bar, the warmup); the crash shield would only log it
            try { Invoke-WPFTab "WPFTab2BT" -Yield } catch { Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Baslangic sekmesi acilamadi" }  # Switch to Tweaks tab instead
        }
        else {
            if ($sync.Offline -eq $true -and $sync.WPFOfflineBanner) {
                $sync.WPFOfflineBanner.Visibility = [System.Windows.Visibility]::Visible
            }
            # Online - ensure install tab is enabled
            $sync.WPFTab1BT.IsEnabled = $true
            $sync.WPFTab1BT.Opacity = 1.0
            $sync.WPFTab1BT.ToolTip = "Uygulamalar (Alt+U)"
            # A start tab that fails to build must not skip the rest of startup below (the
            # DryRun banner, the status bar, the warmup); the crash shield would only log it
            if ($sync.StartTab -eq "WPFTab2BT") {
                # The startup probe found no internet: open where everything works offline. The
                # Install tab stays usable for local work; Install and Upgrade say they need the
                # internet when clicked (Test-WinUtilOfflineBlocked).
                try { Invoke-WPFTab "WPFTab2BT" -Yield } catch { Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Baslangic sekmesi acilamadi" }
            } else {
                try { Invoke-WPFTab "WPFTab1BT" -Yield } catch { Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Baslangic sekmesi acilamadi" }  # Default to install tab
            }
        }

        # A -DryRun launch has to show it from the first frame: the switch on, the banner visible
        Update-KaanDryRunIndicator
        Update-WinUtilStatusBar

        $sync["Form"].Focus()
        $sync["Form"].Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [action]{ Initialize-WinUtilRunspacePool | Out-Null }) | Out-Null
        # The toggle states are read on a worker ahead of the Tweaks build (warm-up below), once no
        # tab is being built (see Start-WinUtilToggleStatusPrefetch)
        Invoke-WinUtilWhenIdle -DelayMilliseconds 250 -Callback {
            try { Start-WinUtilToggleStatusPrefetch -AfterTabBuilds } catch { Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Toggle status prefetch" }
        }
        $sync["Form"].Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [action]{
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
            Set-WinUtilTaskbarItem -overlay "logo"
        }) | Out-Null
        # Rounded native frame & Mica backdrop; compiles its DWM declaration once, so after the first paint
        $sync["Form"].Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [action]{
            $mainBg = $sync.Form.Resources["MainBackgroundColor"]
            $isDark = $true
            if ($mainBg -is [System.Windows.Media.SolidColorBrush]) {
                $c = $mainBg.Color
                $luma = (0.299 * [double]$c.R) + (0.587 * [double]$c.G) + (0.114 * [double]$c.B)
                $isDark = ($luma -lt 128.0)
            }
            Set-WinUtilWindowChrome -Dark:$isDark
        }) | Out-Null
        # The unopened tabs are built once the window has had 1.5 s to itself: started with the
        # first frame, the builds held the thread exactly while the user first clicked around.
        # A tab clicked before then is built on the click.
        Invoke-WinUtilWhenIdle -DelayMilliseconds 1500 -Callback { Start-WinUtilTabWarmup }
    })

    # The SearchBarTimer is used to delay the search operation until the user has stopped typing for a short period
    # This prevents the ui from stuttering when the user types quickly as it dosnt need to update the ui for every keystroke

    $searchBarTimer = New-Object System.Windows.Threading.DispatcherTimer
    $searchBarTimer.Interval = [TimeSpan]::FromMilliseconds(300)
    $searchBarTimer.IsEnabled = $false

    $searchBarTimer.add_Tick({
        $searchBarTimer.Stop()
        # Typed while the tab is still being built in slices: its build applies the search text
        # once complete; filtering the half-made panels now races that build
        if (Test-WinUtilTabBuilding -TabName $sync.currentTab) {
            return
        }
        switch ($sync.currentTab) {
            "Install" {
                Find-AppsByNameOrDescription -SearchString $sync.SearchBar.Text -Categories $sync.SelectedAppCategories.ToArray()
            }
            "Tweaks" {
                Find-TweaksByNameOrDescription -SearchString $sync.SearchBar.Text
            }
            "AppX" {
                Find-TweaksByNameOrDescription -SearchString $sync.SearchBar.Text
            }
            "Config" {
                Find-TweaksByNameOrDescription -SearchString $sync.SearchBar.Text
            }
            { $_ -in @("KaanConfig", "KaanTweaks", "CrysisConfig", "CrysisTweaks") } {
                if (Get-Command -Name 'Invoke-KaanCrysisSearch' -ErrorAction SilentlyContinue) {
                    Invoke-KaanCrysisSearch -TabName $sync.currentTab
                }
            }
        }
    })
    $sync["SearchBar"].Add_TextChanged({
        # The magnifier sits at the left edge of the box and stays; only the clear button follows
        # the text
        if ($sync.SearchBar.Text -ne "") {
            $sync.SearchBarClearButton.Visibility = "Visible"
        } else {
            $sync.SearchBarClearButton.Visibility = "Collapsed"
        }

        if ($searchBarTimer.IsEnabled) {
            $searchBarTimer.Stop()
        }
        $searchBarTimer.Start()
    })

    $applyLiveTweakFilters = {
        if (Test-WinUtilTabBuilding -TabName $sync.currentTab) {
            return
        }
        $searchText = if ($null -ne $sync.SearchBar) { [string]$sync.SearchBar.Text } else { "" }
        if ($sync.currentTab -in @("Tweaks", "AppX")) {
            Find-TweaksByNameOrDescription -SearchString $searchText
        } elseif ($sync.currentTab -in @("KaanConfig", "KaanTweaks", "CrysisConfig", "CrysisTweaks")) {
            if (Get-Command -Name 'Invoke-KaanCrysisSearch' -ErrorAction SilentlyContinue) {
                Invoke-KaanCrysisSearch -TabName $sync.currentTab
            }
        }
    }
    if ($null -ne $sync["WPFRiskFilter"]) {
        $sync["WPFRiskFilter"].Add_SelectionChanged($applyLiveTweakFilters)
    }
    if ($null -ne $sync["WPFHideAppliedToggle"]) {
        $sync["WPFHideAppliedToggle"].Add_Click($applyLiveTweakFilters)
    }
    if ($null -ne $sync["WPFKaanConfigRiskFilter"]) {
        $sync["WPFKaanConfigRiskFilter"].Add_SelectionChanged($applyLiveTweakFilters)
    }
    if ($null -ne $sync["WPFKaanTweaksRiskFilter"]) {
        $sync["WPFKaanTweaksRiskFilter"].Add_SelectionChanged($applyLiveTweakFilters)
    }
    if ($null -ne $sync["WPFKaanConfigHideApplied"]) {
        $sync["WPFKaanConfigHideApplied"].Add_Click($applyLiveTweakFilters)
    }
    if ($null -ne $sync["WPFKaanTweaksHideApplied"]) {
        $sync["WPFKaanTweaksHideApplied"].Add_Click($applyLiveTweakFilters)
    }

    # Category filter chips. The chip carries its category in Tag, so one handler covers all of them.
    $sync.AppCategoryChips = @(
        @{ Name = "WPFSearchChipAll";             Category = "" }
        @{ Name = "WPFSearchChipBrowsers";        Category = "Browsers" }
        @{ Name = "WPFSearchChipCommunications";  Category = "Communications" }
        @{ Name = "WPFSearchChipDevelopment";     Category = "Development" }
        @{ Name = "WPFSearchChipDocument";        Category = "Document" }
        @{ Name = "WPFSearchChipGames";           Category = "Games" }
        @{ Name = "WPFSearchChipMicrosoftTools";  Category = "Microsoft Tools" }
        @{ Name = "WPFSearchChipMultimediaTools"; Category = "Multimedia Tools" }
        @{ Name = "WPFSearchChipProTools";        Category = "Pro Tools" }
        @{ Name = "WPFSearchChipSelfhostedTools"; Category = "Selfhosted Tools" }
        @{ Name = "WPFSearchChipUtilities";       Category = "Utilities" }
    )
    $sync.SelectedAppCategories = [System.Collections.Generic.List[string]]::new()

    foreach ($appCategoryChip in $sync.AppCategoryChips) {
        $sync[$appCategoryChip.Name].Tag = $appCategoryChip.Category
        $sync[$appCategoryChip.Name].Add_Click({ Invoke-WinUtilAppCategoryChip -Chip $this })
    }

    $sync["Form"].Add_Loaded({
        param($e)
        $null = $e
        # The navigation pane narrows to an icon rail, so the content keeps a usable width down to here
        $sync.Form.MinWidth = "960"
        $sync["Form"].MaxWidth = [Double]::PositiveInfinity
        $sync["Form"].MaxHeight = [Double]::PositiveInfinity
    })

    # Navigation pane: labels from 1180 px of window width, an icon rail below that. Two resources
    # drive it (NavPaneWidth, NavLabelVisibility); a theme change does not reset them.
    $sync["Form"].Add_SizeChanged({
        param($eventSender, $sizeArgs)
        $null = $eventSender
        if (-not $sizeArgs.WidthChanged) {
            return
        }
        $compact = $sizeArgs.NewSize.Width -lt 1180
        $isCompact = $sync.Form.Resources["NavLabelVisibility"] -eq [System.Windows.Visibility]::Collapsed
        if ($compact -ne $isCompact) {
            $sync.Form.Resources["NavLabelVisibility"] = if ($compact) { [System.Windows.Visibility]::Collapsed } else { [System.Windows.Visibility]::Visible }
            $sync.Form.Resources["NavPaneWidth"] = if ($compact) { [double]60 } else { [double]212 }
        }
    })

    Measure-WinUtilStep -Scope "UI" -Name "build nav logo" -ScriptBlock {
        $NavLogoPanel = $sync["Form"].FindName("NavLogoPanel")
        if ($null -ne $NavLogoPanel) {
            $NavLogoPanel.Children.Add((Invoke-WinUtilAssets -Type "logo" -Size 25)) | Out-Null
        }
    }

    $sync["Form"].Add_Activated({
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
        Set-WinUtilTaskbarItem -overlay "logo"
    })

    function Register-WinUtilHeaderPopups {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
        $sync["ThemeButton"].Add_Click({
            Invoke-WPFPopup -PopupActionTable @{ "Settings" = "Hide"; "Theme" = "Toggle"; "FontScaling" = "Hide" }
        })
        foreach ($themeChoice in @(
            @{ Control = "AutoThemeMenuItem";       Theme = "Auto" }
            @{ Control = "DarkThemeMenuItem";       Theme = "Dark" }
            @{ Control = "LightThemeMenuItem";      Theme = "Light" }
            @{ Control = "MidnightThemeMenuItem";   Theme = "Midnight" }
            @{ Control = "CatppuccinThemeMenuItem"; Theme = "Catppuccin" }
            @{ Control = "NordThemeMenuItem";       Theme = "Nord" }
            @{ Control = "EmeraldThemeMenuItem";    Theme = "Emerald" }
            @{ Control = "ObsidianThemeMenuItem";   Theme = "Obsidian" }
            @{ Control = "SepiaThemeMenuItem";      Theme = "Sepia" }
        )) {
            if ($null -eq $sync[$themeChoice.Control]) { continue }
            $selectedTheme = $themeChoice.Theme
            $sync[$themeChoice.Control].Add_Click({
                Invoke-WPFPopup -Action "Hide" -Popups @("Theme")
                Invoke-WinutilThemeChange -theme $selectedTheme
                if (Get-Command -Name "Save-KaanUiPreference" -ErrorAction SilentlyContinue) {
                    [void](Save-KaanUiPreference -Theme $selectedTheme)
                }
            }.GetNewClosure())
        }

        $sync["SettingsButton"].Add_Click({
            Invoke-WPFPopup -PopupActionTable @{ "Settings" = "Toggle"; "Theme" = "Hide"; "FontScaling" = "Hide" }
        })
        $sync["ImportMenuItem"].Add_Click({
            Invoke-WPFPopup -Action "Hide" -Popups @("Settings")
            Invoke-WPFImpex -type "import"
        })
        $sync["ExportMenuItem"].Add_Click({
            Invoke-WPFPopup -Action "Hide" -Popups @("Settings")
            Invoke-WPFImpex -type "export"
        })
        $sync["ExportEnvironmentReportMenuItem"].Add_Click({
            Invoke-WPFPopup -Action "Hide" -Popups @("Settings")
            Invoke-WPFExportEnvironmentReport
        })
        if ($null -ne $sync["SessionLogMenuItem"]) {
            $sync["SessionLogMenuItem"].Add_Click({
                Invoke-WPFPopup -Action "Hide" -Popups @("Settings")
                if (Get-Command -Name 'Show-KaanSessionLogDialog' -ErrorAction SilentlyContinue) {
                    Show-KaanSessionLogDialog
                }
            })
        }
        if ($null -ne $sync["ShortcutsMenuItem"]) {
            $sync["ShortcutsMenuItem"].Add_Click({
                Invoke-WPFPopup -Action "Hide" -Popups @("Settings")
                if (Get-Command -Name 'Show-KaanShortcutsDialog' -ErrorAction SilentlyContinue) {
                    Show-KaanShortcutsDialog
                }
            })
        }
        if ($null -ne $sync["WPFStatusText"]) {
            $sync["WPFStatusText"].Add_MouseLeftButtonUp({
                if (Get-Command -Name 'Show-KaanSessionLogDialog' -ErrorAction SilentlyContinue) {
                    Show-KaanSessionLogDialog
                }
            })
        }
        $sync["AboutMenuItem"].Add_Click({
            Invoke-WPFPopup -Action "Hide" -Popups @("Settings")
            $authorInfo = @"
<b>KaanUtil Pro v$($sync.version)</b>
Windows 10 / 11 Gelişmiş Optimizasyon & Güvenlik Paketi

<b>Geliştirici & Mimari:</b> Kaan (@Diab0)
<b>Motor:</b> KaanUtil Native Core
<b>Özellikler:</b> Sistem Ayarları, DPI & DNS Yönetimi, Uygulama Mağazası, Sistem Teşhis & Doktoru
<b>Telif:</b> Açık Kaynak Topluluk Sürümü
"@
            Show-KaanCustomDialog -Title "KaanUtil Pro Hakkında" -Message $authorInfo
        })
        $sync["DocumentationMenuItem"].Add_Click({
            Invoke-WPFPopup -Action "Hide" -Popups @("Settings")
            $readmePath = if ($sync.KaanRoot) { Join-Path $sync.KaanRoot "README.md" } else { $null }
            if ($readmePath -and (Test-Path -LiteralPath $readmePath)) {
                Start-Process "notepad.exe" -ArgumentList @('"{0}"' -f $readmePath)
            } else {
                Show-KaanCustomDialog -Title "Dokümantasyon" -Message "KaanUtil Pro kılavuzu ve belgeleri proje dizininde yer almaktadır."
            }
        })
        $sync["SponsorMenuItem"].Add_Click({
            Invoke-WPFPopup -Action "Hide" -Popups @("Settings")
            $authorInfo = "<b>KaanUtil Pro Geliştirici & Katkıda Bulunanlar:</b>`n`n"
            try {
                foreach ($sponsor in (Invoke-WinUtilSponsors)) {
                    $authorInfo += "• $sponsor`n"
                }
            } catch {
                $authorInfo += "Bilgiler yüklenirken hata oluştu: $_`n"
            }
            Show-KaanCustomDialog -Title "Geliştirici & Proje Bilgisi" -Message $authorInfo -EnableScroll $true
        })

        $sync["FontScalingButton"].Add_Click({
            Invoke-WPFPopup -PopupActionTable @{ "Settings" = "Hide"; "Theme" = "Hide"; "FontScaling" = "Toggle" }
        })
        $sync["FontScalingSlider"].Add_ValueChanged({
            param($slider, $valueArgs)
            $null = $valueArgs
            $percentage = [math]::Round($slider.Value * 100)
            $sync.FontScalingValue.Text = "$percentage%"
        })
        $sync["FontScalingResetButton"].Add_Click({
            $sync.FontScalingSlider.Value = 1.0
            $sync.FontScalingValue.Text = "100%"
            Invoke-WinUtilFontScaling -ScaleFactor 1.0
            if (Get-Command -Name "Save-KaanUiPreference" -ErrorAction SilentlyContinue) {
                [void](Save-KaanUiPreference -FontScale 1.0)
            }
        })
        $sync["FontScalingApplyButton"].Add_Click({
            $chosenScale = [math]::Round([double]$sync.FontScalingSlider.Value, 2)
            Invoke-WinUtilFontScaling -ScaleFactor $chosenScale
            if (Get-Command -Name "Save-KaanUiPreference" -ErrorAction SilentlyContinue) {
                [void](Save-KaanUiPreference -FontScale $chosenScale)
            }
            Invoke-WPFPopup -Action "Hide" -Popups @("FontScaling")
        })
    }
    Register-WinUtilHeaderPopups

    # Win11ISO Tab button handlers
    $sync["WPFWin11ISOBrowseButton"].Add_Click({
        Invoke-WinUtilISOBrowse
    })

    $sync["WPFWin11ISODownloadLink"].Add_Click({
        Start-Process "https://www.microsoft.com/software-download/windows11"
    })

    $sync["WPFWin11ISOMountButton"].Add_Click({
        Invoke-WinUtilISOMountAndVerify
    })

    $sync["WPFWin11ISOModifyButton"].Add_Click({
        Invoke-WinUtilISOModify
    })

    $sync["WPFWin11ISOChooseISOButton"].Add_Click({
        $sync["WPFWin11ISOOptionUSB"].Visibility = "Collapsed"
        Invoke-WinUtilISOExport
    })

    $sync["WPFWin11ISOChooseUSBButton"].Add_Click({
        $sync["WPFWin11ISOOptionUSB"].Visibility = "Visible"
        Invoke-WinUtilISORefreshUSBDrives
    })

    $sync["WPFWin11ISORefreshUSBButton"].Add_Click({
        Invoke-WinUtilISORefreshUSBDrives
    })

    $sync["WPFWin11ISOWriteUSBButton"].Add_Click({
        Invoke-WinUtilISOWriteUSB
    })

    $sync["WPFWin11ISOCleanResetButton"].Add_Click({
        Invoke-WinUtilISOCleanAndReset
    })

    $buildClock.Stop()
    Write-WinUtilLog -Level "DEBUG" -Component "UI" -Message "Interface built in $($buildClock.ElapsedMilliseconds) ms, showing the window."
    Write-WinUtilTimingSummary -Scope "UI" -TotalMilliseconds $buildClock.ElapsedMilliseconds

    # Input priority runs behind everything already queued, so this fires at the first moment
    # the window could actually service a click
    $sync["Form"].Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Input, [action]{
        $sinceStart = [int]((Get-Date) - $sync.StartedAt).TotalMilliseconds
        Write-WinUtilLog -Level "DEBUG" -Component "UI" -Message "timing: interface ready for input $sinceStart ms after start."
    }) | Out-Null

    $sync["Form"].ShowDialog() | Out-Null

    # ShowDialog returns once the window is gone; stop the dispatcher so this runspace can close
    [System.Windows.Threading.Dispatcher]::CurrentDispatcher.InvokeShutdown()
}
