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
    .PARAMETER Cards
        Build the CrysisConfig / CrysisTweaks card layout (New-KaanCrysisTabContent) instead of
        the column layout. columncount is ignored; the card grid sizes itself to the window.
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

        [switch]$Cards
    )

    if ($Cards) {
        New-KaanCrysisTabContent -configVariable $configVariable -targetGridName $targetGridName -Yield:$Yield
        return
    }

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
            Name        = $entry
            Category    = if ($entryInfo.Category) { $entryInfo.Category } elseif ($entryInfo.category) { $entryInfo.category } else { "General" }
            Content     = $entryInfo.Content
            Panel       = if ($entryInfo.Panel) { [string]$entryInfo.Panel } elseif ($entryInfo.panel) { [string]$entryInfo.panel } else { "0" }
            Link        = if ($entryInfo.link) { $entryInfo.link } else { $entryInfo.Link }
            Description = if ($entryInfo.description) { $entryInfo.description } else { $entryInfo.Description }
            Type        = if ($entryInfo.type) { $entryInfo.type } else { $entryInfo.Type }
            ComboItems  = $entryInfo.ComboItems
            ComboDescriptions = $entryInfo.ComboDescriptions
            Registry    = $entryInfo.registry
            Checked     = $entryInfo.Checked
            ButtonWidth = $entryInfo.ButtonWidth
            GroupName   = $entryInfo.GroupName  # Added for RadioButton groupings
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
            [System.Windows.Automation.AutomationProperties]::SetName($label, $categoryCleanName)
            $label.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "HeaderFontSize")
            $label.SetResourceReference([Windows.Controls.Control]::FontFamilyProperty, "HeaderFontFamily")
            $label.UseLayoutRounding = $true
            $stackPanelContainer.Children.Add($label) | Out-Null
            $sync[$category] = $label

            # Sort entries by type (checkboxes first, then buttons, then comboboxes, notes last) and then alphabetically by Content
            $entries = $organizedData[$panelKey][$category] | Sort-Object @{Expression = {
                switch ($_.Type) {
                    'Button' { 1 }
                    'Combobox' { 2 }
                    'Note' { 3 }
                    default { 0 }
                }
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

                        $sync[$entryInfo.Name] = $checkBox
                        $sync[$entryInfo.Name].IsChecked = (Get-WinUtilToggleStatus $entryInfo.Name)

                        $sync[$entryInfo.Name].Add_Checked({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFSelectedCheckboxesUpdate -type "Add" -checkboxName $Sender.name
                            # Skip applying tweaks while an import is restoring toggle states
                            if (-not $sync.ImportInProgress) {
                                Invoke-WinUtilTweaks $Sender.name
                            }
                        })

                        $sync[$entryInfo.Name].Add_Unchecked({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFSelectedCheckboxesUpdate -type "Remove" -checkboxName $Sender.name
                            # Skip undoing tweaks while an import is restoring toggle states
                            if (-not $sync.ImportInProgress) {
                                Invoke-WinUtiltweaks $Sender.name -undo $true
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
            }
        }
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
}

function Get-KaanCrysisTabLayout {
    <#
    .SYNOPSIS
        The static controls of one Crysis tab, by the name of its generated panel or its tab.
    .DESCRIPTION
        One table, so the renderer, the search, the counter and the tests agree on the names
        xaml/inputXML.xaml gives these controls. Returns $null for anything else.
    #>
    param(
        [string]$TargetGridName,
        [string]$TabName
    )

    $layouts = @(
        @{
            Tab = "CrysisConfig"; Panel = "crysisconfigpanel"; ListName = "selectedCrysisConfigs"
            Search = "WPFCrysisConfigSearch"; Scroll = "WPFCrysisConfigScroll"; Count = "WPFCrysisConfigSelectedCount"
            Summary = "WPFCrysisConfigSummary"; Empty = "WPFCrysisConfigEmpty"
        },
        @{
            Tab = "CrysisTweaks"; Panel = "crysistweakspanel"; ListName = "selectedCrysisTweaks"
            Search = "WPFCrysisTweaksSearch"; Scroll = "WPFCrysisTweaksScroll"; Count = "WPFCrysisTweaksSelectedCount"
            Summary = "WPFCrysisTweaksSummary"; Empty = "WPFCrysisTweaksEmpty"
        }
    )

    foreach ($layout in $layouts) {
        if ([string]::Equals($layout.Panel, $TargetGridName, [System.StringComparison]::OrdinalIgnoreCase) -or
            [string]::Equals($layout.Tab, $TabName, [System.StringComparison]::OrdinalIgnoreCase)) {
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

    $pathMatch = [regex]::Match([string]$Path, '^(?i)(HKLM|HKEY_LOCAL_MACHINE|HKCU|HKEY_CURRENT_USER):?\\(.+)$')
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

function New-KaanCrysisText {
    <#
    .SYNOPSIS
        A theme-aware TextBlock for the Crysis cards.
    .DESCRIPTION
        The window's implicit TextBlock style paints every TextBlock with the label background,
        which would draw a dark box on each card; these stay transparent. Colours and sizes are
        resource references, so a theme or font-scale change reaches them.
    #>
    param(
        [string]$Text,
        [string]$ForegroundKey = "MainForegroundColor",
        [string]$FontSizeKey = "FontSize",
        [switch]$SemiBold,
        [switch]$Trim
    )

    $textBlock = [System.Windows.Controls.TextBlock]::new()
    $textBlock.Text = $Text
    $textBlock.Background = [System.Windows.Media.Brushes]::Transparent
    $textBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $ForegroundKey)
    $textBlock.SetResourceReference([System.Windows.Controls.TextBlock]::FontSizeProperty, $FontSizeKey)
    if ($SemiBold) {
        $textBlock.FontWeight = [System.Windows.FontWeights]::SemiBold
    }
    if ($Trim) {
        $textBlock.TextWrapping = [System.Windows.TextWrapping]::NoWrap
        $textBlock.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis
    }
    return $textBlock
}

function New-KaanCrysisBadge {
    <#
    .SYNOPSIS
        A small outlined badge (Risk, Reboot, ...) in one theme colour.
    #>
    param(
        [string]$Text,
        [string]$ColorKey
    )

    $badge = [System.Windows.Controls.Border]::new()
    $badge.CornerRadius = [System.Windows.CornerRadius]::new(3)
    $badge.BorderThickness = [System.Windows.Thickness]::new(1)
    $badge.Padding = [System.Windows.Thickness]::new(5, 0, 5, 1)
    $badge.Margin = [System.Windows.Thickness]::new(0, 0, 4, 2)
    $badge.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, $ColorKey)
    # Same TextBlock New-KaanCrysisText builds, inline: this runs several times per card and a
    # PowerShell function call costs more than the element itself
    $textBlock = [System.Windows.Controls.TextBlock]::new()
    $textBlock.Text = $Text
    $textBlock.Background = [System.Windows.Media.Brushes]::Transparent
    $textBlock.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, $ColorKey)
    $textBlock.SetResourceReference([System.Windows.Controls.TextBlock]::FontSizeProperty, "BadgeFontSize")
    $badge.Child = $textBlock
    return $badge
}

function Get-KaanCrysisBadgeList {
    <#
    .SYNOPSIS
        The badges one Crysis entry shows, from its Risk, Tags and ExclusiveGroup fields.
    .OUTPUTS
        A list of @{ Text; Color } in display order.
    #>
    param($Info)

    $risk = ([string]$Info.Risk).Trim().ToLowerInvariant()
    $groupProperty = $Info.PSObject.Properties['ExclusiveGroup']
    $hasGroup = $null -ne $groupProperty -and -not [string]::IsNullOrWhiteSpace([string]$groupProperty.Value)

    # Many entries share a Risk / Tags combination; the list is only read by the caller, so one
    # built list serves every entry with the same combination
    $signature = $risk + "|" + (@($Info.Tags | ForEach-Object { [string]$_ }) -join [string][char]0x1F) + "|" + [string]$hasGroup
    if ($null -eq $script:KaanCrysisBadgeCache) {
        $script:KaanCrysisBadgeCache = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
    }
    $cached = $null
    if ($script:KaanCrysisBadgeCache.TryGetValue($signature, [ref]$cached)) {
        return , $cached
    }

    $badges = [System.Collections.Generic.List[hashtable]]::new()
    switch ($risk) {
        "safe" { $badges.Add(@{ Text = "Güvenli"; Color = "SuccessGlowColor" }) }
        "caution" { $badges.Add(@{ Text = "Dikkat"; Color = "WarningGlowColor" }) }
        "irreversible" { $badges.Add(@{ Text = "Geri alınamaz"; Color = "DangerGlowColor" }) }
    }

    # Built once per session; it is the same for every entry
    if ($null -eq $script:KaanCrysisTagMap) {
        $tagMap = [System.Collections.Generic.Dictionary[string,hashtable]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $tagMap["Reboot"] = @{ Text = "Yeniden başlatma"; Color = "WarningGlowColor" }
        $tagMap["Internet"] = @{ Text = "İnternet gerekli"; Color = "TagNetworkColor" }
        $tagMap["Online"] = @{ Text = "İnternet gerekli"; Color = "TagNetworkColor" }
        $tagMap["Laptop Risk"] = @{ Text = "Dizüstü riski"; Color = "WarningGlowColor" }
        $tagMap["Reversible"] = @{ Text = "Geri alınabilir"; Color = "TagReversibleColor" }
        $tagMap["Read-Only"] = @{ Text = "Salt okunur"; Color = "TagReversibleColor" }
        $tagMap["Irreversible"] = @{ Text = "Geri alınamaz"; Color = "DangerGlowColor" }
        $script:KaanCrysisTagMap = $tagMap
    }
    $tagMap = $script:KaanCrysisTagMap

    $shown = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    foreach ($badge in $badges) { [void]$shown.Add($badge.Text) }
    foreach ($tag in @($Info.Tags)) {
        $tagText = [string]$tag
        if ([string]::IsNullOrWhiteSpace($tagText) -or -not $tagMap.ContainsKey($tagText)) {
            continue
        }
        $mapped = $tagMap[$tagText]
        # An irreversible entry is not also "reversible", whatever its tags say
        if ($risk -eq "irreversible" -and [string]::Equals($tagText, "Reversible", [System.StringComparison]::OrdinalIgnoreCase)) {
            continue
        }
        if ($shown.Add($mapped.Text)) {
            $badges.Add($mapped)
        }
    }

    if ($hasGroup) {
        # The group itself is in the tooltip; on the card it would repeat on every entry of it
        $badges.Add(@{ Text = "Tek seçim"; Color = "MutedForegroundColor" })
    }
    $script:KaanCrysisBadgeCache[$signature] = $badges
    return , $badges
}

function Get-KaanCrysisChipInfo {
    <#
    .SYNOPSIS
        Display name and colour of an entry's class (its Chip field).
    #>
    param([string]$Chip)

    switch (([string]$Chip).Trim().ToLowerInvariant()) {
        "hardening" { return @{ Text = "Sertleştirme"; Color = "TagSecurityColor" } }
        "latency" { return @{ Text = "Gecikme"; Color = "TagKernelColor" } }
        "network" { return @{ Text = "Ağ"; Color = "TagNetworkColor" } }
        "debloat" { return @{ Text = "Temizlik"; Color = "TagDebloatColor" } }
        "diag" { return @{ Text = "Teşhis"; Color = "AccentNeonColor" } }
        "backup" { return @{ Text = "Yedek"; Color = "SuccessGlowColor" } }
        default { return @{ Text = "Ayar"; Color = "TagReversibleColor" } }
    }
}

function Set-KaanCrysisStatusBadge {
    <#
    .SYNOPSIS
        Shows a card's live 'Uygulandı' badge for the state Get-KaanCrysisEntryState read.
    #>
    param(
        [hashtable]$Record,
        $State
    )

    $badge = $Record.StatusBadge
    if ($null -eq $badge) {
        return
    }
    $Record.State = $State
    switch ([string]$State) {
        "Applied" {
            $badge.Child.Text = "✓ Uygulandı"
            $badge.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, "SuccessGlowColor")
            $badge.Child.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "SuccessGlowColor")
            $badge.Visibility = [System.Windows.Visibility]::Visible
        }
        "Partial" {
            $badge.Child.Text = "Kısmen uygulandı"
            $badge.SetResourceReference([System.Windows.Controls.Border]::BorderBrushProperty, "WarningGlowColor")
            $badge.Child.SetResourceReference([System.Windows.Controls.TextBlock]::ForegroundProperty, "WarningGlowColor")
            $badge.Visibility = [System.Windows.Visibility]::Visible
        }
        default {
            $badge.Visibility = [System.Windows.Visibility]::Collapsed
        }
    }
}

function New-KaanCrysisCardBody {
    <#
    .SYNOPSIS
        The inside of one card or tile: icon and title, a one-line description, the badges.
    .OUTPUTS
        @{ Root; Title; StatusBadge; BadgeTexts }
    #>
    param(
        [hashtable]$Entry,
        [System.Windows.Media.FontFamily]$EmojiFont
    )

    $info = $Entry.Info
    $chip = Get-KaanCrysisChipInfo -Chip ([string]$info.Chip)

    $root = [System.Windows.Controls.Grid]::new()
    foreach ($index in 0..2) {
        $row = [System.Windows.Controls.RowDefinition]::new()
        $row.Height = [System.Windows.GridLength]::Auto
        $root.RowDefinitions.Add($row)
    }

    $titleRow = [System.Windows.Controls.DockPanel]::new()
    $titleRow.LastChildFill = $true

    $statusBadge = New-KaanCrysisBadge -Text "" -ColorKey "SuccessGlowColor"
    $statusBadge.Margin = [System.Windows.Thickness]::new(6, 0, 0, 0)
    $statusBadge.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $statusBadge.Visibility = [System.Windows.Visibility]::Collapsed
    [System.Windows.Controls.DockPanel]::SetDock($statusBadge, [System.Windows.Controls.Dock]::Right)
    $titleRow.Children.Add($statusBadge) | Out-Null

    # The TextBlocks below are the ones New-KaanCrysisText builds, inline: this runs once per
    # card, and the function calls cost more than the elements
    $foregroundProperty = [System.Windows.Controls.TextBlock]::ForegroundProperty
    $fontSizeProperty = [System.Windows.Controls.TextBlock]::FontSizeProperty
    $transparent = [System.Windows.Media.Brushes]::Transparent

    $iconText = ([string]$info.Icon).Replace([string][char]0xFE0F, "")
    if (-not [string]::IsNullOrWhiteSpace($iconText)) {
        $icon = [System.Windows.Controls.TextBlock]::new()
        $icon.Text = $iconText
        $icon.Background = $transparent
        $icon.SetResourceReference($foregroundProperty, $chip.Color)
        $icon.SetResourceReference($fontSizeProperty, "FontSize")
        $icon.FontFamily = $EmojiFont
        $icon.Margin = [System.Windows.Thickness]::new(0, 0, 6, 0)
        $icon.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        [System.Windows.Controls.DockPanel]::SetDock($icon, [System.Windows.Controls.Dock]::Left)
        $titleRow.Children.Add($icon) | Out-Null
    }

    $title = [System.Windows.Controls.TextBlock]::new()
    $title.Text = $Entry.Title
    $title.Background = $transparent
    $title.SetResourceReference($foregroundProperty, "MainForegroundColor")
    $title.SetResourceReference($fontSizeProperty, "FontSize")
    $title.FontWeight = [System.Windows.FontWeights]::SemiBold
    $title.TextWrapping = [System.Windows.TextWrapping]::NoWrap
    $title.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis
    $title.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $titleRow.Children.Add($title) | Out-Null
    [System.Windows.Controls.Grid]::SetRow($titleRow, 0)
    $root.Children.Add($titleRow) | Out-Null

    $descriptionText = [string]$info.Description
    if (-not [string]::IsNullOrWhiteSpace($descriptionText)) {
        $description = [System.Windows.Controls.TextBlock]::new()
        $description.Text = $descriptionText -replace '\s+', ' '
        $description.Background = $transparent
        $description.SetResourceReference($foregroundProperty, "MutedForegroundColor")
        $description.SetResourceReference($fontSizeProperty, "FontSize")
        $description.TextWrapping = [System.Windows.TextWrapping]::NoWrap
        $description.TextTrimming = [System.Windows.TextTrimming]::CharacterEllipsis
        $description.Margin = [System.Windows.Thickness]::new(0, 3, 0, 0)
        [System.Windows.Controls.Grid]::SetRow($description, 1)
        $root.Children.Add($description) | Out-Null
    }

    $badgeTexts = [System.Collections.Generic.List[string]]::new()
    $badgePanel = [System.Windows.Controls.WrapPanel]::new()
    $badgePanel.Margin = [System.Windows.Thickness]::new(0, 6, 0, 0)
    $hasBadges = $false

    if (-not [string]::IsNullOrWhiteSpace($chip.Text)) {
        $badgePanel.Children.Add((New-KaanCrysisBadge -Text $chip.Text -ColorKey $chip.Color)) | Out-Null
        [void]$badgeTexts.Add($chip.Text)
        $hasBadges = $true
    }

    $badgeList = Get-KaanCrysisBadgeList -Info $info
    if ($badgeList.Count -gt 0) {
        foreach ($badgeInfo in $badgeList) {
            $badgePanel.Children.Add((New-KaanCrysisBadge -Text $badgeInfo.Text -ColorKey $badgeInfo.Color)) | Out-Null
            [void]$badgeTexts.Add($badgeInfo.Text)
        }
        $hasBadges = $true
    }

    if ($hasBadges) {
        [System.Windows.Controls.Grid]::SetRow($badgePanel, 2)
        $root.Children.Add($badgePanel) | Out-Null
    }

    return @{
        Root = $root
        Title = $title
        StatusBadge = $statusBadge
        BadgeTexts = $badgeTexts
        ChipText = $chip.Text
    }
}

function Get-KaanCrysisEntryToolTip {
    <#
    .SYNOPSIS
        Full title, description, class and source of an entry, plus its preset key.
    #>
    param(
        [hashtable]$Entry,
        [string]$ChipText
    )

    $info = $Entry.Info
    $lines = [System.Collections.Generic.List[string]]::new()
    [void]$lines.Add($Entry.Title)
    if (-not [string]::IsNullOrWhiteSpace([string]$info.Description)) {
        [void]$lines.Add("")
        [void]$lines.Add([string]$info.Description)
    }
    [void]$lines.Add("")
    [void]$lines.Add("Sınıf: $ChipText")
    $group = [string]$info.ExclusiveGroup
    if (-not [string]::IsNullOrWhiteSpace($group)) {
        [void]$lines.Add("Tek seçim grubu: $group (bu gruptan aynı anda yalnız biri uygulanabilir)")
    }
    if (-not [string]::IsNullOrWhiteSpace([string]$info.Source)) {
        [void]$lines.Add("Kaynak: $([string]$info.Source)")
    }
    $link = if ($info.link) { [string]$info.link } else { [string]$info.Link }
    if (-not [string]::IsNullOrWhiteSpace($link)) {
        [void]$lines.Add("Belge: $link")
    }
    return (Get-WinUtilEntryToolTip -Description ($lines -join "`n") -Key $Entry.Name)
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

function New-KaanCrysisTabContent {
    <#
    .SYNOPSIS
        Builds the CrysisConfig or CrysisTweaks tab as searchable category sections of cards.
    .DESCRIPTION
        Each category becomes a collapsible section with its entry count. Checkbox entries are
        selectable cards (the card is the CheckBox, named after its config key, so the selection
        lists, presets, import and Reset-WPFCheckBoxes find it as before). Button entries are
        action tiles and ToggleButton entries switch tiles, both routed through Invoke-WPFButton.

        Keys starting with '_' are metadata and are skipped. The live 'Uygulandı' badge of a
        registry/service entry is read here, read-only; nothing in this function changes the
        system. The VPN Guard switch starts from the real scheduled task.
    #>
    param(
        [Parameter(Mandatory)]
        [PSCustomObject]$configVariable,

        [Parameter(Mandatory)]
        [string]$targetGridName,

        [switch]$Yield
    )

    $layout = Get-KaanCrysisTabLayout -TargetGridName $targetGridName
    if ($null -eq $layout) {
        throw "No Crysis card layout is defined for '$targetGridName'."
    }

    $window = $sync.Form
    $targetGrid = $window.FindName($targetGridName)
    if (-not $targetGrid) {
        throw "Failed to retrieve Target Grid by name, provided name: $targetGridName"
    }

    $cardStyle = $window.FindResource("CrysisCardCheckBoxStyle")
    $tileStyle = $window.FindResource("CrysisActionTileStyle")
    $switchStyle = $window.FindResource("CrysisSwitchTileStyle")
    $sectionStyle = $window.FindResource("CrysisSectionExpanderStyle")
    $emojiFont = [System.Windows.Media.FontFamily]::new("Segoe UI Emoji, Segoe UI Symbol, Segoe UI")

    $targetGrid.Children.Clear()
    $targetGrid.ColumnDefinitions.Clear()
    $targetGrid.RowDefinitions.Clear()
    $rootPanel = [System.Windows.Controls.StackPanel]::new()
    $rootPanel.Margin = [System.Windows.Thickness]::new(0, 0, 0, 6)
    $targetGrid.Children.Add($rootPanel) | Out-Null

    if ($null -eq $sync.KaanCrysisViews) {
        $sync.KaanCrysisViews = @{}
    }
    $view = @{
        Tab = $layout.Tab
        Layout = $layout
        Records = [System.Collections.Generic.List[hashtable]]::new()
        Sections = [System.Collections.Generic.List[hashtable]]::new()
        Grids = [System.Collections.Generic.List[object]]::new()
        Columns = 0
        Timer = $null
    }
    $sync.KaanCrysisViews[$layout.Tab] = $view

    # ---- entries, grouped by category --------------------------------------------------------
    $sectionsByName = [System.Collections.Generic.Dictionary[string,System.Collections.Generic.List[hashtable]]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($property in $configVariable.PSObject.Properties) {
        if ($property.Name.StartsWith('_', [System.StringComparison]::Ordinal)) {
            continue
        }
        $info = $property.Value
        if ($null -eq $info -or $null -eq $info.PSObject.Properties['Content']) {
            continue
        }

        $category = if ($info.Category) { [string]$info.Category } elseif ($info.category) { [string]$info.category } else { "Genel" }
        $contentValues = @($info.Content)
        $type = [string]$info.Type
        $kind = if ([string]::Equals($type, "Button", [System.StringComparison]::OrdinalIgnoreCase)) {
            "Tile"
        } elseif ([string]::Equals($type, "ToggleButton", [System.StringComparison]::OrdinalIgnoreCase)) {
            "Switch"
        } else {
            "Card"
        }
        $order = 0
        if (-not [int]::TryParse([string]$info.Order, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$order)) {
            $order = 9999
        }

        if (-not $sectionsByName.ContainsKey($category)) {
            $sectionsByName[$category] = [System.Collections.Generic.List[hashtable]]::new()
        }
        $sectionsByName[$category].Add(@{
            Name = $property.Name
            Info = $info
            Category = $category
            Title = [string]$contentValues[0]
            ContentOff = if ($contentValues.Count -ge 2) { [string]$contentValues[1] } else { [string]$contentValues[0] }
            Kind = $kind
            Order = $order
        })
    }

    # A "01__" prefix orders the sections; without one the section's first entry does
    $sectionOrder = foreach ($categoryName in $sectionsByName.Keys) {
        $prefixMatch = [regex]::Match($categoryName, '^(\d+)__')
        [pscustomobject]@{
            Name = $categoryName
            Prefix = if ($prefixMatch.Success) { [int]$prefixMatch.Groups[1].Value } else { 0 }
            FirstOrder = (@($sectionsByName[$categoryName] | ForEach-Object { $_.Order }) | Measure-Object -Minimum).Minimum
        }
    }
    $sectionOrder = @($sectionOrder | Sort-Object -Property Prefix, FirstOrder, Name)

    if ($null -eq $sync.Buttons) {
        $sync.Buttons = [System.Collections.Generic.List[PSObject]]::new()
    }

    $cardCount = 0
    $actionCount = 0
    $appliedCount = 0
    $yieldClock = [System.Diagnostics.Stopwatch]::StartNew()

    foreach ($sectionInfo in $sectionOrder) {
        $sectionEntries = $sectionsByName[$sectionInfo.Name]
        $cleanName = $sectionInfo.Name -replace '^.*__', ''

        $expander = [System.Windows.Controls.Expander]::new()
        $expander.Style = $sectionStyle
        [System.Windows.Automation.AutomationProperties]::SetName($expander, $cleanName)

        $header = [System.Windows.Controls.StackPanel]::new()
        $header.Orientation = [System.Windows.Controls.Orientation]::Horizontal
        $headerTitle = New-KaanCrysisText -Text $cleanName -FontSizeKey "HeaderFontSize" -SemiBold
        $headerTitle.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $header.Children.Add($headerTitle) | Out-Null
        $countPill = [System.Windows.Controls.Border]::new()
        $countPill.CornerRadius = [System.Windows.CornerRadius]::new(9)
        $countPill.Padding = [System.Windows.Thickness]::new(8, 0, 8, 1)
        $countPill.Margin = [System.Windows.Thickness]::new(10, 0, 0, 0)
        $countPill.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
        $countPill.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, "ChipInactiveColor")
        $countText = New-KaanCrysisText -Text ([string]$sectionEntries.Count) -ForegroundKey "MutedForegroundColor" -FontSizeKey "BadgeFontSize"
        $countPill.Child = $countText
        $header.Children.Add($countPill) | Out-Null
        $expander.Header = $header

        $sectionBody = [System.Windows.Controls.StackPanel]::new()
        $expander.Content = $sectionBody
        $rootPanel.Children.Add($expander) | Out-Null

        $section = @{
            Expander = $expander
            CountText = $countText
            Total = $sectionEntries.Count
            Visible = 0
            VisibleTiles = 0
            TileHeader = $null
        }
        $view.Sections.Add($section)

        $cards = @($sectionEntries | Where-Object { $_.Kind -eq "Card" } | Sort-Object -Property @{ Expression = { $_.Order } }, @{ Expression = { $_.Title } })
        $actions = @($sectionEntries | Where-Object { $_.Kind -ne "Card" } | Sort-Object -Property @{ Expression = { $_.Order } }, @{ Expression = { $_.Title } })

        foreach ($group in @(@{ Items = $cards; IsTile = $false }, @{ Items = $actions; IsTile = $true })) {
            if ($group.Items.Count -eq 0) {
                continue
            }
            if ($group.IsTile -and $cards.Count -gt 0) {
                $tileHeader = New-KaanCrysisText -Text "TEK TIK İŞLEMLER" -ForegroundKey "MutedForegroundColor" -FontSizeKey "BadgeFontSize" -SemiBold
                $tileHeader.Margin = [System.Windows.Thickness]::new(4, 10, 0, 2)
                $sectionBody.Children.Add($tileHeader) | Out-Null
                $section.TileHeader = $tileHeader
            }

            $grid = [System.Windows.Controls.Primitives.UniformGrid]::new()
            $grid.Columns = [math]::Max(1, $view.Columns)
            $sectionBody.Children.Add($grid) | Out-Null
            $view.Grids.Add($grid)

            foreach ($entry in $group.Items) {
                # Same deadline-based yielding as the column layout: the warmup builds these
                # tabs while the user may already be clicking elsewhere
                if ($Yield -and $yieldClock.ElapsedMilliseconds -ge 25) {
                    $yieldClock.Restart()
                    Invoke-KaanUiYield
                }

                $body = New-KaanCrysisCardBody -Entry $entry -EmojiFont $emojiFont
                $toolTip = Get-KaanCrysisEntryToolTip -Entry $entry -ChipText $body.ChipText
                $record = @{
                    Name = $entry.Name
                    Info = $entry.Info
                    Section = $section
                    IsTile = $group.IsTile
                    StatusBadge = $null
                    State = $null
                    Element = $null
                    Text = ConvertTo-KaanSearchFold -Text ((@(
                        $entry.Title, $entry.ContentOff, [string]$entry.Info.Description, $cleanName, $entry.Name, [string]$entry.Info.ExclusiveGroup,
                        (@($entry.Info.Tags) -join " "), ($body.BadgeTexts -join " ")
                    ) | Where-Object { $_ }) -join " ")
                }

                switch ($entry.Kind) {
                    "Card" {
                        $checkBox = [System.Windows.Controls.CheckBox]::new()
                        $checkBox.Name = $entry.Name
                        $checkBox.Style = $cardStyle
                        $checkBox.Content = $body.Root
                        $checkBox.ToolTip = $toolTip
                        $checkBox.Tag = $layout.Tab
                        [System.Windows.Automation.AutomationProperties]::SetName($checkBox, $entry.Title)

                        $record.StatusBadge = $body.StatusBadge
                        $state = Get-KaanCrysisEntryState -Info $entry.Info -Key $entry.Name
                        Set-KaanCrysisStatusBadge -Record $record -State $state
                        if ($state -eq "Applied") {
                            $appliedCount++
                        }

                        $checkBox.Add_Checked({
                            param($source, $routedArgs)
                            $null = $routedArgs
                            Invoke-WPFSelectedCheckboxesUpdate -type "Add" -checkboxName $source.Name
                            Update-KaanCrysisSelectionCount -TabName ([string]$source.Tag)
                        })
                        $checkBox.Add_Unchecked({
                            param($source, $routedArgs)
                            $null = $routedArgs
                            Invoke-WPFSelectedCheckboxesUpdate -type "Remove" -checkboxName $source.Name
                            Update-KaanCrysisSelectionCount -TabName ([string]$source.Tag)
                        })

                        $sync[$entry.Name] = $checkBox
                        $record.Element = $checkBox
                        $grid.Children.Add($checkBox) | Out-Null
                        $cardCount++
                    }
                    "Switch" {
                        $toggleButton = [System.Windows.Controls.Primitives.ToggleButton]::new()
                        $toggleButton.Name = $entry.Name
                        $toggleButton.Style = $switchStyle
                        $toggleButton.Content = $body.Root
                        $toggleButton.ToolTip = $toolTip
                        $toggleButton.Tag = @{ contentOn = $entry.Title; contentOff = $entry.ContentOff; Title = $body.Title }
                        [System.Windows.Automation.AutomationProperties]::SetName($toggleButton, $entry.Title)

                        # The switch shows the machine, not a default: read before the handlers
                        # are attached, so setting it here runs nothing
                        $switchState = Get-KaanCrysisSwitchState -Name $entry.Name
                        $toggleButton.IsChecked = ($switchState -eq $true)
                        $body.Title.Text = if ($switchState -eq $true) { $entry.Title } else { $entry.ContentOff }

                        $toggleButton.Add_Checked({
                            param($source, $routedArgs)
                            $null = $routedArgs
                            $source.Tag.Title.Text = $source.Tag.contentOn
                        })
                        $toggleButton.Add_Unchecked({
                            param($source, $routedArgs)
                            $null = $routedArgs
                            $source.Tag.Title.Text = $source.Tag.contentOff
                        })
                        $toggleButton.Add_Click({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFButton $Sender.name
                        })
                        if ($sync.Buttons -notcontains $toggleButton.Name) {
                            $sync.Buttons.Add($toggleButton.Name) | Out-Null
                        }

                        $sync[$entry.Name] = $toggleButton
                        $record.Element = $toggleButton
                        $record.IsSwitch = $true
                        $grid.Children.Add($toggleButton) | Out-Null
                        $actionCount++
                    }
                    default {
                        $button = [System.Windows.Controls.Button]::new()
                        $button.Name = $entry.Name
                        $button.Style = $tileStyle
                        $button.Content = $body.Root
                        $button.ToolTip = $toolTip
                        [System.Windows.Automation.AutomationProperties]::SetName($button, $entry.Title)

                        # A new control every build, so it is always wired; the name list only
                        # records that the name has a handler
                        $button.Add_Click({
                            [System.Object]$Sender = $args[0]
                            Invoke-WPFButton $Sender.name
                        })
                        if ($sync.Buttons -notcontains $button.Name) {
                            $sync.Buttons.Add($button.Name) | Out-Null
                        }

                        $sync[$entry.Name] = $button
                        $record.Element = $button
                        $grid.Children.Add($button) | Out-Null
                        $actionCount++
                    }
                }
                $view.Records.Add($record)
            }
        }
    }

    $view.CardCount = $cardCount
    $view.ActionCount = $actionCount
    $view.AppliedCount = $appliedCount

    # ---- the static controls around the sections ---------------------------------------------
    $scroll = $sync[$layout.Scroll]
    if ($null -ne $scroll -and [string]$scroll.Tag -ne $layout.Tab) {
        $scroll.Tag = $layout.Tab
        $scroll.Add_SizeChanged({
            param($source, $sizeArgs)
            if ($sizeArgs.WidthChanged) {
                Update-KaanCrysisCardColumns -TabName ([string]$source.Tag)
            }
        })
    }

    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(160)
    $timer.Tag = $layout.Tab
    $timer.Add_Tick({
        param($source, $tickArgs)
        $null = $tickArgs
        $source.Stop()
        Invoke-KaanCrysisSearch -TabName ([string]$source.Tag)
    })
    $view.Timer = $timer

    $searchBox = $sync[$layout.Search]
    if ($null -ne $searchBox -and [string]$searchBox.Tag -ne $layout.Tab) {
        $searchBox.Tag = $layout.Tab
        # Filtered after a short pause in typing, in one pass over the entries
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

    Update-KaanCrysisCardColumns -TabName $layout.Tab
    Update-KaanCrysisSummary -TabName $layout.Tab
    Update-KaanCrysisSelectionCount -TabName $layout.Tab
    # A search typed while this was building (it yields) applies to the finished list
    Invoke-KaanCrysisSearch -TabName $layout.Tab
}

function Update-KaanCrysisCardColumns {
    <#
    .SYNOPSIS
        Fits the card grids of a Crysis tab to its width: as many ~320 px columns as fit.
    #>
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }

    $scroll = $sync[$view.Layout.Scroll]
    $width = 0.0
    if ($null -ne $scroll -and $scroll.ActualWidth -gt 0) {
        $width = [double]$scroll.ActualWidth
    } elseif ($null -ne $sync.Form -and $sync.Form.ActualWidth -gt 0) {
        # Warmed up before the tab was ever shown: the window is the best estimate
        $width = [double]$sync.Form.ActualWidth - 24
    } else {
        $width = 1200.0
    }
    $scale = if ($sync.FontScaleFactor -and [double]$sync.FontScaleFactor -gt 0) { [double]$sync.FontScaleFactor } else { 1.0 }
    $columns = [math]::Max(1, [int][math]::Floor(($width - 16) / (320.0 * $scale)))

    if ($columns -eq $view.Columns) { return }
    $view.Columns = $columns
    foreach ($grid in $view.Grids) {
        $grid.Columns = $columns
    }
}

function Update-KaanCrysisSummary {
    <#
    .SYNOPSIS
        Writes the entry counts under a Crysis tab's title.
    #>
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }
    $summary = $sync[$view.Layout.Summary]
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
        Shows how many entries of a Crysis tab are selected, in its action bar.
    #>
    param([string]$TabName)

    $layout = Get-KaanCrysisTabLayout -TabName $TabName
    if ($null -eq $layout) { return }
    $label = $sync[$layout.Count]
    if ($null -eq $label) { return }

    $list = $sync[$layout.ListName]
    $selectedCount = if ($null -ne $list) { @($list).Count } else { 0 }
    $label.Text = "$selectedCount öğe seçili"
}

function Invoke-KaanCrysisSearch {
    <#
    .SYNOPSIS
        Filters a Crysis tab by its search box, in one pass over its entries.
    .DESCRIPTION
        Every word typed has to appear in the entry's title, description, category, key, tags or
        badges (Turkish letters and case folded, see ConvertTo-KaanSearchFold). A section with no
        match is hidden, the others show "matches/total" and open.
    #>
    param([string]$TabName)

    if ($null -eq $sync.KaanCrysisViews) { return }
    $view = $sync.KaanCrysisViews[$TabName]
    if ($null -eq $view) { return }

    $searchBox = $sync[$view.Layout.Search]
    $query = if ($null -ne $searchBox) { (ConvertTo-KaanSearchFold -Text ([string]$searchBox.Text)).Trim() } else { "" }
    $terms = @($query -split '\s+' | Where-Object { -not [string]::IsNullOrEmpty($_) })
    $visible = [System.Windows.Visibility]::Visible
    $collapsed = [System.Windows.Visibility]::Collapsed

    foreach ($section in $view.Sections) {
        $section.Visible = 0
        $section.VisibleTiles = 0
    }
    foreach ($record in $view.Records) {
        $isMatch = $true
        foreach ($term in $terms) {
            if ($record.Text.IndexOf($term, [System.StringComparison]::Ordinal) -lt 0) {
                $isMatch = $false
                break
            }
        }
        $target = if ($isMatch) { $visible } else { $collapsed }
        if ($null -ne $record.Element -and $record.Element.Visibility -ne $target) {
            $record.Element.Visibility = $target
        }
        if ($isMatch) {
            $record.Section.Visible += 1
            if ($record.IsTile) {
                $record.Section.VisibleTiles += 1
            }
        }
    }

    $anyVisible = $false
    foreach ($section in $view.Sections) {
        $section.CountText.Text = if ($terms.Count -gt 0) { "$($section.Visible)/$($section.Total)" } else { [string]$section.Total }
        $sectionTarget = if ($section.Visible -gt 0) { $visible } else { $collapsed }
        if ($section.Expander.Visibility -ne $sectionTarget) {
            $section.Expander.Visibility = $sectionTarget
        }
        if ($section.Visible -gt 0) {
            $anyVisible = $true
            if ($terms.Count -gt 0 -and -not $section.Expander.IsExpanded) {
                $section.Expander.IsExpanded = $true
            }
        }
        if ($null -ne $section.TileHeader) {
            $hasCards = ($section.Visible - $section.VisibleTiles) -gt 0
            $section.TileHeader.Visibility = if ($section.VisibleTiles -gt 0 -and $hasCards) { $visible } else { $collapsed }
        }
    }

    $emptyLabel = $sync[$view.Layout.Empty]
    if ($null -ne $emptyLabel) {
        $emptyLabel.Visibility = if ($anyVisible) { $collapsed } else { $visible }
    }
}

function Update-KaanCrysisStatusBadges {
    <#
    .SYNOPSIS
        Re-reads the live state shown on a Crysis tab (READ-ONLY): the 'Uygulandı' badges and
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
        if ($null -ne $record.StatusBadge) {
            $state = Get-KaanCrysisEntryState -Info $record.Info -Key $record.Name
            Set-KaanCrysisStatusBadge -Record $record -State $state
            if ($state -eq "Applied") {
                $appliedCount++
            }
        }
        if ($record.IsSwitch -and -not $sync.ActiveJob -and $null -ne $record.Element) {
            $switchState = Get-KaanCrysisSwitchState -Name $record.Name
            if ($null -ne $switchState -and ($record.Element.IsChecked -eq $true) -ne $switchState) {
                $record.Element.IsChecked = $switchState
            }
        }
    }
    $view.AppliedCount = $appliedCount
    Update-KaanCrysisSummary -TabName $TabName
}
