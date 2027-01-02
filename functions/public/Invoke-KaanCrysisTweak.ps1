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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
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

    $syncRef = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    $isDryRun = $DryRun -or ($null -ne $syncRef -and $syncRef.DryRun -eq $true)

    $getCfgProp = {
        param($Obj, [string]$Name)
        if ($null -eq $Obj) { return $null }
        if ($Obj -is [System.Collections.IDictionary]) {
            if ($Obj.Contains($Name)) { return $Obj[$Name] }
            return $null
        }
        $p = $Obj.PSObject.Properties[$Name]
        if ($null -ne $p) { return $p.Value }
        return $null
    }
    $syncConfigs = & $getCfgProp $syncRef 'configs'
    $crysisTweaks = & $getCfgProp $syncConfigs 'crysistweaks'

    if (-not $Undo -and $null -ne $crysisTweaks) {
        $crysisEntry = & $getCfgProp $crysisTweaks $TweakKey
        if ($null -ne $crysisEntry -and (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue)) {
            $compat = Test-KaanTweakOsCompatibility -TweakEntry $crysisEntry -TweakKey $TweakKey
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
    $scriptActiveTx = if (Test-Path -LiteralPath 'variable:script:KaanActiveRevertTx' -ErrorAction SilentlyContinue) { $script:KaanActiveRevertTx } else { $null }
    $hasActiveTx = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef.Contains('KaanActiveRevertTx') -and $null -ne $syncRef['KaanActiveRevertTx']) -or ($null -ne $scriptActiveTx)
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
                    } elseif ($syncRef -and $syncRef.winutildir) {
                        Join-Path $syncRef.winutildir "backups"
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
        "WPFTweaksOptimizeTimerBcd" {
            if ($Undo) { $timerResult = Restore-KaanTimerResolutionBcd -DryRun:$isDryRun }
            else { $timerResult = Set-KaanTimerResolutionBcd -OptimizeBcd:$true -DryRun:$isDryRun }
            if (Test-KaanActionFailed $timerResult) { return $false }
        }
        "WPFTweaksDisableNicPowerSaving" {
            $networkResult = Set-KaanNetworkAdapterPolicy -Mode "PowerSaving" -Undo:$Undo -DryRun:$isDryRun
            if ($Undo -and (Test-KaanActionFailed $networkResult)) {
                $stateCandidates = [System.Collections.Generic.List[string]]::new()
                $isIsolatedTestDir = $false
                if ($syncRef -and $syncRef.winutildir) {
                    $wd = [string]$syncRef.winutildir
                    $tempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath()).TrimEnd('\') + '\'
                    $wdFull = try { [System.IO.Path]::GetFullPath($wd) } catch { $wd }
                    $isIsolatedTestDir = ($wd -like '*TestDrive*') -or $wdFull.StartsWith($tempRoot, [System.StringComparison]::OrdinalIgnoreCase)
                    $stateCandidates.Add((Join-Path $wd "state\network-adapter-policy.json"))
                }
                $pdStatePath = "$env:ProgramData\KaanToolbox\state\network-adapter-policy.json"
                if (-not $isIsolatedTestDir -and -not $stateCandidates.Contains($pdStatePath)) {
                    $stateCandidates.Add($pdStatePath)
                }
                $hasRecord = $false
                $corruptedState = $false
                foreach ($stateFile in $stateCandidates) {
                    if (-not (Test-Path -LiteralPath $stateFile)) { continue }
                    if ([string]::Equals($stateFile, $pdStatePath, [System.StringComparison]::OrdinalIgnoreCase) -and (Get-Command -Name 'Test-KaanStateFileUsable' -ErrorAction SilentlyContinue)) {
                        if (-not (Test-KaanStateFileUsable -Path $stateFile -Component 'Network')) {
                            $corruptedState = $true
                            continue
                        }
                    }
                    try {
                        $rawState = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 -ErrorAction Stop
                        if ([string]::IsNullOrWhiteSpace($rawState)) {
                            throw "State file is empty or whitespace"
                        }
                        $parsedState = $rawState | ConvertFrom-Json -ErrorAction Stop
                        if ($parsedState -and $null -ne $parsedState.PSObject.Properties['PowerSaving'] -and @($parsedState.PowerSaving | Where-Object { $null -ne $_ }).Count -gt 0) { $hasRecord = $true; break }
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
                $stateCandidates = [System.Collections.Generic.List[string]]::new()
                $isIsolatedTestDir = $false
                if ($syncRef -and $syncRef.winutildir) {
                    $wd = [string]$syncRef.winutildir
                    $tempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath()).TrimEnd('\') + '\'
                    $wdFull = try { [System.IO.Path]::GetFullPath($wd) } catch { $wd }
                    $isIsolatedTestDir = ($wd -like '*TestDrive*') -or $wdFull.StartsWith($tempRoot, [System.StringComparison]::OrdinalIgnoreCase)
                    $stateCandidates.Add((Join-Path $wd "state\network-adapter-policy.json"))
                }
                $pdStatePath = "$env:ProgramData\KaanToolbox\state\network-adapter-policy.json"
                if (-not $isIsolatedTestDir -and -not $stateCandidates.Contains($pdStatePath)) {
                    $stateCandidates.Add($pdStatePath)
                }
                $hasRecord = $false
                $corruptedState = $false
                foreach ($stateFile in $stateCandidates) {
                    if (-not (Test-Path -LiteralPath $stateFile)) { continue }
                    if ([string]::Equals($stateFile, $pdStatePath, [System.StringComparison]::OrdinalIgnoreCase) -and (Get-Command -Name 'Test-KaanStateFileUsable' -ErrorAction SilentlyContinue)) {
                        if (-not (Test-KaanStateFileUsable -Path $stateFile -Component 'Network')) {
                            $corruptedState = $true
                            continue
                        }
                    }
                    try {
                        $rawState = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 -ErrorAction Stop
                        if ([string]::IsNullOrWhiteSpace($rawState)) {
                            throw "State file is empty or whitespace"
                        }
                        $parsedState = $rawState | ConvertFrom-Json -ErrorAction Stop
                        if ($parsedState -and $null -ne $parsedState.PSObject.Properties['LowLatencyRss'] -and @($parsedState.LowLatencyRss | Where-Object { $null -ne $_ }).Count -gt 0) { $hasRecord = $true; break }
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
        "WPFTweaksMmcssGameTuning" {
            if ($Undo) { $mmcssResult = Restore-KaanMmcssTuning -DryRun:$isDryRun }
            else { $mmcssResult = Set-KaanMmcssTuning -DryRun:$isDryRun }
            if (Test-KaanActionFailed $mmcssResult) { return $false }
        }
        "WPFTweaksDeepAiDisable" {
            if (-not (Set-KaanDeepAiFeatureState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksOfgbAds" {
            if (-not (Set-KaanWindowsAdsState -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFTweaksWin32PrioritySeparation" {
            if ($Undo) {
                if (-not (Set-KaanWin32PrioritySeparation -Undo -DryRun:$isDryRun)) { return $false }
            } else {
                if (-not (Set-KaanWin32PrioritySeparation -Mode 'BalancedGaming' -DryRun:$isDryRun)) { return $false }
            }
        }
        "WPFTweaksIrqAffinity" {
            if (-not (Set-KaanIrqAffinity -Undo:$Undo -DryRun:$isDryRun)) { return $false }
        }
        "WPFMultiplaneOverlay" {
            if ($Undo) {
                if (-not (Set-KaanMpoState -Undo -DryRun:$isDryRun)) { return $false }
            } else {
                if (-not (Set-KaanMpoState -DisableMpo -DryRun:$isDryRun)) { return $false }
            }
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

            $isCrysisEntry = ($null -ne $crysisTweaks -and $null -ne (& $getCfgProp $crysisTweaks $TweakKey))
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
