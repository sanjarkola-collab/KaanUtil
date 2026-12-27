function Invoke-WinUtilInstallAppRenderBatch {
    param(
        [Parameter(Mandatory = $true)]
        $CategoryBatch
    )

    # A count is not a unit of time. How long a fixed number of entries takes depends on the
    # machine and on the category, so the pass runs to a deadline instead and hands back
    # whatever it did not reach. That caps how long a click can be left waiting.
    $budgetMs = 40
    $keys = @($CategoryBatch.AppKeys)

    # This runs on the dispatcher, so keep the slice free of logging and other disk I/O.
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $rendered = 0
    foreach ($appKey in $keys) {
        $sync.$appKey = Initialize-InstallAppEntry -TargetElement $CategoryBatch.TargetElement -AppKey $appKey
        $rendered++
        # at least one per pass, or a slow machine would never finish the list
        if ($clock.ElapsedMilliseconds -ge $budgetMs) {
            break
        }
    }

    if ($rendered -lt $keys.Count) {
        $remainder = [pscustomobject]@{
            Category      = $CategoryBatch.Category
            TargetElement = $CategoryBatch.TargetElement
            AppKeys       = @($keys[$rendered..($keys.Count - 1)])
        }
        # Finish the active category sequentially before starting the next category
        $pending = [System.Collections.Generic.List[object]]::new()
        while ($sync.InstallAppRenderQueue.Count -gt 0) {
            $pending.Add($sync.InstallAppRenderQueue.Dequeue())
        }
        $sync.InstallAppRenderQueue.Enqueue($remainder)
        foreach ($item in $pending) {
            $sync.InstallAppRenderQueue.Enqueue($item)
        }
    }

    # Entries render in batches, so a filter that is already active has to be applied to each new
    # batch. Categories count as an active filter just like search text does. Only this batch's
    # category changed, so only it is filtered again: every category after every batch was
    # quadratic in the list size.
    if ($sync.currentTab -eq "Install" -and $sync.SearchBar) {
        $selectedCategories = if ($sync.SelectedAppCategories) { $sync.SelectedAppCategories.ToArray() } else { @() }

        if (-not [string]::IsNullOrWhiteSpace($sync.SearchBar.Text) -or $selectedCategories.Count -gt 0) {
            Find-AppsByNameOrDescription -SearchString $sync.SearchBar.Text -Categories $selectedCategories -OnlyCategory ([string]$CategoryBatch.Category)
        }
    }
}

function Complete-WinUtilInstallAppRendering {
    $sync.InstallAppEntriesRendered = $true

}

function Start-WinUtilInstallAppRendering {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
    if ($null -eq $sync.InstallAppRenderQueue) {
        return
    }

    $sync.InstallAppEntriesRendered = $false

    Start-WinUtilBackgroundQueue -Name "InstallAppRender" -Queue $sync.InstallAppRenderQueue `
        -RequiresTab "Install" `
        -Step { param($CategoryBatch) Invoke-WinUtilInstallAppRenderBatch -CategoryBatch $CategoryBatch } `
        -OnComplete { Complete-WinUtilInstallAppRendering }
}
