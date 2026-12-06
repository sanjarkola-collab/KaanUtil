    function Initialize-WPFInstallAppArea {
        <#
            .SYNOPSIS
                Creates the [Windows.Controls.ItemsControl] of the install tab: a templated ScrollViewer over a
                VirtualizingStackPanel, so only the categories on screen are measured and drawn.
                This is used as the parent object for all category and app entries on the install tab
                Used as part of the Install Tab UI generation

            .PARAMETER TargetElement
                The element to which the AppArea should be added

        #>
        param($TargetElement)
        $targetGrid = $sync.Form.FindName($TargetElement)
        $null = $targetGrid.Children.Clear()

        # Create the outer Border for the area where the apps will be placed
        $Border = New-Object Windows.Controls.Border
        $Border.VerticalAlignment = "Stretch"
        $Border.SetResourceReference([Windows.Controls.Control]::StyleProperty, "BorderStyle")

        # Virtualizing ItemsControl: the ScrollViewer sits inside the template over a vertical
        # VirtualizingStackPanel (Recycling, ScrollUnit Pixel). Items are { Category; Panel }
        # records shown through a ContentPresenter so containers can be recycled when scrolled
        # away while each category panel stays alive in its record.
        $itemsControl = [Windows.Markup.XamlReader]::Parse(@"
<ItemsControl xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
              HorizontalAlignment="Stretch" VerticalAlignment="Stretch"
              VirtualizingPanel.IsVirtualizing="True" VirtualizingPanel.VirtualizationMode="Recycling"
              VirtualizingPanel.ScrollUnit="Pixel" ScrollViewer.CanContentScroll="True">
    <ItemsControl.Template>
        <ControlTemplate TargetType="ItemsControl">
            <ScrollViewer CanContentScroll="True" Focusable="False" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled">
                <ItemsPresenter />
            </ScrollViewer>
        </ControlTemplate>
    </ItemsControl.Template>
    <ItemsControl.ItemTemplate>
        <DataTemplate>
            <ContentPresenter Content="{Binding Panel}" />
        </DataTemplate>
    </ItemsControl.ItemTemplate>
    <ItemsControl.ItemsPanel>
        <ItemsPanelTemplate>
            <VirtualizingStackPanel Orientation="Vertical" />
        </ItemsPanelTemplate>
    </ItemsControl.ItemsPanel>
</ItemsControl>
"@)
        $Border.Child = $itemsControl

        # Add the Border containing the App Area to the target Grid
        $targetGrid.Children.Add($Border) | Out-Null

        return $itemsControl
    }

function Initialize-InstallAppArea {
    param($TargetElement)
    Initialize-WPFInstallAppArea -TargetElement $TargetElement
}
