function Invoke-WPFUIElements {
    <#
    .SYNOPSIS
        Adds UI elements to a specified Grid in the WinUtil GUI based on a JSON configuration.
    .PARAMETER configVariable
        The variable/link containing the JSON configuration.
    .PARAMETER targetGridName
        The name of the grid to which the UI elements should be added.
    .PARAMETER columncount
        The number of columns to be used in the Grid. If not provided, a default value is used based on the panel.
    .PARAMETER Yield
        Let the interface answer between batches of entries. Only for content nobody is waiting on.
    .PARAMETER SortByOrder
        Sort the entries of a category by their numeric "Order" field before their text. The
        CrysisConfig and CrysisTweaks configs use it to keep their entries in the order the
        config gives them (a profile list that is meant to be tried in sequence). Other configs
        do not pass it and stay alphabetical.
    .NOTES
        The CrysisConfig and CrysisTweaks panels are drawn here like any other. Once they exist
        Initialize-WPFCrysisTab adds what only those tabs have: the search box, the live status
        text and the selection counter.
    .EXAMPLE
        Invoke-WPFUIElements -configVariable $sync.configs.applications -targetGridName "install" -columncount 5
    #>

    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [PSCustomObject]$configVariable,

        [Parameter(Mandatory, Position = 1)]
        [string]$targetGridName,

        [Parameter(Mandatory, Position = 2)]
        [int]$columncount,

        # Let the interface answer between batches of entries. Only for content nobody is
        # waiting on: a user who just clicked the tab is better served by finishing at once.
        [switch]$Yield,

        [switch]$SortByOrder
    )

    $window = $sync.form

    $borderstyle = $window.FindResource("BorderStyle")
    $HoverTextBlockStyle = $window.FindResource("HoverTextBlockStyle")
    $ColorfulToggleSwitchStyle = $window.FindResource("ColorfulToggleSwitchStyle")
    $ToggleButtonStyle = $window.FindResource("ToggleButtonStyle")
    $primaryButtonStyle = $window.TryFindResource("KaanPrimaryButtonStyle")

    if (!$borderstyle -or !$HoverTextBlockStyle -or !$ColorfulToggleSwitchStyle) {
        throw "Failed to retrieve Styles using 'FindResource' from main window element."
    }

    $targetGrid = $window.FindName($targetGridName)

    if (!$targetGrid) {
        throw "Failed to retrieve Target Grid by name, provided name: $targetGrid"
    }

    # Clear existing ColumnDefinitions and Children
    $targetGrid.ColumnDefinitions.Clear() | Out-Null
    $targetGrid.Children.Clear() | Out-Null

    # Add ColumnDefinitions to the target Grid
    for ($i = 0; $i -lt $columncount; $i++) {
        $colDef = New-Object Windows.Controls.ColumnDefinition
        $colDef.Width = New-Object System.Windows.GridLength([double]1, [System.Windows.GridUnitType]::Star)
        $targetGrid.ColumnDefinitions.Add($colDef) | Out-Null
    }

    # Convert PSCustomObject to Hashtable (skipping '_' metadata keys) and organize by panel/category.
    if (-not (Get-Command -Name 'ConvertTo-KaanUiOrganizedData' -CommandType Function -ErrorAction SilentlyContinue) -and $PSScriptRoot) {
        $uiHelperPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'private\Build-KaanUiElementHelpers.ps1'
        if (Test-Path -LiteralPath $uiHelperPath -PathType Leaf) { . $uiHelperPath }
    }
    $orgResult = ConvertTo-KaanUiOrganizedData -ConfigObject $configVariable
    $configHashtable = $orgResult.ConfigHashtable
    $organizedData = $orgResult.OrganizedData
    $radioButtonGroups = @{}

    # Compact horizontal 2-row Fluent toolbar for the Install tab (replaces vertical double-sidebar)
    if ($targetGridName -eq "appscategory") {
        $toolbarBorder = [Windows.Controls.Border]::new()
        $toolbarBorder.Style = $borderstyle
        $toolbarBorder.Margin = [Windows.Thickness]::new(0)
        $toolbarBorder.Padding = [Windows.Thickness]::new(10, 6, 10, 6)
        $toolbarBorder.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch

        $toolbarStack = [Windows.Controls.StackPanel]::new()
        $toolbarStack.Orientation = [Windows.Controls.Orientation]::Vertical

        $row1 = [Windows.Controls.WrapPanel]::new()
        $row1.Orientation = [Windows.Controls.Orientation]::Horizontal
        $row1.VerticalAlignment = [Windows.VerticalAlignment]::Center

        $newDivider = {
            $sep = [Windows.Controls.Border]::new()
            $sep.Width = 1
            $sep.Height = 20
            $sep.Margin = [Windows.Thickness]::new(6, 0, 8, 0)
            $sep.VerticalAlignment = [Windows.VerticalAlignment]::Center
            $sep.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, "CardBorderColor")
            return $sep
        }

        $toolbarClickHandler = {
            [System.Object]$Sender = $args[0]
            Invoke-WPFButton $Sender.name
        }

        $addToolbarControl = {
            param($PanelTarget, $Entry, [switch]$CompactHeight)
            switch ($Entry.Type) {
                "Button" {
                    $btn = [Windows.Controls.Button]::new()
                    $btn.Name = $Entry.Name
                    $btn.Content = $Entry.Content
                    $btn.Cursor = [System.Windows.Input.Cursors]::Hand
                    $btn.Width = [double]::NaN
                    $btn.MinWidth = 0
                    $btn.Padding = [Windows.Thickness]::new(9, 0, 9, 0)
                    $btn.Margin = [Windows.Thickness]::new(2, 2, 3, 2)
                    if ($CompactHeight) {
                        $btn.Height = 28
                        $btn.FontSize = 12
                    } else {
                        $btn.SetResourceReference([Windows.Controls.Control]::HeightProperty, "ButtonHeight")
                        $btn.FontSize = 12.5
                    }
                    $btn.HorizontalContentAlignment = [Windows.HorizontalAlignment]::Center
                    if (-not [string]::IsNullOrWhiteSpace([string]$Entry.Description)) {
                        $btn.ToolTip = $Entry.Description
                    }
                    if ($null -ne $primaryButtonStyle -and $Entry.Name -eq "WPFInstall") {
                        $btn.Style = $primaryButtonStyle
                    }
                    [System.Windows.Automation.AutomationProperties]::SetName($btn, $Entry.Content)
                    $null = $PanelTarget.Children.Add($btn)
                    $sync[$Entry.Name] = $btn
                    if ($null -eq $sync.Buttons) {
                        $sync.Buttons = [System.Collections.Generic.List[PSObject]]::new()
                    }
                    $btn.Add_Click($toolbarClickHandler)
                    if ($sync.Buttons -notcontains $btn.Name) {
                        [void]$sync.Buttons.Add($btn.Name)
                    }
                }
                "RadioButton" {
                    $rb = [Windows.Controls.RadioButton]::new()
                    $rb.Name = $Entry.Name
                    $rb.GroupName = $Entry.GroupName
                    $rb.Content = $Entry.Content
                    $rb.VerticalAlignment = [Windows.VerticalAlignment]::Center
                    $rb.Margin = [Windows.Thickness]::new(4, 2, 8, 2)
                    $rb.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "ButtonFontSize")
                    $rb.ToolTip = $Entry.Description
                    $rb.UseLayoutRounding = $true
                    [System.Windows.Automation.AutomationProperties]::SetName($rb, $Entry.Content)
                    if ($Entry.Checked -eq $true) { $rb.IsChecked = $true }
                    $null = $PanelTarget.Children.Add($rb)
                    $sync[$Entry.Name] = $rb
                }
                "Note" {
                    $badge = New-WinUtilFossBadge -Size 16 -Round
                    $badge.VerticalAlignment = [Windows.VerticalAlignment]::Center
                    $badge.Margin = [Windows.Thickness]::new(4, 0, 2, 0)
                    $badge.ToolTip = "$($Entry.Content) — $($Entry.Description)"
                    [System.Windows.Automation.AutomationProperties]::SetName($badge, $Entry.Content)
                    $null = $PanelTarget.Children.Add($badge)
                }
            }
        }

        $allCategories = @($organizedData.Values | ForEach-Object { $_.Keys } | Sort-Object -Unique)
        $hasBundles = $false
        $bundleItems = New-Object System.Collections.Generic.List[object]
        $firstGroup = $true
        foreach ($catKey in $allCategories) {
            $catItems = @()
            foreach ($pk in ($organizedData.Keys | Sort-Object)) {
                if ($organizedData[$pk].ContainsKey($catKey)) {
                    $catItems += $organizedData[$pk][$catKey]
                }
            }
            $catClean = $catKey -replace ".*__", ""
            $catMetaLabel = [Windows.Controls.Label]::new()
            $catMetaLabel.Content = $catClean
            $sync[$catKey] = $catMetaLabel

            $sortedItems = @($catItems | Sort-Object @{Expression = {
                switch ($_.Type) { 'Button' { 0 } 'RadioButton' { 1 } 'Note' { 2 } default { 3 } }
            }}, @{Expression = {
                $ord = 0
                if (-not [int]::TryParse([string]$_.Order, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$ord)) { $ord = 9999 }
                $ord
            }}, Content)

            if ($catKey -like "02__*" -or $catClean -like "*Paketler*") {
                $hasBundles = $true
                foreach ($it in $sortedItems) { [void]$bundleItems.Add($it) }
            } else {
                if (-not $firstGroup) { $null = $row1.Children.Add((& $newDivider)) }
                $firstGroup = $false
                $hasRadio = @($sortedItems | Where-Object { $_.Type -eq 'RadioButton' }).Count -gt 0
                if ($hasRadio) {
                    $radioGroupPanel = [Windows.Controls.StackPanel]::new()
                    $radioGroupPanel.Orientation = [Windows.Controls.Orientation]::Horizontal
                    $radioGroupPanel.VerticalAlignment = [Windows.VerticalAlignment]::Center
                    foreach ($it in $sortedItems) { & $addToolbarControl $radioGroupPanel $it }
                    $null = $row1.Children.Add($radioGroupPanel)
                } else {
                    foreach ($it in $sortedItems) { & $addToolbarControl $row1 $it }
                }
            }
        }

        if ($hasBundles -and $bundleItems.Count -gt 0) {
            $null = $row1.Children.Add((& $newDivider))
            $bundleToggle = [Windows.Controls.Primitives.ToggleButton]::new()
            $bundleToggle.Name = "WPFBundlesDropdownToggle"
            $bundleToggle.Content = "Hazır Paketler ▾"
            $bundleToggle.Height = 30
            $bundleToggle.Padding = [Windows.Thickness]::new(10, 0, 10, 0)
            $bundleToggle.Margin = [Windows.Thickness]::new(2, 2, 2, 2)
            $bundleToggle.Cursor = [System.Windows.Input.Cursors]::Hand
            $chipStyle = $window.TryFindResource("FilterChipToggleStyle")
            if ($null -ne $chipStyle) { $bundleToggle.Style = $chipStyle }
            $sync["WPFBundlesDropdownToggle"] = $bundleToggle
            $null = $row1.Children.Add($bundleToggle)

            $bundlePopup = [Windows.Controls.Primitives.Popup]::new()
            $bundlePopup.PlacementTarget = $bundleToggle
            $bundlePopup.Placement = [Windows.Controls.Primitives.PlacementMode]::Bottom
            $bundlePopup.StaysOpen = $false
            $bundlePopup.AllowsTransparency = $true
            $popupBorder = [Windows.Controls.Border]::new()
            $popupBorder.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, "CardBackgroundColor")
            $popupBorder.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, "CardBorderColor")
            $popupBorder.BorderThickness = [Windows.Thickness]::new(1)
            $popupBorder.SetResourceReference([Windows.Controls.Border]::CornerRadiusProperty, "CardCornerRadius")
            $popupBorder.Padding = [Windows.Thickness]::new(6)
            $popupStack = [Windows.Controls.StackPanel]::new()
            $popupStack.Orientation = [Windows.Controls.Orientation]::Vertical
            foreach ($it in $bundleItems) { & $addToolbarControl $popupStack $it -CompactHeight }
            $popupBorder.Child = $popupStack
            $bundlePopup.Child = $popupBorder
            $sync["WPFBundlesDropdownPopup"] = $bundlePopup
            $bundlePopup.Tag = [DateTime]::MinValue
            $bundlePopup.Add_Closed({
                if ($sync.WPFBundlesDropdownPopup) { $sync.WPFBundlesDropdownPopup.Tag = [DateTime]::UtcNow }
                if ($sync.WPFBundlesDropdownToggle) { $sync.WPFBundlesDropdownToggle.IsChecked = $false }
            })
            $bundleToggle.Add_Checked({
                if ($sync.WPFBundlesDropdownPopup) {
                    $closedAt = if ($sync.WPFBundlesDropdownPopup.Tag -is [DateTime]) { $sync.WPFBundlesDropdownPopup.Tag } else { [DateTime]::MinValue }
                    if (([DateTime]::UtcNow - $closedAt).TotalMilliseconds -lt 200) {
                        $this.IsChecked = $false
                        return
                    }
                    $sync.WPFBundlesDropdownPopup.IsOpen = $true
                }
            })
            $bundleToggle.Add_Unchecked({ if ($sync.WPFBundlesDropdownPopup) { $sync.WPFBundlesDropdownPopup.IsOpen = $false } })
            $null = $row1.Children.Add($bundlePopup)
        }

        $null = $toolbarStack.Children.Add($row1)
        $toolbarBorder.Child = $toolbarStack
        $null = $targetGrid.Children.Add($toolbarBorder)
        return
    }

    # Resolve system profile once per panel render ONLY if cached, tweakspanel, or any entry has hardware/OS conditions
    $needsSysProfile = ($targetGridName -eq "tweakspanel") -or
        ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanSystemProfileCache'])
    if (-not $needsSysProfile) {
        foreach ($entryVal in $configHashtable.Values) {
            if ($null -ne $entryVal.MinBuild -or $null -ne $entryVal.MaxBuild -or
                $null -ne $entryVal.SupportedEditions -or $null -ne $entryVal.ExcludedEditions -or
                $null -ne $entryVal.RequiredChassis -or $null -ne $entryVal.RequiredCpuVendors -or
                $null -ne $entryVal.RequiredGpuVendors -or $null -ne $entryVal.ExcludedCpuTraits -or
                $null -ne $entryVal.MaxRamGB -or $entryVal.RequiresS3 -eq $true -or $entryVal.RequiresS0 -eq $true) {
                $needsSysProfile = $true
                break
            }
        }
    }
    $hasSysProfileFn = Test-Path -LiteralPath 'Function:\Get-KaanSystemProfile'
    $hasCompatFn = Test-Path -LiteralPath 'Function:\Test-KaanTweakOsCompatibility'
    $hasCurrentStateFn = Test-Path -LiteralPath 'Function:\Get-KaanTweakCurrentState'
    $hasCachedProfile = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanSystemProfileCache'])
    $usedFastProfileFallback = $false
    $uiSysProfile = if ($needsSysProfile -and $hasCachedProfile) {
        $sync['KaanSystemProfileCache']
    } elseif ($needsSysProfile) {
        # Always use a fast registry-only snapshot when KaanSystemProfileCache is cold so opening
        # Tweaks/KaanTweaks never blocks on WMI/CIM + powercfg; async warmup re-evaluates hardware rules.
        $usedFastProfileFallback = $true
        $fbBuild = 0
        $fbEditionId = ''
        $fbProductName = ''
        try {
            $fbCv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
            if ($null -ne $fbCv) {
                if ($null -ne $fbCv.PSObject.Properties['CurrentBuildNumber']) { [void][int]::TryParse([string]$fbCv.CurrentBuildNumber, [ref]$fbBuild) }
                if ($null -ne $fbCv.PSObject.Properties['EditionID']) { $fbEditionId = [string]$fbCv.EditionID }
                if ($null -ne $fbCv.PSObject.Properties['ProductName']) { $fbProductName = [string]$fbCv.ProductName }
            }
        } catch { $null = $_ }
        if ($fbBuild -le 0) {
            try { $fbBuild = [int][Environment]::OSVersion.Version.Build } catch { $fbBuild = 0 }
        }
        $fbEditionCategory = 'Unknown'
        $fbEditionCheck = if (-not [string]::IsNullOrWhiteSpace($fbEditionId)) { $fbEditionId.Trim() } else { $fbProductName.Trim() }
        if (-not [string]::IsNullOrWhiteSpace($fbEditionCheck)) {
            $fbRxOpts = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
            if ([regex]::IsMatch($fbEditionCheck, '^(EnterpriseS|EnterpriseSN|IoTEnterpriseS|IoTEnterpriseSN)|LTSC|LTSB', $fbRxOpts)) { $fbEditionCategory = 'LTSC' }
            elseif ([regex]::IsMatch($fbEditionCheck, '^(Core|Home)|\bHome\b', $fbRxOpts)) { $fbEditionCategory = 'Home' }
            elseif ([regex]::IsMatch($fbEditionCheck, '^(Education|EducationN)|\bEducation\b', $fbRxOpts)) { $fbEditionCategory = 'Education' }
            elseif ([regex]::IsMatch($fbEditionCheck, '^(Professional|Pro)|\bPro\b', $fbRxOpts)) { $fbEditionCategory = 'Pro' }
            elseif ([regex]::IsMatch($fbEditionCheck, '^(Enterprise|IoTEnterprise|Server)|\bEnterprise\b', $fbRxOpts)) { $fbEditionCategory = 'Enterprise' }
        }
        $fbCpuVendor = 'Unknown'
        try {
            $fbCpuReg = Get-ItemProperty -LiteralPath 'HKLM:\HARDWARE\DESCRIPTION\System\CentralProcessor\0' -ErrorAction SilentlyContinue
            $fbVendorId = if ($null -ne $fbCpuReg -and $null -ne $fbCpuReg.PSObject.Properties['VendorIdentifier']) { ([string]$fbCpuReg.VendorIdentifier).Trim() } else { '' }
            $fbRxOpts = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant
            if ([regex]::IsMatch($fbVendorId, 'AuthenticAMD', $fbRxOpts)) { $fbCpuVendor = 'AMD' }
            elseif ([regex]::IsMatch($fbVendorId, 'GenuineIntel', $fbRxOpts)) { $fbCpuVendor = 'Intel' }
            elseif ([regex]::IsMatch($fbVendorId, 'QCOM|Qualcomm', $fbRxOpts)) { $fbCpuVendor = 'Qualcomm' }
        } catch { $null = $_ }
        [PSCustomObject]@{
            OS = [PSCustomObject]@{
                IsWin10         = ($fbBuild -gt 0 -and $fbBuild -lt 22000)
                IsWin11         = ($fbBuild -ge 22000)
                BuildNumber     = $fbBuild
                EditionId       = $fbEditionId
                EditionCategory = $fbEditionCategory
            }
            CPU     = [PSCustomObject]@{ Vendor = $fbCpuVendor; Name = ''; IsIntelHybrid = $false; IsNonHtHybrid = $false; IsAmdX3d = $false; IsAmdX3dDualCcd = $false; HasAmd3dVCacheDriver = $false }
            GPUs    = @()
            Chassis = [PSCustomObject]@{ DeviceKind = 'Unknown'; ChassisTypes = [int[]]@(); HasBattery = $false; SupportsS0ModernStandby = $null; SupportsS3Sleep = $null; OemVendor = 'Unknown' }
            Memory  = [PSCustomObject]@{ TotalGB = 0 }
        }
    } elseif ($needsSysProfile -and $hasSysProfileFn) {
        try { Get-KaanSystemProfile } catch { $null }
    } else { $null }
    $tweakStatePrefetch = if ($targetGridName -eq "tweakspanel" -and $null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['ToggleStatusPrefetch'] -is [System.Collections.IDictionary] -and $sync['ToggleStatusPrefetch']['__TweakCurrentStates'] -is [System.Collections.IDictionary]) {
        $sync['ToggleStatusPrefetch']['__TweakCurrentStates']
    } else { $null }

    # Hoist invariant layout structs and lazy Expander callback outside the loops
    $catPadding = [Windows.Thickness]::new(8, 8, 4, 6)
    $catMargin = [Windows.Thickness]::new(0, 8, 0, 8)
    $catBorderThickness = [Windows.Thickness]::new(3, 0, 0, 1)
    $rowMarginVert = [Windows.Thickness]::new(0, 1, 0, 3)
    $badgeMarginVert = [Windows.Thickness]::new(26, 0, 0, 2)
    $badgeMarginHoriz = [Windows.Thickness]::new(8, 0, 0, 0)
    $techExpanderMargin = [Windows.Thickness]::new(26, 0, 4, 2)
    $btnPadding = [Windows.Thickness]::new(12, 0, 12, 0)
    $onTechExpanderExpanded = {
        [System.Object]$Sender = $args[0]
        if ($null -eq $Sender -or $null -ne $Sender.Content) { return }
        $rawTarget = [string]$Sender.Tag
        if ([string]::IsNullOrWhiteSpace($rawTarget)) { return }
        $techText = [Windows.Controls.TextBlock]::new()
        $techText.Text = $rawTarget
        $techText.TextWrapping = [Windows.TextWrapping]::Wrap
        $techText.Margin = [Windows.Thickness]::new(18, 3, 4, 4)
        $techText.Background = [Windows.Media.Brushes]::Transparent
        $techText.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
        $techText.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "MutedForegroundColor")
        $Sender.Content = $techText
    }

    # Initialize panel count
    $panelcount = 0

    # Iterate through 'organizedData' by panel, category, and application
    $yieldClock = [System.Diagnostics.Stopwatch]::StartNew()
    foreach ($panelKey in ($organizedData.Keys | Sort-Object)) {
        # Create a Border for each column
        $border = [Windows.Controls.Border]::new()
        $border.VerticalAlignment = "Stretch"
        [System.Windows.Controls.Grid]::SetColumn($border, $panelcount)
        $border.style = $borderstyle
        $targetGrid.Children.Add($border) | Out-Null

        # Use a DockPanel to contain the content
        $dockPanelContainer = [Windows.Controls.DockPanel]::new()
        $border.Child = $dockPanelContainer

        # Create a StackPanel for application content controls
        $stackPanelContainer = [Windows.Controls.StackPanel]::new()
        $stackPanelContainer.HorizontalAlignment = 'Stretch'
        $stackPanelContainer.VerticalAlignment = 'Stretch'

        # Check if the target grid (or any ancestor) is already inside a ScrollViewer
        $hasOuterScrollViewer = $false
        $currentElement = $targetGrid
        while ($null -ne $currentElement) {
            if ($currentElement -is [System.Windows.Controls.ScrollViewer] -or $currentElement.GetType().Name -eq "ScrollViewer") {
                $hasOuterScrollViewer = $true
                break
            }
            $currentElement = $currentElement.Parent
        }

        if ($hasOuterScrollViewer) {
            # Add StackPanel directly to DockPanel without nesting a ScrollViewer
            [Windows.Controls.DockPanel]::SetDock($stackPanelContainer, [Windows.Controls.Dock]::Bottom)
            $dockPanelContainer.Children.Add($stackPanelContainer) | Out-Null
        }
        else {
            # Create a ScrollViewer for targets that do not already have an outer ScrollViewer
            $scrollViewer = New-Object Windows.Controls.ScrollViewer
            $scrollViewer.VerticalScrollBarVisibility = "Auto"
            $scrollViewer.HorizontalScrollBarVisibility = "Disabled"
            $scrollViewer.HorizontalAlignment = 'Stretch'
            $scrollViewer.VerticalAlignment = 'Stretch'
            $scrollViewer.Content = $stackPanelContainer

            [Windows.Controls.DockPanel]::SetDock($scrollViewer, [Windows.Controls.Dock]::Bottom)
            $dockPanelContainer.Children.Add($scrollViewer) | Out-Null
        }
        $panelcount++

        # Now proceed with adding category labels and entries to $stackPanelContainer
        foreach ($category in ($organizedData[$panelKey].Keys | Sort-Object)) {

            $label = [Windows.Controls.Label]::new()
            $categoryCleanName = $category -replace ".*__", ""
            $label.Content = $categoryCleanName
            $label.Focusable = $true
            $label.IsTabStop = $true
            $label.FontWeight = 'SemiBold'
            $label.Padding = $catPadding
            $label.Margin = $catMargin
            $label.BorderThickness = $catBorderThickness
            $label.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, "AccentNeonColor")
            $label.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "MainForegroundColor")
            [System.Windows.Automation.AutomationProperties]::SetName($label, $categoryCleanName)
            $label.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "HeaderFontSize")
            $label.SetResourceReference([Windows.Controls.Control]::FontFamilyProperty, "HeaderFontFamily")
            $label.UseLayoutRounding = $true
            $stackPanelContainer.Children.Add($label) | Out-Null
            $sync[$category] = $label

            # Sort entries by type (checkboxes first, then buttons, then comboboxes, notes last), then by
            # the config's Order when asked to, and then alphabetically by Content
            $useSortByOrder = [bool]$SortByOrder
            $entries = $organizedData[$panelKey][$category] | Sort-Object @{Expression = {
                (Get-KaanUiEntrySortTuple -Entry $_ -SortByOrder:$useSortByOrder).TypeRank
            }}, @{Expression = {
                (Get-KaanUiEntrySortTuple -Entry $_ -SortByOrder:$useSortByOrder).Order
            }}, Content
            foreach ($entryInfo in $entries) {

                # Constructing a panel's worth of controls in one go holds the interface for
                # hundreds of milliseconds. Draining the queue on a deadline rather than every
                # nth entry keeps the wait bounded whatever the entries cost to build.
                if ($Yield -and $yieldClock.ElapsedMilliseconds -ge 25 -and (Test-WinUtilUIAlive)) {
                    $yieldClock.Restart()
                    $frame = New-Object Windows.Threading.DispatcherFrame
                    $null = $sync.Form.Dispatcher.BeginInvoke(
                        [Windows.Threading.DispatcherPriority]::Background,
                        [Windows.Threading.DispatcherOperationCallback]{
                            param($dispatcherFrame)
                            $dispatcherFrame.Continue = $false
                            return $null
                        },
                        $frame)
                    [Windows.Threading.Dispatcher]::PushFrame($frame)
                }

                # Create the UI elements based on the entry type (reset per-row locals so previous
                # entries can never leak containers into subsequent rows of another type)
                $toggleLabel = $null
                $horizontalStackPanel = $null
                $dockPanel = $null
                switch ($entryInfo.Type) {
                    "Toggle" {
                        $dockPanel = [Windows.Controls.DockPanel]::new()
                        [System.Windows.Automation.AutomationProperties]::SetName($dockPanel, $entryInfo.Content)
                        $checkBox = [Windows.Controls.CheckBox]::new()
                        $checkBox.Name = $entryInfo.Name
                        $checkBox.HorizontalAlignment = "Right"
                        $checkBox.UseLayoutRounding = $true
                        [System.Windows.Automation.AutomationProperties]::SetName($checkBox, $entryInfo.Content)
                        $dockPanel.Children.Add($checkBox) | Out-Null
                        $checkBox.Style = $ColorfulToggleSwitchStyle

                        $label = [Windows.Controls.Label]::new()
                        $label.Content = $entryInfo.Content
                        $label.ToolTip = $entryInfo.Description
                        $label.HorizontalAlignment = "Left"
                        $label.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "FontSize")
                        $label.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "MainForegroundColor")
                        $label.UseLayoutRounding = $true
                        $dockPanel.Children.Add($label) | Out-Null
                        $stackPanelContainer.Children.Add($dockPanel) | Out-Null
                        $toggleLabel = $label

                        $sync[$entryInfo.Name] = $checkBox
                        $sync[$entryInfo.Name].IsChecked = (Get-WinUtilToggleStatus $entryInfo.Name)

                        $sync[$entryInfo.Name].Add_Checked({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFSelectedCheckboxesUpdate -type "Add" -checkboxName $Sender.name
                            # The state read at tab build no longer holds once the switch moved
                            if ($null -ne $sync.ToggleStatusCache) { $sync.ToggleStatusCache.Remove($Sender.name) }
                            # Skip applying tweaks while an import is restoring toggle states
                            if (-not $sync.ImportInProgress) {
                                # An exception escaping a Checked handler ends ShowDialog
                                try {
                                    Invoke-WinUtilTweaks $Sender.name
                                } catch {
                                    Write-WinUtilErrorRecord -ErrorRecord $_ -Component "Tweaks" -Context "Apply tweak $($Sender.name)"
                                }
                            }
                        })

                        $sync[$entryInfo.Name].Add_Unchecked({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFSelectedCheckboxesUpdate -type "Remove" -checkboxName $Sender.name
                            if ($null -ne $sync.ToggleStatusCache) { $sync.ToggleStatusCache.Remove($Sender.name) }
                            # Skip undoing tweaks while an import is restoring toggle states
                            if (-not $sync.ImportInProgress) {
                                try {
                                    Invoke-WinUtilTweaks $Sender.name -undo $true
                                } catch {
                                    Write-WinUtilErrorRecord -ErrorRecord $_ -Component "Tweaks" -Context "Undo tweak $($Sender.name)"
                                }
                            }
                        })
                    }

                    "ToggleButton" {
                        $toggleButton = New-Object Windows.Controls.Primitives.ToggleButton
                        $toggleButton.Name = $entryInfo.Name
                        $toggleContents = @($entryInfo.Content)
                        $toggleContentOn = if ($toggleContents.Count -ge 1) { [string]$toggleContents[0] } else { "" }
                        $toggleContentOff = if ($toggleContents.Count -ge 2) { [string]$toggleContents[1] } else { $toggleContentOn }
                        $toggleButton.Content = $toggleContentOff
                        $toggleButton.ToolTip = Get-WinUtilEntryToolTip -Description $entryInfo.Description -Key $entryInfo.Name
                        $toggleButton.HorizontalAlignment = "Stretch"
                        $toggleButton.Width = [double]::NaN
                        $toggleButton.MinWidth = 180
                        $toggleButton.HorizontalContentAlignment = "Left"
                        $toggleButton.Style = $ToggleButtonStyle
                        [System.Windows.Automation.AutomationProperties]::SetName($toggleButton, $toggleContentOn)

                        $toggleButton.Tag = @{
                            contentOn = $toggleContentOn
                            contentOff = $toggleContentOff
                        }

                        $stackPanelContainer.Children.Add($toggleButton) | Out-Null

                        $sync[$entryInfo.Name] = $toggleButton

                        $sync[$entryInfo.Name].Add_Checked({
                            $this.Content = $this.Tag.contentOn
                        })

                        $sync[$entryInfo.Name].Add_Unchecked({
                            $this.Content = $this.Tag.contentOff
                        })

                        if ($null -eq $sync.Buttons) {
                            $sync.Buttons = [System.Collections.Generic.List[PSObject]]::new()
                        }

                        $toggleButton.Add_Click({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFButton $Sender.name
                        })
                        if ($sync.Buttons -notcontains $toggleButton.Name) {
                            $sync.Buttons.Add($toggleButton.Name) | Out-Null
                        }
                    }

                    "Combobox" {
                        $horizontalStackPanel = New-Object Windows.Controls.StackPanel
                        $horizontalStackPanel.Orientation = "Horizontal"
                        $horizontalStackPanel.Margin = "0,5,0,0"
                        [System.Windows.Automation.AutomationProperties]::SetName($horizontalStackPanel, $entryInfo.Content)

                        $label = New-Object Windows.Controls.Label
                        $label.Content = $entryInfo.Content
                        $label.HorizontalAlignment = "Left"
                        $label.ToolTip = $entryInfo.Description
                        $label.VerticalAlignment = "Center"
                        $label.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "ButtonFontSize")
                        $label.UseLayoutRounding = $true
                        $horizontalStackPanel.Children.Add($label) | Out-Null

                        $comboBox = New-Object Windows.Controls.ComboBox
                        $comboBox.Name = $entryInfo.Name
                        $comboBox.SetResourceReference([Windows.Controls.Control]::HeightProperty, "ButtonHeight")
                        $comboBox.Width = [double]::NaN
                        $comboBox.MinWidth = 150
                        $comboBox.MaxWidth = 230
                        $comboBox.HorizontalAlignment = "Left"
                        $comboBox.VerticalAlignment = "Center"
                        $comboBox.SetResourceReference([Windows.Controls.Control]::MarginProperty, "ButtonMargin")
                        $comboBox.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "ButtonFontSize")
                        $comboBox.UseLayoutRounding = $true
                        $comboBox.Tag = [pscustomobject]@{
                            Registry = $entryInfo.Registry
                            State = $null
                        }
                        [System.Windows.Automation.AutomationProperties]::SetName($comboBox, $entryInfo.Content)

                        $comboItems = if ($entryInfo.ComboItems -is [string]) {
                            if ($entryInfo.ComboItems.Contains("|")) {
                                $entryInfo.ComboItems -split "\|"
                            } else {
                                $entryInfo.ComboItems -split " "
                            }
                        } else {
                            @($entryInfo.ComboItems)
                        }

                        foreach ($comboitem in $comboItems) {
                            $comboBoxItem = New-Object Windows.Controls.ComboBoxItem
                            $comboBoxItem.Content = $comboitem
                            if ($entryInfo.ComboDescriptions) {
                                $comboDescription = $entryInfo.ComboDescriptions.PSObject.Properties[$comboitem].Value
                                if ($comboDescription) {
                                    $comboBoxItem.ToolTip = $comboDescription
                                }
                            }
                            $comboBoxItem.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "ButtonFontSize")
                            $comboBoxItem.UseLayoutRounding = $true
                            $comboBox.Items.Add($comboBoxItem) | Out-Null
                        }

                        $horizontalStackPanel.Children.Add($comboBox) | Out-Null
                        $stackPanelContainer.Children.Add($horizontalStackPanel) | Out-Null

                        if ($entryInfo.Registry -and @($entryInfo.Registry)[0].Values) {
                            try {
                                $comboBox.Tag.State = Get-WinUtilRegistryComboState -Registry $entryInfo.Registry
                                $comboBox.SelectedIndex = @($comboBox.Items.Content).IndexOf([string]$comboBox.Tag.State)
                            } catch {
                                $unknownStateItem = New-Object Windows.Controls.ComboBoxItem
                                $unknownStateItem.Content = "Özel / bilinmeyen durum - bir seçenek seçin"
                                $unknownStateItem.IsEnabled = $false
                                $unknownStateItem.ToolTip = "$($_.Exception.Message) Bu değerleri değiştirmek için desteklenen durumlardan birini seçin."
                                $comboBox.Items.Add($unknownStateItem) | Out-Null
                                $comboBox.SelectedItem = $unknownStateItem
                                $comboBox.ToolTip = $unknownStateItem.ToolTip
                            }
                        } else {
                            $comboBox.SelectedIndex = 0
                        }

                        # Set initial text
                        if ($comboBox.Items.Count -gt 0 -and $null -ne $comboBox.SelectedItem) {
                            $comboBox.Text = $comboBox.SelectedItem.Content
                        }

                        $sync[$entryInfo.Name] = $comboBox

                        # Add SelectionChanged event handler to update the text property
                        $comboBox.Add_SelectionChanged({
                            if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['ImportInProgress'] -eq $true) { return }
                            $selectedItem = $this.SelectedItem
                            if ($selectedItem) {
                                $this.Text = $selectedItem.Content
                                $registry = $this.Tag.Registry
                                if ($registry -and $selectedItem.IsEnabled -and $selectedItem.Content -ne $this.Tag.State) {
                                    $prevImportFlag = if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) { $sync['ImportInProgress'] } else { $null }
                                    try {
                                        Set-WinUtilRegistryComboState -Registry $registry -State $selectedItem.Content
                                        $this.Tag.State = $selectedItem.Content
                                        $this.ToolTip = $null
                                        $unknownStateItem = @($this.Items) | Where-Object Content -EQ "Özel / bilinmeyen durum - bir seçenek seçin" | Select-Object -First 1
                                        if ($unknownStateItem) {
                                            $this.Items.Remove($unknownStateItem)
                                        }
                                    } catch {
                                        $applyError = $_.Exception.Message
                                        if ([string]::IsNullOrWhiteSpace($applyError)) {
                                            $applyError = "Kayıt defteri durumu uygulanamadı: '$($selectedItem.Content)'."
                                        }
                                        $previousState = if ($this.Tag.State) { $this.Tag.State } else { "Özel / bilinmeyen durum - bir seçenek seçin" }
                                        if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) { $sync['ImportInProgress'] = $true }
                                        try {
                                            $this.SelectedItem = @($this.Items) | Where-Object Content -EQ $previousState | Select-Object -First 1
                                        } finally {
                                            if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) { $sync['ImportInProgress'] = $prevImportFlag }
                                        }
                                        [System.Windows.MessageBox]::Show(
                                            $applyError,
                                            "KaanUtil",
                                            [System.Windows.MessageBoxButton]::OK,
                                            [System.Windows.MessageBoxImage]::Warning
                                        ) | Out-Null
                                    }
                                }
                            }
                        })

                        if ($entryInfo.Registry -and @($entryInfo.Registry)[0].Values -and $entryInfo.Link) {
                            $textBlock = New-Object Windows.Controls.TextBlock
                            $textBlock.Name = $comboBox.Name + "Link"
                            $textBlock.Text = "(?)"
                            $textBlock.ToolTip = $entryInfo.Link
                            $textBlock.Style = $HoverTextBlockStyle
                            $textBlock.UseLayoutRounding = $true
                            $textBlock.VerticalAlignment = "Center"
                            $textBlock.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "FontSize")
                            $textBlock.Tag = $comboBox

                            $textBlock.Add_MouseUp({
                                [System.Object]$Sender = $args[0]
                                try {
                                    $uri = [System.Uri]([string]$Sender.ToolTip)
                                    if ($uri.Scheme -in @('http', 'https')) {
                                        Start-Process $Sender.ToolTip -ErrorAction Stop
                                    }
                                } catch { $null = $_ }
                            })

                            $horizontalStackPanel.Children.Add($textBlock) | Out-Null
                            $sync[$textBlock.Name] = $textBlock
                        }
                    }

                    "Button" {
                        $button = New-Object Windows.Controls.Button
                        $button.Name = $entryInfo.Name
                        $button.Content = $entryInfo.Content
                        $button.Cursor = [System.Windows.Input.Cursors]::Hand
                        $button.SetResourceReference([Windows.Controls.Control]::MarginProperty, "ButtonMargin")
                        $button.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "ButtonFontSize")
                        if (-not [string]::IsNullOrWhiteSpace([string]$entryInfo.Description)) {
                            $button.ToolTip = $entryInfo.Description
                        }
                        if ($null -ne $primaryButtonStyle -and $entryInfo.Name -in @("WPFInstall", "WPFFeatureInstall")) {
                            $button.Style = $primaryButtonStyle
                        }
                        if ($entryInfo.ButtonWidth) {
                            $baseWidth = [int]$entryInfo.ButtonWidth
                            $button.HorizontalAlignment = "Stretch"
                            $button.Width = [double]::NaN
                            $button.MinWidth = [math]::Min($baseWidth, 220)
                            $button.HorizontalContentAlignment = if ($entryInfo.Name -in @("WPFInstall", "WPFFeatureInstall")) { "Center" } else { "Left" }
                            $button.Padding = $btnPadding
                        } elseif ($targetGridName -eq "appscategory") {
                            $button.HorizontalAlignment = "Stretch"
                            $button.Width = [double]::NaN
                            $button.MinWidth = 186
                        } else {
                            $button.HorizontalAlignment = "Stretch"
                            $button.Width = [double]::NaN
                            $button.MinWidth = 180
                            $button.HorizontalContentAlignment = if ($entryInfo.Name -in @("WPFInstall", "WPFFeatureInstall")) { "Center" } else { "Left" }
                            $button.Padding = $btnPadding
                        }
                        [System.Windows.Automation.AutomationProperties]::SetName($button, $entryInfo.Content)
                        $stackPanelContainer.Children.Add($button) | Out-Null

                        $sync[$entryInfo.Name] = $button

                        if ($null -eq $sync.Buttons) {
                            $sync.Buttons = [System.Collections.Generic.List[PSObject]]::new()
                        }

                        $button.Add_Click({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFButton $Sender.name
                        })
                        if ($sync.Buttons -notcontains $button.Name) {
                            $sync.Buttons.Add($button.Name) | Out-Null
                        }
                    }

                    "RadioButton" {
                        # Check if a container for this GroupName already exists
                        if (-not $radioButtonGroups.ContainsKey($entryInfo.GroupName)) {
                            # Create a StackPanel for this group
                            $groupStackPanel = New-Object Windows.Controls.StackPanel
                            $groupStackPanel.Orientation = "Vertical"
                            [System.Windows.Automation.AutomationProperties]::SetName($groupStackPanel, $entryInfo.GroupName)
                            $radioButtonGroups[$entryInfo.GroupName] = $groupStackPanel

                            # Add the group container to the ItemsControl
                            $stackPanelContainer.Children.Add($groupStackPanel) | Out-Null
                        }
                        else {
                            # Retrieve the existing group container
                            $groupStackPanel = $radioButtonGroups[$entryInfo.GroupName]
                        }

                        # Create the RadioButton
                        $radioButton = New-Object Windows.Controls.RadioButton
                        $radioButton.Name = $entryInfo.Name
                        $radioButton.GroupName = $entryInfo.GroupName
                        $radioButton.Content = $entryInfo.Content
                        $radioButton.HorizontalAlignment = "Left"
                        $radioButton.SetResourceReference([Windows.Controls.Control]::MarginProperty, "CheckBoxMargin")
                        $radioButton.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "ButtonFontSize")
                        $radioButton.ToolTip = $entryInfo.Description
                        $radioButton.UseLayoutRounding = $true
                        [System.Windows.Automation.AutomationProperties]::SetName($radioButton, $entryInfo.Content)

                        if ($entryInfo.Checked -eq $true) {
                            $radioButton.IsChecked = $true
                        }

                        # Add the RadioButton to the group container
                        $groupStackPanel.Children.Add($radioButton) | Out-Null
                        $sync[$entryInfo.Name] = $radioButton
                    }

                    "Note" {
                        $textBlock = New-Object Windows.Controls.TextBlock
                        $textBlock.TextWrapping = "Wrap"
                        $textBlock.Margin = "5,5,5,5"
                        $textBlock.UseLayoutRounding = $true

                        $bulletBadge = [Windows.Documents.InlineUIContainer]::new((New-WinUtilFossBadge -Size 18 -Round))
                        $bulletBadge.BaselineAlignment = [Windows.BaselineAlignment]::Center

                        $textRun = New-Object Windows.Documents.Run
                        $textRun.Text = " $($entryInfo.Content)"
                        $textRun.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "FontSize")
                        $textRun.SetResourceReference([Windows.Documents.TextElement]::ForegroundProperty, "SuccessGlowColor")

                        $textBlock.Inlines.Add($bulletBadge)
                        $textBlock.Inlines.Add($textRun)

                        $stackPanelContainer.Children.Add($textBlock) | Out-Null
                    }

                    default {
                        $horizontalStackPanel = [Windows.Controls.StackPanel]::new()
                        $horizontalStackPanel.Orientation = "Horizontal"
                        [System.Windows.Automation.AutomationProperties]::SetName($horizontalStackPanel, $entryInfo.Content)

                        $checkBox = [Windows.Controls.CheckBox]::new()
                        $checkBox.Name = $entryInfo.Name
                        $checkBox.Content = $entryInfo.Content
                        $checkBox.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "FontSize")
                        $checkBox.ToolTip = Get-WinUtilEntryToolTip -Description $entryInfo.Description -Key $entryInfo.Name
                        $checkBox.SetResourceReference([Windows.Controls.Control]::MarginProperty, "CheckBoxMargin")
                        $checkBox.UseLayoutRounding = $true
                        [System.Windows.Automation.AutomationProperties]::SetName($checkBox, $entryInfo.Content)
                        if ($entryInfo.Checked -eq $true) {
                            $checkBox.IsChecked = $entryInfo.Checked
                        }
                        $horizontalStackPanel.Children.Add($checkBox) | Out-Null

                        if ($entryInfo.Link) {
                            $textBlock = New-Object Windows.Controls.TextBlock
                            $textBlock.Name = $checkBox.Name + "Link"
                            $textBlock.Text = "(?)"
                            $textBlock.ToolTip = $entryInfo.Link
                            $textBlock.Style = $HoverTextBlockStyle
                            $textBlock.UseLayoutRounding = $true

                            $textBlock.VerticalAlignment = "Center"
                            $textBlock.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "FontSize")
                            $textBlock.Tag = $checkBox

                            $textBlock.Add_MouseUp({
                                [System.Object]$Sender = $args[0]
                                try {
                                    $uri = [System.Uri]([string]$Sender.ToolTip)
                                    if ($uri.Scheme -in @('http', 'https')) {
                                        Start-Process $Sender.ToolTip -ErrorAction Stop
                                    }
                                } catch { $null = $_ }
                            })

                            $updateLinkMargin = {
                                [System.Object]$Sender = $args[0]
                                $linkedCheckBox = $Sender.Tag
                                $MarginTopBase = if ($linkedCheckBox) { $linkedCheckBox.Margin.Top } else { 0 }
                                $Sender.Margin = New-Object Windows.Thickness(
                                    [math]::Round($Sender.FontSize * 0.5),
                                    ($MarginTopBase - [math]::Round($Sender.FontSize / 2)),
                                    0, 0
                                )
                            }
                            $textBlock.Add_Loaded($updateLinkMargin)
                            $fontSizeDescriptor = [System.ComponentModel.DependencyPropertyDescriptor]::FromProperty(
                                [Windows.Controls.Control]::FontSizeProperty,
                                [Windows.Controls.TextBlock]
                            )
                            $fontSizeDescriptor.AddValueChanged($textBlock, $updateLinkMargin)
                            $cleanupLinkDesc = {
                                param($s)
                                try { $fontSizeDescriptor.RemoveValueChanged($s, $updateLinkMargin) } catch { $null = $_ }
                            }.GetNewClosure()
                            $textBlock.Add_Unloaded($cleanupLinkDesc)

                            $horizontalStackPanel.Children.Add($textBlock) | Out-Null

                            $sync[$textBlock.Name] = $textBlock
                        }

                        $stackPanelContainer.Children.Add($horizontalStackPanel) | Out-Null
                        $sync[$entryInfo.Name] = $checkBox

                        $sync[$entryInfo.Name].Add_Checked({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFSelectedCheckboxesUpdate -type "Add" -checkboxName $Sender.name
                        })

                        $sync[$entryInfo.Name].Add_Unchecked({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFSelectedCheckboxesUpdate -type "Remove" -checkboxName $Sender.name
                        })
                    }
                }

                $hasHwCompatCondition = (
                    $null -ne $entryInfo.RequiredChassis -or
                    $null -ne $entryInfo.RequiredCpuVendors -or
                    $null -ne $entryInfo.RequiredGpuVendors -or
                    $null -ne $entryInfo.ExcludedCpuTraits -or
                    $null -ne $entryInfo.MaxRamGB -or
                    $entryInfo.RequiresS3 -eq $true -or
                    $entryInfo.RequiresS0 -eq $true
                )
                $hasCompatCondition = (
                    $null -ne $entryInfo.MinBuild -or
                    $null -ne $entryInfo.MaxBuild -or
                    $null -ne $entryInfo.SupportedEditions -or
                    $null -ne $entryInfo.ExcludedEditions -or
                    $hasHwCompatCondition
                )
                $isConditionBlocked = $false
                $compatReason = ""
                if ($hasCompatCondition -and $hasCompatFn) {
                    $compat = Test-KaanTweakOsCompatibility -TweakEntry $entryInfo -TweakKey $entryInfo.Name -SystemProfile $uiSysProfile
                    $isConditionBlocked = ($null -ne $compat) -and (
                        ($null -ne $compat.PSObject.Properties['IsConditionBlocked'] -and $compat.IsConditionBlocked -eq $true) -or
                        ($null -ne $compat.PSObject.Properties['Compatible'] -and $compat.Compatible -eq $false)
                    )
                    if ($isConditionBlocked) {
                        $compatReason = [string]$compat.Reason
                        $uiCtrl = $sync[$entryInfo.Name]
                        if ($null -ne $uiCtrl) {
                            $uiCtrl.IsEnabled = $false
                            $existingTip = if ($uiCtrl.ToolTip) { [string]$uiCtrl.ToolTip + "`n`n" } else { "" }
                            $uiCtrl.ToolTip = $existingTip + "[Uyumsuz] " + $compatReason
                        }
                        if ($null -ne $toggleLabel) {
                            $toggleLabel.IsEnabled = $false
                            $lblTip = if ($toggleLabel.ToolTip) { [string]$toggleLabel.ToolTip + "`n`n" } else { "" }
                            $toggleLabel.ToolTip = $lblTip + "[Uyumsuz] " + $compatReason
                        }
                    }
                }
                if ($usedFastProfileFallback -and $hasHwCompatCondition -and -not $isConditionBlocked -and $null -ne $sync -and ($sync -is [System.Collections.IDictionary])) {
                    if ($null -eq $sync['DeferredCompatEntries'] -or -not ($sync['DeferredCompatEntries'] -is [System.Collections.IDictionary])) {
                        $sync['DeferredCompatEntries'] = [hashtable]::Synchronized(@{})
                    }
                    $sync['DeferredCompatEntries'][$entryInfo.Name] = @{
                        Entry          = $entryInfo
                        TargetGridName = $targetGridName
                        Row            = if ($entryInfo.Type -eq "Toggle") { $dockPanel } else { $horizontalStackPanel }
                        ToggleLabel    = $toggleLabel
                    }
                }

                # Scan-First live state + Risk normalization + Condition lock badge + TechnicalTarget Expander
                $rawRisk = if (-not [string]::IsNullOrWhiteSpace([string]$entryInfo.RiskLevel)) { [string]$entryInfo.RiskLevel } else { [string]$entryInfo.Risk }
                $normRisk = switch ($rawRisk.Trim().ToLowerInvariant()) {
                    "safe"         { "Safe" }
                    "moderate"     { "Moderate" }
                    "caution"      { "Moderate" }
                    "risky"        { "Risky" }
                    "advanced"     { "Risky" }
                    "irreversible" { "Risky" }
                    default        { "" }
                }
                $curState = "Unknown"
                if ($isConditionBlocked) {
                    $curState = "Blocked"
                } elseif ($targetGridName -eq "tweakspanel") {
                    if ($null -ne $tweakStatePrefetch -and $tweakStatePrefetch.Contains($entryInfo.Name)) {
                        $curState = [string]$tweakStatePrefetch[$entryInfo.Name]
                        $tweakStatePrefetch.Remove($entryInfo.Name)
                    } elseif ($hasCurrentStateFn) {
                        try {
                            $curState = Get-KaanTweakCurrentState -TweakEntry $entryInfo -TweakKey $entryInfo.Name -SystemProfile $uiSysProfile -SkipSlowCim
                        } catch {
                            $curState = "Unknown"
                        }
                    }
                }

                # Attach compact inline badges and optional TechnicalTarget Expander to checkbox/toggle rows
                if ($horizontalStackPanel -and $entryInfo.Type -notin @("Toggle", "Combobox", "Button", "RadioButton", "Note")) {
                    $hasTechExpander = (-not [string]::IsNullOrWhiteSpace([string]$entryInfo.TechnicalTarget) -and $targetGridName -eq "tweakspanel")
                    if ($hasTechExpander) {
                        $horizontalStackPanel.Orientation = "Vertical"
                        $horizontalStackPanel.Margin = $rowMarginVert
                    }
                    $horizontalStackPanel.Tag = @{
                        Key                = $entryInfo.Name
                        RiskLevel          = $normRisk
                        CurrentState       = $curState
                        IsConditionBlocked = $isConditionBlocked
                    }
                    $badgeMargin = if ($hasTechExpander) { $badgeMarginVert } else { $badgeMarginHoriz }
                    if ($isConditionBlocked) {
                        $lockBadge = [Windows.Controls.TextBlock]::new()
                        $lockBadge.Background = [Windows.Media.Brushes]::Transparent
                        $lockBadge.Margin = $badgeMargin
                        $lockBadge.VerticalAlignment = "Center"
                        $lockBadge.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                        $lockBadge.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "WarningGlowColor")
                        $lockIconRun = [Windows.Documents.Run]::new([string][char]0xE72E)
                        $lockIconRun.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, "IconFontFamily")
                        $lockTextRun = [Windows.Documents.Run]::new(" Uyumsuz")
                        $lockTextRun.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, "FontFamily")
                        [void]$lockBadge.Inlines.Add($lockIconRun)
                        [void]$lockBadge.Inlines.Add($lockTextRun)
                        if (-not [string]::IsNullOrWhiteSpace($compatReason)) {
                            $lockBadge.ToolTip = $compatReason
                        }
                        $horizontalStackPanel.Children.Add($lockBadge) | Out-Null
                    } elseif ($targetGridName -eq "tweakspanel" -and $curState -eq "Applied") {
                        $appliedBadge = [Windows.Controls.TextBlock]::new()
                        $appliedBadge.Text = ([string][char]0x2713) + " Uygulandı"
                        $appliedBadge.Background = [Windows.Media.Brushes]::Transparent
                        $appliedBadge.Margin = $badgeMargin
                        $appliedBadge.VerticalAlignment = "Center"
                        $appliedBadge.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                        $appliedBadge.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "SuccessGlowColor")
                        $horizontalStackPanel.Children.Add($appliedBadge) | Out-Null
                    }
                    if ($hasTechExpander) {
                        $techExpander = [Windows.Controls.Expander]::new()
                        $techExpander.Header = "Teknik Detay"
                        $techExpander.ExpandDirection = [Windows.Controls.ExpandDirection]::Down
                        $techExpander.IsExpanded = $false
                        $techExpander.Margin = $techExpanderMargin
                        $techExpander.HorizontalAlignment = "Stretch"
                        $techExpander.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                        $techExpander.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "MutedForegroundColor")
                        $techExpander.Tag = [string]$entryInfo.TechnicalTarget
                        $techExpander.Add_Expanded($onTechExpanderExpanded)
                        $horizontalStackPanel.Children.Add($techExpander) | Out-Null
                    }
                } elseif ($dockPanel -and $entryInfo.Type -eq "Toggle") {
                    $dockPanel.Tag = @{
                        Key                = $entryInfo.Name
                        RiskLevel          = $normRisk
                        CurrentState       = $curState
                        IsConditionBlocked = $isConditionBlocked
                    }
                }

                # Risk class and reversibility (config Risk / Reversible) are shown in the tooltip
                if (-not [string]::IsNullOrWhiteSpace([string]$entryInfo.Risk) -and $null -ne $sync[$entryInfo.Name]) {
                    $riskLabel = switch ([string]$entryInfo.Risk) {
                        "safe"     { "Güvenli" }
                        "caution"  { "Orta" }
                        "advanced" { "İleri Düzey" }
                        default    { [string]$entryInfo.Risk }
                    }
                    $revLabel = if ($entryInfo.Reversible -eq $false) { "Geri alınamaz" } else { "Geri alınabilir" }
                    $riskCtrl = $sync[$entryInfo.Name]
                    if ($null -ne $riskCtrl.PSObject.Properties['ToolTip']) {
                        $riskTip = if ($riskCtrl.ToolTip) { [string]$riskCtrl.ToolTip + "`n" } else { "" }
                        $riskCtrl.ToolTip = $riskTip + "Risk: $riskLabel | $revLabel"
                    }
                    if ($null -ne $toggleLabel -and $null -ne $toggleLabel.PSObject.Properties['ToolTip']) {
                        $lblRiskTip = if ($toggleLabel.ToolTip) { [string]$toggleLabel.ToolTip + "`n" } else { "" }
                        $toggleLabel.ToolTip = $lblRiskTip + "Risk: $riskLabel | $revLabel"
                    }
                }

                if ($entryInfo.Protected -eq $true -and $null -ne $sync[$entryInfo.Name]) {
                    $protCtrl = $sync[$entryInfo.Name]
                    if ($null -ne $protCtrl.PSObject.Properties['ToolTip']) {
                        $protTip = if ($protCtrl.ToolTip) { [string]$protCtrl.ToolTip + "`n" } else { "" }
                        $protCtrl.ToolTip = $protTip + "Korunan Paket (İzin Listesi)"
                    }
                }
            }
        }
    }

    # Warm hardware/OS profile cache once in the background after a fast-fallback yielding build,
    # then refresh the status bar and re-evaluate deferred hardware/power-conditional entries on the UI thread.
    # Posted at ApplicationIdle so Start-WinUtilUserInterface's Background Initialize-WinUtilRunspacePool
    # and active tab rendering finish first without stalling the UI thread on synchronous pool creation.
    if ($usedFastProfileFallback -and $hasSysProfileFn -and $null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and
        $sync['KaanSystemProfileWarmupStarted'] -ne $true -and (Get-Command -Name 'Invoke-WPFRunspace' -ErrorAction SilentlyContinue) -and
        (Test-WinUtilUIAlive)) {
        $sync['KaanSystemProfileWarmupStarted'] = $true
        $sync.Form.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::ApplicationIdle, [action]{
            if (-not (Test-WinUtilUIAlive)) { return }
            try {
                $null = Invoke-WPFRunspace -ScriptBlock {
                    [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
                    [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
                    $thread = [System.Threading.Thread]::CurrentThread
                    $prevPriority = $thread.Priority
                    $thread.Priority = [System.Threading.ThreadPriority]::BelowNormal
                    try {
                        $prof = Get-KaanSystemProfile
                        if ($null -eq $prof) {
                            $sync['KaanSystemProfileWarmupStarted'] = $false
                        }
                        if ($null -ne $prof -and (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) -and (Test-WinUtilUIAlive)) {
                            Invoke-WPFUIThread -Async -ScriptBlock {
                                if (-not (Test-WinUtilUIAlive)) { return }
                                if (Get-Command -Name 'Update-WinUtilStatusBar' -ErrorAction SilentlyContinue) {
                                    Update-WinUtilStatusBar
                                }
                                $fullProf = $sync['KaanSystemProfileCache']
                                $deferred = $sync['DeferredCompatEntries']
                                if ($null -ne $fullProf -and $null -ne $deferred -and $deferred.Count -gt 0 -and (Test-Path -LiteralPath 'Function:\Test-KaanTweakOsCompatibility')) {
                                    foreach ($defKey in @($deferred.Keys)) {
                                        $item = $deferred[$defKey]
                                        if ($null -eq $item) { continue }
                                        try {
                                            $compat = Test-KaanTweakOsCompatibility -TweakEntry $item.Entry -TweakKey $defKey -SystemProfile $fullProf
                                            $blocked = ($null -ne $compat) -and (
                                                ($null -ne $compat.PSObject.Properties['IsConditionBlocked'] -and $compat.IsConditionBlocked -eq $true) -or
                                                ($null -ne $compat.PSObject.Properties['Compatible'] -and $compat.Compatible -eq $false)
                                            )
                                            if ($blocked) {
                                                $reason = [string]$compat.Reason
                                                $ctrl = $sync[$defKey]
                                                if ($null -ne $ctrl) {
                                                    $ctrl.IsEnabled = $false
                                                    $tip = if ($ctrl.ToolTip) { [string]$ctrl.ToolTip + "`n`n" } else { "" }
                                                    $ctrl.ToolTip = $tip + "[Uyumsuz] " + $reason
                                                }
                                                if ($null -ne $item.ToggleLabel) {
                                                    $item.ToggleLabel.IsEnabled = $false
                                                    $lTip = if ($item.ToggleLabel.ToolTip) { [string]$item.ToggleLabel.ToolTip + "`n`n" } else { "" }
                                                    $item.ToggleLabel.ToolTip = $lTip + "[Uyumsuz] " + $reason
                                                }
                                                if ($null -ne $item.Row -and $item.Entry.Type -notin @("Toggle", "Combobox", "Button", "RadioButton", "Note")) {
                                                    $lockBadge = New-Object Windows.Controls.TextBlock
                                                    $lockBadge.Background = [Windows.Media.Brushes]::Transparent
                                                    $lockBadge.Margin = if ($item.Row -is [Windows.Controls.StackPanel] -and $item.Row.Orientation -eq [Windows.Controls.Orientation]::Vertical) { New-Object Windows.Thickness(26, 0, 0, 2) } else { New-Object Windows.Thickness(8, 0, 0, 0) }
                                                    $lockBadge.VerticalAlignment = "Center"
                                                    $lockBadge.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                                                    $lockBadge.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "WarningGlowColor")
                                                    $lockIconRun = New-Object Windows.Documents.Run ([string][char]0xE72E)
                                                    $lockIconRun.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, "IconFontFamily")
                                                    $lockTextRun = New-Object Windows.Documents.Run " Uyumsuz"
                                                    $lockTextRun.SetResourceReference([Windows.Documents.TextElement]::FontFamilyProperty, "FontFamily")
                                                    [void]$lockBadge.Inlines.Add($lockIconRun)
                                                    [void]$lockBadge.Inlines.Add($lockTextRun)
                                                    if (-not [string]::IsNullOrWhiteSpace($reason)) { $lockBadge.ToolTip = $reason }
                                                    $item.Row.Children.Add($lockBadge) | Out-Null
                                                }
                                                if ($null -ne $item.Row -and $item.Row.Tag -is [System.Collections.IDictionary]) {
                                                    $item.Row.Tag['CurrentState'] = 'Blocked'
                                                    $item.Row.Tag['IsConditionBlocked'] = $true
                                                }
                                            }
                                        } catch {
                                            $null = $_
                                        }
                                    }
                                    $deferred.Clear()
                                }
                            }
                        }
                    } catch {
                        $sync['KaanSystemProfileWarmupStarted'] = $false
                        $null = $_
                    } finally {
                        $thread.Priority = $prevPriority
                    }
                }
            } catch {
                $sync['KaanSystemProfileWarmupStarted'] = $false
                $null = $_
            }
        }) | Out-Null
    }

    # A search event can run inside one of the yielded dispatcher frames above. Controls added
    # after that event start visible, so reapply the live filter once this tab is complete.
    $filterPanel = switch ($sync.currentTab) {
        "Tweaks" { "tweakspanel" }
        "AppX"   { "appxpanel" }
        "Config" { "featurespanel" }
    }
    if ($filterPanel -eq $targetGridName -and $null -ne $sync.SearchBar) {
        Find-TweaksByNameOrDescription -SearchString $sync.SearchBar.Text
    }

    # The two Crysis tabs are drawn by the code above like every other tab; what only they have
    # (their own search box, live state, counter) is wired onto the finished panel
    $crysisLayout = Get-KaanCrysisTabLayout -TargetGridName $targetGridName
    if ($null -ne $crysisLayout) {
        Initialize-WPFCrysisTab -Layout $crysisLayout -ConfigVariable $configVariable -TargetGrid $targetGrid -Yield:$Yield
    }
}
