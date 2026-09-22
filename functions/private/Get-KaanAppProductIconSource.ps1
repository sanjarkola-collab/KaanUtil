function Initialize-KaanAppIconBundle {
    <#
    .SYNOPSIS
        Uygulama logolarinin yerel disk onbellegine acilmasini ve hazirlanmasini saglar.
    .DESCRIPTION
        144Hz/240Hz ekranlarda sifir takilma icin tum 393 uygulama simgesi
        yerel disk onbelleginden OnLoad ve Freeze() ile okunur.
        Onbellek bos ise assets/icons klasorunden, assets/icons.zip arsivinden
        veya derlenmis betige gomulu Base64 verisinden cozulur.
    #>
    [CmdletBinding()]
    param()

    try {
        $cacheDir = Join-Path $env:LOCALAPPDATA 'KaanToolbox\cache\icons'
        if (-not (Test-Path -LiteralPath $cacheDir)) {
            [void][System.IO.Directory]::CreateDirectory($cacheDir)
        }

        # Onbellekte zaten yeterli sayida ikon varsa tekrar acma
        $cachedCount = @(Get-ChildItem -LiteralPath $cacheDir -Filter '*.png' -ErrorAction SilentlyContinue).Count
        if ($cachedCount -ge 350) {
            return
        }

        # 1. assets/icons klasorunden kopyala (depo calisma agaci)
        $assetsDir = $null
        $candidates = [System.Collections.Generic.List[string]]::new()
        if (-not [string]::IsNullOrWhiteSpace($script:KaanRoot)) {
            $candidates.Add((Join-Path $script:KaanRoot 'assets\icons'))
        }
        if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
            $candidates.Add((Join-Path $PSScriptRoot '..\..\assets\icons'))
            $candidates.Add((Join-Path $PSScriptRoot 'assets\icons'))
        }
        $candidates.Add((Join-Path (Get-Location).Path 'assets\icons'))

        foreach ($c in $candidates) {
            if (-not [string]::IsNullOrWhiteSpace($c) -and (Test-Path -LiteralPath $c)) {
                $assetsDir = $c
                break
            }
        }

        if ($null -ne $assetsDir) {
            Copy-Item -Path "$assetsDir\*.png" -Destination $cacheDir -Force -ErrorAction SilentlyContinue
            return
        }

        # 2. assets/icons.zip dosyasindan cikar
        $zipCandidates = [System.Collections.Generic.List[string]]::new()
        if (-not [string]::IsNullOrWhiteSpace($script:KaanRoot)) {
            $zipCandidates.Add((Join-Path $script:KaanRoot 'assets\icons.zip'))
        }
        if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
            $zipCandidates.Add((Join-Path $PSScriptRoot '..\..\assets\icons.zip'))
            $zipCandidates.Add((Join-Path $PSScriptRoot 'assets\icons.zip'))
        }
        $zipCandidates.Add((Join-Path (Get-Location).Path 'assets\icons.zip'))

        foreach ($z in $zipCandidates) {
            if (-not [string]::IsNullOrWhiteSpace($z) -and (Test-Path -LiteralPath $z -PathType Leaf)) {
                Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
                [System.IO.Compression.ZipFile]::ExtractToDirectory($z, $cacheDir)
                return
            }
        }

        # 3. Derlenmis betige gomulu Base64 paketinden cikar
        if (-not [string]::IsNullOrWhiteSpace($script:KaanIconsBundleBase64)) {
            $bytes = [System.Convert]::FromBase64String($script:KaanIconsBundleBase64)
            $ms = New-Object System.IO.MemoryStream(,$bytes)
            Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue
            $zip = New-Object System.IO.Compression.ZipArchive($ms)
            foreach ($entry in $zip.Entries) {
                $target = Join-Path $cacheDir $entry.FullName
                if (-not (Test-Path -LiteralPath $target)) {
                    [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $true)
                }
            }
            $zip.Dispose()
            $ms.Dispose()
        }
    } catch {
        # Sessiz hata toleransi
    }
}

function Get-KaanAppProductIconSource {
    <#
    .SYNOPSIS
        Uygulama karti icin resmi urun logosunu cozumler.
    .DESCRIPTION
        Katalogdaki tum uygulamalar (393/393) icin resmi logo onbellegini sorgular.
        WPF BitmapImage ile OnLoad kipinde ve dondurulmus (Frozen) olarak dondurur.
        Bu sayede dosya kilitlenmez, bellek tuketimi minimumdur ve UI asla kilitlenmez.
    .PARAMETER Key
        Uygulama anahtari (orn. 'chrome' veya 'WPFInstallchrome').
    .PARAMETER Name
        Uygulama gorunen adi (orn. 'Google Chrome').
    .PARAMETER Winget
        WinGet paket kimligi.
    .PARAMETER Link
        Uygulama resmi baglantisi.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Key,
        [string]$Name,
        [string]$Winget,
        [string]$Link
    )

    if ($null -eq $script:KaanAppProductIconCache) {
        $script:KaanAppProductIconCache = @{}
        Initialize-KaanAppIconBundle
    }

    # Anahtari normalize et (WPFInstall onekini temizle)
    $cleanKey = $Key -replace '^WPFInstall', ''

    if ($script:KaanAppProductIconCache.ContainsKey($cleanKey)) {
        return $script:KaanAppProductIconCache[$cleanKey]
    }

    # 1. Yerel disk onbelleginde veya assets klasorunde resmi logoyu ara
    $iconPath = $null
    $candidates = [System.Collections.Generic.List[string]]::new()
    $localCacheDir = Join-Path $env:LOCALAPPDATA 'KaanToolbox\cache\icons'
    $candidates.Add((Join-Path $localCacheDir "$cleanKey.png"))

    if (-not [string]::IsNullOrWhiteSpace($script:KaanRoot)) {
        $candidates.Add((Join-Path $script:KaanRoot "assets\icons\$cleanKey.png"))
    }
    if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
        $candidates.Add((Join-Path $PSScriptRoot "..\..\assets\icons\$cleanKey.png"))
        $candidates.Add((Join-Path $PSScriptRoot "assets\icons\$cleanKey.png"))
    }
    $candidates.Add((Join-Path (Get-Location).Path "assets\icons\$cleanKey.png"))
    $candidates.Add((Join-Path $localCacheDir "$Key.png"))

    foreach ($path in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($path) -and (Test-Path -LiteralPath $path -PathType Leaf)) {
            $iconPath = $path
            break
        }
    }

    if ($null -ne $iconPath) {
        try {
            Add-Type -AssemblyName PresentationCore, WindowsBase -ErrorAction SilentlyContinue
            $bitmap = New-Object System.Windows.Media.Imaging.BitmapImage
            $bitmap.BeginInit()
            $bitmap.UriSource = [System.Uri]::new($iconPath, [System.UriKind]::Absolute)
            $bitmap.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $bitmap.CreateOptions = [System.Windows.Media.Imaging.BitmapCreateOptions]::IgnoreImageCache
            $bitmap.DecodePixelWidth = 48
            $bitmap.DecodePixelHeight = 48
            $bitmap.EndInit()
            if ($bitmap.CanFreeze) { $bitmap.Freeze() }
            $script:KaanAppProductIconCache[$cleanKey] = $bitmap
            return $bitmap
        } catch {
            # Bozuk resim durumunda atla
        }
    }

    # 2. Sistemde kurulu uygulamanin gercek .lnk / App Paths simgesini dene
    if (Get-Command -Name Get-KaanAppShortcutIconSource -ErrorAction SilentlyContinue) {
        $shortcutSource = Get-KaanAppShortcutIconSource -Name $Name -Key $Key -Winget $Winget
        if ($null -ne $shortcutSource) {
            $script:KaanAppProductIconCache[$cleanKey] = $shortcutSource
            return $shortcutSource
        }
    }

    # Bulunamadi
    $script:KaanAppProductIconCache[$cleanKey] = $null
    return $null
}
