function Test-KaanDryRunBlocked {
    <#
    .SYNOPSIS
        In DryRun, says what an action would have done and returns $true; otherwise $false.

    .DESCRIPTION
        For the workflows inherited from upstream WinUtil that have no DryRun of their own:
        installs and upgrades, tweaks and toggles, update profiles, AppX, the power plan and
        the Win11 ISO writers. With the DryRun switch on they used to change the machine
        regardless, while the window promised that nothing would change. The caller returns
        when this is $true.

    .PARAMETER Action
        What would have run, in the words the user saw (a button caption, a tweak key).

    .PARAMETER Detail
        What it would have changed, for example the selection.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Action,

        [string]$Detail
    )

    if (-not ($null -ne $sync -and $sync.DryRun -eq $true)) {
        return $false
    }

    $text = "[DryRun] '$Action' calistirilmadi; sistem degistirilmedi."
    if (-not [string]::IsNullOrWhiteSpace($Detail)) {
        $text += " Plan: $Detail"
    }
    Write-WinUtilLog -Component "DryRun" -Message $text
    return $true
}
