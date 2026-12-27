function Invoke-WPFToggleAllCategories {
    <#
        .SYNOPSIS
            Expands or collapses all categories in the Install tab

        .PARAMETER Action
            The action to perform: "Expand" or "Collapse"

        .DESCRIPTION
            This function iterates through all category containers in the Install tab
            and expands or collapses their WrapPanels while updating the toggle button labels
    #>

    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [Parameter(Mandatory=$true)]
        [ValidateSet("Expand", "Collapse")]
        [string]$Action
    )

    try {
        if ($null -eq $sync.ItemsControl) {
            Write-Warning "ItemsControl not initialized"
            return
        }

        $targetVisibility = if ($Action -eq "Expand") { [Windows.Visibility]::Visible } else { [Windows.Visibility]::Collapsed }
        $targetPrefix = if ($Action -eq "Expand") { [string][char]0x25BE } else { [string][char]0x25B8 }
        $sourcePattern = if ($Action -eq "Expand") { '^[+\u25B8] ' } else { '^[-\u25BE] ' }

        # Iterate through all categories of the ItemsControl
        $categoryPanels = if (Get-Command -Name 'Get-WinUtilInstallCategoryPanel' -ErrorAction SilentlyContinue) {
            @(Get-WinUtilInstallCategoryPanel)
        } else {
            @(foreach ($item in $sync.ItemsControl.Items) {
                if ($null -ne $item -and $null -ne $item.PSObject.Properties['Panel']) { $item.Panel } else { $item }
            })
        }

        $categoryPanels | ForEach-Object {
            $categoryContainer = $_

            # Check if this is a category container (StackPanel with children)
            if ($categoryContainer -is [System.Windows.Controls.StackPanel] -and $categoryContainer.Children.Count -ge 2) {
                # Get the WrapPanel (second child)
                $wrapPanel = $categoryContainer.Children[1]
                $wrapPanel.Visibility = $targetVisibility

                # Update the label to show the correct state
                $categoryLabel = $categoryContainer.Children[0]
                if ([string]$categoryLabel.Content -match $sourcePattern) {
                    $categoryLabel.Content = ([string]$categoryLabel.Content) -replace $sourcePattern, "$targetPrefix "
                }
            }
        }
    }
    catch {
        Write-Error "Error toggling categories: $_"
    }
}
