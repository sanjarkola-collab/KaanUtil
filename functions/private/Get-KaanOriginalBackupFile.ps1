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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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

function Get-KaanUnifiedBackupRoot {
    <#
    .SYNOPSIS
        Tum yedekleme ve geri alma modulleri icin tek birlesik yedek kokunu dondurur.
    .DESCRIPTION
        Oncelik sirasi:
          1. Acikca verilen -BackupDirectory parametresi.
          2. Test/oturum yonlendirmeli $sync.winutildir (*TestDrive* veya varsayilan
             %LocalAppData%\winutil yolundan farkli bir yol).
          3. Yonlendirilmis $env:LocalAppData (*TestDrive* veya sistem LocalApplicationData
             klasorunden farkli).
          4. Get-KaanBackupRoot (mevcutsa, %ProgramData%\KaanToolbox\backups).
          5. Varsayilan %ProgramData%\KaanToolbox\backups.
    .OUTPUTS
        [string]
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$BackupDirectory
    )

    if (-not [string]::IsNullOrWhiteSpace($BackupDirectory)) {
        return $BackupDirectory
    }

    $localAppData = $env:LocalAppData
    $defaultWinUtilDir = if (-not [string]::IsNullOrWhiteSpace($localAppData)) {
        Join-Path $localAppData 'winutil'
    } else {
        $null
    }

    $syncWinUtilDir = if ($null -ne $sync -and $sync.winutildir) { [string]$sync.winutildir } else { $null }
    if (-not [string]::IsNullOrWhiteSpace($syncWinUtilDir)) {
        $isTestDrive = ($syncWinUtilDir -like '*TestDrive*')
        $differsFromDefault = $true
        if (-not [string]::IsNullOrWhiteSpace($defaultWinUtilDir)) {
            try {
                $normSync = [System.IO.Path]::GetFullPath($syncWinUtilDir).TrimEnd('\')
                $normDef = [System.IO.Path]::GetFullPath($defaultWinUtilDir).TrimEnd('\')
                $differsFromDefault = -not [string]::Equals($normSync, $normDef, [System.StringComparison]::OrdinalIgnoreCase)
            } catch {
                $differsFromDefault = -not [string]::Equals($syncWinUtilDir.TrimEnd('\'), $defaultWinUtilDir.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)
            }
        }
        if ($isTestDrive -or $differsFromDefault) {
            return (Join-Path $syncWinUtilDir 'backups')
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($localAppData)) {
        $systemLocalAppData = [Environment]::GetFolderPath('LocalApplicationData')
        $isRedirected = ($localAppData -like '*TestDrive*')
        if (-not $isRedirected -and -not [string]::IsNullOrWhiteSpace($systemLocalAppData)) {
            try {
                $normEnv = [System.IO.Path]::GetFullPath($localAppData).TrimEnd('\')
                $normSys = [System.IO.Path]::GetFullPath($systemLocalAppData).TrimEnd('\')
                $isRedirected = -not [string]::Equals($normEnv, $normSys, [System.StringComparison]::OrdinalIgnoreCase)
            } catch {
                $isRedirected = -not [string]::Equals($localAppData.TrimEnd('\'), $systemLocalAppData.TrimEnd('\'), [System.StringComparison]::OrdinalIgnoreCase)
            }
        }
        if ($isRedirected) {
            return (Join-Path $localAppData 'winutil\backups')
        }
    }

    if (Get-Command -Name 'Get-KaanBackupRoot' -ErrorAction SilentlyContinue) {
        $hardenedRoot = Get-KaanBackupRoot
        if (-not [string]::IsNullOrWhiteSpace($hardenedRoot)) {
            return $hardenedRoot
        }
    }

    return (Join-Path $env:ProgramData 'KaanToolbox\backups')
}

function Write-KaanAtomicTextFile {
    <#
    .SYNOPSIS
        Gecici dosya + atomik Replace/Move deseniyle metin dosyasi yazar.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Content,

        [System.Text.Encoding]$Encoding
    )

    if ($null -eq $Encoding) {
        $Encoding = [System.Text.UTF8Encoding]::new($false)
    }

    $resolvedPath = $Path
    if ($resolvedPath -cmatch '^[A-Za-z0-9_]{2,}:\\') {
        $resolvedPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($resolvedPath)
    }

    $parentDir = Split-Path -Parent $resolvedPath
    if (-not [string]::IsNullOrWhiteSpace($parentDir) -and -not (Test-Path -LiteralPath $parentDir -PathType Container)) {
        $null = New-Item -Path $parentDir -ItemType Directory -Force -ErrorAction Stop
    }

    $guid8 = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $tmpPath = "$resolvedPath.tmp.$PID.$guid8"
    try {
        [System.IO.File]::WriteAllText($tmpPath, $Content, $Encoding)
        if ([System.IO.File]::Exists($resolvedPath)) {
            [System.IO.File]::Replace($tmpPath, $resolvedPath, [NullString]::Value, $true)
        } else {
            [System.IO.File]::Move($tmpPath, $resolvedPath)
        }
    } finally {
        if ([System.IO.File]::Exists($tmpPath)) {
            try {
                [System.IO.File]::Delete($tmpPath)
            } catch {
                Write-Verbose "Gecici dosya temizlenemedi ($tmpPath): $($_.Exception.Message)"
            }
        }
    }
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
    Write-KaanAtomicTextFile -Path $path -Content $Content -Encoding (New-Object System.Text.UTF8Encoding($false))

    if ($Replaces -and -not [string]::Equals([System.IO.Path]::GetFullPath($Replaces.FullName), [System.IO.Path]::GetFullPath($path), [StringComparison]::OrdinalIgnoreCase)) {
        try {
            Move-Item -LiteralPath $Replaces.FullName -Destination ($Replaces.FullName + ".migrated") -Force -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "WARN" -Component $Component -Message "Eski konumdaki yedek kenara alinamadi ($($Replaces.FullName)): $($_.Exception.Message)"
        }
    }
    return $path
}
