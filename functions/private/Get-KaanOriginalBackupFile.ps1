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
