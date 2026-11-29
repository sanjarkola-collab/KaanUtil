function Update-KaanInstalledAppBadges {
    <#
    .SYNOPSIS
        Sistemde kurulu olan uygulamalarin girdilerinde "Yuklu" rozetini gosterir.
    .DESCRIPTION
        YENILIK 3 - Canli Rozet Sistemi.

        Rozetler Initialize-InstallAppEntry tarafindan gizli olarak uretilir; bu
        fonksiyon yalnizca gorunurlugu ve surum bilgisini gunceller, listeyi
        YENIDEN CIZMEZ. 185 girdilik liste icin yeniden cizim gorunur bir donmaya
        yol aciyordu.

        Surum bilgisi bulunabildiginde rozetin ipucuna yazilir.
    .PARAMETER InstalledKeys
        Kurulu bulunan uygulama anahtarlari (orn. WPFInstallbrave).
    .PARAMETER Versions
        Istege bagli anahtar -> surum eslemesi.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$InstalledKeys,
        [hashtable]$Versions
    )

    if ($null -eq $sync) { return 0 }

    $installedSet = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]@($InstalledKeys), [StringComparer]::OrdinalIgnoreCase)

    $shown = 0
    $badgeKeys = @($sync.Keys | Where-Object { $_ -like 'KaanInstalledBadge_*' })
    foreach ($badgeKey in $badgeKeys) {
        $badge = $sync[$badgeKey]
        if ($null -eq $badge) { continue }

        $appKey = $badgeKey.Substring('KaanInstalledBadge_'.Length)
        $isInstalled = $installedSet.Contains($appKey)

        if ($isInstalled) {
            $badge.Visibility = "Visible"
            $version = $null
            if ($null -ne $Versions -and $Versions.ContainsKey($appKey)) { $version = [string]$Versions[$appKey] }
            if (-not [string]::IsNullOrWhiteSpace($version)) {
                $badge.ToolTip = "Kurulu surum: $version"
                if ($null -ne $badge.Child) { $badge.Child.Text = "Yuklu $version" }
            } else {
                $badge.ToolTip = "Bu uygulama sistemde kurulu."
                if ($null -ne $badge.Child) { $badge.Child.Text = "Yuklu" }
            }
            $shown++
        } else {
            $badge.Visibility = "Collapsed"
        }
    }

    Write-WinUtilLog -Component "Install" -Message "Yuklu rozeti guncellendi: $shown / $($badgeKeys.Count) girdi."
    return $shown
}


function Get-KaanInstalledAppVersions {
    <#
    .SYNOPSIS
        'winget list' ciktisindan applications.json anahtari -> surum eslemesi kurar.
    .DESCRIPTION
        SALT OKUNUR. Paket kimligi ile surumu ayni satirdan okur; boylece rozet
        yalnizca "kurulu" demekle kalmaz, hangi surumun kurulu oldugunu da soyler.
    .OUTPUTS
        [hashtable] anahtar -> surum
    #>
    [CmdletBinding()]
    param()

    $versions = @{}
    $wingetPath = Get-KaanTrustedWingetPath
    if (-not $wingetPath) {
        Write-WinUtilLog -Level "WARN" -Component "Install" -Message "Guvenilir winget bulunamadi; surum bilgisi okunamadi."
        return $versions
    }

    $originalEncoding = [Console]::OutputEncoding
    $lines = @()
    try {
        [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new()
        $lines = @(& $wingetPath list --accept-source-agreements --disable-interactivity 2>&1)
    } catch {
        Write-WinUtilLog -Level "WARN" -Component "Install" -Message "winget list calistirilamadi: $($_.Exception.Message)"
        return $versions
    } finally {
        [Console]::OutputEncoding = $originalEncoding
    }

    if ($null -eq $sync.configs.applicationsHashtable) { return $versions }

    foreach ($entry in $sync.configs.applicationsHashtable.GetEnumerator()) {
        $packageId = (([string]$entry.Value.winget -split ";")[-1] -replace "^msstore:", "").Trim()
        if ([string]::IsNullOrWhiteSpace($packageId) -or $packageId -eq "na") { continue }

        # Kimlik satirin ortasinda, en az iki bosluk ile cevrili gecer.
        $pattern = "^\s*(?<name>.+?)\s{2,}$([regex]::Escape($packageId))\s{2,}(?<version>\S+)"
        $match = [regex]::Match(($lines -join "`n"), $pattern, ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::Multiline -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
        if ($match.Success) {
            $versions[[string]$entry.Key] = $match.Groups['version'].Value
        }
    }

    return $versions
}
