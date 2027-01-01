function Invoke-WPFRestoreTweakBackup {
    <#
    .SYNOPSIS
        Restores the registry values and service startup types saved before the last tweak run.

    .DESCRIPTION
        One-click rollback for the Tweaks tab: asks once, then restores the newest
        TweakBackup_*.json (SHA-256 verified) as a job. A damaged or edited backup is refused.
    #>
    [CmdletBinding()]
    param()

    $candidateDirs = [System.Collections.Generic.List[string]]::new()
    $unifiedDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        $sysLocal = [Environment]::GetFolderPath('LocalApplicationData')
        if (($env:LocalAppData -like '*TestDrive*') -or (-not [string]::IsNullOrWhiteSpace($sysLocal) -and $env:LocalAppData.TrimEnd('\') -ne $sysLocal.TrimEnd('\'))) {
            Join-Path $env:LocalAppData 'winutil\backups'
        } else {
            Join-Path $env:ProgramData 'KaanToolbox\backups'
        }
    } else {
        Join-Path $env:ProgramData 'KaanToolbox\backups'
    }
    if (-not [string]::IsNullOrWhiteSpace($unifiedDir)) { $candidateDirs.Add($unifiedDir) }

    $legacyDir = if (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanLegacyBackupRoot
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData 'winutil\backups'
    } else {
        $null
    }
    if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and -not ($candidateDirs -contains $legacyDir)) {
        $candidateDirs.Add($legacyDir)
    }
    if (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        $envLegacyDir = Join-Path $env:LocalAppData 'winutil\backups'
        if (-not ($candidateDirs -contains $envLegacyDir)) {
            $candidateDirs.Add($envLegacyDir)
        }
    }

    $hasTrustCheck = [bool](Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue)
    $latest = $null
    foreach ($dirCandidate in $candidateDirs) {
        if (-not (Test-Path -LiteralPath $dirCandidate -PathType Container)) { continue }
        try {
            if ([bool]((Get-Item -LiteralPath $dirCandidate -Force -ErrorAction Stop).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                continue
            }
        } catch {
            continue
        }
        $candidates = @(Get-ChildItem -LiteralPath $dirCandidate -Filter 'TweakBackup_*.json' -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTimeUtc -Descending)
        foreach ($cand in $candidates) {
            if ([bool]($cand.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { continue }
            if ($hasTrustCheck -and -not (Test-KaanTrustedStateFile -Path $cand.FullName)) { continue }
            $latest = $cand
            break
        }
        if ($null -ne $latest) { break }
    }

    if ($null -eq $latest) {
        Show-WinUtilMessage -Message "Geri yuklenecek bir ayar yedegi bulunamadi. Yedek, 'Tweakleri Uygula' ile ilk degisiklikten once otomatik alinir." -Title "KaanUtil - Yedegi Geri Yukle" -Button "OK" -Icon "Information" | Out-Null
        return
    }

    $answer = Show-WinUtilMessage -Message "Son yedek geri yuklenecek:`n`n$($latest.Name)`n($($latest.LastWriteTime))`n`nBu yedekten sonra yapilan kayit defteri ve servis degisiklikleri geri alinir. Devam edilsin mi?" -Title "KaanUtil - Yedegi Geri Yukle" -Button "YesNo" -Icon "Warning"
    if ($answer -ne "Yes") { return }

    Start-WinUtilJob -Name "Restore tweak backup" -Description "Restoring tweak backup" -Parameters @{
        BackupPath = $latest.FullName
    } -ScriptBlock {
        param($BackupPath)

        Step-WinUtilJob -Status "Yedek dogrulaniyor ve geri yukleniyor..." -Percent 20
        $result = Restore-KaanTweakBackup -BackupPath $BackupPath
        Step-WinUtilJob -Status "Geri yukleme tamamlandi" -Percent 100

        $restoredTasks = if ($null -ne $result.PSObject.Properties['RestoredTasks']) { [int]$result.RestoredTasks } else { 0 }
        $restoredOther = if ($null -ne $result.PSObject.Properties['RestoredOther']) { [int]$result.RestoredOther } else { 0 }
        Write-WinUtilLog -Component "Backup" -Message "Restore: Registry=$($result.RestoredRegistry), Services=$($result.RestoredServices), Tasks=$restoredTasks, Other=$restoredOther, Errors=$(@($result.Errors).Count)"
        foreach ($restoreError in @($result.Errors)) {
            Write-WinUtilLog -Level "ERROR" -Component "Backup" -Message $restoreError
        }
        if (-not $result.Success) {
            throw "Yedek tamamen geri yuklenemedi ($(@($result.Errors).Count) hata)."
        }
    }
}
