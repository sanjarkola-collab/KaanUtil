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
        "feature" dizisini hem "InvokeScript" bloklarini isliyordu; TUI yolu
        InvokeScript'i hic calistirmiyordu. Iki motor artik ayni sozlesmede.

        feature.json'daki 33 girdinin yalnizca 6'sinda DISM "feature" dizisi
        vardir. Geri kalanlar Type=Button panel kisayollari veya InvokeScript
        tabanlidir; hicbiri islenemiyorsa artik BASARI degil ACIK BIR UYARI
        bildirilir.
    .PARAMETER FeatureKey
        config/feature.json icindeki girdi anahtari (orn. WPFFeatureshyperv).
    .PARAMETER Uninstall
        DISM ozelliklerini devre disi birakir. InvokeScript girdilerinin geri
        alma karsiligi olmadigi icin bu kipte atlanirlar.
    .PARAMETER DryRun
        Hicbir degisiklik yapmadan ne yapilacagini raporlar.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$FeatureKey,
        [switch]$Uninstall,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $feat = $sync.configs.feature.$FeatureKey

    if (-not $feat) {
        Write-Error "Gecersiz ozellik anahtari: $FeatureKey"
        return $false
    }

    # Sema: gorunen ad "Content" alanindadir ("Name" diye bir alan YOKTUR).
    $displayName = if ([string]::IsNullOrWhiteSpace([string]$feat.Content)) { $FeatureKey } else { [string]$feat.Content }
    $dismFeatures = @($feat.feature | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    $invokeScripts = @($feat.InvokeScript | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })

    $actionName = if ($Uninstall) { "Kaldirma" } else { "Etkinlestirme" }

    # Islenebilir icerik YOKSA basari bildirme - bu, onceki surumun en zararli
    # davranisiydi.
    if ($dismFeatures.Count -eq 0 -and $invokeScripts.Count -eq 0) {
        Write-Host "`n[FEATURE] '$displayName' bu menuden uygulanamaz." -ForegroundColor Yellow
        Write-Host "          Bu girdi bir DISM ozelligi degil; arayuz dugmesi/panel kisayolu (Type=$($feat.Type))." -ForegroundColor DarkYellow
        Write-KaanUiLog -Level "WARN" -Component "Feature" -Message "'$FeatureKey' islenebilir 'feature' veya 'InvokeScript' icermiyor; islem yapilmadi."
        return $false
    }

    if ($Uninstall -and $dismFeatures.Count -eq 0) {
        Write-Host "`n[FEATURE] '$displayName' geri alinamaz: yalnizca InvokeScript icerir, DISM ozelligi yoktur." -ForegroundColor Yellow
        Write-KaanUiLog -Level "WARN" -Component "Feature" -Message "'$FeatureKey' icin geri alma yok (InvokeScript girdisi)."
        return $false
    }

    Write-Host "`n[FEATURE] $displayName $actionName islemi baslatiliyor..." -ForegroundColor Cyan

    if ($isDryRun) {
        if ($dismFeatures.Count -gt 0) {
            Write-Host " [DryRun] DISM ozellikleri: $($dismFeatures -join ', ')" -ForegroundColor Yellow
        }
        if ($invokeScripts.Count -gt 0 -and -not $Uninstall) {
            Write-Host " [DryRun] $($invokeScripts.Count) InvokeScript blogu calistirilacak." -ForegroundColor Yellow
        }
        return $true
    }

    $failed = 0

    foreach ($fName in $dismFeatures) {
        try {
            if ($Uninstall) {
                Write-Host " -> Devre disi birakiliyor: $fName" -ForegroundColor White
                Disable-WindowsOptionalFeature -Online -FeatureName $fName -NoRestart -ErrorAction Stop | Out-Null
            } else {
                Write-Host " -> Etkinlestiriliyor: $fName" -ForegroundColor White
                Enable-WindowsOptionalFeature -Online -FeatureName $fName -All -NoRestart -ErrorAction Stop | Out-Null
            }
            Write-Host "    [OK] Basarili: $fName" -ForegroundColor Green
        } catch {
            # -ErrorAction Stop ZORUNLU: SilentlyContinue ile hata catch'e hic
            # dusmez ve her ozellik "[OK] Basarili" gorunurdu.
            $failed++
            Write-Host "    [HATA] Islem basarisiz: $fName - $($_.Exception.Message)" -ForegroundColor Red
            Write-KaanUiLog -Level "ERROR" -Component "Feature" -Message "Ozellik islenemedi ($fName): $($_.Exception.Message)"
        }
    }

    if (-not $Uninstall) {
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
