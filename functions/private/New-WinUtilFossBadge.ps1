function New-WinUtilFossBadge {
    <#
        .SYNOPSIS
            Creates the FOSS marker: the open source keyhole on a green backdrop
        .DESCRIPTION
            Returns a fresh element on every call, because a WPF element can only have one parent.
            The artwork is authored in a 22x22 box and scaled by the Viewbox, so callers only pick a size.
        .PARAMETER Size
            Edge length of the badge in pixels
        .PARAMETER Round
            Use a full circle instead of the corner triangle, for the legend rather than an app entry
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [double]$Size = 24,
        [switch]$Round
    )

    if ($null -eq $script:FossGreenBrush) {
        $green = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromRgb(19, 143, 83))
        if ($green.CanFreeze) { $green.Freeze() }
        $script:FossGreenBrush = $green

        $white = [Windows.Media.SolidColorBrush]::new([Windows.Media.Color]::FromRgb(247, 247, 247))
        if ($white.CanFreeze) { $white.Freeze() }
        $script:FossWhiteBrush = $white

        $cornerGeo = [Windows.Media.Geometry]::Parse("M 0,0 L 17,0 A 5,5 0 0 1 22,5 L 22,22 Z")
        if ($cornerGeo.CanFreeze) { $cornerGeo.Freeze() }
        $script:FossCornerGeo = $cornerGeo

        $cornerHole = [Windows.Media.Geometry]::Parse("M 13.61,9.225 A 3.4,3.4 0 1 1 17.51,9.225")
        if ($cornerHole.CanFreeze) { $cornerHole.Freeze() }
        $script:FossCornerKeyholeGeo = $cornerHole

        $roundGeo = [Windows.Media.EllipseGeometry]::new([Windows.Point]::new(11, 11), 11, 11)
        if ($roundGeo.CanFreeze) { $roundGeo.Freeze() }
        $script:FossRoundGeo = $roundGeo

        $roundHole = [Windows.Media.Geometry]::Parse("M 7.673,15.751 A 5.8,5.8 0 1 1 14.327,15.751")
        if ($roundHole.CanFreeze) { $roundHole.Freeze() }
        $script:FossRoundKeyholeGeo = $roundHole
    }

    $artwork = [Windows.Controls.Grid]::new()
    $artwork.Width = 22
    $artwork.Height = 22

    $backdrop = [Windows.Shapes.Path]::new()
    $backdrop.Fill = $script:FossGreenBrush
    $keyhole = [Windows.Shapes.Path]::new()
    $keyhole.Stroke = $script:FossWhiteBrush

    if ($Round) {
        $backdrop.Data = $script:FossRoundGeo
        # Keyhole centred in the circle, which has room for a larger ring than the triangle does
        $keyhole.Data = $script:FossRoundKeyholeGeo
        $keyhole.StrokeThickness = 3.4
    } else {
        # Triangle filling the top right corner, its outer corner rounded to match AppEntryBorderStyle
        $backdrop.Data = $script:FossCornerGeo
        # Keyhole centred on the triangle's incentre (15.56, 6.44) so it keeps the same
        # 1.8 clearance from all three edges
        $keyhole.Data = $script:FossCornerKeyholeGeo
        $keyhole.StrokeThickness = 2.4
    }

    $keyhole.StrokeStartLineCap = [Windows.Media.PenLineCap]::Round
    $keyhole.StrokeEndLineCap = [Windows.Media.PenLineCap]::Round
    [void]$artwork.Children.Add($backdrop)
    [void]$artwork.Children.Add($keyhole)

    $badge = [Windows.Controls.Viewbox]::new()
    $badge.Width = $Size
    $badge.Height = $Size
    $badge.Child = $artwork
    $badge.ToolTip = "Özgür ve Açık Kaynak Yazılım"

    return $badge
}
