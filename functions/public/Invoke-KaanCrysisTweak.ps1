function Get-KaanAsrTierRuleKeys {
    <#
    .SYNOPSIS
        Returns the ASR rule keys of one tier from config/security.json.
    .DESCRIPTION
        config/security.json is the single source of the ASR catalogue: every rule carries its
        tier there, so the Tier 1 / Tier 2 CrysisTweaks never keep a second copy of the list.
        Returns an empty result (and logs an error) when the catalogue is not loaded, so the
        caller refuses the tweak instead of applying nothing and reporting success.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet(1, 2)]
        [int]$Tier
    )

    $rules = $null
    if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.security) {
        $rules = $sync.configs.security.AsrRules
    }
    if ($null -eq $rules) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "config/security.json AsrRules yuklenemedi; ASR katman $Tier uygulanmadi."
        return
    }

    foreach ($rule in $rules.PSObject.Properties) {
        if ($null -ne $rule.Value -and [int]$rule.Value.tier -eq $Tier) {
            $rule.Name
        }
    }
}

function Invoke-KaanCrysisTweak {
    <#
    .SYNOPSIS
        CrysisTweaks onay kutularini dogru parametrelerle calistirir.
    .DESCRIPTION
        Elle yazilmis bir dal yalniz bildirimsel veriyle (registry / service /
        ScheduledTask) ifade edilemeyen ayarlar icindir; diger her
        crysistweaks.json girdisi Invoke-KaanDeclarativeTweak ile uygulanir.

        crysistweaks.json'da OLMAYAN bir anahtar (eski kimlikler veya baska bir
        yapilandirmanin anahtari) Invoke-KaanTweak / Undo-KaanTweak'e devredilir:
        takma adlari ve diger yapilandirmalari onlar bilir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$TweakKey,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if (-not $Undo -and $null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.crysistweaks) {
        $crysisEntryProp = $sync.configs.crysistweaks.PSObject.Properties[$TweakKey]
        if ($null -ne $crysisEntryProp -and $null -ne $crysisEntryProp.Value -and (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue)) {
            $compat = Test-KaanTweakOsCompatibility -TweakEntry $crysisEntryProp.Value -TweakKey $TweakKey
            $isCompat = if ($null -ne $compat -and $null -ne $compat.PSObject.Properties['Compatible']) {
                [bool]$compat.Compatible
            } elseif ($null -ne $compat -and $null -ne $compat.PSObject.Properties['IsCompatible']) {
                [bool]$compat.IsCompatible
            } else {
                $true
            }
            if (-not $isCompat) {
                Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Tweak skipped ($TweakKey): $($compat.Reason)"
                return $true
            }
        }
    }

    $hasTxHelpers = [bool](Get-Command -Name 'Start-KaanRevertTransaction' -ErrorAction SilentlyContinue) -and
                    [bool](Get-Command -Name 'Add-KaanRevertStep' -ErrorAction SilentlyContinue) -and
                    [bool](Get-Command -Name 'Complete-KaanRevertTransaction' -ErrorAction SilentlyContinue)
    $hasActiveTx = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanActiveRevertTx']) -or ($null -ne $script:KaanActiveRevertTx)
    $localTx = $null
    if (-not $Undo -and -not $isDryRun -and $hasTxHelpers -and -not $hasActiveTx) {
        try { $localTx = Start-KaanRevertTransaction -Name $TweakKey } catch { $localTx = $null }
    }

    try {
    switch ($TweakKey) {
        "WPFTweaksLsaProtection" {
            if ($Undo) {
                $lsaResult = Restore-KaanEndpointState -IncludeLsa -DryRun:$isDryRun
                if (Test-KaanActionFailed $lsaResult) { return $false }
            } else {
                # Degerler config/security.json -> LsaProtection.registry icinden gelir (tek kaynak).
                # Deger 2 = UEFI kilidi OLMADAN etkin; 1 korumayi UEFI degiskenine kilitler ve
                # kayit defterinden geri alinamaz hale getirir.
                $lsaSection = $null
                if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.security) {
                    $lsaSection = $sync.configs.security.LsaProtection
                }
                $lsaValues = @(if ($null -ne $lsaSection) { @($lsaSection.registry) | Where-Object { $null -ne $_ } })
                if ($lsaValues.Count -eq 0) {
                    Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "config/security.json LsaProtection.registry yuklenemedi; LSA korumasi uygulanmadi."
                    return $false
                }
                if (-not $isDryRun) {
                    $saveResult = Save-KaanEndpointState -IncludeLsa
                    if (Test-KaanActionFailed $saveResult) { return $false }
                }
                foreach ($lsaValue in $lsaValues) {
                    $valueType = if ([string]::IsNullOrWhiteSpace([string]$lsaValue.Type)) { "DWord" } else { [string]$lsaValue.Type }
                    if (-not $isDryRun -and $hasTxHelpers) {
                        try { $null = Add-KaanRevertStep -TweakKey $TweakKey -Type 'Registry' -Path ([string]$lsaValue.Path) -Name ([string]$lsaValue.Name) -OriginalKind $valueType } catch { Write-Verbose $_.Exception.Message }
                    }
                    $writeResult = Set-KaanRegistry -Path ([string]$lsaValue.Path) -Name ([string]$lsaValue.Name) -Type $valueType -Value $lsaValue.Value -Owner $TweakKey -DryRun:$isDryRun
                    if (Test-KaanActionFailed $writeResult) { return $false }
                }
            }
        }
        "WPFTweaksAsrTier1" {
            $tierKeys = @(Get-KaanAsrTierRuleKeys -Tier 1)
            if ($tierKeys.Count -eq 0) { return $false }
            if ($Undo) { $hardeningResult = Undo-KaanEndpointHardening -AsrRuleKeys $tierKeys -DryRun:$isDryRun }
            else { $hardeningResult = Invoke-KaanEndpointHardening -AsrRuleKeys $tierKeys -DryRun:$isDryRun }
            if (Test-KaanActionFailed $hardeningResult) { return $false }
        }
        "WPFTweaksAsrTier2" {
            $tierKeys = @(Get-KaanAsrTierRuleKeys -Tier 2)
            if ($tierKeys.Count -eq 0) { return $false }
            # Kart "ONCE Audit modunda uygulanir" der: yanlis pozitif riski yuksek kurallar (PsExec/WMI,
            # kopyalanmis sistem araclari, USB) olay gunlugu incelenmeden Block'a alinmaz. Varsayilan
            # -AsrActionMode Block oldugu icin bu kurallar dogrudan engelleme modunda uygulaniyordu.
            if ($Undo) { $hardeningResult = Undo-KaanEndpointHardening -AsrRuleKeys $tierKeys -DryRun:$isDryRun }
            else { $hardeningResult = Invoke-KaanEndpointHardening -AsrRuleKeys $tierKeys -AsrActionMode "Audit" -DryRun:$isDryRun }
            if (Test-KaanActionFailed $hardeningResult) { return $false }
        }
        "WPFTweaksClearDefenderExclusions" {
            if ($Undo) {
                $restoreResult = Restore-KaanEndpointState -IncludeExclusions -DryRun:$isDryRun
                if (Test-KaanActionFailed $restoreResult) { return $false }
            } else {
                $hardeningResult = Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions -DryRun:$isDryRun
                if (Test-KaanActionFailed $hardeningResult) { return $false }
            }
        }
        "WPFTweaksEnableMsiMode" {
            if ($Undo) {
                $msiResult = Restore-KaanMsiMode -DryRun:$isDryRun
                if (Test-KaanActionFailed $msiResult) {
                    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
                        Get-KaanUnifiedBackupRoot
                    } elseif ($sync -and $sync.winutildir) {
                        Join-Path $sync.winutildir "backups"
                    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
                        Join-Path $env:LocalAppData "winutil\backups"
                    } else {
                        "$env:ProgramData\KaanToolbox\backups"
                    }
                    $legacyDir = if (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue) { Get-KaanLegacyBackupRoot } else { $null }
                    $hasBackup = ((Test-Path -LiteralPath $backupDir) -and @(Get-ChildItem -Path $backupDir -Filter 'MsiState_*.json' -ErrorAction SilentlyContinue).Count -gt 0) -or
                                 ((-not [string]::IsNullOrWhiteSpace($legacyDir)) -and (Test-Path -LiteralPath $legacyDir) -and @(Get-ChildItem -Path $legacyDir -Filter 'MsiState_*.json' -ErrorAction SilentlyContinue).Count -gt 0)
                    if (-not $hasBackup) {
                        Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "Geri yuklenecek MSI yedek dosyasi yok; ayar zaten uygulanmamis."
                        $msiResult = $true
                    } else {
                        return $false
                    }
                }
            }
            else { $msiResult = Enable-KaanMsiMode -Priority "Undefined" -DryRun:$isDryRun }
            if (Test-KaanActionFailed $msiResult) { return $false }
        }
        "WPFTweaksDisableCpuParking" {
            if ($Undo) { $cpuResult = Restore-KaanCpuParking -DryRun:$isDryRun }
            else { $cpuResult = Disable-KaanCpuParking -DryRun:$isDryRun }
            if (Test-KaanActionFailed $cpuResult) { return $false }
        }
        "WPFTweaksPowerThrottling" {
            if ($Undo) { $throttleResult = Restore-KaanPowerThrottling -DryRun:$isDryRun }
            else { $throttleResult = Invoke-KaanPowerThrottling -DryRun:$isDryRun }
            if (Test-KaanActionFailed $throttleResult) { return $false }
        }
        "WPFTweaksOptimizeTimerBcd" {
            if ($Undo) { $timerResult = Restore-KaanTimerResolutionBcd -DryRun:$isDryRun }
            else { $timerResult = Set-KaanTimerResolutionBcd -OptimizeBcd:$true -DryRun:$isDryRun }
            if (Test-KaanActionFailed $timerResult) { return $false }
        }
        "WPFTweaksDisableNicPowerSaving" {
            $networkResult = Set-KaanNetworkAdapterPolicy -Mode "PowerSaving" -Undo:$Undo -DryRun:$isDryRun
            if ($Undo -and (Test-KaanActionFailed $networkResult)) {
                $stateFile = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "state\network-adapter-policy.json" } else { "$env:ProgramData\KaanToolbox\state\network-adapter-policy.json" }
                $hasRecord = $false
                $corruptedState = $false
                if (Test-Path -LiteralPath $stateFile) {
                    try {
                        $rawState = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 -ErrorAction Stop
                        if ([string]::IsNullOrWhiteSpace($rawState)) {
                            throw "State file is empty or whitespace"
                        }
                        $parsedState = $rawState | ConvertFrom-Json -ErrorAction Stop
                        if ($parsedState -and @($parsedState.PowerSaving).Count -gt 0) { $hasRecord = $true }
                    } catch {
                        $corruptedState = $true
                        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "PowerSaving geri alma durum dosyasi okunamadi veya bozuk ($stateFile): $($_.Exception.Message)"
                    }
                }
                if (-not $hasRecord -and -not $corruptedState) {
                    Write-KaanUiLog -Level "INFO" -Component "Network" -Message "PowerSaving icin KaanUtil geri alma kaydi yok; ayar zaten uygulanmamis."
                    $networkResult = $true
                }
            }
            if (Test-KaanActionFailed $networkResult) { return $false }
        }
        "WPFTweaksEnableLowLatencyNic" {
            $networkResult = Set-KaanNetworkAdapterPolicy -Mode "LowLatencyRss" -Undo:$Undo -DryRun:$isDryRun
            if ($Undo -and (Test-KaanActionFailed $networkResult)) {
                $stateFile = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "state\network-adapter-policy.json" } else { "$env:ProgramData\KaanToolbox\state\network-adapter-policy.json" }
                $hasRecord = $false
                $corruptedState = $false
                if (Test-Path -LiteralPath $stateFile) {
                    try {
                        $rawState = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 -ErrorAction Stop
                        if ([string]::IsNullOrWhiteSpace($rawState)) {
                            throw "State file is empty or whitespace"
                        }
                        $parsedState = $rawState | ConvertFrom-Json -ErrorAction Stop
                        if ($parsedState -and @($parsedState.LowLatencyRss).Count -gt 0) { $hasRecord = $true }
                    } catch {
                        $corruptedState = $true
                        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "LowLatencyRss geri alma durum dosyasi okunamadi veya bozuk ($stateFile): $($_.Exception.Message)"
                    }
                }
                if (-not $hasRecord -and -not $corruptedState) {
                    Write-KaanUiLog -Level "INFO" -Component "Network" -Message "LowLatencyRss icin KaanUtil geri alma kaydi yok; ayar zaten uygulanmamis."
                    $networkResult = $true
                }
            }
            if (Test-KaanActionFailed $networkResult) { return $false }
        }
        "WPFTweaksWin32PrioritySeparation" {
            if (-not (Set-KaanForegroundPriority -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksMmcssResponsiveness" {
            if (-not (Set-KaanMmcssResponsiveness -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksMmcssGameTuning" {
            if ($Undo) { $mmcssResult = Restore-KaanMmcssTuning -DryRun:$isDryRun }
            else { $mmcssResult = Set-KaanMmcssTuning -DryRun:$isDryRun }
            if (Test-KaanActionFailed $mmcssResult) { return $false }
        }
        "WPFTweaksDiscordTokenProtector" {
            if ($Undo) { $tokenResult = Undo-KaanDiscordTokenProtector -DryRun:$isDryRun }
            else {
                $targets = @(if (Get-Command Get-KaanTokenProtectorTarget -ErrorAction SilentlyContinue) {
                    Get-KaanTokenProtectorTarget | Where-Object { Test-Path -LiteralPath $_.Folder -PathType Container }
                })
                if ($targets.Count -eq 0) {
                    Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "Discord, Telegram Desktop veya Session oturum klasoru bulunamadi; ayar atlandi."
                    $tokenResult = $true
                } else {
                    $tokenResult = Invoke-KaanDiscordTokenProtector -DryRun:$isDryRun
                }
            }
            if (Test-KaanActionFailed $tokenResult) { return $false }
        }
        "WPFTweaksCopilotRemove" {
            if (-not (Set-KaanCopilotState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksClickToDo" {
            if (-not (Set-KaanClickToDoState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksAppAiFeatures" {
            if (-not (Set-KaanAppAiFeatureState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksDeepAiDisable" {
            if (-not (Set-KaanDeepAiFeatureState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksRecallAiDisable" {
            if ($Undo) {
                if (-not (Undo-KaanRecallShield -DryRun:$isDryRun)) { return $false }
            } else {
                if (-not (Invoke-KaanRecallShield -DryRun:$isDryRun)) { return $false }
            }
        }
        "WPFTweaksOfgbAds" {
            if (-not (Set-KaanWindowsAdsState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksStevenBlackHosts" {
            if (-not (Install-KaanHostsShield -Variant "Base" -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksClassicContextMenu" {
            if ($Undo) {
                if (-not (Undo-KaanContextMenuTools -DryRun:$isDryRun)) { return $false }
            } else {
                if (-not (Set-KaanContextMenuTools -DryRun:$isDryRun)) { return $false }
            }
        }
        default {
            if (Test-KaanDeclarativeTweak -TweakKey $TweakKey) {
                return (Invoke-KaanDeclarativeTweak -TweakKey $TweakKey -Undo:$Undo -DryRun:$isDryRun)
            }

            $crysisTweaks = if ($null -ne $sync -and $null -ne $sync.configs) { $sync.configs.crysistweaks } else { $null }
            $isCrysisEntry = ($null -ne $crysisTweaks -and $null -ne $crysisTweaks.PSObject.Properties[$TweakKey])
            if (-not $isCrysisEntry -and -not [string]::IsNullOrWhiteSpace($TweakKey)) {
                # Eski bir kimlik (or. WPFTweaksDisableMpo) veya baska bir yapilandirmanin
                # anahtari: takma adlari cozen genel yola devredilir. Invoke-KaanTweak bu
                # fonksiyonu yalniz crysistweaks.json anahtarlariyla cagirir; dongu olusmaz.
                Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "$TweakKey CrysisTweaks anahtari degil; Invoke-KaanTweak ile cozuluyor."
                $delegated = if ($Undo) { Undo-KaanTweak -TweakId $TweakKey -DryRun:$isDryRun } else { Invoke-KaanTweak -TweakId $TweakKey -DryRun:$isDryRun }
                return (@($delegated)[-1] -eq $true)
            }

            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "CrysisTweak icin isleyici veya bildirimsel veri yok: $TweakKey"
            return $false
        }
    }

    return $true
    } finally {
        if ($null -ne $localTx) {
            try {
                $null = Complete-KaanRevertTransaction -Transaction $localTx
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Backup" -Message "Anlik geri alma yedegi yazilamadi ($TweakKey): $($_.Exception.Message)"
            }
        }
    }
}
