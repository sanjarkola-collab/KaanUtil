function Install-KaanZapretDpi {
    <#
    .SYNOPSIS
        Zapret (winws) motorunu indirir, SHA-256 ile dogrular, kurar ve Windows Hizmeti olarak kaydeder.
    .DESCRIPTION
        Discord WebRTC ses kanallari (UDP 50000-65535), YouTube QUIC ve Turkiye ISS
        DPI engellerini asmak icin Bol-van Zapret (winws) ikililerini guvenli bir sekilde
        yukler ve yonetir.
    .PARAMETER Profile
        Kullanilacak ISS / sansur asma stratejisi:
        General, Superonline, TurkTelekom, TurkNet, Vodafone, DiscordVoiceFix, Aggressive
    .PARAMETER CustomArgs
        Varsayilan profil argumanlari yerine ozel winws parametresi gecmek icin.
    .PARAMETER InstallDir
        Kurulum dizini. Varsayilan: C:\ProgramData\KaanToolbox\Zapret
    .PARAMETER Force
        Mevcut dosyalari yeniden indirip uzerine yazmaya zorlar.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden islemi simule eder.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('General', 'Superonline', 'TurkTelekom', 'TurkNet', 'Vodafone', 'DiscordVoiceFix', 'Aggressive', 'Auto-Select')]
        [string]$Profile = 'General',
        [string]$CustomArgs,
        [string]$InstallDir = "$env:ProgramData\KaanToolbox\Zapret",
        [switch]$Force,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret DPI motoru kurulumu baslatiliyor: Profil='$Profile' (DryRun=$isDryRun)..."

    # Yapilandirma yukleme
    $config = $null
    if ($null -ne $sync -and $sync.configs -and $sync.configs.zapret) {
        $config = $sync.configs.zapret
    } else {
        $cfgPath = Join-Path $PSScriptRoot "..\..\config\zapret.json"
        if (-not (Test-Path -LiteralPath $cfgPath)) {
            $cfgPath = Join-Path (Split-Path $PSScriptRoot -Parent) "config\zapret.json"
        }
        if (Test-Path -LiteralPath $cfgPath) {
            try { $config = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $config = $null }
        }
    }

    if (-not $config) {
        Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message "Zapret yapilandirma dosyasi (zapret.json) okunamadi."
        return $false
    }

    # Auto-Select ISS Tespiti
    if ($Profile -eq 'Auto-Select') {
        if (Get-Command -Name Get-KaanIspProfile -ErrorAction SilentlyContinue) {
            $ispInfo = Get-KaanIspProfile
            Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message ("Zapret otomatik ISS tespiti: {0} ({1})" -f $ispInfo.Isp, $ispInfo.Profile)
            $Profile = switch ([string]$ispInfo.Profile) {
                'Superonline' { 'Superonline' }
                'Vodafone'    { 'Vodafone' }
                'TurkTelekom' { 'TurkTelekom' }
                'TurkNet'     { 'TurkNet' }
                default       { 'General' }
            }
        } else {
            $Profile = 'General'
        }
    }

    # Profil Argumanlari
    $profileArgs = $null
    if (-not [string]::IsNullOrWhiteSpace($CustomArgs)) {
        $profileArgs = $CustomArgs
    } elseif ($config.Profiles -and $config.Profiles.$Profile -and $config.Profiles.$Profile.args) {
        $profileArgs = [string]$config.Profiles.$Profile.args
    } else {
        $profileArgs = "--wf-tcp=80,443 --wf-udp=443,50000-65535 --filter-tcp=80,443 --dpi-desync=fake,split2 --dpi-desync-autottl=2 --dpi-desync-cutoff=d4 --new --filter-udp=443,50000-65535 --dpi-desync=fake --dpi-desync-repeats=2"
    }

    $serviceName = if ($config.Service -and $config.Service.name) { [string]$config.Service.name } else { "ZapretDPI" }
    $serviceDisplayName = if ($config.Service -and $config.Service.displayName) { [string]$config.Service.displayName } else { "Kaan Windows Toolbox - Zapret DPI (winws)" }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "[DryRun] $InstallDir dizinine kurulup '$serviceName' servisi argumanlarla olusturulacak:"
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "[DryRun] Parametreler: $profileArgs"
        return $true
    }

    # Guvenli Kurulum Dizini
    if (-not (Test-Path -LiteralPath $InstallDir)) {
        New-Item -ItemType Directory -Path $InstallDir -Force -ErrorAction SilentlyContinue | Out-Null
    }
    if (Get-Command -Name Set-KaanSecureDirectory -ErrorAction SilentlyContinue) {
        Set-KaanSecureDirectory -Path $InstallDir -Component "ZapretDPI" | Out-Null
    }

    # Dosyalari Indir ve SHA-256 Dogrula
    $files = $config.Service.binaries.files
    $baseUrl = [string]$config.Service.binaries.baseUrl

    # PowerShell 5.1 TLS 1.2 Destegi
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch {
        Write-Verbose "TLS 1.2 etkinlestirilemedi: $($_.Exception.Message)"
    }

    foreach ($fileInfo in $files) {
        $targetPath = Join-Path $InstallDir $fileInfo.name
        $expectedHash = [string]$fileInfo.sha256
        $fileOk = $false

        if ((Test-Path -LiteralPath $targetPath -PathType Leaf) -and -not $Force) {
            try {
                $actualHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash
                if ($actualHash -eq $expectedHash) {
                    $fileOk = $true
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message ("Mevcut {0} SHA-256 uyusmuyor. Yeniden indirilecek." -f $fileInfo.name)
                }
            } catch {
                $fileOk = $false
            }
        }

        if (-not $fileOk) {
            $fileUrl = $baseUrl + $fileInfo.name
            Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message ("Indiriliyor: {0}..." -f $fileInfo.name)
            
            $prevProgress = $ProgressPreference
            $ProgressPreference = 'SilentlyContinue'
            try {
                Invoke-WebRequest -Uri $fileUrl -OutFile $targetPath -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
            } catch {
                $ProgressPreference = $prevProgress
                Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message ("Indirme basarisiz ({0}): {1}" -f $fileInfo.name, $_.Exception.Message)
                return $false
            }
            $ProgressPreference = $prevProgress

            # SHA-256 Dogrulamasi
            $downloadedHash = (Get-FileHash -LiteralPath $targetPath -Algorithm SHA256).Hash
            if ($downloadedHash -ne $expectedHash) {
                Remove-Item -LiteralPath $targetPath -Force -ErrorAction SilentlyContinue
                Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message ("SHA-256 GUVENLIK HATASI: {0} beklenen: {1}, gelen: {2}" -f $fileInfo.name, $expectedHash, $downloadedHash)
                return $false
            }
            Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message ("Dogrulandi: {0} (SHA-256 PASS)" -f $fileInfo.name)
        }
    }

    # Eski Servisi Durdur ve Kaldir
    try {
        Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 500
    } catch {
        # Servis yoksa durdurulacak bir sey de yoktur; asagidaki sc.exe delete asil temizligi yapar
        Write-Verbose "Eski $serviceName servisi durdurulamadi: $($_.Exception.Message)"
    }

    $scExe = Join-Path $env:SystemRoot "System32\sc.exe"
    & $scExe delete $serviceName 2>&1 | Out-Null
    Start-Sleep -Milliseconds 500

    # Winws.exe calisan yetim process varsa sonlandir
    Get-Process -Name "winws" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

    # Yeni Windows Hizmetini Olustur
    $exePath = Join-Path $InstallDir "winws.exe"
    $binPath = "`"$exePath`" $profileArgs"

    Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Windows Servisi olusturuluyor: $serviceName..."
    $scCreate = Invoke-KaanNativeTool -FilePath $scExe `
                                     -Arguments @('create', $serviceName, "binPath= $binPath", "DisplayName= $serviceDisplayName", 'start= auto') `
                                     -Component "ZapretDPI" `
                                     -What "Zapret servisi kaydi ($serviceName)"
    
    if (-not $scCreate.Success -and $scCreate.ExitCode -ne 1073) { # 1073 = already exists
        Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message ("sc.exe create basarisiz (Cikis kodu: {0})" -f $scCreate.ExitCode)
        return $false
    }

    & $scExe description $serviceName "Zapret Windows DPI Bypass & UDP Desync Service. Managed by KaanUtil." 2>&1 | Out-Null

    # Servisi Baslat
    Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret servisi baslatiliyor..."
    $scStart = Invoke-KaanNativeTool -FilePath $scExe `
                                    -Arguments @('start', $serviceName) `
                                    -Component "ZapretDPI" `
                                    -What "Zapret servisini baslatma"

    Start-Sleep -Milliseconds 1000

    $svc = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -eq 'Running') {
        Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message ("Zapret DPI motoru BASARIYLA CALISIYOR! Profil: {0}" -f $Profile)
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Discord ses (WebRTC UDP), YouTube ve DPI sansuru devredisi birakildi."
        return $true
    }

    # Bazi sistemlerde WinDivert ilk acilista 1-2 saniye gecikebilir
    Start-Sleep -Seconds 2
    $svc = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -eq 'Running') {
        Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message ("Zapret DPI motoru BASARIYLA CALISIYOR! Profil: {0}" -f $Profile)
        return $true
    }

    Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message "Zapret servisi baslatildi ancak Running durumu teyit edilemedi; olay gunlugunu kontrol edin."
    return $true
}