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

    # Convert PSCustomObject to Hashtable. A key starting with '_' is metadata (for example a
    # config's _meta block), not an entry: drawn, it became an empty checkbox named "_meta".
    $configHashtable = @{}
    foreach ($configProperty in $configVariable.PSObject.Properties) {
        if ($configProperty.Name.StartsWith('_', [System.StringComparison]::Ordinal)) {
            continue
        }
        $configHashtable[$configProperty.Name] = $configProperty.Value
    }

    $radioButtonGroups = @{}

    $organizedData = @{}
    # Iterate through JSON data and organize by panel and category
    foreach ($entry in $configHashtable.Keys) {
        $entryInfo = $configHashtable[$entry]

        # Create an object for the application
        $entryObject = [PSCustomObject]@{
            Name              = $entry
            Category          = if ($entryInfo.Category) { $entryInfo.Category } elseif ($entryInfo.category) { $entryInfo.category } else { "General" }
            Content           = $entryInfo.Content
            Panel             = if ($entryInfo.Panel) { [string]$entryInfo.Panel } elseif ($entryInfo.panel) { [string]$entryInfo.panel } else { "0" }
            Link              = if ($entryInfo.link) { $entryInfo.link } else { $entryInfo.Link }
            Description       = if ($entryInfo.description) { $entryInfo.description } else { $entryInfo.Description }
            Type              = if ($entryInfo.type) { $entryInfo.type } else { $entryInfo.Type }
            ComboItems        = $entryInfo.ComboItems
            ComboDescriptions = $entryInfo.ComboDescriptions
            Registry          = $entryInfo.registry
            Service           = $entryInfo.service
            Checked           = $entryInfo.Checked
            Order             = $entryInfo.Order
            ButtonWidth       = $entryInfo.ButtonWidth
            GroupName         = $entryInfo.GroupName  # Added for RadioButton groupings
            MinBuild          = $entryInfo.MinBuild
            MaxBuild          = $entryInfo.MaxBuild
            SupportedEditions = $entryInfo.SupportedEditions
            ExcludedEditions  = $entryInfo.ExcludedEditions
            RequiredChassis   = $entryInfo.RequiredChassis
            RequiredCpuVendors = $entryInfo.RequiredCpuVendors
            RequiredGpuVendors = $entryInfo.RequiredGpuVendors
            ExcludedCpuTraits = $entryInfo.ExcludedCpuTraits
            MaxRamGB          = $entryInfo.MaxRamGB
            RequiresS3        = $entryInfo.RequiresS3
            RequiresS0        = $entryInfo.RequiresS0
            Risk              = $entryInfo.Risk
            RiskLevel         = if ($entryInfo.RiskLevel) { $entryInfo.RiskLevel } else { $entryInfo.Risk }
            RequiresReboot    = $entryInfo.RequiresReboot
            ImpactLabel       = $entryInfo.ImpactLabel
            TechnicalTarget   = $entryInfo.TechnicalTarget
            Reversible        = $entryInfo.Reversible
            Protected         = $entryInfo.Protected
        }

        if (-not $organizedData.ContainsKey($entryObject.Panel)) {
            $organizedData[$entryObject.Panel] = @{}
        }

        if (-not $organizedData[$entryObject.Panel].ContainsKey($entryObject.Category)) {
            $organizedData[$entryObject.Panel][$entryObject.Category] = @()
        }

        # Store application data in an array under the category
        $organizedData[$entryObject.Panel][$entryObject.Category] += $entryObject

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
    } elseif ($needsSysProfile -and $Yield) {
        # Yielding UI build must never block on cold WMI/CIM + powercfg; use a fast registry-only snapshot
        # and re-evaluate hardware/power-conditional entries asynchronously once the worker warms the cache.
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

    # Initialize panel count
    $panelcount = 0

    # Iterate through 'organizedData' by panel, category, and application
    $yieldClock = [System.Diagnostics.Stopwatch]::StartNew()
    foreach ($panelKey in ($organizedData.Keys | Sort-Object)) {
        # Create a Border for each column
        $border = New-Object Windows.Controls.Border
        $border.VerticalAlignment = "Stretch"
        [System.Windows.Controls.Grid]::SetColumn($border, $panelcount)
        $border.style = $borderstyle
        $targetGrid.Children.Add($border) | Out-Null

        # Use a DockPanel to contain the content
        $dockPanelContainer = New-Object Windows.Controls.DockPanel
        $border.Child = $dockPanelContainer

        # Create a StackPanel for application content controls
        $stackPanelContainer = New-Object Windows.Controls.StackPanel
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

            $label = New-Object Windows.Controls.Label
            $categoryCleanName = $category -replace ".*__", ""
            $label.Content = $categoryCleanName
            $label.Focusable = $true
            $label.IsTabStop = $true
            $label.FontWeight = 'SemiBold'
            $label.Padding = New-Object Windows.Thickness(4, 10, 4, 5)
            $label.Margin = New-Object Windows.Thickness(0, 6, 0, 6)
            $label.BorderThickness = New-Object Windows.Thickness(0, 0, 0, 1)
            $label.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, "CardBorderColor")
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
                switch ($_.Type) {
                    'Button' { 1 }
                    'Combobox' { 2 }
                    'Note' { 3 }
                    default { 0 }
                }
            }}, @{Expression = {
                $entryOrder = 0
                if ($useSortByOrder -and -not [int]::TryParse([string]$_.Order, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$entryOrder)) {
                    $entryOrder = 9999
                }
                $entryOrder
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

                # Create the UI elements based on the entry type
                $toggleLabel = $null
                switch ($entryInfo.Type) {
                    "Toggle" {
                        $dockPanel = New-Object Windows.Controls.DockPanel
                        [System.Windows.Automation.AutomationProperties]::SetName($dockPanel, $entryInfo.Content)
                        $checkBox = New-Object Windows.Controls.CheckBox
                        $checkBox.Name = $entryInfo.Name
                        $checkBox.HorizontalAlignment = "Right"
                        $checkBox.UseLayoutRounding = $true
                        [System.Windows.Automation.AutomationProperties]::SetName($checkBox, $entryInfo.Content)
                        $dockPanel.Children.Add($checkBox) | Out-Null
                        $checkBox.Style = $ColorfulToggleSwitchStyle

                        $label = New-Object Windows.Controls.Label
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
                        $toggleButton.Content = $entryInfo.Content[1]
                        $toggleButton.ToolTip = Get-WinUtilEntryToolTip -Description $entryInfo.Description -Key $entryInfo.Name
                        $toggleButton.HorizontalAlignment = "Left"
                        $toggleButton.Style = $ToggleButtonStyle
                        [System.Windows.Automation.AutomationProperties]::SetName($toggleButton, $entryInfo.Content[0])

                        $toggleContentOn = if (@($entryInfo.Content).Count -ge 1) { @($entryInfo.Content)[0] } else { "" }
                        $toggleButton.Tag = @{
                            contentOn = $toggleContentOn
                            contentOff = if (@($entryInfo.Content).Count -ge 2) { @($entryInfo.Content)[1] } else { $toggleContentOn }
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

                        if ($sync.Buttons -notcontains $toggleButton.Name) {
                            $toggleButton.Add_Click({
                                [System.Object]$Sender = $args[0]
                                Invoke-WPFButton $Sender.name
                            })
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
                        $comboBox.SetResourceReference([Windows.Controls.Control]::WidthProperty, "ButtonWidth")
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
                        if ($comboBox.Items.Count -gt 0) {
                            $comboBox.Text = $comboBox.SelectedItem.Content
                        }

                        $sync[$entryInfo.Name] = $comboBox

                        # Add SelectionChanged event handler to update the text property
                        $comboBox.Add_SelectionChanged({
                            $selectedItem = $this.SelectedItem
                            if ($selectedItem) {
                                $this.Text = $selectedItem.Content
                                $registry = $this.Tag.Registry
                                if ($registry -and $selectedItem.IsEnabled -and $selectedItem.Content -ne $this.Tag.State) {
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
                                        $this.SelectedItem = @($this.Items) | Where-Object Content -EQ $previousState | Select-Object -First 1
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
                                Start-Process $Sender.ToolTip -ErrorAction Stop
                            })

                            $horizontalStackPanel.Children.Add($textBlock) | Out-Null
                            $sync[$textBlock.Name] = $textBlock
                        }
                    }

                    "Button" {
                        $button = New-Object Windows.Controls.Button
                        $button.Name = $entryInfo.Name
                        $button.Content = $entryInfo.Content
                        $button.HorizontalAlignment = "Left"
                        $button.SetResourceReference([Windows.Controls.Control]::MarginProperty, "ButtonMargin")
                        $button.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "ButtonFontSize")
                        if (-not [string]::IsNullOrWhiteSpace([string]$entryInfo.Description)) {
                            $button.ToolTip = $entryInfo.Description
                        }
                        if ($entryInfo.ButtonWidth) {
                            $baseWidth = [int]$entryInfo.ButtonWidth
                            $button.Width = [math]::Max($baseWidth, 350)
                        }
                        [System.Windows.Automation.AutomationProperties]::SetName($button, $entryInfo.Content)
                        $stackPanelContainer.Children.Add($button) | Out-Null

                        $sync[$entryInfo.Name] = $button

                        if ($null -eq $sync.Buttons) {
                            $sync.Buttons = [System.Collections.Generic.List[PSObject]]::new()
                        }

                        if ($sync.Buttons -notcontains $button.Name) {
                            $button.Add_Click({
                                [System.Object]$Sender = $args[0]
                                Invoke-WPFButton $Sender.name
                            })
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
                        $textRun.Foreground = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromRgb(19, 143, 83))

                        $textBlock.Inlines.Add($bulletBadge)
                        $textBlock.Inlines.Add($textRun)

                        $stackPanelContainer.Children.Add($textBlock) | Out-Null
                    }

                    default {
                        $horizontalStackPanel = New-Object Windows.Controls.StackPanel
                        $horizontalStackPanel.Orientation = "Horizontal"
                        [System.Windows.Automation.AutomationProperties]::SetName($horizontalStackPanel, $entryInfo.Content)

                        $checkBox = New-Object Windows.Controls.CheckBox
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
                                Start-Process $Sender.ToolTip -ErrorAction Stop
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
                        Row            = $horizontalStackPanel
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
                if ($horizontalStackPanel -and $entryInfo.Type -notin @("Combobox", "Button", "RadioButton", "Note")) {
                    $horizontalStackPanel.Tag = @{
                        Key                = $entryInfo.Name
                        RiskLevel          = $normRisk
                        CurrentState       = $curState
                        IsConditionBlocked = $isConditionBlocked
                    }
                    if ($isConditionBlocked) {
                        $lockBadge = New-Object Windows.Controls.TextBlock
                        $lockBadge.Text = ([string][char]0xE72E) + " Uyumsuz"
                        $lockBadge.Background = [Windows.Media.Brushes]::Transparent
                        $lockBadge.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
                        $lockBadge.VerticalAlignment = "Center"
                        $lockBadge.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                        $lockBadge.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "WarningGlowColor")
                        if (-not [string]::IsNullOrWhiteSpace($compatReason)) {
                            $lockBadge.ToolTip = $compatReason
                        }
                        $horizontalStackPanel.Children.Add($lockBadge) | Out-Null
                    } elseif ($targetGridName -eq "tweakspanel" -and $curState -eq "Applied") {
                        $appliedBadge = New-Object Windows.Controls.TextBlock
                        $appliedBadge.Text = ([string][char]0x2713) + " Uygulandı"
                        $appliedBadge.Background = [Windows.Media.Brushes]::Transparent
                        $appliedBadge.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
                        $appliedBadge.VerticalAlignment = "Center"
                        $appliedBadge.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                        $appliedBadge.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "SuccessGlowColor")
                        $horizontalStackPanel.Children.Add($appliedBadge) | Out-Null
                    }
                    if (-not [string]::IsNullOrWhiteSpace([string]$entryInfo.TechnicalTarget) -and $targetGridName -eq "tweakspanel") {
                        $horizontalStackPanel.Margin = New-Object Windows.Thickness(0, 2, 0, 2)
                        $techExpander = New-Object Windows.Controls.Expander
                        $techExpander.Header = "Teknik Detay"
                        $techExpander.ExpandDirection = [Windows.Controls.ExpandDirection]::Down
                        $techExpander.IsExpanded = $false
                        $techExpander.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
                        $techExpander.VerticalAlignment = "Center"
                        $techExpander.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                        $techExpander.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "MutedForegroundColor")
                        $techText = New-Object Windows.Controls.TextBlock
                        $techText.Text = [string]$entryInfo.TechnicalTarget
                        $techText.TextWrapping = "Wrap"
                        $techText.MaxWidth = 360
                        $techText.Margin = New-Object Windows.Thickness(4, 4, 4, 2)
                        $techText.Background = [Windows.Media.Brushes]::Transparent
                        $techText.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                        $techText.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "MutedForegroundColor")
                        $techExpander.Content = $techText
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
                                                if ($null -ne $item.Row -and $item.Entry.Type -notin @("Combobox", "Button", "RadioButton", "Note")) {
                                                    $lockBadge = New-Object Windows.Controls.TextBlock
                                                    $lockBadge.Text = ([string][char]0xE72E) + " Uyumsuz"
                                                    $lockBadge.Background = [Windows.Media.Brushes]::Transparent
                                                    $lockBadge.Margin = New-Object Windows.Thickness(8, 0, 0, 0)
                                                    $lockBadge.VerticalAlignment = "Center"
                                                    $lockBadge.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "BadgeFontSize")
                                                    $lockBadge.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "WarningGlowColor")
                                                    if (-not [string]::IsNullOrWhiteSpace($reason)) { $lockBadge.ToolTip = $reason }
                                                    $item.Row.Children.Add($lockBadge) | Out-Null
                                                    if ($item.Row.Tag -is [System.Collections.IDictionary]) {
                                                        $item.Row.Tag['CurrentState'] = 'Blocked'
                                                        $item.Row.Tag['IsConditionBlocked'] = $true
                                                    }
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
        "AppX" { "appxpanel" }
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

function Get-KaanCrysisTabLayout {
    <#
    .SYNOPSIS
        The static controls of one advanced tab, by the name of its generated panel or its tab.
    .DESCRIPTION
        One table, so the renderer, the search, the counter and the tests agree on the names
        xaml/inputXML.xaml gives these controls (with legacy CrysisConfig/CrysisTweaks aliases).
        Returns $null for anything else.
    #>
    param(
        [string]$TargetGridName,
        [string]$TabName
    )

    $layouts = @(
        @{
            Tab = "KaanConfig"; LegacyTab = "CrysisConfig"
            Panel = "kaanconfigpanel"; LegacyPanel = "crysisconfigpanel"
            ListName = "selectedCrysisConfigs"
            Search = "SearchBar"; LegacySearch = "WPFCrysisConfigSearch"
            Count = "WPFKaanConfigSelectedCount"; LegacyCount = "WPFCrysisConfigSelectedCount"
            Summary = "WPFKaanConfigSummary"; LegacySummary = "WPFCrysisConfigSummary"
            Empty = "WPFKaanConfigEmpty"; LegacyEmpty = "WPFCrysisConfigEmpty"
        },
        @{
            Tab = "KaanTweaks"; LegacyTab = "CrysisTweaks"
            Panel = "kaantweakspanel"; LegacyPanel = "crysistweakspanel"
            ListName = "selectedCrysisTweaks"
            Search = "SearchBar"; LegacySearch = "WPFCrysisTweaksSearch"
            Count = "WPFKaanTweaksSelectedCount"; LegacyCount = "WPFCrysisTweaksSelectedCount"
            Summary = "WPFKaanTweaksSummary"; LegacySummary = "WPFCrysisTweaksSummary"
            Empty = "WPFKaanTweaksEmpty"; LegacyEmpty = "WPFCrysisTweaksEmpty"
        }
    )

    foreach ($layout in $layouts) {
        if ([string]::Equals($layout.Panel, $TargetGridName, [System.StringComparison]::OrdinalIgnoreCase) -or
            [string]::Equals($layout.LegacyPanel, $TargetGridName, [System.StringComparison]::OrdinalIgnoreCase) -or
            [string]::Equals($layout.Tab, $TabName, [System.StringComparison]::OrdinalIgnoreCase) -or
            [string]::Equals($layout.LegacyTab, $TabName, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $layout
        }
    }
    return $null
}

function ConvertTo-KaanSearchFold {
    <#
    .SYNOPSIS
        Lower-cases text for searching, the same way on every Windows locale.
    .DESCRIPTION
        The configs mix Turkish ("Sızıntı") with ASCII transliterations ("Sizinti"), and on a
        Turkish system ToLower() turns 'I' into 'ı'. Both sides of a search go through this, so
        "sizinti", "SIZINTI" and "Sızıntı" all find the same entry: Turkish letters fold to their
        ASCII base, everything else is lowered with the invariant culture.
    #>
    param([string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ""
    }

    # Native Replace calls, not a character loop: this runs over every entry's text on each build
    $folded = $Text.Replace([string][char]0x0130, "i").Replace([string][char]0x0131, "i")
    $folded = $folded.Replace([string][char]0x015E, "s").Replace([string][char]0x015F, "s")
    $folded = $folded.Replace([string][char]0x011E, "g").Replace([string][char]0x011F, "g")
    $folded = $folded.Replace([string][char]0x00DC, "u").Replace([string][char]0x00FC, "u")
    $folded = $folded.Replace([string][char]0x00D6, "o").Replace([string][char]0x00F6, "o")
    $folded = $folded.Replace([string][char]0x00C7, "c").Replace([string][char]0x00E7, "c")
    return $folded.ToLowerInvariant()
}

function Test-KaanRegistryEntryState {
    <#
    .SYNOPSIS
        Whether one declarative registry entry currently holds its applied value. READ-ONLY.
    .DESCRIPTION
        Opens the key read-only through Microsoft.Win32.Registry; nothing is created or written.
        '<RemoveEntry>' as the applied value means "absent". Returns $true / $false, or $null when
        the state cannot be read (unsupported path, access denied, a value type not compared).
    #>
    param(
        [string]$Path,
        [string]$Name,
        $Expected
    )

    $pathMatch = [regex]::Match([string]$Path, '^(HKLM|HKEY_LOCAL_MACHINE|HKCU|HKEY_CURRENT_USER):?\\(.+)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
    if (-not $pathMatch.Success -or [string]::IsNullOrEmpty($Name)) {
        return $null
    }
    $hive = $pathMatch.Groups[1].Value.ToUpperInvariant()
    $baseKey = if ($hive -eq "HKLM" -or $hive -eq "HKEY_LOCAL_MACHINE") { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
    $isRemoval = [string]$Expected -eq "<RemoveEntry>"

    $key = $null
    try {
        $key = $baseKey.OpenSubKey($pathMatch.Groups[2].Value, $false)
        if ($null -eq $key) {
            return $isRemoval
        }
        $present = $false
        foreach ($valueName in $key.GetValueNames()) {
            if ([string]::Equals($valueName, $Name, [System.StringComparison]::OrdinalIgnoreCase)) {
                $present = $true
                break
            }
        }
        if ($isRemoval) {
            return (-not $present)
        }
        if (-not $present) {
            return $false
        }

        $actual = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($null -eq $actual) {
            return $false
        }
        if ($actual -is [int] -or $actual -is [long]) {
            $actualNumber = [long]$actual
            if ($actual -is [int] -and $actualNumber -lt 0) {
                # A DWORD above 0x7FFFFFFF reads back as a negative Int32
                $actualNumber += 4294967296
            }
            $expectedNumber = 0L
            if (-not [long]::TryParse([string]$Expected, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$expectedNumber)) {
                return $false
            }
            return ($actualNumber -eq $expectedNumber)
        }
        if ($actual -is [string]) {
            return [string]::Equals($actual, [string]$Expected, [System.StringComparison]::Ordinal)
        }
        return $null
    } catch {
        return $null
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
    }
}

function Test-KaanServiceStartState {
    <#
    .SYNOPSIS
        Whether a service is set to the given startup type. READ-ONLY (reads the Services key).
    .OUTPUTS
        $true / $false, or $null when the service or its Start value does not exist.
    #>
    param(
        [string]$Name,
        [string]$StartupType
    )

    if ([string]::IsNullOrWhiteSpace($Name) -or [string]::IsNullOrWhiteSpace($StartupType)) {
        return $null
    }

    $key = $null
    try {
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey("SYSTEM\CurrentControlSet\Services\$Name", $false)
        if ($null -eq $key) {
            return $null
        }
        $start = $key.GetValue("Start", $null)
        $delayed = $key.GetValue("DelayedAutostart", 0)
    } catch {
        return $null
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
    }
    if ($null -eq $start) {
        return $null
    }

    $actual = switch ([int]$start) {
        0 { "Boot" }
        1 { "System" }
        2 { if ([int]$delayed -eq 1) { "AutomaticDelayedStart" } else { "Automatic" } }
        3 { "Manual" }
        4 { "Disabled" }
        default { $null }
    }
    if ($null -eq $actual) {
        return $null
    }
    return [string]::Equals($actual, $StartupType, [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-KaanCrysisHandWrittenKey {
    <#
    .SYNOPSIS
        Keys that Invoke-KaanCrysisTweak handles in a hand-written switch branch. READ-ONLY.
    .DESCRIPTION
        Read once from the handler's own switch, so the list cannot drift from the code, and
        kept in $sync. An empty set when the handler is not loaded.
    #>
    if ($null -ne $sync -and $null -ne $sync.KaanCrysisHandWrittenKeys) {
        return , $sync.KaanCrysisHandWrittenKeys
    }

    $keys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $command = Get-Command -Name Invoke-KaanCrysisTweak -CommandType Function -ErrorAction SilentlyContinue
    if ($null -ne $command -and $null -ne $command.ScriptBlock) {
        $switches = $command.ScriptBlock.Ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.SwitchStatementAst] -and
            $node.Condition.Extent.Text -match '\$TweakKey\b'
        }, $true)
        foreach ($switchAst in $switches) {
            foreach ($clause in $switchAst.Clauses) {
                if ($clause.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    [void]$keys.Add($clause.Item1.Value)
                }
            }
        }
        if ($null -ne $sync) {
            $sync.KaanCrysisHandWrittenKeys = $keys
        }
    }
    return , $keys
}

function Get-KaanCrysisEntryState {
    <#
    .SYNOPSIS
        Applied state of a declarative (registry / service) Crysis entry. READ-ONLY.
    .DESCRIPTION
        Only entries whose whole effect is described by their registry and service fields can be
        judged from them; an entry with a hand-written handler is not, and returns $null rather
        than a guess. Returns "Applied", "Partial", "NotApplied" or $null (unknown).
    #>
    param(
        $Info,
        [string]$Key
    )

    if ($null -eq $Info) {
        return $null
    }
    if (-not [string]::IsNullOrEmpty($Key) -and (Get-KaanCrysisHandWrittenKey).Contains($Key)) {
        return $null
    }
    $taskProperty = $Info.PSObject.Properties['ScheduledTask']
    if ($null -ne $taskProperty -and @($taskProperty.Value | Where-Object { $null -ne $_ }).Count -gt 0) {
        return $null
    }

    $checks = 0
    $hits = 0
    $registryProperty = $Info.PSObject.Properties['registry']
    if ($null -ne $registryProperty) {
        foreach ($item in @($registryProperty.Value)) {
            if ($null -eq $item) { continue }
            $result = Test-KaanRegistryEntryState -Path $item.Path -Name $item.Name -Expected $item.Value
            if ($null -eq $result) { return $null }
            $checks++
            if ($result) { $hits++ }
        }
    }
    $serviceProperty = $Info.PSObject.Properties['service']
    if ($null -ne $serviceProperty) {
        foreach ($service in @($serviceProperty.Value)) {
            if ($null -eq $service) { continue }
            $result = Test-KaanServiceStartState -Name $service.Name -StartupType $service.StartupType
            if ($null -eq $result) { return $null }
            $checks++
            if ($result) { $hits++ }
        }
    }

    if ($checks -eq 0) { return $null }
    if ($hits -eq $checks) { return "Applied" }
    if ($hits -gt 0) { return "Partial" }
    return "NotApplied"
}

function Test-KaanVpnGuardTaskPresent {
    <#
    .SYNOPSIS
        Whether the VPN Guard scheduled task is registered. READ-ONLY.
    .DESCRIPTION
        Asks the Task Scheduler through its COM interface, which only reads and needs no module
        import on the interface thread. $true / $false, or $null when the scheduler cannot be
        asked (the switch then shows off, and the action itself re-reads the task).
    #>
    param()

    $taskName = "KaanUtil_VpnGuard"
    if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.goodbyedpi -and
        $null -ne $sync.configs.goodbyedpi.VpnGuard -and -not [string]::IsNullOrWhiteSpace([string]$sync.configs.goodbyedpi.VpnGuard.taskName)) {
        $taskName = [string]$sync.configs.goodbyedpi.VpnGuard.taskName
    }

    $scheduler = $null
    try {
        $scheduler = New-Object -ComObject "Schedule.Service"
        $scheduler.Connect()
        $rootFolder = $scheduler.GetFolder("\")
        try {
            $null = $rootFolder.GetTask($taskName)
            return $true
        } catch {
            $exception = $_.Exception
            while ($null -ne $exception) {
                if ($exception -is [System.Runtime.InteropServices.COMException]) {
                    # 0x80070002 / 0x80070003: no such task
                    if ($exception.HResult -eq -2147024894 -or $exception.HResult -eq -2147024893) {
                        return $false
                    }
                    break
                }
                $exception = $exception.InnerException
            }
            return $null
        }
    } catch {
        return $null
    } finally {
        if ($null -ne $scheduler) {
            [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($scheduler)
        }
    }
}

function Get-KaanCrysisSwitchState {
    <#
    .SYNOPSIS
        The real state behind a CrysisConfig switch (ToggleButton). READ-ONLY.
    .OUTPUTS
        $true / $false, or $null when this switch has no state that can be read.
    #>
    param([string]$Name)

    switch ($Name) {
        "WPFKaanVpnGuardToggle" { return (Test-KaanVpnGuardTaskPresent) }
        default { return $null }
    }
}

function Get-KaanCrysisClassName {
    <#
    .SYNOPSIS
        Display name of an entry's class (its Chip field).
    #>
    param([string]$Chip)

    switch (([string]$Chip).Trim().ToLowerInvariant()) {
        "hardening" { return "Sertleştirme" }
        "latency" { return "Gecikme" }
        "network" { return "Ağ" }
        "debloat" { return "Temizlik" }
        "diag" { return "Teşhis" }
        "backup" { return "Yedek" }
        "privacy" { return "Gizlilik" }
        default { return "Ayar" }
    }
}

function Get-KaanCrysisEntryLabels {
    <#
    .SYNOPSIS
        The labels one Crysis entry carries, from its Risk, Tags and ExclusiveGroup fields.
    .DESCRIPTION
        Shown in the entry's tooltip and searched with it. An irreversible entry is not also
        called reversible, whatever its tags say.
    .OUTPUTS
        The label texts, in display order.
    #>
    param($Info)

    $risk = ([string]$Info.Risk).Trim().ToLowerInvariant()
    $groupProperty = $Info.PSObject.Properties['ExclusiveGroup']
    $hasGroup = $null -ne $groupProperty -and -not [string]::IsNullOrWhiteSpace([string]$groupProperty.Value)

    # Built once per session; it is the same for every entry
    if ($null -eq $script:KaanCrysisTagMap) {
        $tagMap = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $tagMap["Reboot"] = "Yeniden başlatma"
        $tagMap["Internet"] = "İnternet gerekli"
        $tagMap["Online"] = "İnternet gerekli"
        $tagMap["Laptop Risk"] = "Dizüstü riski"
        $tagMap["Reversible"] = "Geri alınabilir"
        $tagMap["Read-Only"] = "Salt okunur"
        $tagMap["Irreversible"] = "Geri alınamaz"
        $script:KaanCrysisTagMap = $tagMap
    }
    $tagMap = $script:KaanCrysisTagMap

    $labels = [System.Collections.Generic.List[string]]::new()
    switch ($risk) {
        "safe" { $labels.Add("Güvenli") }
        "caution" { $labels.Add("Dikkat") }
        "irreversible" { $labels.Add("Geri alınamaz") }
    }

    foreach ($tag in @($Info.Tags)) {
        $tagText = [string]$tag
        if ([string]::IsNullOrWhiteSpace($tagText) -or -not $tagMap.ContainsKey($tagText)) {
            continue
        }
        if ($risk -eq "irreversible" -and [string]::Equals($tagText, "Reversible", [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }
        $label = $tagMap[$tagText]
        if (-not $labels.Contains($label)) {
            $labels.Add($label)
        }
    }

    if ($hasGroup) {
        $labels.Add("Tek seçim")
    }
    return $labels.ToArray()
}

function Get-KaanCrysisEntryToolTip {
    <#
    .SYNOPSIS
        Full title, description, class, labels and source of an entry, plus its preset key.
    .DESCRIPTION
        The plain control only carries the description; the Crysis entries have more to say
        before they are applied, and a button or switch has to say that it runs at once.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        $Info,

        [string]$Title,

        # A button or a switch: clicking it runs the action, nothing waits for 'Seçilenleri Uygula'
        [switch]$RunsAtOnce
    )

    $lines = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($Title)) {
        [void]$lines.Add($Title)
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Info.Description)) {
        if ($lines.Count -gt 0) {
            [void]$lines.Add("")
        }
        [void]$lines.Add([string]$Info.Description)
    }
    [void]$lines.Add("")
    [void]$lines.Add("Sınıf: $(Get-KaanCrysisClassName -Chip ([string]$Info.Chip))")
    $labels = @(Get-KaanCrysisEntryLabels -Info $Info)
    if ($labels.Count -gt 0) {
        [void]$lines.Add("Etiketler: $($labels -join ', ')")
    }
    $group = [string]$Info.ExclusiveGroup
    if (-not [string]::IsNullOrWhiteSpace($group)) {
        [void]$lines.Add("Tek seçim grubu: $group (bu gruptan aynı anda yalnız biri uygulanabilir)")
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$Info.Source)) {
        [void]$lines.Add("Kaynak: $([string]$Info.Source)")
    }
    $link = if ($Info.link) { [string]$Info.link } else { [string]$Info.Link }
    if (-not [string]::IsNullOrWhiteSpace($link)) {
        [void]$lines.Add("Belge: $link")
    }
    if ($RunsAtOnce) {
        [void]$lines.Add("")
        [void]$lines.Add("Tıklanınca hemen çalışır.")
    }
    return (Get-WinUtilEntryToolTip -Description ($lines -join "`n") -Key $Name)
}

function Set-KaanCrysisStatusText {
    <#
    .SYNOPSIS
        Shows an entry's live 'Uygulandı' text for the state Get-KaanCrysisEntryState read.
    #>
    param(
        [hashtable]$Record,
        $State
    )

    $statusText = $Record.StatusText
    if ($null -eq $statusText) {
        return
    }
    $Record.State = $State
    switch ([string]$State) {
        "Applied" {
            $statusText.Text = "✓ Uygulandı"
            $statusText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "SuccessGlowColor")
            $statusText.Visibility = [System.Windows.Visibility]::Visible
        }
        "Partial" {
            $statusText.Text = "Kısmen uygulandı"
            $statusText.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "WarningGlowColor")
            $statusText.Visibility = [System.Windows.Visibility]::Visible
        }
        default {
            $statusText.Visibility = [System.Windows.Visibility]::Collapsed
        }
    }
}

function Invoke-KaanUiYield {
    <#
    .SYNOPSIS
        Lets the interface process input once, from inside a long build on the interface thread.
    #>
    param()

    if (-not (Test-WinUtilUIAlive)) {
        return
    }
    $frame = [System.Windows.Threading.DispatcherFrame]::new()
    $null = $sync.Form.Dispatcher.BeginInvoke(
        [System.Windows.Threading.DispatcherPriority]::Background,
        [System.Windows.Threading.DispatcherOperationCallback]{
            param($dispatcherFrame)
            $dispatcherFrame.Continue = $false
            return $null
        },
        $frame)
    [System.Windows.Threading.Dispatcher]::PushFrame($frame)
}

function Initialize-WPFCrysisTab {
    <#
    .SYNOPSIS
        Adds what only the CrysisConfig and CrysisTweaks tabs have to their rendered panel.
    .DESCRIPTION
        Invoke-WPFUIElements has already drawn the panel as plain columns of checkboxes, buttons
        and switches. This reads that tree once and keeps the tab's view in
        $sync.KaanCrysisViews: a record per entry (its control, its category and the text the
        search looks in) and a section per category label. Then it

          - gives each control the entry's full tooltip (class, labels, exclusive group, source);
          - shows '✓ Uygulandı' beside a registry or service entry that already holds its values
            (read-only, see Get-KaanCrysisEntryState) and starts the VPN Guard switch from the
            real scheduled task instead of a default;
          - keeps the counter in the action bar in step with the tab's selection list;
          - connects the tab's own search box, filtered after a short pause in typing.

        Everything here runs on the interface thread, and nothing changes the system. The
        checkboxes keep the handlers the renderer gave them; the counter is one more handler.
    .PARAMETER Layout
        The tab's row of Get-KaanCrysisTabLayout.
    .PARAMETER ConfigVariable
        The config the panel was drawn from.
    .PARAMETER TargetGrid
        The panel Invoke-WPFUIElements filled.
    #>
    param(
        [Parameter(Mandatory)]
        [hashtable]$Layout,

        [Parameter(Mandatory)]
        [PSCustomObject]$ConfigVariable,

        [Parameter(Mandatory)]
        $TargetGrid,

        # Answer the interface between entries, as the renderer does: the tab is being built while
        # the window is already on screen, and its live state reads add up to a noticeable pause
        [switch]$Yield
    )

    if ($null -eq $sync.KaanCrysisViews) {
        $sync.KaanCrysisViews = @{}
    }
    # A tab drawn again replaces its view; the old view's pending search must not fire
    $previousView = $sync.KaanCrysisViews[$Layout.Tab]
    if ($null -ne $previousView -and $null -ne $previousView.Timer) {
        $previousView.Timer.Stop()
    }
    $view = @{
        Tab = $Layout.Tab
        Layout = $Layout
        Records = [System.Collections.Generic.List[hashtable]]::new()
        Sections = [System.Collections.Generic.List[hashtable]]::new()
        Columns = [System.Collections.Generic.List[hashtable]]::new()
        CardCount = 0
        ActionCount = 0
        AppliedCount = 0
        Timer = $null
    }
    $sync.KaanCrysisViews[$Layout.Tab] = $view
    if (-not [string]::IsNullOrEmpty($Layout.LegacyTab)) {
        $sync.KaanCrysisViews[$Layout.LegacyTab] = $view
    }

    # ---- one pass over the drawn panel: column border, category label, entry rows -------------
    $yieldClock = [System.Diagnostics.Stopwatch]::StartNew()
    # Copies, not the live collections: the yields below let input run, and a handler that adds
    # or removes a child would end a live enumeration with 'Collection was modified'
    foreach ($column in @($TargetGrid.Children)) {
        if ($column -isnot [System.Windows.Controls.Border] -or $column.Child -isnot [System.Windows.Controls.DockPanel]) {
            continue
        }
        $itemsPanel = $null
        foreach ($dockChild in $column.Child.Children) {
            $itemsPanel = $dockChild
            break
        }
        if ($itemsPanel -is [System.Windows.Controls.ScrollViewer]) {
            $itemsPanel = $itemsPanel.Content
        }
        if ($itemsPanel -isnot [System.Windows.Controls.StackPanel]) {
            continue
        }

        $columnRecord = @{ Border = $column; Visible = 0 }
        $view.Columns.Add($columnRecord)
        $section = $null

        foreach ($item in @($itemsPanel.Children)) {
            if ($Yield -and $yieldClock.ElapsedMilliseconds -ge 25) {
                $yieldClock.Restart()
                Invoke-KaanUiYield
            }
            if ($item -is [System.Windows.Controls.Label]) {
                $section = @{ Label = $item; Column = $columnRecord; Name = [string]$item.Content; Visible = 0 }
                $view.Sections.Add($section)
                continue
            }
            if ($null -eq $section) {
                continue
            }

            # A checkbox sits in a row of its own; buttons and switches are the item itself
            $control = $null
            $kind = $null
            if ($item -is [System.Windows.Controls.StackPanel]) {
                foreach ($rowChild in $item.Children) {
                    if ($rowChild -is [System.Windows.Controls.CheckBox]) {
                        $control = $rowChild
                        break
                    }
                }
                $kind = "Checkbox"
            } elseif ($item -is [System.Windows.Controls.Primitives.ToggleButton]) {
                $control = $item
                $kind = "Switch"
            } elseif ($item -is [System.Windows.Controls.Button]) {
                $control = $item
                $kind = "Button"
            }
            if ($null -eq $control -or [string]::IsNullOrEmpty($control.Name)) {
                continue
            }
            $entryProperty = $ConfigVariable.PSObject.Properties[$control.Name]
            if ($null -eq $entryProperty) {
                continue
            }

            $info = $entryProperty.Value
            $contentValues = @($info.Content)
            $title = [string]$contentValues[0]
            $contentOff = if ($contentValues.Count -ge 2) { [string]$contentValues[1] } else { $title }

            $control.ToolTip = Get-KaanCrysisEntryToolTip -Name $control.Name -Info $info -Title $title -RunsAtOnce:($kind -ne "Checkbox")

            $rawRisk = if (-not [string]::IsNullOrWhiteSpace([string]$info.RiskLevel)) { [string]$info.RiskLevel } else { [string]$info.Risk }
            $normRisk = switch ($rawRisk.Trim().ToLowerInvariant()) {
                "safe"         { "Safe" }
                "moderate"     { "Moderate" }
                "caution"      { "Moderate" }
                "risky"        { "Risky" }
                "advanced"     { "Risky" }
                "irreversible" { "Risky" }
                default        { "" }
            }
            $record = @{
                Name = $control.Name
                Info = $info
                Kind = $kind
                RiskLevel = $normRisk
                Section = $section
                Element = $item
                StatusText = $null
                State = $null
                IsSwitch = ($kind -eq "Switch")
                Text = ConvertTo-KaanSearchFold -Text ((@(
                    $title, $contentOff, [string]$info.Description, $section.Name, $control.Name, [string]$info.ExclusiveGroup,
                    (@($info.Tags) -join " "), (Get-KaanCrysisClassName -Chip ([string]$info.Chip)), (@(Get-KaanCrysisEntryLabels -Info $info) -join " ")
                ) | Where-Object { $_ }) -join " ")
            }

            switch ($kind) {
                "Checkbox" {
                    $view.CardCount++
                    $control.Tag = $Layout.Tab
                    $control.Add_Checked({
                        param($source, $routedArgs)
                        $null = $routedArgs
                        $tabKey = [string]$source.Tag
                        $viewObj = if ($null -ne $sync.KaanCrysisViews) { $sync.KaanCrysisViews[$tabKey] } else { $null }
                        if ($null -ne $viewObj) {
                            $thisRec = $viewObj.Records | Where-Object { $_.Name -eq $source.Name } | Select-Object -First 1
                            $grp = if ($null -ne $thisRec -and $null -ne $thisRec.Info.PSObject.Properties['ExclusiveGroup']) { [string]$thisRec.Info.ExclusiveGroup } else { "" }
                            if (-not [string]::IsNullOrWhiteSpace($grp)) {
                                foreach ($other in $viewObj.Records) {
                                    if ($other.Name -ne $source.Name -and
                                        $null -ne $other.Info.PSObject.Properties['ExclusiveGroup'] -and
                                        [string]$other.Info.ExclusiveGroup -eq $grp -and
                                        $sync.ContainsKey($other.Name) -and $null -ne $sync[$other.Name] -and
                                        $sync[$other.Name].IsChecked -eq $true) {
                                        $sync[$other.Name].IsChecked = $false
                                    }
                                }
                            }
                        }
                        Update-KaanCrysisSelectionCount -TabName $tabKey
                    })
                    $control.Add_Unchecked({
                        param($source, $routedArgs)
                        $null = $routedArgs
                        Update-KaanCrysisSelectionCount -TabName ([string]$source.Tag)
                    })

                    # Only an entry that is described by registry or service fields can be judged
                    $isDeclarative = $null -ne $info.PSObject.Properties['registry'] -or $null -ne $info.PSObject.Properties['service']
                    if ($isDeclarative) {
                        $statusText = [System.Windows.Controls.TextBlock]::new()
                        # The window's implicit TextBlock style paints the label background
                        $statusText.Background = [System.Windows.Media.Brushes]::Transparent
                        $statusText.Margin = [System.Windows.Thickness]::new(8, 0, 0, 0)
                        $statusText.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
                        $statusText.SetResourceReference([System.Windows.Controls.TextBlock]::FontSizeProperty, "BadgeFontSize")
                        $statusText.Visibility = [System.Windows.Visibility]::Collapsed
                        $item.Children.Add($statusText) | Out-Null
                        $record.StatusText = $statusText

                        $state = Get-KaanCrysisEntryState -Info $info -Key $control.Name
                        Set-KaanCrysisStatusText -Record $record -State $state
                        if ($state -eq "Applied") {
                            $view.AppliedCount++
                        }
                    }
                }
                "Switch" {
                    $view.ActionCount++
                    # The switch shows the machine, not a default. Setting it only moves the
                    # caption: the renderer wired the click, not the check.
                    $control.IsChecked = ((Get-KaanCrysisSwitchState -Name $control.Name) -eq $true)
                }
                default {
                    $view.ActionCount++
                    # These entries carry no ButtonWidth, so the theme's fixed button width would
                    # cut their captions off: as wide as the caption, but no narrower than 400, so
                    # the list buttons share one width (the longest caption is about 375px)
                    $control.Width = [double]::NaN
                    $control.MinWidth = 400
                }
            }
            $view.Records.Add($record)
        }
    }

    # ---- search box --------------------------------------------------------------------------
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(160)
    $timer.Tag = $Layout.Tab
    $timer.Add_Tick({
        param($source, $tickArgs)
        $null = $tickArgs
        $source.Stop()
        Invoke-KaanCrysisSearch -TabName ([string]$source.Tag)
    })
    $view.Timer = $timer

    # Global SearchBar is already debounced & routed by Start-WinUtilUserInterface.ps1 via $sync.currentTab.
    # Only attach local TextChanged wiring when a standalone search box is passed (e.g. unit tests).
    $searchBox = $sync[$Layout.Search]
    if ($null -ne $searchBox -and $Layout.Search -ne "SearchBar" -and [string]$searchBox.Tag -ne $Layout.Tab) {
        $searchBox.Tag = $Layout.Tab
        $searchBox.Add_TextChanged({
            param($source, $changeArgs)
            $null = $changeArgs
            $searchView = $sync.KaanCrysisViews[[string]$source.Tag]
            if ($null -ne $searchView -and $null -ne $searchView.Timer) {
                $searchView.Timer.Stop()
                $searchView.Timer.Start()
            }
        })
        $searchBox.Add_PreviewKeyDown({
            param($source, $keyArgs)
            if ($keyArgs.Key -eq [System.Windows.Input.Key]::Escape -and -not [string]::IsNullOrEmpty($source.Text)) {
                $source.Text = ""
                $keyArgs.Handled = $true
            }
        })
    }

    Update-KaanCrysisSummary -TabName $Layout.Tab
    Update-KaanCrysisSelectionCount -TabName $Layout.Tab
    # A search typed while this was building (it yields) applies to the finished list
    Invoke-KaanCrysisSearch -TabName $Layout.Tab
}

function Update-KaanCrysisSummary {
    <#
    .SYNOPSIS
        Writes the entry counts under an advanced tab's title.
    #>
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }
    $summary = if ($sync[$view.Layout.Summary]) { $sync[$view.Layout.Summary] } elseif ($view.Layout.LegacySummary) { $sync[$view.Layout.LegacySummary] } else { $null }
    if ($null -eq $summary) { return }

    # The XAML text is the tab's description; the counts are added after it
    if ($null -eq $summary.Tag) {
        $summary.Tag = [string]$summary.Text
    }
    $parts = [System.Collections.Generic.List[string]]::new()
    if ($view.CardCount -gt 0) { [void]$parts.Add("$($view.CardCount) ayar") }
    if ($view.ActionCount -gt 0) { [void]$parts.Add("$($view.ActionCount) tek tık işlem") }
    [void]$parts.Add("$($view.Sections.Count) bölüm")
    if ($view.AppliedCount -gt 0) { [void]$parts.Add("$($view.AppliedCount) ayar zaten uygulanmış") }
    $summary.Text = "$([string]$summary.Tag)  ·  $($parts -join '  ·  ')"
}

function Update-KaanCrysisSelectionCount {
    <#
    .SYNOPSIS
        Shows how many entries of an advanced tab are selected, in its action bar.
    #>
    param([string]$TabName)

    $layout = Get-KaanCrysisTabLayout -TabName $TabName
    if ($null -eq $layout) { return }
    $label = if ($sync[$layout.Count]) { $sync[$layout.Count] } elseif ($layout.LegacyCount) { $sync[$layout.LegacyCount] } else { $null }
    if ($null -eq $label) { return }

    $list = $sync[$layout.ListName]
    $selectedCount = if ($null -ne $list) { @($list).Count } else { 0 }
    $label.Text = "$selectedCount öğe seçili"
}

function Invoke-KaanCrysisSearch {
    <#
    .SYNOPSIS
        Filters an advanced tab by the global search box (and active Risk/HideApplied filters).
    .DESCRIPTION
        Every word typed has to appear in the entry's title, description, category, key, tags or
        labels (Turkish letters and case folded, see ConvertTo-KaanSearchFold). A category with
        no match is hidden with its label, and so is a column with none.
    #>
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }

    $searchBox = if ($null -ne $sync[$view.Layout.Search]) { $sync[$view.Layout.Search] } elseif ($view.Layout.LegacySearch) { $sync[$view.Layout.LegacySearch] } else { $null }
    $query = if ($null -ne $searchBox) { (ConvertTo-KaanSearchFold -Text ([string]$searchBox.Text)).Trim() } else { "" }
    $terms = @($query -split '\s+' | Where-Object { -not [string]::IsNullOrEmpty($_) })

    $effectiveRisk = ""
    $riskControlName = if ($view.Tab -in @("KaanConfig", "CrysisConfig")) { "WPFKaanConfigRiskFilter" } else { "WPFKaanTweaksRiskFilter" }
    $riskCtrl = if ($null -ne $sync[$riskControlName]) { $sync[$riskControlName] } else { $sync["WPFRiskFilter"] }
    if ($null -ne $riskCtrl) {
        $rawRisk = if ($null -ne $riskCtrl.SelectedItem -and $null -ne $riskCtrl.SelectedItem.PSObject.Properties['Content']) {
            [string]$riskCtrl.SelectedItem.Content
        } elseif ($null -ne $riskCtrl.PSObject.Properties['Text']) {
            [string]$riskCtrl.Text
        } else { "" }
        $effectiveRisk = switch ($rawRisk.Trim().ToLowerInvariant()) {
            "güvenli"      { "Safe" }
            "guvenli"      { "Safe" }
            "safe"         { "Safe" }
            "orta"         { "Moderate" }
            "moderate"     { "Moderate" }
            "caution"      { "Moderate" }
            "riskli"       { "Risky" }
            "risky"        { "Risky" }
            "advanced"     { "Risky" }
            "irreversible" { "Risky" }
            default        { "" }
        }
    }

    $hideApplied = $false
    $hideControlName = if ($view.Tab -in @("KaanConfig", "CrysisConfig")) { "WPFKaanConfigHideApplied" } else { "WPFKaanTweaksHideApplied" }
    $hideCtrl = if ($null -ne $sync[$hideControlName]) { $sync[$hideControlName] } else { $sync["WPFHideAppliedToggle"] }
    if ($null -ne $hideCtrl -and $null -ne $hideCtrl.PSObject.Properties['IsChecked']) {
        $hideApplied = ($hideCtrl.IsChecked -eq $true)
    }

    $visible = [System.Windows.Visibility]::Visible
    $collapsed = [System.Windows.Visibility]::Collapsed

    foreach ($section in $view.Sections) {
        $section.Visible = 0
    }
    foreach ($column in $view.Columns) {
        $column.Visible = 0
    }
    foreach ($record in $view.Records) {
        $isMatch = $true
        foreach ($term in $terms) {
            if ($record.Text.IndexOf($term, [System.StringComparison]::Ordinal) -lt 0) {
                $isMatch = $false
                break
            }
        }
        if ($isMatch -and -not [string]::IsNullOrEmpty($effectiveRisk)) {
            $isMatch = ([string]$record.RiskLevel -eq $effectiveRisk)
        }
        if ($isMatch -and $hideApplied -and [string]$record.State -eq "Applied") {
            $isMatch = $false
        }
        $target = if ($isMatch) { $visible } else { $collapsed }
        if ($record.Element.Visibility -ne $target) {
            $record.Element.Visibility = $target
        }
        if ($isMatch) {
            $record.Section.Visible += 1
        }
    }

    $anyVisible = $false
    foreach ($section in $view.Sections) {
        $sectionTarget = if ($section.Visible -gt 0) { $visible } else { $collapsed }
        if ($section.Label.Visibility -ne $sectionTarget) {
            $section.Label.Visibility = $sectionTarget
        }
        if ($section.Visible -gt 0) {
            $anyVisible = $true
            $section.Column.Visible += $section.Visible
        }
    }
    foreach ($column in $view.Columns) {
        $columnTarget = if ($column.Visible -gt 0) { $visible } else { $collapsed }
        if ($column.Border.Visibility -ne $columnTarget) {
            $column.Border.Visibility = $columnTarget
        }
    }

    $emptyLabel = if ($sync[$view.Layout.Empty]) { $sync[$view.Layout.Empty] } elseif ($view.Layout.LegacyEmpty) { $sync[$view.Layout.LegacyEmpty] } else { $null }
    if ($null -ne $emptyLabel) {
        $emptyLabel.Visibility = if ($anyVisible) { $collapsed } else { $visible }
    }
}

function Update-KaanCrysisStatusBadges {
    <#
    .SYNOPSIS
        Re-reads the live state shown on a Crysis tab (READ-ONLY): the 'Uygulandı' texts and
        the switches. Invoke-WPFTab calls it each time an already built tab is opened again.
    .DESCRIPTION
        A switch is left alone while a job runs; the job may be the one changing it, and it
        puts the switch back itself if the change does not happen.
    #>
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }

    $appliedCount = 0
    foreach ($record in $view.Records) {
        if ($null -ne $record.StatusText) {
            $state = Get-KaanCrysisEntryState -Info $record.Info -Key $record.Name
            Set-KaanCrysisStatusText -Record $record -State $state
            if ($state -eq "Applied") {
                $appliedCount++
            }
        }
        if ($record.IsSwitch -and -not $sync.ActiveJob) {
            $switchState = Get-KaanCrysisSwitchState -Name $record.Name
            if ($null -ne $switchState -and ($record.Element.IsChecked -eq $true) -ne $switchState) {
                $record.Element.IsChecked = $switchState
            }
        }
    }
    $view.AppliedCount = $appliedCount
    Update-KaanCrysisSummary -TabName $TabName
}
