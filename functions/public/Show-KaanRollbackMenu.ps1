function Show-KaanRollbackMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde sistem değişikliklerini geri alma ve fabrika ayarlarına döndürme merkezini yönetir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "🔄 Geri Alma, Yedekleme & Sıfırlama Merkezi"

        Write-Host "  Mevcut Geri Alma Seçenekleri:" -ForegroundColor Cyan
        Write-Host "  [1] Tüm Tweak Değişikliklerini Geri Al (Orijinal Windows Ayarlarına Dön)" -ForegroundColor White
        Write-Host "  [2] Güvenlik Sertleştirmelerini Geri Al (LSA / ASR Kurallarını Sıfırla)" -ForegroundColor White
        Write-Host "  [3] DNS Ayarlarını Sıfırla (DHCP / Otomatik DNS'e Dön)" -ForegroundColor White
        Write-Host "  [4] GoodbyeDPI Servisini ve Sürücüsünü Tamamen Kaldır" -ForegroundColor White
        Write-Host "  [5] Canary Bal Küpü Dosyalarını Temizle" -ForegroundColor White
        Write-Host "  [6] KAANUTIL AYARLARINI GERİ AL (Desteklenen Kapsam)" -ForegroundColor Magenta
        Write-Host "  [7] KaanUtil Sistem Durum Snapshot'ını Geri Yükle (SHA-256 Doğrulamalı)" -ForegroundColor White
        Write-Host "  [8] Kapsamlı Sistem Snapshot'ı Al (Kayıt, BCD, Ağ Kartı, Servis, Güç Planı, QoS)" -ForegroundColor White
        Write-Host "  [9] Kapsamlı Sistem Snapshot'ını Geri Yükle (en son [8] kaydı, SHA-256 Doğrulamalı)" -ForegroundColor Yellow
        Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Lütfen bir işlem seçiniz [0-9]"
        # $null (not ""): stdin is closed and no answer will come; leave instead of looping on it
        if ($null -eq $choice) { return }

        switch ($choice) {
            "0" { return }
            "1" {
                $allTweaks = @("DisableTelemetry", "DisableWin11Ads", "ClassicContextMenu", "ExplorerTweaks", "DisableGameDvr", "DisableNicPowerSaving", "DisableDeliveryOptimization")
                foreach ($tw in $allTweaks) {
                    Undo-KaanTweak -TweakId $tw -DryRun:$sync.DryRun
                }
                Invoke-KaanTweak -TweakId "WPFToggleBingSearch" -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "2" {
                Undo-KaanEndpointHardening -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "3" {
                if (Get-Command Reset-KaanDnsDhcp -ErrorAction SilentlyContinue) {
                    Reset-KaanDnsDhcp -DryRun:$sync.DryRun
                } else {
                    $adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
                    foreach ($ad in $adapters) {
                        Set-DnsClientServerAddress -InterfaceIndex $ad.InterfaceIndex -ResetServerAddresses -ErrorAction SilentlyContinue
                    }
                    Clear-DnsClientCache -ErrorAction SilentlyContinue
                    Write-Host "`n  DNS adresleri DHCP (Otomatik) olarak sıfırlandı." -ForegroundColor Green
                }
                Restore-KaanDnsState -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "4" {
                Remove-KaanGoodbyeDpi -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "5" {
                # Yalniz kayit klasorunu silmek tuzaklari uygulama klasorlerinde ve dosya sistemi
                # denetimini acik birakiyordu; -Decommission ikisini de geri alir (DryRun'a uyar).
                if (Invoke-KaanCanarySentry -Decommission -DryRun:$sync.DryRun) {
                    Write-Host "`n  Canary tuzakları kaldırıldı." -ForegroundColor Green
                } else {
                    Write-Host "`n  Canary tuzakları tam kaldırılamadı; ayrıntı için günlüğe bakın." -ForegroundColor Yellow
                }
                Read-Host "  Devam etmek için ENTER'a basın..."
            }
            "6" {
                $confirm = Read-Host "`n  DİKKAT: Tüm Tweakler, DNS, GoodbyeDPI ve Güvenlik ayarları sıfırlanacak. Onaylıyor musunuz? (E/H)"
                if ($confirm -imatch "^(E|Y)$") {
                    # SONUC IZLENIR. Onceki surumde asagidaki adimlarin HICBIRININ
                    # donus degeri denetlenmiyordu ve "Tüm sistem ayarları
                    # başarıyla sıfırlandı." mesaji KOSULSUZ, yesil renkte
                    # basiliyordu: 13 adimin 13'u de basarisiz donse kullanici
                    # sistemin sifirlandigini saniyordu. Ayni depodaki
                    # Invoke-KaanUndoAll bu deseni ($failures listesi + kismi
                    # basari mesaji) ZATEN uyguluyordu; bu dal uygulamiyordu.
                    $rollbackFailures = New-Object System.Collections.Generic.List[string]
                    $rollbackSteps = 0

                    # Yardimci: donen deger ACIKCA $false ise basarisiz sayilir.
                    # Deger dondurmeyen adimlar basarisiz SAYILMAZ.
                    $recordStep = {
                        param([string]$Label, $Result)
                        $flags = @(@($Result) | Where-Object { $_ -is [bool] })
                        if ($flags.Count -gt 0 -and @($flags | Where-Object { -not $_ }).Count -gt 0) {
                            [void]$rollbackFailures.Add($Label)
                        }
                    }.GetNewClosure()

                    # 1. Tweaks
                    $allTweaks = @("DisableTelemetry", "DisableWin11Ads", "ClassicContextMenu", "ExplorerTweaks", "DisableGameDvr", "DisableNicPowerSaving", "DisableDeliveryOptimization")
                    foreach ($tw in $allTweaks) {
                        $rollbackSteps++
                        try { & $recordStep $tw (Undo-KaanTweak -TweakId $tw -DryRun:$sync.DryRun) }
                        catch { Write-Host "     HATA ($tw): $($_.Exception.Message)" -ForegroundColor Red; [void]$rollbackFailures.Add($tw) }
                    }
                    $rollbackSteps++
                    try { & $recordStep "DisableBingSearch" (Invoke-KaanTweak -TweakId "WPFToggleBingSearch" -DryRun:$sync.DryRun) }
                    catch { Write-Host "     HATA (DisableBingSearch): $($_.Exception.Message)" -ForegroundColor Red; [void]$rollbackFailures.Add("DisableBingSearch") }
                    # 2. Hardening
                    $rollbackSteps++
                    try { & $recordStep "Defender ASR / LSA" (Undo-KaanEndpointHardening -DryRun:$sync.DryRun) }
                    catch { Write-Host "     HATA (Hardening): $($_.Exception.Message)" -ForegroundColor Red; [void]$rollbackFailures.Add("Defender ASR / LSA") }
                    # 3. GoodbyeDPI
                    $rollbackSteps++
                    try { & $recordStep "GoodbyeDPI" (Remove-KaanGoodbyeDpi -DryRun:$sync.DryRun) }
                    catch { Write-Host "     HATA (GoodbyeDPI): $($_.Exception.Message)" -ForegroundColor Red; [void]$rollbackFailures.Add("GoodbyeDPI") }
                    # 4. DNS
                    $rollbackSteps++
                    try {
                        if (Get-Command Reset-KaanDnsDhcp -ErrorAction SilentlyContinue) {
                            & $recordStep "DNS (DHCP sifirlama)" (Reset-KaanDnsDhcp -DryRun:$sync.DryRun)
                        } else {
                            $adapters = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
                            foreach ($ad in $adapters) { Set-DnsClientServerAddress -InterfaceIndex $ad.InterfaceIndex -ResetServerAddresses -ErrorAction SilentlyContinue }
                            Clear-DnsClientCache -ErrorAction SilentlyContinue
                        }
                    } catch { Write-Host "     HATA (DNS): $($_.Exception.Message)" -ForegroundColor Red; [void]$rollbackFailures.Add("DNS (DHCP sifirlama)") }
                    $rollbackSteps++
                    try { & $recordStep "DNS durumu geri yukleme" (Restore-KaanDnsState -DryRun:$sync.DryRun) }
                    catch { Write-Host "     HATA (DNS durumu): $($_.Exception.Message)" -ForegroundColor Red; [void]$rollbackFailures.Add("DNS durumu geri yukleme") }

                    if ($rollbackFailures.Count -gt 0) {
                        Write-Host ("`n  KISMI SIFIRLAMA: {0}/{1} adim tamamlandi, {2} adim BASARISIZ." -f ($rollbackSteps - $rollbackFailures.Count), $rollbackSteps, $rollbackFailures.Count) -ForegroundColor Red
                        Write-Host ("  Basarisiz: {0}" -f (@($rollbackFailures) -join ', ')) -ForegroundColor Red
                        Write-Host "  Bu ayarlar HALA UYGULANMIS durumda olabilir; gunluge bakin." -ForegroundColor Yellow
                    } else {
                        Write-Host ("`n  Tüm sistem ayarları başarıyla sıfırlandı ({0} adım)." -f $rollbackSteps) -ForegroundColor Green
                    }
                    Read-Host "  Devam etmek için ENTER'a basın..."
                }
            }
            "7" {
                $desktop = [Environment]::GetFolderPath('Desktop')
                $candidate = Get-ChildItem -Path $desktop -Filter "KaanUtil-StateSnapshot-*.json" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
                $targetFile = $null
                if ($candidate) {
                    Write-Host "`n  En son bulunan snapshot: $($candidate.FullName)" -ForegroundColor Cyan
                    $useLatest = Read-Host "  Bu dosya geri yüklensin mi? (E/H veya özel dosya yolu girin)"
                    if ($useLatest -imatch "^(E|Y)$") {
                        $targetFile = $candidate.FullName
                    } elseif (-not [string]::IsNullOrWhiteSpace($useLatest) -and (Test-Path -LiteralPath $useLatest)) {
                        $targetFile = $useLatest
                    }
                } else {
                    $targetFile = Read-Host "`n  Lütfen geri yüklenecek snapshot dosyasının tam yolunu girin"
                }

                if (-not [string]::IsNullOrWhiteSpace($targetFile) -and (Test-Path -LiteralPath $targetFile)) {
                    Restore-KaanStateSnapshot -SnapshotPath $targetFile -DryRun:$sync.DryRun
                } else {
                    Write-Host "  Geçersiz dosya yolu veya işlem iptal edildi." -ForegroundColor Yellow
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            # New-KaanSystemSnapshot and Restore-KaanSystemSnapshotV2 were reachable from no menu,
            # button or config entry. Both keep their files in %ProgramData%\KaanToolbox\Snapshots;
            # the restore picks the newest one there and checks its SHA-256 before writing anything.
            "8" {
                $snapshot = New-KaanSystemSnapshot -DryRun:$sync.DryRun
                if ($snapshot -and $snapshot.Success) {
                    $label = if ($sync.DryRun) { "[DryRun] Snapshot yazılmadı, hedef" } else { "Snapshot kaydedildi" }
                    Write-Host "`n  ${label}: $($snapshot.Path)" -ForegroundColor Green
                } else {
                    Write-Host "`n  Snapshot alınamadı; ayrıntı günlükte." -ForegroundColor Red
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "9" {
                Write-Host "`n  Kayıt, BCD, ağ kartı, servis, güç planı ve QoS ayarları en son snapshot'taki değerlere döndürülecek." -ForegroundColor Yellow
                $confirmRestore = Read-Host "  Devam edilsin mi? (E/H)"
                if ($confirmRestore -imatch '^(E|Y)$') {
                    $restore = Restore-KaanSystemSnapshotV2 -DryRun:$sync.DryRun
                    Write-Host ("`n  {0}" -f $restore.Message) -ForegroundColor $(if (Test-KaanActionFailed $restore) { 'Red' } else { 'Green' })
                } else {
                    Write-Host "  İşlem iptal edildi; hiçbir şey değiştirilmedi." -ForegroundColor Yellow
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
        }
    }
}
