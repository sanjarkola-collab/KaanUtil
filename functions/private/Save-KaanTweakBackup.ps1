if ($PSScriptRoot -and [string]::Equals((Split-Path -Leaf $PSScriptRoot), 'private', [System.StringComparison]::OrdinalIgnoreCase)) {
    foreach ($bkHelper in @('ConvertTo-KaanRegExportContent.ps1', 'KaanRevertTransaction.ps1')) {
        $bkPath = Join-Path $PSScriptRoot $bkHelper
        if (Test-Path -LiteralPath $bkPath -PathType Leaf) { . $bkPath }
    }
}

function Save-KaanTweakBackup {
    <#
    .SYNOPSIS
        Captures live Registry values, Service startup types, ScheduledTasks, and explicit revert steps before applying tweaks.
    .DESCRIPTION
        Records current live values (with OriginalKind, Existed, and '__ABSENT__' when absent)
        into a SHA-256 integrity-protected v2 JSON ledger (with LIFO Steps[] ordering) and companion .reg export.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Position = 0)]
        [string[]]$TweakKeys = @(),

        [string]$BackupDir = "",

        [object[]]$Steps = @(),

        [switch]$CreateRestorePoint,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    $resolvedBackupDir = Resolve-KaanTweakBackupDir -BackupDir $BackupDir

    $tweaksConfig = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks) {
        $sync.configs.tweaks
    } else {
        $null
    }
    $crysisConfig = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.crysistweaks) {
        $sync.configs.crysistweaks
    } else {
        $null
    }
    $kaanConfig = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.crysisconfig) {
        $sync.configs.crysisconfig
    } else {
        $null
    }

    $explicitSteps = @($Steps | Where-Object { $null -ne $_ })
    if ($null -eq $tweaksConfig -and $null -eq $crysisConfig -and $null -eq $kaanConfig -and $explicitSteps.Count -eq 0) {
        return [PSCustomObject]@{
            Success       = $false
            Path          = $null
            RegExportPath = $null
            Sha256        = $null
            EntryCount    = 0
            DryRun        = [bool]$isDryRun
        }
    }

    $stepList = [System.Collections.Generic.List[object]]::new()
    $registrySnapshots = [System.Collections.Generic.List[object]]::new()
    $serviceSnapshots = [System.Collections.Generic.List[object]]::new()
    $taskSnapshots = [System.Collections.Generic.List[object]]::new()
    $seenReg = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenSvc = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenTask = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    $resolveKeys = {
        param([string]$KeyId)
        if (Get-Command -Name 'Resolve-KaanTweakId' -ErrorAction SilentlyContinue) {
            $r = @(Resolve-KaanTweakId -TweakId $KeyId | Where-Object { $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string]$_.Key) } | ForEach-Object { [string]$_.Key })
            if ($r.Count -gt 0) { return $r }
        }
        return @($KeyId)
    }

    $expandedKeys = [System.Collections.Generic.List[string]]::new()
    foreach ($rk in @($TweakKeys)) {
        if ([string]::IsNullOrWhiteSpace($rk)) { continue }
        foreach ($ek in @(& $resolveKeys $rk)) {
            if (-not [string]::IsNullOrWhiteSpace($ek)) { $expandedKeys.Add($ek) }
        }
    }

    foreach ($key in $expandedKeys) {
        $entry = $null
        if ($null -ne $tweaksConfig) {
            $tweakProp = $tweaksConfig.PSObject.Properties[$key]
            if ($null -ne $tweakProp) { $entry = $tweakProp.Value }
        }
        if ($null -eq $entry -and $null -ne $crysisConfig) {
            $crysisProp = $crysisConfig.PSObject.Properties[$key]
            if ($null -ne $crysisProp) { $entry = $crysisProp.Value }
        }
        if ($null -eq $entry -and $null -ne $kaanConfig) {
            $kaanProp = $kaanConfig.PSObject.Properties[$key]
            if ($null -ne $kaanProp) { $entry = $kaanProp.Value }
        }
        if ($null -eq $entry) { continue }

        $entryRegs = if ($entry.PSObject.Properties['registry']) { @($entry.registry) } else { @() }
        foreach ($reg in $entryRegs) {
            if ($null -eq $reg -or [string]::IsNullOrWhiteSpace([string]$reg.Path) -or [string]::IsNullOrWhiteSpace([string]$reg.Name)) {
                continue
            }
            $regId = "$($reg.Path)|$($reg.Name)"
            if (-not $seenReg.Add($regId)) { continue }

            $declaredType = if ($reg.Type) { [string]$reg.Type } else { 'DWord' }
            $snap = Get-KaanLiveRegistrySnapshot -Path ([string]$reg.Path) -Name ([string]$reg.Name) -DeclaredType $declaredType

            $stepObj = [pscustomobject]@{
                Index             = $stepList.Count
                TweakKey          = $key
                Type              = 'Registry'
                Target            = "$($snap.Path)\$($snap.Name)"
                Path              = $snap.Path
                Name              = $snap.Name
                OriginalValue     = $snap.OriginalValue
                OriginalKind      = $snap.OriginalKind
                Existed           = $snap.Existed
                OriginalStartType = $null
                OriginalState     = $null
            }
            $stepList.Add($stepObj)
            $registrySnapshots.Add([pscustomobject]@{
                TweakKey     = $key
                Path         = $snap.Path
                Name         = $snap.Name
                Type         = $snap.OriginalKind
                OriginalKind = $snap.OriginalKind
                Existed      = $snap.Existed
                Value        = $snap.OriginalValue
            })
        }

        $entrySvcs = if ($entry.PSObject.Properties['service']) { @($entry.service) } else { @() }
        foreach ($svc in $entrySvcs) {
            if ($null -eq $svc -or [string]::IsNullOrWhiteSpace([string]$svc.Name)) { continue }
            $svcName = [string]$svc.Name
            if (-not $seenSvc.Add($svcName)) { continue }

            $currentStartType = $null
            $svcExisted = $false
            try {
                $svcObj = Get-Service -Name $svcName -ErrorAction SilentlyContinue
                if ($null -ne $svcObj) {
                    $svcExisted = $true
                    $currentStartType = [string]$svcObj.StartType
                    if (($PSVersionTable.PSVersion.Major -lt 7) -and ($currentStartType -eq 'Automatic')) {
                        $svcReg = "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName"
                        if (Test-Path -LiteralPath $svcReg) {
                            $delayedProp = Get-ItemProperty -LiteralPath $svcReg -Name 'DelayedAutoStart' -ErrorAction SilentlyContinue
                            if ($null -ne $delayedProp -and [int]$delayedProp.DelayedAutoStart -eq 1) {
                                $currentStartType = 'AutomaticDelayedStart'
                            }
                        }
                    }
                }
            } catch {
                $currentStartType = $null
            }

            $stepObj = [pscustomobject]@{
                Index             = $stepList.Count
                TweakKey          = $key
                Type              = 'Service'
                Target            = $svcName
                Path              = $null
                Name              = $svcName
                OriginalValue     = $currentStartType
                OriginalKind      = $null
                Existed           = $svcExisted
                OriginalStartType = $currentStartType
                OriginalState     = $null
            }
            $stepList.Add($stepObj)
            $serviceSnapshots.Add([pscustomobject]@{
                TweakKey  = $key
                Name      = $svcName
                StartType = $currentStartType
            })
        }

        $entryTasks = if ($entry.PSObject.Properties['ScheduledTask']) { @($entry.ScheduledTask) } else { @() }
        foreach ($taskItem in $entryTasks) {
            if ($null -eq $taskItem -or [string]::IsNullOrWhiteSpace([string]$taskItem.Name)) { continue }
            $taskFull = [string]$taskItem.Name
            if (-not $seenTask.Add($taskFull)) { continue }

            $taskState = $null
            $taskExisted = $false
            $taskName = Split-Path $taskFull -Leaf
            $taskPath = Split-Path $taskFull -Parent
            if ([string]::IsNullOrWhiteSpace($taskPath)) { $taskPath = "\" }
            if (-not $taskPath.EndsWith("\")) { $taskPath += "\" }
            try {
                if (Get-Command -Name 'Get-ScheduledTask' -ErrorAction SilentlyContinue) {
                    $taskObj = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue
                    if ($null -ne $taskObj) {
                        $taskExisted = $true
                        $taskState = [string]$taskObj.State
                    }
                }
            } catch {
                $taskState = $null
            }

            $stepObj = [pscustomobject]@{
                Index             = $stepList.Count
                TweakKey          = $key
                Type              = 'ScheduledTask'
                Target            = $taskFull
                Path              = $taskPath
                Name              = $taskName
                OriginalValue     = $taskState
                OriginalKind      = $null
                Existed           = $taskExisted
                OriginalStartType = $null
                OriginalState     = $taskState
            }
            $stepList.Add($stepObj)
            $taskSnapshots.Add([pscustomobject]@{
                TweakKey = $key
                Path     = $taskPath
                Name     = $taskName
                State    = $taskState
            })
        }
    }

    foreach ($ext in $explicitSteps) {
        $extType = if ($ext.PSObject.Properties['Type'] -and -not [string]::IsNullOrWhiteSpace([string]$ext.Type)) { [string]$ext.Type } else { 'Registry' }
        $extKey = if ($ext.PSObject.Properties['TweakKey']) { [string]$ext.TweakKey } else { '' }
        $extPath = if ($ext.PSObject.Properties['Path']) { [string]$ext.Path } else { '' }
        $extName = if ($ext.PSObject.Properties['Name']) { [string]$ext.Name } else { '' }
        $extTarget = if ($ext.PSObject.Properties['Target'] -and -not [string]::IsNullOrWhiteSpace([string]$ext.Target)) {
            [string]$ext.Target
        } elseif ($extType -eq 'Registry' -and -not [string]::IsNullOrWhiteSpace($extPath)) {
            "$extPath\$extName"
        } else {
            $extName
        }

        if ($extType -eq 'Registry') {
            $regId = "$extPath|$extName"
            if (-not $seenReg.Add($regId)) { continue }
        } elseif ($extType -eq 'Service') {
            if (-not $seenSvc.Add($extName)) { continue }
        } elseif ($extType -eq 'ScheduledTask') {
            $taskDedupKey = if (-not [string]::IsNullOrWhiteSpace($extTarget)) { $extTarget } else { "$extPath$extName" }
            if (-not $seenTask.Add($taskDedupKey)) { continue }
        }

        $extOrigVal = if ($ext.PSObject.Properties['OriginalValue']) { $ext.OriginalValue } elseif ($ext.PSObject.Properties['Value']) { $ext.Value } else { $null }
        $extOrigKind = if ($ext.PSObject.Properties['OriginalKind'] -and -not [string]::IsNullOrWhiteSpace([string]$ext.OriginalKind)) {
            [string]$ext.OriginalKind
        } elseif ($ext.PSObject.Properties['Type'] -and $extType -eq 'Registry') {
            if ($extOrigVal -is [string[]]) { 'MultiString' }
            elseif ($extOrigVal -is [byte[]]) { 'Binary' }
            elseif ($extOrigVal -is [int64] -or $extOrigVal -is [uint64]) { 'QWord' }
            elseif ($extOrigVal -is [string] -and $extOrigVal -ne '__ABSENT__') { 'String' }
            else { 'DWord' }
        } else {
            $null
        }
        $extExisted = if ($ext.PSObject.Properties['Existed'] -and $null -ne $ext.Existed) {
            [bool]$ext.Existed
        } else {
            ([string]$extOrigVal -ne '__ABSENT__')
        }
        $extStartType = if ($ext.PSObject.Properties['OriginalStartType']) { [string]$ext.OriginalStartType } elseif ($ext.PSObject.Properties['StartType']) { [string]$ext.StartType } else { $null }
        $extState = if ($ext.PSObject.Properties['OriginalState']) { [string]$ext.OriginalState } elseif ($ext.PSObject.Properties['State']) { [string]$ext.State } else { $null }
        $stepIdx = $stepList.Count

        $stepList.Add([pscustomobject]@{
            Index             = $stepIdx
            TweakKey          = $extKey
            Type              = $extType
            Target            = $extTarget
            Path              = $extPath
            Name              = $extName
            OriginalValue     = $extOrigVal
            OriginalKind      = $extOrigKind
            Existed           = $extExisted
            OriginalStartType = $extStartType
            OriginalState     = $extState
        })

        if ($extType -eq 'Registry') {
            $registrySnapshots.Add([pscustomobject]@{
                TweakKey     = $extKey
                Path         = $extPath
                Name         = $extName
                Type         = if ($extOrigKind) { $extOrigKind } else { 'DWord' }
                OriginalKind = if ($extOrigKind) { $extOrigKind } else { 'DWord' }
                Existed      = $extExisted
                Value        = $extOrigVal
            })
        } elseif ($extType -eq 'Service') {
            $serviceSnapshots.Add([pscustomobject]@{
                TweakKey  = $extKey
                Name      = $extName
                StartType = $extStartType
            })
        } elseif ($extType -eq 'ScheduledTask') {
            $taskSnapshots.Add([pscustomobject]@{
                TweakKey = $extKey
                Path     = $extPath
                Name     = $extName
                State    = $extState
            })
        }
    }

    $entryCount = $stepList.Count
    if ($entryCount -eq 0) {
        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Component "Backup" -Message "Yedeklenecek kayit defteri veya servis girisi yok; bos yedek dosyasi olusturulmadi."
        }
        return [PSCustomObject]@{
            Success       = $true
            Path          = $null
            RegExportPath = $null
            Sha256        = $null
            EntryCount    = 0
            DryRun        = [bool]$isDryRun
            Skipped       = $true
        }
    }

    if ($CreateRestorePoint -and -not $isDryRun -and (Get-Command -Name 'Invoke-KaanRestorePoint' -ErrorAction SilentlyContinue)) {
        try {
            $null = Invoke-KaanRestorePoint -Description "KaanUtil Tweak Backup"
        } catch {
            if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
                Write-WinUtilLog -Level "WARN" -Component "Backup" -Message "Geri yukleme noktasi olusturulamadi: $($_.Exception.Message)"
            }
        }
    }

    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $backupPath = Join-Path $resolvedBackupDir "TweakBackup_$stamp.json"
    if (-not $isDryRun -and (Test-Path -LiteralPath $backupPath)) {
        $suffix = [guid]::NewGuid().ToString('N').Substring(0, 6)
        $backupPath = Join-Path $resolvedBackupDir "TweakBackup_${stamp}_$suffix.json"
    }

    $stateObj = [ordered]@{
        TimestampUtc   = [DateTime]::UtcNow.ToString('o')
        TweakKeys      = @($TweakKeys)
        Steps          = $stepList.ToArray()
        Registry       = $registrySnapshots.ToArray()
        Services       = $serviceSnapshots.ToArray()
        ScheduledTasks = $taskSnapshots.ToArray()
    }

    $stateJson = $stateObj | ConvertTo-Json -Depth 10 -Compress
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($stateJson))
        $sha256Hex = [BitConverter]::ToString($hashBytes).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha256.Dispose()
    }

    if ($isDryRun) {
        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Component "Backup" -Message "[DryRun] TweakBackup olusturulacakti ($entryCount oge): $backupPath"
        }
        return [PSCustomObject]@{
            Success       = $true
            Path          = $backupPath
            RegExportPath = $null
            Sha256        = $sha256Hex
            EntryCount    = $entryCount
            DryRun        = $true
        }
    }

    if (-not (Test-Path -LiteralPath $resolvedBackupDir -PathType Container)) {
        New-Item -ItemType Directory -Path $resolvedBackupDir -Force | Out-Null
    }

    $envelope = [ordered]@{
        Format    = 'KaanUtil-TweakBackup-v2'
        Sha256    = $sha256Hex
        StateJson = $stateJson
    }
    $envelopeText = $envelope | ConvertTo-Json -Depth 4
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
        Write-KaanAtomicTextFile -Path $backupPath -Content $envelopeText -Encoding $utf8NoBom
    } else {
        $guid8 = [guid]::NewGuid().ToString('N').Substring(0, 8)
        $tmpPath = "$backupPath.tmp.$PID.$guid8"
        try {
            [System.IO.File]::WriteAllText($tmpPath, $envelopeText, $utf8NoBom)
            if ([System.IO.File]::Exists($backupPath)) {
                [System.IO.File]::Replace($tmpPath, $backupPath, [NullString]::Value, $true)
            } else {
                [System.IO.File]::Move($tmpPath, $backupPath)
            }
        } finally {
            if ([System.IO.File]::Exists($tmpPath)) {
                [System.IO.File]::Delete($tmpPath)
            }
        }
    }

    $regExportPath = $null
    $regExportContent = ConvertTo-KaanRegExportContent -Steps @($stepList)
    if (-not [string]::IsNullOrWhiteSpace($regExportContent)) {
        $regExportPath = [System.IO.Path]::ChangeExtension($backupPath, '.reg')
        $utf16LeBom = [System.Text.UnicodeEncoding]::new($false, $true)
        if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
            Write-KaanAtomicTextFile -Path $regExportPath -Content $regExportContent -Encoding $utf16LeBom
        } else {
            $guid8Reg = [guid]::NewGuid().ToString('N').Substring(0, 8)
            $tmpReg = "$regExportPath.tmp.$PID.$guid8Reg"
            try {
                [System.IO.File]::WriteAllText($tmpReg, $regExportContent, $utf16LeBom)
                if ([System.IO.File]::Exists($regExportPath)) {
                    [System.IO.File]::Replace($tmpReg, $regExportPath, [NullString]::Value, $true)
                } else {
                    [System.IO.File]::Move($tmpReg, $regExportPath)
                }
            } finally {
                if ([System.IO.File]::Exists($tmpReg)) {
                    [System.IO.File]::Delete($tmpReg)
                }
            }
        }
    }

    # Keep the 20 newest backups; older ones are of no use for a one-click restore
    try {
        $expired = @(Get-ChildItem -LiteralPath $resolvedBackupDir -Filter 'TweakBackup_*.json' -File |
            Sort-Object LastWriteTimeUtc -Descending |
            Select-Object -Skip 20)
        foreach ($oldFile in $expired) {
            Remove-Item -LiteralPath $oldFile.FullName -Force -ErrorAction SilentlyContinue
            $oldReg = [System.IO.Path]::ChangeExtension($oldFile.FullName, '.reg')
            if (Test-Path -LiteralPath $oldReg -PathType Leaf) {
                Remove-Item -LiteralPath $oldReg -Force -ErrorAction SilentlyContinue
            }
        }
    } catch {
        Write-Verbose "Backup pruning skipped: $($_.Exception.Message)"
    }

    if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
        Write-WinUtilLog -Component "Backup" -Message "Tweak backup saved ($entryCount entries, SHA-256: $sha256Hex): $backupPath"
    }

    return [PSCustomObject]@{
        Success       = $true
        Path          = $backupPath
        RegExportPath = $regExportPath
        Sha256        = $sha256Hex
        EntryCount    = $entryCount
        DryRun        = $false
    }
}

function Restore-KaanTweakBackup {
    <#
    .SYNOPSIS
        Verifies SHA-256 integrity and restores Registry values, Services, and ScheduledTasks in LIFO order.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$BackupPath,

        [string]$BackupDir = "",

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    $resolvedBackupDir = Resolve-KaanTweakBackupDir -BackupDir $BackupDir

    if ([string]::IsNullOrWhiteSpace($BackupPath)) {
        $latest = $null
        $searchedDirs = [System.Collections.Generic.List[string]]::new()
        if (-not [string]::IsNullOrWhiteSpace($resolvedBackupDir)) { $searchedDirs.Add($resolvedBackupDir) }
        $legacyDir = if (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue) {
            Get-KaanLegacyBackupRoot
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            Join-Path $env:LocalAppData 'winutil\backups'
        } else {
            $null
        }
        if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and -not ($searchedDirs -contains $legacyDir)) {
            $searchedDirs.Add($legacyDir)
        }
        if (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            $envLegacyDir = Join-Path $env:LocalAppData 'winutil\backups'
            if (-not ($searchedDirs -contains $envLegacyDir)) {
                $searchedDirs.Add($envLegacyDir)
            }
        }

        $hasTrustCheck = [bool](Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue)
        $existingDir = $null
        foreach ($dirCandidate in $searchedDirs) {
            if (-not (Test-Path -LiteralPath $dirCandidate -PathType Container)) { continue }
            try {
                if ([bool]((Get-Item -LiteralPath $dirCandidate -Force -ErrorAction Stop).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                    Write-WinUtilLog -Level 'WARN' -Component 'Backup' -Message "Yedek dizini baglanti noktasi oldugu icin atlandi: $dirCandidate"
                    continue
                }
            } catch {
                continue
            }
            if ($null -eq $existingDir) { $existingDir = $dirCandidate }
            $candidates = @(Get-ChildItem -LiteralPath $dirCandidate -Filter 'TweakBackup_*.json' -File -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTimeUtc -Descending)
            foreach ($cand in $candidates) {
                if ([bool]($cand.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                    Write-WinUtilLog -Level 'WARN' -Component 'Backup' -Message "Baglanti noktasi yedek dosyasi yok sayildi: $($cand.FullName)"
                    continue
                }
                if ($hasTrustCheck -and -not (Test-KaanTrustedStateFile -Path $cand.FullName)) {
                    Write-WinUtilLog -Level 'WARN' -Component 'Backup' -Message "Guvenilmeyen yedek dosyasi yok sayildi: $($cand.FullName)"
                    continue
                }
                if ($null -eq $latest -or $cand.LastWriteTimeUtc -gt $latest.LastWriteTimeUtc) {
                    $latest = $cand
                }
                break
            }
        }

        if ($null -eq $existingDir) {
            throw "Backup directory not found: $resolvedBackupDir"
        }
        if ($null -eq $latest) {
            throw "No TweakBackup_*.json files found in $resolvedBackupDir"
        }
        $BackupPath = $latest.FullName
    }

    if (-not (Test-Path -LiteralPath $BackupPath -PathType Leaf)) {
        throw "Backup file not found: $BackupPath"
    }
    $backupItem = Get-Item -LiteralPath $BackupPath -Force -ErrorAction Stop
    if ([bool]($backupItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
        throw "Refusing to restore backup from a reparse point: $BackupPath"
    }
    $backupParent = Split-Path -Parent $BackupPath
    if (-not [string]::IsNullOrWhiteSpace($backupParent) -and (Test-Path -LiteralPath $backupParent -PathType Container)) {
        $parentItem = Get-Item -LiteralPath $backupParent -Force -ErrorAction Stop
        if ([bool]($parentItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to restore backup inside a reparse point directory: $backupParent"
        }
    }
    if ((Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue) -and -not (Test-KaanTrustedStateFile -Path $BackupPath)) {
        throw "Backup trust check failed (untrusted owner or reparse point): $BackupPath"
    }

    $rawText = [System.IO.File]::ReadAllText($BackupPath, [System.Text.UTF8Encoding]::new($false))
    $envelope = $rawText | ConvertFrom-Json -ErrorAction Stop

    if ([string]::IsNullOrWhiteSpace([string]$envelope.StateJson) -or [string]::IsNullOrWhiteSpace([string]$envelope.Sha256)) {
        throw "Invalid tweak backup format: missing StateJson or Sha256."
    }

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes([string]$envelope.StateJson))
        $computedHex = [BitConverter]::ToString($hashBytes).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha256.Dispose()
    }

    if (-not [string]::Equals($computedHex, [string]$envelope.Sha256, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Backup integrity check failed (SHA-256 mismatch) for '$BackupPath'."
    }

    $state = ([string]$envelope.StateJson) | ConvertFrom-Json -ErrorAction Stop
    $restoredRegistry = 0
    $restoredServices = 0
    $restoredTasks = 0
    $restoredOther = 0
    $errors = [System.Collections.Generic.List[string]]::new()

    $restoreRegistryStep = {
        param($RegPath, $RegName, $OrigValue, $OrigKind, [bool]$ExistedFlag)
        if ($RegPath -match '^(HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command -Name 'Resolve-KaanRegistryTarget' -ErrorAction SilentlyContinue)) {
            $resTarget = Resolve-KaanRegistryTarget -Path $RegPath
            if ($resTarget -and $resTarget.Ok -and -not [string]::IsNullOrWhiteSpace($resTarget.ResolvedPath)) {
                $RegPath = $resTarget.ResolvedPath
            }
        }
        if (-not $ExistedFlag -or [string]$OrigValue -eq '__ABSENT__') {
            if (Test-Path -LiteralPath $RegPath) {
                if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters([string]$RegName)) {
                    if (Get-Command -Name 'Remove-KaanRegistryValueLiteral' -ErrorAction SilentlyContinue) {
                        Remove-KaanRegistryValueLiteral -Path $RegPath -Name $RegName
                    } else {
                        throw "Refusing wildcard registry value deletion without Remove-KaanRegistryValueLiteral: $RegPath\$RegName"
                    }
                } else {
                    $props = Get-ItemProperty -LiteralPath $RegPath -ErrorAction SilentlyContinue
                    if ($null -ne $props -and $null -ne $props.PSObject.Properties[$RegName]) {
                        Remove-ItemProperty -LiteralPath $RegPath -Name $RegName -ErrorAction Stop
                    }
                }
            }
            return
        }

        $kind = if ([string]::IsNullOrWhiteSpace([string]$OrigKind)) { 'DWord' } else { [string]$OrigKind }
        $writeVal = $OrigValue
        if ($kind -eq 'Binary') {
            if ($writeVal -is [string]) {
                $writeVal = [Convert]::FromBase64String($writeVal)
            }
            if (-not (Test-Path -LiteralPath $RegPath)) {
                New-Item -Path $RegPath -Force | Out-Null
            }
            Set-ItemProperty -LiteralPath $RegPath -Name $RegName -Type Binary -Value ([byte[]]$writeVal) -Force -ErrorAction Stop
            return
        }
        if ($kind -eq 'MultiString') {
            $writeVal = [string[]]@($writeVal | ForEach-Object { [string]$_ })
        } elseif ($kind -eq 'DWord' -and $null -ne $writeVal) {
            $dwParsed = [int64]0
            if (-not [int64]::TryParse([string]$writeVal, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$dwParsed)) {
                throw "Invalid DWord backup value '$writeVal' for $RegPath\$RegName"
            }
            if ($dwParsed -lt [int32]::MinValue -or $dwParsed -gt [uint32]::MaxValue) {
                throw "Out-of-range DWord backup value '$dwParsed' for $RegPath\$RegName"
            }
            if ($dwParsed -gt [int32]::MaxValue) {
                $writeVal = [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes([uint32]$dwParsed), 0)
            } else {
                $writeVal = [int32]$dwParsed
            }
        } elseif ($kind -eq 'QWord' -and $null -ne $writeVal) {
            $qwStr = ([string]$writeVal).Trim()
            $qwU64 = [uint64]0
            if ([uint64]::TryParse($qwStr, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$qwU64)) {
                $writeVal = [System.BitConverter]::ToInt64([System.BitConverter]::GetBytes($qwU64), 0)
            } else {
                $writeVal = [int64]::Parse($qwStr, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture)
            }
        }

        if ((Get-Command -Name 'Set-WinUtilRegistry' -ErrorAction SilentlyContinue) -and $kind -ne 'MultiString') {
            Set-WinUtilRegistry -Name $RegName -Path $RegPath -Type $kind -Value $writeVal
        } else {
            if (-not (Test-Path -LiteralPath $RegPath)) {
                New-Item -Path $RegPath -Force | Out-Null
            }
            Set-ItemProperty -LiteralPath $RegPath -Name $RegName -Type $kind -Value $writeVal -Force -ErrorAction Stop
        }
    }

    $restoreServiceStep = {
        param($SvcName, $StartType)
        if ([string]::IsNullOrWhiteSpace([string]$StartType)) { return $false }
        if (Get-Command -Name 'Set-WinUtilService' -ErrorAction SilentlyContinue) {
            Set-WinUtilService -Name $SvcName -StartupType $StartType
        } elseif (($PSVersionTable.PSVersion.Major -lt 7) -and ($StartType -eq 'AutomaticDelayedStart')) {
            Set-Service -Name $SvcName -StartupType Automatic -ErrorAction Stop
            $svcRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$SvcName"
            if (Test-Path -LiteralPath $svcRegPath) {
                Set-ItemProperty -LiteralPath $svcRegPath -Name 'DelayedAutoStart' -Type DWord -Value 1 -Force -ErrorAction Stop
            } else {
                sc.exe config $SvcName start= delayed-auto | Out-Null
                if ($LASTEXITCODE -ne 0) {
                    throw "sc.exe config failed with exit code $LASTEXITCODE"
                }
            }
        } else {
            Set-Service -Name $SvcName -StartupType $StartType -ErrorAction Stop
            if (($PSVersionTable.PSVersion.Major -lt 7) -and ($StartType -eq 'Automatic')) {
                $svcRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$SvcName"
                if (Test-Path -LiteralPath $svcRegPath) {
                    Set-ItemProperty -LiteralPath $svcRegPath -Name 'DelayedAutoStart' -Type DWord -Value 0 -Force -ErrorAction SilentlyContinue
                }
            }
        }
        return $true
    }

    $hasSteps = ($null -ne $state.PSObject.Properties['Steps'] -and @($state.Steps).Count -gt 0)
    if ($hasSteps) {
        $orderedSteps = @($state.Steps | Sort-Object { [int]$_.Index } -Descending)
        foreach ($step in $orderedSteps) {
            if ($null -eq $step) { continue }
            $stepType = [string]$step.Type
            switch ($stepType) {
                'Registry' {
                    if ($null -eq $step.OriginalValue -and ($null -eq $step.PSObject.Properties['Existed'] -or $step.Existed -ne $false)) { continue }
                    if ($isDryRun) {
                        $restoredRegistry++
                        continue
                    }
                    try {
                        $existedVal = if ($null -ne $step.PSObject.Properties['Existed'] -and $null -ne $step.Existed) { [bool]$step.Existed } else { ([string]$step.OriginalValue -ne '__ABSENT__') }
                        & $restoreRegistryStep $step.Path $step.Name $step.OriginalValue $step.OriginalKind $existedVal
                        $restoredRegistry++
                    } catch {
                        $errors.Add("Registry $($step.Path)\$($step.Name): $($_.Exception.Message)")
                    }
                }
                'Service' {
                    $st = if ($step.PSObject.Properties['OriginalStartType'] -and -not [string]::IsNullOrWhiteSpace([string]$step.OriginalStartType)) {
                        [string]$step.OriginalStartType
                    } else {
                        [string]$step.OriginalValue
                    }
                    if ([string]::IsNullOrWhiteSpace($st)) { continue }
                    if ($isDryRun) {
                        $restoredServices++
                        continue
                    }
                    try {
                        if (& $restoreServiceStep $step.Name $st) { $restoredServices++ }
                    } catch {
                        $errors.Add("Service $($step.Name): $($_.Exception.Message)")
                    }
                }
                'ScheduledTask' {
                    $taskState = if ($step.PSObject.Properties['OriginalState'] -and -not [string]::IsNullOrWhiteSpace([string]$step.OriginalState)) {
                        [string]$step.OriginalState
                    } else {
                        [string]$step.OriginalValue
                    }
                    if ([string]::IsNullOrWhiteSpace($taskState)) { continue }
                    if ($isDryRun) {
                        $restoredTasks++
                        continue
                    }
                    try {
                        $tPath = if ($step.Path) { [string]$step.Path } else { "\" }
                        if (-not $tPath.EndsWith("\")) { $tPath += "\" }
                        if ($taskState -eq 'Disabled') {
                            Disable-ScheduledTask -TaskName ([string]$step.Name) -TaskPath $tPath -ErrorAction Stop | Out-Null
                        } else {
                            Enable-ScheduledTask -TaskName ([string]$step.Name) -TaskPath $tPath -ErrorAction Stop | Out-Null
                        }
                        $restoredTasks++
                    } catch {
                        $errors.Add("ScheduledTask $($step.Path)$($step.Name): $($_.Exception.Message)")
                    }
                }
                'PowerPlan' {
                    if ([string]::IsNullOrWhiteSpace([string]$step.OriginalValue)) { continue }
                    if ($isDryRun) {
                        $restoredOther++
                        continue
                    }
                    try {
                        $powercfgExe = Join-Path $env:SystemRoot 'System32\powercfg.exe'
                        $origPlan = [string]$step.OriginalValue
                        if (Test-Path -LiteralPath $origPlan -PathType Leaf) {
                            $impOut = & $powercfgExe -import $origPlan 2>&1 | Out-String
                            if ($LASTEXITCODE -ne 0) { throw "powercfg -import failed: $impOut" }
                            $guidMatch = [regex]::Match($impOut, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
                            if ($guidMatch.Success) {
                                & $powercfgExe -setactive $guidMatch.Value | Out-Null
                                if ($LASTEXITCODE -ne 0) { throw "powercfg -setactive $($guidMatch.Value) failed ($LASTEXITCODE)" }
                            }
                        } else {
                            & $powercfgExe -setactive $origPlan | Out-Null
                            if ($LASTEXITCODE -ne 0) { throw "powercfg -setactive $origPlan failed ($LASTEXITCODE)" }
                        }
                        $restoredOther++
                    } catch {
                        $errors.Add("PowerPlan $($step.Target): $($_.Exception.Message)")
                    }
                }
                'Command' {
                    if ([string]::IsNullOrWhiteSpace([string]$step.OriginalValue)) { continue }
                    if ($isDryRun) {
                        $errors.Add("Command $($step.Target): [DryRun] Guvenlik geregi yedek JSON icinden keyfi scriptblock calistirma devre disi birakildi.")
                        Write-WinUtilLog -Level 'WARN' -Component 'Backup' -Message "[DryRun] Command adimi guvenlik nedeniyle engellendi: $($step.Target)"
                        continue
                    }
                    $errors.Add("Command $($step.Target): Guvenlik geregi yedek JSON icinden keyfi scriptblock calistirma devre disi birakildi.")
                    Write-WinUtilLog -Level 'ERROR' -Component 'Backup' -Message "Command adimi guvenlik geregi reddedildi: $($step.Target)"
                }
            }
        }
    } else {
        # Legacy v1: reverse Services then Registry for LIFO behavior
        $svcList = @($state.Services)
        if ($svcList.Count -gt 1) { [array]::Reverse($svcList) }
        foreach ($svc in $svcList) {
            if ($null -eq $svc -or [string]::IsNullOrWhiteSpace([string]$svc.StartType)) { continue }
            if ($isDryRun) {
                $restoredServices++
                continue
            }
            try {
                if (& $restoreServiceStep $svc.Name $svc.StartType) { $restoredServices++ }
            } catch {
                $errors.Add("Service $($svc.Name): $($_.Exception.Message)")
            }
        }

        $regList = @($state.Registry)
        if ($regList.Count -gt 1) { [array]::Reverse($regList) }
        foreach ($reg in $regList) {
            if ($null -eq $reg -or $null -eq $reg.Value) { continue }
            if ($isDryRun) {
                $restoredRegistry++
                continue
            }
            try {
                $regKind = if ($reg.PSObject.Properties['OriginalKind'] -and $reg.OriginalKind) { [string]$reg.OriginalKind } else { [string]$reg.Type }
                $existedVal = if ($reg.PSObject.Properties['Existed'] -and $null -ne $reg.Existed) { [bool]$reg.Existed } else { ([string]$reg.Value -ne '__ABSENT__') }
                & $restoreRegistryStep $reg.Path $reg.Name $reg.Value $regKind $existedVal
                $restoredRegistry++
            } catch {
                $errors.Add("Registry $($reg.Path)\$($reg.Name): $($_.Exception.Message)")
            }
        }
    }

    return [PSCustomObject]@{
        Success          = ($errors.Count -eq 0)
        RestoredRegistry = $restoredRegistry
        RestoredServices = $restoredServices
        RestoredTasks    = $restoredTasks
        RestoredOther    = $restoredOther
        Errors           = $errors.ToArray()
        BackupPath       = $BackupPath
        DryRun           = [bool]$isDryRun
    }
}
