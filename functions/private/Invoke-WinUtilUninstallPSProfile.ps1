function Invoke-WinUtilUninstallPSProfile {
    <#
    .SYNOPSIS
        Restores the PowerShell 7 profile the KaanUtil profile replaced
    .DESCRIPTION
        With a '<profile>.bak' from the install, that file is put back. Without one, the profile
        is removed only when it is the KaanUtil profile: the previous version deleted whatever
        $PROFILE held, so clicking "Kaldir" without ever installing erased the user's own profile.
    #>
    [CmdletBinding()]
    param (
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-WinUtilLog -Component "Feature" -Message "[DryRun] PowerShell 7 profil kaldırma simule edildi."
        return $true
    }

    $pwshPath = Get-WinUtilPowerShell7Path
    if (-not $pwshPath) {
        throw "PowerShell 7 is not installed, so there is no CTT profile to remove."
    }

    $profilePath = (& $pwshPath -NoProfile -NonInteractive -Command '$PROFILE' | Select-Object -First 1)
    if ([string]::IsNullOrWhiteSpace($profilePath)) {
        throw "Could not determine the PowerShell 7 profile path."
    }
    $profilePath = $profilePath.Trim()
    $backupPath = "$profilePath.bak"

    if (Test-Path $backupPath) {
        Move-Item -Path $backupPath -Destination $profilePath -Force
        Write-WinUtilLog -Component "Feature" -Message "Restored the profile that was in place before: $profilePath"
        return
    }

    if (Test-Path -LiteralPath $profilePath -PathType Leaf) {
        # KaanProfile.ps1 sets this guard on its first executable line.
        $isKaanProfile = [IO.File]::ReadAllText($profilePath).Contains('$global:KaanProfileLoaded')
        if (-not $isKaanProfile) {
            Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "PowerShell 7 profili KaanUtil profili degil ve yedek yok; dokunulmadi: $profilePath"
            return $false
        }
        Remove-Item -LiteralPath $profilePath -Force
        Write-WinUtilLog -Component "Feature" -Message "KaanUtil PowerShell profili kaldirildi: $profilePath"
        return
    }

    Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "No PowerShell 7 profile found at $profilePath, nothing to remove."
}
