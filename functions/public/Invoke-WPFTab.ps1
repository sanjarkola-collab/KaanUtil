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

    # A sub-page has no sidebar button of its own; its parent stays lit
    $subPageParents = @{
        "WPFTab4BT" = "WPFTab3BT"
        "WPFTab5BT" = "WPFTab3BT"
        "WPFTab6BT" = "WPFTab3BT"
    }
    $activeNavButton = if ($subPageParents.ContainsKey($ClickedTab)) { $subPageParents[$ClickedTab] } else { $ClickedTab }

    Measure-WinUtilStep -Scope "Tab" -Name "$ClickedTab select" -ScriptBlock {
        $filter = Get-WinUtilVariables -Type ToggleButton | Where-Object {$psitem -like "WPFTab*BT"}
        $sync.WPFTabNav.Items[$tabNumber].IsSelected = $true
        if ($sync.ContainsKey("FontScaleFactor") -and $null -ne $sync.FontScaleFactor -and [double]$sync.FontScaleFactor -ne 1.0 -and $sync.WPFTabNav.Items[$tabNumber] -is [System.Windows.FrameworkElement]) {
            try { $sync.WPFTabNav.Items[$tabNumber].InvalidateMeasure() } catch { $null = $_ }
        }
        ($sync.GetEnumerator()).where{$psitem.Key -in $filter} | ForEach-Object {
            if ($activeNavButton -ne $PSItem.name) {
                $sync[$PSItem.Name].IsChecked = $false
            } else {
                $sync[$activeNavButton].IsChecked = $true
            }
        }
        $sync.currentTab = $sync.WPFTabNav.Items[$tabNumber].Header
    }

    # Work parked while this tab was hidden (the app list) goes on now: one post, not a poll
    if ($null -ne $sync.BackgroundQueues -and (Get-Command -Name Resume-WinUtilBackgroundQueue -ErrorAction SilentlyContinue)) {
        Resume-WinUtilBackgroundQueue -Tab $sync.currentTab
    }

    $wasBuilt =$null -ne $sync.InitializedTabs -and $sync.InitializedTabs[$sync.currentTab] -eq $true
    # A build still running further down the call stack has claimed the tab but not finished it
    $wasBuilt = $wasBuilt -and -not (Test-WinUtilTabBuilding -TabName $sync.currentTab)
    # Any tab clicked before the warmup reached it is built in slices: Tweaks takes about a second
    # and advanced tabs several, and built in one go the window stood still for all of it. A click
    # let in between slices is safe now: it finds the tab Building and leaves its panels alone.
    $buildInSlices = $Yield -or -not $wasBuilt
    $selectedTab = $sync.currentTab
    Measure-WinUtilStep -Scope "Tab" -Name "$ClickedTab content" -ScriptBlock {
        Initialize-WinUtilTabContent -TabName $sync.currentTab -Yield:$buildInSlices
    }
    # Built now, whoever built it: a request left by a click nested in that build is settled here,
    # by activating below or, if the user has moved on, by dropping it
    if ($null -ne $sync.TabActivationPending -and -not (Test-WinUtilTabBuilding -TabName $selectedTab)) {
        $sync.TabActivationPending.Remove($selectedTab)
    }

    # A click let through while the tab built in slices selected another tab and already set the
    # search bar and filters for it; finishing this one's would overwrite them
    if ($sync.currentTab -ne $selectedTab) {
        return
    }

    if (Test-WinUtilTabBuilding -TabName $selectedTab) {
        # This click arrived inside a build of this very tab that is still running further down the
        # call stack (the warmup, or an earlier click building in slices). Filtering or reading
        # its half-made controls here is what raced the build; the build activates the tab once
        # it is complete and the tab is still the one shown.
        if ($null -eq $sync.TabActivationPending) {
            $sync.TabActivationPending = @{}
        }
        $sync.TabActivationPending[$selectedTab] = $true
    } else {
        Invoke-WinUtilTabActivation -TabName $selectedTab -RefreshLiveState:$wasBuilt
    }

    Measure-WinUtilStep -Scope "Tab" -Name "$ClickedTab search bar" -ScriptBlock {
        # Show global search bar in Install, Tweaks, Config, AppX, KaanConfig, and KaanTweaks tabs
        if ($null -eq $sync.SearchBar) {
            return
        }
        $searchIcon = $null
        $searchParent = $sync.SearchBar.Parent
        if ($null -ne $searchParent -and $null -ne $searchParent.PSObject.Properties['Children']) {
            $searchIcon = @($searchParent.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] -and $_.Text -eq [char]0xE721 })[0]
        }
        $searchableTabs = @("Install", "Tweaks", "Config", "AppX", "KaanConfig", "KaanTweaks", "CrysisConfig", "CrysisTweaks")
        if ($sync.currentTab -in $searchableTabs) {
            $sync.SearchBar.Visibility = "Visible"
            if ($searchIcon) { $searchIcon.Visibility = "Visible" }
            if ($sync.SearchBar.Text -ne "" -and $null -ne $sync.SearchBarClearButton) {
                $sync.SearchBarClearButton.Visibility = "Visible"
            }
        } else {
            $sync.SearchBar.Visibility = "Collapsed"
            if ($searchIcon) { $searchIcon.Visibility = "Collapsed" }
            if ($null -ne $sync.SearchBarClearButton) { $sync.SearchBarClearButton.Visibility = "Collapsed" }
        }
    }
}

function Test-WinUtilTabBuilding {
    <#
    .SYNOPSIS
        Whether a tab's content is being built right now, somewhere down the call stack.
    .DESCRIPTION
        A build that yields (the warmup, a Crysis tab) pumps the dispatcher between slices, so
        input runs inside it. Until the build returns, the tab's panels are half made: searching,
        filtering or counting them races the build. A tab never claimed, or claimed before the
        build states existed, is not building.
    #>
    param([Parameter(Mandatory)][string]$TabName)

    return ($null -ne $sync.TabBuildState -and $sync.TabBuildState[$TabName] -eq 'Building')
}

function Invoke-WinUtilTabActivation {
    <#
    .SYNOPSIS
        What showing a fully built tab does to its content: live state, panels, the search filter.
    .PARAMETER TabName
        The tab now shown.
    .PARAMETER RefreshLiveState
        The tab was built earlier, so a Crysis tab re-reads its applied badges.
    #>
    param(
        [Parameter(Mandatory)][string]$TabName,
        [switch]$RefreshLiveState
    )

    $isAdvancedTab = $TabName -in @("KaanConfig", "KaanTweaks", "CrysisConfig", "CrysisTweaks")

    # An advanced tab built earlier shows the state it read then; an apply or undo since may have
    # changed it. Re-read it (read-only) on the way in.
    if ($RefreshLiveState -and $isAdvancedTab) {
        Measure-WinUtilStep -Scope "Tab" -Name "$TabName live state" -ScriptBlock {
            Update-KaanCrysisStatusBadges -TabName $TabName
        }
    }

    # Async non-blocking live status probes (zero UI-thread stalls)
    if ($TabName -in @("Config")) {
        if (Get-Command -Name 'Update-KaanDriverStatusPanel' -ErrorAction SilentlyContinue) {
            Update-KaanDriverStatusPanel
        }
    }
    if ($TabName -in @("KaanConfig", "CrysisConfig")) {
        if ($null -eq $sync.KaanLastSnapshot -and -not ($sync.Offline -eq $true) -and (Get-Command -Name 'Update-KaanLiveTelemetry' -ErrorAction SilentlyContinue)) {
            Update-KaanLiveTelemetry
        }
        if (Get-Command -Name 'Update-KaanNetworkCardBadges' -ErrorAction SilentlyContinue) {
            Update-KaanNetworkCardBadges
        }
    }
    if ($TabName -in @("KaanTweaks", "CrysisTweaks")) {
        if (Get-Command -Name 'Update-KaanAtlasStatusBadges' -ErrorAction SilentlyContinue) {
            Update-KaanAtlasStatusBadges
        }
    }

    if ($TabName -eq "Updates" -and (Get-Command -Name 'Update-KaanUpdatesStatusBadge' -ErrorAction SilentlyContinue)) {
        Update-KaanUpdatesStatusBadge
    }

    Measure-WinUtilStep -Scope "Tab" -Name "$TabName filter reset" -ScriptBlock {
        $searchText = if ($null -ne $sync.SearchBar) { $sync.SearchBar.Text } else { "" }
        if ($TabName -eq "Install") {
            $selectedCategories = if ($sync.SelectedAppCategories) { $sync.SelectedAppCategories.ToArray() } else { @() }
            Find-AppsByNameOrDescription -SearchString $searchText -Categories $selectedCategories
        } elseif ($TabName -in @("Tweaks", "AppX", "Config")) {
            Find-TweaksByNameOrDescription -SearchString $searchText
        } elseif ($isAdvancedTab -and (Get-Command -Name 'Invoke-KaanCrysisSearch' -ErrorAction SilentlyContinue)) {
            Invoke-KaanCrysisSearch -TabName $TabName
        }
    }
}

function Complete-WinUtilPendingTabActivation {
    <#
    .SYNOPSIS
        Activates a tab whose click arrived while its build was still running.
    .DESCRIPTION
        Called by the owner of a build once it returns. The tab is activated only if it is still
        the one shown: a later click on another tab has already activated that one.
    #>
    param([Parameter(Mandatory)][string]$TabName)

    if ($null -eq $sync.TabActivationPending -or -not $sync.TabActivationPending[$TabName]) {
        return
    }
    $sync.TabActivationPending.Remove($TabName)
    if ($sync.currentTab -eq $TabName -and -not (Test-WinUtilTabBuilding -TabName $TabName)) {
        Invoke-WinUtilTabActivation -TabName $TabName
    }
}
