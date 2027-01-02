<#
.SYNOPSIS
    KaanUtil Masaustu Duvar Kagidi Belirleyici
.DESCRIPTION
    KULLANICININ SAGLADIGI bir gorseli Windows masaustu arka plani olarak uygular.

    Onceki surumde buraya sabit bir Google Drive dosya kimligi gomuluydu ve
    dosya HICBIR ozet dogrulamasindan gecmeden diske yazilip uygulaniyordu.
    Iki ayri sorun vardi:
      1. Indirilen gorsel ucuncu taraf marka icerigiydi (TURKHACKTEAM). KaanUtil
         bunu kendi VARSAYILANI olarak dayatiyordu; ayni markanin atifsiz
         amblemi de assets/ altindan kaldirildi.
      2. Dogrulama yoktu. Depo sozlesmesi (tests/Test-KaanBinaryTrust.Mock.ps1)
         "dogrulama calistirma yolunda KOSULSUZ olmalidir" ve "hash uyusmazligi
         OLUMCUL olmalidir" der; bu yol o sozlesmenin disindaydi. Bakimcinin
         sahsi hesabi degisirse/ele gecirilirse sessizce baska icerik gelirdi.

    Artik: yerel dosya varsa dogrudan kullanilir. Uzaktan indirme YALNIZCA
    -SourceUrl ile ISTENIRSE yapilir ve -Sha256 ZORUNLUDUR; ozet tutmazsa
    dosya silinir ve islem basarisiz doner.
.PARAMETER Path
    Uygulanacak yerel gorsel. Varsayilan onbellek yolu; dosya oradaysa indirme yapilmaz.
.PARAMETER SourceUrl
    Istege bagli indirme kaynagi. Verilirse -Sha256 de verilmelidir.
.PARAMETER Sha256
    -SourceUrl icin beklenen SHA-256. Uyusmazlik OLUMCULDUR.
#>
function Set-KaanWallpaper {
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter()]
        [string]$Path = "$env:LOCALAPPDATA\KaanUtil\Assets\wallpaper.jpg",
        [Parameter()]
        [string]$SourceUrl,
        [Parameter()]
        [ValidatePattern("^$|^[0-9a-fA-F]{64}$")]
        [string]$Sha256,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($isDryRun) {
        # Onceki surumde bu fonksiyonun DryRun yolu YOKTU: kuru calistirmada bile
        # Google Drive'dan indiriyor, kayit defterini yaziyor ve duvar kagidini
        # gercekten degistiriyordu.
        Write-KaanUiLog -Level "INFO" -Component "Theme" -Message "[DryRun] Duvar kagidi indirilip uygulanacak: $Path"
        return $true
    }

    Write-KaanUiLog "Duvar kagidi ayarlaniyor..." -Level "INFO" -Component "Theme"

    # Geri alma guvenligi: degistirmeden ONCE onceki duvar kagidini yedekle. Yedek yazilamazsa duvar kagidi
    # DEGISTIRILMEZ: Reset-KaanWallpaper onceki gorsele ancak bu dosyayla donebilir. Onceki
    # surumde hata yalniz DEBUG olarak yaziliyordu ve -ErrorAction Stop olmadigi icin catch'e
    # cogu zaman hic ulasmiyordu; degisiklik yedeksiz uygulaniyordu.
    try {
        $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
            Get-KaanUnifiedBackupRoot
        } elseif ($sync -and $sync.winutildir) {
            Join-Path $sync.winutildir "backups"
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            Join-Path $env:LocalAppData "winutil\backups"
        } else {
            "$env:ProgramData\KaanToolbox\backups"
        }
        $stateFile = Join-Path $backupDir "Wallpaper_original.json"
        if (-not (Test-Path -LiteralPath $stateFile)) {
            if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) { New-Item -Path $backupDir -ItemType Directory -Force -ErrorAction Stop | Out-Null }
            # WallpaperStyle and TileWallpaper are overwritten below as well, so the undo needs them too
            $current = Get-ItemProperty -Path "HKCU:\Control Panel\Desktop" -ErrorAction SilentlyContinue
            [pscustomobject]@{ Wallpaper = $current.Wallpaper; WallpaperStyle = $current.WallpaperStyle; TileWallpaper = $current.TileWallpaper; SavedAt = (Get-Date).ToString('o') } |
                ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $stateFile -Encoding UTF8 -ErrorAction Stop
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Theme" -Message "Onceki duvar kagidi yedeklenemedi; duvar kagidi degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    if (-not (Test-Path $Path)) {
        # 1. Gomulu veya yerel KaanUtil varliklarini kontrol et. KaanUtil ile gelen dosya
        #    $sync.KaanRoot uzerinden bulunur: pencere ve is parcaciklari fonksiyonu metninden
        #    yeniden kurdugu icin orada $PSScriptRoot BOSTUR; onceki 'Split-Path $PSScriptRoot'
        #    satirlari bos yolla hata firlatip listeyi hic kurmuyor, paketteki gorsel bulunmuyordu.
        #    Dis @() sart: tek aday kalinca Where-Object duz metin dondurur ve [0] yolun ilk harfi olur.
        $candidatePaths = @(@(
            (Get-KaanAssetPath -RelativePath 'assets\wallpaper.jpg'),
            $(if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "assets\wallpaper.jpg" }),
            (Join-Path $env:ProgramData "KaanUtil\Assets\wallpaper.jpg"),
            (Join-Path $env:ProgramData "KaanToolbox\Assets\wallpaper.jpg")
        ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_) })

        if ($candidatePaths.Count -gt 0) {
            $destDir = Split-Path -Parent $Path
            if (-not (Test-Path $destDir)) { New-Item -Path $destDir -ItemType Directory -Force | Out-Null }
            Copy-Item -LiteralPath $candidatePaths[0] -Destination $Path -Force
            Write-KaanUiLog -Level "INFO" -Component "Theme" -Message "Gomulu duvar kagidi hazirlandi: $($candidatePaths[0]) -> $Path"
        }
        elseif ([string]::IsNullOrWhiteSpace($SourceUrl)) {
            # SESSIZ VARSAYILANA DUSULMEZ: kaynak yoksa ne yapilacagi soylenir.
            Write-KaanUiLog -Level "WARN" -Component "Theme" -Message "Duvar kagidi bulunamadi: $Path"
            Write-KaanUiLog -Level "INFO" -Component "Theme" -Message "Kendi gorselinizi bu konuma koyun ya da -SourceUrl <adres> -Sha256 <ozet> verin."
            return $false
        }
        elseif ([string]::IsNullOrWhiteSpace($Sha256)) {
            # Sozlesme: dogrulama KOSULSUZ. Ozet verilmeden indirme YAPILMAZ.
            Write-KaanUiLog -Level "ERROR" -Component "Theme" -Message "-SourceUrl verildi ama -Sha256 verilmedi; dogrulanmamis icerik indirilmez."
            return $false
        }
        else {
            $destDir = Split-Path -Parent $Path
            if (-not (Test-Path $destDir)) { New-Item -Path $destDir -ItemType Directory -Force | Out-Null }

        # Once GECICI dosyaya indirilir: ozet tutmazsa hedef yol hic olusmaz,
        # yani dogrulanmamis icerik bir an bile "uygulanabilir" durumda olmaz.
        $sourceUri = $null
        if (-not [Uri]::TryCreate($SourceUrl, [UriKind]::Absolute, [ref]$sourceUri) -or $sourceUri.Scheme -cne 'https') {
            Write-KaanUiLog -Level "ERROR" -Component "Theme" -Message "Guvenlik geregi duvar kagidi kaynagi yalnizca https:// olabilir: $SourceUrl"
            return $false
        }
        $staging = Join-Path $destDir ("wallpaper-" + [Guid]::NewGuid().ToString("N") + ".tmp")
        try {
            $req = [System.Net.HttpWebRequest]::Create($sourceUri)
            $req.Timeout = 20000
            $req.ReadWriteTimeout = 20000
            $req.UserAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64)"
            $resp = $req.GetResponse()
            try {
                $inStream = $resp.GetResponseStream()
                $outStream = [System.IO.File]::Create($staging)
                try {
                    $inStream.CopyTo($outStream)
                } finally {
                    $outStream.Dispose()
                    $inStream.Dispose()
                }
            } finally {
                if ($resp -is [System.IDisposable]) { $resp.Dispose() }
            }
        } catch {
            Remove-Item -LiteralPath $staging -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog ("Duvar kagidi indirilemedi: " + $_.Exception.Message) -Level "WARN" -Component "Theme"
            return $false
        }

        $actual = ""
        try { $actual = (Get-FileHash -LiteralPath $staging -Algorithm SHA256 -ErrorAction Stop).Hash } catch { $actual = "" }
        if (-not [string]::Equals($actual, $Sha256, [StringComparison]::OrdinalIgnoreCase)) {
            Remove-Item -LiteralPath $staging -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "ERROR" -Component "Theme" -Message "Duvar kagidi SHA-256 UYUSMUYOR (beklenen $Sha256, bulunan $actual); dosya SILINDI ve uygulanmadi."
            return $false
        }
        Move-Item -LiteralPath $staging -Destination $Path -Force
        Write-KaanUiLog -Level "SUCCESS" -Component "Theme" -Message "Duvar kagidi indirildi ve SHA-256 dogrulandi."
        }
    }

    if (-not (Initialize-KaanWallpaperNative)) {
        return $false
    }

    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name "WallpaperStyle" -Value "10" -Type String -Force
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name "TileWallpaper" -Value "0" -Type String -Force
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name "Wallpaper" -Value $Path -Type String -Force

    $applied = [KaanWallpaperNative]::Apply($Path)
    if ($applied) {
        Write-KaanUiLog "Windows Masaustu Duvar Kagidi basariyla uygulandi." -Level "INFO" -Component "Theme"
        return $true
    }
    return $false
}


function Reset-KaanWallpaper {
    <#
    .SYNOPSIS
        Masaustu arka planini Windows varsayilanina dondurur.
    .DESCRIPTION
        Set-KaanWallpaper icin calisan geri alma yolu.
        Kullanicinin onceki duvar kagidi yolu yedeklenmisse ona doner;
        yoksa Windows'un varsayilan img0.jpg dosyasini uygular. Yedekte varsa
        WallpaperStyle ve TileWallpaper da onceki degerlerine doner.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param([switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $desktopKey = "HKCU:\Control Panel\Desktop"
    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($sync -and $sync.winutildir) {
        Join-Path $sync.winutildir "backups"
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData "winutil\backups"
    } else {
        "$env:ProgramData\KaanToolbox\backups"
    }
    $stateFile = Join-Path $backupDir "Wallpaper_original.json"
    if (-not (Test-Path -LiteralPath $stateFile -PathType Leaf) -and (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue)) {
        $legacyDir = Get-KaanLegacyBackupRoot
        if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and $legacyDir -ne $backupDir) {
            $legacyStateFile = Join-Path $legacyDir "Wallpaper_original.json"
            if (Test-Path -LiteralPath $legacyStateFile -PathType Leaf) {
                $stateFile = $legacyStateFile
            }
        }
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Theme" -Message "[DryRun] Duvar kagidi onceki/varsayilan degerine dondurulecek."
        return $true
    }

    $target = $null
    $state = $null
    if (Test-Path -LiteralPath $stateFile) {
        try {
            $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($state.Wallpaper -and (Test-Path -LiteralPath $state.Wallpaper)) { $target = [string]$state.Wallpaper }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Theme" -Message "Duvar kagidi durum dosyasi okunamadi: $($_.Exception.Message)"
        }
    }
    if (-not $target) {
        $fallback = Join-Path $env:SystemRoot "Web\Wallpaper\Windows\img0.jpg"
        if (Test-Path -LiteralPath $fallback) { $target = $fallback }
    }
    if (-not $target) {
        Write-KaanUiLog -Level "WARN" -Component "Theme" -Message "Geri donulecek duvar kagidi bulunamadi."
        return $false
    }

    try {
        # Set-KaanWallpaper overwrote the style and tiling too; a backup older than that holds
        # only the image and leaves them as they are
        foreach ($valueName in @("WallpaperStyle", "TileWallpaper")) {
            if ($null -ne $state -and $null -ne $state.$valueName) {
                Set-ItemProperty -Path $desktopKey -Name $valueName -Value ([string]$state.$valueName) -Type String -Force -ErrorAction Stop
            }
        }
        Set-ItemProperty -Path $desktopKey -Name "Wallpaper" -Value $target -Type String -Force
        # After a restart the type is not loaded yet; reporting success without applying left
        # the old image on screen
        if (-not (Initialize-KaanWallpaperNative)) {
            return $false
        }
        $applied = [KaanWallpaperNative]::Apply($target)
        if ($applied) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Theme" -Message "Duvar kagidi geri donduruldu: $target"
            return $true
        }
        return $false
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Theme" -Message "Duvar kagidi geri alinamadi: $($_.Exception.Message)"
        return $false
    }
}


function Initialize-KaanWallpaperNative {
    <#
    .SYNOPSIS
        Set-KaanWallpaper ve Reset-KaanWallpaper'in ortak SystemParametersInfo yardimcisini yukler.
    .OUTPUTS
        [bool] KaanWallpaperNative tipi kullanilabilir mi.
    #>
    # Tip yalniz bir kez kaydedilir; ikinci Add-Type "tip zaten var" hatasi verir.
    if ("KaanWallpaperNative" -as [type]) { return $true }

    $cSharpCode = @"
using System;
using System.Runtime.InteropServices;

public class KaanWallpaperNative {
    public const int SPI_SETDESKWALLPAPER = 0x0014;
    public const int SPIF_UPDATEINIFILE = 0x01;
    public const int SPIF_SENDCHANGE = 0x02;

    [DllImport("user32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);

    public static bool Apply(string path) {
        int result = SystemParametersInfo(SPI_SETDESKWALLPAPER, 0, path, SPIF_UPDATEINIFILE | SPIF_SENDCHANGE);
        return result != 0;
    }
}
"@
    try {
        Add-Type -TypeDefinition $cSharpCode -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Theme" -Message "Duvar kagidi C# yardimcisi derlenemedi: $($_.Exception.Message)"
        return $false
    }
    if (-not ("KaanWallpaperNative" -as [type])) {
        # Tip yoksa [KaanWallpaperNative]::Apply cagrisi yakalanmamis istisna atardi; onceki
        # surumde Add-Type -ErrorAction SilentlyContinue ile hata yutuldugu icin tam da bu oluyordu.
        Write-KaanUiLog -Level "ERROR" -Component "Theme" -Message "Duvar kagidi yerel API tipi yuklenemedi; islem iptal edildi."
        return $false
    }
    return $true
}
