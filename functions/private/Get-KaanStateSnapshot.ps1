function Get-KaanStateSnapshot {
    <#
    .SYNOPSIS
        Sistem ayarlarının mevcut durumunu JSON snapshot olarak atomik yedekler.
    #>
    [CmdletBinding()]
    param(
        [string]$Tag = "State"
    )

    try {
        $snapshotDir = "$env:ProgramData\KaanToolbox\snapshots"
        if (-not (Test-Path $snapshotDir)) {
            New-Item -Path $snapshotDir -ItemType Directory -Force | Out-Null
        }

        $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
        $filePath = Join-Path $snapshotDir "Kaan_Snapshot_${Tag}_${timestamp}.json"

        $snapshotData = [ordered]@{
            Timestamp = (Get-Date).ToString("o")
            Tag       = $Tag
            Computer  = $env:COMPUTERNAME
            User      = $env:USERNAME
            OS        = [System.Environment]::OSVersion.VersionString
        }

        $json = $snapshotData | ConvertTo-Json -Depth 8
        [System.IO.File]::WriteAllText($filePath, $json, [System.Text.Encoding]::UTF8)

        Write-KaanUiLog -Level "INFO" -Component "State" -Message "Sistem durum yedeği kaydedildi: $filePath"
        return $filePath
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "State" -Message "Durum yedeği alınamadı: $($_.Exception.Message)"
        return $null
    }
}
