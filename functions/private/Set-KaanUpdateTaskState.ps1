function Get-KaanUpdateTaskStatePath {
    <#
    .SYNOPSIS
        Guncelleme zamanlanmis gorev durum kaydinin yolunu dondurur.
    #>
    return Join-Path "$env:ProgramData\KaanToolbox\state" "update-scheduled-tasks.json"
}

function Save-KaanUpdateTaskState {
    <#
    .SYNOPSIS
        Guncelleme gorevlerinin DEGISTIRILMEDEN ONCEKI etkin/devre disi durumunu kaydeder.
    .DESCRIPTION
        Guncelleme profilleri joker yollardaki TUM gorevleri kosulsuz
        Enable-ScheduledTask'a veriyordu. Bu bir GERI DONUS DEGILDI, tek yonlu bir
        genisletmeydi: Windows'un VARSAYILAN OLARAK DEVRE DISI gonderdigi gorevler
        (ornegin bazi UpdateOrchestrator bakim gorevleri) de aciliyordu ve bir daha
        asla kapanmiyordu.

        Bu fonksiyon degisiklikten once gercek durumu kaydeder; Restore tarafi
        yalnizca GERCEKTEN etkin olanlari geri acar.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$TaskPaths,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-WinUtilLog -Component "Updates" -Message "[DryRun] Zamanlanmis gorev durumu kaydedilecek."
        return $true
    }

    try {
        $statePath = Get-KaanUpdateTaskStatePath
        # First record wins: running "Devre disi" twice recorded every task as Disabled, and the
        # default profile then enabled none of them. A record not owned by a trusted account is refused.
        if (-not (Test-KaanStateFileUsable -Path $statePath -Component "Updates")) { return $false }
        if (Test-Path -LiteralPath $statePath -PathType Leaf) {
            Write-WinUtilLog -Component "Updates" -Message "Zamanlanmis gorevlerin ilk kaydedilen durumu korunuyor."
            return $true
        }

        $entries = [System.Collections.Generic.List[object]]::new()
        foreach ($taskPath in $TaskPaths) {
            foreach ($task in @(Get-ScheduledTask -TaskPath $taskPath -ErrorAction SilentlyContinue)) {
                $entries.Add([ordered]@{
                    TaskPath = [string]$task.TaskPath
                    TaskName = [string]$task.TaskName
                    State    = [string]$task.State
                })
            }
        }

        if ($entries.Count -eq 0) {
            Write-WinUtilLog -Component "Updates" -Message "Kaydedilecek zamanlanmis gorev bulunamadi; kayit yazilmadi."
            return $true
        }

        if (-not (Initialize-KaanStateDirectory -Path $statePath -Component "Updates")) {
            throw "Gorev durumu klasoru guvenli sekilde hazirlanamadi."
        }

        # PS 5.1 ConvertTo-Json, icinde OrderedDictionary olan bir List[object]'i
        # SERILESTIREMEZ ("Bagimsiz degisken turleri eslesmiyor"); duz dizi verilir. ToArray():
        # Windows PowerShell 5.1.26100'de New-Object ile kurulan bir List[object] uzerinde @() de ayni hatayi verir.
        $payload = [ordered]@{
            SavedAtUtc = (Get-Date).ToUniversalTime().ToString("o")
            Tasks      = $entries.ToArray()
        }
        $payload | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $statePath -Encoding UTF8 -ErrorAction Stop
        Write-WinUtilLog -Component "Updates" -Message "$($entries.Count) zamanlanmis gorevin onceki durumu kaydedildi."
        return $true
    } catch {
        Write-WinUtilLog -Component "Updates" -Message "Zamanlanmis gorev durumu kaydedilemedi: $($_.Exception.Message)"
        return $false
    }
}

function Restore-KaanUpdateTaskState {
    <#
    .SYNOPSIS
        Kaydedilmis gorev durumuna gore YALNIZCA daha once etkin olanlari yeniden acar.
    .DESCRIPTION
        Kayit YOKSA (kullanici 'Devre disi' profilini hic calistirmamis olabilir)
        kosulsuz toplu acma YAPILMAZ; bunun yerine durum bildirilir. Bilinmeyen bir
        onceki duruma "hepsini ac" diye karar vermek, Windows'un kasitli olarak
        kapali biraktigi gorevleri aciyordu.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$TaskPaths,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $statePath = Get-KaanUpdateTaskStatePath

    if (-not (Test-Path -LiteralPath $statePath)) {
        Write-WinUtilLog -Component "Updates" -Message "Zamanlanmis gorev durum kaydi yok; gorevlere DOKUNULMADI (onceki durum bilinmiyor, toplu acma Windows'un kapali biraktigi gorevleri de acardi)."
        return $true
    }

    # The record names tasks an elevated Enable-ScheduledTask turns on
    if (-not (Test-KaanStateFileUsable -Path $statePath -Component "Updates")) { return $false }

    if ($isDryRun) {
        Write-WinUtilLog -Component "Updates" -Message "[DryRun] Kaydedilmis zamanlanmis gorev durumu geri yuklenecek."
        return $true
    }

    try {
        $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $restored = 0
        $leftAlone = 0
        $failedTasks = 0

        $filterPatterns = @($TaskPaths | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        $remainingEntries = [System.Collections.Generic.List[object]]::new()
        foreach ($entry in @($state.Tasks)) {
            if ($filterPatterns.Count -gt 0) {
                $fullTask = ($entry.TaskPath.TrimEnd('\') + '\' + $entry.TaskName)
                $matchedPath = $false
                foreach ($pattern in $filterPatterns) {
                    if ($fullTask -like $pattern -or $entry.TaskPath -like $pattern) {
                        $matchedPath = $true
                        break
                    }
                }
                if (-not $matchedPath) {
                    $remainingEntries.Add($entry)
                    continue
                }
            }
            # Yalnizca ONCEDEN ETKIN olanlar geri acilir. 'Disabled' kaydedilmis
            # bir gorev Windows'un kasitli tercihidir; ona dokunulmaz.
            if ([string]$entry.State -ne 'Ready' -and [string]$entry.State -ne 'Running') {
                $leftAlone++
                continue
            }
            try {
                Enable-ScheduledTask -TaskPath $entry.TaskPath -TaskName $entry.TaskName -ErrorAction Stop | Out-Null
                $restored++
            } catch {
                $failedTasks++
                $remainingEntries.Add($entry)
                Write-WinUtilLog -Level "ERROR" -Component "Updates" -Message "Gorev yeniden etkinlestirilemedi $($entry.TaskPath)$($entry.TaskName): $($_.Exception.Message)"
            }
        }

        Write-WinUtilLog -Component "Updates" -Message "Zamanlanmis gorevler geri yuklendi: $restored etkinlestirildi, $leftAlone dokunulmadi (zaten devre disiydi)."
        # The record is kept while a task could not be enabled or unrestored subset entries remain
        if ($failedTasks -gt 0) { return $false }
        if ($remainingEntries.Count -gt 0) {
            $updatedJson = ([pscustomobject]@{ SavedAt = (Get-Date).ToString('o'); Tasks = $remainingEntries.ToArray() } | ConvertTo-Json -Depth 5)
            $tmpState = "$statePath.$([guid]::NewGuid().ToString('N')).tmp"
            try {
                [IO.File]::WriteAllText($tmpState, $updatedJson, [Text.UTF8Encoding]::new($false))
                if ([IO.File]::Exists($statePath)) { [IO.File]::Replace($tmpState, $statePath, [NullString]::Value) } else { [IO.File]::Move($tmpState, $statePath) }
            } finally {
                if ([IO.File]::Exists($tmpState)) { [IO.File]::Delete($tmpState) }
            }
            return $true
        }
        Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue
        return $true
    } catch {
        Write-WinUtilLog -Component "Updates" -Message "Zamanlanmis gorev durumu geri yuklenemedi: $($_.Exception.Message)"
        return $false
    }
}
function Set-KaanUpdateTaskState {
    <#
    .SYNOPSIS
        Primary entrypoint and coordinator for Windows Update scheduled task state persistence and restoration.
    .DESCRIPTION
        Saves or restores the pre-change enabled/disabled states of scheduled tasks under
        specified task paths (e.g. \Microsoft\Windows\InstallService\*, \Microsoft\Windows\WindowsUpdate\*).
        Ensures that tasks originally disabled by Windows are not inadvertently enabled during rollback.
        Delegates to Save-KaanUpdateTaskState and Restore-KaanUpdateTaskState.
    .PARAMETER TaskPaths
        Array of scheduled task folder paths or wildcard task paths to manage.
    .PARAMETER Action
        Operation to execute: 'Save', 'Restore', or 'Path'. Default is determined by parameters:
        'Restore' if -Restore/-Undo is passed, otherwise 'Save'.
    .PARAMETER Restore
        Switch indicating state restoration (re-enabling only originally active tasks) rather than capture.
    .PARAMETER Undo
        Alias for -Restore.
    .PARAMETER DryRun
        Simulates saving or restoring task state without modifying tasks or disk files.
    .OUTPUTS
        [bool] $true if the operation succeeded, $false otherwise.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Position = 0)]
        [string[]]$TaskPaths = @(
            '\Microsoft\Windows\InstallService\*',
            '\Microsoft\Windows\UpdateOrchestrator\*',
            '\Microsoft\Windows\WindowsUpdate\*',
            '\Microsoft\Windows\WaaSMedic\*'
        ),

        [ValidateSet('Save', 'Restore', 'Path')]
        [string]$Action,

        [switch]$Restore,
        [switch]$Undo,
        [switch]$DryRun
    )

    if ($Action -eq 'Path') {
        return (Get-KaanUpdateTaskStatePath)
    }

    $isRestore = $Restore -or $Undo -or ($Action -eq 'Restore')
    if ($isRestore) {
        return (Restore-KaanUpdateTaskState -TaskPaths $TaskPaths -DryRun:$DryRun)
    }

    return (Save-KaanUpdateTaskState -TaskPaths $TaskPaths -DryRun:$DryRun)
}
