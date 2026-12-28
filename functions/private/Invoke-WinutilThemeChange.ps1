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

    if ($null -eq $script:WinUtilThemeValueCache) {
        $script:WinUtilThemeValueCache = [System.Collections.Generic.Dictionary[string, object]]::new([System.StringComparer]::Ordinal)
    }

    function Set-WinutilTheme {
        <#
        .SYNOPSIS
            Applies the specified theme to the application's user interface.

        .DESCRIPTION
            Applies theme resources using cached immutable/frozen WPF objects and skips
            rewriting unchanged entries to avoid redundant DynamicResource invalidations.

        .PARAMETER currentTheme
            The name of the theme to be applied. Common values are "Light", "Dark", or "shared".
        #>
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param (
            [string]$currentTheme
        )

        $res = $sync.Form.Resources
        if ($null -eq $res) { return }
        $cache = $script:WinUtilThemeValueCache
        $themeObj = $sync.configs.themes.$currentTheme
        if ($null -eq $themeObj) { return }

        foreach ($themeProperty in $themeObj.PSObject.Properties) {
            $propName = $themeProperty.Name
            $rawValue = $themeProperty.Value
            $needsColorCompanion = $false

            if ($propName -like "*color*") {
                $propType = "ColorBrush"
                $needsColorCompanion = ($propName -in @("BorderColor", "ButtonBackgroundMouseoverColor"))
            } elseif ($propName -like "*Radius*") {
                $propType = "CornerRadius"
            } elseif ($propName -like "*RowHeight*") {
                $propType = "GridLength"
            } elseif (($propName -like "*Thickness*") -or ($propName -like "*margin")) {
                $propType = "Thickness"
            } elseif ($propName -like "*FontFamily*") {
                $propType = "FontFamily"
            } else {
                $propType = "Double"
            }

            try {
                $cacheKey = "$propType|$rawValue"
                $converted = $null
                if (-not $cache.TryGetValue($cacheKey, [ref]$converted)) {
                    $converted = switch ($propType) {
                        "ColorBrush" {
                            # Frozen: shared across controls with zero change-tracking overhead
                            $brush = [Windows.Media.SolidColorBrush]::new($rawValue)
                            if ($brush.CanFreeze) { $brush.Freeze() }
                            $brush
                        }
                        "CornerRadius" { [System.Windows.CornerRadius]::new($rawValue) }
                        "GridLength"   { [System.Windows.GridLength]::new($rawValue) }
                        "Thickness" {
                            $values = $rawValue -split ","
                            switch ($values.Count) {
                                1 { [System.Windows.Thickness]::new([double]$values[0]) }
                                2 { [System.Windows.Thickness]::new([double]$values[0], [double]$values[1]) }
                                4 { [System.Windows.Thickness]::new([double]$values[0], [double]$values[1], [double]$values[2], [double]$values[3]) }
                            }
                        }
                        "FontFamily" { [Windows.Media.FontFamily]::new($rawValue) }
                        "Double"     { [double]$rawValue }
                        default      { $rawValue }
                    }
                    $cache[$cacheKey] = $converted
                }

                if (-not $res.Contains($propName) -or -not [object]::Equals($res[$propName], $converted)) {
                    $res[$propName] = $converted
                }

                if ($needsColorCompanion) {
                    $companionName = "C$propName"
                    $colorCacheKey = "Color|$rawValue"
                    $colorVal = $null
                    if (-not $cache.TryGetValue($colorCacheKey, [ref]$colorVal)) {
                        $rawColorText = ([string]$rawValue).Trim()
                        try {
                            $parsedColor = [Windows.Media.ColorConverter]::ConvertFromString($rawColorText)
                            if ($parsedColor -is [Windows.Media.Color]) {
                                $colorVal = $parsedColor
                            }
                        } catch {
                            $hexColor = $rawColorText.TrimStart("#")
                            if ($hexColor.Length -eq 8) {
                                $a = [Convert]::ToInt32($hexColor.Substring(0, 2), 16)
                                $r = [Convert]::ToInt32($hexColor.Substring(2, 2), 16)
                                $g = [Convert]::ToInt32($hexColor.Substring(4, 2), 16)
                                $b = [Convert]::ToInt32($hexColor.Substring(6, 2), 16)
                                $colorVal = [Windows.Media.Color]::FromArgb($a, $r, $g, $b)
                            } elseif ($hexColor.Length -eq 6) {
                                $r = [Convert]::ToInt32($hexColor.Substring(0, 2), 16)
                                $g = [Convert]::ToInt32($hexColor.Substring(2, 2), 16)
                                $b = [Convert]::ToInt32($hexColor.Substring(4, 2), 16)
                                $colorVal = [Windows.Media.Color]::FromRgb($r, $g, $b)
                            } else {
                                throw
                            }
                        }
                        if ($null -eq $colorVal) {
                            throw "Unsupported color value: $rawColorText"
                        }
                        $cache[$colorCacheKey] = $colorVal
                    }
                    if (-not $res.Contains($companionName) -or -not [object]::Equals($res[$companionName], $colorVal)) {
                        $res[$companionName] = $colorVal
                    }
                }
            } catch {
                Write-Warning "Failed to set property $($propName): $_"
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
        if ($null -eq $script:WinUtilLastDwmDark -or [bool]$script:WinUtilLastDwmDark -ne [bool]$isDarkTheme) {
            $script:WinUtilLastDwmDark = [bool]$isDarkTheme
            Set-WinUtilWindowChrome -Dark:$isDarkTheme
        }
    }
}
