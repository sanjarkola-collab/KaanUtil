function Invoke-KaanEndpointHardening {
    <#
    .SYNOPSIS
        Defender ASR Kuralları (19 Microsoft Kuralı), LSA Koruması (RunAsPPL) ve Uç Nokta Sertleştirmesini uygular.
    .DESCRIPTION
        HardeningKitty, Harden-Windows-Security ve DoD STIG pratiklerine dayalı olarak kurumsal güvenlik matrisini uygular.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string[]]$AsrRuleKeys = @(
            "BlockVulnerableSignedDrivers",
            "BlockLsassCredentialTheft",
            "BlockWmiPersistence",
            "BlockObfuscatedScripts",
            "BlockScriptDownloadedExe",
            "BlockAdvancedRansomware",
            # Stealer teslimat zinciri (Office makro -> alt surec -> EXE, e-posta
            # eki) varsayilan sete DAHILDIR; bu uc kural katalogda Tier-2 olsa da
            # infostealer bulasmasinin en yaygin ilk adimlarini kapatir.
            "BlockOfficeChildProcesses",
            "BlockOfficeExecutableContent",
            "BlockEmailExecutableContent"
        ),
        [ValidateSet("Block", "Audit", "Off")][string]$AsrActionMode = "Block",
        # Katalogdaki 19 kuralin TAMAMINI uygular. Varsayilan $AsrRuleKeys listesi
        # 9 kural icerir (6 Tier-1 + 3 Office/e-posta teslimat kurali); "19 kural aktif"
        # diyen cagiranlarin bu anahtari gecmesi gerekir, aksi halde 9/19 koruma uygulanir.
        [switch]$AllAsrRules,
        # "Prevalans/yas olcutunu karsilamayan calistirilabilirleri engelle"
        # (01443614) kurali, KULLANICI KLASORUNE kurulan her yeni uygulamayi
        # engeller: VS Code, Discord, Electron guncelleyicileri ve yerel IDE'ler.
        # Kural Block modundayken kullanici dizinindeki mesru uygulamalar
        # "Erisim engellendi" ile acilmayabilir (Defender olay kimligi 1121).
        # Bu yuzden Block modunda VARSAYILAN OLARAK Warn'a dusurulur: koruma
        # korunur, kullaniciya sorulur ama mesru uygulama kirilmaz.
        # Kurali gercekten Block yapmak icin bu anahtari gecin.
        [switch]$AsrStrictUntrusted,
        [switch]$EnableLsaProtection,
        [switch]$ClearRiskyExclusions,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and (Get-Command Test-KaanAdminElevation -ErrorAction SilentlyContinue) -and -not (Test-KaanAdminElevation)) {
        Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Uç nokta sertleştirmesi Yönetici (Elevated/Administrator) hakları gerektirir."
        return $false
    }
    $success = $true
    Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "Uç nokta sertleştirmesi ve güvenlik kuralları uygulanıyor..."

    # 1. LSA Koruması (RunAsPPL)
    if ($EnableLsaProtection) {
        try {
            if (-not $isDryRun) {
                $saveResult = Save-KaanEndpointState -IncludeLsa -IncludeWDigest
                if ($saveResult -ne $true) { throw "LSA önceki durum kaydı oluşturulamadı." }
            }
            Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "LSA Bellek Koruması (RunAsPPL) etkinleştiriliyor..."

            # RunAsPPL = 2 (UEFI kilidi OLMADAN etkin). Deger 1 korumayi bir UEFI
            # degiskenine kilitler; kayit defterinden GERI ALINAMAZ ve bu aracin
            # "%100 guvenli geri alma" sozunu bozar. Deger 2 ayni LSASS surec
            # korumasini saglar, yalnizca kaldirilmasi mumkun kalir.
            $runAsPplResult = Set-KaanRegistry -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPL" -Type "DWord" -Value 2 -DryRun:$isDryRun
            $runAsPplBootResult = Set-KaanRegistry -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPLBoot" -Type "DWord" -Value 2 -DryRun:$isDryRun
            if ($runAsPplResult -ne $true -or $runAsPplBootResult -ne $true) { throw "LSA kayıtlarından biri yazılamadı." }

            # WDigest duz metin kimlik onbellegini kapat. Bu ANAHTAR BULUNMAZSA
            # Windows varsayilani guvenlidir, ancak bircok "optimizasyon" scripti
            # ve eski kurulum onu 1 birakir; o durumda Mimikatz/stealer LSASS'tan
            # PAROLAYI DUZ METIN okur. Acikca 0 yazmak tek garanti yoldur.
            $wdigestResult = Set-KaanRegistry -Path "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest" -Name "UseLogonCredential" -Type "DWord" -Value 0 -DryRun:$isDryRun
            if ($wdigestResult -ne $true) { throw "WDigest UseLogonCredential kaydı yazılamadı." }

            Write-KaanUiLog -Level "SUCCESS" -Component "Hardening" -Message "LSA RunAsPPL etkinleştirildi ve WDigest düz metin parola önbelleği kapatıldı."
        } catch {
            $success = $false
            Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "LSA koruması uygulanamadı: $($_.Exception.Message)"
        }
    }

    # 2. Resmi 19 Microsoft ASR Kural Kataloğu
    $asrCatalog = @{
        "BlockVulnerableSignedDrivers"       = "56a863a9-875e-4185-98a7-b882c64b5ce5"
        "BlockLsassCredentialTheft"          = "9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2"
        "BlockWmiPersistence"                = "e6db77e5-3df2-4cf1-b95a-636979351e5b"
        "BlockObfuscatedScripts"             = "5beb7efe-fd9a-4556-801d-275e5ffc04cc"
        "BlockScriptDownloadedExe"           = "d3e037e1-3eb8-44c8-a917-57927947596d"
        "BlockAdvancedRansomware"            = "c1db55ab-c21a-4637-bb3f-a12568109d35"
        "BlockAdobeReaderChildProcesses"     = "7674ba52-37eb-4a4f-a9a1-f0f9a1619a2c"
        "BlockOfficeChildProcesses"          = "d4f940ab-401b-4efc-aadc-ad5f3c50688a"
        "BlockOfficeMacroWin32Api"           = "92e97fa1-2edf-4476-bdd6-9dd0b4dddc7b"
        "BlockOfficeCodeInjection"           = "75668c1f-73b5-4cf0-bb93-3ecf5cb7cc84"
        "BlockOfficeExecutableContent"       = "3b576869-a4ec-4529-8536-b80a7769e899"
        "BlockOfficeCommAppChildProcesses"   = "26190899-1602-49e8-8b27-eb1d0a1ce869"
        "BlockEmailExecutableContent"        = "be9ba2d9-53ea-4cdc-84e5-9b1eeee46550"
        "BlockUntrustedExecutableCriterion"  = "01443614-cd74-433a-b99e-2ecdc07bfc25"
        "BlockPsExecWmiCommands"             = "d1e49aac-8f56-4280-b9ba-993a6d77406c"
        "BlockSafeModeReboot"                = "33ddedf1-c6e0-47cb-833e-de6133960387"
        "BlockUsbUnsignedProcesses"          = "b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4"
        "BlockImpersonatedSystemTools"       = "c0033c00-d16d-4114-a5a0-dc9b3a7d2ceb"
        "BlockWebshellCreation"              = "a8f5898e-1dc8-49a9-9878-85004b8a61e6"
    }

    if ($AllAsrRules) { $AsrRuleKeys = @($asrCatalog.Keys) }

    $appliedGuids = [System.Collections.Generic.List[string]]::new()
    foreach ($k in $AsrRuleKeys) {
        if ($asrCatalog.ContainsKey($k)) {
            $appliedGuids.Add($asrCatalog[$k])
        }
    }

    $actionValue = switch ($AsrActionMode) {
        "Block" { 1 }
        "Audit" { 2 }
        "Off"   { 0 }
        default { 1 }
    }

    # Kural basina eylem: Block (1) istendiginde (ve -AsrStrictUntrusted verilmediginde)
    #   - 01443614 (prevalans/yas olcutu) Warn'a (6) dusurulur.
    #   - Tier-2 yuksek yanlis-pozitif riskli kurallar (d1e49aac, c0033c00, b2b3f03d)
    #     Audit'e (2) yumusatilir.
    # -AsrStrictUntrusted gecilirse tamami Block (1) olarak uygulanir.
    $untrustedCriterionGuid = $asrCatalog["BlockUntrustedExecutableCriterion"]
    $tier2HighFpGuids = @(
        $asrCatalog["BlockPsExecWmiCommands"],
        $asrCatalog["BlockImpersonatedSystemTools"],
        $asrCatalog["BlockUsbUnsignedProcesses"]
    )
    $asrWarnValue = 6
    $asrAuditValue = 2
    $softenedUntrustedRule = $false
    $softenedTier2HighFp = $false
    $ruleActions = [System.Collections.Generic.List[int]]::new()
    foreach ($guid in $appliedGuids) {
        if ($actionValue -eq 1 -and -not $AsrStrictUntrusted -and $guid -ieq $untrustedCriterionGuid) {
            $ruleActions.Add($asrWarnValue)
            $softenedUntrustedRule = $true
        } elseif ($actionValue -eq 1 -and -not $AsrStrictUntrusted -and ($tier2HighFpGuids -contains $guid)) {
            $ruleActions.Add($asrAuditValue)
            $softenedTier2HighFp = $true
        } else {
            $ruleActions.Add($actionValue)
        }
    }

    if ($softenedUntrustedRule) {
        Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "'Prevalans/yas olcutunu karsilamayan calistirilabilirleri engelle' (01443614) kurali Block yerine UYARI (Warn) modunda uygulanıyor: bu kural kullanıcı klasörüne kurulan yeni uygulamaları (VS Code, Discord, Electron güncelleyicileri ve yerel geliştirme araçları) engelliyor. Block'a zorlamak için -AsrStrictUntrusted anahtarını kullanın."
    }
    if ($softenedTier2HighFp) {
        Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Yuksek yanlis-pozitif riskli Tier-2 ASR kurallari (d1e49aac, c0033c00, b2b3f03d) Block yerine DENETIM (Audit=2) modunda uygulaniyor. Block'a zorlamak icin -AsrStrictUntrusted kullanin."
    }

    if ($appliedGuids.Count -gt 0) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "[DryRun] $($appliedGuids.Count) adet Defender ASR kuralı ($AsrActionMode modunda) uygulanacak."
        } else {
            try {
                $saveResult = Save-KaanEndpointState -AsrGuids $appliedGuids.ToArray()
                if ($saveResult -ne $true) { throw "ASR önceki durum kaydı oluşturulamadı." }
                $actions = $ruleActions.ToArray()
                Add-MpPreference -AttackSurfaceReductionRules_Ids $appliedGuids.ToArray() -AttackSurfaceReductionRules_Actions $actions -ErrorAction Stop
                Write-KaanUiLog -Level "SUCCESS" -Component "Hardening" -Message "$($appliedGuids.Count) adet Defender ASR kuralı başarıyla etkinleştirildi! [$AsrActionMode Modu]"
            } catch {
                $success = $false
                Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "ASR kuralları uygulanamadı: $($_.Exception.Message)"
            }
        }
    }

    # 2b. PrintNightmare (PointAndPrint) sertlestirmesi: yalniz -EnableLsaProtection veya -AllAsrRules ile
    if ($EnableLsaProtection -or $AllAsrRules) {
        if (Get-Command Set-KaanPolicyBundle -ErrorAction SilentlyContinue) {
            $pnEntry = New-Object psobject
            $pnEntry | Add-Member -NotePropertyName Path -NotePropertyValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint'
            $pnEntry | Add-Member -NotePropertyName Name -NotePropertyValue 'RestrictDriverInstallationToAdministrators'
            $pnEntry | Add-Member -NotePropertyName Type -NotePropertyValue 'DWord'
            $pnEntry | Add-Member -NotePropertyName Value -NotePropertyValue 1
            $pnResult = Set-KaanPolicyBundle -BundleName "Endpoint_PrintNightmare" -Values @($pnEntry) -Component "Hardening" -DryRun:$isDryRun
            if ($pnResult -is [bool] -and -not $pnResult) {
                $success = $false
                Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "PrintNightmare (RestrictDriverInstallationToAdministrators) sertlestirmesi uygulanamadi."
            }
        }
    }

    # 3. Şüpheli Defender Muafiyetlerini Temizle
    if ($ClearRiskyExclusions) {
        Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "Defender muafiyetleri taranıyor..."
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "[DryRun] Kök dizin, Temp ve Downloads klasörü Defender muafiyetleri temizlenecek."
        } else {
            try {
                # Stop: with Defender unreadable (disabled, third-party AV) the cleanup did nothing
                # and the run still ended "basariyla tamamlandi"; the catch below reports it
                $pref = Get-MpPreference -ErrorAction Stop
                if ($pref -and $pref.ExclusionPath) {
                    # What counts as risky is Test-KaanRiskyExclusionPath (whole path segments only: a
                    # game folder such as 'D:\Games\Tempest' stays). A removed path is re-added from the
                    # record by the undo, so collect first, save, then remove: only a recorded path is restorable.
                    $riskyPaths = [System.Collections.Generic.List[string]]::new()
                    foreach ($ep in $pref.ExclusionPath) {
                        if (Test-KaanRiskyExclusionPath -Path ([string]$ep)) { $riskyPaths.Add([string]$ep) }
                    }
                    if ($riskyPaths.Count -gt 0) {
                        $saveResult = Save-KaanEndpointState -ExclusionPaths $riskyPaths
                        if ($saveResult -ne $true) { throw "Defender muafiyetleri icin onceki durum kaydi olusturulamadi." }
                        foreach ($ep in $riskyPaths) {
                            Remove-MpPreference -ExclusionPath $ep -ErrorAction Stop
                            Write-KaanUiLog -Level "SUCCESS" -Component "Hardening" -Message "Riskli Defender muafiyeti kaldırıldı: $ep"
                        }
                    }
                }
            } catch {
                $success = $false
                Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Defender muafiyetleri denetlenemedi: $($_.Exception.Message)"
            }
        }
    }

    if ($success) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Hardening" -Message "Uç nokta sertleştirmesi başarıyla tamamlandı!"
    }
    return $success
}
