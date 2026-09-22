function Set-KaanHostsShield {
    <#
    .SYNOPSIS
        StevenBlack birlesik reklam/casus yazilim hosts kalkanini kurar veya kaldirir.
    .DESCRIPTION
        KaanUtil Hosts Shield yoneticisi.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet("Base", "FakeNews", "Gambling", "Porn", "Social", "Full")]
        [string]$Variant = "Base",
        [switch]$Undo,
        [switch]$DryRun
    )

    Install-KaanHostsShield -Variant $Variant -Undo:$Undo -DryRun:$DryRun
}
