function Start-WinUtilBackgroundQueue {
    <#
        .SYNOPSIS
            Drains a queue of interface work one item at a time, between the things the user does

        .DESCRIPTION
            For work that must run on the interface thread but that nobody waits on: unopened
            tabs, app list entries. One item per queued operation, so input is answered between
            them instead of after the whole list.

            Re-posted rather than looped: only returning to the dispatcher lets it service input.
            Posted as a compiled action rather than through Invoke-WPFUIThread, whose body
            crosses runspaces as text and would recompile on each of the hundreds of posts a full
            app list costs.

        .PARAMETER Name
            Identifies the queue in $sync so a re-posted pump finds its state.

        .PARAMETER Queue
            The queue to drain. Items mean whatever Step says they mean.

        .PARAMETER Step
            Runs one item. Receives the dequeued item.

        .PARAMETER OnComplete
            Runs once on the interface thread after the last item.

        .PARAMETER RequiresTab
            Work drawing into this tab waits while another tab is shown.

        .PARAMETER DeferWhile
            Extra reason to hold off, tested each round. Lets a more urgent queue go first.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        $Queue,

        [Parameter(Mandatory)]
        [scriptblock]$Step,

        [scriptblock]$OnComplete,

        [string]$RequiresTab,

        [scriptblock]$DeferWhile
    )

    if ($null -eq $sync.BackgroundQueues) {
        $sync.BackgroundQueues = [hashtable]::Synchronized(@{})
    }

    $sync.BackgroundQueues[$Name] = @{
        Queue = $Queue
        Step = $Step
        OnComplete = $OnComplete
        RequiresTab = $RequiresTab
        DeferWhile = $DeferWhile
    }

    # No window means no dispatcher to spread over and nothing competing for the thread
    if (-not (Test-WinUtilUIAlive)) {
        while ($Queue.Count -gt 0) {
            # One failing item must not abandon the rest or strand the state, matching the
            # dispatcher path
            try {
                & $Step $Queue.Dequeue()
            } catch {
                if (Get-Command -Name 'Write-WinUtilErrorRecord' -ErrorAction SilentlyContinue) {
                    Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Background queue '$Name'"
                } elseif (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
                    Write-WinUtilLog -Level "ERROR" -Component "UI" -Message "Background queue '$Name': $($_.Exception.Message)"
                } else {
                    Write-Warning "Background queue '$Name': $($_.Exception.Message)"
                }
            }
        }
        # Released first, so a failing completion cannot strand the state
        $sync.BackgroundQueues.Remove($Name)
        if ($OnComplete) {
            try {
                & $OnComplete
            } catch {
                if (Get-Command -Name 'Write-WinUtilErrorRecord' -ErrorAction SilentlyContinue) {
                    Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Background queue '$Name' completion"
                } elseif (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
                    Write-WinUtilLog -Level "ERROR" -Component "UI" -Message "Background queue '$Name' completion: $($_.Exception.Message)"
                } else {
                    Write-Warning "Background queue '$Name' completion: $($_.Exception.Message)"
                }
            }
        }
        return
    }

    Request-WinUtilBackgroundQueueStep -Name $Name
}

function Request-WinUtilBackgroundQueueStep {
    <#
        .SYNOPSIS
            Posts the next step of a queue at background priority

        .PARAMETER Name
            Which queue to advance.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    if (-not (Test-WinUtilUIAlive)) {
        return
    }

    # The name travels as the dispatcher's argument, not captured: this function has returned by
    # the time the block runs, and a closure would bind command lookup to a copied scope.
    $null = $sync.Form.Dispatcher.BeginInvoke(
        [System.Windows.Threading.DispatcherPriority]::Background,
        [System.Windows.Threading.DispatcherOperationCallback]{
            param($QueueName)
            Invoke-WinUtilBackgroundQueueStep -Name $QueueName
            return $null
        },
        $Name)
}

function Invoke-WinUtilBackgroundQueueStep {
    <#
        .SYNOPSIS
            Runs one item of a queue and asks for the next, or finishes

        .PARAMETER Name
            Which queue to advance.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    $state = $sync.BackgroundQueues[$Name]
    if ($null -eq $state) {
        return
    }

    if ($state.Queue.Count -gt 0) {
        # This runs as a dispatcher callback: an exception escaping it reaches the window's
        # message loop and can close WinUtil, so a failing check runs the item rather than throwing
        $defer = $false
        $tabHidden = $false
        try {
            $tabHidden = -not [string]::IsNullOrEmpty($state.RequiresTab) -and $sync.currentTab -and $sync.currentTab -ne $state.RequiresTab
            $defer = $tabHidden -or (Test-WinUtilDeferBackgroundWork -RequiresTab $state.RequiresTab) -or
                     ($state.DeferWhile -and (& $state.DeferWhile))
        } catch {
            if (Get-Command -Name 'Write-WinUtilErrorRecord' -ErrorAction SilentlyContinue) {
                Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Background queue '$Name' defer check"
            } else {
                Write-Warning "Background queue '$Name' defer check: $($_.Exception.Message)"
            }
        }

        # Its tab is not shown: parked, with no timer. Polled every 150 ms instead, the app list
        # created and ran a timer six times a second for as long as another tab was open, for
        # hours. Resume-WinUtilBackgroundQueue starts it again when the tab is selected.
        if ($tabHidden) {
            $state.Parked = $true
            return
        }

        # Waits rather than competing with whatever the user is doing; this lasts only while the
        # user is active or a more urgent queue runs
        if ($defer) {
            Invoke-WinUtilWhenIdle -Argument $Name -Callback {
                param($QueueName)
                Invoke-WinUtilBackgroundQueueStep -Name $QueueName
            }
            return
        }

        try {
            & $state.Step $state.Queue.Dequeue()
        } catch {
            if (Get-Command -Name 'Write-WinUtilErrorRecord' -ErrorAction SilentlyContinue) {
                Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Background queue '$Name'"
            } else {
                Write-Warning "Background queue '$Name': $($_.Exception.Message)"
            }
        }
    }

    if ($state.Queue.Count -gt 0) {
        Request-WinUtilBackgroundQueueStep -Name $Name
        return
    }

    $sync.BackgroundQueues.Remove($Name)
    if ($state.OnComplete) {
        try {
            & $state.OnComplete
        } catch {
            if (Get-Command -Name 'Write-WinUtilErrorRecord' -ErrorAction SilentlyContinue) {
                Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Background queue '$Name' completion"
            } else {
                Write-Warning "Background queue '$Name' completion: $($_.Exception.Message)"
            }
        }
    }
}

function Resume-WinUtilBackgroundQueue {
    <#
        .SYNOPSIS
            Starts again the queues parked while their tab was hidden

        .DESCRIPTION
            Called once when a tab is selected (Invoke-WPFTab): one post per parked queue, no
            polling. A queue that is not parked is already scheduled and is left alone.

        .PARAMETER Tab
            The tab now shown.
    #>
    param(
        [Parameter(Mandatory)]
        [string]$Tab
    )

    if ($null -eq $sync.BackgroundQueues) {
        return
    }
    foreach ($queueName in @($sync.BackgroundQueues.Keys)) {
        $state = $sync.BackgroundQueues[$queueName]
        if ($null -ne $state -and $state.Parked -eq $true -and $state.RequiresTab -eq $Tab) {
            $state.Parked = $false
            Request-WinUtilBackgroundQueueStep -Name $queueName
        }
    }
}
