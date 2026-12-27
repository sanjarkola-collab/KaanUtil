function Initialize-KaanAppIconBundle {
    <#
    .SYNOPSIS
        Uygulama logolarinin yerel disk onbellegine acilmasini ve hazirlanmasini saglar.
    .DESCRIPTION
        144Hz/240Hz ekranlarda sifir takilma icin tum 393 uygulama simgesi
        yerel disk onbelleginden OnLoad ve Freeze() ile okunur.
        Onbellek bos ise assets/icons klasorunden veya assets/icons.zip arsivinden
        cozulur. Kok dizin $sync.KaanRoot'tur (scripts/start.ps1 atar); arayuz ve is
        parcacigi runspace'lerinde $PSScriptRoot bos oldugundan tek basina yeterli degildir.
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
        $kaanRoot = if ($null -ne $sync -and -not [string]::IsNullOrWhiteSpace([string]$sync.KaanRoot)) { [string]$sync.KaanRoot } else { $null }
        $assetsDir = $null
        $candidates = [System.Collections.Generic.List[string]]::new()
        if ($kaanRoot) {
            $candidates.Add((Join-Path $kaanRoot 'assets\icons'))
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
        if ($kaanRoot) {
            $zipCandidates.Add((Join-Path $kaanRoot 'assets\icons.zip'))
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
    } catch {
        Write-KaanUiLog -Level DEBUG -Component "AppIcon" -Message "Suppressed error: $($_.Exception.Message)"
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
    .PARAMETER LocalOnly
        Yalniz paketle gelen PNG'lere bakar; kurulu uygulamalarin kisayol taramasini
        (Get-KaanAppShortcutIconSource) atlar. Uygulama kartlari arayuz is parcaciginda
        cizildigi icin boyle cagirir: o tarama ilk cagrida yaklasik 1 sn surer.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Key,
        [string]$Name,
        [string]$Winget,
        [string]$Link,
        [switch]$LocalOnly
    )

    if ($null -eq $script:KaanAppProductIconCache) {
        if (-not ('System.Windows.Media.Imaging.BitmapImage' -as [type])) {
            Add-Type -AssemblyName PresentationCore, WindowsBase -ErrorAction SilentlyContinue
        }
        $script:KaanAppProductIconCache = @{}
        # PNG'lerin arandigi klasorler bir kez bulunur; her kartta yalniz dosya varligina bakilir.
        # $script:KaanRoot hic atanmiyordu; kok dizin $sync.KaanRoot'tur.
        $inPlace = @(
            $(if ($null -ne $sync -and -not [string]::IsNullOrWhiteSpace([string]$sync.KaanRoot)) { Join-Path ([string]$sync.KaanRoot) 'assets\icons' })
            $(if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) { Join-Path $PSScriptRoot '..\..\assets\icons'; Join-Path $PSScriptRoot 'assets\icons' })
            Join-Path (Get-Location).Path 'assets\icons'
        ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and [System.IO.Directory]::Exists($_) }
        # Klasor yerinde okunur. Once 392 dosyasini onbellege kopyalamak, ilk kart cizilirken arayuz
        # is parcacigini yaklasik 1,2 sn durduruyordu; yalniz boyle bir klasor yoksa paket acilir.
        if (@($inPlace).Count -eq 0) {
            Initialize-KaanAppIconBundle
        }
        $iconDirs = [System.Collections.Generic.List[string]]::new()
        foreach ($dir in @($inPlace) + @(Join-Path $env:LOCALAPPDATA 'KaanToolbox\cache\icons')) {
            if ([System.IO.Directory]::Exists($dir)) {
                $full = [System.IO.Path]::GetFullPath($dir)
                if (-not $iconDirs.Contains($full)) { $iconDirs.Add($full) }
            }
        }
        $script:KaanAppIconDirs = $iconDirs.ToArray()
    }

    # Anahtari normalize et (WPFInstall onekini temizle)
    $cleanKey = $Key -replace '^WPFInstall', ''

    if ($script:KaanAppProductIconCache.ContainsKey($cleanKey)) {
        return $script:KaanAppProductIconCache[$cleanKey]
    }

    # 0. Arka planda paralel cozulen (Start-KaanAppIconPreload) frozen BitmapImage sozlugu
    if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['PreloadedAppIcons']) {
        $preloadedMap = $sync['PreloadedAppIcons']
        $preloaded = $null
        if ($preloadedMap.TryGetValue($cleanKey, [ref]$preloaded) -and $null -ne $preloaded) {
            $script:KaanAppProductIconCache[$cleanKey] = $preloaded
            return $preloaded
        }
        if ($preloadedMap.TryGetValue($Key, [ref]$preloaded) -and $null -ne $preloaded) {
            $script:KaanAppProductIconCache[$cleanKey] = $preloaded
            return $preloaded
        }
    }

    # 1. Paketle gelen klasorde ya da yerel disk onbelleginde resmi logoyu ara
    $iconPath = $null
    foreach ($dir in @($script:KaanAppIconDirs)) {
        foreach ($fileName in @("$cleanKey.png", "$Key.png")) {
            $candidate = [System.IO.Path]::Combine($dir, $fileName)
            if ([System.IO.File]::Exists($candidate)) { $iconPath = $candidate; break }
        }
        if ($null -ne $iconPath) { break }
    }

    if ($null -ne $iconPath) {
        try {
            $bitmap = [System.Windows.Media.Imaging.BitmapImage]::new()
            $bitmap.BeginInit()
            $bitmap.UriSource = [System.Uri]::new($iconPath, [System.UriKind]::Absolute)
            $bitmap.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $bitmap.CreateOptions = [System.Windows.Media.Imaging.BitmapCreateOptions]::IgnoreImageCache
            $bitmap.DecodePixelWidth = 32
            $bitmap.DecodePixelHeight = 32
            $bitmap.EndInit()
            if ($bitmap.CanFreeze) { $bitmap.Freeze() }
            $script:KaanAppProductIconCache[$cleanKey] = $bitmap
            return $bitmap
        } catch {
            Write-KaanUiLog -Level DEBUG -Component "AppIcon" -Message "Suppressed error: $($_.Exception.Message)"
        }
    }

    # -LocalOnly: kisayol taramasi yapilmaz ve bulunamama onbellege yazilmaz (sonraki tam cagri dener)
    if ($LocalOnly) {
        return $null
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
    if (-not [string]::IsNullOrWhiteSpace($Link)) {
        Write-KaanUiLog -Level DEBUG -Component "AppIcon" -Message "Simge bulunamadi ($cleanKey | Link: $Link)"
    }
    $script:KaanAppProductIconCache[$cleanKey] = $null
    return $null
}

function Start-KaanAppIconPreload {
    <#
    .SYNOPSIS
        Tum uygulama PNG simgelerini arka planda paralel olarak 32x32 frozen BitmapImage olarak cozer.
    .DESCRIPTION
        Arayuz is parcacigi XAML'i yuklerken en fazla 4 is parcacigiyla paralel decode yapar ve
        $sync.PreloadedAppIcons sozlugune yazar. UI acildiginda ikon cozumu ~0 ms surer.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [string]$IconsDirectory
    )

    try {
        if ($null -eq $sync -or -not ($sync -is [System.Collections.IDictionary])) { return }
        if ($null -ne $sync['PreloadedAppIcons']) { return }

        $targetDir = $IconsDirectory
        if ([string]::IsNullOrWhiteSpace($targetDir)) {
            $candidates = @(
                $(if (-not [string]::IsNullOrWhiteSpace([string]$sync['KaanRoot'])) { Join-Path ([string]$sync['KaanRoot']) 'assets\icons' })
                $(if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) { Join-Path $PSScriptRoot '..\..\assets\icons' })
                (Join-Path $env:LOCALAPPDATA 'KaanToolbox\cache\icons')
            )
            foreach ($cand in $candidates) {
                if (-not [string]::IsNullOrWhiteSpace($cand) -and [System.IO.Directory]::Exists($cand)) {
                    $targetDir = $cand
                    break
                }
            }
        }
        if ([string]::IsNullOrWhiteSpace($targetDir) -or -not [System.IO.Directory]::Exists($targetDir)) {
            return
        }

        if (-not ('System.Windows.Media.Imaging.BitmapImage' -as [type])) {
            Add-Type -AssemblyName PresentationCore, WindowsBase -ErrorAction SilentlyContinue
        }

        $dict = [System.Collections.Concurrent.ConcurrentDictionary[string, object]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $sync['PreloadedAppIcons'] = $dict

        if (-not ('KaanUtil.AppIconPreloader' -as [type])) {
            $cs = @'
using System;
using System.Collections.Concurrent;
using System.IO;
using System.Threading.Tasks;
using System.Windows.Media.Imaging;

namespace KaanUtil {
    public static class AppIconPreloader {
        public static void PreloadAsync(string directory, ConcurrentDictionary<string, object> cache) {
            if (string.IsNullOrEmpty(directory) || !Directory.Exists(directory) || cache == null) return;
            Task.Run((Action)(() => {
                try {
                    var files = Directory.GetFiles(directory, "*.png");
                    var opts = new ParallelOptions { MaxDegreeOfParallelism = Math.Max(1, Math.Min(4, Environment.ProcessorCount)) };
                    Parallel.ForEach(files, opts, (Action<string>)(file => {
                        try {
                            var key = Path.GetFileNameWithoutExtension(file);
                            var bmp = new BitmapImage();
                            bmp.BeginInit();
                            bmp.UriSource = new Uri(file, UriKind.Absolute);
                            bmp.CacheOption = BitmapCacheOption.OnLoad;
                            bmp.CreateOptions = BitmapCreateOptions.IgnoreImageCache;
                            bmp.DecodePixelWidth = 32;
                            bmp.DecodePixelHeight = 32;
                            bmp.EndInit();
                            if (bmp.CanFreeze) bmp.Freeze();
                            cache[key] = bmp;
                        } catch { }
                    }));
                } catch { }
            }));
        }
    }
}
'@
            Add-Type -TypeDefinition $cs -ReferencedAssemblies @('PresentationCore', 'WindowsBase', 'System.Xaml') -ErrorAction Stop
        }
        [KaanUtil.AppIconPreloader]::PreloadAsync($targetDir, $dict)
    } catch {
        Write-KaanUiLog -Level DEBUG -Component "AppIcon" -Message "Icon preload fallback: $($_.Exception.Message)"
    }
}
