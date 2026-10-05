function Invoke-WPFTab {

    <#

    .SYNOPSIS
        Sets the selected tab to the tab that was clicked

    .PARAMETER ClickedTab
        The name of the tab that was clicked

    .PARAMETER Yield
        Build the tab's content in slices, letting the interface answer between them. For the
        tab opened at startup, where the window is already on screen and filling in gradually
        reads better than holding the thread until it is complete.

    #>

    Param (
        [Parameter(Mandatory,position=0)]
        [string]$ClickedTab,

        [switch]$Yield
    )

    $tabNumber = [int]($ClickedTab -replace "WPFTab","" -replace "BT","") - 1

    Measure-WinUtilStep -Scope "Tab" -Name "$ClickedTab select" -ScriptBlock {
        $filter = Get-WinUtilVariables -Type ToggleButton | Where-Object {$psitem -like "WPFTab*BT"}
        $sync.WPFTabNav.Items[$tabNumber].IsSelected = $true
        ($sync.GetEnumerator()).where{$psitem.Key -in $filter} | ForEach-Object {
            if ($ClickedTab -ne $PSItem.name) {
                $sync[$PSItem.Name].IsChecked = $false
            } else {
                $sync["$ClickedTab"].IsChecked = $true
            }
        }
        $sync.currentTab = $sync.WPFTabNav.Items[$tabNumber].Header
    }

    $wasBuilt = $null -ne $sync.InitializedTabs -and $sync.InitializedTabs[$sync.currentTab] -eq $true
    $isCrysisTab = $sync.currentTab -eq "CrysisConfig" -or $sync.currentTab -eq "CrysisTweaks"
    # A Crysis tab clicked before the idle warmup reached it takes about half a second to build;
    # built in slices it fills in while the window keeps answering instead of freezing
    $buildInSlices = $Yield -or ($isCrysisTab -and -not $wasBuilt)
    $selectedTab = $sync.currentTab
    Measure-WinUtilStep -Scope "Tab" -Name "$ClickedTab content" -ScriptBlock {
        Initialize-WinUtilTabContent -TabName $sync.currentTab -Yield:$buildInSlices
    }
    # A click let through while the tab built in slices selected another tab and already set the
    # search bar and filters for it; finishing this one's would overwrite them
    if ($sync.currentTab -ne $selectedTab) {
        return
    }

    # A Crysis tab built earlier shows the state it read then; an apply or undo since may have
    # changed it. Re-read it (read-only) on the way in.
    if ($wasBuilt -and $isCrysisTab) {
        Measure-WinUtilStep -Scope "Tab" -Name "$ClickedTab live state" -ScriptBlock {
            Update-KaanCrysisStatusBadges -TabName $sync.currentTab
        }
    }

    # The driver panel measures in the background (network test, device query); read-only
    if ($sync.currentTab -eq "CrysisConfig") {
        Update-KaanDriverStatusPanel
        Update-KaanSecurityHudPanel
    }

    Measure-WinUtilStep -Scope "Tab" -Name "$ClickedTab filter reset" -ScriptBlock {
        $searchText = if ($null -ne $sync.SearchBar) { $sync.SearchBar.Text } else { "" }
        if ($sync.currentTab -eq "Install") {
            $selectedCategories = if ($sync.SelectedAppCategories) { $sync.SelectedAppCategories.ToArray() } else { @() }
            Find-AppsByNameOrDescription -SearchString $searchText -Categories $selectedCategories
        } elseif ($sync.currentTab -eq "Tweaks" -or $sync.currentTab -eq "AppX") {
            Find-TweaksByNameOrDescription -SearchString $searchText
        }
    }

    Measure-WinUtilStep -Scope "Tab" -Name "$ClickedTab search bar" -ScriptBlock {
        # Show search bar in Install, Tweaks, and AppX tabs
        $searchIcon = ($sync.Form.FindName("SearchBar").Parent.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] -and $_.Text -eq [char]0xE721 })[0]
        if ($tabNumber -eq 0 -or $tabNumber -eq 1 -or $tabNumber -eq 5) {
            $sync.SearchBar.Visibility = "Visible"
            if ($searchIcon) { $searchIcon.Visibility = "Visible" }
        } else {
            $sync.SearchBar.Visibility = "Collapsed"
            if ($searchIcon) { $searchIcon.Visibility = "Collapsed" }
            $sync.SearchBarClearButton.Visibility = "Collapsed"
        }
    }
}
