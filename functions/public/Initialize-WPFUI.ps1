function Initialize-WPFUI {
    [OutputType([void])]
    param(
        [Parameter(Mandatory)]
        [string]$TargetGridName
    )

    switch ($TargetGridName) {
        "appscategory"{
            Invoke-WPFUIElements -configVariable $sync.configs.appnavigation -targetGridName "appscategory" -columncount 1 -SortByOrder

            function New-KaanPopupCardBorder {
                [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
                param(
                    [double]$Padding = 4,
                    [double]$Width = 0,
                    [double]$MaxHeight = 0
                )
                $cardBorder = New-Object Windows.Controls.Border
                $cardBorder.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, "CardBackgroundColor")
                $cardBorder.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, "CardBorderColor")
                $cardBorder.SetResourceReference([Windows.Controls.Border]::BorderThicknessProperty, "ButtonBorderThickness")
                $cardBorder.SetResourceReference([Windows.Controls.Border]::CornerRadiusProperty, "CardCornerRadius")
                $cardBorder.Padding = New-Object Windows.Thickness($Padding)
                if ($Width -gt 0) { $cardBorder.Width = $Width }
                if ($MaxHeight -gt 0) { $cardBorder.MaxHeight = $MaxHeight }
                return $cardBorder
            }

            # Create and configure a popup for displaying selected apps
            $selectedAppsPopup = New-Object Windows.Controls.Primitives.Popup
            $selectedAppsPopup.IsOpen = $false
            $selectedAppsPopup.PlacementTarget = $sync.WPFselectedAppsButton
            $selectedAppsPopup.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Bottom
            $selectedAppsPopup.AllowsTransparency = $true

            $selectedAppsBorder = New-KaanPopupCardBorder -Padding 8 -Width 230 -MaxHeight 380
            $selectedAppsPopup.Child = $selectedAppsBorder
            $sync.selectedAppsPopup = $selectedAppsPopup

            $selectedAppsScroll = New-Object Windows.Controls.ScrollViewer
            $selectedAppsScroll.VerticalScrollBarVisibility = [Windows.Controls.ScrollBarVisibility]::Auto
            $selectedAppsScroll.HorizontalScrollBarVisibility = [Windows.Controls.ScrollBarVisibility]::Disabled
            $selectedAppsScroll.MaxHeight = 360
            $selectedAppsBorder.Child = $selectedAppsScroll

            # Add a stack panel inside the popup's ScrollViewer to organize its child elements
            $sync.selectedAppsstackPanel = New-Object Windows.Controls.StackPanel
            $selectedAppsScroll.Content = $sync.selectedAppsstackPanel

            # Close selectedAppsPopup when mouse leaves both button and selectedAppsPopup
            if ($null -ne $sync.WPFselectedAppsButton) {
                $sync.WPFselectedAppsButton.Add_MouseLeave({
                    if ($null -ne $sync.selectedAppsPopup -and -not $sync.selectedAppsPopup.IsMouseOver) {
                        $sync.selectedAppsPopup.IsOpen = $false
                    }
                })
            }
            $selectedAppsPopup.Add_MouseLeave({
                if ($null -eq $sync.WPFselectedAppsButton -or -not $sync.WPFselectedAppsButton.IsMouseOver) {
                    $sync.selectedAppsPopup.IsOpen = $false
                }
            })

            # Creates the popup that is displayed when the user right-clicks on an app entry
            # This popup contains buttons for installing, uninstalling, and viewing app information
            $appPopup = New-Object Windows.Controls.Primitives.Popup
            $appPopup.StaysOpen = $false
            $appPopup.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Bottom
            $appPopup.AllowsTransparency = $true
            $sync.appPopup = $appPopup

            $appPopupBorder = New-KaanPopupCardBorder -Padding 4
            $appPopup.Child = $appPopupBorder

            $appPopupStackPanel = New-Object Windows.Controls.StackPanel
            $appPopupStackPanel.Orientation = "Horizontal"
            $appPopupBorder.Add_MouseLeave({
                $sync.appPopup.IsOpen = $false
            })
            $appPopupBorder.Child = $appPopupStackPanel

            $appButtons = @(
                [PSCustomObject]@{ Name = "Install";   Icon = [char]0xE118 }
                [PSCustomObject]@{ Name = "Uninstall"; Icon = [char]0xE74D }
                [PSCustomObject]@{ Name = "Info";      Icon = [char]0xE946 }
            )
            foreach ($button in $appButtons) {
                $newButton = New-Object Windows.Controls.Button
                $newButton.Style = $sync.Form.Resources.AppEntryButtonStyle
                $newButton.Content = $button.Icon
                $newButton.Tag = $button.Name
                $appPopupStackPanel.Children.Add($newButton) | Out-Null

                $newButton.Add_MouseEnter({
                    $appKey = $sync.appPopupSelectedApp
                    $appObject = if ($appKey) { $sync.configs.applicationsHashtable[$appKey] } else { $null }
                    $this.ToolTip = switch ($this.Tag) {
                        "Install"   { if ($null -ne $appObject) { "Kur / Güncelle: $($appObject.content)" } else { "Kur / Güncelle" } }
                        "Uninstall" { if ($null -ne $appObject) { "Kaldır: $($appObject.content)" } else { "Kaldır" } }
                        "Info"      { if ($null -ne $appObject) { "Uygulamanın web sitesini varsayılan tarayıcıda açar`n$($appObject.link)" } else { "Uygulama bilgisi" } }
                    }
                })
                $newButton.Add_Click({
                    $appKey = $sync.appPopupSelectedApp
                    $appObject = if ($appKey) { $sync.configs.applicationsHashtable[$appKey] } else { $null }
                    if ($null -eq $appObject) { return }
                    switch ($this.Tag) {
                        "Install"   { Invoke-WPFInstall -PackagesToInstall $appObject }
                        "Uninstall" { Invoke-WPFUnInstall -PackagesToUninstall $appObject }
                        "Info"      {
                            if (-not [string]::IsNullOrWhiteSpace($appObject.link)) {
                                try {
                                    $uri = [System.Uri]$appObject.link
                                    if ($uri.Scheme -in @('http', 'https')) {
                                        Start-Process $uri.AbsoluteUri
                                    }
                                } catch { $null = $_ }
                            }
                        }
                    }
                })
            }
        }
        "appspanel" {
            $sync.ItemsControl = Initialize-WPFInstallAppArea -TargetElement $TargetGridName
            Initialize-WPFInstallCategoryAppList -TargetElement $sync.ItemsControl -Apps $sync.configs.applicationsHashtable
        }
        default {
            Write-Output "$TargetGridName not yet implemented"
        }
    }
}

