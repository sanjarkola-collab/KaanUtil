function Show-KaanPresetsMenu {
    <#
    .SYNOPSIS
        Terminal üzerinde config/preset.json içindeki ayar profillerini çalıştırır.
    .DESCRIPTION
        config/preset.json TEK hazır ayar kaynağıdır; arayüzdeki hazır ayar düğmeleri ve -Preset
        komut satırı da aynı listeleri kullanır. Menü, tüm anahtarları Invoke-KaanTweak ile
        uygulanabilen profilleri listeler; yalnız uygulama veya yalnız AppX anahtarı içeren
        profiller Kurulum/AppX sekmelerine aittir ve listelenmez. Her anahtar Invoke-KaanTweak ile
        uygulanır; geri yükleme noktası varsa önce o oluşturulur. Başarısız adımlar adıyla
        raporlanır.
    #>
    [CmdletBinding()]
    param()

    $restorePointKey = "WPFTweaksRestorePoint"

    while ($true) {
        $isDryRun = ($null -ne $sync -and $sync.DryRun -eq $true)
        Show-KaanBanner -SubTitle "Ön Tanımlı Hızlı Profiller (config/preset.json)"

        $presetConfig = if ($null -ne $sync -and $null -ne $sync.configs) { $sync.configs.preset } else { $null }
        $menuPresets = [System.Collections.Generic.List[object]]::new()
        if ($null -ne $presetConfig) {
            foreach ($presetProperty in $presetConfig.PSObject.Properties) {
                $keys = @($presetProperty.Value | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) } | ForEach-Object { ([string]$_).Trim() })
                if ($keys.Count -eq 0) { continue }
                $unresolvedCount = 0
                $nonAppxCount = 0
                foreach ($key in $keys) {
                    $keyTargets = @(Resolve-KaanTweakId -TweakId $key)
                    if ($keyTargets.Count -eq 0) { $unresolvedCount++ }
                    $nonAppxCount += @($keyTargets | Where-Object { $_.ConfigName -ne 'appx' }).Count
                }
                if ($unresolvedCount -gt 0 -or $nonAppxCount -eq 0) { continue }
                $menuPresets.Add([pscustomobject]@{ Name = $presetProperty.Name; Keys = $keys })
            }
        }

        if ($menuPresets.Count -eq 0) {
            Write-Host "  config/preset.json yüklenemedi veya uygulanabilir profil yok." -ForegroundColor Red
            Read-Host "  Devam etmek için ENTER'a basın..."
            return
        }

        for ($i = 0; $i -lt $menuPresets.Count; $i++) {
            Write-Host ("  [{0}] {1} ({2} ayar)" -f ($i + 1), $menuPresets[$i].Name, $menuPresets[$i].Keys.Count) -ForegroundColor Cyan
        }
        Write-Host ""
        Write-Host ("  DryRun: {0}" -f $(if ($isDryRun) { "AKTIF (simülasyon, sistem değişmez)" } else { "KAPALI (gerçek işlem)" })) -ForegroundColor $(if ($isDryRun) { "Yellow" } else { "Gray" })
        Write-Host "  [0] Ana Menüye Dön" -ForegroundColor Red
        Write-Host "-----------------------------------------------------------------------------------" -ForegroundColor DarkGray

        $choice = Read-Host ("  Uygulamak istediğiniz profili seçiniz [0-{0}]" -f $menuPresets.Count)
        # $null (not ""): stdin is closed and no answer will come; leave instead of looping on it
        if ($null -eq $choice) { return }
        if ($choice -eq "0") { return }

        $choiceIndex = 0
        if (-not [int]::TryParse([string]$choice, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$choiceIndex) -or $choiceIndex -lt 1 -or $choiceIndex -gt $menuPresets.Count) {
            continue
        }

        $selectedPreset = $menuPresets[$choiceIndex - 1]
        Write-Host "`n  [$($selectedPreset.Name)] Uygulanıyor..." -ForegroundColor Cyan

        # The restore point is taken before anything else changes, as in the GUI.
        $orderedKeys = @(
            @($selectedPreset.Keys | Where-Object { [string]::Equals($_, $restorePointKey, [System.StringComparison]::OrdinalIgnoreCase) })
            @($selectedPreset.Keys | Where-Object { -not [string]::Equals($_, $restorePointKey, [System.StringComparison]::OrdinalIgnoreCase) })
        )

        $failures = [System.Collections.Generic.List[string]]::new()
        foreach ($key in $orderedKeys) {
            $stepResult = $null
            try {
                $stepResult = Invoke-KaanTweak -TweakId $key -DryRun:$isDryRun
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Preset" -Message "$key uygulanamadi: $($_.Exception.Message)"
            }
            if (@($stepResult)[-1] -ne $true) { $failures.Add($key) }
        }

        if ($failures.Count -gt 0) {
            Write-Host "`n  [$($selectedPreset.Name)] Kısmen tamamlandı. Başarısız: $($failures -join ', ')" -ForegroundColor Yellow
        } else {
            Write-Host "`n  [$($selectedPreset.Name)] Başarıyla tamamlandı!" -ForegroundColor Green
        }
        Read-Host "  Devam etmek için ENTER'a basın..."
    }
}
