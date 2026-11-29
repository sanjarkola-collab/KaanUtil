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
        @{ Name = 'LogoColor';                Key = 'LabelboxForegroundColor';      Fallback = '#F2F2F2' }
        @{ Name = 'BorderColor';              Key = 'BorderColor';                  Fallback = '#333333' }
        @{ Name = 'ForegroundColor';          Key = 'MainForegroundColor';          Fallback = '#F2F2F2' }
        @{ Name = 'BackgroundColor';          Key = 'MainBackgroundColor';          Fallback = '#101010' }
        @{ Name = 'ButtonForegroundColor';    Key = 'ButtonInstallForegroundColor'; Fallback = '#F2F2F2' }
        @{ Name = 'ButtonBackgroundColor';    Key = 'ButtonInstallBackgroundColor'; Fallback = '#1A1A1A' }
        @{ Name = 'LinkForegroundColor';      Key = 'LinkForegroundColor';          Fallback = '#4CC9E6' }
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
    $dialog.ResizeMode = [Windows.ResizeMode]::NoResize  # Disable resizing
    $dialog.WindowStartupLocation = [Windows.WindowStartupLocation]::CenterScreen  # Center the window
    $dialog.Foreground = $ForegroundColor
    $dialog.Background = $BackgroundColor
    $dialog.FontFamily = $FontFamily
    $dialog.FontSize = $FontSize

    # Create a Border for the green edge with rounded corners
    $border = New-Object Windows.Controls.Border
    $border.BorderBrush = $BorderColor
    $border.BorderThickness = New-Object Windows.Thickness(1)  # Adjust border thickness as needed
    $border.CornerRadius = New-Object Windows.CornerRadius(10)  # Adjust the radius for rounded corners

    # Create a drop shadow effect
    $dropShadow = New-Object Windows.Media.Effects.DropShadowEffect
    $dropShadow.Color = $shadowColor
    $dropShadow.Direction = 270
    $dropShadow.ShadowDepth = 5
    $dropShadow.BlurRadius = 10

    # Apply drop shadow effect to the border
    $dialog.Effect = $dropShadow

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

    # Add the "KaanUtil" name beside the logo
    $winutilTextBlock = New-Object Windows.Controls.TextBlock
    $winutilTextBlock.Text = "KaanUtil"
    $winutilTextBlock.FontSize = $HeaderFontSize
    $winutilTextBlock.Foreground = $LogoColor
    $winutilTextBlock.Margin = New-Object Windows.Thickness(10, 10, 10, 5)  # Add margins around the text block
    $stackPanel.Children.Add($winutilTextBlock)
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
            # Create and add the hyperlink
            $hyperlink = New-Object Windows.Documents.Hyperlink
            $hyperlink.NavigateUri = New-Object System.Uri($match.Groups[1].Value)
            $hyperlink.Inlines.Add($match.Groups[2].Value)
            $hyperlink.TextDecorations = [Windows.TextDecorations]::None  # Remove underline
            $hyperlink.Foreground = $LinkForegroundColor

            $hyperlink.Add_Click({
                param($eventSender, $routedEvent)
                $null = $routedEvent
                Start-Process $eventSender.NavigateUri.AbsoluteUri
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

    # Add OK button
    $okButton = New-Object Windows.Controls.Button
    $okButton.Content = "Tamam"
    $okButton.FontSize = $FontSize
    $okButton.Width = 80
    $okButton.Height = 30
    $okButton.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $okButton.VerticalAlignment = [Windows.VerticalAlignment]::Bottom
    $okButton.Margin = New-Object Windows.Thickness(0, 0, 0, 10)
    $okButton.Background = $buttonBackgroundColor
    $okButton.Foreground = $buttonForegroundColor
    $okButton.BorderBrush = $BorderColor
    $okButton.Add_Click({
        $dialog.Close()
    })
    $grid.Children.Add($okButton)
    [Windows.Controls.Grid]::SetRow($okButton, 2)  # Set the row to the third row (0-based index)

    # Handle Escape key press to close the dialog
    $dialog.Add_KeyDown({
        if ($_.Key -eq 'Escape') {
            $dialog.Close()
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
    Show-KaanCustomDialog @PSBoundParameters
}
