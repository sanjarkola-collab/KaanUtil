function Get-KaanAtlasProfileConfig {
    if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.atlas_profile) {
        return $sync.configs.atlas_profile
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

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $cfg = Get-KaanAtlasProfileConfig
    if ($null -eq $cfg) {
        return [pscustomobject]@{ Success = $false; Message = 'config/atlas_profile.json yuklenemedi.'; AppliedSubmodules = @(); FailedSubmodules = @($Submodules) }
    }

    $statePath = "$env:ProgramData\KaanToolbox\state\atlas-profile-state.json"
    $isMobile = if (Get-Command -Name 'Test-KaanIsMobileChassis' -ErrorAction SilentlyContinue) { [bool](Test-KaanIsMobileChassis) } else { $false }

    # Zorunlu yedekleme kapisi (uygulama oncesi)
    if (-not $Undo -and -not $SkipBackup) {
        if ($isDryRun) {
            Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] Islem oncesi Sistem Geri Yukleme Noktasi ve KaanUtil Snapshot simule edildi.'
        } else {
            if (Get-Command -Name 'Invoke-KaanRestorePoint' -ErrorAction SilentlyContinue) {
                $null = Invoke-KaanRestorePoint -Description 'KaanUtil_AtlasProfile_PreBackup' -DryRun:$false
            }
            if (Get-Command -Name 'Invoke-KaanStateSnapshot' -ErrorAction SilentlyContinue) {
                $null = Invoke-KaanStateSnapshot
            }
        }
    }

    $applied = [System.Collections.Generic.List[string]]::new()
    $failed = [System.Collections.Generic.List[string]]::new()
    $taskBackups = [System.Collections.Generic.List[object]]::new()

    if ($Undo) {
        # LIFO ters sira
        $orderedSubs = @($Submodules)
        [Array]::Reverse($orderedSubs)
        if ($ConfirmDisableVbs) {
            $vbsRegs = @($cfg.OptionalRiskyToggles.DisableVbsCoreIsolation.registry | ForEach-Object {
                @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = '__ABSENT__' }
            })
            if ($isDryRun) {
                Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] VBS/HVCI ayarlari geri alinacak.'
            } else {
                $null = Restore-KaanPolicyBundle -BundleName 'AtlasVbsDisable' -Defaults $vbsRegs -Component 'AtlasProfile' -DryRun:$false
            }
        }

        foreach ($subId in $orderedSubs) {
            $sub = $cfg.Submodules.$subId
            if ($null -eq $sub) { continue }
            $subOk = $true
            if ($sub.registry -and @($sub.registry).Count -gt 0) {
                $regDefs = @($sub.registry | ForEach-Object { @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = '__ABSENT__' } })
                if (-not (Restore-KaanPolicyBundle -BundleName "Atlas_$subId" -Defaults $regDefs -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
            }
            if ($subId -eq 'AtlasPowerTimer') {
                if ($isDryRun) {
                    Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] Atlas SleepStudy tanilama gunlukleri yeniden etkinlestirilecek.'
                } else {
                    $wevtutil = Join-Path $env:SystemRoot 'System32\wevtutil.exe'
                    foreach ($logName in @($sub.sleepStudyLogs)) {
                        $null = Invoke-KaanNativeTool -FilePath $wevtutil -Arguments @('set-log', $logName, '/e:true') -Component 'AtlasProfile' -What "wevtutil $logName ac"
                    }
                }
            }
            if ($subId -eq 'AtlasLatencyHardware') {
                if ($sub.desktopOnlyRegistry) {
                    $dtDefs = @($sub.desktopOnlyRegistry | ForEach-Object { @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = '__ABSENT__' } })
                    $null = Restore-KaanPolicyBundle -BundleName 'AtlasPowerThrottling' -Defaults $dtDefs -Component 'AtlasProfile' -DryRun:$isDryRun
                }
                if ($sub.usbSelectiveSuspend -and (-not $isMobile -or $ApplyToBattery)) {
                    if ($isDryRun) {
                        Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message '[DryRun] USB secici askiya alma AC varsayilanina (1) dondurulecek.'
                    } else {
                        $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
                        $null = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/setacvalueindex', 'SCHEME_CURRENT', $sub.usbSelectiveSuspend.subgroup, $sub.usbSelectiveSuspend.setting, '1') -Component 'AtlasProfile' -What 'USB secici askiya alma AC ac'
                        $null = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/setactive', 'SCHEME_CURRENT') -Component 'AtlasProfile' -What 'Aktif guc planini yenile'
                    }
                }
            }
            if ($subId -eq 'AtlasPrivacyTelemetry' -and $sub.securityUpdatesOnlyRegistry) {
                $wuDefs = @($sub.securityUpdatesOnlyRegistry | ForEach-Object { @{ Path = [string]$_.Path; Name = [string]$_.Name; Type = [string]$_.Type; Value = '__ABSENT__' } })
                $null = Restore-KaanPolicyBundle -BundleName 'AtlasSecurityUpdatesOnly' -Defaults $wuDefs -Component 'AtlasProfile' -DryRun:$isDryRun
            }
            if ($subId -eq 'AtlasUsability') {
                $kbDefs = @(
                    @{ Path = 'HKCU:\Keyboard Layout\Toggle'; Name = 'Language Hotkey'; Type = 'String'; Value = '1' },
                    @{ Path = 'HKCU:\Keyboard Layout\Toggle'; Name = 'Layout Hotkey';   Type = 'String'; Value = '2' }
                )
                if (-not (Restore-KaanPolicyBundle -BundleName 'AtlasKeyboardMode' -Defaults $kbDefs -Component 'AtlasProfile' -DryRun:$isDryRun)) { $subOk = $false }
            }
            $delegatedRev = @($sub.delegatedTweakKeys | Where-Object { $_ })
            [Array]::Reverse($delegatedRev)
            foreach ($tk in $delegatedRev) {
                if ($tk -eq 'WPFTweaksWin32PrioritySeparation') {
                    if (-not (Set-KaanWin32PrioritySeparation -Undo -DryRun:$isDryRun)) { $subOk = $false }
                } elseif (Test-Path -LiteralPath "variable:sync") {
                    if ($sync -and $sync.configs -and $sync.configs.crysistweaks -and $sync.configs.crysistweaks.PSObject.Properties[$tk]) {
                        if (-not (Invoke-KaanCrysisTweak -TweakKey $tk -Undo -DryRun:$isDryRun)) { $subOk = $false }
                    } elseif ($sync -and $sync.configs -and $sync.configs.crysisconfig -and $sync.configs.crysisconfig.PSObject.Properties[$tk] -and [string]$sync.configs.crysisconfig.$tk.function -eq 'Invoke-KaanCrysisTweak') {
                        if (-not (Invoke-KaanCrysisTweak -TweakKey $tk -Undo -DryRun:$isDryRun)) { $subOk = $false }
                    } elseif (Get-Command -Name 'Undo-KaanTweak' -ErrorAction SilentlyContinue) {
                        if (-not (Undo-KaanTweak -TweakId $tk -DryRun:$isDryRun)) { $subOk = $false }
                    }
                }
            }
            if ($subOk) { $applied.Add($subId) } else { $failed.Add($subId) }
        }

        if (-not $isDryRun -and (Test-Path -LiteralPath $statePath -PathType Leaf)) {
            try {
                $saved = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
                foreach ($tkRec in @($saved.Tasks)) {
                    if ($null -ne $tkRec -and [string]$tkRec.State -ne 'Disabled') {
                        Get-ScheduledTask -TaskPath ([string]$tkRec.TaskPath) -TaskName ([string]$tkRec.TaskName) -ErrorAction SilentlyContinue |
                            Enable-ScheduledTask -ErrorAction SilentlyContinue | Out-Null
                    }
                }
                Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue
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
    foreach ($subId in $Submodules) {
        $sub = $cfg.Submodules.$subId
        if ($null -eq $sub) { continue }
        if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess($subId, "AtlasOS guvenli profil alt modulunu uygula")) { continue }

        $subOk = $true
        Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message "Atlas alt modulu uygulaniyor: $($sub.name) (DryRun=$isDryRun)"

        # 1. Paylasilan (tek-sahip) tweak'leri delege et
        foreach ($tk in @($sub.delegatedTweakKeys | Where-Object { $_ })) {
            if ($tk -eq 'WPFTweaksWin32PrioritySeparation') {
                if (-not (Set-KaanWin32PrioritySeparation -Mode 'BalancedGaming' -DryRun:$isDryRun)) { $subOk = $false }
            } elseif ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.crysistweaks -and $sync.configs.crysistweaks.PSObject.Properties[$tk]) {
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
                    $powercfg = Join-Path $env:SystemRoot 'System32\powercfg.exe'
                    $null = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/hibernate', 'off') -Component 'AtlasProfile' -What 'Hibernation kapatma'
                }
            }
            if ($isDryRun) {
                Write-KaanUiLog -Level 'INFO' -Component 'AtlasProfile' -Message "[DryRun] Atlas SleepStudy tanilama gunlukleri ve $(@($sub.sleepStudyTasks).Count) gorevi devre disi birakilacak."
            } else {
                $wevtutil = Join-Path $env:SystemRoot 'System32\wevtutil.exe'
                foreach ($logName in @($sub.sleepStudyLogs)) {
                    $null = Invoke-KaanNativeTool -FilePath $wevtutil -Arguments @('set-log', $logName, '/e:false') -Component 'AtlasProfile' -What "wevtutil $logName kapat"
                }
                foreach ($taskFull in @($sub.sleepStudyTasks)) {
                    $splitIdx = $taskFull.LastIndexOf('\')
                    if ($splitIdx -le 0) { continue }
                    $tPath = $taskFull.Substring(0, $splitIdx + 1)
                    $tName = $taskFull.Substring($splitIdx + 1)
                    $existing = Get-ScheduledTask -TaskPath $tPath -TaskName $tName -ErrorAction SilentlyContinue
                    if ($null -ne $existing) {
                        $taskBackups.Add([pscustomobject]@{ TaskPath = $tPath; TaskName = $tName; State = [string]$existing.State })
                        Disable-ScheduledTask -TaskPath $tPath -TaskName $tName -ErrorAction SilentlyContinue | Out-Null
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
                    $null = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/setacvalueindex', 'SCHEME_CURRENT', $sub.usbSelectiveSuspend.subgroup, $sub.usbSelectiveSuspend.setting, '0') -Component 'AtlasProfile' -What 'USB secici askiya alma AC kapat'
                    $null = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('/setactive', 'SCHEME_CURRENT') -Component 'AtlasProfile' -What 'Aktif guc planini yenile'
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
                        $taskBackups.Add([pscustomobject]@{ TaskPath = $tPath; TaskName = $tName; State = [string]$existing.State })
                        Disable-ScheduledTask -TaskPath $tPath -TaskName $tName -ErrorAction SilentlyContinue | Out-Null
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
        } else {
            $vbsChanged = [bool](Set-KaanPolicyBundle -BundleName 'AtlasVbsDisable' -Values $vbsVals -Component 'AtlasProfile' -DryRun:$false)
        }
    }

    if (-not $isDryRun -and $taskBackups.Count -gt 0) {
        try {
            if (Get-Command -Name 'Initialize-KaanStateDirectory' -ErrorAction SilentlyContinue) {
                $null = Initialize-KaanStateDirectory -Path $statePath -Component 'AtlasProfile'
            }
            ([pscustomobject]@{ SavedAt = (Get-Date).ToString('o'); Tasks = $taskBackups.ToArray() } | ConvertTo-Json -Depth 5) |
                Set-Content -LiteralPath $statePath -Encoding UTF8 -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level 'WARN' -Component 'AtlasProfile' -Message "Atlas gorev yedegi kaydedilemedi: $($_.Exception.Message)"
        }
    }

    return [pscustomobject]@{
        Success           = ($failed.Count -eq 0)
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
