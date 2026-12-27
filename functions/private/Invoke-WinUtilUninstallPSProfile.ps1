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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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
    $profilePath = ([string]$profilePath).Trim()

    $targetProfiles = @($profilePath)
    $ps5Path = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'
    if ($targetProfiles -notcontains $ps5Path) {
        $targetProfiles += $ps5Path
    }

    $handledAny = $false
    foreach ($target in $targetProfiles) {
        $backupPath = "$target.bak"
        if (Test-Path -LiteralPath $backupPath -PathType Leaf) {
            Move-Item -LiteralPath $backupPath -Destination $target -Force
            Write-WinUtilLog -Component "Feature" -Message "Restored the profile that was in place before: $target"
            $handledAny = $true
            continue
        }

        if (Test-Path -LiteralPath $target -PathType Leaf) {
            # KaanProfile.ps1 sets this guard on its first executable line.
            $isKaanProfile = [IO.File]::ReadAllText($target).Contains('$global:KaanProfileLoaded')
            if (-not $isKaanProfile) {
                Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "PowerShell profili KaanUtil profili degil ve yedek yok; dokunulmadi: $target"
                continue
            }
            Remove-Item -LiteralPath $target -Force
            Write-WinUtilLog -Component "Feature" -Message "KaanUtil PowerShell profili kaldirildi: $target"
            $handledAny = $true
        }
    }

    if (-not $handledAny) {
        Write-WinUtilLog -Level "WARN" -Component "Feature" -Message "No KaanUtil PowerShell profile found at $($targetProfiles -join ', '), nothing to remove."
        return $false
    }
}
