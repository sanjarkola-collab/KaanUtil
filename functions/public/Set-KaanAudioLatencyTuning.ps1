function Set-KaanAudioLatencyTuning {
    <#
    .SYNOPSIS
        MMCSS ve oyun ses/kare gecikmesini sifir mikro-takilma icin optimize eder.
    .DESCRIPTION
        SystemResponsiveness degerini 10 yaparak multimedya onceligini korurken
        oyun/ses DPC gecikmesini dusurur. MMCSS Games onceliklerini yapilandirir.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak degisiklikleri simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "MMCSS" -Message "MMCSS Oyun ve Ses Gecikmesi Optimizasyonu baslatiliyor (DryRun=$isDryRun)..."

    $profilePath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"

    # Games gorev profilinin tek sahibi Set-KaanMmcssTuning (asagida cagrilir)
    $tweaks = @(
        @{ Path = $profilePath; Name = "SystemResponsiveness"; Type = "DWord"; Value = 10 }
    )

    # Yazma hatalari yutulup kosulsuz $true donulurse cagiran katman ayarin
    # uygulandigini saniyor; olculebilir bir gecikme iyilestirmesi beklenirken
    # hicbir sey degismemis oluyor.
    $failed = 0
    $applied = 0

    foreach ($t in $tweaks) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "MMCSS" -Message "[DryRun] $($t.Path) -> $($t.Name) = $($t.Value)"
            continue
        }

        try {
            if (-not (Test-Path -LiteralPath $t.Path)) {
                New-Item -Path $t.Path -ItemType Directory -Force | Out-Null
            }
            Set-ItemProperty -LiteralPath $t.Path -Name $t.Name -Value $t.Value -Type $t.Type -Force -ErrorAction Stop
            $applied++
        } catch {
            $failed++
            Write-KaanUiLog -Level "WARN" -Component "MMCSS" -Message "Ayar yazilamadi ($($t.Name)): $($_.Exception.Message)"
        }
    }

    if (Set-KaanMmcssTuning -DryRun:$isDryRun) { $applied += 4 } else { $failed++ }

    if ($isDryRun) { return $true }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "MMCSS" -Message "MMCSS ayarlari EKSIK uygulandi: $failed ayar yazilamadi, $applied ayar uygulandi."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "MMCSS" -Message "MMCSS Sistem Yanit Verme ve Oyun Onceliklendirmesi basariyla yapilandirildi ($applied ayar)."
    return $true
}

function Restore-KaanAudioLatencyTuning {
    <#
    .SYNOPSIS
        MMCSS ve oyun ses onceliklerini Windows varsayilanlarina dondurur.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "MMCSS" -Message "MMCSS Oyun ve Ses ayarlari varsayilana donduruluyor..."

    $profilePath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"

    # Games gorev profilini Restore-KaanMmcssTuning dondurur (asagida cagrilir)
    $defaults = @(
        @{ Path = $profilePath; Name = "SystemResponsiveness"; Type = "DWord"; Value = 20 }
    )

    # BASARISIZLIK ARTIK SAYILIYOR.
    # Onceki surumde bes yazmanin her biri catch icinde WARN'a dusuyor,
    # ardindan KOSULSUZ SUCCESS loglanip 'return $true' donuyordu: yonetici
    # hakki olmayan bir kosumda BESI DE basarisiz olsa kullaniciya "MMCSS Oyun
    # ve Ses ayarlari varsayilana donduruldu" yaziliyordu. Bu bir GERI ALMA
    # fonksiyonu; yanlis basari bildirmesi, kullanicinin sistemi eski haline
    # dondurdugunu sanmasi demektir.
    $failed = 0

    foreach ($d in $defaults) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "MMCSS" -Message "[DryRun] $($d.Path) -> $($d.Name) = $($d.Value) (Varsayilan)"
            continue
        }

        try {
            if (Test-Path -LiteralPath $d.Path) {
                Set-ItemProperty -LiteralPath $d.Path -Name $d.Name -Value $d.Value -Type $d.Type -Force -ErrorAction Stop
            }
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "AudioLatency" -Message "Ses gecikme kaydi yazilamadi ($($d.Path) -> $($d.Name)): $($_.Exception.Message)"
        }
    }

    if (-not (Restore-KaanMmcssTuning -DryRun:$isDryRun)) { $failed++ }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "MMCSS" -Message "MMCSS geri alma TAMAMLANAMADI: $failed / $($defaults.Count) deger yazilamadi."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "MMCSS" -Message "MMCSS Oyun ve Ses ayarlari varsayilana donduruldu."
    return $true
}