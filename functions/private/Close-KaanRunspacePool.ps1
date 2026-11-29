function Close-KaanRunspacePool {
    <#
    .SYNOPSIS
        RunspacePool ve tüm arka plan thread iş parçacıklarını güvenli şekilde sonlandırır ve kaynakları temizler.
    #>
    [CmdletBinding()]
    param(
        [int]$StopTimeoutSeconds = 15,
        [switch]$Recycle
    )

    if (Get-Command -Name 'Close-WinUtilRunspacePool' -ErrorAction SilentlyContinue) {
        Close-WinUtilRunspacePool -StopTimeoutSeconds $StopTimeoutSeconds -Recycle:$Recycle
        return
    }

    if ($null -eq $sync -or -not $sync.ContainsKey("runspace") -or $null -eq $sync.runspace) {
        return
    }

    try {
        if ($sync.runspace.RunspacePoolStateInfo.State -notin @(
            [System.Management.Automation.Runspaces.RunspacePoolState]::Closed,
            [System.Management.Automation.Runspaces.RunspacePoolState]::Closing,
            [System.Management.Automation.Runspaces.RunspacePoolState]::Broken
        )) {
            $sync.runspace.Close()
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "RunspacePool" -Message "Runspace havuzu duzgun kapatilamadi: $($_.Exception.Message)"
    } finally {
        try {
            $sync.runspace.Dispose()
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "RunspacePool" -Message "Runspace havuzu serbest birakilamadi: $($_.Exception.Message)"
        }
        $sync.Remove("runspace")
    }
}
