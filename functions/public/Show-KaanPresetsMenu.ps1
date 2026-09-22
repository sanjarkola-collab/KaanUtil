function Show-KaanPresetsMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde Easy, Normal, Advanced ve Gaming ön tanımlı profillerini çalıştırır.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "🚀 Ön Tanımlı Hızlı Profiller (Presets)"

        Write-Host "  [1] EASY (Kolay / Temel Mod)" -ForegroundColor Cyan
        Write-Host "      -> Minimal debloat, Güvenli DNS, DoHPolicy=2 (Automatic, Fallback AÇIK)." -ForegroundColor Gray
        Write-Host ""
        Write-Host "  [2] NORMAL (Standart / Önerilen Mod)" -ForegroundColor Green
        Write-Host "      -> Tam debloat, Win11 reklam & AI temizliği, Klasik sağ tık, NextDNS DoH" -ForegroundColor Gray
        Write-Host "         (DoHPolicy=2, Fallback AÇIK), GoodbyeDPI Dengeli mod, Temel Defender güvenliği." -ForegroundColor Gray
        Write-Host ""
        Write-Host "  [3] ADVANCED (Gelişmiş / Ultra Güvenlik Modu)" -ForegroundColor Magenta
        Write-Host "      -> Sıkı DoH (DoHPolicy=3 Required, Fallback KAPALI / Sıkı Şifreleme)," -ForegroundColor Gray
        Write-Host "         Defender ASR Tier 1 & 2 Kuralları, LSA Koruması, Canary Bal Küpü" -ForegroundColor Gray
        Write-Host "         Tuzakları, AI Debloat, Düşük Gecikmeli Ağ ve Agresif Sertleştirme." -ForegroundColor Gray
        Write-Host ""
        Write-Host "  [4] GAMING (Düşük Gecikme & Çekirdek Oyun Modu)" -ForegroundColor Yellow
        Write-Host "      -> GPU & NIC MSI Modu (High Priority), CPU Core Parking Kapat (%100 Min Cores)," -ForegroundColor Gray
        Write-Host "         Timer Resolution (0.5ms) & BCD Tuning, NIC EEE Güç Tasarrufu Kapalı," -ForegroundColor Gray
        Write-Host "         GameDVR/telemetri azaltma, DoHPolicy=2 + temel LSA/ASR koruması." -ForegroundColor Gray
        Write-Host ""
        Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Uygulamak istediğiniz profili seçiniz [0-4]"

        $targetPreset = switch ($choice) {
            "1" { "Easy" }
            "2" { "Normal" }
            "3" { "Advanced" }
            "4" { "Gaming" }
            default { $null }
        }

        if ($choice -eq "0") { return }

        if ($targetPreset) {
            $presetConfig = $sync.configs.presets.$targetPreset
            Write-Host "`n  [$targetPreset Modu] Uygulanıyor..." -ForegroundColor Cyan
            $failures = [Collections.Generic.List[string]]::new()

            # 1. DNS
            if ($presetConfig.dns) {
                $strictDns = ([int]$presetConfig.dns.dohPolicy -eq 3 -and $presetConfig.dns.allowFallbackToUdp -ne $true)
                $result = Set-KaanNextDnsDoH -Provider $presetConfig.dns.provider -DoHPolicy $presetConfig.dns.dohPolicy -AllowFallbackToUdp ($presetConfig.dns.allowFallbackToUdp -eq $true) -StrictNoLeak:$strictDns -SaveState -DryRun:$sync.DryRun
                if ($result -ne $true) { $failures.Add("DNS") }
            }

            # 2. Tweakler
            if ($presetConfig.tweaks) {
                foreach ($tw in $presetConfig.tweaks) {
                    $result = Invoke-KaanTweak -TweakId $tw -DryRun:$sync.DryRun
                    if ($result -ne $true) { $failures.Add("Tweak:$tw") }
                }
            }

            # 3. AI Debloat (Normal, Advanced veya Gaming için)
            if ($targetPreset -in @("Normal", "Advanced")) {
                $aiRes = Invoke-KaanAiDebloat -DryRun:$sync.DryRun
                if ($aiRes -ne $true) { $failures.Add("AI-Debloat") }
            }

            # 4. Güvenlik
            if ($presetConfig.security) {
                if ($presetConfig.security.asrRules -or $presetConfig.security.enableLsa) {
                    $result = Invoke-KaanEndpointHardening -AsrRuleKeys $presetConfig.security.asrRules -EnableLsaProtection:($presetConfig.security.enableLsa -eq $true) -ClearRiskyExclusions:($presetConfig.security.clearExclusions -eq $true) -DryRun:$sync.DryRun
                    if ($result -ne $true) { $failures.Add("Güvenlik") }
                }
                if ($presetConfig.security.canary -eq $true) {
                    $result = Install-KaanCanaryDecoys -DryRun:$sync.DryRun
                    if ($result -ne $true) { $failures.Add("Canary") }
                }
            }

            # 5. GoodbyeDPI
            if ($presetConfig.goodbyedpi -and $presetConfig.goodbyedpi.enabled -eq $true) {
                # Yedek deger "Balanced" idi; boyle bir profil ne ValidateSet'te
                # ne de goodbyedpi.json'da VARDIR. TurkiyeGenel,
                # Install-KaanGoodbyeDpi'nin kendi varsayilanidir.
                $dpiProf = if ($presetConfig.goodbyedpi.profile) { $presetConfig.goodbyedpi.profile } else { "TurkiyeGenel" }

                # try/catch ZORUNLU: gecersiz bir profil adi ParameterBindingValidationException
                # firlatir; bu IFADE-sonlandirici bir hatadir, betigi durdurmaz. Atama hic
                # yapilmadigi icin $result BIR ONCEKI adimdan kalan $true degerini korur,
                # asagidaki kontrol gecilir ve "Basariyla tamamlandi!" yazilirdi
                # (olculdu). Simdi hata acikca kaydediliyor.
                $result = $null
                try {
                    $result = Install-KaanGoodbyeDpi -Profile $dpiProf -EnableVpnGuard:($presetConfig.goodbyedpi.vpnGuard -eq $true) -DryRun:$sync.DryRun
                } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "Preset" -Message "GoodbyeDPI profili uygulanamadi ($dpiProf): $($_.Exception.Message)"
                }
                if ($result -ne $true) { $failures.Add("GoodbyeDPI") }
            }

            # 6. Gaming & Low Latency Engine (Gaming veya Advanced)
            if ($targetPreset -eq "Gaming" -or $targetPreset -eq "Advanced") {
                try {
                    Optimize-KaanNetworkLatency -DryRun:$sync.DryRun | Out-Null
                    if ($targetPreset -eq "Gaming") {
                        Enable-KaanMsiMode -Priority "High" -DryRun:$sync.DryRun | Out-Null
                        Disable-KaanCpuParking -DryRun:$sync.DryRun | Out-Null
                        Set-KaanTimerResolutionBcd -OptimizeBcd:$true -DryRun:$sync.DryRun | Out-Null
                    }
                } catch {
                    $failures.Add("Gaming Engine")
                    Write-KaanUiLog -Level "ERROR" -Component "Preset" -Message $_.Exception.Message
                }
            }

            if ($failures.Count -gt 0) {
                Write-Host "`n  [$targetPreset Modu] Kısmen tamamlandı. Başarısız: $($failures -join ', ')" -ForegroundColor Yellow
            } else {
                Write-Host "`n  [$targetPreset Modu] Başarıyla tamamlandı!" -ForegroundColor Green
            }
            Read-Host "  Devam etmek için ENTER'a basın..."
        }
    }
}
