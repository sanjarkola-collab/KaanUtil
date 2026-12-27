function New-KaanResult {
    <#
    .SYNOPSIS
        Creates a standardized KaanUtil operation result object conforming to the enterprise contract.
    .PARAMETER Success
        Indicates whether the operation completed successfully without critical errors.
    .PARAMETER Changed
        Indicates whether the operation actually modified system state (idempotency indicator).
    .PARAMETER Message
        Summary or descriptive output of the action performed.
    .PARAMETER RollbackAction
        ScriptBlock that can be executed to revert the changes made by this operation.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]
        [bool]$Success,

        [Parameter(Mandatory = $false)]
        [bool]$Changed = $false,

        [Parameter(Mandatory = $false)]
        [string]$Message = "",

        [Parameter(Mandatory = $false)]
        [scriptblock]$RollbackAction = $null
    )

    return [PSCustomObject]@{
        Success        = $Success
        Changed        = $Changed
        Message        = $Message
        RollbackAction = $RollbackAction
        TimestampUtc   = [datetime]::UtcNow.ToString("yyyy-MM-ddTHH:mm:ssZ")
    }
}
