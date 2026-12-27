function Initialize-WPFInstallCategoryAppList {
    <#
        .SYNOPSIS
            Clears the Target Element and sets up a "Loading" message. This is done, because loading of all apps can take a bit of time in some scenarios
            Iterates through all Categories and Apps and adds them to the UI
            Used to as part of the Install Tab UI generation
        .PARAMETER TargetElement
            The Element into which the Categories and Apps should be placed
        .PARAMETER Apps
            The Hashtable of Apps to be added to the UI
            The Categories are also extracted from the Apps Hashtable

    #>
        param(
            $TargetElement,
            $Apps
        )

        # Pre-group apps by category before creating WPF controls. Lists, because appending to
        # an array copies it and there are several hundred apps.
        $appsByCategory = @{}
        # Indexed, not dynamic member, lookup: the latter goes through the PSObject adapter and
        # costs about seventy times as much per app.
        foreach ($appKey in $Apps.Keys) {
            $category = $Apps[$appKey].Category
            if (-not $appsByCategory.ContainsKey($category)) {
                $appsByCategory[$category] = [System.Collections.Generic.List[string]]::new()
            }
            $appsByCategory[$category].Add($appKey)
        }
        $sync.InstallAppRenderQueue = [System.Collections.Queue]::new()

        $categoryOrder = @{
            "Pro Tools"        = 0
            "Browsers"         = 1
            "Utilities"        = 2
            "Development"      = 3
            "Document"         = 4
            "Games"            = 5
            "Multimedia Tools" = 6
            "Communications"   = 7
            "Microsoft Tools"  = 8
            "Selfhosted Tools" = 9
        }

        $categoryDisplayNames = @{
            "Pro Tools"        = "İleri Düzey & Profesyonel Araçlar (Sysinternals, Güvenlik, Ağ)"
            "Browsers"         = "Web Tarayıcıları"
            "Utilities"        = "Sistem & Yardımcı Araçlar"
            "Development"      = "Yazılım & Geliştirici Araçları"
            "Document"         = "Belge, Ofis & PDF Araçları"
            "Games"            = "E-Spor, Oyun & İstemciler"
            "Multimedia Tools" = "Multimedya & Yayın Araçları"
            "Communications"   = "İletişim, Mesajlaşma & Ses"
            "Microsoft Tools"  = "Resmi Microsoft Araçları"
            "Selfhosted Tools" = "Sunucu, Bulut & Ağ Araçları"
        }

        $sortedCategories = @($appsByCategory.Keys | Sort-Object {
            if ($categoryOrder.ContainsKey($_)) { $categoryOrder[$_] } else { 99 }
        }, { $_ })

        foreach ($category in $sortedCategories) {
            $displayTitle = if ($categoryDisplayNames.ContainsKey($category)) { $categoryDisplayNames[$category] } else { $category }

            # Create a container for category label + apps
            $categoryContainer = New-Object Windows.Controls.StackPanel
            $categoryContainer.Orientation = "Vertical"
            $categoryContainer.Margin = New-Object Windows.Thickness(0, 0, 0, 0)
            $categoryContainer.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
            [System.Windows.Automation.AutomationProperties]::SetName($categoryContainer, $Category)

            # A full row by stretching: the items panel is a vertical VirtualizingStackPanel. The width
            # used to be bound to the ItemsControl's ActualWidth to force full rows in a WrapPanel; the
            # ItemsControl now holds the ScrollViewer, so that width would include the scroll bar.

            # Add category label to container
            $chevronExpanded = [string][char]0x25BE
            $toggleButton = [Windows.Controls.Label]::new()
            $toggleButton.Content = "$chevronExpanded $displayTitle  ($($appsByCategory[$category].Count))"
            $toggleButton.Tag = $Category
            $toggleButton.FontWeight = 'SemiBold'
            $toggleButton.Padding = [Windows.Thickness]::new(6, 10, 6, 6)
            $toggleButton.Margin = [Windows.Thickness]::new(0, 6, 0, 4)
            $toggleButton.BorderThickness = [Windows.Thickness]::new(0, 0, 0, 1)
            $toggleButton.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, "CardBorderColor")
            $toggleButton.SetResourceReference([Windows.Controls.Control]::FontSizeProperty, "HeaderFontSize")
            $toggleButton.SetResourceReference([Windows.Controls.Control]::FontFamilyProperty, "HeaderFontFamily")
            $toggleButton.SetResourceReference([Windows.Controls.Control]::ForegroundProperty, "LabelboxForegroundColor")
            $toggleButton.Cursor = [System.Windows.Input.Cursors]::Hand
            $toggleButton.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
            $sync.$Category = $toggleButton

            # Add click handler to toggle category visibility
            $toggleButton.Add_MouseLeftButtonUp({
                param($categoryToggle)

                # Find the parent StackPanel (categoryContainer)
                $categoryContainer = $categoryToggle.Parent
                if ($categoryContainer -and $categoryContainer.Children.Count -ge 2) {
                    # The WrapPanel is the second child
                    $wrapPanel = $categoryContainer.Children[1]

                    # An explicit click wins over anything filtering expanded automatically
                    $catKey = if ($categoryToggle.Tag) { [string]$categoryToggle.Tag } else { ($categoryToggle.Content -replace '^[+\-\u25BE\u25B8] ', '') }
                    if ($sync.AppCategoryAutoExpanded) {
                        $sync.AppCategoryAutoExpanded.Remove($catKey)
                    }

                    # Toggle visibility
                    if ($wrapPanel.Visibility -eq [Windows.Visibility]::Visible) {
                        $wrapPanel.Visibility = [Windows.Visibility]::Collapsed
                        $categoryToggle.Content = $categoryToggle.Content -replace '^[-\u25BE] ', "$([char]0x25B8) "
                    } else {
                        $wrapPanel.Visibility = [Windows.Visibility]::Visible
                        $categoryToggle.Content = $categoryToggle.Content -replace '^[+\u25B8] ', "$([char]0x25BE) "
                    }
                }
            })

            $null = $categoryContainer.Children.Add($toggleButton)

            # Add wrap panel for apps to container
            $wrapPanel = New-Object Windows.Controls.WrapPanel
            $wrapPanel.Orientation = "Horizontal"
            $wrapPanel.HorizontalAlignment = "Left"
            $wrapPanel.VerticalAlignment = "Top"
            $wrapPanel.Margin = New-Object Windows.Thickness(0, 0, 0, 0)
            $wrapPanel.Visibility = [Windows.Visibility]::Visible
            $wrapPanel.Tag = "CategoryWrapPanel_$category"

            $null = $categoryContainer.Children.Add($wrapPanel)

            # As a record, not the panel itself: see Get-WinUtilInstallCategoryPanel. The cast matters:
            # New-Object hands back the panel wrapped in a PSObject, the binding then passes that
            # wrapper on, and the ContentPresenter shows its ToString() text instead of the panel.
            $null = $TargetElement.Items.Add([pscustomobject]@{ Category = $category; Panel = [Windows.Controls.StackPanel]$categoryContainer })

            $sync.InstallAppRenderQueue.Enqueue([pscustomobject]@{
                Category = $category
                TargetElement = $wrapPanel
                AppKeys = @($appsByCategory[$category] | Sort-Object)
            })
        }

        Start-WinUtilInstallAppRendering
    }

function Initialize-InstallCategoryAppList {
    param(
        $TargetElement,
        $Apps
    )
    Initialize-WPFInstallCategoryAppList -TargetElement $TargetElement -Apps $Apps
}
