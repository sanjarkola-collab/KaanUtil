function Find-AppsByNameOrDescription {
    <#
        .SYNOPSIS
            Filters the Install tab entries by search text and by category

        .DESCRIPTION
            Search text and categories are independent filters that both have to pass. An entry is
            shown when its name, description, or application preset key matches the search text, and
            when its category is in the selected set. An empty search matches everything, and an empty
            category set matches every category.

            While either filter is active the matching categories are expanded, since a collapsed
            category would otherwise hide the very results that were asked for. With no filter at
            all the collapsed state the user set is restored.

        .PARAMETER SearchString
            The string to search for. Wildcards are treated as literal characters.

        .PARAMETER Categories
            The categories to show. An empty or missing array shows all of them.

        .PARAMETER OnlyCategory
            Re-evaluates only this category's container and leaves the others as they are. A
            category's visibility and expansion depend on its own entries alone, so the result for
            it is the same as a full pass. The app list renders one category at a time in 25 ms
            batches; filtering every category after each batch made a search typed during the
            render cost about 200 full passes (3.3 s on the interface thread on 5.1).

        .NOTES
            - Uses module-scope $sync (no parameter needed; inherits from caller's scope)
            - Safely handles missing hashtable keys and null UI elements
            - Protected by try/catch to prevent UI thread crashes
    #>
    param(
        [Parameter(Mandatory = $false)]
        [string]$SearchString = "",

        [Parameter(Mandatory = $false)]
        [string[]]$Categories = @(),

        [Parameter(Mandatory = $false)]
        [string]$OnlyCategory = ""
    )

    # Validate that $sync exists and has required structure
    if ($null -eq $sync) {
        Write-Warning "Find-AppsByNameOrDescription: Global `$sync not found. Aborting search."
        return
    }

    # UI Thread Dispatcher & Shutdown Safety
    $form = if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) { $sync['Form'] } elseif ($null -ne $sync) { $sync.Form } else { $null }
    $dispatcher = if ($null -ne $form -and $null -ne $form.PSObject.Properties['Dispatcher']) { $form.Dispatcher } else { $null }
    if ($null -ne $dispatcher) {
        if (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) {
            if (-not (Test-WinUtilUIAlive)) {
                return
            }
        }
        if (($null -ne $dispatcher.PSObject.Properties['HasShutdownStarted'] -and $dispatcher.HasShutdownStarted) -or
            ($null -ne $dispatcher.PSObject.Properties['HasShutdownFinished'] -and $dispatcher.HasShutdownFinished)) {
            return
        }
        if ($null -ne $dispatcher.PSObject.Methods['CheckAccess'] -and -not $dispatcher.CheckAccess()) {
            try {
                if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
                    Invoke-WPFUIThread -Parameters @{ Search = $SearchString; Cats = $Categories; OnlyCat = $OnlyCategory } -ScriptBlock {
                        param($Search, $Cats, $OnlyCat)
                        Find-AppsByNameOrDescription -SearchString $Search -Categories $Cats -OnlyCategory $OnlyCat
                    }
                } else {
                    $dispatcher.Invoke([Action]{
                        Find-AppsByNameOrDescription -SearchString $SearchString -Categories $Categories -OnlyCategory $OnlyCategory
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

    if ($null -eq $sync.ItemsControl) {
        Write-Warning "Find-AppsByNameOrDescription: `$sync.ItemsControl not initialized. Aborting search."
        return
    }

    if ($null -eq $sync.configs -or $null -eq $sync.configs.applicationsHashtable) {
        Write-Warning "Find-AppsByNameOrDescription: `$sync.configs.applicationsHashtable not initialized. Aborting search."
        return
    }

    # Categories that filtering expanded on the user's behalf, so clearing the filter can undo it
    if ($null -eq $sync.AppCategoryAutoExpanded) {
        $sync.AppCategoryAutoExpanded = @{}
    }

    try {
        $activeCategories = [System.Collections.Generic.List[string]]::new()
        foreach ($cat in $Categories) {
            if (-not [string]::IsNullOrWhiteSpace($cat)) {
                $activeCategories.Add($cat)
            }
        }
        $hasSearch = -not [string]::IsNullOrWhiteSpace($SearchString)
        $hasCategories = $activeCategories.Count -gt 0

        $categoryPanels = if (Get-Command -Name 'Get-WinUtilInstallCategoryPanel' -ErrorAction SilentlyContinue) {
            @(Get-WinUtilInstallCategoryPanel)
        } else {
            @(foreach ($item in $sync.ItemsControl.Items) {
                if ($null -ne $item -and $null -ne $item.PSObject.Properties['Panel']) { $item.Panel } else { $item }
            })
        }

        # Nothing is filtered, so put every entry back and leave the collapsed categories collapsed
        if (-not $hasSearch -and -not $hasCategories) {
            foreach ($catPanel in $categoryPanels) {
                $catPanel.Visibility = [Windows.Visibility]::Visible

                if ($catPanel.Children.Count -ge 2) {
                    $categoryLabel = $catPanel.Children[0]
                    $wrapPanel = $catPanel.Children[1]

                    $categoryLabel.Visibility = [Windows.Visibility]::Visible

                    # A category that filtering expanded goes back to how the user left it
                    $categoryName = if ($categoryLabel.Tag) { [string]$categoryLabel.Tag } else { ($categoryLabel.Content -replace '^[+\-\u25BE\u25B8] ', '') }
                    if ($sync.AppCategoryAutoExpanded.ContainsKey($categoryName)) {
                        $categoryLabel.Content = $categoryLabel.Content -replace '^[-\u25BE] ', "$([char]0x25B8) "
                        $sync.AppCategoryAutoExpanded.Remove($categoryName)
                    }

                    if ($categoryLabel.Content -match '^[+\u25B8]') {
                        $wrapPanel.Visibility = [Windows.Visibility]::Collapsed
                    }
                    else {
                        $wrapPanel.Visibility = [Windows.Visibility]::Visible
                    }

                    foreach ($appControl in $wrapPanel.Children) {
                        $appControl.Visibility = [Windows.Visibility]::Visible
                    }
                }
            }
            return
        }

        # Escape wildcard characters for literal matching
        # Folded on both sides (ConvertTo-WinUtilSearchKey), so Turkish letters and case do not matter
        $escapedSearchString = [System.Management.Automation.WildcardPattern]::Escape((ConvertTo-WinUtilSearchKey $SearchString))
        # CultureInvariant: under tr-TR -like folds 'I' to dotless 'ı', so 'iso' missed Rufus's 'ISO'
        $searchPattern = [System.Management.Automation.WildcardPattern]::new("*$escapedSearchString*", [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
        # Name, description and key are matched as one folded string (one lookup per app); the unit
        # separator keeps a term from matching across two fields
        $fieldSeparator = [string][char]0x1F
        # Each app's text is folded once, then looked up: no function call per app per keystroke
        if ($null -eq $script:WinUtilAppSearchKeys) {
            $script:WinUtilAppSearchKeys = [System.Collections.Generic.Dictionary[string, string]]::new([StringComparer]::Ordinal)
        }

        foreach ($catPanel in $categoryPanels) {
            # Each category is a StackPanel container with Children[0] = label, Children[1] = WrapPanel
            if ($catPanel.Children.Count -ge 2) {
                $categoryLabel = $catPanel.Children[0]
                if ($OnlyCategory -and [string]$categoryLabel.Tag -ne $OnlyCategory) {
                    continue
                }
                $wrapPanel = $catPanel.Children[1]
                $categoryHasMatch = $false

                $categoryLabel.Visibility = [Windows.Visibility]::Visible

                foreach ($appControl in $wrapPanel.Children) {
                    $appTag = $appControl.Tag
                    $appEntry = $null

                    if (-not [string]::IsNullOrWhiteSpace($appTag) -and $sync.configs.applicationsHashtable.ContainsKey($appTag)) {
                        $appEntry = $sync.configs.applicationsHashtable[$appTag]
                    }

                    if ($null -ne $appEntry) {
                        $categoryMatch = -not $hasCategories -or $activeCategories -contains $appEntry.Category
                        $textMatch = $true
                        if ($hasSearch) {
                            # Keyed by the text itself, so an entry that changes is folded again
                            $appSearchText = "{0}$fieldSeparator{1}$fieldSeparator{2}" -f $appEntry.Content, $appEntry.Description, $appTag
                            $appSearchKey = $null
                            if (-not $script:WinUtilAppSearchKeys.TryGetValue($appSearchText, [ref]$appSearchKey)) {
                                $appSearchKey = ConvertTo-WinUtilSearchKey $appSearchText
                                if ($script:WinUtilAppSearchKeys.Count -lt 20000) { $script:WinUtilAppSearchKeys[$appSearchText] = $appSearchKey }
                            }
                            $textMatch = $searchPattern.IsMatch($appSearchKey)
                        }

                        if ($categoryMatch -and $textMatch) {
                            $appControl.Visibility = [Windows.Visibility]::Visible
                            $categoryHasMatch = $true
                        }
                        else {
                            $appControl.Visibility = [Windows.Visibility]::Collapsed
                        }
                    }
                    else {
                        # Hide app if no entry found (data integrity issue)
                        $appControl.Visibility = [Windows.Visibility]::Collapsed
                    }
                }

                if ($categoryHasMatch) {
                    $wrapPanel.Visibility = [Windows.Visibility]::Visible
                    $catPanel.Visibility = [Windows.Visibility]::Visible
                    # Expand it, otherwise the matches stay hidden behind a collapsed header.
                    # Remember that it was collapsed so clearing the filter can put it back.
                    if ($categoryLabel.Content -match '^[+\u25B8]') {
                        $categoryLabel.Content = $categoryLabel.Content -replace '^[+\u25B8] ', "$([char]0x25BE) "
                        $categoryName = if ($categoryLabel.Tag) { [string]$categoryLabel.Tag } else { ($categoryLabel.Content -replace '^[+\-\u25BE\u25B8] ', '') }
                        $sync.AppCategoryAutoExpanded[$categoryName] = $true
                    }
                }
                else {
                    $catPanel.Visibility = [Windows.Visibility]::Collapsed
                }
            }
        }
    }
    catch [System.OperationCanceledException] {
        return
    }
    catch [System.InvalidOperationException] {
        return
    }
    catch {
        if (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) {
            if (-not (Test-WinUtilUIAlive)) {
                return
            }
        }
        Write-Warning "Find-AppsByNameOrDescription: An error occurred during search: $_"
        # Fail gracefully - do not crash the UI thread
        return
    }
}

Set-Alias -Name 'Find-WinUtilAppsByNameOrDescription' -Value 'Find-AppsByNameOrDescription'
