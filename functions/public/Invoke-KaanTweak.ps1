function Invoke-KaanTweak {
    <#
    .SYNOPSIS
        Belirtilen Windows optimizasyon ve debloat ayarini uygular.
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
        # Backwards-compatible CLI/preset alias; the old WPFTweaksNextDnsDoH
        # configuration ID was replaced by the stateful strict DNS action.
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
        # Eski preset/CLI kimlikleri yeni salt-okunur veya stateful islemlere
        # yonlendirilir. Tam WPF kimliklerini de kabul etmek, eski otomasyonlarin
        # sessizce "tanim bulunamadi" sonucuna dusmesini engeller.
        "BlockAdobeNet"               = "WPFAdobeShield"
        "WPFTweaksBlockAdobeNet"      = "WPFAdobeShield"
        "AdobeShield"                 = "WPFAdobeShield"
        "TrimOptimization"            = "WPFTweaksTrimAudit"
        "DevPortsProtect"             = "WPFTweaksDevPortsPreserve"
        "WPFTweaksNextDnsDoH"         = "WPFTweaksNextDnsStrict"
        "WPFTweaksTrimOptimization"   = "WPFTweaksTrimAudit"
        "WPFTweaksDevPortsProtect"    = "WPFTweaksDevPortsPreserve"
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
    Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "Tweak uygulaniyor: $tweakName..."

    # Ozel Dahili Tweak: CleanTempFiles / WPFTweaksDeleteTempFiles
    if ($TweakId -in @("CleanTempFiles", "WPFTweaksDeleteTempFiles")) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Gecici dosyalar temizlenecek (%TEMP%, Prefetch, SoftwareDistribution)"
            return $true
        }

        # Sabit "C:\Windows" cift onyuklemeli veya sistem surucusu C: olmayan
        # kurulumlarda YANLIS Windows kurulumundan silme yapardi.
        $tempPaths = @(
            $env:TEMP,
            (Join-Path $env:SystemRoot "Temp"),
            (Join-Path $env:SystemRoot "Prefetch"),
            (Join-Path $env:SystemRoot "SoftwareDistribution\Download")
        )
        # IKI KORUMA - HER IKISI DE OLCULEN ZARARA DAYANIR:
        #
        # 1) YAS FILTRESI: onceki surum %TEMP% agacini yas denetimi OLMADAN
        #    siliyordu. Calisan surecler (yapay zeka ajanlari, IDE'ler, tarayici
        #    otomasyonu, paket yoneticileri) oturum verilerini oraya yazar; bu
        #    dosyalari altlarindan silmek onlari coketirir. 24 saatten yeni olan
        #    hicbir sey silinmez - gercek cop zaten daha eskidir.
        # 2) MESRU ARAC IZIN LISTESI: Get-KaanTrustedToolRoots altindaki hicbir
        #    sey silinmez.
        $trustedToolRoots = Get-KaanTrustedToolRoots
        $ageCutoff = (Get-Date).AddHours(-24)
        $removed = 0
        $skipped = 0

        foreach ($tp in $tempPaths) {
            if (-not (Test-Path -LiteralPath $tp)) { continue }
            try {
                $entries = @(Get-ChildItem -LiteralPath $tp -Force -ErrorAction SilentlyContinue)
                foreach ($entry in $entries) {
                    if (Test-KaanTrustedToolPath -Path $entry.FullName -TrustedRoots $trustedToolRoots) {
                        $skipped++
                        continue
                    }
                    # REPARSE POINT / JUNCTION: icine GIRILMEZ. %TEMP% icindeki
                    # bir baglanti hedefi disariyi gosterebilir ve -Recurse
                    # baglantiyi izleyip hedefteki dosyalari silebilir.
                    if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                        $skipped++
                        continue
                    }

                    # LastWriteTime, bir dizinin ICINDEKI dosyalar degistiginde
                    # guncellenmez; CreationTime ile birlikte en YENI damgayi al ki
                    # aktif bir oturum dizini "eski" sanilmasin.
                    $newestStamp = @($entry.LastWriteTime, $entry.CreationTime | Sort-Object -Descending)[0]
                    if ($newestStamp -gt $ageCutoff) {
                        $skipped++
                        continue
                    }

                    # UST GIRDININ YASI YETMEZ. 25 saat once olusmus bir klasorun
                    # icinde 5 dakika once yazilmis bir dosya olabilir; onu
                    # klasorle birlikte silmek calisan bir sureci coketirir.
                    # Klasorler icin EN YENI ALT DOSYA damgasi da denetlenir.
                    if ($entry.PSIsContainer) {
                        $freshChild = $null
                        try {
                            $freshChild = Get-ChildItem -LiteralPath $entry.FullName -Recurse -Force -File -ErrorAction SilentlyContinue |
                                Where-Object { $_.LastWriteTime -gt $ageCutoff -or $_.CreationTime -gt $ageCutoff } |
                                Select-Object -First 1
                        } catch {
                            # Icerigi okunamayan bir dizin GUVENLI TARAFTA birakilir.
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
            } catch { Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Gecici dosya temizligi basarisiz ($tp): $($_.Exception.Message)" }
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Gecici dosyalar temizlendi: $removed oge silindi, $skipped oge korundu (24 saatten yeni veya mesru arac dizini)."
        return $true
    }

    # Ozel Dahili Tweak: DisableGameDvr
    if ($TweakId -in @("DisableGameDvr", "WPFTweaksGameDVR")) {
        Set-KaanRegistry -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Type "DWord" -Value 0 -DryRun:$isDryRun | Out-Null
        Set-KaanRegistry -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR" -Name "AllowGameDVR" -Type "DWord" -Value 0 -DryRun:$isDryRun | Out-Null
        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "GameDVR basariyla devre disi birakildi."
        return $true
    }

    # Ozel Dahili Tweak: DisableNicPowerSaving
    if ($TweakId -in @("DisableNicPowerSaving", "WPFTweaksDisableNicPowerSaving")) {
        $networkResult = Set-KaanNetworkAdapterPolicy -Mode "PowerSaving" -DryRun:$isDryRun
        if ($networkResult -ne $true) {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "NIC güç tasarrufu ayarları uygulanamadı."
            return $false
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Desteklenen NIC güç tasarrufu ayarları kapatıldı."
        return $true
    }

    # Ozel Dahili Tweak: WPFAdobeShield / BlockAdobeNet
    if ($TweakId -in @("WPFAdobeShield", "BlockAdobeNet", "WPFTweaksBlockAdobeNet", "AdobeShield")) {
        $adobeResult = Invoke-KaanAdobeShield -DryRun:$isDryRun
        if ($adobeResult -eq $false) { return $false }
        return $true
    }

    if ($null -eq $tweak) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Tweak tanimi bulunamadi: $TweakId"
        return $false
    }

    if ($resolvedConfigName -eq "crysistweaks") {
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

    # Fonksiyon varsa calistir
    if ($tweak.function) {
        $fn = $tweak.function
        if (Get-Command $fn -ErrorAction SilentlyContinue) {
            try {
                $functionResult = & $fn -DryRun:$isDryRun
                if ($functionResult -is [bool] -and -not $functionResult) {
                    Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Tweak fonksiyonu basarisiz sonuc bildirdi: $tweakName"
                    return $false
                }
                Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Tweak fonksiyonu tamamlandi: $tweakName"
                return $true
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Tweak fonksiyonu calistirilamadi ($tweakName): $($_.Exception.Message)"
                return $false
            }
        }
    }

    # Windows Istege Bagli Ozellikleri kendi motoruna devredilir; bu fonksiyonun
    # registry/servis yurutucusu onlari uygulayamaz.
    if ($tweak.PSObject.Properties['feature']) {
        return [bool](Invoke-KaanFeatureInstall -FeatureKey $resolvedTweakKey -DryRun:$isDryRun)
    }

    $success = $true

    # SESSIZ BASARI KUSURU (olculdu):
    #
    # Bu yurutucu YALNIZCA registry ve service alanlarini isliyordu. Oysa
    # config/tweaks.json'daki 66 girisin 25'i InvokeScript, 19'u UndoScript
    # tasiyor ve 11 giriste registry/service HIC YOK - eylemin tamami script.
    # Bu girisler icin asagidaki iki blok da hic calismiyor, $success $true
    # kaliyor ve fonksiyon "Tweak basariyla tamamlandi" yazip $true donuyordu.
    # Hicbir sey yapilmadan basari bildiriliyordu.
    #
    # Etkilenen CLI/TUI kimliklerinden bazilari (alias -> anahtar):
    #   DisableWidgets      -> WPFTweaksWidget
    #   DisableBingSearch   -> WPFTweaksDisableStoreSearch
    #   ClassicContextMenu  -> WPFTweaksRightClickMenu
    #   ExplorerTweaks      -> WPFTweaksDisableExplorerAutoDiscovery
    #
    # GUI yolu (Invoke-WinUtilTweaks) ayni JSON'un script bloklarini ZATEN
    # calistiriyordu; iki motor farkli davraniyordu. Ayni sinif hata daha once
    # Invoke-KaanFeatureInstall'da bulunup duzeltilmisti - bu onun ikizi.
    #
    # $executedSteps: gercekten bir mutasyon tasiyicisina ulasilip ulasilmadigini
    # sayar. Sifir kalirsa BASARI BILDIRILMEZ (Sifir-Plasebo kurali).
    $executedSteps = 0

    # Registry ayarlari
    if ($tweak.registry) {
        foreach ($reg in $tweak.registry) {
            $executedSteps++
            $res = Set-KaanRegistry -Path $reg.Path -Name $reg.Name -Type $reg.Type -Value $reg.Value -DryRun:$isDryRun
            if (-not $res) { $success = $false }
        }
    }

    # Servis ayarlari
    if ($tweak.service) {
        foreach ($svc in $tweak.service) {
            $executedSteps++
            $res = Set-KaanService -Name $svc.Name -StartupType $svc.StartupType -DryRun:$isDryRun
            if (-not $res) { $success = $false }
        }
    }

    # AppX kaldirma (crysistweaks.json'da bulunur)
    if ($tweak.appx) {
        foreach ($pkg in @($tweak.appx)) {
            $executedSteps++
            if (-not (Remove-WinUtilAPPX -Name $pkg -DryRun:$isDryRun)) { $success = $false }
        }
    }

    # Bildirimsel script adimlari - GUI yolunun kullandigi AYNI yurutucu.
    if ($tweak.InvokeScript) {
        foreach ($scriptText in @($tweak.InvokeScript)) {
            if ([string]::IsNullOrWhiteSpace([string]$scriptText)) { continue }
            $executedSteps++
            $block = $null
            try {
                $block = [scriptblock]::Create([string]$scriptText)
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "InvokeScript ayristirilamadi ($tweakName): $($_.Exception.Message)"
                $success = $false
                continue
            }
            if (-not (Invoke-WinUtilScript -ScriptBlock $block -Name $resolvedTweakKey -DryRun:$isDryRun)) { $success = $false }
        }
    }

    if ($executedSteps -eq 0) {
        # Bilinmeyen/desteklenmeyen sema: SESSIZCE GECILMEZ.
        $fieldList = ($tweak.PSObject.Properties.Name | Sort-Object) -join ', '
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bu tweak icin uygulanabilir adim bulunamadi, DESTEKLENMIYOR: $tweakName (alanlar: $fieldList)"
        return $false
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Tweak basariyla tamamlandi: $tweakName ($executedSteps adim)"
    }
    return $success
}
