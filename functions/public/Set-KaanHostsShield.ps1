function Set-KaanHostsShield {
    <#
    .SYNOPSIS
        StevenBlack birlesik reklam/casus yazilim hosts kalkanini kurar veya kaldirir.
    .DESCRIPTION
        KaanUtil Hosts Shield yoneticisi.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [ValidateSet("Base", "FakeNews", "Gambling", "Porn", "Social", "Full")]
        [string]$Variant = "Base",
        [switch]$Undo,
        [switch]$DryRun
    )

    Install-KaanHostsShield -Variant $Variant -Undo:$Undo -DryRun:$DryRun
}
