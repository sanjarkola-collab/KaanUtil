function Invoke-KaanLolbasShield {
    <#
    .SYNOPSIS
        LOLBAS (Living Off The Land) ikililerinin ve Windows Script Host (WSH) dosyalarinin zararlilarca somurulmesini engeller.
    .DESCRIPTION
        UYGULANAN TEK SEY: Windows Script Host (.vbs / .js) calistirmasi HKLM ve
        HKCU kovanlarinda kapatilir (phishing eklerindeki VBScript/JScript
        dropper'larina karsi).

        UYGULANMAYAN - ACIKCA BELIRTILIR (docs/PLACEBO.md "sifir plasebo" kurali):
        Bu fonksiyonun eski .DESCRIPTION'i ayrica "MSHTA ve uzaktan HTA
        calistirma izinlerini kisitlar" ve "Certutil uzaktan dosya indirme
        kancalarini denetler" diyordu. KOD BUNLARIN HICBIRINI YAPMIYOR; yalnizca
        asagidaki iki WSH degerini yaziyor. Bir guvenlik fonksiyonunun vermedigi
        korumayi bildirmesi, korumasiz kullaniciyi korundugunu sanmaya iter -
        bu yuzden vaat kaldirildi, uydurma bir uygulama EKLENMEDI.

        MSHTA/certutil kisitlamasi gercekten isteniyorsa dogru yer ASR
        kurallaridir (Invoke-KaanEndpointHardening); burada yarim bir kayit
        defteri numarasi eklemek plasebo olurdu.

        ETKI UYARISI: WSH sistem genelinde kapatilir. Bazi mesru kurulum
        paketleri, MSI ozel eylemleri ve kurumsal oturum acma betikleri .vbs/.js
        kullanir ve bunlar CALISMAZ hale gelir. Geri alma: Undo-KaanLolbasShield
        (yazilan iki degeri de kaldirir - simetrik).
    .PARAMETER Undo
        LOLBAS ve Windows Script Host ayarlarini varsayilana dondurur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        return (Undo-KaanLolbasShield -DryRun:$isDryRun)
    }

    Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "LOLBAS ve Script Exploit Kalkani uygulaniyor (DryRun=$isDryRun)..."

    $tweaks = @(
        @{
            Path  = "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings"
            Name  = "Enabled"
            Type  = "DWord"
            Value = 0
        },
        @{
            Path  = "HKCU:\Software\Microsoft\Windows Script Host\Settings"
            Name  = "Enabled"
            Type  = "DWord"
            Value = 0
        }
    )

    # Bir GUVENLIK kalkaninin sessizce yarim uygulanmasi, hic uygulanmamasindan
    # daha tehlikelidir: kullanici korundugunu sanir. Bu yuzden yazma hatalari
    # sayilir ve fonksiyon kosulsuz $true DONMEZ.
    $failed = 0
    $applied = 0

    foreach ($t in $tweaks) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "[DryRun] $($t.Path) -> $($t.Name) = $($t.Value)"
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
            Write-KaanUiLog -Level "WARN" -Component "LolbasShield" -Message "Ayar yazilamadi ($($t.Name)): $($_.Exception.Message)"
        }
    }

    if ($isDryRun) { return $true }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "LolbasShield" -Message "LOLBAS kalkani EKSIK uygulandi: $failed ayar yazilamadi, $applied ayar uygulandi. Koruma tam degil."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "LolbasShield" -Message "LOLBAS ve VBS/JS Script Kalkani basariyla etkinlestirildi ($applied ayar)."
    return $true
}

function Undo-KaanLolbasShield {
    <#
    .SYNOPSIS
        LOLBAS ve Windows Script Host ayarlarini varsayilana dondurur.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "LOLBAS ayarlari varsayilana donduruluyor..."

    $targets = @(
        @{ Path = "HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings"; Name = "Enabled" },
        @{ Path = "HKCU:\Software\Microsoft\Windows Script Host\Settings"; Name = "Enabled" }
    )

    foreach ($t in $targets) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "LolbasShield" -Message "[DryRun] $($t.Path) -> $($t.Name) kaldirilacak."
            continue
        }

        if (Test-Path -LiteralPath $t.Path) {
            Remove-ItemProperty -LiteralPath $t.Path -Name $t.Name -ErrorAction SilentlyContinue
        }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "LolbasShield" -Message "LOLBAS ayarlari varsayilana donduruldu."
    return $true
}
