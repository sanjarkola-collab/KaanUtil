function Get-KaanPackageCacheRoot {
    <#
    .SYNOPSIS
        Indirilen yukleyicilerin tutuldugu onbellek dizinini dondurur.
    .DESCRIPTION
        Yonetici olarak calisan winget buradaki manifest ve yukleyicilerden kurar
        ('winget install --manifest'). %LOCALAPPDATA% altinda kullanicinin yukseltilmemis
        surecleri bunlari degistirebilirdi; dizin artik yalniz SYSTEM ve Administrators'in
        yazabildigi %ProgramData%\KaanToolbox\PackageCache. Sertlestirilemezse $null doner ve
        onbellek kullanilmaz.
    #>
    [CmdletBinding()]
    param()

    return (Get-KaanSecureStagingDirectory -Name 'PackageCache' -Component "PackageCache")
}


function Test-KaanWingetDownloadSupport {
    <#
    .SYNOPSIS
        Kurulu winget surumunun "download" komutunu destekleyip desteklemedigini olcer.
    .DESCRIPTION
        'winget download' 1.6 ile geldi. Desteklenmiyorsa paralel onbellek yolu
        TAMAMEN atlanir ve klasik sirali kurulum kullanilir - yani ozellik
        eski winget'lerde sessizce bozulmaz.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([Parameter(Mandatory = $true)][string]$WingetPath)

    try {
        $null = & $WingetPath download --help 2>&1
        return ($LASTEXITCODE -eq 0)
    } catch {
        Write-WinUtilLog -Level "DEBUG" -Component "Cache" -Message "winget download destegi olculemedi: $($_.Exception.Message)"
        return $false
    }
}


function Test-KaanWingetLocalManifestEnabled {
    <#
    .SYNOPSIS
        'winget install --manifest' yonetici ayarinin ACIK olup olmadigini olcer.
    .DESCRIPTION
        Onbellekten kurulum TAMAMEN '--manifest' secenegine dayanir; bu secenek
        'LocalManifestFiles' yonetici ayarina baglidir ve VARSAYILAN OLARAK
        KAPALIDIR. Bu makinede olculdu (winget v1.29.290):

          winget settings export -> adminSettings.LocalManifestFiles = false
          winget install --manifest <dizin>
            -> cikis kodu -1978335230
            -> "This feature needs to be enabled by administrators. To enable it,
                run 'winget settings --enable LocalManifestFiles' as administrator."

        Yani varsayilan bir Windows'ta onbellek HICBIR ZAMAN isabet etmiyordu.
        Paketler yine kuruluyordu (Invoke-WPFInstall.ps1 basarisiz onbellek
        kurulumunda klasik yola dusuyor) ama her paket IKI KEZ indiriliyor,
        her paket icin bir WARN yaziliyor ve kullaniciya "paralel onbellek
        hatti" calisiyormus gibi gosteriliyordu.

        Ayar KULLANICI ADINA ACILMAZ: 'winget settings --enable' yonetici
        yetkisi ister ve winget'in guvenlik durumunu degistirir. Dogru davranis,
        durumu olcup onbellek yolunu ATLAMAK ve nedenini durustce bildirmektir.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([Parameter(Mandatory = $true)][string]$WingetPath)

    try {
        $raw = & $WingetPath settings export 2>&1 | Out-String
        if ([string]::IsNullOrWhiteSpace($raw)) { return $false }
        $parsed = $raw | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $parsed.adminSettings) { return $false }
        return ([bool]$parsed.adminSettings.LocalManifestFiles)
    } catch {
        Write-WinUtilLog -Level "DEBUG" -Component "Cache" -Message "LocalManifestFiles durumu okunamadi: $($_.Exception.Message)"
        return $false
    }
}


function Invoke-KaanParallelPackageDownload {
    <#
    .SYNOPSIS
        Secilen winget paketlerinin yukleyicilerini PARALEL indirir.
    .DESCRIPTION
        YENILIK 2 - Paralel Onbellek Hatti.

        Windows Installer ayni anda iki kuruluma izin vermez (Error 1618:
        "Another installation is already in progress"). Bu yuzden KURULUM sirali
        olmak zorundadir - ancak INDIRME olmak zorunda degildir.

        Bu fonksiyon yukleyicileri es zamanli olarak diske ceker; cagiran taraf
        sonra bunlari teker teker kurar. Toplam sure, en yavas indirmenin suresi
        arti kurulum sureleri kadar olur; onceki "indir-kur-indir-kur" dizisi ise
        bunlarin TOPLAMIYDI.

        Indirilemeyen paket HATA DEGILDIR: o paket klasik "winget install"
        yoluna dusmek uzere Fallback listesinde dondurulur. msstore kaynakli
        paketler indirilemez ve dogrudan fallback'e alinir.
    .OUTPUTS
        [pscustomobject] Cached (manifest dizinleri) ve Fallback (paket id) listeleri.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][string[]]$Programs,
        [ValidateRange(1, 16)][int]$ThrottleLimit = 4,
        [ValidateRange(30, 3600)][int]$TimeoutSeconds = 600
    )

    $result = [pscustomobject]@{ Cached = @(); Fallback = @() }
    if (@($Programs).Count -eq 0) { return $result }

    $wingetPath = Get-KaanTrustedWingetPath
    if (-not $wingetPath) {
        Write-WinUtilLog -Level "WARN" -Component "Cache" -Message "Guvenilir winget bulunamadi; paralel indirme atlandi."
        $result.Fallback = @($Programs)
        return $result
    }

    if (-not (Test-KaanWingetDownloadSupport -WingetPath $wingetPath)) {
        Write-WinUtilLog -Component "Cache" -Message "Kurulu winget 'download' komutunu desteklemiyor; klasik sirali kurulum kullanilacak."
        $result.Fallback = @($Programs)
        return $result
    }

    # INDIRMEK YETMEZ - KURMAK DA GEREKIR.
    # 'winget download' calissa bile onbellekten kurulum '--manifest' ister ve o
    # secenek 'LocalManifestFiles' KAPALIYKEN reddedilir (varsayilan durum).
    # Bu denetim olmadan her paket once onbellege indiriliyor, sonra kurulum
    # reddediliyor ve klasik yol AYNI PAKETI TEKRAR indiriyordu: iki kat
    # indirme trafigi ve paket basina bir WARN.
    if (-not (Test-KaanWingetLocalManifestEnabled -WingetPath $wingetPath)) {
        Write-WinUtilLog -Component "Cache" -Message "winget 'LocalManifestFiles' ayari kapali; onbellekten kurulum MUMKUN DEGIL, paralel indirme atlandi (cift indirme onlendi). Acmak icin yonetici olarak: winget settings --enable LocalManifestFiles"
        $result.Fallback = @($Programs)
        return $result
    }

    # msstore paketleri indirilemez; dogrudan klasik yola.
    $downloadable = @($Programs | Where-Object { -not $_.StartsWith("msstore:", [System.StringComparison]::OrdinalIgnoreCase) })
    $storeOnly = @($Programs | Where-Object { $_.StartsWith("msstore:", [System.StringComparison]::OrdinalIgnoreCase) })
    if (@($downloadable).Count -eq 0) {
        $result.Fallback = @($Programs)
        return $result
    }

    $cacheRoot = Get-KaanPackageCacheRoot
    if ([string]::IsNullOrWhiteSpace($cacheRoot)) {
        # No safe cache: every package takes the normal winget install
        $result.Fallback = @($Programs)
        return $result
    }
    $state =[Hashtable]::Synchronized(@{ Done = 0; Total = @($downloadable).Count; Cancel = $false })
    $pool = [RunspaceFactory]::CreateRunspacePool(1, [Math]::Min($ThrottleLimit, @($downloadable).Count))
    $pool.Open()

    $jobs = New-Object System.Collections.Generic.List[object]
    $downloadScript = {
        param($WingetPath, $Program, $Target, $ArgumentLine, $State)

        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture

        $target = $Target
        $ok = $false
        $message = ""
        try {
            # Zaman asimi bildirildiyse (kuyrukta bekleyen is) winget hic baslatilmaz.
            if ($State.Cancel) { throw "zaman asimi; indirme baslatilmadi" }
            if (-not (Test-Path -LiteralPath $target -PathType Container)) {
                New-Item -Path $target -ItemType Directory -Force | Out-Null
            } else {
                Get-ChildItem -LiteralPath $target -Filter '*.yaml' -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
            }
            $process = $null
            try {
                $process = Start-Process -FilePath $WingetPath -ArgumentList $ArgumentLine -NoNewWindow -PassThru
                # PS 5.1: -Wait olmadan Handle okunmazsa ExitCode cikista bos kalabilir.
                $null = $process.Handle
                $cancelled = $false
                while (-not $process.WaitForExit(250)) {
                    if ($State.Cancel) {
                        $cancelled = $true
                        try { $process.Kill() } catch { $message = "winget sonlandirilamadi: $($_.Exception.Message)" }
                        $null = $process.WaitForExit(5000)
                        break
                    }
                }
                if ($cancelled) {
                    if (-not $message) { $message = "zaman asimi; winget sonlandirildi" }
                } else {
                    # Manifest yoksa indirme eksiktir; "cikis kodu 0" tek basina yeterli degil.
                    $hasManifest = @(Get-ChildItem -LiteralPath $target -Filter *.yaml -File -ErrorAction SilentlyContinue).Count -gt 0
                    $ok = ($process.ExitCode -eq 0 -and $hasManifest)
                    if (-not $ok) { $message = "cikis kodu $($process.ExitCode), manifest=$hasManifest" }
                }
            } finally {
                if ($process -is [System.IDisposable]) { $process.Dispose() }
            }
        } catch {
            $message = $_.Exception.Message
        } finally {
            [System.Threading.Monitor]::Enter($State.SyncRoot)
            try {
                $State.Done = [int]$State.Done + 1
            } finally {
                [System.Threading.Monitor]::Exit($State.SyncRoot)
            }
        }

        [pscustomobject]@{ Program = $Program; Success = $ok; Path = $target; Message = $message }
    }

    Write-WinUtilLog -Component "Cache" -Message "$(@($downloadable).Count) paket paralel indiriliyor (es zamanli: $ThrottleLimit)."

    $cached = New-Object System.Collections.Generic.List[object]
    $fallback = New-Object System.Collections.Generic.List[string]
    foreach ($item in $storeOnly) { $fallback.Add([string]$item) }

    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    $lastReported = -1
    try {
        # Kuyruga alma da try icinde: kurulumda bir hata (ornegin BeginInvoke) acilmis havuzu ve
        # baslatilmis akislari finally disinda birakiyordu
        foreach ($program in $downloadable) {
            # Paket kimligi dosya adi olarak guvenli degildir (nokta, tire, bazen slash).
            $target = Join-Path $cacheRoot ($program -creplace '[^A-Za-z0-9\.\-_]', '_')
            # Start-Process (5.1) dizi ogelerini tirnaksiz birlestirir: bosluklu bir kullanici
            # profili (C:\Users\John Doe\...) --download-directory'yi parcalar, her indirme
            # basarisiz olup sessizce klasik yola dusuyordu. Satir burada (yardimcinin gorundugu
            # kapsamda) kurulur; havuz runspace'i repo fonksiyonlarini bilmez.
            $argumentLine = ConvertTo-KaanProcessArgumentString -Argument @(
                "download", "--id", $program, "--exact",
                "--download-directory", $target,
                "--accept-package-agreements", "--accept-source-agreements",
                "--disable-interactivity", "--source", "winget"
            )
            $ps = [powershell]::Create()
            $ps.RunspacePool = $pool
            [void]$ps.AddScript($downloadScript)
            [void]$ps.AddArgument($wingetPath)
            [void]$ps.AddArgument($program)
            [void]$ps.AddArgument($target)
            [void]$ps.AddArgument($argumentLine)
            [void]$ps.AddArgument($state)
            $jobs.Add([pscustomobject]@{ Shell = $ps; Handle = $ps.BeginInvoke(); Program = $program })
        }
        while ($jobs | Where-Object { -not $_.Handle.IsCompleted }) {
            if ([DateTime]::UtcNow -gt $deadline) {
                Write-WinUtilLog -Level "WARN" -Component "Cache" -Message "Paralel indirme $TimeoutSeconds saniyede tamamlanmadi; kalanlar klasik yola alinacak."
                # Is parcaciklari kendi winget surecini oldurur; fallback kurulumlar baslamadan once
                # (kisa bir sureyle) bitmelerini bekle ki yetim indirme kalmasin.
                $state.Cancel = $true
                $graceEnd = [DateTime]::UtcNow.AddSeconds(15)
                while (($jobs | Where-Object { -not $_.Handle.IsCompleted }) -and [DateTime]::UtcNow -lt $graceEnd) {
                    Start-Sleep -Milliseconds 100
                }
                break
            }
            if ($state.Done -ne $lastReported) {
                $lastReported = $state.Done
                $percent = [int](($state.Done / [Math]::Max($state.Total, 1)) * 100)
                # The job layer's reporter; the old Set-WinUtilTweaksProgressIndicator no longer
                # exists, and calling it threw on the first report and ended the whole download
                Step-WinUtilJob -Status "Yukleyiciler indiriliyor ($($state.Done)/$($state.Total))" -Percent $percent
            }
            Start-Sleep -Milliseconds 250
        }

        foreach ($job in $jobs) {
            $outcome = $null
            try {
                if ($job.Handle.IsCompleted) {
                    $outcome = @($job.Shell.EndInvoke($job.Handle)) | Select-Object -Last 1
                } else {
                    $job.Shell.Stop()
                }
            } catch {
                Write-WinUtilLog -Level "WARN" -Component "Cache" -Message "Indirme sonucu okunamadi ($($job.Program)): $($_.Exception.Message)"
            }

            if ($null -ne $outcome -and $outcome.Success) {
                $cached.Add($outcome)
            } else {
                $reason = if ($null -ne $outcome) { $outcome.Message } else { "zaman asimi veya iptal" }
                Write-WinUtilLog -Level "WARN" -Component "Cache" -Message "Onbellege alinamadi ($($job.Program)): $reason - klasik kuruluma dusuluyor."
                $fallback.Add([string]$job.Program)
            }
        }
    } finally {
        # Normal yolda isler bitmistir ve bunun etkisi yoktur. Hata ya da Ctrl+C ile cikista calisan isler kendi
        # winget surecini sonlandirsin diye isaret verilip kisaca beklenir: yoksa Dispose is parcacigini durdurur,
        # winget arka planda indirmeye devam ederdi (Sonnet incelemesinde bulundu)
        $state.Cancel = $true
        $graceEnd = [DateTime]::UtcNow.AddSeconds(6)
        while (($jobs | Where-Object { -not $_.Handle.IsCompleted }) -and [DateTime]::UtcNow -lt $graceEnd) {
            Start-Sleep -Milliseconds 100
        }
        foreach ($job in $jobs) {
            try {
                if ($null -ne $job.Handle -and $null -ne $job.Handle.AsyncWaitHandle) {
                    $job.Handle.AsyncWaitHandle.Dispose()
                }
                $job.Shell.Dispose()
            } catch {
                Write-WinUtilLog -Level "DEBUG" -Component "Cache" -Message "Indirme is parcacigi serbest birakilamadi: $($_.Exception.Message)"
            }
        }
        $pool.Close()
        $pool.Dispose()
    }

    Write-WinUtilLog -Level "SUCCESS" -Component "Cache" -Message "Paralel indirme bitti: $($cached.Count) onbellekte, $($fallback.Count) klasik yolda."
    # PS 5.1: @($genericList) over PSCustomObject ogeleri "Bagimsiz degisken turleri eslesmiyor"
    # ile cokuyordu; en az bir paket onbellege alininca fonksiyon sonuc donduremiyordu.
    $result.Cached = $cached.ToArray()
    $result.Fallback = @($fallback)
    return $result
}


function Install-KaanCachedPackage {
    <#
    .SYNOPSIS
        Onbellege indirilmis bir paketi manifestinden SESSIZCE kurar.
    .DESCRIPTION
        Kurulum SIRALIDIR: Windows Installer es zamanli oturumu reddeder
        (Error 1618). Bu fonksiyon tek bir paketi kurar; sirayi cagiran yonetir.
    .OUTPUTS
        [bool] Kurulumun basarili olup olmadigi.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$ManifestDirectory,
        [Parameter(Mandatory = $true)][string]$Program
    )

    $wingetPath = Get-KaanTrustedWingetPath
    if (-not $wingetPath) {
        Write-WinUtilLog -Level "ERROR" -Component "Install" -Message "Guvenilir winget bulunamadi; onbellek kurulumu iptal."
        return $false
    }

    # winget download, manifesti paket adiyla bir ALT DIZINE koyabiliyor.
    $manifestRoot = $ManifestDirectory
    if (@(Get-ChildItem -LiteralPath $manifestRoot -Filter *.yaml -File -ErrorAction SilentlyContinue).Count -eq 0) {
        $nested = @(Get-ChildItem -LiteralPath $manifestRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { @(Get-ChildItem -LiteralPath $_.FullName -Filter *.yaml -File -ErrorAction SilentlyContinue).Count -gt 0 } |
            Select-Object -First 1)
        if ($nested) { $manifestRoot = $nested.FullName }
    }

    try {
        $arguments = @(
            "install", "--manifest", $manifestRoot,
            "--accept-package-agreements", "--accept-source-agreements",
            "--silent", "--force", "--disable-interactivity"
        )
        Write-WinUtilLog -Component "Install" -Message "Onbellekten kuruluyor: $Program"
        # --manifest yolu bosluk icerebilir (kullanici profili); dizi 5.1'de tirnaksiz birlesir.
        $argumentLine = ConvertTo-KaanProcessArgumentString -Argument $arguments
        $process = $null
        try {
            $process = Start-Process -FilePath $wingetPath -ArgumentList $argumentLine -NoNewWindow -Wait -PassThru
            if ($process.ExitCode -eq 0) {
                Write-WinUtilLog -Level "SUCCESS" -Component "Install" -Message "Onbellekten kuruldu: $Program"
                return $true
            }
            Write-WinUtilLog -Level "WARN" -Component "Install" -Message "Onbellek kurulumu basarisiz ($Program): cikis kodu $($process.ExitCode)"
            return $false
        } finally {
            if ($process -is [System.IDisposable]) { $process.Dispose() }
        }
    } catch {
        Write-WinUtilLog -Level "ERROR" -Component "Install" -Message "Onbellek kurulumu calistirilamadi ($Program): $($_.Exception.Message)"
        return $false
    }
}


function Clear-KaanPackageCache {
    <#
    .SYNOPSIS
        Indirilmis yukleyici onbellegini siler.
    #>
    [CmdletBinding()]
    param([switch]$DryRun)

    # The hardened cache, and the old one under %LOCALAPPDATA% that earlier versions filled
    $programData = if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) { $env:ProgramData } else { 'C:\ProgramData' }
    $roots = @(
        [IO.Path]::Combine($programData, 'KaanToolbox', 'PackageCache')
        $(if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { Join-Path $env:LOCALAPPDATA "KaanUtil\PackageCache" })
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_ -PathType Container) }
    if (@($roots).Count -eq 0) {
        Write-WinUtilLog -Component "Cache" -Message "Temizlenecek paket onbellegi yok."
        return $true
    }

    $size = 0
    try {
        $size = (Get-ChildItem -LiteralPath $roots -Recurse -File -ErrorAction SilentlyContinue |
            Measure-Object -Property Length -Sum).Sum
    } catch {
        Write-WinUtilLog -Level "DEBUG" -Component "Cache" -Message "Onbellek boyutu olculemedi: $($_.Exception.Message)"
    }
    $sizeMb = [Math]::Round(([double]$size) / 1MB, 1)

    if ($DryRun) {
        Write-WinUtilLog -Component "Cache" -Message "[DryRun] Paket onbellegi silinecek: $(@($roots) -join ', ') ($sizeMb MB)"
        return $true
    }

    try {
        foreach ($root in @($roots)) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction Stop }
        Write-WinUtilLog -Level "SUCCESS" -Component "Cache" -Message "Paket onbellegi silindi: $sizeMb MB serbest birakildi."
        return $true
    } catch {
        Write-WinUtilLog -Level "ERROR" -Component "Cache" -Message "Paket onbellegi silinemedi: $($_.Exception.Message)"
        return $false
    }
}
function Invoke-KaanPackageCache {
    <#
    .SYNOPSIS
        Primary dispatcher and entrypoint for Kaan package cache operations.
    .DESCRIPTION
        Orchestrates package caching capabilities including parallel downloading,
        silent manifest installation, cache purging, and cache status diagnostics.
        Delegates to Invoke-KaanParallelPackageDownload, Install-KaanCachedPackage,
        Clear-KaanPackageCache, and Get-KaanPackageCacheRoot.
    .PARAMETER Action
        Operation to perform: 'Download', 'Install', 'Clear', 'GetPath', or 'Status' (default).
    .PARAMETER Programs
        List of winget package IDs to download in parallel.
    .PARAMETER ManifestDirectory
        Path to the cached package manifest directory for installation.
    .PARAMETER Program
        Single package identifier to install from cached manifest.
    .PARAMETER ThrottleLimit
        Maximum concurrent download jobs (1-16, default: 4).
    .PARAMETER TimeoutSeconds
        Timeout in seconds for parallel download operations (30-3600, default: 600).
    .PARAMETER Clear
        Switch shortcut to purge the package cache.
    .PARAMETER DryRun
        Simulates cache clearance without modifying disk state.
    .OUTPUTS
        [pscustomobject] or [bool] depending on action invoked.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Status')]
    param(
        [Parameter(ParameterSetName = 'Action')]
        [ValidateSet('Download', 'Install', 'Clear', 'Status', 'GetPath')]
        [string]$Action = 'Status',

        [Parameter(ParameterSetName = 'Download')]
        [Parameter(ParameterSetName = 'Action')]
        [string[]]$Programs,

        [Parameter(ParameterSetName = 'Install')]
        [Parameter(ParameterSetName = 'Action')]
        [string]$ManifestDirectory,

        [Parameter(ParameterSetName = 'Install')]
        [Parameter(ParameterSetName = 'Action')]
        [string]$Program,

        [Parameter(ParameterSetName = 'Download')]
        [Parameter(ParameterSetName = 'Action')]
        [ValidateRange(1, 16)]
        [int]$ThrottleLimit = 4,

        [Parameter(ParameterSetName = 'Download')]
        [Parameter(ParameterSetName = 'Action')]
        [ValidateRange(30, 3600)]
        [int]$TimeoutSeconds = 600,

        [Parameter(ParameterSetName = 'Clear')]
        [switch]$Clear,

        [Parameter(ParameterSetName = 'Clear')]
        [Parameter(ParameterSetName = 'Action')]
        [switch]$DryRun
    )

    if ($Clear -or $Action -eq 'Clear') {
        return (Clear-KaanPackageCache -DryRun:$DryRun)
    }

    if ($PSBoundParameters.ContainsKey('Programs') -or $Action -eq 'Download') {
        if ($null -eq $Programs -or @($Programs).Count -eq 0) {
            Write-WinUtilLog -Level 'WARN' -Component 'PackageCache' -Message 'Download eylemi icin -Programs gerekli.'
            return $null
        }
        return (Invoke-KaanParallelPackageDownload -Programs $Programs -ThrottleLimit $ThrottleLimit -TimeoutSeconds $TimeoutSeconds)
    }

    if ($PSBoundParameters.ContainsKey('ManifestDirectory') -or $Action -eq 'Install') {
        if ([string]::IsNullOrWhiteSpace($ManifestDirectory)) {
            Write-WinUtilLog -Level 'WARN' -Component 'PackageCache' -Message 'Install eylemi icin -ManifestDirectory gerekli.'
            return $false
        }
        $targetProgram = if ($Program) { $Program } else { Split-Path $ManifestDirectory -Leaf }
        return (Install-KaanCachedPackage -ManifestDirectory $ManifestDirectory -Program $targetProgram)
    }

    if ($Action -eq 'GetPath') {
        return (Get-KaanPackageCacheRoot)
    }

    $cacheRoot = Get-KaanPackageCacheRoot
    $wingetPath = Get-KaanTrustedWingetPath
    $downloadSupport = if ($wingetPath) { Test-KaanWingetDownloadSupport -WingetPath $wingetPath } else { $false }
    $manifestEnabled = if ($wingetPath) { Test-KaanWingetLocalManifestEnabled -WingetPath $wingetPath } else { $false }
    return [pscustomobject]@{
        CacheRoot       = $cacheRoot
        WingetPath      = $wingetPath
        DownloadSupport = $downloadSupport
        ManifestEnabled = $manifestEnabled
        Available       = ($null -ne $cacheRoot -and $downloadSupport -and $manifestEnabled)
    }
}
