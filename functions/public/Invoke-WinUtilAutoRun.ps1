function Invoke-WinUtilAutoRun {
    <#

    .SYNOPSIS
        Runs every selected action to completion without a window

    .DESCRIPTION
        The headless path. Each action is the same job the button would start, run one at a time
        because the job layer allows one at a time, and waited on until the worker clears the
        busy flag.

        Returns a summary of what ran so the caller can decide the exit code. Nothing here
        touches the interface, so it behaves the same whether a window exists or not.

    .PARAMETER StopTimeoutSeconds
        How long a step that timed out is given to stop before the run gives up on the rest.

    .PARAMETER StepTimeoutSeconds
        How long a single action may take before the run gives up on it. Without a ceiling an
        installer waiting on something that will never arrive hangs the run for good.

    #>
    param(
        [int]$StepTimeoutSeconds = 3600,

        [int]$StopTimeoutSeconds = 30
    )

    # A list that was never created counts as empty; @($null).Count would be 1
    $countOf = {
        param([string]$ListName)
        $list = $sync[$ListName]
        if ($null -eq $list) { return 0 }
        return @($list).Count
    }

    # Tweaks first so the restore point it takes comes before anything else changes. The
    # CrysisConfig actions (DNS, DPI bypass, downloads) change the network, so they run last
    # and cannot cut off an install that is still downloading.
    $steps = @(
        [pscustomobject]@{ Name = "Tweaks";          Count = (& $countOf 'selectedTweaks');        Action = { Invoke-WPFtweaksbutton } }
        [pscustomobject]@{ Name = "CrysisTweaks";    Count = (& $countOf 'selectedCrysisTweaks');  Action = { Start-WinUtilCrysisSelectionJob -Kind Tweaks } }
        [pscustomobject]@{ Name = "Toggles";         Count = (& $countOf 'selectedToggles');       Action = { Invoke-WPFToggleSelections } }
        [pscustomobject]@{ Name = "Features";        Count = (& $countOf 'selectedFeatures');      Action = { Invoke-WPFFeatureInstall } }
        [pscustomobject]@{ Name = "Applications";    Count = (& $countOf 'selectedApps');          Action = { Invoke-WPFInstall } }
        [pscustomobject]@{ Name = "AppX removal";    Count = (& $countOf 'selectedAppx');          Action = { Invoke-WPFAppxRemoval } }
        [pscustomobject]@{ Name = "CrysisConfig";    Count = (& $countOf 'selectedCrysisConfigs'); Action = { Start-WinUtilCrysisSelectionJob -Kind Configs } }
    )

    $planned = @($steps | Where-Object { $_.Count -gt 0 })
    if ($planned.Count -eq 0) {
        Write-WinUtilLog -Level "WARN" -Component "AutoRun" -Message "Nothing was selected, so there is nothing to do."
        return [pscustomobject]@{ Steps = @(); Failed = 0; TimedOut = 0; Errors = 0; Warnings = 0 }
    }

    $preflight = $null
    if (Get-Command -Name 'Test-KaanPreflightCheck' -ErrorAction SilentlyContinue) {
        $preflight = Test-KaanPreflightCheck
        foreach ($warn in @($preflight.Warnings)) {
            Write-WinUtilLog -Level "WARN" -Component "Preflight" -Message $warn
        }
    }

    Write-WinUtilLog -Component "AutoRun" -Message "Headless run starting: $(($planned | ForEach-Object { "$($_.Name) ($($_.Count))" }) -join ', ')"

    $results = New-Object System.Collections.ArrayList
    $runClock = [System.Diagnostics.Stopwatch]::StartNew()

    foreach ($step in $planned) {
        $errorsBefore = if ($sync.LoggedErrors) { $sync.LoggedErrors.Count } else { 0 }
        $sync.LastJobResult = $null
        $stepClock = [System.Diagnostics.Stopwatch]::StartNew()
        $timedOut = $false

        Write-WinUtilLog -Component "AutoRun" -Message "$($step.Name): starting $($step.Count) item(s)."

        try {
            & $step.Action
        } catch {
            Write-WinUtilErrorRecord -ErrorRecord $_ -Component "AutoRun" -Context "Starting $($step.Name)"
        }

        # The action starts a job and returns; the run is over when the worker clears the flag
        while ($sync.ActiveJob) {
            if ($stepClock.Elapsed.TotalSeconds -ge $StepTimeoutSeconds) {
                $timedOut = $true
                Write-WinUtilLog -Level "ERROR" -Component "AutoRun" -Message "$($step.Name) did not finish within $StepTimeoutSeconds seconds, moving on."
                break
            }
            Start-Sleep -Milliseconds 200
        }

        $stepClock.Stop()
        $newErrors = if ($sync.LoggedErrors) { $sync.LoggedErrors.Count - $errorsBefore } else { 0 }
        $newWarnings = if ($null -ne $sync.LastJobResult) { [int]$sync.LastJobResult.Warnings } else { 0 }

        $null = $results.Add([pscustomobject]@{
            Name = $step.Name
            Items = $step.Count
            Seconds = [int]$stepClock.Elapsed.TotalSeconds
            Errors = $newErrors
            Warnings = $newWarnings
            TimedOut = $timedOut
        })

        $outcome = if ($timedOut) { "timed out" } elseif ($newErrors -gt 0) { "finished with $newErrors error(s)" } elseif ($newWarnings -gt 0) { "finished with $newWarnings warning(s)" } else { "finished" }
        Write-WinUtilLog -Component "AutoRun" -Message "$($step.Name): $outcome after $([int]$stepClock.Elapsed.TotalSeconds)s."

        if ($timedOut) {
            # The worker is still on the pool. Clearing the slot on its own would let the next
            # step start beside it, so two runs would be changing the machine at once.
            Stop-WinUtilActiveWork -NoWait | Out-Null

            $stopDeadline = (Get-Date).AddSeconds($StopTimeoutSeconds)
            while ((Test-WinUtilActiveWorkRunning) -and (Get-Date) -lt $stopDeadline) {
                Start-Sleep -Milliseconds 200
            }

            # A job that never cleared the flag would make every later step refuse to start
            $null = Clear-WinUtilActiveJob

            if (Test-WinUtilActiveWorkRunning) {
                Write-WinUtilLog -Level "ERROR" -Component "AutoRun" -Message "$($step.Name) could not be stopped, so the remaining steps are abandoned rather than run beside it."
                break
            }
        }
    }

    $runClock.Stop()
    Write-WinUtilTimingSummary -Scope "AutoRun" -TotalMilliseconds $runClock.ElapsedMilliseconds

    return [pscustomobject]@{
        Steps = @($results)
        Failed = @($results | Where-Object { $_.Errors -gt 0 }).Count
        TimedOut = @($results | Where-Object { $_.TimedOut }).Count
        Errors = (@($results | Measure-Object -Property Errors -Sum).Sum)
        Warnings = (@($results | Measure-Object -Property Warnings -Sum).Sum)
        Preflight = $preflight
    }
}

function Start-WinUtilCrysisSelectionJob {
    <#
        .SYNOPSIS
            Runs the selected CrysisTweaks or CrysisConfig entries as one job

        .DESCRIPTION
            The same plan and job the CrysisTweaks and CrysisConfig tabs use
            (Get-KaanSelectionPlan, Start-KaanCrysisApplyJob): two entries of one
            ExclusiveGroup refuse the run, conflicting registry writers are left out, and DNS
            runs before DPI. Nobody is there to confirm a Risk 'irreversible' entry, so those
            are left out and named. Every failed entry is logged as an error, which is what the
            headless summary counts, and the next entry still runs.

        .PARAMETER Kind
            Tweaks for $sync.selectedCrysisTweaks, Configs for $sync.selectedCrysisConfigs.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("Tweaks", "Configs")]
        [string]$Kind
    )

    $listName = if ($Kind -eq "Tweaks") { "selectedCrysisTweaks" } else { "selectedCrysisConfigs" }
    $jobName = if ($Kind -eq "Tweaks") { "CrysisTweaks" } else { "CrysisConfig" }
    $keys = @(if ($null -ne $sync[$listName]) { @($sync[$listName]) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | ForEach-Object { [string]$_ } })

    if ($keys.Count -eq 0) {
        Write-WinUtilLog -Level "WARN" -Component $jobName -Message "Uygulanacak $jobName secimi yok."
        return
    }

    $plan = Get-KaanSelectionPlan -SelectedKeys $keys -Component $jobName
    if (@($plan.Exclusive).Count -gt 0) {
        foreach ($group in @($plan.Exclusive)) {
            Write-WinUtilLog -Level "ERROR" -Component $jobName -Message "Ayni gruptan birden fazla secim ($($group.Group)): $(@($group.Keys) -join ', '). $jobName uygulanmadi."
        }
        return
    }

    $ordered = @($plan.Ordered)
    $irreversible = @($plan.Irreversible)
    if ($irreversible.Count -gt 0) {
        $ordered = @($ordered | Where-Object { $irreversible -notcontains $_ })
        Write-WinUtilLog -Level "WARN" -Component $jobName -Message "Geri alinamaz ayarlar onaysiz calistirmada atlandi: $($irreversible -join ', ')"
    }

    if ($ordered.Count -eq 0) {
        Write-WinUtilLog -Level "WARN" -Component $jobName -Message "Plandan sonra uygulanacak oge kalmadi."
        return
    }

    Start-KaanCrysisApplyJob -Kind $Kind -Keys $ordered -Name $jobName
}

function Write-WinUtilAutoRunSummary {
    <#
        .SYNOPSIS
            Prints what a headless run did and returns the exit code it should end with
    #>
    param(
        [Parameter(Mandatory)]
        $Summary
    )

    Write-Host ""
    Write-Host "=== WinUtil headless run ===" -ForegroundColor Cyan

    foreach ($step in @($Summary.Steps)) {
        $state = if ($step.TimedOut) { "TIMED OUT" } elseif ($step.Errors -gt 0) { "$($step.Errors) error(s)" } elseif ($step.Warnings -gt 0) { "$($step.Warnings) warning(s)" } else { "ok" }
        $colour = if ($step.TimedOut -or $step.Errors -gt 0 -or $step.Warnings -gt 0) { "Yellow" } else { "Green" }
        Write-Host ("  {0,-14} {1,3} item(s)  {2,5}s  {3}" -f $step.Name, $step.Items, $step.Seconds, $state) -ForegroundColor $colour
    }

    if (@($Summary.Steps).Count -eq 0) {
        Write-Host "  nothing was selected" -ForegroundColor Yellow
        Write-Host ""
        return 2
    }

    if ($Summary.TimedOut -gt 0 -or $Summary.Failed -gt 0) {
        Write-Host ""
        Write-Host "Finished with problems. See $($sync.logPath)" -ForegroundColor Yellow
        Write-Host ""
        return 1
    }

    if ($Summary.Warnings -gt 0) {
        Write-Host ""
        Write-Host "Completed with warnings. See $($sync.logPath)" -ForegroundColor Yellow
        Write-Host ""
        return 0
    }

    Write-Host ""
    Write-Host "All steps completed. Log: $($sync.logPath)" -ForegroundColor Green
    Write-Host ""
    return 0
}
