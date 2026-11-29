function Get-KaanOriginalBackupFile {
    <#
    .SYNOPSIS
        Bir yedek dizinindeki GERCEK ORIJINAL yedek dosyasini dondurur (en ESKI).
    .DESCRIPTION
        "ILK YEDEK KAZANIR" sozlesmesinin dosya tabanli yedekler icin ortak
        uygulamasi. Set-KaanPolicyBundle bu kurali kayit defteri demetleri icin
        zaten uyguluyordu; dosya yedegi alan fonksiyonlar (MSI mode JSON/REG,
        guc plani .pow) uygulamiyordu ve sonucu OLCULDU:

          Enable-KaanMsiMode   -> her kosuda MsiState_<zaman>.json yazar
          Restore-KaanMsiMode  -> Sort-Object LastWriteTime -Descending |
                                  Select-Object -First 1  (= EN YENI)

          Disable-KaanCpuParking -> her kosuda PowerScheme_<zaman>.pow yazar
          Restore-KaanCpuParking -> yine EN YENI'yi secer

        Ikinci uygulamada "onceki durum" diye kaydedilen sey ARTIK BIZIM
        YAZDIGIMIZ durumdur. Restore en yeniyi sectigi icin DEGISTIRILMIS
        durumu geri yukler ve geri alma SESSIZCE NO-OP olur - kullanici
        sisteminin eski haline dondugunu sanir.

        Bu yuzden:
          - UYGULAMA tarafi: yedek ZATEN VARSA yenisini YAZMAZ (ilk yedek kazanir)
          - GERI ALMA tarafi: EN ESKI yedegi secer (= gercek Windows orijinali)
          - Basarili geri yuklemeden sonra dosya '.restored' olarak emekliye
            ayrilir ki bir sonraki uygulama taze bir orijinal yakalayabilsin.
    .PARAMETER BackupDirectory
        Yedeklerin bulundugu dizin.
    .PARAMETER Filter
        Dosya filtresi (orn. 'MsiState_*.json', 'PowerScheme_*.pow').
    .OUTPUTS
        [System.IO.FileInfo] veya $null
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$BackupDirectory,

        [Parameter(Mandatory = $true)]
        [string]$Filter
    )

    if ([string]::IsNullOrWhiteSpace($BackupDirectory)) { return $null }
    if (-not (Test-Path -LiteralPath $BackupDirectory -PathType Container)) { return $null }

    # EN ESKI = gercek orijinal. Ters siralama ('-Descending') KULLANILMAZ.
    return @(Get-ChildItem -LiteralPath $BackupDirectory -Filter $Filter -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime) | Select-Object -First 1
}

function Set-KaanBackupFileRestored {
    <#
    .SYNOPSIS
        Basariyla geri yuklenen bir yedegi '.restored' uzantisiyla emekliye ayirir.
    .DESCRIPTION
        Geri yukleme yapildiktan sonra sistem ARTIK orijinal durumdadir. Yedek
        dosyasi oldugu gibi birakilirsa bir sonraki uygulama "zaten yedek var"
        diyip taze orijinali kacirir ve o noktadan sonraki geri almalar bayat
        veriye dayanir. Emekliye ayirma bu dongusu kirar.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [string]$Component = "Backup"
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $true }

    try {
        $retiredPath = "$Path.restored"
        # Ayni ad zaten varsa uzerine yazilir: en son geri yukleme gecerlidir.
        if (Test-Path -LiteralPath $retiredPath) { Remove-Item -LiteralPath $retiredPath -Force -ErrorAction Stop }
        Move-Item -LiteralPath $Path -Destination $retiredPath -Force -ErrorAction Stop
        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component $Component -Message "Yedek emekliye ayrilamadi ($Path): $($_.Exception.Message)"
        return $false
    }
}

function Get-KaanLegacyBackupRoot {
    <#
    .SYNOPSIS
        Eski surumlerin yedek dizini (%LocalAppData%\winutil\backups); yalniz okunur.
    .DESCRIPTION
        Get-KaanBackupRoot eskiden $sync.winutildir\backups dondururdu. Orada kalan yedekler
        Get-KaanTrustedBackupFile uzerinden hala bulunur ki mevcut kurulumlar geri alinabilsin;
        yeni yedek buraya yazilmaz.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if ($null -ne $sync -and $sync.winutildir) { return (Join-Path $sync.winutildir "backups") }
    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { return (Join-Path $env:LOCALAPPDATA "winutil\backups") }
    return $null
}

function Get-KaanTrustedBackupFile {
    <#
    .SYNOPSIS
        Yonetici haklariyla geri yuklenebilecek gercek orijinal yedegi (en eski) dondurur.
    .DESCRIPTION
        Once sertlestirilmis kok (Get-KaanBackupRoot), orada yoksa eski %LocalAppData% koku
        (Get-KaanLegacyBackupRoot) aranir. Sahibi Test-KaanTrustedStateFile'dan gecmeyen dosya
        yok sayilir: standart kullanicinin biraktigi geriye tarihlenmis bir dosya "en eski" diye
        secilemez. Baglanti noktasi olan bir kok hic okunmaz.

        Eski koktaki dosyanin sahibi Administrators olsa bile miras ACL kullaniciya tam yetki verir
        (olculdu: (I)(F)); icerigi degistirilebilir. Bu yuzden onu geri yukleyen cagiran icerigi
        kendi tanimiyla sinirlar (Restore-KaanPolicyBundle -Values, Undo-KaanDiscordTokenProtector).
    .PARAMETER Filter
        Dosya filtresi (orn. 'Policy_<Ad>_*.json').
    .OUTPUTS
        [System.IO.FileInfo] veya $null
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Filter,

        [string]$Component = "Backup"
    )

    $roots = [System.Collections.Generic.List[string]]::new()
    $hardenedRoot = if (Get-Command -Name 'Get-KaanBackupRoot' -ErrorAction SilentlyContinue) { Get-KaanBackupRoot } else { $null }
    foreach ($root in @($hardenedRoot, (Get-KaanLegacyBackupRoot))) {
        if ([string]::IsNullOrWhiteSpace($root)) { continue }
        $full = [System.IO.Path]::GetFullPath($root).TrimEnd('\')
        if (-not ($roots | Where-Object { [string]::Equals($_, $full, [StringComparison]::OrdinalIgnoreCase) })) { $roots.Add($full) }
    }

    foreach ($root in $roots) {
        if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
        try {
            if ([bool]((Get-Item -LiteralPath $root -Force -ErrorAction Stop).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) {
                Write-KaanUiLog -Level "WARN" -Component $Component -Message "Yedek dizini bir baglanti noktasi; okunmadi: $root"
                continue
            }
        } catch { continue }
        foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter $Filter -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime)) {
            if (Test-KaanTrustedStateFile -Path $file.FullName) { return $file }
            Write-KaanUiLog -Level "WARN" -Component $Component -Message "Sahibi guvenilmeyen yedek yok sayildi: $($file.FullName)"
        }
    }
    return $null
}

function Save-KaanTrustedBackupFile {
    <#
    .SYNOPSIS
        Bir yedegi sertlestirilmis Get-KaanBackupRoot dizinine yazar; dizin sertlestirilemezse hata firlatir.
    .DESCRIPTION
        -Replaces eski kokte duran bir yedekse ayni adla sertlestirilmis koke yazilir ve eskisi
        '.migrated' olarak kenara alinir: yeniden yazilan yedek kullanicinin yazabildigi dizinde kalmaz.
    .OUTPUTS
        [string] Yazilan dosyanin yolu.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][string]$Content,
        [System.IO.FileInfo]$Replaces,
        [string]$Component = "Backup"
    )

    $root = if (Get-Command -Name 'Get-KaanBackupRoot' -ErrorAction SilentlyContinue) { Get-KaanBackupRoot } else { Get-KaanLegacyBackupRoot }
    if ((Set-KaanSecureDirectory -Path $root -Component $Component) -ne $true) {
        throw "Yedek dizini sertlestirilemedi (standart kullanici yazabilir): $root"
    }
    $path = Join-Path $root $Name
    [System.IO.File]::WriteAllText($path, $Content, (New-Object System.Text.UTF8Encoding($false)))

    if ($Replaces -and -not [string]::Equals([System.IO.Path]::GetFullPath($Replaces.FullName), [System.IO.Path]::GetFullPath($path), [StringComparison]::OrdinalIgnoreCase)) {
        try {
            Move-Item -LiteralPath $Replaces.FullName -Destination ($Replaces.FullName + ".migrated") -Force -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "WARN" -Component $Component -Message "Eski konumdaki yedek kenara alinamadi ($($Replaces.FullName)): $($_.Exception.Message)"
        }
    }
    return $path
}
