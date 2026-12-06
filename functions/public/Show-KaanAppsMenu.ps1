function Show-KaanAppsMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde kategorize edilmiş interaktif Winget uygulama yöneticisini gösterir.
    #>
    [CmdletBinding()]
    param()

    while ($true) {
        Show-KaanBanner -SubTitle "Uygulama Yoneticisi (Winget)"

        $appsList = @()
        $index = 1

        # SEMA: applications.json DUZ bir sozluktur - 354 ust duzey anahtar, her
        # deger {category, content, description, winget, choco, ...} alanlarini
        # tasir. Onceki surum bunu IKI KATMANLI (kategori -> uygulamalar) saniyordu:
        # dis dongu her UYGULAMAYI kategori basligi olarak yaziyor, ic dongu ise o
        # uygulamanin ALANLARINI (category, content, winget...) uygulama sanip
        # listeliyordu. Ustelik okudugu ".id" ve ".name" alanlari semada YOK
        # (dogrusu ".winget" ve ".content"), yani liste tamamen bos isimlerden
        # olusuyordu ve menu kullanilamaz durumdaydi.
        if ($sync.configs.applications) {
            $entries = @()
            foreach ($app in $sync.configs.applications.PSObject.Properties) {
                $wingetId = ([string]$app.Value.winget -split ';')[-1].Trim()
                if ([string]::IsNullOrWhiteSpace($wingetId) -or $wingetId -eq 'na') { continue }

                $entries += [PSCustomObject]@{
                    Key         = $app.Name
                    Category    = if ([string]::IsNullOrWhiteSpace([string]$app.Value.category)) { 'Diger' } else { [string]$app.Value.category }
                    Id          = $wingetId
                    Name        = if ([string]::IsNullOrWhiteSpace([string]$app.Value.content)) { $app.Name } else { [string]$app.Value.content }
                    Description = [string]$app.Value.description
                }
            }

            foreach ($group in ($entries | Group-Object Category | Sort-Object Name)) {
                Write-Host "`n  === $($group.Name) ===" -ForegroundColor Cyan
                foreach ($entry in ($group.Group | Sort-Object Name)) {
                    $item = [PSCustomObject]@{
                        Index       = $index
                        Category    = $entry.Category
                        Id          = $entry.Id
                        Name        = $entry.Name
                        Description = $entry.Description
                    }
                    $appsList += $item
                    Write-Host ("  [{0,3}] {1,-32} ({2})" -f $index, $item.Name, $item.Id) -ForegroundColor White
                    $index++
                }
            }
        }

        Write-Host "`n-----------------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "  [K] Kategorik Toplu Kurulum (Browsers, Communications, Development, Games, Multimedia, Pro Tools, Utilities)" -ForegroundColor Yellow
        Write-Host "  [T] Tum Listeyi Kur (All)" -ForegroundColor Yellow
        Write-Host "  [A] Arama Yap (Search)" -ForegroundColor Yellow
        Write-Host "  [R] Oyun Calisma Zamanlari (Visual C++ 2015-2022, DirectX, .NET 8/9, OpenAL)" -ForegroundColor Yellow
        Write-Host "  [G] Kurulu TUM Uygulamalari Winget ile Guncelle (toplu yukseltme)" -ForegroundColor Yellow
        Write-Host "  [W] Otomatik Gunluk Winget Guncelleme Gorevini KUR (WAU)" -ForegroundColor Yellow
        Write-Host "  [X] Otomatik Guncelleme Gorevini KALDIR (WAU)" -ForegroundColor Yellow
        Write-Host "  [0] Ana Menuye Don" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host "  Kurmak istediginiz numaralari virgul ile girin (orn: 1,3,5) veya komut secin"

        if ([string]::IsNullOrWhiteSpace($choice) -or $choice -eq "0") {
            break
        }

        $selectedApps = @()

        # --- Denetimde ERISILEMEZ bulunan giris noktalari ----------------------
        # Invoke-KaanWingetBulkUpgrade, Install-KaanWingetAutoUpdate ve
        # Uninstall-KaanWingetAutoUpdate depoda tanimliydi ama hicbir menu veya
        # buton onlari cagirmiyordu.
        # Install-KaanRuntimes was reachable from no menu, button or config entry either
        if ($choice -imatch "^R$") {
            Install-KaanRuntimes -DryRun:$sync.DryRun | Out-Null
            Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            continue
        }
        if ($choice -imatch "^G$") {
            Invoke-KaanWingetBulkUpgrade -DryRun:$sync.DryRun | Out-Null
            Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            continue
        }
        if ($choice -imatch "^W$") {
            Install-KaanWingetAutoUpdate -DryRun:$sync.DryRun | Out-Null
            Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            continue
        }
        if ($choice -imatch "^X$") {
            Uninstall-KaanWingetAutoUpdate -DryRun:$sync.DryRun | Out-Null
            Read-Host "`n  Devam etmek icin ENTER tusuna basin..."
            continue
        }

        if ($choice -imatch "^(T|all)$") {
            $selectedApps = $appsList
        } elseif ($choice -imatch "^A$") {
            $searchQuery = Read-Host "  Aranacak kelimeyi girin"
            if ([string]::IsNullOrWhiteSpace($searchQuery)) { continue }
            # KULTUR TUZAGI: -like'in buyuk/kucuk harf esitligi gecerli kulture gore
            # yapilir; tr-TR'de 'IDM' -like '*idm*' FALSE doner ve icinde I/i gecen
            # uygulamalar aranamaz. Arayuz tarafi (Find-AppsByNameOrDescription) ayni
            # nedenle ordinal karsilastirmaya gecirildi; CLI de ayni sozlesmeyi kullanir.
            $matched = $appsList | Where-Object {
                $hit = $false
                foreach ($field in @($_.Name, $_.Id, $_.Category)) {
                    $text = [string]$field
                    if (-not [string]::IsNullOrEmpty($text) -and $text.IndexOf($searchQuery, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                        $hit = $true
                        break
                    }
                }
                $hit
            }
            if ($matched) {
                Write-Host "`n  Eslesen Uygulamalar:" -ForegroundColor Green
                $matched | ForEach-Object { Write-Host "  [$($_.Index)] $($_.Name) ($($_.Id))" }
                $subChoice = Read-Host "`n  Kurulacak numaralar (orn: 1,2) veya [0] Iptal"
                if ($subChoice -and $subChoice -ne "0") {
                    $indexes = $subChoice -split "[, ]" | Where-Object { $_ -match "^[0-9]{1,9}$" } | ForEach-Object { [int]$_ }
                    $selectedApps = @($appsList | Where-Object { $_.Index -in $indexes })
                }
            } else {
                Write-Warning "Eslesen uygulama bulunamadi."
                Start-Sleep -Seconds 1
            }
        } elseif ($choice -imatch "^K$") {
            # KATEGORI LISTESI KATALOGDAN URETILIR, ELLE YAZILMAZ.
            # Onceki istem sabit bir liste oneriyordu ve iki adi katalogda YOKTU:
            # "Gaming" (gercek ad: "Games") ve "Media" (gercek: "Multimedia Tools").
            # Onerilen adi yazan kullanici sifir sonuc aliyor, hicbir hata da
            # gormuyordu - istem yanlis bilgi veriyordu. Ayrica katalogdaki
            # "Communications", "Document", "Microsoft Tools", "Pro Tools" ve
            # "Selfhosted Tools" hic anilmiyordu.
            $availableCats = @($appsList |
                Select-Object -ExpandProperty Category -ErrorAction SilentlyContinue |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
                Select-Object -Unique | Sort-Object)

            if ($availableCats.Count -gt 0) {
                Write-Host "`n  Mevcut kategoriler: $($availableCats -join ', ')" -ForegroundColor DarkGray
            }
            $catName = Read-Host "  Kategori adi girin (bos birakip ENTER = iptal)"

            if ([string]::IsNullOrWhiteSpace($catName)) {
                Write-Host "  Islem iptal edildi." -ForegroundColor Yellow
                $selectedApps = @()
            } else {
                $selectedApps = @($appsList | Where-Object {
                    $c = [string]$_.Category
                    -not [string]::IsNullOrEmpty($c) -and $c.IndexOf($catName, [System.StringComparison]::OrdinalIgnoreCase) -ge 0
                })
                if (@($selectedApps).Count -eq 0) {
                    Write-Host "  '$catName' ile eslesen kategori yok. Gecerli kategoriler: $($availableCats -join ', ')" -ForegroundColor Yellow
                    Start-Sleep -Milliseconds 1200
                }
            }
        } else {
            $indexes = $choice -split "[, ]" | Where-Object { $_ -match "^[0-9]{1,9}$" } | ForEach-Object { [int]$_ }
            $selectedApps = @($appsList | Where-Object { $_.Index -in $indexes })
        }

        if ($selectedApps.Count -gt 0) {
            Write-Host "`n  Secilen $($selectedApps.Count) uygulama kurulacak:" -ForegroundColor Cyan
            $selectedApps | ForEach-Object { Write-Host "  -> $($_.Name) ($($_.Id))" -ForegroundColor White }
            $confirm = Read-Host "`n  Kurulumu baslatmak istiyor musunuz? (E/H)"
            if ($confirm -imatch "^(E|Y)$") {
                foreach ($app in $selectedApps) {
                    Install-KaanApplication -PackageId $app.Id -Name $app.Name -DryRun:$sync.DryRun
                }
                Write-Host "`n  Tum secilen uygulamalarin kurulum sureci tamamlandi." -ForegroundColor Green
                Read-Host "  Devam etmek icin ENTER tusuna basin..."
            }
        }
    }
}
