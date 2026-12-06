function Show-KaanSecurityMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde Defender ASR (19 Kural), LSA, Sysmon ve Uç Nokta Güvenlik Menüsünü yönetir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "🛡️ Güvenlik, ASR, LSA & Tehdit İzleme"

        # LSA Durumu
        $lsaVal = (Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPL" -ErrorAction SilentlyContinue).RunAsPPL
        $lsaStatus = if ($lsaVal -ge 1) { "[ETKİN]" } else { "[DEVRE DIŞI]" }
        $lsaColor = if ($lsaVal -ge 1) { "Green" } else { "Red" }

        # ASR Durumu
        # Ids.Count YAPILANDIRILMIS kurallari sayar, ETKIN olanlari degil:
        # Devre Disi (0) ve Denetim (2) kurallari da o listede durur ve hicbir
        # sey engellemez. Yalnizca Blok (1) gercek korumadir; Uyar (6) kismi.
        $asrCount = 0
        $asrWarn  = 0
        try {
            $pref = Get-MpPreference -ErrorAction SilentlyContinue
            if ($pref -and $pref.AttackSurfaceReductionRules_Ids) {
                $asrActions = @($pref.AttackSurfaceReductionRules_Actions)
                $asrCount = @($asrActions | Where-Object { [int]$_ -eq 1 }).Count
                $asrWarn  = @($asrActions | Where-Object { [int]$_ -eq 6 }).Count
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "Security" -Message "ASR kural sayisi okunamadi: $($_.Exception.Message)" }

        # Sysmon Durumu
        $sysmon = Get-KaanSysmonStatus

        Write-Host "  Mevcut Güvenlik Durumu:" -ForegroundColor Cyan
        Write-Host "  - LSA Bellek Koruması (RunAsPPL) : " -NoNewline -ForegroundColor Gray
        Write-Host $lsaStatus -ForegroundColor $lsaColor
        Write-Host "  - Etkin Defender ASR Kural Sayısı: " -NoNewline -ForegroundColor Gray
        $asrText = "$asrCount / 19 Kural (Blok)"
        if ($asrWarn -gt 0) { $asrText += " + $asrWarn Uyar" }
        Write-Host $asrText -ForegroundColor $(if ($asrCount -gt 0) { "Green" } else { "Yellow" })
        Write-Host "  - Sysmon Tehdit İzleme Servisi    : " -NoNewline -ForegroundColor Gray
        Write-Host $(if ($sysmon.Running) { "[ÇALIŞIYOR]" } elseif ($sysmon.Installed) { "[KURULU, DURDU]" } else { "[YÜKLÜ DEĞİL]" }) -ForegroundColor $(if ($sysmon.Running) { "Green" } else { "Yellow" })
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        Write-Host "  [1] Tam Güvenlik Sertleştirmesi (ASR Tier 1 & 2 + LSA + Muafiyet Temizliği)" -ForegroundColor White
        Write-Host "  [2] Defender ASR Tier 1 Kurallarını Uygula (Temel Savunma - Block Modu)" -ForegroundColor White
        Write-Host "  [3] Defender ASR Tier 2 Kurallarını Uygula (Office, E-posta, USB)" -ForegroundColor White
        Write-Host "  [4] LSA Bellek Korumasını Aç / Kapat (RunAsPPL)" -ForegroundColor White
        Write-Host "  [5] Sysmon Tehdit İzleme Baseline Kur (SwiftOnSecurity)" -ForegroundColor White
        Write-Host "  [6] Sysmon Servisini Kaldır" -ForegroundColor White
        Write-Host "  [7] Riskli Defender Muafiyetlerini Temizle (Kök Dizin / %TEMP%)" -ForegroundColor White
        Write-Host "  [8] Canary Bal Küpü Tuzaklarını Yerleştir (Ransomware Tuzağı)" -ForegroundColor White
        Write-Host "  [9] Tüm Güvenlik Ayarlarını Geri Al (Orijinal Duruma Dön)" -ForegroundColor Yellow
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  TEHDIT AVI VE EK KALKANLAR:" -ForegroundColor Yellow
        Write-Host " [10] Derin Tehdit Taraması (Stealer / RAT / başlangıç kalıntıları - salt okunur)" -ForegroundColor White
        Write-Host " [11] InfoStealer Nöbetçisi (Lumma, RedLine, Vidar tespiti ve temizliği)" -ForegroundColor White
        Write-Host " [12] Fidye Yazılımı Kalkanı (Denetimli Klasör Erişimi + Ağ Koruması)" -ForegroundColor White
        Write-Host " [13] Windows Recall / Yapay Zekâ Veri Toplama Kalkanı" -ForegroundColor White
        Write-Host " [14] LOLBAS ve Windows Script Host Kalkanı" -ForegroundColor White
        Write-Host " [15] Olay Günlüğü Denetimi (Güvenlik / Defender / Sistem - son 24 saat)" -ForegroundColor White
        Write-Host " [16] ASR Kural Durumu ve Son Engelleme Olayları Raporu" -ForegroundColor White
        Write-Host " [17] Anti-Stealer Kalkanını GERİ AL (LSA + ASR + ScriptBlock günlüğü)" -ForegroundColor Yellow
        Write-Host " [18] Microsoft Office Güvenlik Sertleştirmesi (Makro/Telemetri/ASR)" -ForegroundColor White
        Write-Host " [19] Fidye Yazılımı Kalkanını GERİ AL (önceki Defender ayarlarına dön)" -ForegroundColor Yellow
        Write-Host " [20] LOLBAS ve Windows Script Host Kalkanını GERİ AL" -ForegroundColor Yellow
        Write-Host " [21] Windows Recall / Yapay Zekâ Kalkanını GERİ AL (önceki duruma dön)" -ForegroundColor Yellow
        Write-Host " [22] Tarayıcı Oturum Kalkanı (App-Bound Encryption & Kısayol Sertleştirmesi)" -ForegroundColor White
        Write-Host " [23] Tarayıcı Oturum Kalkanını GERİ AL" -ForegroundColor Yellow
        Write-Host " [24] Canary Bal Küpü Tuzaklarını GERİ AL (Decommission)" -ForegroundColor Yellow
        Write-Host " [25] Microsoft Office Güvenlik Sertleştirmesini GERİ AL (Makro/Telemetri/ASR)" -ForegroundColor Yellow
        Write-Host " [26] Stealer Sentry V2 (Eklenti, Autorun, Görev & DLL Avcısı - salt okunur)" -ForegroundColor White
        Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Lütfen bir işlem seçiniz [0-26]"
        # $null (not ""): stdin is closed and no answer will come; leave instead of looping on it
        if ($null -eq $choice) { return }

        switch ($choice) {
            "0" { return }
            "1" {
                $asrKeys = @(
                    "BlockVulnerableSignedDrivers", "BlockLsassCredentialTheft", "BlockWmiPersistence",
                    "BlockObfuscatedScripts", "BlockScriptDownloadedExe", "BlockAdvancedRansomware",
                    "BlockAdobeReaderChildProcesses", "BlockOfficeChildProcesses", "BlockOfficeMacroWin32Api",
                    "BlockOfficeCodeInjection", "BlockUsbUnsignedProcesses", "BlockPsExecWmiCommands"
                )
                Invoke-KaanEndpointHardening -AsrRuleKeys $asrKeys -EnableLsaProtection -ClearRiskyExclusions -DryRun:$sync.DryRun
                Invoke-KaanCanarySentry -DeployDecoys -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "2" {
                $t1Keys = @("BlockVulnerableSignedDrivers", "BlockLsassCredentialTheft", "BlockWmiPersistence", "BlockObfuscatedScripts", "BlockScriptDownloadedExe", "BlockAdvancedRansomware")
                Invoke-KaanEndpointHardening -AsrRuleKeys $t1Keys -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "3" {
                $t2Keys = @("BlockAdobeReaderChildProcesses", "BlockOfficeChildProcesses", "BlockOfficeMacroWin32Api", "BlockOfficeCodeInjection", "BlockUsbUnsignedProcesses", "BlockPsExecWmiCommands")
                Invoke-KaanEndpointHardening -AsrRuleKeys $t2Keys -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "4" {
                # Bu dal onceden RunAsPPL'i YEDEK ALMADAN yaziyor, kapatirken de
                # degeri SILMEK yerine 0 yaziyordu (Kural 3: deger onceden yoksa
                # geri almada silinmelidir). Ayni islemin tweak tarafi
                # (WPFTweaksLsaProtection) zaten Save/Restore-KaanEndpointState
                # kullaniyor; menu de ayni sozlesmeye baglandi.
                if ($lsaVal -ge 1) {
                    # WDigest de LSA ile AYNI islemde yazildigi icin ayni kapsamda
                    # geri alinir; aksi halde UseLogonCredential=0 geride kalirdi.
                    $lsaUndo = Restore-KaanEndpointState -IncludeLsa -IncludeWDigest -DryRun:$sync.DryRun
                    if ($lsaUndo -is [bool] -and -not $lsaUndo) {
                        Write-Host "`n  LSA koruması geri alınamadı; ayrıntı için günlüğe bakın." -ForegroundColor Red
                    } else {
                        Write-Host "`n  LSA Bellek koruması devre dışı bırakıldı." -ForegroundColor Yellow
                    }
                } else {
                    # SURUCU UYUMLULUK UYARISI: LSA korumasi (PPL) altinda imzasiz
                    # veya uyumsuz ucuncu parti AV/EDR suruculeri LSASS'a
                    # baglanamaz; bazi urunler bu durumda acilis sorunu cikarir.
                    # Kullanici bunu bilerek onaylamalidir.
                    Write-Host "`n  [DIKKAT] LSA korumasi (RunAsPPL) etkinlestirilecek." -ForegroundColor Yellow
                    Write-Host "  Uyumsuz ucuncu parti AV/EDR suruculeri LSASS'a baglanamaz hale gelir." -ForegroundColor Yellow
                    Write-Host "  Deger 2 kullanilir: UEFI kilidi OLUSTURMAZ, bu menuden geri alinabilir." -ForegroundColor Yellow
                    $lsaConfirm = Read-Host "  Devam edilsin mi? (E/H)"
                    if ($lsaConfirm -notmatch '^(E|e|Y|y)$') {
                        Write-Host "  Islem iptal edildi." -ForegroundColor Cyan
                    } else {
                        # TEK KAYNAK: registry yazmalari burada TEKRARLANMAZ.
                        # Menu kendi Set-KaanRegistry cagrilarini yaptiginda
                        # RunAsPPL=1 yaziyordu, Invoke-KaanEndpointHardening ise 2;
                        # ayni ozellik giris noktasina gore FARKLI davraniyordu.
                        # Ayrica menu yolu WDigest sertlestirmesini hic uygulamiyordu.
                        $lsaApply = Invoke-KaanEndpointHardening -AsrRuleKeys @() -EnableLsaProtection -DryRun:$sync.DryRun
                        if ($lsaApply -is [bool] -and -not $lsaApply) {
                            Write-Host "`n  LSA koruması uygulanamadı; ayrıntı için günlüğe bakın." -ForegroundColor Red
                        } else {
                            Write-Host "`n  LSA Bellek koruması ve WDigest sertleştirmesi etkinleştirildi (yeniden başlatma sonrası aktif)." -ForegroundColor Green
                        }
                    }
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "5" {
                Install-KaanSysmon -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "6" {
                Uninstall-KaanSysmon -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "7" {
                Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "8" {
                Invoke-KaanCanarySentry -DeployDecoys -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "9" {
                Undo-KaanEndpointHardening -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            # --- Tehdit avi ve ek kalkanlar -------------------------------------
            # Bu yedi fonksiyon depoda TANIMLIYDI ama hicbir menu, buton veya
            # config girdisi onlari cagirmiyordu: kullanicinin erisemedigi
            # guvenlik ozellikleriydi. Erisim noktalari burada acildi.
            "10" {
                Invoke-KaanThreatScan -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "11" {
                Write-Host "`n  [DIKKAT] Nöbetçi, şüpheli süreçleri sonlandırabilir ve Discord kurulumunu" -ForegroundColor Yellow
                Write-Host "  dezenfekte edebilir (değiştirmeden önce zaman damgalı yedek alır)." -ForegroundColor Yellow
                $kill = Read-Host "  Şüpheli süreçler SONLANDIRILSIN mı? (E/H)"

                # SERTLESTIRME ARTIK AYRICA SORULUYOR.
                # Onceki surum bunu SESSIZCE uyguluyordu: kullanici "tarama" secip
                # ASR kurallarinin Block'a alinmasi ve Defender muafiyetlerinin
                # silinmesiyle karsilasiyordu. Olculen sonuc: kullanici klasorune
                # kurulu uygulamalar (VS Code, Electron uygulamalari vb.) acilmaz hale geliyordu.
                Write-Host "`n  [SISTEM DEGISIKLIGI] Sertlestirme; 19 ASR kuralini, LSA korumasini" -ForegroundColor Yellow
                Write-Host "  uygular ve riskli Defender muafiyetlerini SILER. Tarama icin GEREKLI DEGILDIR." -ForegroundColor Yellow
                $harden = Read-Host "  ASR/LSA sertleştirmesi de UYGULANSIN mı? (E/H, varsayılan H)"

                Invoke-KaanStealerSentry `
                    -KillUntrusted:($kill -match '^(E|e|Y|y)$') `
                    -ApplyHardening:($harden -match '^(E|e|Y|y)$') `
                    -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "12" {
                Invoke-KaanRansomwareShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "13" {
                Invoke-KaanRecallShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "21" {
                # [13] Recall kalkaninin geri alma karsiligi: yedekten onceki degerleri geri yazar.
                Undo-KaanRecallShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "14" {
                Invoke-KaanLolbasShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "15" {
                # Salt okunur rapor; DryRun parametresi YOKTUR (hicbir sey yazmaz).
                # Invoke-KaanEventLogAudit DUZ BIR DIZI dondurur ($findings.ToArray()),
                # sarmalayici nesne degil.
                $audit = @(Invoke-KaanEventLogAudit -Hours 24)
                if ($audit.Count -gt 0) {
                    Write-Host "`n  $($audit.Count) kayıt bulundu:" -ForegroundColor Yellow
                    foreach ($f in @($audit | Select-Object -First 25)) {
                        Write-Host ("   [{0}] {1} / {2} : {3}" -f $f.Severity, $f.LogName, $f.EventId, $f.Message) -ForegroundColor Gray
                    }
                } else {
                    Write-Host "`n  Dikkat çeken olay kaydı bulunamadı." -ForegroundColor Green
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "17" {
                # Uygula/geri-al SIMETRISI: Invoke-KaanAntiStealerShield
                # ([11] Stealer Sentry icinde -ApplyHardening'e "E" denerek
                # uygulanir) uygulanabiliyor ama geri alma karsiligi hicbir
                # menuden cagrilmiyordu.
                Undo-KaanAntiStealerShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "18" {
                Invoke-KaanOfficeHardening -IncludeAsr -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            # [12] ve [14] uygulanabiliyor ama geri alma karsiliklari hicbir
            # menuden cagrilmiyordu (uygula/geri-al simetrisi).
            "19" {
                Undo-KaanRansomwareShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "20" {
                Undo-KaanLolbasShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "22" {
                Invoke-KaanBrowserSessionShield -Harden -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "23" {
                Undo-KaanBrowserSessionShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "24" {
                Undo-KaanCanaryShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            # [18] could be applied but its undo was reachable from nowhere
            "25" {
                Invoke-KaanOfficeHardening -Undo -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            # [11] (V1) stays: it owns -KillUntrusted and the Discord cleanup; V2 is the read-only deep scan.
            "26" {
                Invoke-KaanStealerSentryV2 -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "16" {
                # Salt okunur rapor; DryRun parametresi YOKTUR.
                $asr = Get-KaanAsrStatus -MaxEvents 20
                if ($asr) {
                    Write-Host ("`n  ASR: Block={0}  Audit={1}  Kapali={2}" -f $asr.BlockModeCount, $asr.AuditModeCount, $asr.DisabledCount) -ForegroundColor Cyan
                    foreach ($e in @($asr.RecentEvents | Select-Object -First 20)) {
                        Write-Host ("   [{0}] {1} : {2}" -f $e.TimeCreated, $e.Type, $e.Message) -ForegroundColor Gray
                    }
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
        }
    }
}
