function Undo-KaanTweak {
    <#
    .SYNOPSIS
        Uygulanmis bir Windows optimizasyon veya debloat ayarini geri alir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$TweakId,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $tweak = $null

    $aliasMap = @{
        "DisableTelemetry"            = "WPFTweaksTelemetry"
        "DisableWin11Ads"             = "WPFTweaksConsumerFeatures"
        "DisableConsumerFeatures"     = "WPFTweaksConsumerFeatures"
        "DisableBingSearch"           = "WPFTweaksDisableStoreSearch"
        "DisableWidgets"              = "WPFTweaksWidget"
        "ClassicContextMenu"          = "WPFTweaksRightClickMenu"
        "ExplorerTweaks"              = "WPFTweaksDisableExplorerAutoDiscovery"
        "DisableDeliveryOptimization" = "WPFTweaksDeliveryOptimization"
        "DisableNicPowerSaving"       = "WPFTweaksDisableNicPowerSaving"
        "DisableGameDvr"              = "WPFTweaksGameDVR"
        "CleanTempFiles"              = "WPFTweaksDeleteTempFiles"
        # Backwards-compatible CLI/preset alias; restore through the same
        # stateful Crysis tweak that now owns the NextDNS configuration.
        "NextDnsDoH"                  = "WPFTweaksNextDnsStrict"
        "NextDnsStrict"               = "WPFTweaksNextDnsStrict"
        "LsaProtection"               = "WPFTweaksLsaProtection"
        "AsrTier1"                    = "WPFTweaksAsrTier1"
        "AsrTier2"                    = "WPFTweaksAsrTier2"
        "CanaryDecoys"                = "WPFTweaksCanaryDecoys"
        "ClearDefenderExclusions"     = "WPFTweaksClearDefenderExclusions"
        "EnableLowLatencyNic"         = "WPFTweaksEnableLowLatencyNic"
        "GoodbyeDpi"                  = "WPFTweaksGoodbyeDpi"
        "HardenPSProfile"             = "WPFTweaksHardenPSProfile"
        "EnableGameMode"              = "WPFTweaksEnableGameMode"
        "DevPortsPreserve"            = "WPFTweaksDevPortsPreserve"
        "TrimAudit"                   = "WPFTweaksTrimAudit"
        "WmiAudit"                    = "WPFTweaksWmiAudit"
        "VbsHvciAudit"                = "WPFTweaksVbsHvciAudit"
        "EnableMsiMode"               = "WPFTweaksEnableMsiMode"
        "MsiMode"                     = "WPFTweaksEnableMsiMode"
        "DisableCpuParking"           = "WPFTweaksDisableCpuParking"
        "CpuParking"                  = "WPFTweaksDisableCpuParking"
        "OptimizeTimerBcd"            = "WPFTweaksOptimizeTimerBcd"
        "TimerBcd"                    = "WPFTweaksOptimizeTimerBcd"
        "AiRecallDebloat"             = "WPFTweaksAiRecallDebloat"
        "AiDebloat"                   = "WPFTweaksAiRecallDebloat"
        "InstallSysmon"               = "WPFTweaksInstallSysmon"
        "Sysmon"                      = "WPFTweaksInstallSysmon"
        # Eski preset/CLI kimliklerini geri alma tarafinda da uygulama ile
        # ayni kanonik Crysis anahtarlarina yonlendir.
        "BlockAdobeNet"               = "WPFAdobeShield"
        "WPFTweaksBlockAdobeNet"      = "WPFAdobeShield"
        "AdobeShield"                 = "WPFAdobeShield"
        "TrimOptimization"            = "WPFTweaksTrimAudit"
        "DevPortsProtect"             = "WPFTweaksDevPortsPreserve"
        "WPFTweaksNextDnsDoH"         = "WPFTweaksNextDnsStrict"
        "WPFTweaksTrimOptimization"   = "WPFTweaksTrimAudit"
        "WPFTweaksDevPortsProtect"    = "WPFTweaksDevPortsPreserve"
    }

    # ---- Ozel Dahili Tweak: DisableGameDvr (UYGULAMA tarafinin AYNASI) ----
    #
    # Invoke-KaanTweak.ps1:167-172 bu tweak'i BILDIRIMSEL config'ten DEGIL,
    # gomulu bir isleyiciyle uyguluyor. Geri alma tarafinda karsiligi YOKTU ve
    # 'WPFTweaksGameDVR' hicbir config dosyasinda TANIMLI DEGIL (olculdu:
    # tweaks.json / crysistweaks.json / feature.json -> bulunamadi). Dolayisiyla
    # Undo-KaanTweak "Tweak tanimi bulunamadi" deyip $false donuyor ve HICBIR
    # SEYI geri almiyordu. Invoke-KaanUndoAll.ps1:58 ile
    # Show-KaanRollbackMenu.ps1 "hepsini geri al" listelerinde bu kimlik VAR;
    # yani kullanici "geri alindi" ekranini gorurken GameDVR kapali kaliyordu.
    #
    # Geri alinan degerler:
    #   HKCU GameDVR_Enabled -> 1        (Windows varsayilani: acik)
    #   HKLM ...\GameDVR\AllowGameDVR -> SILINIR. Bu bir POLITIKA anahtaridir;
    #   1 yazmak "politikayla ZORLA acik" demektir ve orijinal durum degildir.
    #   Orijinal durum "politika yapilandirilmamis"tir.
    if ($TweakId -in @("DisableGameDvr", "WPFTweaksGameDVR")) {
        $gameDvrOk = $true
        if (-not (Set-KaanRegistry -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Type "DWord" -Value 1 -DryRun:$isDryRun)) { $gameDvrOk = $false }
        if (-not (Set-KaanRegistry -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" -Name "AllowGameDVR" -Type "DWord" -Value "<RemoveEntry>" -DryRun:$isDryRun)) { $gameDvrOk = $false }
        if ($gameDvrOk) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "GameDVR varsayilan durumuna geri alindi (politika kaldirildi)."
        } else {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "GameDVR geri alinamadi."
        }
        return $gameDvrOk
    }

    # Ozel Dahili Tweak: WPFAdobeShield / BlockAdobeNet (GERI ALMA)
    if ($TweakId -in @("WPFAdobeShield", "BlockAdobeNet", "WPFTweaksBlockAdobeNet", "AdobeShield")) {
        $adobeResult = Invoke-KaanAdobeShield -Undo -DryRun:$isDryRun
        if ($adobeResult -eq $false) { return $false }
        return $true
    }

    $lookupKeys = [System.Collections.Generic.List[string]]::new()
    $lookupKeys.Add($TweakId)
    if ($aliasMap.ContainsKey($TweakId)) { $lookupKeys.Add($aliasMap[$TweakId]) }
    if ($TweakId -notlike "WPF*") {
        $lookupKeys.Add("WPFTweaks$TweakId")
        $lookupKeys.Add("WPFTweak$TweakId")
    }

    # Search in configs
    $resolvedConfigName = $null
    $resolvedTweakKey = $null
    if ($sync -and $sync.configs) {
        foreach ($cfgName in @("tweaks", "crysistweaks", "feature")) {
            $cfgObj = $sync.configs.$cfgName
            if ($cfgObj) {
                foreach ($k in $lookupKeys) {
                    $matchedProperty = $cfgObj.PSObject.Properties[$k]
                    if ($null -ne $matchedProperty) {
                        $tweak = $matchedProperty.Value
                        $resolvedConfigName = $cfgName
                        $resolvedTweakKey = $matchedProperty.Name
                        break
                    }
                    if ($cfgObj -is [Collections.IDictionary] -and $cfgObj.Contains($k)) {
                        $tweak = $cfgObj[$k]
                        $resolvedConfigName = $cfgName
                        $resolvedTweakKey = $k
                        break
                    }
                }
            }
            if ($tweak) { break }
        }
    }

    $tweakName = if ($tweak -and $tweak.Content) { $tweak.Content } elseif ($tweak -and $tweak.name) { $tweak.name } else { $TweakId }
    Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "Tweak geri aliniyor: $tweakName..."

    if ($null -eq $tweak) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Tweak tanimi bulunamadi: $TweakId"
        return $false
    }

    if ($resolvedConfigName -eq "crysistweaks") {
        try {
            $customHandled = Invoke-KaanCrysisTweak -TweakKey $resolvedTweakKey -Undo -DryRun:$isDryRun
            if ($customHandled -ne $true) {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Crysis tweak geri alma basarisiz sonuc bildirdi: $resolvedTweakKey"
                return $false
            }
            return $true
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Crysis tweak geri alma calistirilamadi ($resolvedTweakKey): $($_.Exception.Message)"
            return $false
        }
    }

    if ($tweak.UndoFunction) {
        $fn = $tweak.UndoFunction
        if (Get-Command $fn -ErrorAction SilentlyContinue) {
            try {
                $functionResult = & $fn -DryRun:$isDryRun
                if ($functionResult -is [bool] -and -not $functionResult) {
                    Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Tweak geri alma fonksiyonu basarisiz sonuc bildirdi: $tweakName"
                    return $false
                }
                Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Tweak geri alma fonksiyonu tamamlandi: $tweakName"
                return $true
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Tweak geri alma fonksiyonu calistirilamadi ($tweakName): $($_.Exception.Message)"
                return $false
            }
        }
    }

    if ($tweak.PSObject.Properties['feature']) {
        return [bool](Invoke-KaanFeatureInstall -FeatureKey $resolvedTweakKey -Uninstall -DryRun:$isDryRun)
    }

    $success = $true

    # UYGULAMA TARAFIYLA AYNI SESSIZ BASARI KUSURU (bkz. Invoke-KaanTweak):
    # config/tweaks.json'daki 19 giris UndoScript tasiyor ve bu yurutucu onu
    # HIC calistirmiyordu. Yalnizca script tasiyan girislerde geri alma hicbir
    # sey yapmadan "basariyla geri alindi" yaziyordu - kullanici ayarin
    # kaldirildigini sanip devam ediyordu.
    $executedSteps = 0

    # Registry orijinal degerlerine dondur
    if ($tweak.registry) {
        foreach ($reg in $tweak.registry) {
            $executedSteps++
            $origVal = if ($reg.PSObject.Properties['OriginalValue']) { $reg.OriginalValue } else { "<RemoveEntry>" }
            $res = Set-KaanRegistry -Path $reg.Path -Name $reg.Name -Type $reg.Type -Value $origVal -DryRun:$isDryRun
            if (-not $res) { $success = $false }
        }
    }

    # Servis orijinal haline dondur
    if ($tweak.service) {
        foreach ($svc in $tweak.service) {
            $executedSteps++
            $origType = if ($svc.PSObject.Properties['OriginalType']) { $svc.OriginalType } else { "Automatic" }
            $res = Set-KaanService -Name $svc.Name -StartupType $origType -DryRun:$isDryRun
            if (-not $res) { $success = $false }
        }
    }

    # Bildirimsel geri alma scriptleri - GUI yolunun kullandigi AYNI yurutucu.
    if ($tweak.UndoScript) {
        foreach ($scriptText in @($tweak.UndoScript)) {
            if ([string]::IsNullOrWhiteSpace([string]$scriptText)) { continue }
            $executedSteps++
            $block = $null
            try {
                $block = [scriptblock]::Create([string]$scriptText)
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "UndoScript ayristirilamadi ($tweakName): $($_.Exception.Message)"
                $success = $false
                continue
            }
            if (-not (Invoke-WinUtilScript -ScriptBlock $block -Name $resolvedTweakKey -DryRun:$isDryRun)) { $success = $false }
        }
    }

    if ($executedSteps -eq 0) {
        # AppX kaldirma GERI ALINAMAZ; bunu "geri alindi" diye bildirmek yalan olur.
        $fieldList = ($tweak.PSObject.Properties.Name | Sort-Object) -join ', '
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bu tweak icin geri alma adimi TANIMLI DEGIL: $tweakName (alanlar: $fieldList)"
        return $false
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Tweak basariyla geri alindi: $tweakName ($executedSteps adim)"
    }
    return $success
}
