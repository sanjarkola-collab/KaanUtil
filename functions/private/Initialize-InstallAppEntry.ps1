function Initialize-InstallAppEntry {
    <#
        .SYNOPSIS
            Creates the app entry to be placed on the install tab for a given app
            Used to as part of the Install Tab UI generation
        .PARAMETER TargetElement
            The Element into which the Apps should be placed
        .PARAMETER appKey
            The Key of the app inside the $sync.configs.applicationsHashtable
    #>
        param(
            [Windows.Controls.WrapPanel]$TargetElement,
            $appKey
        )

        $app = $sync.configs.applicationsHashtable[$appKey]
        $handlers = Get-WinUtilAppEntryHandlers
        $productIcon = Get-KaanAppProductIconSource -Key $appKey -Name $app.content -Winget $app.winget -Link $app.link -LocalOnly
        $isFoss = ($app.foss -eq $true)
        $fossCmd = Get-Command -Name 'New-WinUtilFossBadge' -ErrorAction SilentlyContinue
        $hasMockedFoss = ($null -ne $fossCmd) -and ([string]$fossCmd.ScriptBlock.File -notmatch 'New-WinUtilFossBadge\.ps1$')
        $useFastFactory = $false

        if (-not $hasMockedFoss -and $null -ne $productIcon) {
            if (-not ('KaanUtil.FastCardFactory' -as [type])) {
                try {
                    $cs = @'
using System;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;

namespace KaanUtil {
    public static class FastCardFactory {
        private static readonly SolidColorBrush FossGreen;
        private static readonly SolidColorBrush FossWhite;
        private static readonly Geometry FossCornerGeo;
        private static readonly Geometry FossCornerKeyholeGeo;

        static FastCardFactory() {
            FossGreen = new SolidColorBrush(Color.FromRgb(19, 143, 83));
            FossGreen.Freeze();
            FossWhite = new SolidColorBrush(Color.FromRgb(247, 247, 247));
            FossWhite.Freeze();
            FossCornerGeo = Geometry.Parse("M 0,0 L 17,0 A 5,5 0 0 1 22,5 L 22,22 Z");
            FossCornerGeo.Freeze();
            FossCornerKeyholeGeo = Geometry.Parse("M 13.61,9.225 A 3.4,3.4 0 1 1 17.51,9.225");
            FossCornerKeyholeGeo.Freeze();
        }

        private static Viewbox CreateFossBadge() {
            var artwork = new Grid { Width = 22, Height = 22 };
            var backdrop = new Path { Fill = FossGreen, Data = FossCornerGeo };
            var keyhole = new Path {
                Stroke = FossWhite,
                Data = FossCornerKeyholeGeo,
                StrokeThickness = 2.4,
                StrokeStartLineCap = PenLineCap.Round,
                StrokeEndLineCap = PenLineCap.Round
            };
            artwork.Children.Add(backdrop);
            artwork.Children.Add(keyhole);
            return new Viewbox {
                Width = 24,
                Height = 24,
                Child = artwork,
                ToolTip = "Özgür ve Açık Kaynak Yazılım",
                HorizontalAlignment = HorizontalAlignment.Right,
                VerticalAlignment = VerticalAlignment.Top,
                Margin = new Thickness(0, -4, -6, 0)
            };
        }

        public static CheckBox CreateCard(
            WrapPanel target,
            string appKey,
            string content,
            string toolTip,
            ImageSource iconSource,
            bool isFoss,
            Style borderStyle,
            Style checkboxStyle,
            Style nameStyle,
            out Border borderOut)
        {
            var border = new Border {
                Style = borderStyle,
                Tag = appKey,
                ToolTip = toolTip,
                UseLayoutRounding = true,
                SnapsToDevicePixels = true
            };
            AutomationProperties.SetName(border, content);

            var checkBox = new CheckBox {
                Name = appKey.Replace('-', '_'),
                Tag = appKey,
                Style = checkboxStyle
            };
            AutomationProperties.SetName(checkBox, content);

            var contentPanel = new Grid {
                VerticalAlignment = VerticalAlignment.Center
            };
            contentPanel.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            contentPanel.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

            var iconGrid = new Grid { Margin = new Thickness(0, 0, 8, 0) };
            iconGrid.SetResourceReference(FrameworkElement.WidthProperty, "AppEntryIconSize");
            iconGrid.SetResourceReference(FrameworkElement.HeightProperty, "AppEntryIconSize");

            var logo = new Image {
                Stretch = Stretch.Uniform,
                Source = iconSource,
                SnapsToDevicePixels = true
            };
            RenderOptions.SetBitmapScalingMode(logo, BitmapScalingMode.HighQuality);
            iconGrid.Children.Add(logo);
            Grid.SetColumn(iconGrid, 0);
            contentPanel.Children.Add(iconGrid);

            var appName = new TextBlock {
                Style = nameStyle,
                Text = content,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            if (isFoss) {
                appName.Margin = new Thickness(2, 0, 14, 0);
            }
            Grid.SetColumn(appName, 1);
            contentPanel.Children.Add(appName);
            checkBox.Content = contentPanel;

            var entryLayout = new Grid();
            entryLayout.Children.Add(checkBox);
            if (isFoss) {
                entryLayout.Children.Add(CreateFossBadge());
            }

            border.Child = entryLayout;
            target.Children.Add(border);
            borderOut = border;
            return checkBox;
        }
    }
}
'@
                    Add-Type -TypeDefinition $cs -ReferencedAssemblies @('PresentationFramework', 'PresentationCore', 'WindowsBase', 'System.Xaml') -ErrorAction Stop
                } catch {
                    $null = $_
                }
            }
            $useFastFactory = [bool]('KaanUtil.FastCardFactory' -as [type])
        }

        if ($useFastFactory) {
            $tipText = Get-WinUtilEntryToolTip -Description $app.description -Key $appKey
            $border = $null
            $checkBox = [KaanUtil.FastCardFactory]::CreateCard(
                $TargetElement,
                [string]$appKey,
                [string]$app.content,
                [string]$tipText,
                $productIcon,
                $isFoss,
                $sync.Form.Resources['AppEntryBorderStyle'],
                $sync.Form.Resources['AppEntryCheckboxStyle'],
                $sync.Form.Resources['AppEntryNameStyle'],
                [ref]$border
            )
            $border.Add_MouseLeftButtonUp($handlers.BorderClick)
            $border.Add_MouseRightButtonUp($handlers.RightClick)
            $checkBox.Add_Checked($handlers.Checked)
            $checkBox.Add_Unchecked($handlers.Unchecked)
            if ($sync.selectedApps -contains $appKey) {
                $checkBox.IsChecked = $true
            }
            return $checkBox
        }

        # PowerShell fallback (used when icon is a monogram glyph, FOSS badge is mocked, or C# compile is unavailable)
        $border = [Windows.Controls.Border]::new()
        $border.Style = $sync.Form.Resources['AppEntryBorderStyle']
        $border.Tag = $appKey
        $border.UseLayoutRounding = $true
        $border.SnapsToDevicePixels = $true
        $border.ToolTip = Get-WinUtilEntryToolTip -Description $app.description -Key $appKey
        $border.Add_MouseLeftButtonUp($handlers.BorderClick)
        $border.Add_MouseRightButtonUp($handlers.RightClick)

        $checkBox = [Windows.Controls.CheckBox]::new()
        $checkBox.Name = $appKey -replace '-', '_'
        $checkBox.Tag = $appKey
        $checkBox.Style = $sync.Form.Resources['AppEntryCheckboxStyle']
        $checkBox.Add_Checked($handlers.Checked)
        $checkBox.Add_Unchecked($handlers.Unchecked)

        $contentPanel = [Windows.Controls.Grid]::new()
        $contentPanel.VerticalAlignment = [Windows.VerticalAlignment]::Center
        $col0 = [Windows.Controls.ColumnDefinition]::new()
        $col0.Width = [Windows.GridLength]::Auto
        $col1 = [Windows.Controls.ColumnDefinition]::new()
        $col1.Width = [Windows.GridLength]::new(1, [Windows.GridUnitType]::Star)
        [void]$contentPanel.ColumnDefinitions.Add($col0)
        [void]$contentPanel.ColumnDefinitions.Add($col1)

        $icon = [Windows.Controls.Grid]::new()
        $icon.SetResourceReference([Windows.FrameworkElement]::WidthProperty, "AppEntryIconSize")
        $icon.SetResourceReference([Windows.FrameworkElement]::HeightProperty, "AppEntryIconSize")
        $icon.Margin = [Windows.Thickness]::new(0, 0, 8, 0)
        if ($null -ne $productIcon) {
            $logo = [Windows.Controls.Image]::new()
            $logo.Stretch = [Windows.Media.Stretch]::Uniform
            $logo.SnapsToDevicePixels = $true
            [Windows.Media.RenderOptions]::SetBitmapScalingMode($logo, [Windows.Media.BitmapScalingMode]::HighQuality)
            $logo.Source = $productIcon
            [void]$icon.Children.Add($logo)
        } else {
            [void]$icon.Children.Add((New-KaanAppGlyph -Name $app.content -Key $appKey))
        }
        [Windows.Controls.Grid]::SetColumn($icon, 0)
        [void]$contentPanel.Children.Add($icon)

        $appName = [Windows.Controls.TextBlock]::new()
        $appName.Style = $sync.Form.Resources['AppEntryNameStyle']
        $appName.Text = $app.content
        $appName.TextTrimming = [Windows.TextTrimming]::CharacterEllipsis
        if ($isFoss) {
            $appName.Margin = [Windows.Thickness]::new(2, 0, 14, 0)
        }
        [Windows.Controls.Grid]::SetColumn($appName, 1)

        [void]$contentPanel.Children.Add($appName)
        $checkBox.Content = $contentPanel

        $checkBox.SetValue([Windows.Automation.AutomationProperties]::NameProperty, $app.content)
        $border.SetValue([Windows.Automation.AutomationProperties]::NameProperty, $app.content)

        $entryLayout = [Windows.Controls.Grid]::new()
        [void]$entryLayout.Children.Add($checkBox)

        if ($isFoss) {
            $fossBadge = New-WinUtilFossBadge
            $fossBadge.HorizontalAlignment = [Windows.HorizontalAlignment]::Right
            $fossBadge.VerticalAlignment = [Windows.VerticalAlignment]::Top
            $fossBadge.Margin = [Windows.Thickness]::new(0, -4, -6, 0)

            [void]$entryLayout.Children.Add($fossBadge)
        }

        $border.Child = $entryLayout
        if ($sync.selectedApps -contains $appKey) {
            $checkBox.IsChecked = $true
        }
        $TargetElement.Children.Add($border) | Out-Null
        return $checkBox
    }

Set-Alias -Name 'Initialize-WPFInstallAppEntry' -Value 'Initialize-InstallAppEntry'
