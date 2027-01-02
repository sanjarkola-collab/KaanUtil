function Get-KaanAtlasProfileConfig {
    $syncRef = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    if ($null -ne $syncRef -and $syncRef.configs -and $syncRef.configs.atlas_profile) {
        return $syncRef.configs.atlas_profile
    }
    $cfgPath = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'config\atlas_profile.json'
    if (Test-Path -LiteralPath $cfgPath -PathType Leaf) {
        return (Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json)
    }
    return $null
}

function Get-KaanAtlasProfileState {
    <#
    .SYNOPSIS
        Salt-okunur olarak her AtlasOS Katman A alt modulunun durumunu tarar.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Returns array of PSCustomObject submodule status records.')]
    [CmdletBinding()]
    param()

    $cfg = Get-KaanAtlasProfileConfig
    if ($null -eq $cfg) { return @() }
    $atlasInstalled = $false
    if (Get-Command -Name 'Get-KaanAtlasInstallationStatus' -ErrorAction SilentlyContinue) {
        $atlasInstalled = [bool](Get-KaanAtlasInstallationStatus).IsInstalled
    }

    $results = [System.Collections.Generic.List[object]]::new()
    foreach ($prop in $cfg.Submodules.PSObject.Properties) {
        $subId = $prop.Name
        $sub = $prop.Value
        $keys = @($sub.delegatedTweakKeys | Where-Object { $_ })
        $applied = 0
        $checked = 0
        foreach ($tk in $keys) {
            if (Get-Command -Name 'Get-KaanTweakCurrentState' -ErrorAction SilentlyContinue) {
                $st = Get-KaanTweakCurrentState -TweakKey $tk -SkipSlowCim
                if ($st -in @('Applied', 'NotApplied')) {
                    $checked++
                    if ($st -eq 'Applied') { $applied++ }
                }
            }
        }
        $status = if ($atlasInstalled) {
            'AtlasInstalled'
        } elseif ($checked -eq 0) {
            'Unknown'
        } elseif ($applied -eq $checked) {
            'Applied'
        } elseif ($applied -gt 0) {
            'Partial'
        } else {
            'NotApplied'
        }
        $results.Add([pscustomobject]@{
            Id          = $subId
            Name        = [string]$sub.name
            Description = [string]$sub.description
            Status      = $status
            Applied     = $applied
            Total       = $checked
        })
    }
    return $results.ToArray()
}

function Invoke-KaanAtlasProfile {
    <#
    .SYNOPSIS
        Katman A: Geri alinabilir KaanUtil x AtlasOS v0.6.2 guvenli profilini uygular veya geri alir.
    .DESCRIPTION
        GUVENLIK KIRMIZI CIZGILERI:
          - Microsoft Defender ASLA kapatilmaz/kaldirilmaz (defender-enable).
          - CPU Mitigations (Spectre/Meltdown) ASLA kapatilmaz (mitigations-default).
          - VBS / Core Isolation yalnizca -ConfirmDisableVbs acikca verildiginde degistirilir.
          - Islem oncesi Sistem Geri Yukleme Noktasi + KaanUtil Snapshot alinir (-DryRun'da simule edilir).
          - Tum paylasilan anahtarlar tek-sahip ledger (Set-KaanPolicyBundle / Invoke-KaanCrysisTweak) uzerinden gider.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([pscustomobject])]
    param(
        [AllowEmptyCollection()]
        [ValidateSet('AtlasPowerTimer', 'AtlasLatencyHardware', 'AtlasPrivacyTelemetry', 'AtlasUsability')]
        [string[]]$Submodules = @('AtlasPowerTimer', 'AtlasLatencyHardware', 'AtlasPrivacyTelemetry', 'AtlasUsability'),

        [switch]$DisableHibernation,
        [switch]$SecurityUpdatesOnly,
        [ValidateSet('shortcuts', 'selector', 'single')]
        [string]$KeyboardMode = 'shortcuts',
        [switch]$ApplyToBattery,
        [switch]$ConfirmDisableVbs,
        [switch]$SkipBackup,
        [switch]$Undo,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path -LiteralPath 'variable:sync') { $sync } else { $null }
    $isDryRun = $DryRun -or ($null -ne $syncRef -and $syncRef.DryRun -eq $true)
    $Submodules = @($Submodules | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($Submodules.Count -eq 0 -and -not $ConfirmDisableVbs) {
        return [pscustomobject]@{
            Success           = $false
            Mode              = if ($Undo) { 'Undo' } else { 'Apply' }
            DryRun            = [bool]$isDryRun
            DefenderPreserved = $true
            MitigationsKept   = $true
            AppliedSubmodules = @()
            FailedSubmodules  = @()
            Message           = 'En az bir AtlasOS alt modulu veya opsiyonel ayar secilmelidir.'
        }
    }
    $cfg = Get-KaanAtlasProfileConfig
    if ($null -eq $cfg) {
        return [pscustomobject]@{ Success = $false; Message = 'config/atlas_profile.json yuklenemedi.'; AppliedSubmodules = @(); FailedSubmodules = @($Submodules) }
    }

    $statePath = "$env:ProgramData\KaanToolbox\state\atlas-profile-state.json"
    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($syncRef -and $syncRef.winutildir) {
        Join-Path $syncRef.winutildir 'backups'
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData 'winutil\backups'
    } else {
        "$env:ProgramData\KaanToolbox\backups"
    }
    $hasPolicyBackup = {
        param([string]$BundleName)
        if ((Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue) -and (Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue)) {
            return ($null -ne (Get-KaanTrustedBackupFile -Filter "Policy_${BundleName}_*.json" -Component 'AtlasProfile'))
        }
        if (Test-Path -LiteralPath $backupDir -PathType Container) {
            return (@(Get-ChildItem -LiteralPath $backupDir -Filter "Policy_${BundleName}_*.json" -File -ErrorAction SilentlyContinue).Count -gt 0)
        }
        return $false
    }
    $isMobile = if (Get-Command -Name 'Test-KaanIsMobileChassis' -ErrorAction SilentlyContinue) { [bool](Test-KaanIsMobileChassis) } else { $false }

    $applied = [System.Collections.Generic.List[string]]::new()
    $failed = [System.Collections.Generic.List[string]]::new()
    $taskBackups = [System.Collections.Generic.List[object]]::new()
    $seenTaskKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    $existingSaved = $null
    if (Test-Path -LiteralPath $statePath -PathType Leaf) {
        $isTrusted = (-not (Get-Command -Name 'Test-KaanStateFileUsable' -ErrorAction SilentlyContinue)) -or (Test-KaanStateFileUsable -Path $statePath -Component 'AtlasProfile')
        if ($isTrusted) {
            try {
                $existingSaved = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
                foreach ($oldTask in @($existingSaved.Tasks)) {
                    if ($null -ne $oldTask -and $oldTask.TaskName) {
                        $tKey = ([string]$oldTask.TaskPath) + ([string]$oldTask.TaskName)
                        if ($seenTaskKeys.Add($tKey)) { $taskBackups.Add($oldTask) }
                    }
                }
            } catch {
                Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message "Mevcut Atlas durum dosyasi okunamadi: $($_.Exception.Message)"
            }
        }
    }

    if ($Undo) {
        # LIFO ters sira
        $orderedSubs = @($Submodules)
        [Array]::Reverse($orderedSubs)
        if ($ConfirmDisableVbs) {
            if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess('AtlasVbsDisable', 'VBS/HVCI ayarlarini geri al')) {
                Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message 'VBS/HVCI geri alma iptal edildi.'
            } else {
                $vbsRegs = @($cfg.OptionalRiskyToggles.DisableVbsCoreIsolation.registry | ForEach-Object {
                    @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = '__ABSENT__' }
                })
                if ($isDryRun) {
                    Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] VBS/HVCI ayarlari geri alinacak.'
                } elseif (& $hasPolicyBackup 'AtlasVbsDisable') {
                    if (-not (Restore-KaanPolicyBundle -BundleName 'AtlasVbsDisable' -Defaults $vbsRegs -Component 'AtlasProfile' -DryRun:$false)) {
                        $failed.Add('AtlasVbsDisable')
                    }
                } else {
                    Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message 'Uygulanmamis opsiyonel demet atlandi: AtlasVbsDisable'
                }
            }
        }

        $restoredTaskKeys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $undoTaskTargets = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $undoneSubs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $usbUndone = $false

        foreach ($subId in $orderedSubs) {
            $sub = $cfg.Submodules.$subId
            if ($null -eq $sub) { continue }
            if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess($subId, 'AtlasOS guvenli profil alt modulunu geri al')) { continue }
            $subOk = $true
            if ($sub.registry -and @($sub.registry).Count -gt 0) {
                $regDefs = @($sub.registry | ForEach-Object {
                    $origVal = if ($null -ne $_.PSObject.Properties['OriginalValue'] -and -not [string]::IsNullOrWhiteSpace([string]$_.OriginalValue)) { [string]$_.OriginalValue } else { '__ABSENT__' }
                    @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = $origVal }
                })
                if (-not (Restore-KaanPolicyBundle -BundleName "Atlas_$subId" -Defaults $regDefs -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
            }
            if ($subId -eq 'AtlasPowerTimer') {
                foreach ($tf in @($sub.sleepStudyTasks)) { [void]$undoTaskTargets.Add([string]$tf) }
                if ($isDryRun) {
                    Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] Atlas SleepStudy tanilama gunlukleri onceki durumuna dondurulecek.'
                } else {
                    $wevtutil = Join-Path $env:SystemRoot 'System32\wevtutil.exe'
                    $priorLogs = if ($existingSaved -and $existingSaved.SleepStudyLogs) { $existingSaved.SleepStudyLogs } else { $null }
                    foreach ($logName in @($sub.sleepStudyLogs)) {
                        if (-not ($priorLogs -and $priorLogs.PSObject.Properties[$logName])) { continue }
                        $prevEnabled = [bool]$priorLogs.$logName
                        $flag = if ($prevEnabled) { '/e:true' } else { '/e:false' }
                        $logRes = Invoke-KaanNativeTool -FilePath $wevtutil -Arguments @('set-log', $logName, $flag) -Component 'AtlasProfile' -What "wevtutil $logName geri al"
                        if ($null -eq $logRes -or ($logRes.PSObject.Properties['Success'] -and -not $logRes.Success)) { $subOk = $false }
                    }
                    if ($existingSaved -and $existingSaved.PSObject.Properties['HibernationWasEnabled'] -and [bool]$existingSaved.HibernationWasEnabled) {
                        $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
                        $hibRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/hibernate', 'on') -Component 'AtlasProfile' -What 'Hibernation geri ac'
                        if ($null -eq $hibRes -or ($hibRes.PSObject.Properties['Success'] -and -not $hibRes.Success)) { $subOk = $false }
                    }
                }
            }
            if ($subId -eq 'AtlasLatencyHardware') {
                if ($sub.desktopOnlyRegistry) {
                    $dtDefs = @($sub.desktopOnlyRegistry | ForEach-Object { @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = '__ABSENT__' } })
                    if ($isDryRun -or (& $hasPolicyBackup 'AtlasPowerThrottling')) {
                        if (-not (Restore-KaanPolicyBundle -BundleName 'AtlasPowerThrottling' -Defaults $dtDefs -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
                    } else {
                        Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message 'Uygulanmamis opsiyonel demet atlandi: AtlasPowerThrottling'
                    }
                }
                if ($sub.usbSelectiveSuspend -and (-not $isMobile -or $ApplyToBattery)) {
                    if ($isDryRun) {
                        Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] USB secici askiya alma AC onceki degerine dondurulecek.'
                    } else {
                        $prevUsb = if ($existingSaved -and $existingSaved.PSObject.Properties['UsbSelectiveSuspendAc'] -and $null -ne $existingSaved.UsbSelectiveSuspendAc) { [string]$existingSaved.UsbSelectiveSuspendAc } else { '1' }
                        $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
                        $usbRes1 = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/setacvalueindex', 'SCHEME_CURRENT', $sub.usbSelectiveSuspend.subgroup, $sub.usbSelectiveSuspend.setting, $prevUsb) -Component 'AtlasProfile' -What 'USB secici askiya alma AC geri al'
                        $usbRes2 = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/setactive', 'SCHEME_CURRENT') -Component 'AtlasProfile' -What 'Aktif guc planini yenile'
                        if (($null -ne $usbRes1 -and $usbRes1.PSObject.Properties['Success'] -and -not $usbRes1.Success) -or ($null -ne $usbRes2 -and $usbRes2.PSObject.Properties['Success'] -and -not $usbRes2.Success)) {
                            $subOk = $false
                        } else {
                            $usbUndone = $true
                        }
                    }
                }
            }
            if ($subId -eq 'AtlasPrivacyTelemetry') {
                foreach ($tf in @($sub.scheduledTasks)) { [void]$undoTaskTargets.Add([string]$tf) }
                if ($sub.securityUpdatesOnlyRegistry) {
                    $wuDefs = @($sub.securityUpdatesOnlyRegistry | ForEach-Object { @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = '__ABSENT__' } })
                    if ($isDryRun -or (& $hasPolicyBackup 'AtlasSecurityUpdatesOnly')) {
                        if (-not (Restore-KaanPolicyBundle -BundleName 'AtlasSecurityUpdatesOnly' -Defaults $wuDefs -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
                    } else {
                        Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message 'Uygulanmamis opsiyonel demet atlandi: AtlasSecurityUpdatesOnly'
                    }
                }
            }
            if ($subId -eq 'AtlasUsability') {
                $kbDefs = @(
                    @{ Path = 'HKCU:\Keyboard Layout\Toggle'; Name = 'Language Hotkey'; Type = 'String'; Value = '1' },
                    @{ Path = 'HKCU:\Keyboard Layout\Toggle'; Name = 'Layout Hotkey';   Type = 'String'; Value = '2' }
                )
                if ($isDryRun -or (& $hasPolicyBackup 'AtlasKeyboardMode')) {
                    if (-not (Restore-KaanPolicyBundle -BundleName 'AtlasKeyboardMode' -Defaults $kbDefs -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
                } else {
                    Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message 'Uygulanmamis opsiyonel demet atlandi: AtlasKeyboardMode'
                }
            }
            $delegatedRev = @($sub.delegatedTweakKeys | Where-Object { $_ })
            [Array]::Reverse($delegatedRev)
            foreach ($tk in $delegatedRev) {
                if ($tk -eq 'WPFTweaksWin32PrioritySeparation') {
                    if (-not (Set-KaanWin32PrioritySeparation -Undo -DryRun:$isDryRun)) { $subOk = $false }
                } elseif ($syncRef -and $syncRef.configs -and $syncRef.configs.crysistweaks -and $syncRef.configs.crysistweaks.PSObject.Properties[$tk]) {
                    if (-not (Invoke-KaanCrysisTweak -TweakKey $tk -Undo -DryRun:$isDryRun)) { $subOk = $false }
                } elseif ($syncRef -and $syncRef.configs -and $syncRef.configs.crysisconfig -and $syncRef.configs.crysisconfig.PSObject.Properties[$tk] -and [string]$syncRef.configs.crysisconfig.$tk.function -eq 'Invoke-KaanCrysisTweak') {
                    if (-not (Invoke-KaanCrysisTweak -TweakKey $tk -Undo -DryRun:$isDryRun)) { $subOk = $false }
                } elseif (Get-Command -Name 'Undo-KaanTweak' -ErrorAction SilentlyContinue) {
                    if (-not (Undo-KaanTweak -TweakId $tk -DryRun:$isDryRun)) { $subOk = $false }
                }
            }
            if ($subOk) { $applied.Add($subId); [void]$undoneSubs.Add($subId) } else { $failed.Add($subId) }
        }

        if (-not $isDryRun -and $null -ne $existingSaved) {
            try {
                $remainingTasks = [System.Collections.Generic.List[object]]::new()
                foreach ($tkRec in @($existingSaved.Tasks)) {
                    if ($null -eq $tkRec) { continue }
                    $fullTask = ([string]$tkRec.TaskPath) + ([string]$tkRec.TaskName)
                    if ($undoTaskTargets.Contains($fullTask)) {
                        if ([string]$tkRec.State -ne 'Disabled') {
                            try {
                                $tObj = Get-ScheduledTask -TaskPath ([string]$tkRec.TaskPath) -TaskName ([string]$tkRec.TaskName) -ErrorAction Stop
                                if ($null -ne $tObj) {
                                    $null = Enable-ScheduledTask -InputObject $tObj -ErrorAction Stop
                                }
                                [void]$restoredTaskKeys.Add($fullTask)
                            } catch {
                                Write-KaanUiLog -Level 'ERROR' -Component 'AtlasProfile' -Message "Zamanlanmis gorev geri acilamadi ($fullTask): $($_.Exception.Message)"
                                $remainingTasks.Add($tkRec)
                                if (-not $failed.Contains('AtlasTasks')) { $failed.Add('AtlasTasks') }
                            }
                        } else {
                            [void]$restoredTaskKeys.Add($fullTask)
                        }
                    } else {
                        $remainingTasks.Add($tkRec)
                    }
                }
                $nextSleepLogs = if ($undoneSubs.Contains('AtlasPowerTimer')) { $null } else { $existingSaved.SleepStudyLogs }
                $nextHibernation = if ($undoneSubs.Contains('AtlasPowerTimer')) { $null } else { $existingSaved.HibernationWasEnabled }
                $nextUsbAc = if ($usbUndone) { $null } else { $existingSaved.UsbSelectiveSuspendAc }
                if ($remainingTasks.Count -eq 0 -and $null -eq $nextSleepLogs -and $null -eq $nextHibernation -and $null -eq $nextUsbAc) {
                    Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue
                } else {
                    ([pscustomobject]@{
                        SavedAt               = (Get-Date).ToString('o')
                        Tasks                 = $remainingTasks.ToArray()
                        SleepStudyLogs        = $nextSleepLogs
                        HibernationWasEnabled = $nextHibernation
                        UsbSelectiveSuspendAc = $nextUsbAc
                    } | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $statePath -Encoding UTF8 -ErrorAction Stop
                }
            } catch {
                Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message "Atlas gorev yedegi geri yuklenemedi: $($_.Exception.Message)"
            }
        }

        return [pscustomobject]@{
            Success           = ($failed.Count -eq 0)
            Mode              = 'Undo'
            DryRun            = [bool]$isDryRun
            DefenderPreserved = $true
            MitigationsKept   = $true
            AppliedSubmodules = $applied.ToArray()
            FailedSubmodules  = $failed.ToArray()
        }
    }

    # ---------------- Uygulama ----------------
    $selectedSubs = [System.Collections.Generic.List[string]]::new()
    $shouldProcessDeclined = $false
    foreach ($subId in $Submodules) {
        if ($null -eq $cfg.Submodules.$subId) { continue }
        if ($isDryRun -or $PSCmdlet.ShouldProcess($subId, "AtlasOS guvenli profil alt modulunu uygula")) {
            $selectedSubs.Add($subId)
        } else {
            $shouldProcessDeclined = $true
        }
    }

    if (($selectedSubs.Count -gt 0 -or $ConfirmDisableVbs) -and -not $SkipBackup) {
        if ($isDryRun) {
            Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] Islem oncesi Sistem Geri Yukleme Noktasi ve KaanUtil Snapshot simule edildi.'
        } else {
            $rpOk = $false
            $snapOk = $false
            try {
                if (Get-Command -Name 'Invoke-KaanRestorePoint' -ErrorAction SilentlyContinue) {
                    $rpRes = Invoke-KaanRestorePoint -Description 'KaanUtil_AtlasProfile_PreBackup' -DryRun:$false
                    $rpOk = ($rpRes -eq $true) -or ($null -ne $rpRes -and $null -ne $rpRes.PSObject.Properties['Success'] -and $rpRes.Success -eq $true)
                }
            } catch {
                Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message "Sistem Geri Yukleme Noktasi olusturulamadi: $($_.Exception.Message)"
                $rpOk = $false
            }
            try {
                if (Get-Command -Name 'Invoke-KaanStateSnapshot' -ErrorAction SilentlyContinue) {
                    $snapRes = Invoke-KaanStateSnapshot
                    $snapOk = ($snapRes -eq $true) -or ($null -ne $snapRes -and $null -ne $snapRes.PSObject.Properties['Success'] -and $snapRes.Success -eq $true)
                }
            } catch {
                Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message "KaanUtil Snapshot olusturulamadi: $($_.Exception.Message)"
                $snapOk = $false
            }
            if (-not $rpOk -and -not $snapOk) {
                Write-KaanUiLog -Level 'ERROR' -Component 'AtlasProfile' -Message 'Islem oncesi Sistem Geri Yukleme Noktasi ve Snapshot alinamadigi icin Atlas profili uygulanmadi.'
                return [pscustomobject]@{
                    Success           = $false
                    Mode              = 'Apply'
                    DryRun            = $false
                    DefenderPreserved = $true
                    MitigationsKept   = $true
                    VbsDisabled       = $false
                    IsLaptop          = $isMobile
                    AppliedSubmodules = @()
                    FailedSubmodules  = @($selectedSubs.ToArray())
                    Message           = 'Zorunlu yedekleme kapisi basarisiz oldu.'
                }
            }
        }
    }

    $sleepStudyLogStates = [ordered]@{}
    $hibernationWasEnabled = if ($existingSaved -and $existingSaved.PSObject.Properties['HibernationWasEnabled']) { $existingSaved.HibernationWasEnabled } else { $null }
    $usbAcBackup = if ($existingSaved -and $existingSaved.PSObject.Properties['UsbSelectiveSuspendAc']) { $existingSaved.UsbSelectiveSuspendAc } else { $null }
    if ($existingSaved -and $existingSaved.SleepStudyLogs) {
        foreach ($lp in $existingSaved.SleepStudyLogs.PSObject.Properties) {
            $sleepStudyLogStates[$lp.Name] = [bool]$lp.Value
        }
    }

    foreach ($subId in $selectedSubs) {
        $sub = $cfg.Submodules.$subId
        $subOk = $true
        Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message "Atlas alt modulu uygulaniyor: $($sub.name) (DryRun=$isDryRun)"

        # 1. Paylasilan (tek-sahip) tweak'leri delege et
        foreach ($tk in @($sub.delegatedTweakKeys | Where-Object { $_ })) {
            if ($tk -eq 'WPFTweaksWin32PrioritySeparation') {
                if (-not (Set-KaanWin32PrioritySeparation -Mode 'BalancedGaming' -DryRun:$isDryRun)) { $subOk = $false }
            } elseif ($null -ne $syncRef -and $null -ne $syncRef.configs -and $null -ne $syncRef.configs.crysistweaks -and $syncRef.configs.crysistweaks.PSObject.Properties[$tk]) {
                if (-not (Invoke-KaanCrysisTweak -TweakKey $tk -DryRun:$isDryRun)) { $subOk = $false }
            } elseif ($null -ne $syncRef -and $null -ne $syncRef.configs -and $null -ne $syncRef.configs.crysisconfig -and $syncRef.configs.crysisconfig.PSObject.Properties[$tk] -and [string]$syncRef.configs.crysisconfig.$tk.function -eq 'Invoke-KaanCrysisTweak') {
                if (-not (Invoke-KaanCrysisTweak -TweakKey $tk -DryRun:$isDryRun)) { $subOk = $false }
            } elseif (Get-Command -Name 'Invoke-KaanTweak' -ErrorAction SilentlyContinue) {
                if (-not (Invoke-KaanTweak -TweakId $tk -DryRun:$isDryRun)) { $subOk = $false }
            }
        }

        # 2. Atlas'a ozgu benzersiz registry degerleri
        if ($sub.registry -and @($sub.registry).Count -gt 0) {
            $bundleVals = @($sub.registry | ForEach-Object {
                @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = $_.Value }
            })
            if (-not (Set-KaanPolicyBundle -BundleName "Atlas_$subId" -Values $bundleVals -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
        }

        # 3. Alt module ozel adimlar
        if ($subId -eq 'AtlasPowerTimer') {
            if ($DisableHibernation) {
                if ($isMobile -and -not $ApplyToBattery) {
                    Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message 'Dizustu algilandi: pil korumasi geregi Hibernation kapatilmadi.'
                } elseif ($isDryRun) {
                    Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] powercfg /hibernate off calistirilacak.'
                } else {
                    if ($null -eq $hibernationWasEnabled) {
                        $pwrProp = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Power' -Name 'HibernateEnabled' -ErrorAction SilentlyContinue
                        $hibernationWasEnabled = ($null -ne $pwrProp -and [int]$pwrProp.HibernateEnabled -ne 0)
                    }
                    $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
                    $hibOffRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/hibernate', 'off') -Component 'AtlasProfile' -What 'Hibernation kapatma'
                    if ($null -ne $hibOffRes -and $hibOffRes.PSObject.Properties['Success'] -and -not $hibOffRes.Success) { $subOk = $false }
                }
            }
            if ($isDryRun) {
                Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message "[DryRun] Atlas SleepStudy tanilama gunlukleri ve $(@($sub.sleepStudyTasks).Count) gorevi devre disi birakilacak."
            } else {
                $wevtutil = Join-Path $env:SystemRoot 'System32\wevtutil.exe'
                foreach ($logName in @($sub.sleepStudyLogs)) {
                    if (-not $sleepStudyLogStates.Contains($logName)) {
                        $logInfo = Invoke-KaanNativeTool -FilePath $wevtutil -Arguments @('gl', $logName, '/f:xml') -Component 'AtlasProfile' -What "wevtutil $logName oku"
                        $rxXml = [regex]::new('<enabled>\s*(true|false)\s*</enabled>', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
                        $rxKv  = [regex]::new('(?:enabled|etkin)\s*:\s*(true|false)', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
                        $mXml = if ($null -ne $logInfo -and $logInfo.Success) { $rxXml.Match([string]$logInfo.Output) } else { $null }
                        $mKv  = if ($null -ne $logInfo -and $logInfo.Success) { $rxKv.Match([string]$logInfo.Output) } else { $null }
                        if ($mXml -and $mXml.Success) {
                            $sleepStudyLogStates[$logName] = [string]::Equals($mXml.Groups[1].Value, 'true', [StringComparison]::OrdinalIgnoreCase)
                        } elseif ($mKv -and $mKv.Success) {
                            $sleepStudyLogStates[$logName] = [string]::Equals($mKv.Groups[1].Value, 'true', [StringComparison]::OrdinalIgnoreCase)
                        } else {
                            $sleepStudyLogStates[$logName] = $true
                        }
                    }
                    $logOffRes = Invoke-KaanNativeTool -FilePath $wevtutil -Arguments @('set-log', $logName, '/e:false') -Component 'AtlasProfile' -What "wevtutil $logName kapat"
                    if ($null -eq $logOffRes -or ($logOffRes.PSObject.Properties['Success'] -and -not $logOffRes.Success)) { $subOk = $false }
                }
                foreach ($taskFull in @($sub.sleepStudyTasks)) {
                    $splitIdx = $taskFull.LastIndexOf('\')
                    if ($splitIdx -le 0) { continue }
                    $tPath = $taskFull.Substring(0, $splitIdx + 1)
                    $tName = $taskFull.Substring($splitIdx + 1)
                    $existing = Get-ScheduledTask -TaskPath $tPath -TaskName $tName -ErrorAction SilentlyContinue
                    if ($null -ne $existing) {
                        if ($seenTaskKeys.Add($tPath + $tName)) {
                            $taskBackups.Add([pscustomobject]@{ TaskPath = $tPath; TaskName = $tName; State = [string]$existing.State })
                        }
                        try {
                            $null = Disable-ScheduledTask -TaskPath $tPath -TaskName $tName -ErrorAction Stop
                        } catch {
                            Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message "Zamanlanmis gorev devre disi birakilamadi ($taskFull): $($_.Exception.Message)"
                            $subOk = $false
                        }
                    }
                }
            }
        } elseif ($subId -eq 'AtlasLatencyHardware') {
            if (-not $isMobile -or $ApplyToBattery) {
                $dtVals = @($sub.desktopOnlyRegistry | ForEach-Object {
                    @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = $_.Value }
                })
                if ($dtVals.Count -gt 0) {
                    if (-not (Set-KaanPolicyBundle -BundleName 'AtlasPowerThrottling' -Values $dtVals -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
                }
                if (-not $isDryRun -and $sub.usbSelectiveSuspend) {
                    $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
                    if ($null -eq $usbAcBackup) {
                        $qRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/q', 'SCHEME_CURRENT', $sub.usbSelectiveSuspend.subgroup, $sub.usbSelectiveSuspend.setting) -Component 'AtlasProfile' -What 'USB secici askiya alma AC oku'
                        $hexMatches = [regex]::Matches([string]$qRes.Output, '0x([0-9a-fA-F]{8})', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
                        if ($qRes.Success -and $hexMatches.Count -ge 1) {
                            $usbAcBackup = [string]([Convert]::ToInt32($hexMatches[0].Groups[1].Value, 16))
                        }
                    }
                    $usbOffRes1 = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/setacvalueindex', 'SCHEME_CURRENT', $sub.usbSelectiveSuspend.subgroup, $sub.usbSelectiveSuspend.setting, '0') -Component 'AtlasProfile' -What 'USB secici askiya alma AC kapat'
                    $usbOffRes2 = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/setactive', 'SCHEME_CURRENT') -Component 'AtlasProfile' -What 'Aktif guc planini yenile'
                    if (($null -ne $usbOffRes1 -and $usbOffRes1.PSObject.Properties['Success'] -and -not $usbOffRes1.Success) -or ($null -ne $usbOffRes2 -and $usbOffRes2.PSObject.Properties['Success'] -and -not $usbOffRes2.Success)) { $subOk = $false }
                }
            } else {
                Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message 'Dizustu pil korumasi: PowerThrottling ve USB askiya alma atlandi.'
            }
        } elseif ($subId -eq 'AtlasPrivacyTelemetry') {
            if ($SecurityUpdatesOnly -and $sub.securityUpdatesOnlyRegistry) {
                $wuVals = @($sub.securityUpdatesOnlyRegistry | ForEach-Object {
                    @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = $_.Value }
                })
                if (-not (Set-KaanPolicyBundle -BundleName 'AtlasSecurityUpdatesOnly' -Values $wuVals -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
            }
            if ($isDryRun) {
                Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message "[DryRun] $(@($sub.scheduledTasks).Count) telemetri/CEIP gorevi devre disi birakilacak (Update/Defender gorevlerine dokunulmaz)."
            } else {
                foreach ($taskFull in @($sub.scheduledTasks)) {
                    $splitIdx = $taskFull.LastIndexOf('\')
                    if ($splitIdx -le 0) { continue }
                    $tPath = $taskFull.Substring(0, $splitIdx + 1)
                    $tName = $taskFull.Substring($splitIdx + 1)
                    $existing = Get-ScheduledTask -TaskPath $tPath -TaskName $tName -ErrorAction SilentlyContinue
                    if ($null -ne $existing) {
                        if ($seenTaskKeys.Add($tPath + $tName)) {
                            $taskBackups.Add([pscustomobject]@{ TaskPath = $tPath; TaskName = $tName; State = [string]$existing.State })
                        }
                        try {
                            $null = Disable-ScheduledTask -TaskPath $tPath -TaskName $tName -ErrorAction Stop
                        } catch {
                            Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message "Zamanlanmis gorev devre disi birakilamadi ($taskFull): $($_.Exception.Message)"
                            $subOk = $false
                        }
                    }
                }
            }
        } elseif ($subId -eq 'AtlasUsability') {
            $kb = $sub.keyboardModes.$KeyboardMode
            if ($null -ne $kb) {
                $kbVals = @(
                    @{ Path = 'HKCU:\Keyboard Layout\Toggle'; Name = 'Language Hotkey'; Type = 'String'; Value = [string]$kb.LanguageHotkey },
                    @{ Path = 'HKCU:\Keyboard Layout\Toggle'; Name = 'Layout Hotkey';   Type = 'String'; Value = [string]$kb.LayoutHotkey }
                )
                if (-not (Set-KaanPolicyBundle -BundleName 'AtlasKeyboardMode' -Values $kbVals -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
            }
        }

        if ($subOk) { $applied.Add($subId) } else { $failed.Add($subId) }
    }

    # Optional high-risk VBS/Core Isolation toggle (NEVER enabled by default!)
    $vbsChanged = $false
    if ($ConfirmDisableVbs) {
        $vbsVals = @($cfg.OptionalRiskyToggles.DisableVbsCoreIsolation.registry | ForEach-Object {
            @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = $_.Value }
        })
        if ($isDryRun) {
            Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message '[DryRun] UYARI: VBS / HVCI kapatma simule edilecek (yuksek risk, manuel onaylandi).'
            $vbsChanged = $true
        } elseif ($PSCmdlet.ShouldProcess('AtlasVbsDisable', 'VBS / HVCI bellek butunlugunu kapat (yuksek risk)')) {
            $vbsChanged = [bool](Set-KaanPolicyBundle -BundleName 'AtlasVbsDisable' -Values $vbsVals -Component 'AtlasProfile' -DryRun:$false)
            if (-not $vbsChanged) { $failed.Add('AtlasVbsDisable') }
        } else {
            $shouldProcessDeclined = $true
        }
    }

    if (-not $isDryRun -and ($taskBackups.Count -gt 0 -or $sleepStudyLogStates.Count -gt 0 -or $null -ne $hibernationWasEnabled -or $null -ne $usbAcBackup)) {
        try {
            if (Get-Command -Name 'Initialize-KaanStateDirectory' -ErrorAction SilentlyContinue) {
                $null = Initialize-KaanStateDirectory -Path $statePath -Component 'AtlasProfile'
            }
            ([pscustomobject]@{
                SavedAt               = (Get-Date).ToString('o')
                Tasks                 = $taskBackups.ToArray()
                SleepStudyLogs        = $sleepStudyLogStates
                HibernationWasEnabled = $hibernationWasEnabled
                UsbSelectiveSuspendAc = $usbAcBackup
            } | ConvertTo-Json -Depth 5) |
                Set-Content -LiteralPath $statePath -Encoding UTF8 -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message "Atlas gorev yedegi kaydedilemedi: $($_.Exception.Message)"
        }
    }

    return [pscustomobject]@{
        Success           = ($failed.Count -eq 0 -and -not ($shouldProcessDeclined -and $applied.Count -eq 0 -and -not $vbsChanged))
        Mode              = 'Apply'
        DryRun            = [bool]$isDryRun
        IsLaptop          = $isMobile
        DefenderPreserved = $true
        MitigationsKept   = $true
        VbsDisabled       = $vbsChanged
        AppliedSubmodules = $applied.ToArray()
        FailedSubmodules  = $failed.ToArray()
    }
}
