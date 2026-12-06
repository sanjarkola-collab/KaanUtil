function Get-WinUtilInstallCategoryPanel {
    <#
        .SYNOPSIS
            Returns the category containers of the install tab, in display order

        .DESCRIPTION
            The app list's items are { Category; Panel } records, not the panels themselves: a
            VirtualizingStackPanel never lets go of an item that is its own container once it has
            been realized, and the categories are realized while still empty, before their cards
            are added. With a record as the item, the ItemsControl generates a ContentPresenter per
            category that it can clean up when the category scrolls away; the panel (label and
            card WrapPanel) stays alive in the record, so $sync's checkboxes keep their state.
            A panel added directly is returned as it is.
    #>
    [OutputType([System.Windows.Controls.Panel])]
    param()

    if ($null -eq $sync -or $null -eq $sync.ItemsControl) {
        return
    }
    foreach ($item in $sync.ItemsControl.Items) {
        if ($null -eq $item) { continue }
        if ($null -ne $item.PSObject.Properties['Panel']) {
            $item.Panel
        } else {
            $item
        }
    }
}
