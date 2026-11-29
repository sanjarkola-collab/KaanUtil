function Initialize-WinUtilRunspacePool {
    <#
        .SYNOPSIS
            Opens the shared worker pool that Start-WinUtilJob runs job bodies in
    #>

    [System.Globalization.CultureInfo]::DefaultThreadCurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
    [System.Globalization.CultureInfo]::DefaultThreadCurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture

    $poolLock = Get-WinUtilRunspacePoolLock
    [System.Threading.Monitor]::Enter($poolLock)
    try {
        $runspace = if ($sync -is [System.Collections.IDictionary]) { $sync['runspace'] } else { $sync.runspace }
        if ($runspace -and $runspace.RunspacePoolStateInfo.State -eq [System.Management.Automation.Runspaces.RunspacePoolState]::Opened) {
            return $runspace
        }

        if ($runspace) {
            # A replacement, not a shutdown
            Close-WinUtilRunspacePool -Recycle
        }

        # Set the maximum number of threads for the RunspacePool to the number of threads on the machine.
        $maxthreads = [Math]::Max([int]$env:NUMBER_OF_PROCESSORS, 1)

        $newPool = [runspacefactory]::CreateRunspacePool(
            1,                            # Minimum thread count
            $maxthreads,                  # Maximum thread count
            (New-WinUtilSessionState),    # Initial session state
            $Host                         # Machine to create runspaces on
        )

        $newPool.Open()
        if ($sync -is [System.Collections.IDictionary]) {
            $sync['runspace'] = $newPool
        } else {
            $sync.runspace = $newPool
        }
        return $newPool
    } finally {
        [System.Threading.Monitor]::Exit($poolLock)
    }
}
