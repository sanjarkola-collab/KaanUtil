function Invoke-WinUtilWindowsPowerShell {
    <#

    .SYNOPSIS
        Runs a script block in Windows PowerShell 5.1: in this process when it already is 5.1, otherwise in powershell.exe

    .DESCRIPTION
        AppX and DISM cmdlets are only reliable in Windows PowerShell 5.1, so the AppX helpers started
        powershell.exe for every query, also when KaanUtil itself was running in 5.1. Starting it costs
        about 0.4 s a call (measured for Get-AppxPackage: 498 ms through powershell.exe, 108 ms in process).
        Success means what the exit-code check meant before: the block did not throw.

    .PARAMETER ScriptBlock
        The block to run. It reads its arguments from $args, as with powershell.exe -Command { } -args.

    .PARAMETER ArgumentList
        Arguments for the block.

    .OUTPUTS
        [pscustomobject] Success (bool) and Output (the block's output, or the error when it failed)

    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [scriptblock]$ScriptBlock,

        [object[]]$ArgumentList = @()
    )

    if (Test-WinUtilWindowsPowerShellHost) {
        # The child powershell.exe always started with the default 'Continue'; a caller's 'Stop' must not reach the block
        $ErrorActionPreference = 'Continue'
        try {
            # 2>&1: powershell.exe yolundaki gibi sonlandirici olmayan hatalar da Output'a girer (Sonnet incelemesi)
            $output = @(& $ScriptBlock @ArgumentList 2>&1)
            return [pscustomobject]@{ Success = $true; Output = $output }
        } catch {
            return [pscustomobject]@{ Success = $false; Output = @($_) }
        }
    }

    $global:LASTEXITCODE = 0
    $output = if ($ArgumentList.Count -gt 0) {
        powershell.exe -NoProfile -NonInteractive -Command $ScriptBlock -args $ArgumentList 2>&1
    } else {
        powershell.exe -NoProfile -NonInteractive -Command $ScriptBlock 2>&1
    }
    return [pscustomobject]@{ Success = ($LASTEXITCODE -eq 0); Output = @($output) }
}
