function Get-KaanAtlasInstallationStatus {
    <#
    .SYNOPSIS
        Sistemde kurulu bir AtlasOS (%windir%\AtlasDesktop) kurulumunu tespit eder ve
        cakisan KaanUtil tweak anahtarlarini bildirir.
    #>
    [CmdletBinding()]
    param(
        [string]$WindowsDirectory = $env:SystemRoot
    )

    $atlasDesktop = if (-not [string]::IsNullOrWhiteSpace($WindowsDirectory)) { Join-Path $WindowsDirectory 'AtlasDesktop' } else { '' }
    $isInstalled = (-not [string]::IsNullOrWhiteSpace($atlasDesktop)) -and (Test-Path -LiteralPath $atlasDesktop -PathType Container)
    $version = $null
    if ($isInstalled) {
        try {
            $regVer = (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\AtlasOS' -Name 'Version' -ErrorAction SilentlyContinue).Version
            if (-not [string]::IsNullOrWhiteSpace([string]$regVer)) {
                $version = [string]$regVer
            } else {
                $version = 'Tespit Edildi'
            }
        } catch {
            $version = 'Tespit Edildi'
        }
    }

    $conflictingKeys = @()
    if ($isInstalled) {
        $cfg = if (Get-Command -Name 'Get-KaanAtlasProfileConfig' -ErrorAction SilentlyContinue) { Get-KaanAtlasProfileConfig } else { $null }
        if ($null -ne $cfg -and $cfg.ConflictingKaanTweakKeys) {
            $conflictingKeys = @($cfg.ConflictingKaanTweakKeys)
        } else {
            $conflictingKeys = @('WPFTweaksServices', 'WPFTweaksDisableCpuParking', 'WPFTweaksOptimizeTimerBcd', 'WPFTweaksMmcssGameTuning', 'WPFTweaksTelemetry')
        }
    }

    return [pscustomobject]@{
        IsInstalled       = $isInstalled
        Version           = $version
        AtlasDesktopPath  = $atlasDesktop
        ConflictingTweaks = $conflictingKeys
        BadgeText         = if ($isInstalled) {
            if ($version -and $version -ne 'Tespit Edildi') { "AtlasOS Kurulu (v$version)" } else { "AtlasOS Kurulu" }
        } else {
            "AtlasOS Kurulu Degil"
        }
    }
}

function Test-KaanAtlasPrerequisites {
    <#
    .SYNOPSIS
        AtlasOS v0.6.2+ package/atlas.json on kosullarini denetler:
          - supportedBuilds: Win11 25H2 (26200+), 26H2 (26300+)
          - plugged-in: Dizustunde AC adaptor takili olmali
          - no-third-party-antivirus: 3. parti antivirüs uyarisi
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API name required by AtlasOS integration contract.')]
    [CmdletBinding()]
    param(
        [int]$OsBuild = 0,
        [Nullable[bool]]$IsMobile = $null,
        [Nullable[bool]]$OnAcPower = $null,
        [string[]]$ThirdPartyAv = $null
    )

    $supportedBuilds = @(26200, 26300)
    $build = if ($OsBuild -gt 0) {
        $OsBuild
    } else {
        $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
        if ($cv -and $cv.PSObject.Properties['CurrentBuildNumber'] -and $cv.CurrentBuildNumber) { [int]$cv.CurrentBuildNumber } else { [Environment]::OSVersion.Version.Build }
    }
    $buildSupported = ($build -ge 26200)

    $laptop = if ($null -ne $IsMobile) {
        [bool]$IsMobile
    } elseif (Get-Command -Name 'Test-KaanIsMobileChassis' -ErrorAction SilentlyContinue) {
        [bool](Test-KaanIsMobileChassis)
    } else {
        $false
    }

    $pluggedIn = if ($null -ne $OnAcPower) {
        [bool]$OnAcPower
    } elseif (-not $laptop) {
        $true
    } else {
        try {
            $bat = Get-CimInstance -ClassName 'Win32_Battery' -ErrorAction Stop | Select-Object -First 1
            if ($null -eq $bat) { $true } else { [int]$bat.BatteryStatus -in @(2, 6, 7, 8, 9) }
        } catch {
            $false
        }
    }

    $avProducts = @()
    if ($null -ne $ThirdPartyAv) {
        $avProducts = @($ThirdPartyAv | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    } else {
        try {
            $rxDefender = [regex]::new('Windows Defender|Microsoft Defender', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
            $avProducts = @(Get-CimInstance -Namespace 'ROOT\SecurityCenter2' -ClassName 'AntiVirusProduct' -ErrorAction SilentlyContinue |
                Where-Object { [string]$_.displayName -and -not $rxDefender.IsMatch([string]$_.displayName) } |
                ForEach-Object { [string]$_.displayName })
        } catch {
            $avProducts = @()
        }
    }

    $issues = [System.Collections.Generic.List[string]]::new()
    if (-not $buildSupported) {
        $issues.Add("Desteklenmeyen Windows derlemesi ($build). AtlasOS v0.6.2+ icin Windows 11 25H2 (26200) veya 26H2 (26300) gerekir.")
    }
    if ($laptop -and -not $pluggedIn) {
        $issues.Add("Dizustu bilgisayar pilde calisiyor. Resmi AtlasOS kurulumu icin AC adaptoru takin (plugged-in).")
    }
    if ($avProducts.Count -gt 0) {
        $issues.Add("Ucuncu parti antivirus algilandi: $($avProducts -join ', '). Kurulum oncesi devre disi birakin veya kaldirin.")
    }

    $cfg = if (Get-Command -Name 'Get-KaanAtlasProfileConfig' -ErrorAction SilentlyContinue) { Get-KaanAtlasProfileConfig } else { $null }
    $choicesSummary = if ($cfg -and $cfg.OfficialChoicesSummaryTr) { @($cfg.OfficialChoicesSummaryTr) } else { @() }

    return [pscustomobject]@{
        Passed              = ($issues.Count -eq 0)
        Build               = $build
        SupportedBuilds     = $supportedBuilds
        BuildSupported      = $buildSupported
        IsLaptop            = $laptop
        PluggedIn           = $pluggedIn
        ThirdPartyAntivirus = $avProducts
        RestorePointReady   = [bool](Get-Command -Name 'Invoke-KaanRestorePoint' -ErrorAction SilentlyContinue)
        Issues              = $issues.ToArray()
        ChoicesSummary      = $choicesSummary
    }
}

function Get-KaanAtlasReleaseInfo {
    <#
    .SYNOPSIS
        Resmi Atlas-OS/Atlas GitHub Releases API'sinden AtlasManager.exe, .atlaspkg ve SHA256SUMS.txt bilgilerini alir.
    #>
    [CmdletBinding()]
    param()

    $syncRef = if (Test-Path -LiteralPath 'variable:sync') { $sync } else { $null }
    if ($null -ne $syncRef -and $syncRef.Offline -eq $true) {
        Write-KaanUiLog -Level 'WARN' -Component 'AtlasManager' -Message 'Cevrimdisi kip: AtlasOS GitHub Release sorgusu atlandi.'
        return $null
    }

    try {
        if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
            Set-KaanTlsSecurityProtocol
        }
        $rel = Invoke-RestMethod -Uri 'https://api.github.com/repos/Atlas-OS/Atlas/releases/latest' -TimeoutSec 20 -UserAgent 'KaanUtil' -ErrorAction Stop
        $mgrAsset = @($rel.assets | Where-Object { $_.name -ieq 'AtlasManager.exe' }) | Select-Object -First 1
        $pkgAsset = @($rel.assets | Where-Object { $_.name -like '*.atlaspkg' }) | Select-Object -First 1
        $shaAsset = @($rel.assets | Where-Object { $_.name -ieq 'SHA256SUMS.txt' }) | Select-Object -First 1
        if ($null -eq $mgrAsset -or $null -eq $pkgAsset -or $null -eq $shaAsset) {
            throw 'Atlas release icinde beklenen dosyalar (AtlasManager.exe / .atlaspkg / SHA256SUMS.txt) eksik.'
        }
        $allowedHosts = @('github.com', 'objects.githubusercontent.com', 'release-assets.githubusercontent.com')
        foreach ($assetUrl in @([string]$mgrAsset.browser_download_url, [string]$pkgAsset.browser_download_url, [string]$shaAsset.browser_download_url)) {
            $u = $null
            if (-not [Uri]::TryCreate($assetUrl, [UriKind]::Absolute, [ref]$u) -or $u.Scheme -cne 'https' -or ($allowedHosts -notcontains $u.Host.ToLowerInvariant())) {
                throw "Atlas release URL guvenli GitHub alan adi degil: $assetUrl"
            }
        }

        $shaRaw = (Invoke-WebRequest -Uri $shaAsset.browser_download_url -UseBasicParsing -TimeoutSec 20 -ErrorAction Stop).Content
        if ($shaRaw -is [byte[]]) { $shaRaw = [Text.Encoding]::UTF8.GetString($shaRaw) }
        $hashes = @{}
        foreach ($line in ($shaRaw -split "`r?`n")) {
            if ($line -cmatch '^([0-9a-fA-F]{64})\s+\*?(\S+)\s*$') {
                $hashes[$Matches[2]] = $Matches[1].ToUpperInvariant()
            }
        }

        return [pscustomobject]@{
            Tag            = [string]$rel.tag_name
            ManagerName    = [string]$mgrAsset.name
            ManagerUrl     = [string]$mgrAsset.browser_download_url
            ManagerSha256  = $hashes[[string]$mgrAsset.name]
            PackageName    = [string]$pkgAsset.name
            PackageUrl     = [string]$pkgAsset.browser_download_url
            PackageSha256  = $hashes[[string]$pkgAsset.name]
            ChecksumUrl    = [string]$shaAsset.browser_download_url
        }
    } catch {
        Write-KaanUiLog -Level 'ERROR' -Component 'AtlasManager' -Message "AtlasOS surum bilgisi alinamadi: $($_.Exception.Message)"
        return $null
    }
}

function Invoke-KaanAtlasManager {
    <#
    .SYNOPSIS
        Katman B: Resmi AtlasOS Manager ve .atlaspkg paketini on kosul + yedek + SHA-256 dogrulamasiyla hazirlar ve baslatir.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([pscustomobject])]
    param(
        [string]$InstallDir = "$env:ProgramData\KaanToolbox\AtlasOS",
        [switch]$DryRun,
        [int]$OsBuild = 0,
        [Nullable[bool]]$IsMobile = $null,
        [Nullable[bool]]$OnAcPower = $null,
        [string[]]$ThirdPartyAv = $null
    )

    $syncRef = if (Test-Path -LiteralPath 'variable:sync') { $sync } else { $null }
    $isDryRun = $DryRun -or ($null -ne $syncRef -and $syncRef.DryRun -eq $true)
    $prereq = Test-KaanAtlasPrerequisites -OsBuild $OsBuild -IsMobile $IsMobile -OnAcPower $OnAcPower -ThirdPartyAv $ThirdPartyAv
    if (-not $prereq.Passed) {
        foreach ($iss in $prereq.Issues) {
            Write-KaanUiLog -Level 'WARN' -Component 'AtlasManager' -Message $iss
        }
        return [pscustomobject]@{
            Success       = $false
            DryRun        = [bool]$isDryRun
            Prerequisites = $prereq
            Message       = ($prereq.Issues -join ' ')
        }
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level 'INFO' -Component 'AtlasManager' -Message "[DryRun] On kosullar gecti (Build=$($prereq.Build)). Geri yukleme noktasi + snapshot alinacak, resmi AtlasManager.exe + .atlaspkg indirilecek ve SHA-256 dogrulanacak."
        return [pscustomobject]@{
            Success        = $true
            DryRun         = $true
            Prerequisites  = $prereq
            ChoicesSummary = $prereq.ChoicesSummary
            Message        = '[DryRun] Resmi AtlasOS Manager baslatma plani dogrulandi.'
        }
    }

    if (-not $PSCmdlet.ShouldProcess('AtlasOS Manager', 'Yedek al, SHA-256 dogrula ve resmi kurulumu baslat')) {
        return [pscustomobject]@{ Success = $false; DryRun = $false; Prerequisites = $prereq; Message = 'Kullanici iptal etti.' }
    }

    $release = Get-KaanAtlasReleaseInfo
    if ($null -eq $release -or [string]::IsNullOrWhiteSpace($release.ManagerSha256) -or [string]::IsNullOrWhiteSpace($release.PackageSha256)) {
        return [pscustomobject]@{ Success = $false; DryRun = $false; Prerequisites = $prereq; Message = 'AtlasOS surum/SHA-256 bilgileri dogrulanamadi; islem iptal edildi.' }
    }

    # Zorunlu yedekleme kapisi
    $rpOk = $false
    $snapOk = $false
    try {
        if (Get-Command -Name 'Invoke-KaanRestorePoint' -ErrorAction SilentlyContinue) {
            $rpRes = Invoke-KaanRestorePoint -Description 'KaanUtil_PreAtlasOS_Full' -DryRun:$false
            $rpOk = ($rpRes -eq $true) -or ($null -ne $rpRes -and $null -ne $rpRes.PSObject.Properties['Success'] -and $rpRes.Success -eq $true)
        }
    } catch {
        Write-KaanUiLog -Level 'WARN' -Component 'AtlasManager' -Message "Sistem Geri Yukleme Noktasi olusturulamadi: $($_.Exception.Message)"
        $rpOk = $false
    }
    try {
        if (Get-Command -Name 'Invoke-KaanStateSnapshot' -ErrorAction SilentlyContinue) {
            $snapRes = Invoke-KaanStateSnapshot
            $snapOk = ($snapRes -eq $true) -or ($null -ne $snapRes -and $null -ne $snapRes.PSObject.Properties['Success'] -and $snapRes.Success -eq $true)
        }
    } catch {
        Write-KaanUiLog -Level 'WARN' -Component 'AtlasManager' -Message "KaanUtil Snapshot olusturulamadi: $($_.Exception.Message)"
        $snapOk = $false
    }
    if (-not $rpOk -and -not $snapOk) {
        Write-KaanUiLog -Level 'ERROR' -Component 'AtlasManager' -Message 'Sistem Geri Yukleme Noktasi ve KaanUtil Snapshot alinamadi; resmi AtlasOS kurulumu guvenlik nedeniyle iptal edildi.'
        return [pscustomobject]@{ Success = $false; DryRun = $false; Prerequisites = $prereq; Message = 'Zorunlu yedekleme kapisi basarisiz oldu.' }
    }

    if (-not (Set-KaanSecureDirectory -Path $InstallDir -Component 'AtlasManager')) {
        return [pscustomobject]@{ Success = $false; DryRun = $false; Prerequisites = $prereq; Message = "Kurulum dizini guvenli hale getirilemedi: $InstallDir" }
    }

    $mgrPath = Join-Path $InstallDir $release.ManagerName
    $pkgPath = Join-Path $InstallDir $release.PackageName
    try {
        $prevProg = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        try {
            Invoke-WebRequest -Uri $release.ManagerUrl -OutFile $mgrPath -UseBasicParsing -TimeoutSec 180 -ErrorAction Stop
            Invoke-WebRequest -Uri $release.PackageUrl -OutFile $pkgPath -UseBasicParsing -TimeoutSec 180 -ErrorAction Stop
        } finally {
            $ProgressPreference = $prevProg
        }

        $actualMgr = (Get-FileHash -LiteralPath $mgrPath -Algorithm SHA256).Hash.ToUpperInvariant()
        $actualPkg = (Get-FileHash -LiteralPath $pkgPath -Algorithm SHA256).Hash.ToUpperInvariant()
        if ($actualMgr -ne $release.ManagerSha256 -or $actualPkg -ne $release.PackageSha256) {
            Remove-Item -LiteralPath $mgrPath, $pkgPath -Force -ErrorAction SilentlyContinue
            throw 'AtlasManager.exe veya .atlaspkg SHA-256 dogrulamasi BASARISIZ!'
        }

        Start-Process -FilePath $mgrPath -WorkingDirectory $InstallDir -ErrorAction Stop | Out-Null
        return [pscustomobject]@{
            Success        = $true
            DryRun         = $false
            Tag            = $release.Tag
            ManagerPath    = $mgrPath
            PackagePath    = $pkgPath
            Prerequisites  = $prereq
            ChoicesSummary = $prereq.ChoicesSummary
            Message        = "Resmi AtlasOS Manager v$($release.Tag) SHA-256 dogrulandi ve baslatildi."
        }
    } catch {
        Remove-Item -LiteralPath $mgrPath, $pkgPath -Force -ErrorAction SilentlyContinue
        Write-KaanUiLog -Level 'ERROR' -Component 'AtlasManager' -Message "AtlasOS hazirlama hatasi: $($_.Exception.Message)"
        return [pscustomobject]@{ Success = $false; DryRun = $false; Prerequisites = $prereq; Message = $_.Exception.Message }
    }
}
