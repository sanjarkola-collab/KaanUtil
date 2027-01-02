function Show-KaanSecurityMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde Defender ASR, LSA ve temel uç nokta güvenlik sertleştirmesini yönetir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "Güvenlik, ASR & LSA Sertleştirme"

        $lsaVal = (Get-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPL" -ErrorAction SilentlyContinue).RunAsPPL
        $lsaStatus = if ($null -ne $lsaVal -and [int]$lsaVal -ge 1) { "[ETKİN]" } else { "[DEVRE DIŞI]" }
        $lsaColor = if ($null -ne $lsaVal -and [int]$lsaVal -ge 1) { "Green" } else { "Yellow" }

        $asrCount = 0
        $asrWarn = 0
        try {
            $pref = Get-MpPreference -ErrorAction SilentlyContinue
            if ($pref -and $pref.AttackSurfaceReductionRules_Ids) {
                $asrActions = @($pref.AttackSurfaceReductionRules_Actions)
                $asrCount = @($asrActions | Where-Object { [int]$_ -eq 1 }).Count
                $asrWarn = @($asrActions | Where-Object { [int]$_ -eq 6 }).Count
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "Security" -Message "ASR kural sayisi okunamadi: $($_.Exception.Message)"
        }

        Write-Host "  Mevcut Güvenlik Durumu:" -ForegroundColor Cyan
        Write-Host "  - LSA Bellek Koruması (RunAsPPL) : " -NoNewline -ForegroundColor Gray
        Write-Host $lsaStatus -ForegroundColor $lsaColor
        Write-Host "  - Etkin Defender ASR Kural Sayısı: " -NoNewline -ForegroundColor Gray
        $asrText = "$asrCount / 19 Kural (Blok)"
        if ($asrWarn -gt 0) { $asrText += " + $asrWarn Uyar" }
        Write-Host $asrText -ForegroundColor $(if ($asrCount -gt 0) { "Green" } else { "Yellow" })
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        Write-Host "  [1] Defender ASR Tier 1 Kurallarını Uygula (Önerilen Güvenli Kurallar)" -ForegroundColor White
        Write-Host "  [2] Defender ASR Tier 2 Kurallarını Uygula (Office, E-posta, USB)" -ForegroundColor White
        Write-Host "  [3] LSA Bellek Korumasını Aç / Kapat (RunAsPPL - Anti-Cheat Uyarılı)" -ForegroundColor White
        Write-Host "  [4] Riskli Defender Muafiyetlerini Temizle (Kök Dizin / %TEMP%)" -ForegroundColor White
        Write-Host "  [5] Tüm Güvenlik Sertleştirme Ayarlarını Geri Al" -ForegroundColor Yellow
        Write-Host "  [6] Windows Recall / Yapay Zekâ Veri Toplama Kalkanı" -ForegroundColor White
        Write-Host "  [7] Windows Recall / Yapay Zekâ Kalkanını GERİ AL" -ForegroundColor Yellow
        Write-Host "  [8] Olay Günlüğü Denetimi (Güvenlik / Defender / Sistem - son 24 saat)" -ForegroundColor White
        Write-Host "  [9] ASR Kural Durumu Raporu" -ForegroundColor White
        Write-Host " [10] Microsoft Office Güvenlik Sertleştirmesi (Makro/Telemetri)" -ForegroundColor White
        Write-Host " [11] Microsoft Office Güvenlik Sertleştirmesini GERİ AL" -ForegroundColor Yellow
        Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Lütfen bir işlem seçiniz [0-11]"
        if ($null -eq $choice) { return }

        switch ($choice) {
            "0" { return }
            "1" {
                $t1Keys = @("BlockVulnerableSignedDrivers", "BlockLsassCredentialTheft", "BlockWmiPersistence", "BlockObfuscatedScripts", "BlockScriptDownloadedExe", "BlockAdvancedRansomware")
                Invoke-KaanEndpointHardening -AsrRuleKeys $t1Keys -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "2" {
                $t2Keys = @("BlockAdobeReaderChildProcesses", "BlockOfficeChildProcesses", "BlockOfficeMacroWin32Api", "BlockOfficeCodeInjection", "BlockUsbUnsignedProcesses", "BlockPsExecWmiCommands")
                Invoke-KaanEndpointHardening -AsrRuleKeys $t2Keys -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "3" {
                if ($null -ne $lsaVal -and [int]$lsaVal -ge 1) {
                    $lsaUndo = Undo-KaanEndpointHardening -AsrRuleKeys @() -DisableLsaProtection -DryRun:$sync.DryRun
                    if ($lsaUndo -is [bool] -and -not $lsaUndo) {
                        Write-Host "`n  LSA koruması geri alınamadı; ayrıntı için günlüğe bakın." -ForegroundColor Red
                    } else {
                        Write-Host "`n  LSA Bellek koruması devre dışı bırakıldı." -ForegroundColor Yellow
                    }
                } else {
                    Write-Host "`n  [DIKKAT] LSA koruması (RunAsPPL) etkinleştirilecek." -ForegroundColor Yellow
                    Write-Host "  Bazı anti-cheat ve eski sürücüler uyumsuzluk yaşayabilir." -ForegroundColor Yellow
                    $lsaConfirm = Read-Host "  Devam edilsin mi? (E/H)"
                    if ($lsaConfirm -notmatch '^(E|e|Y|y)$') {
                        Write-Host "  İşlem iptal edildi." -ForegroundColor Cyan
                    } else {
                        $lsaApply = Invoke-KaanEndpointHardening -AsrRuleKeys @() -EnableLsaProtection -DryRun:$sync.DryRun
                        if ($lsaApply -is [bool] -and -not $lsaApply) {
                            Write-Host "`n  LSA koruması uygulanamadı; ayrıntı için günlüğe bakın." -ForegroundColor Red
                        } else {
                            Write-Host "`n  LSA Bellek koruması ve WDigest sertleştirmesi etkinleştirildi." -ForegroundColor Green
                        }
                    }
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "4" {
                Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "5" {
                Undo-KaanEndpointHardening -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "6" {
                Invoke-KaanRecallShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "7" {
                Undo-KaanRecallShield -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "8" {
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
            "9" {
                $asrStatus = Get-KaanAsrStatus
                if ($asrStatus) { $asrStatus | Format-List | Out-Host }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "10" {
                Invoke-KaanOfficeHardening -IncludeAsr -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "11" {
                Invoke-KaanOfficeHardening -IncludeAsr -Undo -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
        }
    }
}
