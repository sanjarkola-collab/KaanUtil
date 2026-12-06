function Initialize-WPFUI {
    [OutputType([void])]
    param(
        [Parameter(Mandatory)]
        [string]$TargetGridName
    )

    switch ($TargetGridName) {
        "appscategory"{
            Invoke-WPFUIElements -configVariable $sync.configs.appnavigation -targetGridName "appscategory" -columncount 1

            # Create and configure a popup for displaying selected apps
            $selectedAppsPopup = New-Object Windows.Controls.Primitives.Popup
            $selectedAppsPopup.IsOpen = $false
            $selectedAppsPopup.PlacementTarget = $sync.WPFselectedAppsButton
            $selectedAppsPopup.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Bottom
            $selectedAppsPopup.AllowsTransparency = $true

            $popupRadius = if ($null -ne $sync.Form.Resources -and $sync.Form.Resources["CardCornerRadius"] -is [Windows.CornerRadius]) {
                $sync.Form.Resources["CardCornerRadius"]
            } elseif ($null -ne $sync.Form.Resources -and $null -ne $sync.Form.Resources["CardCornerRadius"]) {
                New-Object Windows.CornerRadius ([double]$sync.Form.Resources["CardCornerRadius"])
            } else {
                New-Object Windows.CornerRadius(10)
            }

            # Style the popup with a rounded card border and scrollable content
            $selectedAppsBorder = New-Object Windows.Controls.Border
            $selectedAppsBorder.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, "CardBackgroundColor")
            $selectedAppsBorder.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, "CardBorderColor")
            $selectedAppsBorder.SetResourceReference([Windows.Controls.Control]::BorderThicknessProperty, "ButtonBorderThickness")
            $selectedAppsBorder.CornerRadius = $popupRadius
            $selectedAppsBorder.Width = 230
            $selectedAppsBorder.MaxHeight = 380
            $selectedAppsBorder.Padding = 8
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
            $sync.WPFselectedAppsButton.Add_MouseLeave({
                if (-not $sync.selectedAppsPopup.IsMouseOver) {
                    $sync.selectedAppsPopup.IsOpen = $false
                }
            })
            $selectedAppsPopup.Add_MouseLeave({
                if (-not $sync.WPFselectedAppsButton.IsMouseOver) {
                    $sync.selectedAppsPopup.IsOpen = $false
                }
            })

            # Creates the popup that is displayed when the user right-clicks on an app entry
            # This popup contains buttons for installing, uninstalling, and viewing app information

            $appPopup = New-Object Windows.Controls.Primitives.Popup
            $appPopup.StaysOpen = $false
            $appPopup.Placement = [System.Windows.Controls.Primitives.PlacementMode]::Bottom
            $appPopup.AllowsTransparency = $true
            # Store the popup globally so the position can be set later
            $sync.appPopup = $appPopup

            $appPopupBorder = New-Object Windows.Controls.Border
            $appPopupBorder.SetResourceReference([Windows.Controls.Control]::BackgroundProperty, "CardBackgroundColor")
            $appPopupBorder.SetResourceReference([Windows.Controls.Control]::BorderBrushProperty, "CardBorderColor")
            $appPopupBorder.SetResourceReference([Windows.Controls.Control]::BorderThicknessProperty, "ButtonBorderThickness")
            $appPopupBorder.CornerRadius = $popupRadius
            $appPopupBorder.Padding = 4
            $appPopup.Child = $appPopupBorder

            $appPopupStackPanel = New-Object Windows.Controls.StackPanel
            $appPopupStackPanel.Orientation = "Horizontal"
            $appPopupBorder.Add_MouseLeave({
                $sync.appPopup.IsOpen = $false
            })
            $appPopupBorder.Child = $appPopupStackPanel

            $appButtons = @(
            [PSCustomObject]@{ Name = "Install";    Icon = [char]0xE118 },
            [PSCustomObject]@{ Name = "Uninstall";  Icon = [char]0xE74D },
            [PSCustomObject]@{ Name = "Info";       Icon = [char]0xE946 }
            )
            foreach ($button in $appButtons) {
                $newButton = New-Object Windows.Controls.Button
                $newButton.Style = $sync.Form.Resources.AppEntryButtonStyle
                $newButton.Content = $button.Icon
                $appPopupStackPanel.Children.Add($newButton) | Out-Null

                # Dynamically load the selected app object so the buttons can be reused and do not need to be created for each app
                switch ($button.Name) {
                    "Install" {
                        $newButton.Add_MouseEnter({
                            $appKey = $sync.appPopupSelectedApp
                            $appObject = if ($appKey) { $sync.configs.applicationsHashtable[$appKey] } else { $null }
                            $this.ToolTip = if ($null -ne $appObject) { "Kur / Güncelle: $($appObject.content)" } else { "Kur / Güncelle" }
                        })
                        $newButton.Add_Click({
                            $appKey = $sync.appPopupSelectedApp
                            $appObject = if ($appKey) { $sync.configs.applicationsHashtable[$appKey] } else { $null }
                            if ($null -ne $appObject) { Invoke-WPFInstall -PackagesToInstall $appObject }
                        })
                    }
                    "Uninstall" {
                        $newButton.Add_MouseEnter({
                            $appKey = $sync.appPopupSelectedApp
                            $appObject = if ($appKey) { $sync.configs.applicationsHashtable[$appKey] } else { $null }
                            $this.ToolTip = if ($null -ne $appObject) { "Kaldır: $($appObject.content)" } else { "Kaldır" }
                        })
                        $newButton.Add_Click({
                            $appKey = $sync.appPopupSelectedApp
                            $appObject = if ($appKey) { $sync.configs.applicationsHashtable[$appKey] } else { $null }
                            if ($null -ne $appObject) { Invoke-WPFUnInstall -PackagesToUninstall $appObject }
                        })
                    }
                    "Info" {
                        $newButton.Add_MouseEnter({
                            $appKey = $sync.appPopupSelectedApp
                            $appObject = if ($appKey) { $sync.configs.applicationsHashtable[$appKey] } else { $null }
                            $this.ToolTip = if ($null -ne $appObject) { "Uygulamanın web sitesini varsayılan tarayıcıda açar`n$($appObject.link)" } else { "Uygulama bilgisi" }
                        })
                        $newButton.Add_Click({
                            $appKey = $sync.appPopupSelectedApp
                            $appObject = if ($appKey) { $sync.configs.applicationsHashtable[$appKey] } else { $null }
                            if ($null -ne $appObject -and -not [string]::IsNullOrWhiteSpace($appObject.link)) { Start-Process $appObject.link }
                        })
                    }
                }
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

