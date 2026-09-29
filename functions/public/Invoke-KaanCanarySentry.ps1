function Invoke-KaanCanarySentry {
    <#
    .SYNOPSIS
        InfoStealer zararlilarina karsi tuzak (decoy) dosyalari yerlestirir.
    .DESCRIPTION
        InfoStealer'lar tarayici cerezlerini, oturum jetonlarini ve kripto cuzdanlarini
        SABIT KODLU dizinlerde arar. Bu fonksiyon o yollara hafif tuzak dosyalari
        birakir; dosyalarin varligi adli analizde "buraya bakildi mi" sorusunu
        yanitlamak icin referans olusturur.

        KAPSAM SINIRI - DURUSTLUK NOTU:
        Bu modul GERCEK ZAMANLI IZLEME YAPMAZ. Kodda FileSystemWatcher,
        Register-ObjectEvent, SACL denetim kurali veya zamanlanmis gorev YOKTUR.
        Onceki aciklama "arka plan dosya sistemi olay kancalariyla erisim
        desenlerini izler" ve "aninda guvenlik olayi raporu uretir" diyordu;
        bunlarin hicbiri uygulanmamisti. Yalnizca tuzak dosyalari olusturulur ve
        kaldirilir. Bir guvenlik aracinin sahip olmadigi yetenegi bildirmesi,
        kullanicinin korundugunu sanmasina yol acar - bu yuzden aciklama gercek
        davranisla hizalandi.
    .PARAMETER DeployDecoys
        Tuzak dosyalarini olusturur.
    .PARAMETER Decommission
        Yerlestirilen tum tuzak dosyalarini guvenle kaldirir.
    .PARAMETER Status
        Yerlestirilmis tuzak dosyalarinin mevcut durumunu sorgular.
    .PARAMETER DryRun
        Simulates decoy operations without touching the filesystem.
    #>
    [CmdletBinding()]
    param(
        [switch]$DeployDecoys,
        [switch]$Decommission,
        [switch]$Status,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)

    # Invoke-KaanStealerHunter reads this manifest and reports a decoy that was deleted or
    # changed; without it that check never ran
    $vaultDir = Join-Path ([Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)) '.kaan_canary_vault'
    $manifestFile = Join-Path $vaultDir 'canary_manifest.json'

    $decoyPaths = @(
        "$appData\KaanDecoy\Electrum\wallets\default_wallet",
        "$appData\KaanDecoy\Exodus\exodus.wallet\seed.seco",
        "$localAppData\KaanDecoy\Google\Chrome\User Data\Default\Network\Cookies",
        "$appData\KaanDecoy\discord\Local Storage\leveldb\000001.log"
    )

    if ($Decommission) {
        Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "Canary tuzak bait dosyalari temizleniyor (DryRun=$isDryRun)..."
        if (-not $isDryRun) {
            foreach ($dp in $decoyPaths) {
                $dir = Split-Path -Parent $dp
                if (Test-Path -LiteralPath $dir) {
                    try { Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue } catch { Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Canary tuzak dizini kaldirilamadi ($dir): $($_.Exception.Message)" }
                }
            }
            # Otherwise the next stealer scan would report every removed decoy as tampered
            if (Test-Path -LiteralPath $vaultDir) {
                try { Remove-Item -LiteralPath $vaultDir -Recurse -Force -ErrorAction Stop } catch { Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Canary manifesti kaldirilamadi ($vaultDir): $($_.Exception.Message)" }
            }
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "CanarySentry" -Message "Canary tuzaklari basariyla kaldirildi."
        return $true
    }

    if ($DeployDecoys -or -not $Status) {
        Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "Canary tuzak dosyalari yerlestiriliyor (DryRun=$isDryRun)..."

        $deployedCount = 0
        foreach ($dp in $decoyPaths) {
            $dir = Split-Path -Parent $dp
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Tuzak olusturulacak: $dp"
                $deployedCount++
                continue
            }

            try {
                if (-not (Test-Path -LiteralPath $dir)) {
                    New-Item -Path $dir -ItemType Directory -Force | Out-Null
                }
                if (-not (Test-Path -LiteralPath $dp)) {
                    $baitContent = "[KAANUTIL_CANARY_SENTINEL_TRIPWIRE_ID_0x7F_$([Guid]::NewGuid().ToString('N'))]"
                    [IO.File]::WriteAllText($dp, $baitContent, [System.Text.Encoding]::UTF8)
                }
                $deployedCount++
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Tuzak olusturulamadi ($dp): $($_.Exception.Message)"
            }
        }

        if (-not $isDryRun) {
            $manifest = @(foreach ($dp in $decoyPaths) {
                    if (Test-Path -LiteralPath $dp -PathType Leaf) {
                        [pscustomobject]@{ Name = (Split-Path -Leaf $dp); Path = $dp; Hash = (Get-FileHash -LiteralPath $dp -Algorithm SHA256).Hash }
                    }
                })
            try {
                $null = New-Item -ItemType Directory -Path $vaultDir -Force
                # -InputObject keeps a one-item list a JSON array on Windows PowerShell 5.1
                [IO.File]::WriteAllText($manifestFile, (ConvertTo-Json -InputObject $manifest -Depth 3), (New-Object System.Text.UTF8Encoding($false)))
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Canary manifesti yazilamadi; tuzak degisiklik denetimi calismaz: $($_.Exception.Message)"
            }
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "CanarySentry" -Message "$deployedCount adet tuzak dosyasi yerlestirildi. Silinir veya degistirilirse 'InfoStealer Taramasi' bildirir; okunmalari izlenmez."
        return $true
    }

    # Status Query
    $activeDecoys = 0
    foreach ($dp in $decoyPaths) {
        if (Test-Path -LiteralPath $dp) { $activeDecoys++ }
    }

    $report = [pscustomobject]@{
        # "Aktif ve Koruyor" yaniltiyordu: tuzaklar PASIF, izleme yok.
        Status          = if ($activeDecoys -gt 0) { "Tuzaklar yerlestirilmis (pasif - izleme yok)" } else { "Tuzak yok" }
        TotalDecoys     = $decoyPaths.Count
        ActiveDecoys    = $activeDecoys
        DecoyLocations  = $decoyPaths
    }

    Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message ("Canary Durumu: {0} ({1}/{2} aktif tuzak)" -f $report.Status, $activeDecoys, $decoyPaths.Count)
    return $report
}