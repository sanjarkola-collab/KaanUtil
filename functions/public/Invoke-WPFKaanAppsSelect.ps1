function Invoke-WPFKaanAppsSelect {
    <#
    .SYNOPSIS
        Katalogda "kaanSelect": true isaretli TUM uygulamalari secer (Kaan Apps - Oto Secim).
    .DESCRIPTION
        Onceki surum listeyi FONKSIYONUN ICINE gomuyordu (38 winget kimligi +
        38 anahtar) ve kutulari kendi dongusuyle isaretliyordu. Iki olculmus
        sorun vardi:

        1) SESSIZ DUSME. Uygulama kartlari Start-WinUtilInstallAppRendering
           tarafindan KATEGORI KATEGORI, Dispatcher arka plan onceliginde
           uretilir. Dugmeye kartlar bitmeden basildiginda $sync.$appKey
           HENUZ $null olur; eski kod "if ($cbControl)" ile o girdiyi sessizce
           atlar, sonra da atlanmayanlarin sayisini "otomatik secildi" diye
           bildirirdi. Kullanicinin gordugu sayi gercekten secilenden fazlaydi.

        2) GOMULU LISTE. Katalog buyudugunde/degistiginde fonksiyon geride
           kalir; katalogda olmayan bir kimlik yazilirsa hicbir uyari cikmaz.

        Yeni surum ikisini de kokten cozer:
        - Liste KATALOGDAN okunur ("kaanSelect": true). Tek dogruluk kaynagi
          config/applications.json'dur.
        - Secim, depodaki dogrulanmis yol olan Invoke-WPFPresets uzerinden
          uygulanir. O yol once Update-WinUtilSelections ile HER anahtari
          dogrular (bilinmeyen anahtar = istisna, sessiz atlama yok), sonra
          $sync.selectedApps'i yeniler ve Reset-WPFCheckBoxes ile kutulari
          esitler.
        - Henuz uretilmemis kartlar sorun degildir: Initialize-InstallAppEntry
          her yeni kartta "$sync.selectedApps -contains $appKey" kontrolunu
          yapar, yani kategori sonradan cizildiginde kutu isaretli gelir.

        Diger secim dugmeleri (Bundle Developer/Gamer/Security/Office) gibi bu
        dugme de secimi DEGISTIRIR, mevcut secime EKLEMEZ; temizlemek icin
        "Clear Selection" vardir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param()

    $catalog = $null
    if ($null -ne $sync -and $null -ne $sync.configs) {
        $catalog = $sync.configs.applicationsHashtable
    }

    if ($null -eq $catalog) {
        Write-Warning "[Kaan Apps] Uygulama katalogu yuklenmedi - HICBIR secim yapilmadi."
        return $false
    }

    # StrictMode altinda var olmayan uyeye erisim istisna firlatir; bayrak
    # PSObject.Properties uzerinden guvenle okunur.
    $selectKeys = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $catalog.GetEnumerator()) {
        $value = $entry.Value
        if ($null -eq $value) { continue }
        $flag = $value.PSObject.Properties['kaanSelect']
        if ($null -ne $flag -and $flag.Value -eq $true) {
            $rawKey = [string]$entry.Key
            $wpfKey = if ($rawKey -match '^WPFInstall') { $rawKey } else { "WPFInstall$rawKey" }
            if (-not $seen.Contains($wpfKey)) {
                [void]$seen.Add($wpfKey)
                [void]$selectKeys.Add($wpfKey)
            }
        }
    }

    if ($selectKeys.Count -eq 0) {
        Write-Warning "[Kaan Apps] Katalogda 'kaanSelect' isaretli girdi YOK - HICBIR secim yapilmadi."
        return $false
    }

    Write-Host "[Kaan Apps] Katalogda isaretli $($selectKeys.Count) uygulama seciliyor..." -ForegroundColor Cyan

    # Dogrulama + secim + kutu esitleme. Bilinmeyen anahtar burada istisna
    # firlatir ve MEVCUT secim korunur (Invoke-WPFPresets once -ValidateOnly
    # calistirir), yani bozuk bir katalog kullanicinin secimini silmez.
    Invoke-WPFPresets -preset ([string[]]$selectKeys.ToArray()) -imported $true -checkboxfilterpattern "WPFInstall*"

    $selectedCount = 0
    if ($null -ne $sync.selectedApps) { $selectedCount = $sync.selectedApps.Count }

    # Duruslugu olcerek bildir: kac tanesinin kutusu SU AN mevcut, kac tanesi
    # kendi kategorisi cizildiginde isaretlenecek.
    $liveBoxes = 0
    foreach ($key in $selectKeys) {
        if ($null -ne $sync[$key]) { $liveBoxes++ }
    }
    $pending = $selectKeys.Count - $liveBoxes

    if ($selectedCount -ne $selectKeys.Count) {
        Write-Warning "[Kaan Apps] $($selectKeys.Count) girdi isaretliydi ama secim listesinde $selectedCount var - katalog ile arayuz uyumsuz."
    }

    if ($pending -gt 0) {
        Write-Host "[Kaan Apps] $selectedCount uygulama secildi ($liveBoxes kutu hazir, $pending tanesi kategorisi cizilince isaretlenecek)." -ForegroundColor Green
    } else {
        Write-Host "[Kaan Apps] $selectedCount uygulama secildi." -ForegroundColor Green
    }

    if (Get-Command -Name Write-KaanUiLog -ErrorAction SilentlyContinue) {
        Write-KaanUiLog -Level "SUCCESS" -Component "KaanApps" -Message "Oto secim: $selectedCount uygulama (katalog bayragi kaanSelect)."
    }

    return $true
}
