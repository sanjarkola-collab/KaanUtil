function Get-WinUtilRunspacePoolLock {
    <#
        .SYNOPSIS
            Returns the lock that serializes worker-pool startup and shutdown
    #>

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    if ($null -eq $syncRef) {
        return [object]::new()
    }

    [System.Threading.Monitor]::Enter($syncRef.SyncRoot)
    try {
        $poolLock = if ($syncRef -is [System.Collections.IDictionary]) {
            $syncRef['RunspacePoolLock']
        } elseif ($null -ne $syncRef.PSObject.Properties['RunspacePoolLock']) {
            $syncRef.RunspacePoolLock
        } else {
            $null
        }

        if ($null -eq $poolLock) {
            $poolLock = [object]::new()
            if ($syncRef -is [System.Collections.IDictionary]) {
                $syncRef['RunspacePoolLock'] = $poolLock
            } else {
                $syncRef.RunspacePoolLock = $poolLock
            }
        }

        return $poolLock
    } finally {
        [System.Threading.Monitor]::Exit($syncRef.SyncRoot)
    }
}
