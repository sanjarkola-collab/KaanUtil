function Set-KaanTcpCongestionProvider {
    <#
    .SYNOPSIS
        TCP tikaniklik denetim saglayicisini (congestion provider) geri alinabilir sekilde CUBIC'e sabitler.
    .DESCRIPTION
        Zero-Ping matrisi: tikaniklik saglayicisi CUBIC olmalidir.

        NEDEN AYRI BIR FONKSIYON:
        Bu ayar 'netsh int tcp set global' ile DEGIL, supplemental sablon uzerinden
        yonetilir. Set-KaanTcpGlobalTuning'in geri alma dongusu her anahtari
        "netsh int tcp set global <key>=<deger>" olarak calistirdigi icin bu ayari
        oraya eklemek geri almayi BOZARDI. Bu yuzden kendi durum dosyasiyla ayrildi.

        DURUSTLUK NOTU - BBR2 YOKTUR:
        Windows TCP yigininda BBR/BBR2 saglayicisi BULUNMAZ; bu bir Linux
        ozelligidir. Windows'ta gecerli saglayicilar CUBIC, NewReno ve DCTCP'dir.
        Windows 11 zaten VARSAYILAN olarak CUBIC kullanir; bu fonksiyonun degeri,
        bir "optimizasyon" scriptinin saglayiciyi NewReno/CTCP'ye cevirdigi
        makinelerde durumu geri getirmektir. Zaten CUBIC ise hicbir sey yapilmaz.
    .PARAMETER Undo
        Kayitli onceki saglayiciyi geri yukler.
    .PARAMETER DryRun
        Degisiklikleri simule eder.
    .PARAMETER SettingName
        Hedef supplemental sablon (varsayilan: Internet).
    .OUTPUTS
        [bool] Islem basariliysa $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$SettingName = "Internet",
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\tcp-congestion.json"
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $target = "CUBIC"

    if (-not (Get-Command Get-NetTCPSetting -ErrorAction SilentlyContinue) -or
        -not (Get-Command Set-NetTCPSetting -ErrorAction SilentlyContinue)) {
        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Get/Set-NetTCPSetting bu sistemde yok; tikaniklik saglayicisi degistirilmedi."
        return $false
    }

    # ---------------- Geri alma ----------------
    if ($Undo) {
        if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Tikaniklik saglayicisi geri alma kaydi yok; degisiklik yapilmadi."
            return $false
        }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { return $false }
        try {
            $saved = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Tikaniklik geri alma kaydi okunamadi: $($_.Exception.Message)"
            return $false
        }

        $previous = [string]$saved.CongestionProvider
        if ([string]::IsNullOrWhiteSpace($previous)) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Kayitli onceki saglayici bos; degisiklik yapilmadi."
            return $false
        }
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] Tikaniklik saglayicisi geri yuklenecek: $previous"
            return $true
        }
        try {
            Set-NetTCPSetting -SettingName ([string]$saved.SettingName) -CongestionProvider $previous -ErrorAction Stop
            Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Tikaniklik saglayicisi geri yuklendi: $previous"
            return $true
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Tikaniklik saglayicisi geri alinamadi: $($_.Exception.Message)"
            return $false
        }
    }

    # ---------------- Uygulama ----------------
    try {
        $setting = Get-NetTCPSetting -SettingName $SettingName -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "TCP sablonu okunamadi ($SettingName): $($_.Exception.Message)"
        return $false
    }

    $current = [string]$setting.CongestionProvider
    if ([string]::IsNullOrWhiteSpace($current)) {
        # Mevcut deger OKUNAMADI: geri alinamayacagi icin DOKUNULMAZ.
        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Mevcut tikaniklik saglayicisi okunamadi; geri alinamayacagi icin ATLANDI."
        return $false
    }

    if ([string]::Equals($current, $target, [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Tikaniklik saglayicisi zaten '$target'; degisiklik gerekmedi."
        return $true
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] Tikaniklik saglayicisi '$current' -> '$target' yapilacak."
        return $true
    }

    # Degisiklikten ONCE geri alma kaydi yazilir; yazilamazsa hicbir sey uygulanmaz.
    try {
        # The record is replayed with admin rights: its folder is hardened and an existing record
        # whose owner is not trusted is neither merged nor overwritten
        if (-not (Initialize-KaanStateDirectory -Path $StatePath -Component "Network")) { throw "Geri alma klasoru guvenli sekilde hazirlanamadi." }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { throw "Mevcut geri alma kaydinin sahibi guvenilir degil." }
        ([pscustomobject][ordered]@{
            SettingName        = $SettingName
            CongestionProvider = $current
        } | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath $StatePath -Encoding UTF8 -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Tikaniklik geri alma kaydi yazilamadi; ayar degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    try {
        Set-NetTCPSetting -SettingName $SettingName -CongestionProvider $target -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Tikaniklik saglayicisi uygulanamadi: $($_.Exception.Message)"
        return $false
    }

    # Uygulama sonrasi DOGRULAMA: cmdlet hata vermese de surucu degeri
    # reddetmis olabilir.
    $after = [string](Get-NetTCPSetting -SettingName $SettingName -ErrorAction SilentlyContinue).CongestionProvider
    if (-not [string]::Equals($after, $target, [System.StringComparison]::OrdinalIgnoreCase)) {
        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Tikaniklik saglayicisi istenen degere gecmedi (hala '$after')."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Tikaniklik saglayicisi uygulandi: $current -> $target"
    return $true
}
