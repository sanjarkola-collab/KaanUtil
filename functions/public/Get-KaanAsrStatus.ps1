function Get-KaanAsrStatus {
    <#
    .SYNOPSIS
        Queries active Attack Surface Reduction (ASR) rules and recent Defender block events.
    .DESCRIPTION
        Reads the 19 Microsoft ASR rule states (Block, Audit, Disabled) and inspects the
        Windows Defender Operational event log for Event IDs 1121 (Blocked) and 1122 (Audited).
    #>
    [CmdletBinding()]
    param(
        [int]$MaxEvents = 20
    )

    Write-KaanUiLog -Level "INFO" -Component "ASR" -Message "ASR kurallari ve Defender engelleme kayitlari taranıyor..."

    $report = [pscustomobject]@{
        TotalRulesConfigured = 0
        BlockModeCount = 0
        AuditModeCount = 0
        WarnModeCount  = 0
        DisabledCount  = 0
        RecentEvents   = @()
    }

    try {
        $pref = Get-MpPreference -ErrorAction SilentlyContinue
        if ($pref -and $pref.AttackSurfaceReductionRules_Ids) {
            $ids = @($pref.AttackSurfaceReductionRules_Ids)
            $actions = @($pref.AttackSurfaceReductionRules_Actions)
            $report.TotalRulesConfigured = $ids.Count

            for ($i = 0; $i -lt $ids.Count; $i++) {
                $act = if ($i -lt $actions.Count) { [int]$actions[$i] } else { 0 }
                if ($act -eq 1) { $report.BlockModeCount++ }
                elseif ($act -eq 2) { $report.AuditModeCount++ }
                elseif ($act -eq 6) { $report.WarnModeCount++ }
                else { $report.DisabledCount++ }
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "AsrStatus" -Message "ASR kural durumu Defender tercihlerinden okunamadi: $($_.Exception.Message)" }

    # Query Event Log
    try {
        $events = Get-WinEvent -FilterHashtable @{
            LogName = 'Microsoft-Windows-Windows Defender/Operational'
            Id = @(1121, 1122)
        } -MaxEvents $MaxEvents -ErrorAction SilentlyContinue

        if ($events) {
            $eventList = New-Object 'System.Collections.Generic.List[psobject]'
            foreach ($evt in $events) {
                $type = if ($evt.Id -eq 1121) { "Engellendi (Block)" } else { "Denetlendi (Audit)" }
                $eventList.Add([pscustomobject]@{
                    TimeCreated = $evt.TimeCreated
                    Id = $evt.Id
                    Type = $type
                    Message = ($evt.Message -replace '\s+', ' ')
                })
            }
            $report.RecentEvents = $eventList.ToArray()
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "AsrStatus" -Message "Defender operasyonel olay gunlugu okunamadi: $($_.Exception.Message)" }

    Write-KaanUiLog -Level "INFO" -Component "ASR" -Message "ASR Durumu: $($report.BlockModeCount) Engelleme, $($report.AuditModeCount) Denetim, $($report.WarnModeCount) Uyari, $($report.DisabledCount) Kapali, $($report.RecentEvents.Count) Son Olay."

    return $report
}