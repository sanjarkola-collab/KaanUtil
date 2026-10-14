function Test-KaanStateFileUsable {
    <#
    .SYNOPSIS
        Whether an undo record may be read: it is absent, or its owner is trusted.
    .DESCRIPTION
        The undos replay these records with admin rights (registry paths and values, adapter
        keywords, Defender settings). ProgramData lets a standard user create files in a folder
        made with New-Item, so a record planted before the first run was merged as "the original"
        and restored later. A record whose owner is not trusted is neither read, rewritten nor
        deleted; the caller stops and the file is named in the log.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Component = "State"
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $true }
    if (Test-KaanTrustedStateFile -Path $Path) { return $true }
    Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Geri alma kaydinin sahibi guvenilir degil; kullanilmadi, degistirilmedi: $Path"
    return $false
}

function Initialize-KaanStateDirectory {
    <#
    .SYNOPSIS
        Creates the folder of an undo record hardened, so only SYSTEM and Administrators can write.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Component = "State"
    )

    return [bool](Set-KaanSecureDirectory -Path (Split-Path -Parent $Path) -Component $Component)
}
