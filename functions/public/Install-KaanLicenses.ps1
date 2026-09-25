function Install-KaanLicenses {
    <#
    .SYNOPSIS
        WinRAR ve Revo Uninstaller Pro lisanslarini hedef dizinlere yukler ve etkinlestirir.
    .DESCRIPTION
        KULLANICININ KENDI lisans dosyalarini uygulamanin bekledigi dizinlere kopyalar.
        Kaynak klasor: Belgeler\Licenses
          - rarreg.key                  -> WinRAR (Program Files, Program Files (x86), AppData\Roaming)
          - revouninstallerpro5.lic     -> Revo Uninstaller Pro (ProgramData, AppData\Roaming)

        LISANS ICERIGI DEPODA TASINMAZ. Onceki surum WinRAR anahtarini kaynak koda
        GOMULU tutuyor, Revo lisansini da sabit bir Google Drive baglantisindan
        indiriyordu. Depo herkese acik yayinlandiginda bu, ticari lisans
        atlatma materyalinin DAGITIMI olurdu; ayrica indirilen dosya kullanicinin
        kendi lisansi da degildi. Artik yalnizca KULLANICININ sagladigi dosyalar
        kopyalanir; dosya yoksa islem acikca ATLANIR ve bu bildirilir.
    #>
    [CmdletBinding()]
    param(
        [switch]$Force,

        # Office'i Microsoft'un RESMI Click-to-Run CDN'inden kurar.
        # Aktivasyon atlatilmaz; lisans Microsoft 365 hesabi veya urun anahtari ile saglanir.
        [switch]$IncludeOffice,

        [switch]$DryRun,

        # SHA-256 SABITLEME (istege bagli). Verilirse lisans dosyasi hedef
        # dizinlere YAZILMADAN ONCE ozeti dogrulanir; tutmuyorsa dosya
        # UYGULANMAZ. Bilinen bir ozet UYDURULMAZ - deger yalnizca cagiran
        # tarafindan saglanir, cunku lisans dosyalari kullaniciya ozeldir.
        # Bos birakilirsa mevcut icerik denetimleri (boyut + HTML tuzagi)
        # gecerli kalir.
        [ValidatePattern("^$|^[0-9a-fA-F]{64}$")]
        [string]$RarRegSha256,

        [ValidatePattern("^$|^[0-9a-fA-F]{64}$")]
        [string]$RevoLicSha256
    )

    # DENETIM BULGUSU: $DryRun daha once YALNIZCA istege bagli Office dalinda
    # dikkate aliniyordu; WinRAR ve Revo bolumleri DryRun'da bile lisans dosyasi
    # YAZIYOR ve Google Drive'dan indirme yapiyordu. Bayrak artik tum govdeyi baglar.
    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    # Dosya ozeti beklenenle tutuyor mu? Beklenen bos ise dogrulama ATLANIR
    # (sabitleme istege baglidir), ancak verilmisse UYUSMAZLIK yazmayi engeller.
    function Test-KaanLicenseHash {
        param([string]$Path, [string]$Expected, [string]$Label)
        if ([string]::IsNullOrWhiteSpace($Expected)) { return $true }
        try {
            $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Licenses" -Message "$Label ozeti hesaplanamadi; dosya UYGULANMADI: $($_.Exception.Message)"
            return $false
        }
        if ([string]::Equals($actual, $Expected, [StringComparison]::OrdinalIgnoreCase)) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Licenses" -Message "$Label SHA-256 dogrulandi."
            return $true
        }
        Write-KaanUiLog -Level "ERROR" -Component "Licenses" -Message "$Label SHA-256 UYUSMUYOR (beklenen $Expected, bulunan $actual); dosya UYGULANMADI."
        return $false
    }

    Write-Host "`n====================================================================" -ForegroundColor Cyan
    Write-Host "     KAAN LISANS AKTIVASYON & OTOMATIK YUKLEME MOTORU             " -ForegroundColor Cyan
    Write-Host "====================================================================" -ForegroundColor Cyan
    if ($isDryRun) {
        Write-Host " [DryRun] Hicbir dosya yazilmayacak, indirme yapilmayacak." -ForegroundColor DarkGray
    }

    # Lisans dosyalarinin KAYNAK klasoru. Kullanici kendi satin aldigi dosyalari
    # buraya birakir; birden fazla potansiyel konum (Documents, Belgeler, profil) taranir.
    # No machine-specific path: an earlier version also probed one user's own profile folder.
    # GetFolderPath returns an empty string for accounts without a Documents folder, and
    # Join-Path refuses an empty base, so empty bases are skipped rather than thrown on.
    $documentsDir = [Environment]::GetFolderPath('MyDocuments')
    # @() around the whole pipeline: one surviving candidate would otherwise be a bare string,
    # and $candidateDirs[0] its first character
    $candidateDirs = @(@(
        $(if (-not [string]::IsNullOrWhiteSpace($documentsDir)) { Join-Path $documentsDir "Licenses" }),
        $(if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) { Join-Path $env:USERPROFILE "Documents\Licenses" }),
        $(if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) { Join-Path $env:USERPROFILE "Belgeler\Licenses" })
    ) | Where-Object { $_ } | Select-Object -Unique)

    $licenseSourceDir = $null
    foreach ($cand in $candidateDirs) {
        if (Test-Path -LiteralPath $cand -PathType Container) {
            $licenseSourceDir = $cand
            break
        }
    }
    if ($null -eq $licenseSourceDir) {
        if ($candidateDirs.Count -eq 0) {
            Write-Host " -> [ATLANDI] Belgeler klasoru bulunamadi; lisans kaynagi aranacak yer yok." -ForegroundColor Yellow
            Write-KaanUiLog -Level "WARN" -Component "Licenses" -Message "Lisanslar ATLANDI; Belgeler klasoru ve USERPROFILE yok."
            return $false
        }
        $licenseSourceDir = $candidateDirs[0]
    }

    $appliedCount = 0
    $skippedCount = 0

    # 1. WinRAR Lisans Dosyasini Yerlestir (KULLANICININ rarreg.key dosyasindan)
    Write-Host "[Lisans] WinRAR lisansi (rarreg.key) yukleniyor..." -ForegroundColor Yellow
    $rarSource = Join-Path $licenseSourceDir "rarreg.key"

    if (-not (Test-Path -LiteralPath $rarSource -PathType Leaf)) {
        # Diger adaylarda rarreg.key var mi kontrol et
        foreach ($cand in $candidateDirs) {
            $altRar = Join-Path $cand "rarreg.key"
            if (Test-Path -LiteralPath $altRar -PathType Leaf) {
                $rarSource = $altRar
                $licenseSourceDir = $cand
                break
            }
        }
    }

    if (-not (Test-Path -LiteralPath $rarSource -PathType Leaf)) {
        # SESSIZ GECILMEZ: kullanici neyi nereye koyacagini ogrenmeli.
        Write-Host " -> [ATLANDI] WinRAR lisans dosyasi bulunamadi: $rarSource" -ForegroundColor Yellow
        Write-Host "              Kendi rarreg.key dosyanizi bu konuma koyup tekrar calistirin." -ForegroundColor Gray
        Write-KaanUiLog -Level "WARN" -Component "Licenses" -Message "WinRAR lisansi ATLANDI; kaynak dosya yok: $rarSource"
        $skippedCount++
    } elseif (-not (Test-KaanLicenseHash -Path $rarSource -Expected $RarRegSha256 -Label "WinRAR lisansi")) {
        $skippedCount++
    } else {
        $winrarDirs = @(
            "$env:ProgramFiles\WinRAR",
            "$env:APPDATA\WinRAR"
        )
        if (Test-Path "${env:ProgramFiles(x86)}") {
            $winrarDirs += "${env:ProgramFiles(x86)}\WinRAR"
        }

        $rarBytes = [System.IO.File]::ReadAllBytes($rarSource)
        foreach ($dir in ($winrarDirs | Select-Object -Unique)) {
            if ($isDryRun) {
                Write-Host " -> [DryRun] WinRAR lisansi yazilacakti: $(Join-Path $dir 'rarreg.key')" -ForegroundColor DarkGray
                continue
            }
            try {
                if (-not (Test-Path $dir)) {
                    New-Item -ItemType Directory -Path $dir -Force -ErrorAction SilentlyContinue | Out-Null
                }
                $targetKey = Join-Path $dir "rarreg.key"
                [System.IO.File]::WriteAllBytes($targetKey, $rarBytes)
                Write-Host " -> [OK] WinRAR Lisansi uygulandi: $targetKey" -ForegroundColor Green
                $appliedCount++
            } catch {
                Write-Warning "WinRAR lisansi uygulanamadi ($dir): $($_.Exception.Message)"
            }
        }
    }
    # 2. Revo Uninstaller Pro Lisans Dosyasini Yerlestir
    Write-Host "[Lisans] Revo Uninstaller Pro lisansi (revouninstallerpro5.lic) yukleniyor..." -ForegroundColor Yellow
    $revoDirs = @(
        "$env:ProgramData\VS Revo Group\Revo Uninstaller Pro",
        "$env:APPDATA\VS Revo Group\Revo Uninstaller Pro",
        "$env:LOCALAPPDATA\VS Revo Group\Revo Uninstaller Pro"
    )

    $revoLicPath = Join-Path $licenseSourceDir "revouninstallerpro5.lic"
    if (-not (Test-Path -LiteralPath $revoLicPath -PathType Leaf)) {
        foreach ($cand in $candidateDirs) {
            $altRevo = Join-Path $cand "revouninstallerpro5.lic"
            if (Test-Path -LiteralPath $altRevo -PathType Leaf) {
                $revoLicPath = $altRevo
                break
            }
        }
    }

    if (-not (Test-Path -LiteralPath $revoLicPath -PathType Leaf)) {
        Write-Host " -> [ATLANDI] Revo lisans dosyasi bulunamadi: $revoLicPath" -ForegroundColor Yellow
        Write-Host "              Kendi revouninstallerpro5.lic dosyanizi bu konuma koyun." -ForegroundColor Gray
        Write-KaanUiLog -Level "WARN" -Component "Licenses" -Message "Revo lisansi ATLANDI; kaynak dosya yok: $revoLicPath"
        $skippedCount++
    } elseif (-not (Test-KaanLicenseHash -Path $revoLicPath -Expected $RevoLicSha256 -Label "Revo Uninstaller Pro lisansi")) {
        $skippedCount++
    } else {
        $revoBytes = [System.IO.File]::ReadAllBytes($revoLicPath)
        foreach ($dir in ($revoDirs | Select-Object -Unique)) {
            if ($isDryRun) {
                Write-Host " -> [DryRun] Revo lisansi yazilacakti: $(Join-Path $dir 'revouninstallerpro5.lic')" -ForegroundColor DarkGray
                continue
            }
            try {
                if (-not (Test-Path $dir)) {
                    New-Item -ItemType Directory -Path $dir -Force -ErrorAction SilentlyContinue | Out-Null
                }
                $targetLic = Join-Path $dir "revouninstallerpro5.lic"
                [System.IO.File]::WriteAllBytes($targetLic, $revoBytes)
                Write-Host " -> [OK] Revo Uninstaller Pro Lisansi uygulandi: $targetLic" -ForegroundColor Green
                $appliedCount++
            } catch {
                Write-Warning "Revo lisansi uygulanamadi ($dir): $($_.Exception.Message)"
            }
        }
    }

    # 3. Microsoft Office (istege bagli) - RESMI Click-to-Run CDN dagitimi
    if ($IncludeOffice) {
        Write-Host "[Lisans] Microsoft Office resmi CDN dagitimi baslatiliyor..." -ForegroundColor Yellow
        $officeInstalled = Install-KaanOfficeC2R -DryRun:$isDryRun
        if ($officeInstalled -eq $true) {
            Write-Host " -> [OK] Office dagitimi tamamlandi." -ForegroundColor Green
            if (-not $isDryRun) { Get-KaanOfficeStatus | Out-Null }
        } else {
            Write-Warning "Office dagitimi tamamlanamadi; ayrinti icin gunlugu inceleyin."
        }
        Write-Host " -> [BILGI] Office lisansi Microsoft 365 hesabiniz veya urun anahtariniz ile etkinlestirilir." -ForegroundColor Cyan
    }

    Write-Host "====================================================================" -ForegroundColor Cyan
    if ($isDryRun) {
        Write-Host " [Lisans] DryRun tamamlandi - hicbir dosya yazilmadi." -ForegroundColor DarkGray
    } elseif ($appliedCount -gt 0) {
        Write-Host " [Lisans] $appliedCount lisans dosyasi uygulandi, $skippedCount kaynak atlandi." -ForegroundColor Green
        Write-KaanUiLog -Level "SUCCESS" -Component "Licenses" -Message "$appliedCount adet lisans dosyasi (WinRAR / Revo Pro) hedef dizinlere basariyla uygulandi."
    } else {
        # ONCEDEN: hicbir lisans uygulanmasa da "aktivasyon tamamlandi!" yaziyordu.
        Write-Host " [Lisans] HICBIR lisans uygulanmadi. Kaynak klasor: $licenseSourceDir" -ForegroundColor Yellow
    }
    Write-Host "====================================================================`n" -ForegroundColor Cyan

    return ($isDryRun -or $appliedCount -gt 0)
}
