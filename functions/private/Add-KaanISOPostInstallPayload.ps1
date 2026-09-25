function New-KaanWingetImportManifest {
    <#
    .SYNOPSIS
        Secili uygulamalardan resmi "winget import" manifesti uretir.
    .DESCRIPTION
        Sema: https://aka.ms/winget-packages.schema.2.0.json
        msstore kaynakli girdiler AYRI bir kaynak blogunda toplanir; ikisini tek
        blokta birlestirmek "winget import" tarafindan reddedilir.
    .OUTPUTS
        [string] JSON metni. Kurulacak paket yoksa bos dize.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$AppKeys,
        [string]$CreationDate = "",
        # NOT: Bu fonksiyon ISO uretim RUNSPACE'inde de calisir; orada
        # Write-WinUtilLog TANIMLI DEGILDIR. Bildirim yalniz cagiranin verdigi
        # Logger uzerinden yapilir.
        [scriptblock]$Logger = { param($m) Write-Output $m }
    )

    if ($null -eq $sync -or $null -eq $sync.configs -or $null -eq $sync.configs.applicationsHashtable) {
        & $Logger "Uyari: uygulama katalogu yuklu degil; winget manifesti uretilemedi."
        return ""
    }

    $wingetIds = New-Object System.Collections.Generic.List[string]
    $storeIds = New-Object System.Collections.Generic.List[string]

    foreach ($key in @($AppKeys)) {
        $app = $sync.configs.applicationsHashtable.$key
        if ($null -eq $app) { continue }
        $raw = ([string]$app.winget -split ";")[-1].Trim()
        if ([string]::IsNullOrWhiteSpace($raw) -or $raw -eq "na") { continue }

        if ($raw.StartsWith("msstore:", [System.StringComparison]::OrdinalIgnoreCase)) {
            $id = $raw.Substring("msstore:".Length)
            if (-not $storeIds.Contains($id)) { $storeIds.Add($id) }
        } else {
            if (-not $wingetIds.Contains($raw)) { $wingetIds.Add($raw) }
        }
    }

    if ($wingetIds.Count -eq 0 -and $storeIds.Count -eq 0) { return "" }

    # DIKKAT: Sources DUZ DIZI olmali. Windows PowerShell 5.1'in ConvertTo-Json'i
    # icinde OrderedDictionary bulunan bir List[object]'i serilestiremez ve
    # "Bagimsiz degisken turleri eslesmiyor" (ArgumentException) firlatir - olculdu.
    $sources = @()
    if ($wingetIds.Count -gt 0) {
        $sources += ,([ordered]@{
            Packages      = @($wingetIds | ForEach-Object { [ordered]@{ PackageIdentifier = $_ } })
            SourceDetails = [ordered]@{
                Argument   = "https://cdn.winget.microsoft.com/cache"
                Identifier = "Microsoft.Winget.Source_8wekyb3d8bbwe"
                Name       = "winget"
                Type       = "Microsoft.PreIndexed.Package"
            }
        })
    }
    if ($storeIds.Count -gt 0) {
        $sources += ,([ordered]@{
            Packages      = @($storeIds | ForEach-Object { [ordered]@{ PackageIdentifier = $_ } })
            SourceDetails = [ordered]@{
                Argument   = "https://storeedgefd.dsx.mp.microsoft.com/v9.0"
                Identifier = "StoreEdgeFD"
                Name       = "msstore"
                Type       = "Microsoft.Rest"
            }
        })
    }

    if ([string]::IsNullOrWhiteSpace($CreationDate)) {
        # InvariantCulture SART: ozel bicim dizesindeki ":" kulturun SAAT AYIRICISI
        # yer tutucusudur. Ayirici ":" olmayan bir kulturde ISO-8601 damgasi bozulur
        # ve unattend XML gecersiz hale gelir.
        $CreationDate = (Get-Date).ToString("yyyy-MM-ddTHH:mm:ss.fff-00:00", [System.Globalization.CultureInfo]::InvariantCulture)
    }

    $manifest = [ordered]@{
        '$schema'      = "https://aka.ms/winget-packages.schema.2.0.json"
        CreationDate   = $CreationDate
        Sources        = @($sources)
        WinGetVersion  = "1.8.1911"
    }

    & $Logger "winget import manifesti uretildi: $($wingetIds.Count) winget + $($storeIds.Count) msstore paketi."
    return ($manifest | ConvertTo-Json -Depth 10)
}


function Add-KaanISOPostInstallPayload {
    <#
    .SYNOPSIS
        Katilimsiz kurulum sonrasi KaanUtil yukunu ISO'nun $OEM$ agacina yerlestirir.
    .DESCRIPTION
        GOREV 5 - Katilimsiz ISO otomasyonu.

        Windows Setup, "sources\$OEM$\$$\" altindaki her seyi kurulan sistemin
        %WinDir% dizinine kopyalar. Setup bittiginde ise
        %WinDir%\Setup\Scripts\SetupComplete.cmd dosyasini SYSTEM olarak,
        ILK OTURUM ACILMADAN once otomatik calistirir.

        ISIN NEDEN IKIYE BOLUNDUGU (olculdu):
        SetupComplete.cmd SYSTEM baglaminda ve henuz hicbir kullanici oturumu
        acilmamisken kosar. winget (App Installer) bir MSIX paketidir ve KULLANICI
        basina kayitlidir; SYSTEM olarak cagrildiginda "terim taninmiyor" hatasi
        verir. Bu yuzden:
          - SetupComplete.cmd  -> MAKINE kapsamli isler (AllUsers PowerShell profili,
                                  varsayilan duvar kagidi dosyasi)
          - Kaan-FirstLogon.ps1 -> KULLANICI kapsamli isler (winget import,
                                  duvar kagidinin uygulanmasi)
        Ikinci betik, mevcut WinUtil mekanizmasinin kullandigi sg:File girdisi
        olarak eklenir; Add-WinUtilISOSetupScriptFallback onu zaten $OEM$ agacina
        yaziyor ve FirstLogonCommands zincirine baglaniyor.
    .PARAMETER ContentRoot
        Kopyalanmis ISO icerik kokü.
    .PARAMETER XmlContent
        Hazirlanmis autounattend.xml metni.
    .PARAMETER AppKeys
        Kurulum sonrasi kurulacak uygulama anahtarlari.
    .OUTPUTS
        [string] Guncellenmis autounattend.xml metni.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ContentRoot,
        [Parameter(Mandatory = $true)][string]$XmlContent,
        [AllowEmptyCollection()][string[]]$AppKeys = @(),
        [string]$ProfileSourcePath = "",
        [string]$WallpaperSourcePath = "",
        [scriptblock]$Logger = { param($m) Write-Output $m }
    )

    $oemScripts = Join-Path $ContentRoot 'sources\$OEM$\$$\Setup\Scripts'
    if (-not (Test-Path -LiteralPath $oemScripts -PathType Container)) {
        New-Item -Path $oemScripts -ItemType Directory -Force | Out-Null
    }

    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $staged = New-Object System.Collections.Generic.List[string]

    # ---------- 1. KaanProfile.ps1 ----------
    $profileText = ""
    if (-not [string]::IsNullOrWhiteSpace($ProfileSourcePath) -and (Test-Path -LiteralPath $ProfileSourcePath -PathType Leaf)) {
        $profileText = [System.IO.File]::ReadAllText($ProfileSourcePath, [System.Text.Encoding]::UTF8)
    } else {
        # The KaanUtil folder's copy, or the one Compile.ps1 embedded
        $bundledProfile = Resolve-KaanBundledScript -Name 'KaanProfile.ps1'
        if (-not [string]::IsNullOrWhiteSpace($bundledProfile)) {
            $profileText = [System.IO.File]::ReadAllText($bundledProfile, [System.Text.Encoding]::UTF8)
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($profileText)) {
        $profileText = $profileText.TrimStart([char]0xFEFF)
        # Profil UTF-8 BOM ILE yazilir: BOM'suz dosyayi Windows PowerShell 5.1
        # ANSI olarak okur ve Turkce/kutu karakterleri bozulur.
        [System.IO.File]::WriteAllText((Join-Path $oemScripts 'KaanProfile.ps1'), $profileText, [System.Text.UTF8Encoding]::new($true))
        $staged.Add('KaanProfile.ps1')
    } else {
        & $Logger "Uyari: KaanProfile.ps1 kaynagi bulunamadi; profil ISO'ya gomulmedi."
    }

    # ---------- 2. winget import manifesti ----------
    $manifestJson = New-KaanWingetImportManifest -AppKeys @($AppKeys) -Logger $Logger
    if (-not [string]::IsNullOrWhiteSpace($manifestJson)) {
        [System.IO.File]::WriteAllText((Join-Path $oemScripts 'KaanApps.json'), $manifestJson, $utf8NoBom)
        $staged.Add('KaanApps.json')
    }

    # ---------- 3. Duvar kagidi ----------
    $wallpaperStaged = $false
    $wallpaperCandidates = @()
    if (-not [string]::IsNullOrWhiteSpace($WallpaperSourcePath)) { $wallpaperCandidates += $WallpaperSourcePath }
    $wallpaperCandidates += (Join-Path $env:LOCALAPPDATA "KaanUtil\Assets\wallpaper.jpg")
    foreach ($candidate in $wallpaperCandidates) {
        if (Test-Path -LiteralPath $candidate -PathType Leaf) {
            Copy-Item -LiteralPath $candidate -Destination (Join-Path $oemScripts 'KaanWallpaper.jpg') -Force
            $wallpaperStaged = $true
            $staged.Add('KaanWallpaper.jpg')
            break
        }
    }
    if (-not $wallpaperStaged) {
        & $Logger "Bilgi: yerel duvar kagidi bulunamadi; ilk oturumda indirilmeye calisilacak."
    }

    # ---------- 4. SetupComplete.cmd (SYSTEM, ilk oturumdan ONCE) ----------
    $setupCompleteLines = @(
        '@echo off',
        'rem KaanUtil katilimsiz kurulum - MAKINE kapsamli adimlar.',
        'rem Setup bu dosyayi SYSTEM olarak, hicbir kullanici oturumu acilmadan calistirir.',
        'setlocal EnableExtensions',
        'set "KAANLOG=%WinDir%\Setup\Scripts\KaanUtil-SetupComplete.log"',
        'echo [%DATE% %TIME%] KaanUtil SetupComplete basladi>>"%KAANLOG%"',
        '',
        'rem Windows PowerShell 5.1 AllUsersAllHosts profili',
        'if exist "%WinDir%\Setup\Scripts\KaanProfile.ps1" (',
        '    copy /y "%WinDir%\Setup\Scripts\KaanProfile.ps1" "%WinDir%\System32\WindowsPowerShell\v1.0\profile.ps1" >>"%KAANLOG%" 2>&1',
        '    echo [%DATE% %TIME%] Windows PowerShell 5.1 profili kuruldu>>"%KAANLOG%"',
        ')',
        '',
        'rem PowerShell 7 AllUsersAllHosts profili - yalniz kuruluysa',
        'if exist "%ProgramFiles%\PowerShell\7" (',
        '    if exist "%WinDir%\Setup\Scripts\KaanProfile.ps1" (',
        '        copy /y "%WinDir%\Setup\Scripts\KaanProfile.ps1" "%ProgramFiles%\PowerShell\7\profile.ps1" >>"%KAANLOG%" 2>&1',
        '        echo [%DATE% %TIME%] PowerShell 7 profili kuruldu>>"%KAANLOG%"',
        '    )',
        ')',
        '',
        'rem Duvar kagidini makine genelinde kalici bir konuma tasi',
        'if exist "%WinDir%\Setup\Scripts\KaanWallpaper.jpg" (',
        '    if not exist "%ProgramData%\KaanUtil\Assets" md "%ProgramData%\KaanUtil\Assets" >>"%KAANLOG%" 2>&1',
        '    copy /y "%WinDir%\Setup\Scripts\KaanWallpaper.jpg" "%ProgramData%\KaanUtil\Assets\wallpaper.jpg" >>"%KAANLOG%" 2>&1',
        '    echo [%DATE% %TIME%] Duvar kagidi makine genelinde yerlestirildi>>"%KAANLOG%"',
        ')',
        '',
        'echo [%DATE% %TIME%] KaanUtil SetupComplete bitti>>"%KAANLOG%"',
        'endlocal',
        'exit /b 0'
    )
    # cmd.exe toplu is dosyalarini bayt bayt okur; ASCII + CRLF sart.
    $setupCompleteText = ($setupCompleteLines -join "`r`n") + "`r`n"
    [System.IO.File]::WriteAllText((Join-Path $oemScripts 'SetupComplete.cmd'), $setupCompleteText, [System.Text.ASCIIEncoding]::new())
    $staged.Add('SetupComplete.cmd')

    # ---------- 5. Kaan-FirstLogon.ps1 (KULLANICI baglami) ----------
    $firstLogonScript = @'
$ErrorActionPreference = 'Continue'
$logPath = 'C:\Windows\Setup\Scripts\KaanUtil-FirstLogon.log'
Start-Transcript -Path $logPath -Append -ErrorAction SilentlyContinue

# winget SYSTEM baglaminda calismaz; bu betik ILK KULLANICI OTURUMUNDA kosar.
$manifest = 'C:\Windows\Setup\Scripts\KaanApps.json'
if (Test-Path -LiteralPath $manifest) {
    $winget = (Get-Command winget.exe -ErrorAction SilentlyContinue)
    # App Installer ilk oturumda kaydini tamamlamamis olabilir; kisa sure beklenir.
    if (-not $winget) {
        for ($i = 0; $i -lt 12 -and -not $winget; $i++) {
            Start-Sleep -Seconds 10
            $winget = (Get-Command winget.exe -ErrorAction SilentlyContinue)
        }
    }
    if ($winget) {
        Write-Host 'KaanUtil: winget import baslatiliyor...'
        & $winget.Source import --import-file $manifest --accept-package-agreements --accept-source-agreements --disable-interactivity --ignore-unavailable --ignore-versions
        Write-Host "KaanUtil: winget import tamamlandi (cikis kodu: $LASTEXITCODE)."
    } else {
        Write-Warning 'KaanUtil: winget iki dakika icinde kullanilabilir olmadi; uygulama kurulumu atlandi.'
    }
}

# Duvar kagidi: YALNIZCA ISO'ya onceden yerlestirilen kopya uygulanir.
# Onceki surum burada sabit bir Google Drive kimliginden ucuncu taraf marka
# gorseli indiriyordu; hicbir ozet dogrulamasi yoktu ve o ISO ile kurulan HER
# makineye uygulaniyordu. Indirme TAMAMEN kaldirildi: dosya yoksa adim atlanir.
$wallpaper = 'C:\ProgramData\KaanUtil\Assets\wallpaper.jpg'
if (-not (Test-Path -LiteralPath $wallpaper)) {
    Write-Host 'KaanUtil: duvar kagidi bulunamadi, adim atlandi (ISO icine kendi gorselinizi koyabilirsiniz).'
}
if (Test-Path -LiteralPath $wallpaper) {
    try {
        if (-not ('KaanWallpaperNative' -as [type])) {
            Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class KaanWallpaperNative {
    [DllImport("user32.dll", CharSet = CharSet.Auto, SetLastError = true)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
    public static bool Apply(string path) { return SystemParametersInfo(0x0014, 0, path, 0x01 | 0x02) != 0; }
}
"@ -ErrorAction Stop
        }
        Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name 'WallpaperStyle' -Value '10' -Type String -Force
        Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name 'TileWallpaper' -Value '0' -Type String -Force
        Set-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name 'Wallpaper' -Value $wallpaper -Type String -Force
        [void][KaanWallpaperNative]::Apply($wallpaper)
        Write-Host 'KaanUtil: duvar kagidi uygulandi.'
    } catch {
        Write-Warning "KaanUtil: duvar kagidi uygulanamadi: $($_.Exception.Message)"
    }
}

Stop-Transcript -ErrorAction SilentlyContinue
'@

    # sg:File girdisi olarak eklenir; Add-WinUtilISOSetupScriptFallback bunu
    # $OEM$ agacina yazar ve autounattend zincirine dahil eder.
    $xmlDoc = [xml]::new()
    $xmlDoc.PreserveWhitespace = $true
    $xmlDoc.LoadXml($XmlContent)
    $nsMgr = New-Object System.Xml.XmlNamespaceManager($xmlDoc.NameTable)
    $nsMgr.AddNamespace('u', 'urn:schemas-microsoft-com:unattend')
    $nsMgr.AddNamespace('sg', 'https://schneegans.de/windows/unattend-generator/')

    $extensions = $xmlDoc.SelectSingleNode('//sg:Extensions', $nsMgr)
    if (-not $extensions) {
        & $Logger "Uyari: autounattend.xml icinde sg:Extensions blogu yok; ilk oturum betigi eklenemedi."
    } else {
        foreach ($existing in @($xmlDoc.SelectNodes("//sg:File[@path='C:\Windows\Setup\Scripts\Kaan-FirstLogon.ps1']", $nsMgr))) {
            [void]$existing.ParentNode.RemoveChild($existing)
        }
        $fileNode = $xmlDoc.CreateElement('File', $extensions.NamespaceURI)
        $fileNode.SetAttribute('path', 'C:\Windows\Setup\Scripts\Kaan-FirstLogon.ps1')
        $fileNode.InnerText = $firstLogonScript
        [void]$extensions.AppendChild($fileNode)

        # FirstLogonCommands zincirine ekle. Mevcut WinUtil betigi zaten basa
        # ekleniyor; Kaan betigi ONDAN SONRA kosar (debloat once, kurulum sonra).
        $firstLogonFile = $xmlDoc.SelectSingleNode("//sg:File[@path='C:\Windows\Setup\Scripts\FirstLogon.ps1']", $nsMgr)
        if ($firstLogonFile) {
            $firstLogonFile.InnerText = "$($firstLogonFile.InnerText.TrimEnd())`r`n`r`n& 'C:\Windows\Setup\Scripts\Kaan-FirstLogon.ps1';`r`n"
            $staged.Add('Kaan-FirstLogon.ps1')
        } else {
            & $Logger "Uyari: FirstLogon.ps1 girdisi bulunamadi; Kaan-FirstLogon.ps1 zincire baglanamadi."
        }
    }

    & $Logger "KaanUtil ISO yuku yerlestirildi ($($staged.Count) dosya): $($staged -join ', ')"
    return $xmlDoc.OuterXml
}