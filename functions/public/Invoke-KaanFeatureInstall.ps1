function Invoke-KaanFeatureInstall {
    <#
    .SYNOPSIS
        Windows İsteğe Bağlı Özelliklerini (WSL, Hyper-V, Sandbox, .NET 3.5, OpenSSH vb.) kurar veya kaldırır.
    .DESCRIPTION
        SEMA NOTU - SESSIZ NO-OP DUZELTMESI:
        Onceki surum config/feature.json'da BULUNMAYAN iki alani okuyordu:
        "$feat.Features" (cogul) ve "$feat.Name". Gercek sema alanlari
        "feature" (tekil, kucuk harf) ve "Content"tir. PowerShell ozellik
        erisimi buyuk/kucuk harf duyarsizdir ama "Features" ile "feature"
        FARKLI dizelerdir; bu yuzden $feat.Features her zaman $null donuyor,
        foreach dongusu SIFIR kez donuyor ve Enable-WindowsOptionalFeature HIC
        cagrilmiyordu. Buna ragmen fonksiyon sonunda yesil renkte
        "islemi tamamlandi" yaziyordu: kullanici Hyper-V / WSL / Sandbox /
        .NET 3.5 sectiginde hicbir sey yapilmadigi halde BASARI gorup makineyi
        yeniden baslatiyordu.

        Ayrica GUI yolu (Invoke-WinUtilFeatureInstall) ayni JSON'da hem
        "feature" dizisini hem "InvokeScript" / "UndoScript" bloklarini isliyordu;
        TUI yolu da artik ayni sozlesmede calisir.

        feature.json'daki 33 girdinin bircogu Type=Button panel kisayollaridir;
        hicbiri islenemiyorsa artik BASARI degil ACIK BIR UYARI bildirilir.
    .PARAMETER FeatureKey
        config/feature.json icindeki girdi anahtari (orn. WPFFeatureshyperv).
    .PARAMETER Uninstall
        DISM ozelliklerini devre disi birakir ve betik tabanli ozellikler icin UndoScript bloklarini calistirir.
    .PARAMETER DryRun
        Hicbir degisiklik yapmadan ne yapilacagini raporlar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FeatureKey,
        [switch]$Uninstall,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $feat = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.feature) {
        $sync.configs.feature.$FeatureKey
    } else {
        $null
    }

    if (-not $feat) {
        Write-Error "Gecersiz ozellik anahtari: $FeatureKey"
        return $false
    }

    # Sema: gorunen ad "Content" alanindadir ("Name" diye bir alan YOKTUR).
    $displayName = if ([string]::IsNullOrWhiteSpace([string]$feat.Content)) { $FeatureKey } else { [string]$feat.Content }
    $dismFeatures = @($feat.feature | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    $invokeScripts = @($feat.InvokeScript | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    $undoScripts = @($feat.UndoScript | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })

    $actionName = if ($Uninstall) { "Kaldirma" } else { "Etkinlestirme" }

    # Islenebilir icerik YOKSA basari bildirme
    if (-not $Uninstall) {
        if ($dismFeatures.Count -eq 0 -and $invokeScripts.Count -eq 0) {
            Write-Host "`n[FEATURE] '$displayName' bu menuden uygulanamaz." -ForegroundColor Yellow
            Write-Host "          Bu girdi bir DISM ozelligi degil; arayuz dugmesi/panel kisayolu (Type=$($feat.Type))." -ForegroundColor DarkYellow
            Write-KaanUiLog -Level "WARN" -Component "Feature" -Message "'$FeatureKey' islenebilir 'feature' veya 'InvokeScript' icermiyor; islem yapilmadi."
            return $false
        }
    } else {
        if ($dismFeatures.Count -eq 0 -and $undoScripts.Count -eq 0) {
            Write-Host "`n[FEATURE] '$displayName' geri alinamaz: tanimli 'feature' veya 'UndoScript' bulunmuyor." -ForegroundColor Yellow
            Write-KaanUiLog -Level "WARN" -Component "Feature" -Message "'$FeatureKey' icin geri alma yok ('feature' veya 'UndoScript' eksik)."
            return $false
        }
    }

    Write-Host "`n[FEATURE] $displayName $actionName islemi baslatiliyor..." -ForegroundColor Cyan

    if ($isDryRun) {
        if ($dismFeatures.Count -gt 0) {
            $dryAction = if ($Uninstall) { "devre disi birakilacak" } else { "etkinlestirilecek" }
            Write-Host " [DryRun] DISM ozellikleri ($dryAction): $($dismFeatures -join ', ')" -ForegroundColor Yellow
        }
        if (-not $Uninstall -and $invokeScripts.Count -gt 0) {
            Write-Host " [DryRun] $($invokeScripts.Count) InvokeScript blogu calistirilacak." -ForegroundColor Yellow
        }
        if ($Uninstall -and $undoScripts.Count -gt 0) {
            Write-Host " [DryRun] $($undoScripts.Count) UndoScript blogu calistirilacak." -ForegroundColor Yellow
        }
        return $true
    }

    $failed = 0

    if ($Uninstall) {
        # Geri alma siralamasi: Once UndoScript (yapilandirma/servis temizligi), ardindan DISM ozelliklerini kapatma
        foreach ($script in $undoScripts) {
            try {
                Write-Host " -> Geri alma betigi calistiriliyor: $FeatureKey" -ForegroundColor White
                Invoke-Command -ScriptBlock ([scriptblock]::Create([string]$script)) -ErrorAction Stop
                Write-Host "    [OK] Geri alma betigi tamamlandi." -ForegroundColor Green
            } catch {
                $failed++
                Write-Host "    [HATA] Geri alma betigi basarisiz: $($_.Exception.Message)" -ForegroundColor Red
                Write-KaanUiLog -Level "ERROR" -Component "Feature" -Message "Ozellik geri alma betigi basarisiz ($FeatureKey): $($_.Exception.Message)"
            }
        }

        foreach ($fName in $dismFeatures) {
            try {
                Write-Host " -> Devre disi birakiliyor: $fName" -ForegroundColor White
                Disable-WindowsOptionalFeature -Online -FeatureName $fName -NoRestart -ErrorAction Stop | Out-Null
                Write-Host "    [OK] Basarili: $fName" -ForegroundColor Green
            } catch {
                $failed++
                Write-Host "    [HATA] Islem basarisiz: $fName - $($_.Exception.Message)" -ForegroundColor Red
                Write-KaanUiLog -Level "ERROR" -Component "Feature" -Message "Ozellik islenemedi ($fName): $($_.Exception.Message)"
            }
        }
    } else {
        # Kurulum siralamasi: Once DISM ozelliklerini acma, ardindan InvokeScript calistirma
        foreach ($fName in $dismFeatures) {
            try {
                Write-Host " -> Etkinlestiriliyor: $fName" -ForegroundColor White
                Enable-WindowsOptionalFeature -Online -FeatureName $fName -All -NoRestart -ErrorAction Stop | Out-Null
                Write-Host "    [OK] Basarili: $fName" -ForegroundColor Green
            } catch {
                $failed++
                Write-Host "    [HATA] Islem basarisiz: $fName - $($_.Exception.Message)" -ForegroundColor Red
                Write-KaanUiLog -Level "ERROR" -Component "Feature" -Message "Ozellik islenemedi ($fName): $($_.Exception.Message)"
            }
        }

        foreach ($script in $invokeScripts) {
            try {
                Write-Host " -> Betik calistiriliyor: $FeatureKey" -ForegroundColor White
                Invoke-Command -ScriptBlock ([scriptblock]::Create([string]$script)) -ErrorAction Stop
                Write-Host "    [OK] Betik tamamlandi." -ForegroundColor Green
            } catch {
                $failed++
                Write-Host "    [HATA] Betik basarisiz: $($_.Exception.Message)" -ForegroundColor Red
                Write-KaanUiLog -Level "ERROR" -Component "Feature" -Message "Ozellik betigi basarisiz ($FeatureKey): $($_.Exception.Message)"
            }
        }
    }

    if ($failed -gt 0) {
        Write-Host "[FEATURE] $displayName islemi EKSIK tamamlandi ($failed adim basarisiz)." -ForegroundColor Red
        return $false
    }

    Write-Host "[FEATURE] $displayName islemi tamamlandi. Bazi ozellikler sistem yeniden baslatildiktan sonra tam aktiflesir." -ForegroundColor Green
    return $true
}
