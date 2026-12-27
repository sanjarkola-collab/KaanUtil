function Show-KaanMainMenu {
    <#
    .SYNOPSIS
        -Terminal / -TUI kipinin ana yonlendiricisi: tum konsol menulerine tek giris noktasi.
    .DESCRIPTION
        Her alt menu [0] ile 'return' eder ve denetim bu donguye geri gelir; konsol
        oturumu yalnizca burada [0] / Q secildiginde kapanir. Bir alt menude yakalanmamis
        bir hata olursa gunluge yazilir ve ana menuye donulur, oturum dusmez.
    #>
    [CmdletBinding()]
    param()

    $menuItems = [ordered]@{
        "1"  = @{ Label = "Sistem Durumu & Canlı Tanı Panosu";                     Command = "Show-KaanDashboard" }
        "2"  = @{ Label = "Windows 11 Optimizasyon, Debloat & Oyun Motoru";        Command = "Show-KaanTweaksMenu" }
        "3"  = @{ Label = "Siber Güvenlik, ASR, LSA & Tehdit İzleme";              Command = "Show-KaanSecurityMenu" }
        "4"  = @{ Label = "DNS, DoH & Sansür Aşma (GoodbyeDPI)";                   Command = "Show-KaanDnsMenu" }
        "5"  = @{ Label = "Uygulama Kurulum Yöneticisi (Winget)";                  Command = "Show-KaanAppsMenu" }
        "6"  = @{ Label = "UWP / Windows Mağaza Bloatware Kaldırıcı";              Command = "Show-KaanAppxMenu" }
        "7"  = @{ Label = "Modern CLI & TUI Güç Araçları";                         Command = "Show-KaanCliToolsMenu" }
        "8"  = @{ Label = "Windows İsteğe Bağlı Bileşenleri";                      Command = "Show-KaanFeaturesMenu" }
        "9"  = @{ Label = "Ön Tanımlı Hızlı Sistem Profilleri";                    Command = "Show-KaanPresetsMenu" }
        "10" = @{ Label = "Özel Seçim ve Toplu Uygulama Sihirbazı";                Command = "Show-KaanCustomBatchMenu" }
        "11" = @{ Label = "Geri Alma, Sistem Geri Yükleme & Sıfırlama";            Command = "Show-KaanRollbackMenu" }
        "12" = @{ Label = "Tanı, Onarım ve Sistem Doktoru";                        Command = "Show-KaanDiagnosticsMenu" }
    }

    while ($true) {
        Show-KaanBanner -SubTitle "KaanUtil Pro - Terminal Kontrol Merkezi"

        $currentLanguage = if ((Get-Variable -Name 'KaanCurrentLanguage' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)) { (Get-Variable -Name 'KaanCurrentLanguage' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { "tr-TR" }
        Write-Host "  Arayüz Dili: " -NoNewline -ForegroundColor Gray
        Write-Host $currentLanguage -ForegroundColor Cyan
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        foreach ($key in $menuItems.Keys) {
            Write-Host ("  {0,-5}{1}" -f "[$key]", $menuItems[$key].Label) -ForegroundColor White
        }
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [L]  Arayüz Dili / Language (TR / EN)" -ForegroundColor Cyan
        Write-Host "  [0]  Çıkış (Q / 0)" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $rawChoice = Read-Host "  Lütfen bir işlem seçiniz [0-12, L]"
        # $null (not "") means stdin is closed: no answer will ever come, and treating it as an
        # invalid choice looped here forever
        if ($null -eq $rawChoice) {
            return
        }
        $choice = ([string]$rawChoice).Trim()

        if ($choice -in @("0", "q", "Q")) {
            return
        }

        if ($choice -in @("l", "L")) {
            $targetLanguage = if ($currentLanguage -eq "tr-TR") { "en-US" } else { "tr-TR" }
            if (Set-KaanLanguage -Language $targetLanguage) {
                Write-Host "`n  Dil değiştirildi: $targetLanguage" -ForegroundColor Green
            } else {
                Write-Host "`n  Dil dosyası yüklenemedi: $targetLanguage" -ForegroundColor Red
            }
            Start-Sleep -Milliseconds 800
            continue
        }

        if (-not $menuItems.Contains($choice)) {
            Write-Host "`n  Geçersiz seçim: '$choice'" -ForegroundColor Yellow
            Start-Sleep -Milliseconds 800
            continue
        }

        $entry = $menuItems[$choice]
        try {
            & $entry.Command
        } catch {
            Write-WinUtilErrorRecord -ErrorRecord $_ -Component "Terminal" -Context $entry.Command
            Write-Host "`n  $($entry.Label) hata ile kapandı: $($_.Exception.Message)" -ForegroundColor Red
            Read-Host "  Ana menüye dönmek için ENTER'a basın..."
        }
    }
}
