function Invoke-WinutilThemeChange {
    <#
    .SYNOPSIS
        Applies the KaanUtil theme: Auto (follows Windows), Dark or Light.

    .DESCRIPTION
        This function toggles the theme of the user interface between 'Light' and 'Dark' modes,
        modifying various UI elements such as colors, margins, corner radii, font families, etc.
        If the '-init' switch is used, it initializes the theme based on the system's current dark mode setting.

    .EXAMPLE
        Invoke-WinutilThemeChange
        # Toggles the theme between 'Light' and 'Dark'.


    #>
    param (
        [string]$theme = "Auto"
    )

    function Set-WinutilTheme {
        <#
        .SYNOPSIS
            Applies the specified theme to the application's user interface.

        .DESCRIPTION
            This internal function applies the given theme by setting the relevant properties
            like colors, font families, corner radii, etc., in the UI. It uses the
            'Set-ThemeResourceProperty' helper function to modify the application's resources.

        .PARAMETER currentTheme
            The name of the theme to be applied. Common values are "Light", "Dark", or "shared".
        #>
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param (
            [string]$currentTheme
        )

        function Set-WinUtilThemeResourceProperty {
            <#
            .SYNOPSIS
                Sets a specific UI property in the application's resources.

            .DESCRIPTION
                This helper function sets a property (e.g., color, margin, corner radius) in the
                application's resources, based on the provided type and value. It includes
                error handling to manage potential issues while setting a property.

            .PARAMETER Name
                The name of the resource property to modify (e.g., "MainBackgroundColor", "ButtonBackgroundMouseoverColor").

            .PARAMETER Value
                The value to assign to the resource property (e.g., "#FFFFFF" for a color).

            .PARAMETER Type
                The type of the resource, such as "ColorBrush", "CornerRadius", "GridLength", or "FontFamily".
            #>
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
            param($Name, $Value, $Type)
            try {
                # Set the resource property based on its type
                $sync.Form.Resources[$Name] = switch ($Type) {
                    "ColorBrush" {
                        # Frozen: a theme brush is never modified, only replaced, and a frozen
                        # brush is shared by every control that uses it without change tracking
                        $brush = [Windows.Media.SolidColorBrush]::new($Value)
                        if ($brush.CanFreeze) { $brush.Freeze() }
                        $brush
                    }
                    "Color" {
                        # Convert hex string to RGB values
                        $hexColor = $Value.TrimStart("#")
                        $r = [Convert]::ToInt32($hexColor.Substring(0,2), 16)
                        $g = [Convert]::ToInt32($hexColor.Substring(2,2), 16)
                        $b = [Convert]::ToInt32($hexColor.Substring(4,2), 16)
                        [Windows.Media.Color]::FromRgb($r, $g, $b)
                    }
                    "CornerRadius" { [System.Windows.CornerRadius]::new($Value) }
                    "GridLength" { [System.Windows.GridLength]::new($Value) }
                    "Thickness" {
                        # Parse the Thickness value (supports 1, 2, or 4 inputs)
                        $values = $Value -split ","
                        switch ($values.Count) {
                            1 { [System.Windows.Thickness]::new([double]$values[0]) }
                            2 { [System.Windows.Thickness]::new([double]$values[0], [double]$values[1]) }
                            4 { [System.Windows.Thickness]::new([double]$values[0], [double]$values[1], [double]$values[2], [double]$values[3]) }
                        }
                    }
                    "FontFamily" { [Windows.Media.FontFamily]::new($Value) }
                    "Double" { [double]$Value }
                    default { $Value }
                }
            }
            catch {
                # Log a warning if there's an issue setting the property
                Write-Warning "Failed to set property $($Name): $_"
            }
        }

        # Retrieve all theme properties from the theme configuration
        $themeProperties = $sync.configs.themes.$currentTheme.PSObject.Properties
        foreach ($themeProperty in $themeProperties) {
            # Apply properties that deal with colors
            if ($themeProperty.Name -like "*color*") {
                Set-WinUtilThemeResourceProperty -Name $themeProperty.Name -Value $themeProperty.Value -Type "ColorBrush"
                # For certain color properties, also set complementary values (e.g., BorderColor -> CBorderColor) This is required because e.g DropShadowEffect requires a <Color> and not a <SolidColorBrush> object
                if ($themeProperty.Name -in @("BorderColor", "ButtonBackgroundMouseoverColor")) {
                    Set-WinUtilThemeResourceProperty -Name "C$($themeProperty.Name)" -Value $themeProperty.Value -Type "Color"
                }
            }
            # Apply corner radius properties
            elseif ($themeProperty.Name -like "*Radius*") {
                Set-WinUtilThemeResourceProperty -Name $themeProperty.Name -Value $themeProperty.Value -Type "CornerRadius"
            }
            # Apply row height properties
            elseif ($themeProperty.Name -like "*RowHeight*") {
                Set-WinUtilThemeResourceProperty -Name $themeProperty.Name -Value $themeProperty.Value -Type "GridLength"
            }
            # Apply thickness or margin properties
            elseif (($themeProperty.Name -like "*Thickness*") -or ($themeProperty.Name -like "*margin")) {
                Set-WinUtilThemeResourceProperty -Name $themeProperty.Name -Value $themeProperty.Value -Type "Thickness"
            }
            # Apply font family properties
            elseif ($themeProperty.Name -like "*FontFamily*") {
                Set-WinUtilThemeResourceProperty -Name $themeProperty.Name -Value $themeProperty.Value -Type "FontFamily"
            }
            # Apply any other properties as doubles (numerical values)
            else {
                Set-WinUtilThemeResourceProperty -Name $themeProperty.Name -Value $themeProperty.Value -Type "Double"
            }
        }
    }

    $sync.preferences.theme = $theme
    Set-WinutilTheme -currentTheme "shared"

    $themeLabels = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $themeLabels["Auto"]       = "Otomatik (Windows)"
    $themeLabels["Dark"]       = "Koyu (Klasik)"
    $themeLabels["Light"]      = "Açık (Fluent)"
    $themeLabels["Midnight"]   = "Gece Yarısı"
    $themeLabels["Catppuccin"] = "Catppuccin Mocha"
    $themeLabels["Nord"]       = "Nord"
    $themeLabels["Emerald"]    = "Zümrüt"
    $themeLabels["Obsidian"]   = "Obsidyen (OLED)"
    $themeLabels["Sepia"]      = "Sıcak Kağıt"

    $availableThemes = @()
    if ($null -ne $sync.configs -and $null -ne $sync.configs.themes) {
        $availableThemes = @($sync.configs.themes.PSObject.Properties.Name | Where-Object { $_ -ne "shared" })
    }

    $resolvedTheme = $null
    $requestedTheme = if ([string]::IsNullOrWhiteSpace($theme)) { "Auto" } else { $theme.Trim() }
    if ([string]::Equals($requestedTheme, "Auto", [System.StringComparison]::OrdinalIgnoreCase)) {
        $sync.preferences.theme = "Auto"
        # Bypass the toggle cache: it holds the state read at startup, and Auto has to follow
        # Windows when it changes later (WM_SETTINGCHANGE, the Dark Mode switch)
        $systemUsesDarkMode = Get-WinUtilToggleStatus WPFToggleDarkMode -BypassCache
        $resolvedTheme = if ($systemUsesDarkMode) { "Dark" } else { "Light" }
        Set-WinutilTheme -currentTheme $resolvedTheme
        $themeButtonIcon = [char]0xF08C
    } elseif ([string]::Equals($requestedTheme, "Dark", [System.StringComparison]::OrdinalIgnoreCase)) {
        $sync.preferences.theme = "Dark"
        $resolvedTheme = "Dark"
        Set-WinutilTheme -currentTheme $resolvedTheme
        $themeButtonIcon = [char]0xE708
    } elseif ([string]::Equals($requestedTheme, "Light", [System.StringComparison]::OrdinalIgnoreCase)) {
        $sync.preferences.theme = "Light"
        $resolvedTheme = "Light"
        Set-WinutilTheme -currentTheme $resolvedTheme
        $themeButtonIcon = [char]0xE706
    } else {
        $matchedTheme = $availableThemes | Where-Object { [string]::Equals($_, $requestedTheme, [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
        if ($matchedTheme) {
            $sync.preferences.theme = $matchedTheme
            $resolvedTheme = $matchedTheme
            Set-WinutilTheme -currentTheme $resolvedTheme
            $themeButtonIcon = [char]0xE790
        } else {
            # Unknown theme name (an old preference or typo): follow Windows instead of applying half a theme
            Write-Warning "Unknown theme '$requestedTheme', following the Windows theme instead."
            $sync.preferences.theme = "Auto"
            $resolvedTheme = if (Get-WinUtilToggleStatus WPFToggleDarkMode -BypassCache) { "Dark" } else { "Light" }
            Set-WinutilTheme -currentTheme $resolvedTheme
            $themeButtonIcon = [char]0xF08C
        }
    }

    # Reapply font scaling if it was previously set (theme change resets shared resources)
    if ($sync.ContainsKey("FontScaleFactor") -and $null -ne $sync.FontScaleFactor -and [double]$sync.FontScaleFactor -ne 1.0) {
        Invoke-WinUtilFontScaling -ScaleFactor ([double]$sync.FontScaleFactor)
    }

    if ($null -eq $sync -or $null -eq $sync.Form) { return }
    if ($sync.Form -is [System.Windows.Threading.DispatcherObject] -and (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue)) {
        if (-not (Test-WinUtilUIAlive)) { return }
    }

    # Update the theme selector button with the appropriate icon and live tooltip
    $activeThemeKey = [string]$sync.preferences.theme
    $activeThemeLabel = if ($themeLabels.ContainsKey($activeThemeKey)) { $themeLabels[$activeThemeKey] } else { $activeThemeKey }
    $ThemeButton = $sync.Form.FindName("ThemeButton")
    if ($null -ne $ThemeButton) {
        $ThemeButton.Content = [string]$themeButtonIcon
        if ($null -ne $ThemeButton.PSObject.Properties['ToolTip']) {
            $ThemeButton.ToolTip = "Tema Değiştir · Aktif: $activeThemeLabel"
        }
    }

    $themeCurrentLabel = $sync.Form.FindName("ThemeCurrentLabel")
    if ($null -ne $themeCurrentLabel -and $null -ne $themeCurrentLabel.PSObject.Properties['Text']) {
        $themeCurrentLabel.Text = "Aktif: $activeThemeLabel"
    }

    # Highlight the active theme checkmark inside ThemePopup if present
    foreach ($checkEntry in @(
        @{ Key = "Auto";       Check = "AutoThemeCheck" }
        @{ Key = "Dark";       Check = "DarkThemeCheck" }
        @{ Key = "Light";      Check = "LightThemeCheck" }
        @{ Key = "Midnight";   Check = "MidnightThemeCheck" }
        @{ Key = "Catppuccin"; Check = "CatppuccinThemeCheck" }
        @{ Key = "Nord";       Check = "NordThemeCheck" }
        @{ Key = "Emerald";    Check = "EmeraldThemeCheck" }
        @{ Key = "Obsidian";   Check = "ObsidianThemeCheck" }
        @{ Key = "Sepia";      Check = "SepiaThemeCheck" }
    )) {
        $checkCtrl = $sync.Form.FindName($checkEntry.Check)
        if ($null -ne $checkCtrl -and $null -ne $checkCtrl.PSObject.Properties['Visibility']) {
            $isActive = [string]::Equals($activeThemeKey, $checkEntry.Key, [StringComparison]::OrdinalIgnoreCase)
            $checkCtrl.Visibility = if ($isActive) { [System.Windows.Visibility]::Visible } else { [System.Windows.Visibility]::Hidden }
        }
    }

    # Repaint the native frame for the new theme based on actual background luminance so all dark
    # themes (Dark, Midnight, Catppuccin, Nord, Emerald, Obsidian) get immersive dark chrome.
    if (('KaanUtil.WinUtilDwmNative' -as [type]) -and (Get-Command -Name 'Set-WinUtilWindowChrome' -ErrorAction SilentlyContinue)) {
        $isDarkTheme = $resolvedTheme -notin @("Light", "Sepia")
        $mainBg = if ($null -ne $sync.Form.Resources) { $sync.Form.Resources["MainBackgroundColor"] } else { $null }
        if ($mainBg -is [System.Windows.Media.SolidColorBrush]) {
            $c = $mainBg.Color
            $luma = (0.299 * [double]$c.R) + (0.587 * [double]$c.G) + (0.114 * [double]$c.B)
            $isDarkTheme = ($luma -lt 128.0)
        }
        Set-WinUtilWindowChrome -Dark:$isDarkTheme
    }
}
