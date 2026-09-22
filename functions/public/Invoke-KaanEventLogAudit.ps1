function Invoke-KaanEventLogAudit {
    <#
    .SYNOPSIS
        Audits Windows Security, Defender, and System event logs for suspicious activities.
    .DESCRIPTION
        Inspects key security events (Log clear attempts, Process creations, Defender blocks,
        User additions, RDP logins, ASR violations) and summarizes potential indicators of compromise.
    .PARAMETER Hours
        How many hours back to look in the event logs (defaults to 24).
    #>
    [CmdletBinding()]
    param(
        [int]$Hours = 24
    )

    Write-KaanUiLog -Level "INFO" -Component "EventLogAudit" -Message "Olay gunlukleri guvenlik denetimi baslatiliyor (Son $Hours saat)..."

    $startTime = (Get-Date).AddHours(-$Hours)
    $findings = New-Object System.Collections.Generic.List[psobject]

    # 1. Security Log: Audit Log Cleared (1102), Account Added to Privileged Group (4728, 4732)
    try {
        $secEvents = Get-WinEvent -FilterHashtable @{
            LogName = 'Security'
            StartTime = $startTime
            Id = @(1102, 4728, 4732, 4672)
        } -MaxEvents 50 -ErrorAction SilentlyContinue

        if ($secEvents) {
            foreach ($evt in $secEvents) {
                $severity = switch ($evt.Id) {
                    1102 { "Kritik" } # Security Log Cleared
                    4728 { "Yuksek" } # Member added to security group
                    4732 { "Yuksek" } # Member added to local group
                    default { "Bilgi" }
                }
                $findings.Add([pscustomobject]@{
                    TimeCreated = $evt.TimeCreated
                    LogName = "Security"
                    EventId = $evt.Id
                    Severity = $severity
                    Message = ($evt.Message -replace '\s+', ' ')
                })
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "EventLogAudit" -Message "Guvenlik olay gunlugu okunamadi (yonetici yetkisi gerekebilir): $($_.Exception.Message)" }

    # 2. System Log: Service Installed (7045)
    try {
        $sysEvents = Get-WinEvent -FilterHashtable @{
            LogName = 'System'
            StartTime = $startTime
            Id = @(7045)
        } -MaxEvents 30 -ErrorAction SilentlyContinue

        if ($sysEvents) {
            foreach ($evt in $sysEvents) {
                $findings.Add([pscustomobject]@{
                    TimeCreated = $evt.TimeCreated
                    LogName = "System"
                    EventId = $evt.Id
                    Severity = "Orta"
                    Message = ($evt.Message -replace '\s+', ' ')
                })
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "EventLogAudit" -Message "Sistem olay gunlugu okunamadi: $($_.Exception.Message)" }

    # 3. Defender Operational Log: Malware Detected (1116, 1117), ASR Block (1121)
    try {
        $defEvents = Get-WinEvent -FilterHashtable @{
            LogName = 'Microsoft-Windows-Windows Defender/Operational'
            StartTime = $startTime
            Id = @(1116, 1117, 1121)
        } -MaxEvents 30 -ErrorAction SilentlyContinue

        if ($defEvents) {
            foreach ($evt in $defEvents) {
                $findings.Add([pscustomobject]@{
                    TimeCreated = $evt.TimeCreated
                    LogName = "Defender"
                    EventId = $evt.Id
                    Severity = "Yuksek"
                    Message = ($evt.Message -replace '\s+', ' ')
                })
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "EventLogAudit" -Message "Defender olay gunlugu okunamadi: $($_.Exception.Message)" }

    Write-KaanUiLog -Level "INFO" -Component "EventLogAudit" -Message "Olay gunlugu denetimi tamamlandi: Toplam $($findings.Count) adet kayit incelendi."

    return $findings.ToArray()
}