function Set-KaanTcpGlobalTuning {
    <#
    .SYNOPSIS
        Kuresel TCP ayarlarini (RSS, otomatik ayarlama, Fast Open) geri alinabilir sekilde uygular.
    .DESCRIPTION
        Zero-Ping matrisi, madde 7:
            netsh int tcp set global rss=enabled fastopen=enabled autotuninglevel=normal

        Bu ayarlar registry'de degil TCP yigininin kendi durumunda tutulur, bu yuzden
        Set-KaanRegistry'nin otomatik yedegi onlari KAPSAMAZ. Onceki degerler bu
        fonksiyon tarafindan bir durum dosyasina yazilir ve -Undo ile geri yuklenir.

        Okuma 'netsh int tcp show global' ciktisindan yapilir. Bir ayarin mevcut
        degeri OKUNAMAZSA o ayar DEGISTIRILMEZ: geri alinamayacak bir degisiklik
        yapmamak, ayari uygulamaktan onceliklidir.
    .PARAMETER Undo
        Kayitli onceki degerleri geri yukler.
    .OUTPUTS
        [bool] Tum adimlar basariliysa $true.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\tcp-global.json"
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $netsh = Join-Path $env:SystemRoot "System32\netsh.exe"
    if (-not (Test-Path -LiteralPath $netsh -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "netsh.exe bulunamadi: $netsh"
        return $false
    }

    # netsh anahtari -> @(gosterilen etiket regexi, hedef deger)
    # Etiketler netsh TCP ciktisinda yerellestirilmez; yine de eslesme basarisiz
    # olursa ilgili ayar sessizce ATLANIR (asagiya bakin).
    $settings = @(
        [pscustomobject]@{ Key = 'rss';              Label = 'Receive-Side Scaling State';     Target = 'enabled' },
        [pscustomobject]@{ Key = 'autotuninglevel';  Label = 'Receive Window Auto-Tuning Level'; Target = 'normal' },
        [pscustomobject]@{ Key = 'fastopen';         Label = 'Fast Open';                      Target = 'enabled' },
        # RSC (Receive Segment Coalescing) gelen paketleri cekirdekte BIRLESTIRIR.
        # Toplu is verimini artirir ama paketleri tamponladigi icin oyun trafiginde
        # mikro takilma ve degisken gecikme uretir. Windows 11'de VARSAYILAN OLARAK
        # ACIK gelir; dusuk gecikme icin kapatilir.
        [pscustomobject]@{ Key = 'rsc';              Label = 'Receive Segment Coalescing State'; Target = 'disabled' },
        # ECN, Turk ISS fiber modem ve GPON aglarinda (Superonline Huawei / TTNet ZTE)
        # paket dusurme ve baglanti kopmasi yaratmamasi icin varsayilan olarak 'disabled' tutulur.
        [pscustomobject]@{ Key = 'ecncapability';    Label = 'ECN Capability';                 Target = 'disabled' }
    )


    # ---------------- Geri alma ----------------
    if ($Undo) {
        if (-not (Test-Path -LiteralPath $StatePath -PathType Leaf)) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "TCP kuresel ayar geri alma kaydi yok; degisiklik yapilmadi."
            return $false
        }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { return $false }
        try {
            $saved = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "TCP geri alma kaydi okunamadi: $($_.Exception.Message)"
            return $false
        }

        $ok = $true
        foreach ($s in $settings) {
            $prop = $saved.PSObject.Properties[$s.Key]
            if ($null -eq $prop -or [string]::IsNullOrWhiteSpace([string]$prop.Value)) { continue }
            $previous = [string]$prop.Value
            $res = Invoke-KaanNativeTool -FilePath $netsh `
                                         -Arguments @('int', 'tcp', 'set', 'global', ("{0}={1}" -f $s.Key, $previous)) `
                                         -Component "Network" -What ("netsh int tcp set global {0}={1} (geri alma)" -f $s.Key, $previous) `
                                         -DryRun:$isDryRun
            if (-not $res.Success) { $ok = $false }
        }

        if ($ok -and -not $isDryRun) {
            Remove-Item -LiteralPath $StatePath -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Kuresel TCP ayarlari geri yuklendi."
        }
        return $ok
    }

    # ---------------- Uygulama ----------------
    $current = Get-KaanTcpGlobalState -Settings $settings
    if ($null -eq $current) { return $false }

    $toApply = @()
    foreach ($s in $settings) {
        if (-not $current.ContainsKey($s.Key)) {
            # Deger okunamadi: geri alinamayacagi icin DOKUNULMAZ.
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "'$($s.Key)' mevcut degeri okunamadi (etiket: $($s.Label)); geri alinamayacagi icin ATLANDI."
            continue
        }
        if ($current[$s.Key] -eq $s.Target) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "'$($s.Key)' zaten '$($s.Target)'; degistirilmedi."
            continue
        }
        $toApply += $s
    }

    if ($toApply.Count -eq 0) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Kuresel TCP ayarlari zaten hedef degerlerde; degisiklik gerekmedi."
        return $true
    }

    if ($isDryRun) {
        foreach ($s in $toApply) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message ("[DryRun] netsh int tcp set global {0}={1} (mevcut: {2})" -f $s.Key, $s.Target, $current[$s.Key])
        }
        return $true
    }

    # Degisiklikten ONCE geri alma kaydi yazilir; yazilamazsa hicbir sey uygulanmaz. A setting
    # recorded by an earlier run keeps its first value: this run lists only what still differs, and
    # overwriting the file lost the original of a setting the earlier run had already changed.
    $snapshot = [ordered]@{}
    try {
        # The record is replayed with admin rights: its folder is hardened and an existing record
        # whose owner is not trusted is neither merged nor overwritten
        if (-not (Initialize-KaanStateDirectory -Path $StatePath -Component "Network")) { throw "Geri alma klasoru guvenli sekilde hazirlanamadi." }
        if (-not (Test-KaanStateFileUsable -Path $StatePath -Component "Network")) { throw "Mevcut geri alma kaydinin sahibi guvenilir degil." }
        if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
            $existing = Get-Content -LiteralPath $StatePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            foreach ($property in $existing.PSObject.Properties) { $snapshot[$property.Name] = $property.Value }
        }
        foreach ($s in $toApply) {
            if (-not $snapshot.Contains($s.Key)) { $snapshot[$s.Key] = $current[$s.Key] }
        }
        ([pscustomobject]$snapshot | ConvertTo-Json -Depth 5) |
            Set-Content -LiteralPath $StatePath -Encoding UTF8 -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "TCP geri alma kaydi yazilamadi; hicbir ayar degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    $ok = $true
    foreach ($s in $toApply) {
        $res = Invoke-KaanNativeTool -FilePath $netsh `
                                     -Arguments @('int', 'tcp', 'set', 'global', ("{0}={1}" -f $s.Key, $s.Target)) `
                                     -Component "Network" -What ("netsh int tcp set global {0}={1}" -f $s.Key, $s.Target)
        if (-not $res.Success) { $ok = $false }
    }

    # Uygulama sonrasi DOGRULAMA: netsh cikis kodu 0 dondurse de degeri kabul
    # etmemis olabilir (or. surucu desteklemiyorsa).
    $after = Get-KaanTcpGlobalState -Settings $settings
    if ($null -ne $after) {
        foreach ($s in $toApply) {
            if ($after.ContainsKey($s.Key) -and $after[$s.Key] -ne $s.Target) {
                Write-KaanUiLog -Level "WARN" -Component "Network" -Message "'$($s.Key)' istenen degere gecmedi (hala '$($after[$s.Key])'); surucu desteklemiyor olabilir."
                $ok = $false
            }
        }
    }

    if ($ok) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message ("Kuresel TCP ayarlari uygulandi: {0}" -f (($toApply | ForEach-Object { "$($_.Key)=$($_.Target)" }) -join ', '))
    }
    return $ok
}
