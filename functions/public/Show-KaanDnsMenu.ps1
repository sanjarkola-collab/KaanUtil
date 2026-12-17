function Show-KaanDnsMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde NextDNS DoH, Cloudflare, Quad9 ve GoodbyeDPI-Turkey yönetimini sağlar.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "🌐 DNS, DoH & Sansür Aşma (GoodbyeDPI)"

        # DNS Durumu
        $dohList = @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue)
        $dohStatus = if ($dohList) { "[YAPILANDIRILDI - $($dohList.Count) Sunucu]" } else { "[YAPILANDIRILMAMIŞ]" }
        $dohColor = if ($dohList) { "Green" } else { "Yellow" }

        # GoodbyeDPI Servis Durumu
        $dpiSvc = Get-Service -Name "GoodbyeDPI_KaanSuite" -ErrorAction SilentlyContinue
        $dpiStatus = if ($dpiSvc -and $dpiSvc.Status -eq "Running") { "[ÇALIŞIYOR]" } elseif ($dpiSvc) { "[DURDURULDU]" } else { "[KURULU DEĞİL]" }
        $dpiColor = if ($dpiStatus -eq "[ÇALIŞIYOR]") { "Green" } elseif ($dpiStatus -eq "[DURDURULDU]") { "Yellow" } else { "Red" }

        Write-Host "  Mevcut Ağ & DNS Durumu:" -ForegroundColor Cyan
        Write-Host "  - Windows DoH (DNS-over-HTTPS): " -NoNewline -ForegroundColor Gray
        Write-Host $dohStatus -ForegroundColor $dohColor
        Write-Host "  - GoodbyeDPI Servisi: " -NoNewline -ForegroundColor Gray
        Write-Host $dpiStatus -ForegroundColor $dpiColor
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        Write-Host "  [1] NextDNS DoH Etkinleştir (Profil ID ile - DoHPolicy=2 / Fallback AÇIK)" -ForegroundColor White
        Write-Host "  [2] NextDNS DoH Sıkı Mod (Profil ID ile - DoHPolicy=3 / Fallback KAPALI)" -ForegroundColor White
        Write-Host "  [3] Cloudflare DNS (1.1.1.1 DoH) Etkinleştir" -ForegroundColor White
        Write-Host "  [4] Quad9 Güvenli DNS (9.9.9.9 DoH) Etkinleştir" -ForegroundColor White
        Write-Host "  [5] Özel NextDNS Profil ID'si ile DoH Kur" -ForegroundColor White
        Write-Host "  [6] GoodbyeDPI Servisi Kur & Başlat (Dengeli / ISS Profilleri)" -ForegroundColor White
        Write-Host "  [7] GoodbyeDPI Otomatik ISS Testi (Auto-Select)" -ForegroundColor White
        Write-Host "  [8] GoodbyeDPI Servisini Durdur ve Sistemden Sil (VPN Guard dahil)" -ForegroundColor Yellow
        Write-Host "  [9] DNS Ayarlarını Sıfırla (DHCP / Otomatik DNS'e Dön)" -ForegroundColor Yellow
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  TANI VE ALTERNATIF MOTOR:" -ForegroundColor Yellow
        Write-Host " [10] DNS Sızıntı Testi (dnsleaktest.com - hangi çözümleyici görüyor?)" -ForegroundColor White
        Write-Host " [11] Sansür Tanısı (katman katman: DNS / IP / TLS-SNI)" -ForegroundColor White
        Write-Host " [12] GoodbyeDPI Gelismis Profil Sec" -ForegroundColor White
        Write-Host " [13] DPI Motorunu Durdur (GoodbyeDPI + VPN Guard + eski ZapretDPI servisi)" -ForegroundColor Yellow
        Write-Host " [14] NextDNS Profil & API Kasasi / Uc Noktalari (DoH / DoT / IPv6)" -ForegroundColor White
        Write-Host " [15] NextDNS CLI Kur / Yapilandir / Durum (nextdns.exe)" -ForegroundColor White
        Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Lütfen bir işlem seçiniz [0-15]"
        # $null (not ""): stdin is closed and no answer will come; leave instead of looping on it
        if ($null -eq $choice) { return }

        switch ($choice) {
            "0" { return }
            "1" {
                $nextDnsId = $env:KAANUTIL_NEXTDNS_PROFILE_ID
                if ([string]::IsNullOrWhiteSpace($nextDnsId) -and (Get-Command -Name 'Get-KaanNextDnsConfig' -ErrorAction SilentlyContinue)) {
                    $nextDnsId = (Get-KaanNextDnsConfig).ProfileId
                }
                if ([string]::IsNullOrWhiteSpace($nextDnsId)) {
                    $nextDnsId = Read-Host "  NextDNS Profil ID'nizi girin (orn: a1b2c3)"
                }
                if ([string]::IsNullOrWhiteSpace($nextDnsId)) {
                    Write-Host "  Profil ID girilmedi; islem iptal edildi." -ForegroundColor Yellow
                } else {
                    $trimmedId = $nextDnsId.Trim()
                    if ($trimmedId -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
                        Write-Host "  Gecersiz NextDNS Profil ID: '$trimmedId'. Yalnizca harf, rakam, '-' ve '_' kullanilabilir." -ForegroundColor Yellow
                    } else {
                        Set-KaanNextDnsDoH -Provider "NextDNS" -ProfileId $trimmedId -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$sync.DryRun
                    }
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "2" {
                $nextDnsId = $env:KAANUTIL_NEXTDNS_PROFILE_ID
                if ([string]::IsNullOrWhiteSpace($nextDnsId) -and (Get-Command -Name 'Get-KaanNextDnsConfig' -ErrorAction SilentlyContinue)) {
                    $nextDnsId = (Get-KaanNextDnsConfig).ProfileId
                }
                if ([string]::IsNullOrWhiteSpace($nextDnsId)) {
                    $nextDnsId = Read-Host "  NextDNS Profil ID'nizi girin (orn: a1b2c3)"
                }
                if ([string]::IsNullOrWhiteSpace($nextDnsId)) {
                    Write-Host "  Profil ID girilmedi; islem iptal edildi." -ForegroundColor Yellow
                } else {
                    $trimmedId = $nextDnsId.Trim()
                    if ($trimmedId -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
                        Write-Host "  Gecersiz NextDNS Profil ID: '$trimmedId'. Yalnizca harf, rakam, '-' ve '_' kullanilabilir." -ForegroundColor Yellow
                    } else {
                        Set-KaanNextDnsDoH -Provider "NextDNS" -ProfileId $trimmedId -DoHPolicy 3 -AllowFallbackToUdp $false -StrictNoLeak -SaveState -DryRun:$sync.DryRun
                    }
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "3" {
                Set-KaanCloudflareDoH -AllowFallbackToUdp $true -SaveState -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "4" {
                Set-KaanNextDnsDoH -Provider "Quad9" -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$sync.DryRun | Out-Null
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "5" {
                $customId = Read-Host "  NextDNS Profil ID'nizi girin (örn: abc123)"
                if ([string]::IsNullOrWhiteSpace($customId)) {
                    Write-Host "  Profil ID girilmedi; islem iptal edildi." -ForegroundColor Yellow
                } else {
                    $trimmedId = $customId.Trim()
                    if ($trimmedId -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
                        Write-Host "  Gecersiz NextDNS Profil ID: '$trimmedId'. Yalnizca harf, rakam, '-' ve '_' kullanilabilir." -ForegroundColor Yellow
                    } else {
                        Set-KaanNextDnsDoH -Provider "NextDNS" -ProfileId $trimmedId -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$sync.DryRun | Out-Null
                    }
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "6" {
                # LISTE ARTIK config/goodbyedpi.json'DAN URETILIYOR.
                #
                # Elle yazilan liste iki kez kaydi:
                #  - Onceki surumde uc ad semada YOKTU ("TurkcellSuperonline",
                #    "TurkeyTtl", "Balanced") ve o secimler
                #    ParameterBindingValidationException ile kiriliyordu.
                #  - Bir sonraki surumde adlar duzeldi ama ETIKETLER kaymisti:
                #    [4] "Türkiye Genel TTL" yaziyor, degeri ise [1] ile AYNI
                #    ("TurkiyeGenel") oluyordu; yani iki farkli secim ayni
                #    profili kuruyordu.
                # Ustelik 'default' dali gecersiz HER girdiyi (bos, "99", "abc")
                # sessizce TurkiyeGenel'e yonlendiriyordu: yanlis tusa basan
                # kullaniciya WinDivert cekirdek suruculu bir Windows servisi
                # kuruluyor, iptal secenegi de bulunmuyordu.
                # Tek dogruluk kaynagi config oldugu icin etiket/deger kaymasi
                # bir daha olusamaz.
                $dpiProfiles = @()
                if ($sync -and $sync.configs -and $sync.configs.goodbyedpi -and $sync.configs.goodbyedpi.Profiles) {
                    $dpiProfiles = @($sync.configs.goodbyedpi.Profiles.PSObject.Properties |
                        Sort-Object { [int]$_.Value.priority } |
                        ForEach-Object { [pscustomobject]@{ Key = $_.Name; Label = [string]$_.Value.name } })
                }

                if ($dpiProfiles.Count -eq 0) {
                    Write-Host "`n  GoodbyeDPI profil katalogu yuklenemedi; islem iptal edildi." -ForegroundColor Red
                    Read-Host "`n  Devam etmek için ENTER'a basın..."
                    break
                }

                Write-Host "`n  ISS Profili Seçin:" -ForegroundColor Cyan
                for ($pi = 0; $pi -lt $dpiProfiles.Count; $pi++) {
                    Write-Host ("  [{0}] {1}" -f ($pi + 1), $dpiProfiles[$pi].Label)
                }
                Write-Host "  [0] Iptal" -ForegroundColor Red
                $pChoice = Read-Host ("  Seçim [1-{0}] (iptal için 0)" -f $dpiProfiles.Count)

                # GECERSIZ GIRDI ARTIK SESSIZCE VARSAYILANA DUSMEZ.
                $pName = $null
                if ($pChoice -eq "0" -or [string]::IsNullOrWhiteSpace($pChoice)) {
                    Write-Host "  Islem iptal edildi." -ForegroundColor Yellow
                } elseif ($pChoice -notmatch '^[0-9]{1,9}$') {
                    Write-Host "  Gecersiz secim: '$pChoice'. Islem iptal edildi." -ForegroundColor Yellow
                } else {
                    $pIndex = [int]$pChoice
                    if ($pIndex -lt 1 -or $pIndex -gt $dpiProfiles.Count) {
                        Write-Host ("  Gecersiz secim: {0} (gecerli: 1-{1}). Islem iptal edildi." -f $pIndex, $dpiProfiles.Count) -ForegroundColor Yellow
                    } else {
                        $pName = $dpiProfiles[$pIndex - 1].Key
                    }
                }

                if ($null -eq $pName) {
                    Read-Host "`n  Devam etmek için ENTER'a basın..."
                    break
                }
                try {
                    Install-KaanGoodbyeDpi -Profile $pName -EnableVpnGuard -DryRun:$sync.DryRun
                } catch {
                    Write-Host "`n  GoodbyeDPI profili uygulanamadi ($pName): $($_.Exception.Message)" -ForegroundColor Red
                    Write-KaanUiLog -Level "ERROR" -Component "DPI" -Message "GoodbyeDPI profili uygulanamadi ($pName): $($_.Exception.Message)"
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "7" {
                Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "8" {
                # 6 ve 7 VPN Guard ile kurar; once o kaldirilir (GoodbyeDPI durdurma kartiyla ayni).
                # Kalsaydi SYSTEM gorevi servisi olmayan bir izleyici olarak calismaya devam ederdi.
                Unregister-KaanVpnGuard -DryRun:$sync.DryRun | Out-Null
                Remove-KaanGoodbyeDpi -DryRun:$sync.DryRun
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "9" {
                Reset-KaanDnsDhcp -DryRun:$sync.DryRun | Out-Null
                Read-Host "  Devam etmek için ENTER'a basın..."
            }
            # --- Tani ve alternatif DPI motoru ----------------------------------
            # Bu dort fonksiyon depoda TANIMLIYDI ama hicbir menu/buton onlari
            # cagirmiyordu; erisim noktalari burada acildi.
            "10" {
                Write-Host "`n  DNS sızıntı testi çalışıyor (birkaç saniye sürebilir)..." -ForegroundColor Cyan
                $leak = Test-KaanDnsLeak
                if ($leak -and $leak.Message) { Write-Host "  $($leak.Message)" -ForegroundColor Cyan }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "11" {
                Write-Host "`n  Sansür tanısı çalışıyor..." -ForegroundColor Cyan
                # Duz dizi dondurur.
                $scan = @(Invoke-KaanCensorshipScan)
                foreach ($item in $scan) {
                    $state = if ($item.TlsOk) { "TLS ACIK" } else { "TLS ENGELLI" }
                    $color = if ($item.TlsOk) { "Green" } else { "Red" }
                    Write-Host ("   {0,-34} {1,-12} katman: {2}" -f $item.Domain, $state, $item.Layer) -ForegroundColor $color
                    if (-not [string]::IsNullOrWhiteSpace([string]$item.Recommendation)) {
                        Write-Host ("      -> {0}" -f $item.Recommendation) -ForegroundColor DarkGray
                    }
                }
                if ($scan.Count -eq 0) { Write-Host "   Sonuç alınamadı." -ForegroundColor Yellow }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "12" {
                Write-Host "`n  GoodbyeDPI Gelismis Profil Secin:" -ForegroundColor Cyan
                Write-Host "  [1] Genel (Varsayilan, TurkiyeGenel)"
                Write-Host "  [2] Turkcell Superonline"
                Write-Host "  [3] Turk Telekom"
                Write-Host "  [4] Vodafone"
                Write-Host "  [5] Agresif"
                Write-Host "  [0] Iptal" -ForegroundColor Red
                $zChoice = Read-Host "  Secim [1-5] (iptal icin 0)"
                $zProfile = switch ($zChoice) {
                    "1" { "General" }
                    "2" { "Superonline" }
                    "3" { "TurkTelekom" }
                    "4" { "Vodafone" }
                    "5" { "Aggressive" }
                    default { $null }
                }
                if ($zChoice -eq "0" -or [string]::IsNullOrWhiteSpace($zChoice)) {
                    Write-Host "  Islem iptal edildi." -ForegroundColor Yellow
                    Read-Host "`n  Devam etmek için ENTER'a basın..."
                    break
                }
                if ($null -eq $zProfile) {
                    Write-Host "  Gecersiz secim: '$zChoice'. Islem iptal edildi." -ForegroundColor Yellow
                    Read-Host "`n  Devam etmek için ENTER'a basın..."
                    break
                }
                try {
                    $zApplied = Invoke-KaanZapretDpi -Profile $zProfile -DryRun:$sync.DryRun
                    if ($zApplied -eq $true) {
                        Write-Host "`n  GoodbyeDPI '$zProfile' profiliyle uygulandi." -ForegroundColor Green
                    } else {
                        Write-Host "`n  [UYGULANMADI] GoodbyeDPI kurulumu basarisiz oldu; ayrinti gunlukte." -ForegroundColor Yellow
                    }
                } catch {
                    Write-Host "`n  GoodbyeDPI profili uygulanamadi ($zProfile): $($_.Exception.Message)" -ForegroundColor Red
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "13" {
                if ((Invoke-KaanZapretDpi -Stop -DryRun:$sync.DryRun) -eq $true) {
                    Write-Host "`n  DPI motoru durduruldu." -ForegroundColor Green
                } else {
                    Write-Host "`n  [TAMAMLANMADI] DPI motoru tam kaldırılamadı; ayrıntı günlükte." -ForegroundColor Yellow
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "14" {
                $saved = Show-KaanNextDnsConfigDialog
                if ($saved -and (Get-Command -Name 'Get-KaanNextDnsEndpoints' -ErrorAction SilentlyContinue)) {
                    $ep = Get-KaanNextDnsEndpoints
                    if ($null -ne $ep) {
                        Write-Host "`n  NextDNS Uc Noktalari ($($ep.ProfileId)):" -ForegroundColor Cyan
                        Write-Host "    DoH  : $($ep.DoHUrl)" -ForegroundColor Green
                        Write-Host "    DoT  : $($ep.DoTHostname)" -ForegroundColor Green
                        Write-Host ("    IPv4 : " + ($ep.Ipv4DoH -join ', ')) -ForegroundColor Gray
                        if ($ep.Ipv6Servers.Count -gt 0) {
                            Write-Host ("    IPv6 : " + ($ep.Ipv6Servers -join ', ')) -ForegroundColor Gray
                        }
                    }
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
            "15" {
                Write-Host "`n  NextDNS CLI (nextdns.exe) Islemleri:" -ForegroundColor Cyan
                Write-Host "  [1] Yapilandir & Etkinlestir (-report-client-info -cache-size 10MB)" -ForegroundColor White
                Write-Host "  [2] Durum Sorgula (nextdns status)" -ForegroundColor White
                Write-Host "  [3] Devre Disi Birak ve Kaldir" -ForegroundColor Yellow
                Write-Host "  [0] Iptal" -ForegroundColor Red
                $cliChoice = Read-Host "  Secim [0-3]"
                switch ($cliChoice) {
                    "1" { [void](Set-KaanNextDnsCliConfig -DryRun:$sync.DryRun) }
                    "2" { [void](Set-KaanNextDnsCliConfig -StatusOnly -DryRun:$sync.DryRun) }
                    "3" { [void](Set-KaanNextDnsCliConfig -Uninstall -DryRun:$sync.DryRun) }
                }
                Read-Host "`n  Devam etmek için ENTER'a basın..."
            }
        }
    }
}
