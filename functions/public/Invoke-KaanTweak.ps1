function Resolve-KaanTweakId {
    <#
    .SYNOPSIS
        Resolves a CLI/TUI/preset tweak ID (short alias, legacy key or config key) to its config entry.
    .DESCRIPTION
        Shared by Invoke-KaanTweak and Undo-KaanTweak so both directions resolve every ID the same
        way. Looks in tweaks, crysistweaks, crysisconfig and feature, in that order. Legacy keys
        of entries that were merged into a combobox resolve to that combobox plus a state name.
        Every lookup is OrdinalIgnoreCase: the default @{} comparer follows the current culture,
        and on Turkish Windows 'I' and 'i' are different letters.
    .OUTPUTS
        [pscustomobject] with Key, ConfigName, Entry, State and UndoState, or $null.
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$TweakId
    )

    if ([string]::IsNullOrWhiteSpace($TweakId)) { return $null }
    $id = $TweakId.Trim()
    $comparer = [System.StringComparer]::OrdinalIgnoreCase

    # Short IDs used by the TUI, ApplyAll, CrysisDayi batch and older presets, and keys that
    # were renamed or merged (one owner per setting). Every target exists in a config file.
    $aliasMap = [System.Collections.Generic.Dictionary[string, string]]::new($comparer)
    foreach ($pair in @(
            @("DisableTelemetry", "WPFTweaksTelemetry"),
            @("WPFTweaksKillTelemetry", "WPFTweaksTelemetry"),
            @("DisableWin11Ads", "WPFTweaksConsumerFeatures"),
            @("DisableConsumerFeatures", "WPFTweaksConsumerFeatures"),
            @("WPFTweaksDisableConsumerFeatures", "WPFTweaksConsumerFeatures"),
            @("DisableBingSearch", "WPFTweaksDisableStoreSearch"),
            @("DisableWidgets", "WPFTweaksWidget"),
            @("ClassicContextMenu", "WPFTweaksClassicContextMenu"),
            @("WPFTweaksRightClickMenu", "WPFTweaksClassicContextMenu"),
            @("ExplorerTweaks", "WPFTweaksDisableExplorerAutoDiscovery"),
            @("DisableDeliveryOptimization", "WPFTweaksDeliveryOptimization"),
            @("DisableNicPowerSaving", "WPFTweaksDisableNicPowerSaving"),
            @("DisableGameDvr", "WPFTweaksGameDVR"),
            @("EnableGameMode", "WPFToggleGameMode"),
            @("WPFTweaksEnableGameMode", "WPFToggleGameMode"),
            @("CleanTempFiles", "WPFTweaksDeleteTempFiles"),
            @("NextDnsDoH", "WPFCrysisNextDnsDoH"),
            @("WPFTweaksNextDnsDoH", "WPFCrysisNextDnsDoH"),
            @("WPFInstallNextDnsDoH", "WPFCrysisNextDnsDoH"),
            @("NextDnsStrict", "WPFCrysisNextDnsStrict"),
            @("WPFTweaksNextDnsStrict", "WPFCrysisNextDnsStrict"),
            @("WPFInstallNextDnsStrict", "WPFCrysisNextDnsStrict"),
            @("CloudflareDoH", "WPFCrysisCloudflareDoH"),
            @("WPFInstallCloudflareDoH", "WPFCrysisCloudflareDoH"),
            @("WPFInstallOfficeProPlus", "WPFCrysisOfficeProPlus"),
            @("WPFInstallKaanLicenses", "WPFCrysisKaanLicenses"),
            @("WPFInstallKaanSysmon", "WPFCrysisKaanSysmon"),
            @("WPFInstallSysmonModular", "WPFCrysisSysmonModular"),
            @("InstallSysmon", "WPFCrysisSysmonModular"),
            @("Sysmon", "WPFCrysisSysmonModular"),
            @("WPFTweaksInstallSysmon", "WPFCrysisSysmonModular"),
            @("CanaryDecoys", "WPFDeployCanarySentry"),
            @("WPFTweaksCanaryDecoys", "WPFDeployCanarySentry"),
            @("GoodbyeDpi", "WPFAutoSelectDpi"),
            @("WPFTweaksGoodbyeDpi", "WPFAutoSelectDpi"),
            @("DevPortsPreserve", "WPFRunDevPortAudit"),
            @("DevPortsProtect", "WPFRunDevPortAudit"),
            @("WPFTweaksDevPortsPreserve", "WPFRunDevPortAudit"),
            @("WPFTweaksDevPortsProtect", "WPFRunDevPortAudit"),
            @("TrimAudit", "WPFRunTrimAudit"),
            @("TrimOptimization", "WPFRunTrimAudit"),
            @("WPFTweaksTrimAudit", "WPFRunTrimAudit"),
            @("WPFTweaksTrimOptimization", "WPFRunTrimAudit"),
            @("WmiAudit", "WPFRunPersistenceScan"),
            @("WPFTweaksWmiAudit", "WPFRunPersistenceScan"),
            @("VbsHvciAudit", "WPFRunVbsAudit"),
            @("WPFTweaksVbsHvciAudit", "WPFRunVbsAudit"),
            @("AiRecallDebloat", "WPFTweaksRecallAiDisable"),
            @("AiDebloat", "WPFTweaksRecallAiDisable"),
            @("WPFTweaksAiRecallDebloat", "WPFTweaksRecallAiDisable"),
            @("LsaProtection", "WPFTweaksLsaProtection"),
            @("AsrTier1", "WPFTweaksAsrTier1"),
            @("AsrTier2", "WPFTweaksAsrTier2"),
            @("ClearDefenderExclusions", "WPFTweaksClearDefenderExclusions"),
            @("EnableLowLatencyNic", "WPFTweaksEnableLowLatencyNic"),
            @("HardenPSProfile", "WPFTweaksHardenPSProfile"),
            @("EnableMsiMode", "WPFTweaksEnableMsiMode"),
            @("MsiMode", "WPFTweaksEnableMsiMode"),
            @("DisableCpuParking", "WPFTweaksDisableCpuParking"),
            @("CpuParking", "WPFTweaksDisableCpuParking"),
            @("OptimizeTimerBcd", "WPFTweaksOptimizeTimerBcd"),
            @("TimerBcd", "WPFTweaksOptimizeTimerBcd"),
            @("BlockAdobeNet", "WPFAdobeShield"),
            @("WPFTweaksBlockAdobeNet", "WPFAdobeShield"),
            @("AdobeShield", "WPFAdobeShield"),
            @("WPFTweaksDisableLockscreen", "WPFToggleDisableLockscreen"),
            @("WPFTweaksPagefile", "WPFPagefileOptimize")
        )) {
        $aliasMap[$pair[0]] = $pair[1]
    }

    # Entries merged into a combobox: the legacy key selects one state, undo selects the default.
    $comboAliases = [System.Collections.Generic.Dictionary[string, object]]::new($comparer)
    $comboAliases["WPFTweaksDisableMpo"] = @{ Key = "WPFMultiplaneOverlay"; State = "Disabled (Compatibility)"; UndoState = "Enabled" }
    $comboAliases["DisableMpo"] = $comboAliases["WPFTweaksDisableMpo"]
    $comboAliases["WPFTweaksIPv46"] = @{ Key = "WPFTweaksIPv6Mode"; State = "IPv4 Oncelikli"; UndoState = "Varsayilan" }
    $comboAliases["WPFTweaksTeredo"] = @{ Key = "WPFTweaksIPv6Mode"; State = "Teredo Kapali"; UndoState = "Varsayilan" }
    $comboAliases["WPFTweaksDisableIPv6"] = @{ Key = "WPFTweaksIPv6Mode"; State = "IPv6 Kapali"; UndoState = "Varsayilan" }

    $state = $null
    $undoState = $null
    $lookupKeys = [System.Collections.Generic.List[string]]::new()
    if ($comboAliases.ContainsKey($id)) {
        $lookupKeys.Add([string]$comboAliases[$id].Key)
        $state = [string]$comboAliases[$id].State
        $undoState = [string]$comboAliases[$id].UndoState
    } else {
        $lookupKeys.Add($id)
        if ($aliasMap.ContainsKey($id)) { $lookupKeys.Add($aliasMap[$id]) }
        if (-not $id.StartsWith("WPF", [System.StringComparison]::OrdinalIgnoreCase)) {
            $lookupKeys.Add("WPFTweaks$id")
            $lookupKeys.Add("WPFTweak$id")
        }
    }

    if ($null -eq $sync -or $null -eq $sync.configs) { return $null }
    foreach ($configName in @("tweaks", "crysistweaks", "crysisconfig", "feature")) {
        $config = $sync.configs.$configName
        if ($null -eq $config) { continue }
        foreach ($key in $lookupKeys) {
            if ($key.StartsWith("_", [System.StringComparison]::Ordinal)) { continue }
            $entry = $null
            $entryKey = $null
            if ($config -is [System.Collections.IDictionary]) {
                foreach ($candidate in @($config.Keys)) {
                    if ([string]::Equals([string]$candidate, $key, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $entryKey = [string]$candidate
                        $entry = $config[$candidate]
                        break
                    }
                }
            } else {
                $property = $config.PSObject.Properties[$key]
                if ($null -ne $property) {
                    $entryKey = $property.Name
                    $entry = $property.Value
                }
            }
            if ($null -ne $entry) {
                return [pscustomobject]@{
                    Key        = $entryKey
                    ConfigName = $configName
                    Entry      = $entry
                    State      = $state
                    UndoState  = $undoState
                }
            }
        }
    }

    return $null
}

function Invoke-KaanTweakFunction {
    <#
    .SYNOPSIS
        Runs a config-named function ('function' / 'UndoFunction') and honours DryRun.
    .DESCRIPTION
        Many of these functions (feature buttons such as Invoke-WPFFixesNetwork) declare no
        -DryRun. A simple function silently swallows an unknown -DryRun and runs for real, and
        an advanced one throws, so -DryRun is passed only when the function declares it; in
        DryRun a function without it is logged and not called.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Name,
        [string]$Label,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ([string]::IsNullOrWhiteSpace($Label)) { $Label = $Name }

    $command = Get-Command -Name $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -eq $command) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Yapilandirmadaki fonksiyon bulunamadi: $Name ($Label)"
        return $false
    }

    $supportsDryRun = ($null -ne $command.Parameters -and $command.Parameters.ContainsKey("DryRun"))
    if ($isDryRun -and -not $supportsDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] $Name cagrilacak ($Label); fonksiyon DryRun desteklemedigi icin calistirilmadi."
        return $true
    }

    try {
        $functionResult = if ($supportsDryRun) { & $Name -DryRun:$isDryRun } else { & $Name }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Fonksiyon calistirilamadi ($Label): $($_.Exception.Message)"
        return $false
    }

    if (Test-KaanActionFailed $functionResult) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Fonksiyon basarisiz sonuc bildirdi: $Label"
        return $false
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Fonksiyon tamamlandi: $Label"
    return $true
}

function Invoke-KaanTweakScript {
    <#
    .SYNOPSIS
        Runs one InvokeScript/UndoScript text through the GUI script runner, DryRun aware.
    .OUTPUTS
        [bool] $true only when the runner reported success.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [string]$ScriptText,
        [string]$Name,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ([string]::IsNullOrWhiteSpace($ScriptText)) { return $true }

    $block = $null
    try {
        $block = [scriptblock]::Create($ScriptText)
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Betik ayristirilamadi ($Name): $($_.Exception.Message)"
        return $false
    }

    if ($isDryRun) {
        $firstLine = @($ScriptText -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_.Trim() -notlike '#*' } | Select-Object -First 1)
        $preview = if ($firstLine.Count -gt 0) { $firstLine[0].Trim() } else { "" }
        Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Betik calistirilacak ($Name): $preview"
        return $true
    }

    # The runner's own output may precede its verdict; only the last item is the verdict.
    $scriptResult = Invoke-WinUtilScript -ScriptBlock $block -Name $Name
    return (@($scriptResult)[-1] -eq $true)
}

function Clear-KaanTempFiles {
    <#
    .SYNOPSIS
        Deletes old items from the temp folders (the one implementation behind WPFTweaksDeleteTempFiles).
    .DESCRIPTION
        Covers %TEMP%, Windows\Temp, Windows\Prefetch and SoftwareDistribution\Download. Two
        guards, both from measured damage: nothing newer than 24 hours is removed (running
        agents, IDEs and package managers keep live session data there), and nothing under
        Get-KaanTrustedToolRoots is touched. Reparse points are never followed.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Gecici dosyalar temizlenecek (%TEMP%, Windows\Temp, Prefetch, SoftwareDistribution\Download; 24 saatten eski ogeler)."
        return $true
    }

    # A hard-coded "C:\Windows" would clean the wrong installation on dual-boot machines or
    # when the system drive is not C:.
    $tempPaths = @(
        $env:TEMP,
        (Join-Path $env:SystemRoot "Temp"),
        (Join-Path $env:SystemRoot "Prefetch"),
        (Join-Path $env:SystemRoot "SoftwareDistribution\Download")
    )
    $trustedToolRoots = Get-KaanTrustedToolRoots
    $ageCutoff = (Get-Date).AddHours(-24)
    $removed = 0
    $skipped = 0

    foreach ($tp in $tempPaths) {
        if ([string]::IsNullOrWhiteSpace($tp) -or -not (Test-Path -LiteralPath $tp)) { continue }
        try {
            $entries = @(Get-ChildItem -LiteralPath $tp -Force -ErrorAction SilentlyContinue)
            foreach ($entry in $entries) {
                if (Test-KaanTrustedToolPath -Path $entry.FullName -TrustedRoots $trustedToolRoots) {
                    $skipped++
                    continue
                }
                # A junction inside %TEMP% can point anywhere; -Recurse would follow it.
                if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                    $skipped++
                    continue
                }

                # LastWriteTime of a folder does not change when files inside it change, so the
                # newest of both stamps decides.
                $newestStamp = @($entry.LastWriteTime, $entry.CreationTime | Sort-Object -Descending)[0]
                if ($newestStamp -gt $ageCutoff) {
                    $skipped++
                    continue
                }

                # An old folder can hold a file written minutes ago; deleting it with the folder
                # would crash the process that owns it.
                if ($entry.PSIsContainer) {
                    $freshChild = $null
                    try {
                        $freshChild = Get-ChildItem -LiteralPath $entry.FullName -Recurse -Force -File -ErrorAction SilentlyContinue |
                            Where-Object { $_.LastWriteTime -gt $ageCutoff -or $_.CreationTime -gt $ageCutoff } |
                            Select-Object -First 1
                    } catch {
                        # A folder whose content cannot be read is left alone.
                        $freshChild = $entry
                    }
                    if ($null -ne $freshChild) {
                        $skipped++
                        continue
                    }
                }

                Remove-Item -LiteralPath $entry.FullName -Recurse -Force -ErrorAction SilentlyContinue
                if (-not (Test-Path -LiteralPath $entry.FullName)) { $removed++ }
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Gecici dosya temizligi basarisiz ($tp): $($_.Exception.Message)"
        }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Gecici dosyalar temizlendi: $removed oge silindi, $skipped oge korundu (24 saatten yeni, baglanti veya mesru arac dizini)."
    return $true
}

function Set-KaanComboTweakState {
    <#
    .SYNOPSIS
        Applies one state of a registry-backed tweaks.json combobox outside the GUI.
    .DESCRIPTION
        Uses the same engine as the combobox (Set-WinUtilRegistryComboState, which verifies the
        write and rolls back on failure), then runs the state's ComboScripts. Lets legacy keys that
        were merged into a combobox (WPFTweaksDisableMpo, WPFTweaksIPv46, ...) keep working.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$TweakKey,

        [Parameter(Mandatory)]
        [string]$State,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $entry = $null
    if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks) {
        $property = $sync.configs.tweaks.PSObject.Properties[$TweakKey]
        if ($null -ne $property) { $entry = $property.Value }
    }
    if ($null -eq $entry -or -not [string]::Equals([string]$entry.Type, "Combobox", [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey bir kayit defteri acilir listesi degil."
        return $false
    }

    $registry = @($entry.registry | Where-Object { $null -ne $_ -and $null -ne $_.Values })
    if ($registry.Count -eq 0 -or $null -eq $registry[0].Values.PSObject.Properties[$State]) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey icin gecersiz durum: '$State'."
        return $false
    }

    $scripts = @()
    if ($null -ne $entry.ComboScripts -and $null -ne $entry.ComboScripts.PSObject.Properties[$State]) {
        $scripts = @($entry.ComboScripts.PSObject.Properties[$State].Value | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    }

    if ($isDryRun) {
        foreach ($setting in $registry) {
            Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] $TweakKey = '$State': $($setting.Path)\$($setting.Name) -> $($setting.Values.PSObject.Properties[$State].Value)"
        }
        foreach ($scriptText in $scripts) {
            Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] $TweakKey = '$State': $scriptText"
        }
        return $true
    }

    try {
        Set-WinUtilRegistryComboState -Registry $registry -State $State
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey = '$State' uygulanamadi: $($_.Exception.Message)"
        return $false
    }

    $allScriptsOk = $true
    foreach ($scriptText in $scripts) {
        if (-not (Invoke-KaanTweakScript -ScriptText ([string]$scriptText) -Name "$TweakKey ($State)")) { $allScriptsOk = $false }
    }
    if (-not $allScriptsOk) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey = '$State' kayit defterine yazildi ama durum komutlarindan en az biri basarisiz."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "$TweakKey = '$State' uygulandi."
    return $true
}

function Invoke-KaanTweak {
    <#
    .SYNOPSIS
        Belirtilen Windows optimizasyon ve debloat ayarini uygular.
    .DESCRIPTION
        Kisa kimlikleri, eski anahtarlari ve tum yapilandirmalardaki (tweaks, crysistweaks,
        crysisconfig, feature) anahtarlari Resolve-KaanTweakId ile cozer ve ayari kendi
        motoruna devreder. Hicbir adim calismadiysa basari BILDIRILMEZ.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false, Position = 0)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$TweakId = "",

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ([string]::IsNullOrWhiteSpace($TweakId)) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Gecersiz veya bos TweakId saglandi."
        return $false
    }

    $resolved = Resolve-KaanTweakId -TweakId $TweakId
    if ($null -eq $resolved) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Tweak tanimi bulunamadi: $TweakId"
        return $false
    }

    $tweak = $resolved.Entry
    $resolvedTweakKey = $resolved.Key
    $tweakName = if ($tweak.Content -is [string] -and $tweak.Content) { $tweak.Content } else { $resolvedTweakKey }
    Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "Tweak uygulaniyor: $tweakName..."

    switch ($resolved.ConfigName) {
        "crysistweaks" {
            try {
                $customHandled = Invoke-KaanCrysisTweak -TweakKey $resolvedTweakKey -DryRun:$isDryRun
                if ($customHandled -ne $true) {
                    Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Crysis tweak basarisiz sonuc bildirdi: $resolvedTweakKey"
                    return $false
                }
                return $true
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Crysis tweak calistirilamadi ($resolvedTweakKey): $($_.Exception.Message)"
                return $false
            }
        }
        "crysisconfig" {
            try {
                $actionResult = Invoke-KaanCrysisConfigAction -ActionKey $resolvedTweakKey -DryRun:$isDryRun
                return (-not (Test-KaanActionFailed $actionResult))
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "CrysisConfig islemi calistirilamadi ($resolvedTweakKey): $($_.Exception.Message)"
                return $false
            }
        }
    }

    # tweaks.json comboboxes: only a state name says what to write
    if ([string]::Equals([string]$tweak.Type, "Combobox", [System.StringComparison]::OrdinalIgnoreCase)) {
        if ([string]::IsNullOrWhiteSpace($resolved.State)) {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$resolvedTweakKey bir acilir listedir; hangi durumun uygulanacagi belirtilmedi."
            return $false
        }
        return (Set-KaanComboTweakState -TweakKey $resolvedTweakKey -State $resolved.State -DryRun:$isDryRun)
    }

    # The one temp cleanup implementation (the tweaks.json InvokeScript calls it as well)
    if ([string]::Equals($resolvedTweakKey, "WPFTweaksDeleteTempFiles", [System.StringComparison]::OrdinalIgnoreCase)) {
        return (Clear-KaanTempFiles -DryRun:$isDryRun)
    }

    if ($tweak.function) {
        return (Invoke-KaanTweakFunction -Name ([string]$tweak.function) -Label $tweakName -DryRun:$isDryRun)
    }

    # Windows optional features have their own engine
    if ($tweak.PSObject.Properties['feature']) {
        return [bool](Invoke-KaanFeatureInstall -FeatureKey $resolvedTweakKey -DryRun:$isDryRun)
    }

    # SILENT SUCCESS (measured): this runner used to handle only registry and service, while
    # many tweaks.json entries carry InvokeScript and some nothing else. It then logged success
    # without doing anything. $executedSteps counts steps that really ran; zero means no
    # success is reported.
    $success = $true
    $executedSteps = 0

    foreach ($reg in @($tweak.registry)) {
        if ($null -eq $reg -or $null -ne $reg.Values) { continue }
        $executedSteps++
        $res = Set-KaanRegistry -Path $reg.Path -Name $reg.Name -Type $reg.Type -Value $reg.Value -Owner $resolvedTweakKey -DryRun:$isDryRun
        if (-not $res) { $success = $false }
    }

    foreach ($svc in @($tweak.service)) {
        if ($null -eq $svc) { continue }
        $executedSteps++
        $res = Set-KaanService -Name $svc.Name -StartupType $svc.StartupType -DryRun:$isDryRun
        if (-not $res) {
            # A service missing on this Windows edition is not a failure; Set-KaanService warned.
            if ($null -ne (Get-Service -Name ([string]$svc.Name) -ErrorAction SilentlyContinue)) { $success = $false }
        }
    }

    $appxPackages = @($tweak.appx | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    foreach ($pkg in $appxPackages) {
        $executedSteps++
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] AppX paketi kaldirilacak: $pkg"
            continue
        }
        $appxResult = Remove-WinUtilAPPX -Name $pkg
        if (@($appxResult)[-1] -ne $true) { $success = $false }
    }

    foreach ($scriptText in @($tweak.InvokeScript)) {
        if ([string]::IsNullOrWhiteSpace([string]$scriptText)) { continue }
        $executedSteps++
        if (-not (Invoke-KaanTweakScript -ScriptText ([string]$scriptText) -Name $resolvedTweakKey -DryRun:$isDryRun)) { $success = $false }
    }

    if ($executedSteps -eq 0) {
        $fieldList = ($tweak.PSObject.Properties.Name | Sort-Object) -join ', '
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bu tweak icin uygulanabilir adim bulunamadi, DESTEKLENMIYOR: $tweakName (alanlar: $fieldList)"
        return $false
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Tweak basariyla tamamlandi: $tweakName ($executedSteps adim)"
    } else {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Tweak tamamlanamadi: $tweakName"
    }
    return $success
}
