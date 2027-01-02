function Test-WinUtilShellRunning {
    <#
        .SYNOPSIS
            Whether one instance is still running, treating a disposed one as finished
    #>
    param($PowerShell)

    try {
        return $PowerShell.InvocationStateInfo.State -in @(
            [System.Management.Automation.PSInvocationState]::Running,
            [System.Management.Automation.PSInvocationState]::Stopping
        )
    } catch {
        return $false
    }
}

function Register-WinUtilActiveShell {
    <#
        .SYNOPSIS
            Records a PowerShell instance that is running on the worker pool

        .DESCRIPTION
            An instance still queued when the pool closes starts on a closing runspace, throws on
            a thread pool thread where nothing catches, and takes the process down with it.
            Tracking what is in flight is what lets those be stopped first.
    #>
    param(
        [Parameter(Mandatory)]
        $PowerShell
    )

    if ($null -eq $sync) { return }

    # Synchronized protects one operation, not a test followed by an assignment, so the
    # collection is created under the shared lock
    [System.Threading.Monitor]::Enter($sync.SyncRoot)
    try {
        $activeShells = $null
        if ($sync -is [System.Collections.IDictionary]) {
            $activeShells = $sync['ActiveShells']
        } else {
            $activeShells = $sync.ActiveShells
        }
        if ($null -eq $activeShells) {
            $activeShells = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
            if ($sync -is [System.Collections.IDictionary]) {
                $sync['ActiveShells'] = $activeShells
            } else {
                $sync.ActiveShells = $activeShells
            }
        }
    } finally {
        [System.Threading.Monitor]::Exit($sync.SyncRoot)
    }

    # Nothing disposes these on the way out, so finished ones are dropped here instead of
    # accumulating for the life of the session
    foreach ($finished in (Get-WinUtilActiveShell)) {
        if (-not (Test-WinUtilShellRunning $finished)) {
            try {
                $activeShells.Remove($finished)
            } catch {
                Write-WinUtilLog -Level "WARN" -Component "UI" -Message "Could not remove a completed worker from the active set: $_"
            }
        }
    }

    $null = $activeShells.Add($PowerShell)
}

function Get-WinUtilActiveShell {
    <#
        .SYNOPSIS
            A snapshot of the tracked instances, copied under the collection's own lock

        .DESCRIPTION
            Enumerating a synchronized ArrayList is not itself synchronized; a concurrent Add or
            Remove throws mid-loop. SyncRoot is the documented fix.
    #>

    if ($null -eq $sync) {
        return @()
    }

    $syncRef = $sync
    $activeShells = $null
    if ($syncRef -is [System.Collections.IDictionary]) {
        $activeShells = $syncRef['ActiveShells']
    } elseif ($null -ne $syncRef.PSObject.Properties['ActiveShells']) {
        $activeShells = $syncRef.ActiveShells
    }
    if ($null -eq $activeShells) {
        return @()
    }

    [System.Threading.Monitor]::Enter($activeShells.SyncRoot)
    try {
        return @($activeShells.ToArray())
    } finally {
        [System.Threading.Monitor]::Exit($activeShells.SyncRoot)
    }
}

function Stop-WinUtilActiveWork {
    <#
        .SYNOPSIS
            Asks everything running on the worker pool to stop, and waits for it

        .DESCRIPTION
            Stop is a request, not a kill: a command already inside an installer runs until it
            returns. The wait is bounded so a worker that never returns cannot hold the window
            open.

        .PARAMETER TimeoutSeconds
            How long to wait before giving up on it.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [int]$TimeoutSeconds = 15,

        # Issue the stop and return. The caller polls Test-WinUtilActiveWorkRunning instead of
        # blocking here, which matters on the interface thread where a wait freezes the window.
        [switch]$NoWait
    )

    $shells = @(Get-WinUtilActiveShell)
    if ($shells.Count -eq 0) {
        return $true
    }

    Write-WinUtilLog -Component "UI" -Message "Stopping $($shells.Count) running item(s) before closing."

    foreach ($shell in $shells) {
        if (Test-WinUtilShellRunning $shell) {
            try {
                $null = $shell.BeginStop($null, $null)
            } catch {
                Write-WinUtilLog -Level "WARN" -Component "UI" -Message "Could not request that a worker stop: $_"
            }
        }
    }

    if ($NoWait) {
        return $false
    }

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    while ($clock.Elapsed.TotalSeconds -lt $TimeoutSeconds) {
        $stillRunning = @(Get-WinUtilActiveShell | Where-Object { Test-WinUtilShellRunning $_ }).Count

        if ($stillRunning -eq 0) {
            Write-WinUtilLog -Component "UI" -Message "Everything stopped after $($clock.ElapsedMilliseconds) ms."
            return $true
        }

        Start-Sleep -Milliseconds 100
    }

    Write-WinUtilLog -Level "WARN" -Component "UI" -Message "Gave up waiting for work to stop after $TimeoutSeconds seconds, closing anyway."
    return $false
}

function Test-WinUtilActiveWorkRunning {
    <#
        .SYNOPSIS
            Whether any tracked instance is still running
    #>

    foreach ($shell in (Get-WinUtilActiveShell)) {
        if (Test-WinUtilShellRunning $shell) { return $true }
    }

    return $false
}
