function Test-WinUtilOfflineBlocked {
    <#
    .SYNOPSIS
        Stops an action that needs the internet when KaanUtil is offline, and says so.
    .DESCRIPTION
        Offline, winget and Chocolatey still started and waited for minutes, and the user was then
        shown only a code such as 0x8A15000F. This answers before anything starts.

        With -Offline the user asked for it, so the action is refused outright. Offline found by
        the startup probe is looked at again first (a laptop often starts before its Wi-Fi is up,
        and the flag would otherwise stay for the whole session): if the internet is reachable
        now, the flag is cleared and the action goes ahead.
    .PARAMETER Action
        What needs the internet, as the user would name it (shown in the message).
    .PARAMETER Quiet
        Log only, no message box (headless runs, batch steps).
    .OUTPUTS
        [bool] $true when the action must not run.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Action,
        [switch]$Quiet
    )

    if ($sync.Offline -ne $true) {
        return $false
    }

    # Looked at again at most every 30 s: the probe waits up to a second, and this can run on the
    # interface thread (the per-app install popup)
    $lastProbe = $sync.OfflineProbeAt
    $probeDue = -not ($lastProbe -is [datetime]) -or ([datetime]::Now - $lastProbe).TotalSeconds -ge 30
    if ($sync.OfflineSource -eq 'Probe' -and $probeDue -and (Get-Command -Name Test-KaanInternetConnection -ErrorAction SilentlyContinue)) {
        $reachable = $false
        try {
            $reachable = [bool](Test-KaanInternetConnection -TimeoutMilliseconds 1000)
        } catch {
            $reachable = $false
        }
        $sync.OfflineProbeAt = [datetime]::Now
        if ($reachable) {
            $sync.Offline = $false
            $sync.OfflineSource = $null
            Write-WinUtilLog -Level "INFO" -Component "Network" -Message "Internet baglantisi artik var; cevrimdisi kip kaldirildi ($Action)."
            return $false
        }
    }

    $reason = if ($sync.OfflineSource -eq 'Parameter') {
        "KaanUtil -Offline ile baslatildi."
    } else {
        "Internet baglantisi bulunamadi."
    }
    $message = "$Action icin internet gerekli. $reason Paket yoneticisi (winget, Chocolatey, Scoop) bu durumda indirme yapamaz.`n`nBaglantiyi kontrol edip yeniden deneyin."
    Write-WinUtilLog -Level "WARN" -Component "Network" -Message "$Action calistirilmadi: $reason"
    if (-not $Quiet -and (Test-WinUtilUIAlive)) {
        Show-WinUtilMessage -Message $message -Title "KaanUtil - Internet gerekli" -Button "OK" -Icon "Warning" | Out-Null
    }
    return $true
}
