function Show-KaanCustomDialog {
    <#
    .SYNOPSIS
    Displays a custom dialog box with an image, heading, message, and an OK button.

    .DESCRIPTION
    This function creates a custom dialog box with the specified message and additional elements such as an image, heading, and an OK button. The dialog box is designed with a green border, rounded corners, and a black background.

    .PARAMETER Title
    The Title to use for the dialog window's Title Bar, this will not be visible by the user, as window styling is set to None.

    .PARAMETER Message
    The message to be displayed in the dialog box.

    .PARAMETER Width
    The width of the custom dialog window.

    .PARAMETER Height
    The height of the custom dialog window.

    .PARAMETER FontSize
    The Font Size of message shown inside custom dialog window.

    .PARAMETER HeaderFontSize
    The Font Size for the Header of custom dialog window.

    .PARAMETER LogoSize
    The Size of the Logo used inside the custom dialog window.

    .PARAMETER ForegroundColor
    The Foreground Color of dialog window title & message.

    .PARAMETER BackgroundColor
    The Background Color of dialog window.

    .PARAMETER BorderColor
    The Color for dialog window border.

    .PARAMETER ButtonBackgroundColor
    The Background Color for Buttons in dialog window.

    .PARAMETER ButtonForegroundColor
    The Foreground Color for Buttons in dialog window.

    .PARAMETER ShadowColor
    The Color used when creating the Drop-down Shadow effect for dialog window.

    .PARAMETER LogoColor
    The Color of the KaanUtil name next to the logo inside dialog window.

    .PARAMETER LinkForegroundColor
    The Foreground Color for Links inside dialog window.

    .PARAMETER LinkHoverForegroundColor
    The Foreground Color for Links when the mouse pointer hovers over them inside dialog window.

    .PARAMETER EnableScroll
    A flag indicating whether to enable scrolling if the content exceeds the window size.

    .EXAMPLE
    Show-CustomDialog -Title "My Custom Dialog" -Message "This is a custom dialog with a message and an image above." -Width 300 -Height 200

    Makes a new Custom Dialog with the title 'My Custom Dialog' and a message 'This is a custom dialog with a message and an image above.', with dimensions of 300 by 200 pixels.
    Other styling options are grabbed from '$sync.Form.Resources' global variable.

    .EXAMPLE
    $foregroundColor = New-Object System.Windows.Media.SolidColorBrush("#0088e5")
    $backgroundColor = New-Object System.Windows.Media.SolidColorBrush("#1e1e1e")
    $linkForegroundColor = New-Object System.Windows.Media.SolidColorBrush("#0088e5")
    $linkHoverForegroundColor = New-Object System.Windows.Media.SolidColorBrush("#005289")
    Show-CustomDialog -Title "My Custom Dialog" -Message "This is a custom dialog with a message and an image above." -Width 300 -Height 200 -ForegroundColor $foregroundColor -BackgroundColor $backgroundColor -LinkForegroundColor $linkForegroundColor -LinkHoverForegroundColor $linkHoverForegroundColor

    Makes a new Custom Dialog with the title 'My Custom Dialog' and a message 'This is a custom dialog with a message and an image above.', with dimensions of 300 by 200 pixels, with a link foreground (and general foreground) colors of '#0088e5', background color of '#1e1e1e', and Link Color on Hover of '005289', all of which are in Hexadecimal (the '#' Symbol is required by SolidColorBrush Constructor).
    Other styling options are grabbed from '$sync.Form.Resources' global variable.

    #>
    param(
        [string]$Title,
        [string]$Message,
        [int]$Width,
        [int]$Height,

        [System.Windows.Media.FontFamily]$FontFamily,
        [int]$FontSize,
        [int]$HeaderFontSize,
        [int]$LogoSize,

        [System.Windows.Media.Color]$ShadowColor = "#AAAAAAAA",
        [System.Windows.Media.SolidColorBrush]$LogoColor,
        [System.Windows.Media.SolidColorBrush]$BorderColor,
        [System.Windows.Media.SolidColorBrush]$ForegroundColor,
        [System.Windows.Media.SolidColorBrush]$BackgroundColor,
        [System.Windows.Media.SolidColorBrush]$ButtonForegroundColor,
        [System.Windows.Media.SolidColorBrush]$ButtonBackgroundColor,
        [System.Windows.Media.SolidColorBrush]$LinkForegroundColor,
        [System.Windows.Media.SolidColorBrush]$LinkHoverForegroundColor,

        [bool]$EnableScroll = $false
    )

    # Parameters left out come from the live theme ($sync.Form.Resources); with no form yet
    # (or a headless run) they fall back to the Dark values of config\themes.json. They used to
    # default straight to $sync.Form.Resources, which gave 0 and $null while there was no form.
    if (Get-Command -Name 'Test-WinUtilUIAlive' -ErrorAction SilentlyContinue) {
        if (-not (Test-WinUtilUIAlive)) { return $null }
    } elseif ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA) {
        return $null
    }

    $form = if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) { $sync['Form'] } else { $null }
    $resources = if ($null -ne $form -and $null -ne $form.PSObject.Properties['Resources']) { $form.Resources } else { $null }
    $parameterDefaults = @(
        @{ Name = 'Width';                    Key = 'CustomDialogWidth';            Fallback = 450 }
        @{ Name = 'Height';                   Key = 'CustomDialogHeight';           Fallback = 280 }
        @{ Name = 'FontFamily';               Key = 'FontFamily';                   Fallback = 'Segoe UI' }
        @{ Name = 'FontSize';                 Key = 'CustomDialogFontSize';         Fallback = 12 }
        @{ Name = 'HeaderFontSize';           Key = 'CustomDialogFontSizeHeader';   Fallback = 14 }
        @{ Name = 'LogoSize';                 Key = 'CustomDialogLogoSize';         Fallback = 25 }
        @{ Name = 'LogoColor';                Key = 'LabelboxForegroundColor';      Fallback = '#EDF2F7' }
        @{ Name = 'BorderColor';              Key = 'CardBorderColor';              Fallback = '#2B3444' }
        @{ Name = 'ForegroundColor';          Key = 'MainForegroundColor';          Fallback = '#EDF2F7' }
        @{ Name = 'BackgroundColor';          Key = 'MainBackgroundColor';          Fallback = '#161B24' }
        @{ Name = 'ButtonForegroundColor';    Key = 'ButtonForegroundColor';        Fallback = '#EDF2F7' }
        @{ Name = 'ButtonBackgroundColor';    Key = 'ButtonBackgroundColor';        Fallback = '#232B38' }
        @{ Name = 'LinkForegroundColor';      Key = 'LinkForegroundColor';          Fallback = '#3BC9DB' }
        @{ Name = 'LinkHoverForegroundColor'; Key = 'LinkHoverForegroundColor';     Fallback = '#FFFFFF' }
    )
    foreach ($parameterDefault in $parameterDefaults) {
        if ($PSBoundParameters.ContainsKey($parameterDefault.Name)) { continue }
        $themeValue = if ($null -ne $resources) { $resources[$parameterDefault.Key] } else { $null }
        $value = if ($null -ne $themeValue) { $themeValue } else { $parameterDefault.Fallback }
        # PowerShell does not convert a "#RRGGBB" string to a SolidColorBrush parameter by itself
        if ($value -is [string] -and $value.StartsWith('#', [StringComparison]::Ordinal)) {
            $value = New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]$value)
        }
        Set-Variable -Name $parameterDefault.Name -Value $value
    }

    # Create a custom dialog window
    $dialog = New-Object Windows.Window
    $dialog.Title = $Title
    # Grows to fit the message instead of cutting it off at the configured height; a long,
    # scrollable message stops at most of the screen and scrolls
    $dialog.MinHeight = $Height
    $dialog.MaxHeight = [Math]::Max([double]$Height, [System.Windows.SystemParameters]::WorkArea.Height * 0.8)
    $dialog.SizeToContent = [Windows.SizeToContent]::Height
    $dialog.Width = $Width
    $dialog.Margin = New-Object Windows.Thickness(10)  # Add margin to the entire dialog box
    $dialog.WindowStyle = [Windows.WindowStyle]::None  # Remove title bar and window controls
    $dialog.AllowsTransparency = $true
    $dialog.ResizeMode = [Windows.ResizeMode]::NoResize  # Disable resizing
    if ($null -ne $sync -and $sync['Form'] -is [System.Windows.Window] -and $sync['Form'].IsVisible) {
        $dialog.Owner = $sync['Form']
        $dialog.WindowStartupLocation = [Windows.WindowStartupLocation]::CenterOwner
    } else {
        $dialog.WindowStartupLocation = [Windows.WindowStartupLocation]::CenterScreen
    }
    $dialog.Foreground = $ForegroundColor
    $dialog.Background = [Windows.Media.Brushes]::Transparent
    $dialog.FontFamily = $FontFamily
    $dialog.FontSize = $FontSize

    $displayFontFamily = if ($null -ne $resources -and $resources['DisplayFontFamily'] -is [System.Windows.Media.FontFamily]) {
        $resources['DisplayFontFamily']
    } elseif ($null -ne $resources -and $resources['DisplayFontFamily'] -is [string] -and -not [string]::IsNullOrWhiteSpace($resources['DisplayFontFamily'])) {
        New-Object System.Windows.Media.FontFamily ($resources['DisplayFontFamily'])
    } else {
        $FontFamily
    }
    $cardCornerRadius = if ($null -ne $resources -and $resources['CardCornerRadius'] -is [Windows.CornerRadius]) {
        $resources['CardCornerRadius']
    } elseif ($null -ne $resources -and $null -ne $resources['CardCornerRadius']) {
        New-Object Windows.CornerRadius ([double]$resources['CardCornerRadius'])
    } else {
        New-Object Windows.CornerRadius(10)
    }
    $buttonCornerRadius = if ($null -ne $resources -and $resources['ButtonCornerRadius'] -is [Windows.CornerRadius]) {
        $resources['ButtonCornerRadius']
    } elseif ($null -ne $resources -and $null -ne $resources['ButtonCornerRadius']) {
        New-Object Windows.CornerRadius ([double]$resources['ButtonCornerRadius'])
    } else {
        New-Object Windows.CornerRadius(6)
    }
    $buttonHoverBg = if ($null -ne $resources -and $resources['ButtonBackgroundMouseoverColor'] -is [System.Windows.Media.SolidColorBrush]) {
        $resources['ButtonBackgroundMouseoverColor']
    } else {
        New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]'#2B3545')
    }
    $buttonHoverBorder = if ($null -ne $resources -and $resources['CardHoverBorderColor'] -is [System.Windows.Media.SolidColorBrush]) {
        $resources['CardHoverBorderColor']
    } else {
        New-Object System.Windows.Media.SolidColorBrush ([System.Windows.Media.Color]'#22B8CF')
    }

    # Create a Border for the rounded card container
    $border = New-Object Windows.Controls.Border
    $border.Background = $BackgroundColor
    $border.BorderBrush = $BorderColor
    $border.BorderThickness = New-Object Windows.Thickness(1)  # Adjust border thickness as needed
    $border.CornerRadius = $cardCornerRadius  # Adjust the radius for rounded corners

    # Create a drop shadow effect
    $dropShadow = New-Object Windows.Media.Effects.DropShadowEffect
    $dropShadow.Color = $shadowColor
    $dropShadow.Direction = 270
    $dropShadow.ShadowDepth = 5
    $dropShadow.BlurRadius = 10

    # Apply drop shadow effect to the border
    $border.Effect = $dropShadow

    $dialog.Content = $border

    # Create a grid for layout inside the Border
    $grid = New-Object Windows.Controls.Grid
    $border.Child = $grid

    # Uncomment the following line to show gridlines
    #$grid.ShowGridLines = $true

    # Add the following line to set the background color of the grid
    $grid.Background = [Windows.Media.Brushes]::Transparent
    # Add the following line to make the Grid stretch
    $grid.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
    $grid.VerticalAlignment = [Windows.VerticalAlignment]::Stretch

    # Add the following line to make the Border stretch
    $border.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
    $border.VerticalAlignment = [Windows.VerticalAlignment]::Stretch

    # Set up Row Definitions
    $row0 = New-Object Windows.Controls.RowDefinition
    $row0.Height = [Windows.GridLength]::Auto

    $row1 = New-Object Windows.Controls.RowDefinition
    $row1.Height = [Windows.GridLength]::new(1, [Windows.GridUnitType]::Star)

    $row2 = New-Object Windows.Controls.RowDefinition
    $row2.Height = [Windows.GridLength]::Auto

    # Add Row Definitions to Grid
    $grid.RowDefinitions.Add($row0)
    $grid.RowDefinitions.Add($row1)
    $grid.RowDefinitions.Add($row2)

    # Add StackPanel for horizontal layout with margins
    $stackPanel = New-Object Windows.Controls.StackPanel
    $stackPanel.Margin = New-Object Windows.Thickness(10)  # Add margins around the stack panel
    $stackPanel.Orientation = [Windows.Controls.Orientation]::Horizontal
    $stackPanel.HorizontalAlignment = [Windows.HorizontalAlignment]::Left  # Align to the left
    $stackPanel.VerticalAlignment = [Windows.VerticalAlignment]::Top  # Align to the top

    $grid.Children.Add($stackPanel)
    [Windows.Controls.Grid]::SetRow($stackPanel, 0)  # Set the row to the second row (0-based index)

    # Add SVG path to the stack panel
    $stackPanel.Children.Add((Invoke-WinUtilAssets -Type "logo" -Size $LogoSize))

    # Add the dialog title beside the logo
    $winutilTextBlock = New-Object Windows.Controls.TextBlock
    $winutilTextBlock.Text = if (-not [string]::IsNullOrWhiteSpace($Title)) { $Title } else { "KaanUtil" }
    $winutilTextBlock.FontSize = $HeaderFontSize
    $winutilTextBlock.FontFamily = $displayFontFamily
    $winutilTextBlock.FontWeight = [Windows.FontWeights]::SemiBold
    $winutilTextBlock.TextTrimming = [Windows.TextTrimming]::CharacterEllipsis
    $winutilTextBlock.Foreground = $LogoColor
    $winutilTextBlock.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $winutilTextBlock.Margin = New-Object Windows.Thickness(10, 0, 10, 0)
    $stackPanel.Children.Add($winutilTextBlock)

    # Allow dragging the borderless dialog from non-interactive regions
    $border.Add_MouseLeftButtonDown({
        param($dragSender, $dragArgs)
        $null = $dragSender
        $src = $dragArgs.OriginalSource -as [System.Windows.DependencyObject]
        while ($null -ne $src) {
            if ($src -is [System.Windows.Controls.Primitives.ButtonBase] -or
                $src -is [System.Windows.Controls.Primitives.ScrollBar] -or
                $src -is [System.Windows.Documents.Hyperlink]) {
                return
            }
            $src = [System.Windows.Media.VisualTreeHelper]::GetParent($src)
        }
        if ([System.Windows.Input.Mouse]::LeftButton -eq [System.Windows.Input.MouseButtonState]::Pressed) {
            try { $dialog.DragMove() } catch { $null = $_ }
        }
    })
    # Add TextBlock for information with text wrapping and margins
    $messageTextBlock = New-Object Windows.Controls.TextBlock
    $messageTextBlock.FontSize = $FontSize
    $messageTextBlock.TextWrapping = [Windows.TextWrapping]::Wrap  # Enable text wrapping
    $messageTextBlock.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
    $messageTextBlock.VerticalAlignment = [Windows.VerticalAlignment]::Top
    $messageTextBlock.Margin = New-Object Windows.Thickness(10)  # Add margins around the text block

    # The message may carry two pieces of markup: <a href="...">text</a> becomes a link and
    # <b>text</b> bold text. Anything else is shown as written. (Only links were parsed before,
    # so the About and developer dialogs showed their <b> tags literally.)
    $regex = [regex]::new('<a href="([^"]+)">([^<]+)</a>|<b>(.*?)</b>', [System.Text.RegularExpressions.RegexOptions]::Singleline)
    $lastPos = 0
    $linkHoverBrush = $LinkHoverForegroundColor
    if ($null -eq $Message) {
        $Message = ""
    }

    foreach ($match in $regex.Matches($Message)) {
        # Add the text before the markup, if any
        $textBefore = $Message.Substring($lastPos, $match.Index - $lastPos)
        if ($textBefore.Length -gt 0) {
            $messageTextBlock.Inlines.Add((New-Object Windows.Documents.Run($textBefore)))
        }

        if ($match.Groups[3].Success) {
            $bold = New-Object Windows.Documents.Bold
            $bold.Inlines.Add((New-Object Windows.Documents.Run($match.Groups[3].Value)))
            $messageTextBlock.Inlines.Add($bold)
        } else {
            # Validate URI before constructing System.Uri so malformed markup never crashes the UI
            $parsedUri = $null
            $uriOk = [System.Uri]::TryCreate($match.Groups[1].Value, [System.UriKind]::Absolute, [ref]$parsedUri) -and
                     ($null -ne $parsedUri) -and ($parsedUri.Scheme -in @('http', 'https'))
            if ($uriOk) {
                $hyperlink = New-Object Windows.Documents.Hyperlink
                $hyperlink.NavigateUri = $parsedUri
                $hyperlink.Inlines.Add($match.Groups[2].Value)
                $hyperlink.TextDecorations = [Windows.TextDecorations]::None  # Remove underline
                $hyperlink.Foreground = $LinkForegroundColor

                $hyperlink.Add_Click({
                    param($eventSender, $routedEvent)
                    $null = $routedEvent
                    $uri = $eventSender.NavigateUri
                    if ($null -ne $uri -and $uri.Scheme -in @('http', 'https')) {
                        try { Start-Process $uri.AbsoluteUri } catch { $null = $_ }
                    }
                })
                $hyperlink.Add_MouseEnter({
                    param($eventSender, $routedEvent)
                    $null = $routedEvent
                    $eventSender.Foreground = $linkHoverBrush
                    $eventSender.FontSize = ($FontSize + ($FontSize / 4))
                    $eventSender.FontWeight = "SemiBold"
                })
                $hyperlink.Add_MouseLeave({
                    param($eventSender, $routedEvent)
                    $null = $routedEvent
                    $eventSender.Foreground = $LinkForegroundColor
                    $eventSender.FontSize = $FontSize
                    $eventSender.FontWeight = "Normal"
                })

                $messageTextBlock.Inlines.Add($hyperlink)
            } else {
                $messageTextBlock.Inlines.Add((New-Object Windows.Documents.Run($match.Groups[2].Value)))
            }
        }

        # Update the last position
        $lastPos = $match.Index + $match.Length
    }

    # Add any remaining text after the last piece of markup (all of it when there was none)
    if ($lastPos -lt $Message.Length) {
        $textAfter = $Message.Substring($lastPos)
        $messageTextBlock.Inlines.Add((New-Object Windows.Documents.Run($textAfter)))
    }

    # Create a ScrollViewer if EnableScroll is true
    if ($EnableScroll) {
        $scrollViewer = New-Object System.Windows.Controls.ScrollViewer
        $scrollViewer.VerticalScrollBarVisibility = 'Auto'
        $scrollViewer.HorizontalScrollBarVisibility = 'Disabled'
        $scrollViewer.Content = $messageTextBlock
        $grid.Children.Add($scrollViewer)
        [Windows.Controls.Grid]::SetRow($scrollViewer, 1)  # Set the row to the second row (0-based index)
    } else {
        $grid.Children.Add($messageTextBlock)
        [Windows.Controls.Grid]::SetRow($messageTextBlock, 1)  # Set the row to the second row (0-based index)
    }

    function New-KaanDialogButton {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param(
            [Parameter(Mandatory = $true)][string]$Content,
            [double]$MinWidth = 96,
            [Windows.Thickness]$Margin = (New-Object Windows.Thickness(0, 6, 0, 12))
        )
        $btn = New-Object Windows.Controls.Button
        $btn.Content = $Content
        $btn.FontSize = $FontSize
        $btn.FontFamily = $FontFamily
        $btn.FontWeight = [Windows.FontWeights]::SemiBold
        $btn.MinWidth = $MinWidth
        $btn.Width = [double]::NaN
        $btn.Height = 32
        $btn.Padding = New-Object Windows.Thickness(14, 4, 14, 4)
        $btn.Cursor = [System.Windows.Input.Cursors]::Hand
        $btn.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
        $btn.VerticalAlignment = [Windows.VerticalAlignment]::Bottom
        $btn.Margin = $Margin
        $btn.Background = $buttonBackgroundColor
        $btn.Foreground = $buttonForegroundColor
        $btn.BorderBrush = $BorderColor
        $btn.BorderThickness = New-Object Windows.Thickness(1)
        if ($null -ne $resources -and $null -ne $resources[[Windows.Controls.Button]]) {
            $btn.Style = $resources[[Windows.Controls.Button]]
        } else {
            $tplBorder = New-Object Windows.FrameworkElementFactory ([Windows.Controls.Border])
            $tplBorder.SetValue([Windows.Controls.Border]::CornerRadiusProperty, $buttonCornerRadius)
            $tplBorder.SetValue([Windows.Controls.Border]::BackgroundProperty, (New-Object Windows.TemplateBindingExtension([Windows.Controls.Control]::BackgroundProperty)))
            $tplBorder.SetValue([Windows.Controls.Border]::BorderBrushProperty, (New-Object Windows.TemplateBindingExtension([Windows.Controls.Control]::BorderBrushProperty)))
            $tplBorder.SetValue([Windows.Controls.Border]::BorderThicknessProperty, (New-Object Windows.TemplateBindingExtension([Windows.Controls.Control]::BorderThicknessProperty)))
            $tplBorder.SetValue([Windows.Controls.Border]::PaddingProperty, (New-Object Windows.TemplateBindingExtension([Windows.Controls.Control]::PaddingProperty)))
            $tplContent = New-Object Windows.FrameworkElementFactory ([Windows.Controls.ContentPresenter])
            $tplContent.SetValue([Windows.FrameworkElement]::HorizontalAlignmentProperty, [Windows.HorizontalAlignment]::Center)
            $tplContent.SetValue([Windows.FrameworkElement]::VerticalAlignmentProperty, [Windows.VerticalAlignment]::Center)
            $tplBorder.AppendChild($tplContent)
            $tpl = New-Object Windows.Controls.ControlTemplate ([Windows.Controls.Button])
            $tpl.VisualTree = $tplBorder
            $btn.Template = $tpl
            $btn.Tag = @{
                NormalBg     = $buttonBackgroundColor
                NormalBorder = $BorderColor
                HoverBg      = $buttonHoverBg
                HoverBorder  = $buttonHoverBorder
            }
            $btn.Add_MouseEnter({
                param($eventSender, $e)
                $null = $e
                if ($eventSender.Tag -is [hashtable]) {
                    $eventSender.Background = $eventSender.Tag.HoverBg
                    $eventSender.BorderBrush = $eventSender.Tag.HoverBorder
                }
            })
            $btn.Add_MouseLeave({
                param($eventSender, $e)
                $null = $e
                if ($eventSender.Tag -is [hashtable]) {
                    $eventSender.Background = $eventSender.Tag.NormalBg
                    $eventSender.BorderBrush = $eventSender.Tag.NormalBorder
                }
            })
        }
        return $btn
    }

    $plainMessageText = ([regex]::Replace($Message, '<a\s+href="[^"]+">([^<]*)</a>|</?b>', '$1')).Trim()
    $copyButton = $null

    # Add OK button
    $okButton = New-KaanDialogButton -Content "Tamam" -MinWidth 96 -Margin (New-Object Windows.Thickness(0, 6, 0, 12))
    $okButton.Add_Click({
        $dialog.Close()
    })
    if ($EnableScroll) {
        $footerPanel = New-Object Windows.Controls.StackPanel
        $footerPanel.Orientation = [Windows.Controls.Orientation]::Horizontal
        $footerPanel.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
        $footerPanel.VerticalAlignment = [Windows.VerticalAlignment]::Bottom

        $copyButton = New-KaanDialogButton -Content "Panoya Kopyala" -MinWidth 128 -Margin (New-Object Windows.Thickness(0, 6, 10, 12))
        if ($copyButton.Tag -is [hashtable]) {
            $copyButton.Tag['PlainText'] = $plainMessageText
        } else {
            $copyButton.Tag = @{ PlainText = $plainMessageText }
        }
        $copyButton.Add_Click({
            param($btnSender, $btnArgs)
            $null = $btnArgs
            try {
                $clipText = if ($btnSender.Tag -is [hashtable]) { [string]$btnSender.Tag['PlainText'] } else { [string]$btnSender.Tag }
                Set-Clipboard -Value $clipText -ErrorAction Stop
                $btnSender.Content = ([string][char]0x2713) + " Kopyalandı"
            } catch {
                $btnSender.Content = "Kopyalanamadı"
            }
        })

        $footerPanel.Children.Add($copyButton) | Out-Null
        $footerPanel.Children.Add($okButton) | Out-Null
        $grid.Children.Add($footerPanel)
        [Windows.Controls.Grid]::SetRow($footerPanel, 2)
    } else {
        $grid.Children.Add($okButton)
        [Windows.Controls.Grid]::SetRow($okButton, 2)  # Set the row to the third row (0-based index)
    }

    # Handle Escape (no modifiers) to close and Ctrl+C to copy plain message text
    $dialog.Add_KeyDown({
        param($keySender, $keyArgs)
        $null = $keySender
        $mods = [Windows.Input.Keyboard]::Modifiers
        if ($mods -eq [Windows.Input.ModifierKeys]::None -and $keyArgs.Key -eq [Windows.Input.Key]::Escape) {
            $keyArgs.Handled = $true
            $dialog.Close()
        } elseif ($mods -eq [Windows.Input.ModifierKeys]::Control -and $keyArgs.Key -eq [Windows.Input.Key]::C) {
            try {
                Set-Clipboard -Value $plainMessageText -ErrorAction Stop
                if ($null -ne $copyButton) {
                    $copyButton.Content = ([string][char]0x2713) + " Kopyalandı"
                }
            } catch {
                if ($null -ne $copyButton) {
                    $copyButton.Content = "Kopyalanamadı"
                }
            }
            $keyArgs.Handled = $true
        }
    })

    # Set the OK button as the default button (activated on Enter)
    $okButton.IsDefault = $true

    # Show the custom dialog
    $dialog.ShowDialog()
}

function Show-CustomDialog {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Title,
        [Parameter(Mandatory = $true)]
        [string]$Message,
        [int]$Width = 450,
        [int]$Height = 280,
        $BorderBrush,
        $Background,
        $Foreground,
        [string]$FontFamily,
        $FontSize,
        $FontWeight,
        [string]$Image,
        [switch]$ShowCancelButton,
        [string]$CancelButtonText = "Cancel",
        [string]$OKButtonText = "OK",
        [switch]$EnableScroll
    )
    $mappedParams = @{
        Title   = $Title
        Message = $Message
    }
    if ($PSBoundParameters.ContainsKey('Width') -and $Width -gt 0) { $mappedParams['Width'] = $Width }
    if ($PSBoundParameters.ContainsKey('Height') -and $Height -gt 0) { $mappedParams['Height'] = $Height }
    if ($PSBoundParameters.ContainsKey('BorderBrush') -and $null -ne $BorderBrush) { $mappedParams['BorderColor'] = $BorderBrush }
    if ($PSBoundParameters.ContainsKey('Background') -and $null -ne $Background) { $mappedParams['BackgroundColor'] = $Background }
    if ($PSBoundParameters.ContainsKey('Foreground') -and $null -ne $Foreground) { $mappedParams['ForegroundColor'] = $Foreground }
    if ($PSBoundParameters.ContainsKey('FontFamily') -and -not [string]::IsNullOrWhiteSpace($FontFamily)) { $mappedParams['FontFamily'] = $FontFamily }
    if ($PSBoundParameters.ContainsKey('FontSize') -and $null -ne $FontSize) { $mappedParams['FontSize'] = [int]$FontSize }
    if ($EnableScroll) { $mappedParams['EnableScroll'] = $true }
    $null = $FontWeight, $Image, $ShowCancelButton, $CancelButtonText, $OKButtonText
    Show-KaanCustomDialog @mappedParams
}
