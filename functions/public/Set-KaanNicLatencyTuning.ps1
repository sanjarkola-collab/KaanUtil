function Set-KaanNicLatencyTuning {
    <#
    .SYNOPSIS
        NIC kesme moderasyonunu ACIK tutar ve oncelik/VLAN etiketini acar (geri alinabilir).
    .DESCRIPTION
        Zero-Ping matrisi, madde 8:
            *InterruptModeration = 1   (kesme moderasyonu ACIK - docs/PLACEBO.md kurali)
                Moderasyonu KAPATMAK yaygin bir "sifir ping" tavsiyesidir ama
                olculmus sekilde zararlidir: Off modunda 30 saniyede 2,65 milyon
                kesme uretilir; Medium'da DPC'lerin %90'i <=1 us ve kullanici
                deneyiminde fark yoktur. Kural 1 (plasebo yasak) geregi
                olculmemis "gecikme kazanci" icin CPU kesme yuku artirilmaz.
            *PriorityVLANTag     = 1   (yalnizca 802.1p oncelik acik)
                Anahtarin degerleri: 0=kapali, 1=Oncelik, 2=VLAN, 3=Oncelik+VLAN.
                Bu basik ONCEDEN 3 diyordu ama kod (asagidaki $keywords tablosu)
                1 yaziyor: VLAN etiketleme etiketsiz aglarda baglantiyi kesebilir,
                bu yuzden yalnizca oncelik acilir. Kural 1 geregi baslik kodun
                YAPTIGINI soyler.

        Bu degerler surucuye ozgu "gelismis ozellik"lerdir; HER kart desteklemez.
        Desteklemeyen kart SESSIZCE ATLANMAZ, gunluge SKIP olarak yazilir.

        Mevcut degerler degisiklikten ONCE durum dosyasina yazilir; yazilamazsa
        hicbir kart degistirilmez. Boylece -Undo her zaman calisabilir.

        NOT: Set-KaanNetworkAdapterPolicy'den AYRI tutuldu; o fonksiyonun durum
        semasi (PowerSaving / LowLatencyRss) ve sozlesme testi mevcut, genisletmek
        onu kirma riski tasiyordu.
    .PARAMETER Undo
        Kayitli onceki degerleri geri yukler.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\nic-latency.json"
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if (-not (Get-Command Get-NetAdapterAdvancedProperty -ErrorAction SilentlyContinue)) {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Get-NetAdapterAdvancedProperty bulunamadi; NIC gecikme ayari atlandi."
        return $false
    }

    $keywords = @(
        [pscustomobject]@{ Keyword = '*InterruptModeration'; Target = '1'; Label = 'Kesme moderasyonu' },
        # "Medium" bir ORAN degeridir ve NDIS standardinda YOKTUR; standart
        # *InterruptModeration yalnizca 0/1'dir (kapali/acik). Oran anahtari
        # uretici-ozeldir. Intel suruculeri belgelenmis 'ITR' anahtarini sunar:
        #   0=Off, 200=Minimal, 400=Low, 950=Medium, 2000=High, 65535=Adaptive
        # Yalnizca ITR'yi SUNAN kartlara yazilir; sunmayan kart SKIP olarak
        # gunluge dusar. Kural 1 geregi diger ureticiler icin deger UYDURULMAZ.
        [pscustomobject]@{ Keyword = 'ITR'; Target = '950'; Label = 'Kesme moderasyon orani (Intel Medium)' },
        [pscustomobject]@{ Keyword = '*PriorityVLANTag';     Target = '1'; Label = 'Paket onceliklendirme (Priority Enabled)' }
    )

    # ---------------- Geri alma ----------------
    if ($Undo) {
        if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "NIC gecikme ayari geri alma kaydi yok; degisiklik yapilmadi."
            return $false
        }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { return $false }
        try {
            $saved = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC geri alma kaydi okunamadi; degisiklik yapilmadi: $($_.Exception.Message)"
            return $false
        }

        $records = @($saved.Records)
        if ($records.Count -eq 0) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "NIC geri alma kaydi bos."
            return $false
        }

        $remaining = New-Object Collections.Generic.List[object]
        $restored = 0
        foreach ($rec in $records) {
            $adapterName = [string]$rec.Adapter
            $keyword = [string]$rec.Keyword
            $previous = [string]$rec.Previous
            if ([string]::IsNullOrWhiteSpace($adapterName) -or [string]::IsNullOrWhiteSpace($keyword)) {
                Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC geri alma kaydinda eksik alan; kayit korundu."
                $remaining.Add($rec)
                continue
            }

            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $adapterName / $keyword -> $previous geri yuklenecek."
                continue
            }

            try {
                Set-NetAdapterAdvancedProperty -Name $adapterName -RegistryKeyword $keyword `
                                               -RegistryValue $previous -NoRestart -ErrorAction Stop
                $restored++
                Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "$adapterName / $keyword onceki degerine donduruldu ($previous)."
            } catch {
                # Basarisiz kayit KORUNUR; aksi halde geri alinamaz hale gelir.
                $remaining.Add($rec)
                Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "$adapterName / $keyword geri alinamadi: $($_.Exception.Message)"
            }
        }

        if ($isDryRun) { return $true }

        try {
            if ($remaining.Count -eq 0) {
                Remove-Item -LiteralPath $StatePath -Force -ErrorAction Stop
            } else {
                ([pscustomobject]@{ Version = 1; Records = $remaining.ToArray() } | ConvertTo-Json -Depth 6) |
                    Set-Content -LiteralPath $StatePath -Encoding UTF8 -ErrorAction Stop
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC geri alma kaydi guncellenemedi: $($_.Exception.Message)"
            return $false
        }

        return ($remaining.Count -eq 0)
    }

    # ---------------- Uygulama ----------------
    try {
        $adapters = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' })
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Ag adaptorleri listelenemedi: $($_.Exception.Message)"
        return $false
    }

    # Sanal / VPN / capture adaptorlerini disla. CultureInvariant: tr-TR'de -match
    # 'WIREGUARD', 'TAP-WINDOWS6', 'WINTUN' gibi buyuk harfli adlari dislayamiyordu.
    $adapters = @($adapters | Where-Object {
        -not [regex]::IsMatch("$($_.Name) $($_.InterfaceDescription)", '(npcap|loopback|hyper-v|vethernet|\bvirtual\b|virtualbox|vmware|tap(?:-|_|\s)?windows|wireguard|wintun|\bvpn\b|container|\bwsl\b)', 'IgnoreCase, CultureInvariant')
    })

    if ($adapters.Count -eq 0) {
        Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Uygun fiziksel adaptor bulunamadi; NIC gecikme ayari degisiklik yapmadan atlandi."
        return $true
    }

    $pending = New-Object Collections.Generic.List[object]
    foreach ($adapter in $adapters) {
        foreach ($kw in $keywords) {
            $prop = $null
            try {
                $prop = Get-NetAdapterAdvancedProperty -Name $adapter.Name -RegistryKeyword $kw.Keyword -ErrorAction Stop
            } catch {
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message "SKIP $($adapter.Name): $($kw.Label) ($($kw.Keyword)) surucu tarafindan desteklenmiyor."
                continue
            }
            if ($null -eq $prop) { continue }

            # RegistryValue bir dizi (String[]) doner; bu anahtarlar tek degerlidir
            # ama cok elemanli gelirse [string] kesintisiz birlestirir ve
            # karsilastirma sessizce yanlis sonuc verirdi.
            $currentValue = [string](@($prop.RegistryValue) | Select-Object -First 1)
            if ($currentValue -eq $kw.Target) {
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message "$($adapter.Name): $($kw.Label) zaten $($kw.Target); degistirilmedi."
                continue
            }

            $pending.Add([pscustomobject]@{
                Adapter  = [string]$adapter.Name
                Keyword  = [string]$kw.Keyword
                Previous = $currentValue
                Target   = [string]$kw.Target
                Label    = [string]$kw.Label
            })
        }
    }

    if ($pending.Count -eq 0) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "NIC gecikme ayarlari zaten hedef degerlerde veya desteklenmiyor; degisiklik gerekmedi."
        return $true
    }

    if ($isDryRun) {
        foreach ($p in $pending) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $($p.Adapter): $($p.Label) $($p.Previous) -> $($p.Target)"
        }
        return $true
    }

    # Geri alma kaydi ONCE yazilir. The first record of an adapter's keyword wins: a later run lists
    # only what still differs from the target, so overwriting the file dropped the originals of what
    # an earlier run changed (one setting applied and another failed, or a second adapter came up).
    try {
        # The record is replayed with admin rights: its folder is hardened and an existing record
        # whose owner is not trusted is neither merged nor overwritten
        if (-not (Initialize-KaanStateDirectory -Path $StatePath -Component "Network")) { throw "Geri alma klasoru guvenli sekilde hazirlanamadi." }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { throw "Mevcut geri alma kaydinin sahibi guvenilir degil." }
        $records = [System.Collections.Generic.List[object]]::new()
        $recorded = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
            $existing = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            foreach ($record in @($existing.Records)) {
                if ($null -eq $record) { continue }
                $records.Add($record)
                [void]$recorded.Add(("{0}|{1}" -f $record.Adapter, $record.Keyword))
            }
        }
        foreach ($p in $pending) {
            if ($recorded.Add(("{0}|{1}" -f $p.Adapter, $p.Keyword))) {
                $records.Add([pscustomobject]@{ Adapter = $p.Adapter; Keyword = $p.Keyword; Previous = $p.Previous })
            }
        }
        $payload = [pscustomobject]@{
            Version   = 1
            UpdatedAt = (Get-Date).ToString('o')
            Records   = $records.ToArray()
        }
        ($payload | ConvertTo-Json -Depth 6) | Set-Content -LiteralPath $StatePath -Encoding UTF8 -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC geri alma kaydi yazilamadi; hicbir adaptor degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    $applied = 0
    $failed = 0
    foreach ($p in $pending) {
        try {
            Set-NetAdapterAdvancedProperty -Name $p.Adapter -RegistryKeyword $p.Keyword `
                                           -RegistryValue $p.Target -NoRestart -ErrorAction Stop

            # Surucu degeri sessizce reddetmis olabilir; dogrula.
            $verify = Get-NetAdapterAdvancedProperty -Name $p.Adapter -RegistryKeyword $p.Keyword -ErrorAction Stop
            $verifyValue = [string](@($verify.RegistryValue) | Select-Object -First 1)
            if ($verifyValue -ne $p.Target) {
                throw "Deger dogrulanamadi (hala '$verifyValue')."
            }

            $applied++
            Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "$($p.Adapter): $($p.Label) $($p.Previous) -> $($p.Target)"
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "$($p.Adapter): $($p.Label) uygulanamadi: $($_.Exception.Message)"
        }
    }

    Write-KaanUiLog -Level "INFO" -Component "Network" -Message "NIC gecikme ayari tamamlandi: $applied uygulandi, $failed basarisiz. Degisiklikler icin adaptor yeniden baslatilmali olabilir."
    return ($failed -eq 0)
}
