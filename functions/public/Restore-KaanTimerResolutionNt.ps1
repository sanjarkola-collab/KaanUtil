function Restore-KaanTimerResolutionNt {
    <#
    .SYNOPSIS
        Windows NT Timer cozunurlugunu varsayilana dondurur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    return (Set-KaanTimerResolutionNt -SetResolution:$false -DryRun:$isDryRun)
}