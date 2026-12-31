function New-WinUtilFossBadge {
    <#
        .SYNOPSIS
            Creates a subtle inline Fluent OSS pill badge (replaces harsh corner triangle ribbon).
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [double]$Size = 18,
        [switch]$Round
    )

    if ($null -eq $script:FossPillBgBrush) {
        $bg = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromArgb(38, 16, 185, 129))
        if ($bg.CanFreeze) { $bg.Freeze() }
        $script:FossPillBgBrush = $bg

        $fg = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromRgb(52, 211, 153))
        if ($fg.CanFreeze) { $fg.Freeze() }
        $script:FossPillFgBrush = $fg
    }

    $dot = [Windows.Shapes.Ellipse]::new()
    $dot.Width = 6
    $dot.Height = 6
    $dot.Fill = $script:FossPillFgBrush
    $dot.VerticalAlignment = [Windows.VerticalAlignment]::Center

    $pill = [Windows.Controls.Border]::new()
    $pill.Background = $script:FossPillBgBrush
    $pill.CornerRadius = [Windows.CornerRadius]::new(4)
    $pill.Padding = [Windows.Thickness]::new(4, 1, 4, 1)
    $pill.VerticalAlignment = [Windows.VerticalAlignment]::Center
    $pill.ToolTip = "Özgür ve Açık Kaynak Yazılım (OSS)"

    if ($Round) {
        $pill.Width = $Size
        $pill.Height = $Size
        $pill.CornerRadius = [Windows.CornerRadius]::new($Size / 2)
        $pill.Child = $dot
    } else {
        $sp = [Windows.Controls.StackPanel]::new()
        $sp.Orientation = [Windows.Controls.Orientation]::Horizontal
        [void]$sp.Children.Add($dot)
        $lbl = [Windows.Controls.TextBlock]::new()
        $lbl.Text = "OSS"
        $lbl.FontSize = 9
        $lbl.FontWeight = [Windows.FontWeights]::SemiBold
        $lbl.Foreground = $script:FossPillFgBrush
        $lbl.Margin = [Windows.Thickness]::new(3, 0, 0, 0)
        $lbl.VerticalAlignment = [Windows.VerticalAlignment]::Center
        [void]$sp.Children.Add($lbl)
        $pill.Child = $sp
    }

    return $pill
}
