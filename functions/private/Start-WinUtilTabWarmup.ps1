function Start-WinUtilTabWarmup {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
    <#
        .SYNOPSIS
            Builds the tabs the user has not opened yet, while the interface is idle

        .DESCRIPTION
            Tab content has to be built on the interface thread, so a tab that is still empty
            when it is first clicked makes that click pay for the build. Queueing the builds
            moves that cost to where nothing is waiting on it.

            Queued at background priority rather than idle priority. At idle priority this never
            ran until the app list had finished, which is the exact window in which a tab the
            user clicks is still empty and costs a full build to open.

            Started about 1.5 s after the window is shown (Start-WinUtilUserInterface), not with
            it: started at once, the builds took the first seconds the user spends clicking
            around. A tab clicked before then is built on the click.
    #>

    # Win11ISO is left out: building it runs the existing work check, which raises the resume
    # prompt while the user is on another tab. That check belongs to opening the tab, not warming
    # it.
    # The two Crysis tabs render 77 generated entries between them; left out of the warmup, the
    # first click on either paid for the whole build while the window stood still.
    $pending = [System.Collections.Queue]::new()
    foreach ($tab in @("Tweaks", "Config", "AppX", "KaanConfig", "KaanTweaks")) {
        if (-not $sync.InitializedTabs[$tab]) {
            $pending.Enqueue($tab)
        }
    }

    if ($pending.Count -eq 0) {
        return
    }

    $sync.TabWarmupQueue = $pending
    # Waits while a tab the user clicked is still being built in slices: a warmup step let in
    # between its slices built a whole other tab before the clicked one could go on, which kept
    # the clicked tab half made until the warmup was done. The warmup's own build has returned by
    # the time its next step looks, so it never waits on itself.
    Start-WinUtilBackgroundQueue -Name "TabWarmup" -Queue $pending -DeferWhile {
        ($null -ne $sync.TabBuildState -and @($sync.TabBuildState.Values) -contains 'Building') -or
        ($sync.ToggleStatusPrefetchStarted -eq $true -and $null -eq $sync.ToggleStatusPrefetch) -or
        (-not ($sync.InstallAppEntriesRendered -eq $true) -and $sync.currentTab -eq 'Install')
    } -Step {
        param($Tab)

        Measure-WinUtilStep -Scope "UI" -Name "warm $Tab tab" -ScriptBlock {
            Initialize-WinUtilTabContent -TabName $Tab -Yield
        }
        # A click on this tab that arrived between slices left its activation (filter, live
        # panels) to the build; the build is done now
        Complete-WinUtilPendingTabActivation -TabName $Tab
    }
}
