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

        foreach ($entry in @($state.Tasks)) {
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
                Write-WinUtilLog -Level "ERROR" -Component "Updates" -Message "Gorev yeniden etkinlestirilemedi $($entry.TaskPath)$($entry.TaskName): $($_.Exception.Message)"
            }
        }

        Write-WinUtilLog -Component "Updates" -Message "Zamanlanmis gorevler geri yuklendi: $restored etkinlestirildi, $leftAlone dokunulmadi (zaten devre disiydi)."
        # The record is kept while a task could not be enabled, so a later run can still do it
        if ($failedTasks -gt 0) { return $false }
        Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue
        return $true
    } catch {
        Write-WinUtilLog -Component "Updates" -Message "Zamanlanmis gorev durumu geri yuklenemedi: $($_.Exception.Message)"
        return $false
    }
}
