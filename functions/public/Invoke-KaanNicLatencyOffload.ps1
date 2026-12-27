function Invoke-KaanNicLatencyOffload {
    <#
    .SYNOPSIS
        Fiziksel ağ kartı için düşük gecikmeli offload ve donanımsal kesme parametrelerini optimize eder.
    .DESCRIPTION
        AtlasOS ve Sophia-Script esinlenmesiyle fiziksel ağ kartlarını tespit eder:
          *InterruptModeration    = '0' (Kesme moderasyonu kapalı - anlık paket iletimi)
          *RSS                    = '1' (Receive Side Scaling açık - çok çekirdekli DPC dağıtımı)
          *UDPChecksumOffloadIPv4 = '3' (UDP Checksum Offload donanım hesaplama Rx & Tx açık)
          *FlowControl            = '0' (Akış denetimi kapalı - pause frame kaynaklı mikro gecikmeleri önler)

        Desteklenmeyen anahtarlar sessizce atlanmaz; SKIP olarak günlüğe yazılır.
        Tüm önceki donanım değerleri atomik olarak $StatePath durum dosyasına kaydedilir.
        -Undo veya Restore-KaanNicLatencyOffload ile orijinal donanım ayarlarına dönülür.
    .PARAMETER Undo
        Kaydedilen önceki donanım değerlerini geri yükler.
    .PARAMETER DryRun
        Sistem durumunu değiştirmeden simülasyon yapar.
    .PARAMETER StatePath
        Geri alma durum dosyasının yolu.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = (Join-Path "$env:ProgramData\KaanToolbox\state" "nic-offload.json")
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if (-not (Get-Command Get-NetAdapterAdvancedProperty -ErrorAction SilentlyContinue)) {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Get-NetAdapterAdvancedProperty bulunamadı; NIC offload optimizasyonu atlandı."
        return $false
    }

    $keywords = @(
        [pscustomobject]@{ Keyword = '*InterruptModeration';    Target = '0'; Label = 'Kesme moderasyonu (Off - Düşük Gecikme)' },
        [pscustomobject]@{ Keyword = '*RSS';                    Target = '1'; Label = 'Receive Side Scaling (Etkin)' },
        [pscustomobject]@{ Keyword = '*UDPChecksumOffloadIPv4'; Target = '3'; Label = 'UDP Checksum Donanım Sağlama (Rx & Tx)' },
        [pscustomobject]@{ Keyword = '*FlowControl';            Target = '0'; Label = 'Akış Denetimi (Kapalı - No Pause Frames)' }
    )

    # ---------------- Geri alma ----------------
    if ($Undo) {
        if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "NIC offload geri alma kaydı yok; değişiklik yapılmadı."
            return $false
        }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { return $false }
        try {
            $saved = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC offload geri alma kaydı okunamadı: $($_.Exception.Message)"
            return $false
        }

        $records = @($saved.Records)
        if ($records.Count -eq 0) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "NIC offload geri alma kaydı boş."
            return $false
        }

        $remaining = New-Object Collections.Generic.List[object]
        $restored = 0
        foreach ($rec in $records) {
            $adapterName = [string]$rec.Adapter
            $keyword = [string]$rec.Keyword
            $previous = [string]$rec.Previous
            if ([string]::IsNullOrWhiteSpace($adapterName) -or [string]::IsNullOrWhiteSpace($keyword)) {
                Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC offload kaydında eksik alan; kayıt korundu."
                $remaining.Add($rec)
                continue
            }

            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $adapterName / $keyword -> $previous geri yüklenecek."
                continue
            }

            try {
                Set-NetAdapterAdvancedProperty -Name $adapterName -RegistryKeyword $keyword `
                                               -RegistryValue $previous -NoRestart -ErrorAction Stop
                $restored++
                Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "$adapterName / $keyword önceki değerine döndürüldü ($previous)."
            } catch {
                $remaining.Add($rec)
                Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "$adapterName / $keyword geri alınamadı: $($_.Exception.Message)"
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
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC offload geri alma kaydı güncellenemedi: $($_.Exception.Message)"
            return $false
        }

        return ($remaining.Count -eq 0)
    }

    # ---------------- Uygulama ----------------
    try {
        $adapters = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object { $_.Status -eq 'Up' })
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Ağ bağdaştırıcıları listelenemedi: $($_.Exception.Message)"
        return $false
    }

    $adapters = @($adapters | Where-Object {
        -not [regex]::IsMatch("$($_.Name) $($_.InterfaceDescription)", '(npcap|loopback|hyper-v|vethernet|virtual|virtualbox|vmware|tap(?:-|_|\s)?windows|wireguard|wintun|vpn|container|wsl)', 'IgnoreCase, CultureInvariant')
    })

    if ($adapters.Count -eq 0) {
        Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Uygun fiziksel bağdaştırıcı bulunamadı; NIC offload optimizasyonu atlandı."
        return $true
    }

    $pending = New-Object Collections.Generic.List[object]
    foreach ($adapter in $adapters) {
        foreach ($kw in $keywords) {
            $prop = $null
            try {
                $prop = Get-NetAdapterAdvancedProperty -Name $adapter.Name -RegistryKeyword $kw.Keyword -ErrorAction Stop
            } catch {
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message "SKIP $($adapter.Name): $($kw.Label) ($($kw.Keyword)) sürücü tarafından desteklenmiyor."
                continue
            }
            if ($null -eq $prop) { continue }

            $currentValue = [string](@($prop.RegistryValue) | Select-Object -First 1)
            if ($currentValue -eq $kw.Target) {
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message "$($adapter.Name): $($kw.Label) zaten $($kw.Target); değiştirilmedi."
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
        Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "NIC offload parametreleri zaten hedef değerlerde veya desteklenmiyor; değişiklik gerekmedi."
        return $true
    }

    if ($isDryRun) {
        foreach ($p in $pending) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $($p.Adapter): $($p.Label) $($p.Previous) -> $($p.Target)"
        }
        return $true
    }

    # Geri alma kaydı önceden yazılır
    try {
        if (-not (Initialize-KaanStateDirectory -Path $StatePath -Component "Network")) { throw "Geri alma klasörü güvenli şekilde hazırlanamadı." }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { throw "Mevcut geri alma kaydının sahibi güvenilir değil." }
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
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC offload geri alma kaydı yazılamadı; hiçbir bağdaştırıcı değiştirilmedi: $($_.Exception.Message)"
        return $false
    }

    $applied = 0
    $failed = 0
    foreach ($p in $pending) {
        try {
            Set-NetAdapterAdvancedProperty -Name $p.Adapter -RegistryKeyword $p.Keyword `
                                           -RegistryValue $p.Target -NoRestart -ErrorAction Stop

            $verify = Get-NetAdapterAdvancedProperty -Name $p.Adapter -RegistryKeyword $p.Keyword -ErrorAction Stop
            $verifyValue = [string](@($verify.RegistryValue) | Select-Object -First 1)
            if ($verifyValue -ne $p.Target) {
                throw "Değer doğrulanamadı (hala '$verifyValue')."
            }

            $applied++
            Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "$($p.Adapter): $($p.Label) $($p.Previous) -> $($p.Target)"
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "$($p.Adapter): $($p.Label) uygulanamadı: $($_.Exception.Message)"
        }
    }

    Write-KaanUiLog -Level "INFO" -Component "Network" -Message "NIC offload optimizasyonu tamamlandı: $applied uygulandı, $failed başarısız."
    return ($failed -eq 0)
}
