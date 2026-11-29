function Test-WinUtilWindowsPowerShellHost {
    <#

    .SYNOPSIS
        Whether this process is Windows PowerShell 5.1 (Desktop edition)

    #>
    [CmdletBinding()]
    param()
    return $PSVersionTable.PSEdition -eq 'Desktop'
}
