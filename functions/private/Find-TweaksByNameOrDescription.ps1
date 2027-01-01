function Find-TweaksByNameOrDescription {
    <#
        .SYNOPSIS
            Searches through the Tweaks on the Tweaks Tab and hides all entries that do not match the search string

        .DESCRIPTION
            Filters tweak entries by name or description using literal string matching (no wildcard expansion).
            Respects collapsed category state and handles null $sync gracefully.
            Safe for rapid keystroke events; no terminal spam on error conditions.

        .PARAMETER SearchString
            The string to be searched for. Wildcards are treated as literal characters.

        .NOTES
            - Uses module-scope $sync (resolved via global/script fallback if needed)
            - Performs literal matching (no wildcard expansion)
            - Safely handles missing UI elements and null properties
            - Protected by try/catch to prevent UI thread crashes
            - PowerShell 5.1 compatible (no ternary operators, no advanced language features)
    #>
    param(
        [Parameter(Mandatory = $false)]
        [string]$SearchString = "",

        [Parameter(Mandatory = $false)]
        [string]$RiskFilter = "",

        [Parameter(Mandatory = $false)]
        [switch]$HideApplied
    )

    # ------------------------------------------------------------------------------
    # 1. RESOLVE $SYNC WITH MULTI-LEVEL FALLBACK
    # ------------------------------------------------------------------------------

    $resolvedSync = if (Test-Path 'variable:Sync') { $Sync }
                    elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) }
                    elseif (Test-Path 'variable:script:sync') { $script:sync }
                    else { $null }

    # Validate that $Sync exists and has required structure
    if ($null -eq $resolvedSync) {
        # Silent return - function called on every keystroke; no warning spam
        return
    }
    $Sync = $resolvedSync

    $form = if ($null -ne $Sync -and ($Sync -is [System.Collections.IDictionary])) { $Sync['Form'] } else { $null }
    if ($null -eq $form) {
        # Silent return - form not yet initialized
        return
    }

    # UI Thread Dispatcher & Shutdown Safety
    $dispatcherObjectType = 'System.Windows.Threading.DispatcherObject' -as [type]
    $dispatcherType = 'System.Windows.Threading.Dispatcher' -as [type]
    $isRealWpfForm = ($null -ne $dispatcherObjectType -and $form -is $dispatcherObjectType)
    $dispatcher = if ($null -ne $form.PSObject.Properties['Dispatcher']) { $form.Dispatcher } else { $null }
    if ($isRealWpfForm -and $null -ne $dispatcherType -and ($dispatcher -is $dispatcherType)) {
        if (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) {
            if (-not (Test-WinUtilUIAlive)) {
                return
            }
        }
        if ($dispatcher.HasShutdownStarted -or $dispatcher.HasShutdownFinished) {
            return
        }
        if (-not $dispatcher.CheckAccess()) {
            try {
                if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
                    Invoke-WPFUIThread -Parameters @{ Search = $SearchString; Risk = $RiskFilter; Hide = [bool]$HideApplied } -ScriptBlock {
                        param($Search, $Risk, $Hide)
                        Find-TweaksByNameOrDescription -SearchString $Search -RiskFilter $Risk -HideApplied:$Hide
                    }
                } else {
                    $dispatcher.Invoke([Action]{
                        Find-TweaksByNameOrDescription -SearchString $SearchString -RiskFilter $RiskFilter -HideApplied:$HideApplied
                    })
                }
            }
            catch [System.OperationCanceledException] {
                return
            }
            catch [System.InvalidOperationException] {
                return
            }
            return
        }
    }

    # ------------------------------------------------------------------------------
    # 2. GET REFERENCE TO TWEAKS OR APPX PANEL
    # ------------------------------------------------------------------------------

    $currentTab = if ($null -ne $Sync -and ($Sync -is [System.Collections.IDictionary])) { $Sync['currentTab'] } else { $null }
    $panelName = "tweakspanel"
    $emptyName = "WPFTweaksEmpty"
    if ($null -ne $currentTab -and $currentTab -eq "AppX") {
        $panelName = "appxpanel"
        $emptyName = "WPFAppxEmpty"
    } elseif ($null -ne $currentTab -and $currentTab -eq "Config") {
        $panelName = "featurespanel"
        $emptyName = "WPFConfigEmpty"
    }

    $emptyControl = $null
    try {
        if (-not [string]::IsNullOrEmpty($emptyName)) {
            $emptyControl = $form.FindName($emptyName)
        }
    } catch {
        $emptyControl = $null
    }

    $tweaksPanel = $null
    try {
        $tweaksPanel = $form.FindName($panelName)
    }
    catch {
        # Silent return - panel not found or disposed
        return
    }

    if ($null -eq $tweaksPanel) {
        # Silent return - panel doesn't exist
        return
    }

    # ------------------------------------------------------------------------------
    # 3. RESOLVE COMBINED RISK & HIDE-APPLIED FILTERS; HANDLE EMPTY RESET
    # ------------------------------------------------------------------------------

    $normalizeRisk = {
        param([string]$Val)
        if ([string]::IsNullOrWhiteSpace($Val)) { return "" }
        switch ($Val.Trim().ToLowerInvariant()) {
            "güvenli"      { return "Safe" }
            "guvenli"      { return "Safe" }
            "safe"         { return "Safe" }
            "orta"         { return "Moderate" }
            "moderate"     { return "Moderate" }
            "caution"      { return "Moderate" }
            "riskli"       { return "Risky" }
            "risky"        { return "Risky" }
            "advanced"     { return "Risky" }
            "irreversible" { return "Risky" }
            default        { return "" }
        }
    }

    $allowImplicitTweaksFilters = ([string]::IsNullOrEmpty($currentTab) -or $currentTab -eq 'Tweaks')
    $effectiveRisk = & $normalizeRisk $RiskFilter
    if ([string]::IsNullOrEmpty($effectiveRisk) -and $allowImplicitTweaksFilters -and $Sync.Contains('WPFRiskFilter') -and $null -ne $Sync['WPFRiskFilter']) {
        $rfCtrl = $Sync['WPFRiskFilter']
        $rawRf = if ($null -ne $rfCtrl.SelectedItem -and $null -ne $rfCtrl.SelectedItem.PSObject.Properties['Content']) {
            [string]$rfCtrl.SelectedItem.Content
        } elseif ($null -ne $rfCtrl.PSObject.Properties['Text']) {
            [string]$rfCtrl.Text
        } else { "" }
        $effectiveRisk = & $normalizeRisk $rawRf
    }

    $effectiveHideApplied = [bool]$HideApplied
    if (-not $effectiveHideApplied -and $allowImplicitTweaksFilters -and $Sync.Contains('WPFHideAppliedToggle') -and $null -ne $Sync['WPFHideAppliedToggle']) {
        $effectiveHideApplied = ($Sync['WPFHideAppliedToggle'].IsChecked -eq $true)
    }

    $hasSearch = -not [string]::IsNullOrWhiteSpace($SearchString)
    $hasRisk = -not [string]::IsNullOrEmpty($effectiveRisk)

    if (-not $hasSearch -and -not $hasRisk -and -not $effectiveHideApplied) {
        try {
            foreach ($categoryBorder in $tweaksPanel.Children) {
                # Safely set visibility
                if ($null -ne $categoryBorder) {
                    $categoryBorder.Visibility = [Windows.Visibility]::Visible
                }

                # Process each category
                if ($categoryBorder -is [Windows.Controls.Border]) {
                    $dockPanel = $null
                    if ($null -ne $categoryBorder.Child) {
                        $dockPanel = $categoryBorder.Child
                    }

                    if ($dockPanel -is [Windows.Controls.DockPanel]) {
                        $container = $null
                        foreach ($child in $dockPanel.Children) {
                            if ($child -is [Windows.Controls.ItemsControl] -or
                                $child -is [Windows.Controls.StackPanel] -or
                                $child -is [Windows.Controls.ScrollViewer] -or
                                $child.GetType().Name -eq "ItemsControl") {
                                $container = $child
                                break
                            }
                        }

                        if ($null -ne $container) {
                            $targetPanel = if ($container.PSObject.Properties['Content'] -and $null -ne $container.Content) { $container.Content } else { $container }
                            $items = $null
                            if ($targetPanel -is [Windows.Controls.ItemsControl] -or $targetPanel.GetType().Name -eq "ItemsControl") {
                                $items = $targetPanel.Items
                            }
                            else {
                                $items = $targetPanel.Children
                            }
                            # Show all items in the category (including Button, ToggleButton, TextBlock notes)
                            foreach ($item in $items) {
                                if ($null -ne $item) {
                                    $item.Visibility = [Windows.Visibility]::Visible
                                }
                            }
                        }
                    }
                }
            }
            if ($null -ne $emptyControl) {
                $emptyControl.Visibility = [Windows.Visibility]::Collapsed
            }
        }
        catch {
            # Silent catch - UI element may be disposed
            $null = $_
        }

        return
    }

    # ------------------------------------------------------------------------------
    # 4. PERFORM LITERAL SEARCH (NO WILDCARD EXPANSION)
    # ------------------------------------------------------------------------------

    try {
        # Fold the search term once for the entire operation: Turkish letters and case do not matter
        $searchTerm = ConvertTo-WinUtilSearchKey $SearchString
        if ($null -eq $searchTerm) {
            $searchTerm = ""
        }
        # Same literal, case- and Turkish-letter-insensitive test the checkbox branches do inline
        $textMatchesSearch = {
            param($Content, $ToolTip)
            if (-not $hasSearch) { return $true }
            foreach ($text in @($Content, $ToolTip)) {
                if ($null -eq $text) { continue }
                $key = ConvertTo-WinUtilSearchKey ([string]$text)
                if ($null -ne $key -and $key.IndexOf($searchTerm, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
            }
            return $false
        }

        $rowPassesFilters = {
            param($RowElement)
            $meta = if ($null -ne $RowElement -and $null -ne $RowElement.PSObject.Properties['Tag']) { $RowElement.Tag } else { $null }
            if ($hasRisk) {
                $rowRisk = if ($meta -is [System.Collections.IDictionary] -and $meta.Contains('RiskLevel')) { [string]$meta['RiskLevel'] } else { "" }
                if ([string]::IsNullOrEmpty($rowRisk) -or $rowRisk -ne $effectiveRisk) {
                    return $false
                }
            }
            if ($effectiveHideApplied) {
                $rowState = if ($meta -is [System.Collections.IDictionary] -and $meta.Contains('CurrentState')) { [string]$meta['CurrentState'] } else { "" }
                if ($rowState -eq 'Applied') {
                    return $false
                }
            }
            return $true
        }

        $totalMatches = 0

        $finalizeSectionLabel = {
            param($SectionLabel, [bool]$SectionMatched)
            if ($null -eq $SectionLabel) { return }
            if ($SectionMatched) {
                $SectionLabel.Visibility = [Windows.Visibility]::Visible
                $labelContent = $SectionLabel.Content
                if ($null -ne $labelContent) {
                    $labelStr = [string]$labelContent
                    if ($labelStr.StartsWith("+ ")) {
                        $SectionLabel.Content = "- " + $labelStr.Substring(2)
                    }
                }
            } else {
                $SectionLabel.Visibility = [Windows.Visibility]::Collapsed
            }
        }

        # Iterate through all categories with compiled loop
        foreach ($categoryBorder in $tweaksPanel.Children) {
            $categoryHasMatch = $false

            if ($categoryBorder -is [Windows.Controls.Border]) {
                $dockPanel = $null
                if ($null -ne $categoryBorder.Child) {
                    $dockPanel = $categoryBorder.Child
                }

                if ($dockPanel -is [Windows.Controls.DockPanel]) {
                    $container = $null
                    foreach ($child in $dockPanel.Children) {
                        if ($child -is [Windows.Controls.ItemsControl] -or
                            $child -is [Windows.Controls.StackPanel] -or
                            $child -is [Windows.Controls.ScrollViewer] -or
                            $child.GetType().Name -eq "ItemsControl") {
                            $container = $child
                            break
                        }
                    }

                    if ($null -ne $container) {
                        $currentSectionLabel = $null
                        $currentSectionHasMatch = $false

                        $targetPanel = if ($container.PSObject.Properties['Content'] -and $null -ne $container.Content) { $container.Content } else { $container }
                        $items = $null
                        if ($targetPanel -is [Windows.Controls.ItemsControl] -or $targetPanel.GetType().Name -eq "ItemsControl") {
                            $items = $targetPanel.Items
                        }
                        else {
                            $items = $targetPanel.Children
                        }
                        # Process all items (checkboxes, labels, panels) in the container
                        foreach ($item in $items) {
                            if ($null -eq $item) {
                                continue
                            }

                            # ------------------------------------------------------------
                            # Check if this is a category label (multi-category columns have several)
                            # ------------------------------------------------------------

                            if ($item -is [Windows.Controls.Label] -or $item.GetType().Name -eq "Label") {
                                & $finalizeSectionLabel $currentSectionLabel $currentSectionHasMatch
                                $currentSectionLabel = $item
                                $currentSectionHasMatch = $false
                                # Initially hide category label; show it only if this section has matches
                                $item.Visibility = [Windows.Visibility]::Collapsed
                            }

                            # ------------------------------------------------------------
                            # Check if this is a DockPanel containing a tweak checkbox
                            # ------------------------------------------------------------

                            elseif ($item -is [Windows.Controls.DockPanel] -or $item.GetType().Name -eq "DockPanel") {
                                $checkbox = $null
                                $label = $null

                                # Single-pass child extraction without pipeline overhead
                                foreach ($child in $item.Children) {
                                    if ($null -eq $checkbox -and ($child -is [Windows.Controls.CheckBox] -or $child.GetType().Name -eq "CheckBox")) {
                                        $checkbox = $child
                                    } elseif ($null -eq $label -and ($child -is [Windows.Controls.Label] -or $child.GetType().Name -eq "Label")) {
                                        $label = $child
                                    }
                                    if ($null -ne $checkbox -and $null -ne $label) {
                                        break
                                    }
                                }

                                # Check if tweak matches search criteria
                                $itemMatches = $false

                                if (-not $hasSearch) {
                                    $itemMatches = $true
                                } elseif ($null -ne $label) {
                                    $labelContent = $label.Content
                                    $labelToolTip = $label.ToolTip

                                    # Safely null-check properties
                                    if ($null -eq $labelContent) {
                                        $labelContent = ""
                                    }
                                    if ($null -eq $labelToolTip) {
                                        $labelToolTip = ""
                                    }

                                    # Convert to string and perform LITERAL matching
                                    $labelContentStr = ConvertTo-WinUtilSearchKey ([string]$labelContent)
                                    $labelToolTipStr = ConvertTo-WinUtilSearchKey ([string]$labelToolTip)

                                    # Use IndexOf for literal matching (no wildcard interpretation)
                                    $contentMatch = $labelContentStr.IndexOf($searchTerm, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
                                    $toolTipMatch = $labelToolTipStr.IndexOf($searchTerm, [System.StringComparison]::OrdinalIgnoreCase) -ge 0

                                    if ($contentMatch -or $toolTipMatch) {
                                        $itemMatches = $true
                                    }
                                }

                                if ($itemMatches) {
                                    $itemMatches = & $rowPassesFilters $item
                                }

                                # Set visibility based on match result
                                if ($itemMatches) {
                                    $item.Visibility = [Windows.Visibility]::Visible
                                    $categoryHasMatch = $true
                                    $currentSectionHasMatch = $true
                                    $totalMatches++
                                }
                                else {
                                    $item.Visibility = [Windows.Visibility]::Collapsed
                                }
                            }

                            # ------------------------------------------------------------
                            # Check if this is a StackPanel containing a tweak checkbox
                            # ------------------------------------------------------------

                            elseif ($item -is [Windows.Controls.StackPanel] -or $item.GetType().Name -eq "StackPanel") {
                                $checkbox = $null
                                foreach ($child in $item.Children) {
                                    if ($child -is [Windows.Controls.CheckBox] -or $child.GetType().Name -eq "CheckBox") {
                                        $checkbox = $child
                                        break
                                    }
                                }

                                $itemMatches = $false

                                if (-not $hasSearch) {
                                    $itemMatches = $true
                                } elseif ($null -ne $checkbox) {
                                    $checkboxContent = $checkbox.Content
                                    $checkboxToolTip = $checkbox.ToolTip

                                    # Safely null-check properties
                                    if ($null -eq $checkboxContent) {
                                        $checkboxContent = ""
                                    }
                                    if ($null -eq $checkboxToolTip) {
                                        $checkboxToolTip = ""
                                    }

                                    # Convert to string and perform LITERAL matching
                                    $checkboxContentStr = ConvertTo-WinUtilSearchKey ([string]$checkboxContent)
                                    $checkboxToolTipStr = ConvertTo-WinUtilSearchKey ([string]$checkboxToolTip)

                                    # Use IndexOf for literal matching (no wildcard interpretation)
                                    $contentMatch = $checkboxContentStr.IndexOf($searchTerm, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
                                    $toolTipMatch = $checkboxToolTipStr.IndexOf($searchTerm, [System.StringComparison]::OrdinalIgnoreCase) -ge 0

                                    if ($contentMatch -or $toolTipMatch) {
                                        $itemMatches = $true
                                    }
                                }
                                else {
                                    # A combo box row (Label + ComboBox) or a radio group has no CheckBox;
                                    # also search ComboBox item labels so queries like "Cloudflare" match DNS.
                                    foreach ($child in $item.Children) {
                                        $childType = $child.GetType().Name
                                        if ($childType -in @('Label', 'RadioButton', 'Button', 'ToggleButton')) {
                                            if (& $textMatchesSearch $child.Content $child.ToolTip) {
                                                $itemMatches = $true
                                                break
                                            }
                                        } elseif ($childType -eq 'ComboBox' -and $null -ne $child.PSObject.Properties['Items']) {
                                            foreach ($cbItem in @($child.Items)) {
                                                $cbContent = if ($null -ne $cbItem -and $null -ne $cbItem.PSObject.Properties['Content']) { $cbItem.Content } else { $cbItem }
                                                $cbTip = if ($null -ne $cbItem -and $null -ne $cbItem.PSObject.Properties['ToolTip']) { $cbItem.ToolTip } else { $null }
                                                if (& $textMatchesSearch $cbContent $cbTip) {
                                                    $itemMatches = $true
                                                    break
                                                }
                                            }
                                            if ($itemMatches) { break }
                                        }
                                    }
                                }

                                if ($itemMatches) {
                                    $itemMatches = & $rowPassesFilters $item
                                }

                                # Set visibility based on match result
                                if ($itemMatches) {
                                    $item.Visibility = [Windows.Visibility]::Visible
                                    $categoryHasMatch = $true
                                    $currentSectionHasMatch = $true
                                    $totalMatches++
                                }
                                else {
                                    $item.Visibility = [Windows.Visibility]::Collapsed
                                }
                            }

                            # ------------------------------------------------------------
                            # A Button or ToggleButton placed directly in the category
                            # ------------------------------------------------------------

                            elseif ($item.GetType().Name -in @('Button', 'ToggleButton')) {
                                if ((& $textMatchesSearch $item.Content $item.ToolTip) -and (& $rowPassesFilters $item)) {
                                    $item.Visibility = [Windows.Visibility]::Visible
                                    $categoryHasMatch = $true
                                    $currentSectionHasMatch = $true
                                    $totalMatches++
                                }
                                else {
                                    $item.Visibility = [Windows.Visibility]::Collapsed
                                }
                            }

                            # ------------------------------------------------------------
                            # A Note (TextBlock) placed directly in the category
                            # ------------------------------------------------------------

                            elseif ($item.GetType().Name -eq 'TextBlock') {
                                $tbText = if ($null -ne $item.PSObject.Properties['Text'] -and -not [string]::IsNullOrEmpty([string]$item.Text)) {
                                    [string]$item.Text
                                } elseif ($null -ne $item.PSObject.Properties['Inlines']) {
                                    (@($item.Inlines | ForEach-Object { if ($null -ne $_.PSObject.Properties['Text']) { $_.Text } }) -join ' ')
                                } else { "" }
                                if ((-not $hasRisk) -and (-not $effectiveHideApplied) -and (& $textMatchesSearch $tbText $item.ToolTip)) {
                                    $item.Visibility = [Windows.Visibility]::Visible
                                    $categoryHasMatch = $true
                                    $currentSectionHasMatch = $true
                                    $totalMatches++
                                }
                                else {
                                    $item.Visibility = [Windows.Visibility]::Collapsed
                                }
                            }
                        }

                        # Finalize the last category section label in this column
                        & $finalizeSectionLabel $currentSectionLabel $currentSectionHasMatch
                    }
                }

                # ----------------------------------------------------------------
                # Set category border visibility based on whether it has matches
                # ----------------------------------------------------------------

                if ($categoryHasMatch) {
                    $categoryBorder.Visibility = [Windows.Visibility]::Visible
                }
                else {
                    $categoryBorder.Visibility = [Windows.Visibility]::Collapsed
                }
            }
        }

        if ($null -ne $emptyControl) {
            $emptyControl.Visibility = if ($totalMatches -eq 0) { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        }
    }
    catch [System.OperationCanceledException] {
        return
    }
    catch [System.InvalidOperationException] {
        return
    }
    catch {
        # Silent catch - UI elements may be disposed or in unexpected state
        # Do not log to terminal as this function is called on every keystroke
        Write-Verbose ("Find-TweaksByNameOrDescription UI state warning: " + $_.Exception.Message)
    }
}

Set-Alias -Name 'Find-WinUtilTweaksByNameOrDescription' -Value 'Find-TweaksByNameOrDescription'
