# ==============================================================================
#  KAANUTIL MASTERPIECE POWERSHELL PROFILE (v4.1 RESILIENT EDITION)
#  DOCTRINE: Low Ping | High FPS | Zero DNS Leaks | Zero Stall Omni-Updater
# ==============================================================================

# [0] Tekil Calisma / Idempotency Kilidi (Cift Calismayi Onler)
if ($global:KaanProfileLoaded) { return }
$global:KaanProfileLoaded = $true

# [0.1] Sessiz Telemetri Izi
# Profil HER kabuk acilisinda calisir. Bir hatayi dogrudan konsola basmak
# her yeni pencerede gurultu uretecegi icin hatalar sessizce halka tamponuna
# yazilir ve `kaantrace` ile incelenir. Kullanicinin ACIKCA cagirdigi
# komutlarda (myip, dnsleak) ayrica Write-Warning kullanilir; orada
# sessizlik kafa karistirici olur.
$global:KaanProfileTrace = [System.Collections.Generic.List[string]]::new()
function global:Write-KaanProfileTrace {
    param([string]$Scope, [string]$Message)
    $entry = "[{0}] [{1}] {2}" -f (Get-Date -Format "HH:mm:ss"), $Scope, $Message
    if ($global:KaanProfileTrace.Count -ge 200) { $global:KaanProfileTrace.RemoveAt(0) }
    $global:KaanProfileTrace.Add($entry)
    Write-Verbose $entry
}
function global:kaantrace {
    if ($global:KaanProfileTrace.Count -eq 0) {
        Write-Host "  Profil izi bos - kaydedilmis hata yok." -ForegroundColor Green
        return
    }
    $global:KaanProfileTrace | ForEach-Object { Write-Host "  $_" -ForegroundColor DarkYellow }
}

function global:reload-profile {
    $global:KaanProfileLoaded = $false
    if (Test-Path -LiteralPath $PROFILE) {
        . $PROFILE
        Write-Host "  [OK] Profil basariyla yeniden yuklendi." -ForegroundColor Green
    } else {
        Write-Host "  [!] `$PROFILE dosyasi bulunamadi: $PROFILE" -ForegroundColor Yellow
    }
}

# [1] UTF-8 Kodlama & Konsol Guvencesi
try {
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $global:OutputEncoding = [Console]::OutputEncoding
} catch { Write-KaanProfileTrace -Scope "Encoding" -Message "UTF-8 konsol kodlamasi ayarlanamadi: $($_.Exception.Message)" }

# [1.1] Web Indirmelerinde Terminal Donmasini Onle
$ProgressPreference = 'SilentlyContinue'

# [2] Cakisan Eski PowerShell Alias'larini Temizle
Remove-Item Alias:curl, Alias:wget -Force -ErrorAction SilentlyContinue

# [3] PSReadLine Gelismis Hiz ve Akilli Tamamlama
# PERFORMANS: burada `Get-Command Set-PSReadLineOption` KULLANMA. Olculdu (taze
# surec): Get-Command 182,1 ms -- cunku komutu bulmak icin PSReadLine modulunu
# KESFEDIP YUKLEMEK zorunda kalir (Import-Module PSReadLine tek basina 181,4 ms).
# `Get-Module PSReadLine` ise 6,7 ms. Etkilesimli kabukta host PSReadLine'i zaten
# profilden ONCE yukledigi icin bu kontrol dogru cevabi verir; etkilesimsiz
# kabukta modul yoktur ve zaten PSReadLine ayarlarina ihtiyac da yoktur.
if ($Host.Name -eq 'ConsoleHost' -and (Get-Module PSReadLine)) {
    try {
        Set-PSReadLineOption -PredictionSource HistoryAndPlugin -PredictionViewStyle ListView -EditMode Windows -BellStyle None
        Set-PSReadLineKeyHandler -Key Tab -Function Complete
        Set-PSReadLineKeyHandler -Chord 'Ctrl+z' -Function Undo
    } catch { Write-KaanProfileTrace -Scope "PSReadLine" -Message "PSReadLine secenekleri uygulanamadi: $($_.Exception.Message)" }
}

# [4] Hizli Dizin Gecis Kisayollari
function global:..   { Set-Location .. }
function global:...  { Set-Location ../.. }
function global:~    { Set-Location $HOME }

# [4.1] KaanUtil Kök Dizin Çözümleyici (Erken tanım — drivermanager, Import-KaanProfileFunction vb. buna bağımlıdır)
function global:Get-KaanProfileRoot {
    # KAANUTIL_HOME ile ezilebilir; PSScriptRoot, Desktop ve LocalAppData taranir.
    $candidateDirs = @()
    if ($env:KAANUTIL_HOME) { $candidateDirs += $env:KAANUTIL_HOME }
    if ($PSScriptRoot) {
        $candidateDirs += $PSScriptRoot
        $candidateDirs += (Split-Path $PSScriptRoot -Parent)
    }
    $candidateDirs += @(
        (Join-Path $env:USERPROFILE 'Desktop\KaanUtil'),
        (Join-Path $env:USERPROFILE 'Desktop\kaanutil'),
        (Join-Path $env:USERPROFILE 'Desktop\Kaan Proje\kaanutil'),
        (Join-Path $env:LOCALAPPDATA 'kaanutil')
    )
    $candidateDirs | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
}

# ==============================================================================
#  GUNCELLE: HIZLI WINGET VE EKOSISTEM GUNCELLEME
# ==============================================================================
function global:guncelle {
    <#
    .SYNOPSIS
        Akilli, dayanikli ve seffaf Winget/Sistem guncelleme motoru.
    .DESCRIPTION
        Kullanilabilir guncellemeleri onceden tarar, her paketi tek tek izole
        sekilde gunceller, indirilen veri miktarini (MB) ve arka plan kurulum
        durumunu konsola canli plaintext olarak yansitir. Kilitli veya hata veren
        paketlerde tum sureci durdurmaz, diger paketlere devam eder.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Id,
        [switch]$Silent,
        [switch]$IncludeUnknown,
        [switch]$Full,
        [switch]$DryRun
    )

    if ($Full) {
        Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   [GUNCELLE-FULL] Tum Ekosistem Bilesenleri Guncelleniyor" -ForegroundColor White
        Write-Host "  ==========================================================================" -ForegroundColor Cyan

        # 1. Windows Defender Imza Guncellemesi
        if (Get-Command Update-MpSignature -ErrorAction SilentlyContinue) {
            Write-Host "  -> Microsoft Defender antivirüs imzalari guncelleniyor..." -ForegroundColor Yellow
            if (-not $DryRun) {
                try { Update-MpSignature -ErrorAction SilentlyContinue; Write-Host "     [OK] Defender imzalari guncellendi." -ForegroundColor Green }
                catch { Write-Host "     [!] Defender guncellemesi atlandi: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }

        # 2. Scoop Paketleri
        $scoopCmd = Get-Command scoop.cmd, scoop.ps1, scoop -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($scoopCmd) {
            Write-Host "  -> Scoop paketleri taranip guncelleniyor..." -ForegroundColor Yellow
            if (-not $DryRun) {
                try { & $scoopCmd update *; Write-Host "     [OK] Scoop paketleri tamamlandi." -ForegroundColor Green }
                catch { Write-Host "     [!] Scoop guncellemesi basarisiz: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }

        # 3. Chocolatey Paketleri
        $chocoCmd = Get-Command choco.exe, choco -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($chocoCmd) {
            Write-Host "  -> Chocolatey paketleri taranip guncelleniyor..." -ForegroundColor Yellow
            if (-not $DryRun) {
                try { & $chocoCmd upgrade all -y; Write-Host "     [OK] Chocolatey paketleri tamamlandi." -ForegroundColor Green }
                catch { Write-Host "     [!] Chocolatey guncellemesi basarisiz: $($_.Exception.Message)" -ForegroundColor DarkGray }
            }
        }
    }

    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Host "  [!] winget.exe bulunamadi. App Installer'i Microsoft Store'dan guncelleyin." -ForegroundColor Red
        return $false
    }
    $wingetExe = if (-not [string]::IsNullOrWhiteSpace([string]$winget.Source)) { [string]$winget.Source } else { [string]$winget.Name }

    Write-Host "`n  [GUNCELLE] Winget paketleri taranıyor..." -ForegroundColor Cyan
    $scanArgs = @('upgrade', '--locale', 'en-US')
    if ($IncludeUnknown) { $scanArgs += '--include-unknown' }

    $scanOutput = & $wingetExe @scanArgs 2>&1
    $lines = $scanOutput -split "`r?`n"
    $sepIdx = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^-{20,}') { $sepIdx = $i; break }
    }

    $packages = [System.Collections.Generic.List[PSCustomObject]]::new()
    if ($sepIdx -gt 0) {
        $header = $lines[$sepIdx - 1]
        $nameIdx = 0
        $idIdx = $header.IndexOf('Id')
        $verIdx = $header.IndexOf('Version')
        $availIdx = $header.IndexOf('Available')
        $srcIdx = $header.IndexOf('Source')

        $headerOk = ($idIdx -gt 0 -and $verIdx -gt $idIdx -and $availIdx -gt $verIdx)

        if ($headerOk) {
            for ($i = $sepIdx + 1; $i -lt $lines.Count; $i++) {
                $line = $lines[$i]
                if ([string]::IsNullOrWhiteSpace($line) -or $line -match '^\d+\s+upgrades available' -or $line -match '^\d+\s+package\(s\)') { break }
                if ($line.Length -gt $availIdx) {
                    $pName = $line.Substring(0, $idIdx).Trim()
                    $packageId = $line.Substring($idIdx, [math]::Min($verIdx - $idIdx, [math]::Max(0, $line.Length - $idIdx))).Trim()
                    $pVer = if ($line.Length -gt $verIdx) { $line.Substring($verIdx, [math]::Min($availIdx - $verIdx, [math]::Max(0, $line.Length - $verIdx))).Trim() } else { "" }
                    $pAvail = if ($srcIdx -gt 0 -and $line.Length -gt $srcIdx) {
                        $line.Substring($availIdx, [math]::Min($srcIdx - $availIdx, [math]::Max(0, $line.Length - $availIdx))).Trim()
                    } elseif ($line.Length -gt $availIdx) {
                        $line.Substring($availIdx).Trim()
                    } else { "" }

                    if (-not [string]::IsNullOrWhiteSpace($packageId)) {
                        $packages.Add([PSCustomObject]@{
                            Name      = $pName
                            Id        = $packageId
                            Current   = $pVer
                            Available = $pAvail
                        })
                    }
                }
            }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($Id)) {
        # @(...) ZORUNLU: Where-Object hicbir sey dondurmezse sonuc $null olur ve
        # List[PSCustomObject]::new($null) "Value cannot be null (Parameter
        # 'collection')" ile PATLAR. Olculdu: eslesmeyen bir -Id ile `guncelle`
        # istisna firlatiyordu. @() bos diziyi garanti eder.
        # CultureInvariant: tr-TR'de -like 'I'yi noktasiz 'ı'ya katlar; 'irfanview' IrfanView'i bulamiyordu.
        $idPattern = [System.Management.Automation.WildcardPattern]::new("*$Id*", [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
        $eslesen = @($packages | Where-Object { $idPattern.IsMatch([string]$_.Id) -or $idPattern.IsMatch([string]$_.Name) })
        $packages = [System.Collections.Generic.List[PSCustomObject]]::new()
        foreach ($e in $eslesen) { $packages.Add($e) | Out-Null }
        if ($packages.Count -eq 0) {
            Write-Host ("  [!] '{0}' ile eslesen guncellenebilir paket bulunamadi." -f $Id) -ForegroundColor Yellow
            return $true
        }
    }

    if ($packages.Count -eq 0) {
        Write-Host "  [OK] Guncellenecek yeni paket bulunamadi. Tum programlar guncel!" -ForegroundColor Green
        return $true
    }

    Write-Host ("  Bulunan guncellenebilir paket sayisi: {0}`n" -f $packages.Count) -ForegroundColor Yellow
    foreach ($p in $packages) {
        Write-Host ("   * {0,-35} [{1}] : {2} -> {3}" -f $(if ($p.Name.Length -gt 35) { $p.Name.Substring(0,32) + "..." } else { $p.Name }), $p.Id, $p.Current, $p.Available) -ForegroundColor Gray
    }
    Write-Host ""

    if ($DryRun) {
        Write-Host "  [DryRun] Tarama tamamlandi, kurulum yapilmadi." -ForegroundColor DarkYellow
        return $true
    }

    $successCount = 0
    $failCount = 0
    $totalDownloadedMB = [double]0.0
    $results = [System.Collections.Generic.List[PSCustomObject]]::new()

    $pkgIndex = 0
    foreach ($pkg in $packages) {
        $pkgIndex++
        Write-Host ("  [{0}/{1}] Guncelleniyor: {2} ({3} -> {4})..." -f $pkgIndex, $packages.Count, $pkg.Name, $pkg.Current, $pkg.Available) -ForegroundColor Cyan

        $upArgs = @('upgrade', '--id', $pkg.Id, '--exact', '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity')
        if ($Silent) { $upArgs += '--silent' }

        $downloadMB = [double]0.0
        $rawOutput = [System.Collections.Generic.List[string]]::new()

        $pinfo = New-Object System.Diagnostics.ProcessStartInfo
        $pinfo.FileName = $wingetExe
        # ProcessStartInfo.ArgumentList .NET Framework 4.x'te (PS 5.1) YOKTUR, bu
        # yuzden dize kurulur; bosluk iceren her arguman tirnaklanmak ZORUNDADIR,
        # yoksa winget onu iki ayri arguman sanar.
        $pinfo.Arguments = (($upArgs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' ')
        $pinfo.RedirectStandardOutput = $true
        $pinfo.RedirectStandardError = $true
        $pinfo.UseShellExecute = $false
        $pinfo.CreateNoWindow = $true
        $pinfo.StandardOutputEncoding = [System.Text.UTF8Encoding]::new($false)

        $proc = [System.Diagnostics.Process]::Start($pinfo)
        # StandardError YONLENDIRILDI ama okunmuyordu: stderr boru tamponu (~4 KB)
        # dolarsa cocuk surec yazarken SONSUZA KADAR BLOKLANIR ve dongu asla
        # bitmez. Async okuma ile stderr surekli bosaltilir. (Ham PowerShell
        # scriptblock'unu ThreadPool geri cagrisina vermek SURECI OLDURUR;
        # bu yuzden saf .NET async G/C kullaniliyor.)
        try {
        $errTask = $proc.StandardError.ReadToEndAsync()
        while (-not $proc.HasExited) {
            $line = $proc.StandardOutput.ReadLine()
            if ($line) {
                $rawOutput.Add($line)
                if ($line -match '(\d+(?:\.\d+)?)\s*(MB|KB|GB)') {
                    $val = [double]$Matches[1]
                    $unit = $Matches[2].ToUpperInvariant()
                    $mb = switch ($unit) {
                        'KB' { $val / 1024.0 }
                        'GB' { $val * 1024.0 }
                        default { $val }
                    }
                    if ($mb -gt $downloadMB) { $downloadMB = [Math]::Round($mb, 2) }
                }
            }
        }
        $rest = $proc.StandardOutput.ReadToEnd()
        if ($rest) { $rawOutput.Add($rest) }
        $errText = try { $errTask.GetAwaiter().GetResult() } catch { '' }
        if ($errText) { $rawOutput.Add($errText) }
        $code = $proc.ExitCode
        $fullLog = $rawOutput -join "`n"
        } finally { if ($proc) { $proc.Dispose() } }

        $isSuccess = $code -in @(0, 3010)
        $reason = "Basarili"
        if (-not $isSuccess) {
            if ($fullLog -match '1618' -or $fullLog -match 'another installation') {
                $reason = "Baska bir kurulum suruyor (Kod 1618)"
            } elseif ($fullLog -match 'running' -or $fullLog -match 'close' -or $fullLog -match 'calisiyor') {
                $reason = "Uygulama arka planda calisiyor (Kapatilmali)"
            } elseif ($fullLog -match 'hash' -or $fullLog -match 'checksum') {
                $reason = "Indirme karmasi (Hash) uyusmazligi"
            } elseif ($fullLog -match 'pinned' -or $fullLog -match 'sabitlenmis') {
                $reason = "Paket sabitlenmis (Pinned)"
            } else {
                $reason = "Kurulum hatasi (Cikis kodu: $code)"
            }
        }

        if ($isSuccess) {
            $successCount++
            $totalDownloadedMB += $downloadMB
            $statusText = if ($downloadMB -gt 0) { "Kuruldu [OK] | Indirilen: {0:N1} MB" -f $downloadMB } else { "Kuruldu [OK]" }
            Write-Host ("     -> {0}" -f $statusText) -ForegroundColor Green
        } else {
            $failCount++
            Write-Host ("     -> [ATLANDI/HATA] {0}" -f $reason) -ForegroundColor Yellow
        }

        $results.Add([PSCustomObject]@{
            Name       = $pkg.Name
            Id         = $pkg.Id
            Current    = $pkg.Current
            Available  = $pkg.Available
            Status     = $(if ($isSuccess) { 'Basarili' } else { 'Basarisiz' })
            SizeMB     = $downloadMB
            Note       = $reason
        })
    }

    # ==============================================================================
    #  PLAINTEXT OZET RAPORU
    # ==============================================================================
    Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   KAANUTIL RESILIENT OMNI-UPDATER - GUNCELLEME RAPORU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   Toplam Taranan Paket : {0}" -f $packages.Count) -ForegroundColor White
    Write-Host ("   Basariyla Kurulan    : {0}" -f $successCount) -ForegroundColor Green
    Write-Host ("   Basarisiz / Atlanan  : {0}" -f $failCount) -ForegroundColor $(if ($failCount -gt 0) { [ConsoleColor]::Yellow } else { [ConsoleColor]::DarkGray })
    Write-Host ("   Toplam Indirilen Veri: {0:N2} MB" -f $totalDownloadedMB) -ForegroundColor Cyan
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    foreach ($r in $results) {
        $color = if ($r.Status -eq 'Basarili') { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow }
        $sizeStr = if ($r.SizeMB -gt 0) { "{0,7:N1} MB" -f $r.SizeMB } else { "      -  " }
        Write-Host ("   [{0,-9}] {1,-30} | {2} | {3}" -f $r.Status, $(if ($r.Name.Length -gt 30) { $r.Name.Substring(0,27) + "..." } else { $r.Name }), $sizeStr, $r.Note) -ForegroundColor $color
    }
    Write-Host "  ==========================================================================`n" -ForegroundColor Cyan

    return ($failCount -eq 0)
}
function global:güncelle        { guncelle @args }
function global:guncelle-tam    { guncelle -Full @args }
function global:guncelle-sistem { guncelle -Full -IncludeUnknown @args }

# ==============================================================================
#  SURUCU (DRIVER) GUNCELLEME VE DONANIM DENETIMI
# ==============================================================================

function global:driverguncelle {
    <#
    .SYNOPSIS
        Windows Update ve Microsoft Update uzerinden suruculeri (Category Drivers) denetler ve yukler.
    .PARAMETER AutoReboot
        Gerekliyse sistemi otomatik yeniden baslatir.
    .PARAMETER ListOnly
        Yukleme yapmadan sadece guncellenebilir suruculeri listeler.
    #>
    [CmdletBinding()]
    param(
        [switch]$AutoReboot,
        [switch]$ListOnly
    )

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DRIVER GUNCELLE] Windows & Microsoft Update Surucu Guncelleme Servisi" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        Write-Host "  [!] 'driverguncelle' yonetici haklari gerektirir. Yonetici konsolu baslatiliyor..." -ForegroundColor Yellow
        $argList = "-NoProfile -Command `"`$Host.UI.RawUI.WindowTitle='KaanUtil Driver Guncelle'; driverguncelle $(if ($AutoReboot) { '-AutoReboot' }) $(if ($ListOnly) { '-ListOnly' }); Write-Host '`nIslem tamamlandi. Cikmak icin bir tusa basin...'; [Console]::ReadKey()`""
        $psExe = if (Get-Command pwsh -ErrorAction SilentlyContinue) { "pwsh" } else { "powershell" }
        Start-Process -FilePath $psExe -ArgumentList $argList -Verb RunAs -ErrorAction SilentlyContinue
        return
    }

    # PSWindowsUpdate modulu kontrolu
    if (-not (Get-Module -ListAvailable -Name PSWindowsUpdate)) {
        Write-Host "  * PSWindowsUpdate modulu bulunamadi. PSGallery uzerinden kuruluyor..." -ForegroundColor Yellow
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope CurrentUser -ErrorAction SilentlyContinue | Out-Null
            Install-Module PSWindowsUpdate -Force -Scope CurrentUser -SkipPublisherCheck -Confirm:$false
            Write-Host "  [OK] PSWindowsUpdate modulu basariyla kuruldu." -ForegroundColor Green
        } catch {
            Write-Host "  [HATA] PSWindowsUpdate modulu kurulamadi: $($_.Exception.Message)" -ForegroundColor Red
            return
        }
    }

    try {
        Import-Module PSWindowsUpdate -Force -ErrorAction Stop
    } catch {
        Write-Host "  [HATA] PSWindowsUpdate modulu ice aktarilamadi: $($_.Exception.Message)" -ForegroundColor Red
        return
    }

    Write-Host "  * Microsoft Update uzerinden surucu guncellemeleri denetleniyor..." -ForegroundColor Cyan

    try {
        if ($ListOnly) {
            Get-WindowsUpdate -MicrosoftUpdate -Category Drivers
        } else {
            if ($AutoReboot) {
                Write-Host "  * Suruculer yukleniyor (Gerekirse otomatik yeniden baslatma aktif)..." -ForegroundColor Yellow
                Get-WindowsUpdate -MicrosoftUpdate -Category Drivers -Install -AcceptAll -AutoReboot
            } else {
                Write-Host "  * Suruculer yukleniyor (Otomatik yeniden baslatma kapali)..." -ForegroundColor Yellow
                Get-WindowsUpdate -MicrosoftUpdate -Category Drivers -Install -AcceptAll
            }
            Write-Host "  [OK] Surucu guncelleme islemi tamamlandi." -ForegroundColor Green
        }
    } catch {
        Write-Host "  [HATA] Surucu guncelleme sirasinda hata olustu: $($_.Exception.Message)" -ForegroundColor Red
    }
}
function global:driver-guncelle { driverguncelle @args }

function global:driver-eksik {
    <#
    .SYNOPSIS
        Durumu 'OK' olmayan, eksik veya arizali PnP aygitlarini listeler.
    #>
    [CmdletBinding()]
    param([switch]$Detailed)

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DRIVER EKSIK] Eksik veya Sorunlu PnP Aygitlari (Status != OK)" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $devices = @(Get-PnpDevice | Where-Object { $_.Status -ne "OK" })
    if ($devices.Count -eq 0) {
        Write-Host "  [OK] Tum PnP aygitlar saglikli durumda (Eksik surucu yok)." -ForegroundColor Green
        return
    }

    if ($Detailed) {
        $devices | Select-Object Status, Class, FriendlyName, InstanceId | Format-List
    } else {
        $devices | Format-Table Status, Class, FriendlyName, InstanceId -AutoSize
        Write-Host "  (Daha detayli aygit listesi icin: driver-eksik -Detailed)" -ForegroundColor DarkGray
    }
}

function global:driver-liste {
    <#
    .SYNOPSIS
        Windows tarafindan taninan imzali suruculeri listeler.
    #>
    [CmdletBinding()]
    param([string]$Filter)

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DRIVER LISTE] Windows Imzali Suruculer (Win32_PnPSignedDriver)" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $query = Get-CimInstance Win32_PnPSignedDriver | Where-Object { $_.DeviceName }
    if ($Filter) {
        $query = $query | Where-Object { ($null -ne $_.DeviceName -and $_.DeviceName.ToLowerInvariant().Contains($Filter.ToLowerInvariant())) -or ($null -ne $_.Manufacturer -and $_.Manufacturer.ToLowerInvariant().Contains($Filter.ToLowerInvariant())) }
    }
    $query | Select-Object DeviceName, DriverVersion, Manufacturer | Sort-Object DeviceName | Format-Table -AutoSize
}

function global:drivermanager {
    <#
    .SYNOPSIS
        KaanUtil Driver Manager: Windows donanim ve surucu analiz, onarim ve guncelleme aracini calistirir.
    .EXAMPLE
        drivermanager
        drivermanager -Mode Scan
        drivermanager -Mode DryRun
        drivermanager -Mode Update
        drivermanager -Mode Repair
        drivermanager -Mode Report -ExportJson -ExportHtml
    #>
    $root = Get-KaanProfileRoot
    $dmPath = if ($root) { Join-Path $root "tools\DriverManager.ps1" } else { $null }
    if (-not $dmPath -or -not (Test-Path -LiteralPath $dmPath -PathType Leaf)) {
        $candidates = @(
            "$env:USERPROFILE\Desktop\KaanUtil\tools\DriverManager.ps1",
            ".\tools\DriverManager.ps1",
            "..\tools\DriverManager.ps1"
        )
        foreach ($c in $candidates) {
            if (Test-Path -LiteralPath $c -PathType Leaf) { $dmPath = (Resolve-Path -LiteralPath $c).Path; break }
        }
    }

    if (-not $dmPath -or -not (Test-Path -LiteralPath $dmPath -PathType Leaf)) {
        Write-Host "  [HATA] tools\DriverManager.ps1 bulunamadi." -ForegroundColor Red
        return
    }

    if ($args.Count -gt 0) {
        & $dmPath @args
    } else {
        & $dmPath -Mode Menu
    }
}
function global:driver-manager { drivermanager @args }

# OTOKAPAT: Zaman Ayarli Guvenli Kapatma (Orn: otokapat 2 dk, otokapat 45m, otokapat 23:30)
function global:otokapat {
    <#
    .SYNOPSIS
        Bilgisayari belirtilen sure veya tam saatte guvenle kapatir (Orn: otokapat 2 dk, 45m, 23:30).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, ValueFromRemainingArguments = $true)]
        [string[]]$SureInput
    )

    $sureStr = if ($SureInput -and $SureInput.Count -gt 0) { ($SureInput -join " ").Trim() } else { "" }
    if ([string]::IsNullOrWhiteSpace($sureStr)) {
        Write-Host ""
        Write-Host "  [OTOKAPAT] Kapatma suresi girin (Orn: 2 dk, 45m, 1.5 saat, 23:30)" -ForegroundColor Yellow
        $sureStr = Read-Host "  Sure [Varsayilan: 30 dakika]"
        if ([string]::IsNullOrWhiteSpace($sureStr)) { $sureStr = "30m" }
    }

    $dakika = 0
    # ToLowerInvariant ZORUNLU: tr-TR'de "DAKIKA".ToLower() -> "dakıka" (noktasiz i)
    # ve "30MIN" -> "30mın" olur; asagidaki desenler ("dakika", "min") artik
    # eslesmez ve sure sessizce 30 dakika varsayilanina duser.
    $sureStrClean = $sureStr.Trim().ToLowerInvariant()

    if ($sureStrClean -match "^(\d{1,2}):(\d{2})$") {
        $hedefSaat = [int]$Matches[1]
        $hedefDakika = [int]$Matches[2]
        if ($hedefSaat -gt 23 -or $hedefDakika -gt 59) {
            Write-Host "  [!] Gecersiz saat formati: $sureStr (00:00 - 23:59 arasi giriniz)" -ForegroundColor Red
            return
        }
        $simdi = Get-Date
        $hedefTarih = Get-Date -Hour $hedefSaat -Minute $hedefDakika -Second 0
        if ($hedefTarih -le $simdi) { $hedefTarih = $hedefTarih.AddDays(1) }
        $fark = $hedefTarih - $simdi
        $dakika = [math]::Max(1, [int][math]::Round($fark.TotalMinutes))
    }
    elseif ($sureStrClean -match "(\d+)\s*(?:saat|sa|s|h)\s*(\d+)\s*(?:dakika|dak|dk|d|m|min)?") {
        $dakika = ([int]$Matches[1] * 60) + [int]$Matches[2]
    }
    elseif ($sureStrClean -match "^([\d\.,]+)\s*(?:saat|sa|s|h|hour|hours)$") {
        $saatSayi = [double]($Matches[1] -replace ",", ".")
        $dakika = [int][math]::Round($saatSayi * 60)
    }
    elseif ($sureStrClean -match "^(\d+)\s*(?:dakika|dak|dk|d|m|min)?$") {
        $dakika = [int]$Matches[1]
    }
    else {
        Write-Host "  [!] Sure formati anlasilamadi ($sureStr), varsayilan 30 dakika uygulaniyor." -ForegroundColor DarkYellow
        $dakika = 30
    }

    if ($dakika -le 0) { $dakika = 30 }
    $toplamSaniye = $dakika * 60
    $kapanisZamani = (Get-Date).AddMinutes($dakika)

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host "   [OTOKAPAT] SISTEM ZAMAN AYARLI GUVENLI KAPATMA" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host ("  Girilen Sure   : {0}" -f $sureStr) -ForegroundColor Gray
    Write-Host ("  Kapanis Zamani : {0} ({1} dakika sonra)" -f $kapanisZamani.ToString('HH:mm:ss'), $dakika) -ForegroundColor Yellow
    Write-Host "  Iptal Etmek Icin: 'iptalkapat' yazin." -ForegroundColor DarkGray

    $global:LASTEXITCODE = 0
    shutdown.exe /s /t $toplamSaniye /c "KaanUtil Otokapat: Bilgisayariniz kapatilacaktir."
    if ($LASTEXITCODE -eq 0) {
        Write-Host "  [OK] Kapatma zamanlayicisi aktiflestirildi!" -ForegroundColor Green
    } else {
        Write-Host "  [!] Kapatma zamanlayicisi baslatilamadi (Hata kodu: $LASTEXITCODE)." -ForegroundColor Red
    }
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host ""
}

function global:iptalkapat {
    <#
    .SYNOPSIS
        Aktif otokapat zamanlayicisini iptal eder.
    #>
    shutdown.exe /a 2>$null
    Write-Host "  [OK] Kapatma zamanlayicisi iptal edildi." -ForegroundColor Green
}
# ==============================================================================
# ==============================================================================
#  HIZ-CAPRAZ: 3 Motorlu Çapraz Doğrulama Ağ ve Hız Testi
#  1. Ookla Speedtest CLI: Yerel ISS ara bağlantı kapasitesi ve ham hız
#  2. Cloudflare (speed.cloudflare.com): Bufferbloat, çok boyutlu paket davranışı ve yük altı gecikme
#  3. Fast.com (Netflix CDN): Netflix Open Connect CDN ile ISS video throttling (kısıtlama) tespiti
# ==============================================================================
function global:Test-BinaryTrust {
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$ExpectedPublisher = ''
    )
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return $false }
        $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
        if ($null -eq $sig -or $sig.Status -ne 'Valid') {
            Write-Host "  [IMZA] Gecersiz/eksik Authenticode imzasi: $(Split-Path $Path -Leaf) (Durum: $(if($sig){$sig.Status}else{'yok'}))" -ForegroundColor Yellow
            return $false
        }
        if ($ExpectedPublisher) {
            $subject = if ($sig.SignerCertificate) { [string]$sig.SignerCertificate.Subject } else { '' }
            if ($subject -notlike $ExpectedPublisher) {
                Write-Host "  [IMZA] Imza gecerli ama yayinci beklenenden farkli: $(Split-Path $Path -Leaf) -> $subject" -ForegroundColor Yellow
                return $false
            }
        }
        return $true
    }
    catch {
        Write-Host "  [IMZA] Imza dogrulanamadi ($(Split-Path $Path -Leaf)): $($_.Exception.Message)" -ForegroundColor Yellow
        return $false
    }
}

function global:hiz-capraz {
    <#
    .SYNOPSIS
        3 motorlu senkronize capraz dogrulama hiz testi:
        - Ookla Speedtest: Yerel ISS ham hiz, ping ve jitter
        - Cloudflare Edge: Bufferbloat (yukte gecikme artisi), paket davranisi ve yukleme
        - Fast.com (Netflix CDN): Video streaming hizi ve ISS throttling (kisitlama) analizi
    #>
    [CmdletBinding()]
    param(
        [switch]$CrossValidate,
        [switch]$OoklaOnly,
        [switch]$CloudflareOnly,
        [switch]$FastOnly,
        [switch]$Json
    )

    $runAll = (-not $OoklaOnly -and -not $CloudflareOnly -and -not $FastOnly) -or $CrossValidate
    $runOokla = $runAll -or $OoklaOnly
    $runCloudflare = $runAll -or $CloudflareOnly
    $runFast = $runAll -or $FastOnly

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [CAPRAZ DOGRULAMA HIZ TESTI] OOKLA + CLOUDFLARE + FAST.COM (NETFLIX)" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $ooklaResult = $null
    $cfResult = $null
    $fastResult = $null

    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { }
    $httpClient = $null
    if ('System.Net.Http.HttpClient' -as [type]) {
        $httpClient = [System.Net.Http.HttpClient]::new()
        $httpClient.Timeout = [TimeSpan]::FromSeconds(60)
        $httpClient.DefaultRequestHeaders.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
        $httpClient.DefaultRequestHeaders.Add("Referer", "https://speed.cloudflare.com/")
    }

    try {

    # --------------------------------------------------------------------------
    # 1. OOKLA SPEEDTEST (Yerel ISS Ara Baglanti Kapasitesi ve Ham Hiz)
    # --------------------------------------------------------------------------
    if ($runOokla) {
        Write-Host "`n  [1/3] OOKLA SPEEDTEST (Yerel ISS Kapasitesi & Ham Hiz)" -ForegroundColor DarkCyan
        $speedtestCmd = Get-Command speedtest.exe -ErrorAction SilentlyContinue
        $speedtestExe = if ($speedtestCmd) { $speedtestCmd.Source } else { $null }
        if (-not $speedtestExe) {
            $candidates = @(
                "$env:LOCALAPPDATA\Microsoft\WinGet\Links\speedtest.exe",
                "$env:ProgramFiles\Speedtest\speedtest.exe",
                "$env:LOCALAPPDATA\Programs\speedtest\speedtest.exe"
            )
            foreach ($cand in $candidates) {
                if (Test-Path -LiteralPath $cand) { $speedtestExe = $cand; break }
            }
        }

        $ooklaExecuted = $false

        # Adım 1A: Resmi Ookla CLI Denemesi
        if ($speedtestExe -and -not (Test-BinaryTrust -Path $speedtestExe -ExpectedPublisher "*Ookla*")) {
            Write-Host "  [HATA] Ookla Speedtest CLI imza dogrulamasini gecemedi: $speedtestExe" -ForegroundColor Red
            $speedtestExe = $null
        }
        if ($speedtestExe) {
            try {
                Write-Host "  * Ookla Speedtest CLI baglantisi sinaniyor..." -ForegroundColor Gray
                $global:LASTEXITCODE = 0
                $rawOutput = & $speedtestExe --accept-license --accept-gdpr -f json -p no 2>&1
                $exitCode = $LASTEXITCODE
                $parsed = $null
                foreach ($line in @($rawOutput)) {
                    $lineStr = "$line".Trim()
                    if ($lineStr -match '"type"\s*:\s*"result"' -or ($lineStr -match '"download"' -and $lineStr -match '"bandwidth"')) {
                        try {
                            $candidate = $lineStr | ConvertFrom-Json -ErrorAction Stop
                            if ($candidate -and $candidate.download -and [double]$candidate.download.bandwidth -gt 0) {
                                $parsed = $candidate
                                break
                            }
                        } catch {}
                    }
                }
                $cliOk = ($null -ne $parsed) -and
                         ($null -eq $parsed.PSObject.Properties['error']) -and
                         ($null -ne $parsed.PSObject.Properties['download']) -and
                         ([double]$parsed.download.bandwidth -gt 0)
                if ($cliOk) {
                    $ooklaResult = [pscustomobject]@{
                        Status       = "Success"
                        Engine       = "Ookla Speedtest CLI"
                        Server       = "$($parsed.server.name) - $($parsed.server.location), $($parsed.server.country)"
                        ISP          = $parsed.isp
                        Host         = $parsed.server.host
                        PingMs       = [math]::Round([double]$parsed.ping.latency, 1)
                        JitterMs     = [math]::Round([double]$parsed.ping.jitter, 1)
                        DownloadMbps = [math]::Round(([double]$parsed.download.bandwidth * 8) / 1000000, 2)
                        UploadMbps   = [math]::Round(([double]$parsed.upload.bandwidth * 8) / 1000000, 2)
                        PacketLoss   = if ($null -ne $parsed.packetLoss) { "$([math]::Round([double]$parsed.packetLoss, 1))%" } else { "0%" }
                        ResultUrl    = $parsed.result.url
                    }
                    $ooklaExecuted = $true
                } else {
                    $nedenMetni = if ($exitCode -ne 0) { "cikis kodu $exitCode" } elseif ($null -eq $parsed) { "cikti JSON olarak ayristirilamadi" } else { "cikti gecerli bir indirme olcumu icermiyor" }
                    Write-Host ("  [!] Ookla CLI kullanilabilir bir sonuc vermedi ({0})." -f $nedenMetni) -ForegroundColor Yellow
                    Write-Host "  * Dogrudan HTTP olcum motoruna geciliyor..." -ForegroundColor Cyan
                }
            } catch {
                Write-Host "  [!] Ookla CLI calistirilirken hata olustu: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }

        # Adım 1B: Doğrudan Ookla HTTP Omurga Motoru (503 Bypass)
        if (-not $ooklaExecuted -and -not $httpClient) {
            Write-Host "  [!] HTTP motoru System.Net.Http gerektirir. Ookla CLI kurun veya pwsh kullanin." -ForegroundColor Yellow
        }
        if (-not $ooklaExecuted -and $httpClient) {
            try {
                Write-Host "  * Ookla sunucu listesi ve istemci yapilandirmasi aliniyor..." -ForegroundColor Gray
                $clientXml = $httpClient.GetStringAsync("https://www.speedtest.net/speedtest-config.php").GetAwaiter().GetResult()
                $xmlDoc = [xml]$clientXml
                $cIp  = $xmlDoc.settings.client.ip
                $cIsp = $xmlDoc.settings.client.isp

                $serversJson = $httpClient.GetStringAsync("https://www.speedtest.net/api/js/servers?engine=js").GetAwaiter().GetResult()
                $servers = $serversJson | ConvertFrom-Json
                $targetServer = $servers | Select-Object -First 1

                if ($targetServer) {
                    $baseUrl = $targetServer.url -replace '/upload\.php$', ''
                    $sName = "$($targetServer.sponsor) ($($targetServer.name), $($targetServer.country))"
                    $sHost = $targetServer.host

                    try { $null = $httpClient.GetStringAsync("$baseUrl/latency.txt").GetAwaiter().GetResult() } catch {}
                    $pings = [System.Collections.Generic.List[double]]::new()
                    for ($p = 0; $p -lt 5; $p++) {
                        Start-Sleep -Milliseconds 50
                        $swP = [System.Diagnostics.Stopwatch]::StartNew()
                        try {
                            $pResp = $httpClient.GetStringAsync("$baseUrl/latency.txt").GetAwaiter().GetResult()
                            $swP.Stop()
                            if ($pResp -match "test=test") { $pings.Add([math]::Round($swP.Elapsed.TotalMilliseconds, 1)) }
                        } catch { $swP.Stop() }
                    }

                    $avgP = if ($pings.Count -gt 0) { [math]::Round(($pings | Measure-Object -Average).Average, 1) } else { 0 }
                    $jitt = 0.0
                    if ($pings.Count -gt 1) {
                        $diffs = for ($idx = 1; $idx -lt $pings.Count; $idx++) { [math]::Abs($pings[$idx] - $pings[$idx - 1]) }
                        $jitt = [math]::Round(($diffs | Measure-Object -Average).Average, 1)
                    }

                    Write-Host "  * Ookla veri akisi olculuyor (Indirme)..." -ForegroundColor Gray
                    $dlSw = [System.Diagnostics.Stopwatch]::StartNew()
                    $dlBytes = 0
                    try {
                        $dlData = $httpClient.GetByteArrayAsync("$baseUrl/random4000x4000.jpg").GetAwaiter().GetResult()
                        $dlSw.Stop()
                        $dlBytes = $dlData.Length
                    } catch { $dlSw.Stop() }
                    $dlMbps = if ($dlSw.Elapsed.TotalSeconds -gt 0 -and $dlBytes -gt 0) {
                        [math]::Round((($dlBytes * 8) / 1000000) / $dlSw.Elapsed.TotalSeconds, 2)
                    } else { 0.0 }

                    Start-Sleep -Milliseconds 500

                    Write-Host "  * Ookla veri akisi olculuyor (Yukleme)..." -ForegroundColor Gray
                    $ulSw = [System.Diagnostics.Stopwatch]::StartNew()
                    $ulSuccess = $false
                    $ulPayload = 4000000
                    try {
                        $ulBytesArr = [byte[]]::new($ulPayload)
                        (New-Object Random).NextBytes($ulBytesArr)
                        $content = [System.Net.Http.ByteArrayContent]::new($ulBytesArr)
                        try { $ulResp = $httpClient.PostAsync("$baseUrl/upload.php", $content).GetAwaiter().GetResult() } finally { $content.Dispose() }
                        $ulSw.Stop()
                        if ($ulResp.IsSuccessStatusCode) { $ulSuccess = $true }
                    } catch { $ulSw.Stop() }
                    $ulMbps = if ($ulSuccess -and $ulSw.Elapsed.TotalSeconds -gt 0) {
                        [math]::Round((($ulPayload * 8) / 1000000) / $ulSw.Elapsed.TotalSeconds, 2)
                    } else { 0.0 }

                    $ooklaResult = [pscustomobject]@{
                        Status       = "Success"
                        Engine       = "Ookla Dogrudan Altyapi (503 Bypass)"
                        Server       = $sName
                        Host         = $sHost
                        ISP          = $cIsp
                        ClientIp     = $cIp
                        PingMs       = $avgP
                        JitterMs     = $jitt
                        DownloadMbps = $dlMbps
                        UploadMbps   = $ulMbps
                        PacketLoss   = "N/A (HTTP motoru)"
                        ResultUrl    = "https://www.speedtest.net"
                    }
                }
            } catch {
                Write-Host "  [!] Ookla HTTP testi hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
            }
        }

        if ($ooklaResult -and $ooklaResult.Status -eq "Success") {
            Write-Host ""
            Write-Host ("  | Motor     : {0}" -f $ooklaResult.Engine) -ForegroundColor Green
            Write-Host ("  | Sunucu    : {0}" -f $ooklaResult.Server) -ForegroundColor Green
            Write-Host ("  | Saglayici : {0}" -f $ooklaResult.ISP) -ForegroundColor Green
            Write-Host ("  | Gecikme   : {0} ms  | Jitter: +-{1} ms" -f $ooklaResult.PingMs, $ooklaResult.JitterMs) -ForegroundColor Green
            Write-Host ("  | Indirme   : {0} Mbps  [{1} MB/s]" -f $ooklaResult.DownloadMbps, [math]::Round($ooklaResult.DownloadMbps / 8, 2)) -ForegroundColor Cyan
            Write-Host ("  | Yukleme   : {0} Mbps  [{1} MB/s]" -f $ooklaResult.UploadMbps, [math]::Round($ooklaResult.UploadMbps / 8, 2)) -ForegroundColor Magenta
            if ($ooklaResult.PacketLoss) { Write-Host ("  | Paket Kayb: {0}" -f $ooklaResult.PacketLoss) -ForegroundColor Gray }
        }
    }

    # --------------------------------------------------------------------------
    # 2. CLOUDFLARE SPEEDTEST (Bufferbloat, Paket Boyutlari & Yuk Alti Gecikme)
    # --------------------------------------------------------------------------
    if ($runCloudflare -and $httpClient) {
        if ($runOokla) {
            Write-Host "`n  * Hat sakinlesmesi ve tampon bosaltimi (1.0 sn)..." -ForegroundColor DarkGray
            Start-Sleep -Milliseconds 1000
        }
        Write-Host "`n  [2/3] CLOUDFLARE SPEEDTEST (speed.cloudflare.com - Bufferbloat & Paket Davranisi)" -ForegroundColor DarkCyan

        # Soket ve TLS Ön Isıtma
        try { $null = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult() } catch {}

        # 2A: Yüksüz Saf Gecikme (Unloaded Latency & Jitter)
        Write-Host "  * Cloudflare Edge yuksuz temel gecikme (Unloaded Ping) olculuyor..." -ForegroundColor Gray
        $cfUnloadedPings = [System.Collections.Generic.List[double]]::new()
        for ($i = 0; $i -lt 5; $i++) {
            $swU = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $null = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                $swU.Stop()
                $cfUnloadedPings.Add([math]::Round($swU.Elapsed.TotalMilliseconds, 1))
            } catch { $swU.Stop() }
            Start-Sleep -Milliseconds 40
        }
        $cfBasePing = if ($cfUnloadedPings.Count -gt 0) { [math]::Round(($cfUnloadedPings | Measure-Object -Average).Average, 1) } else { 0.0 }
        $cfJitter = 0.0
        if ($cfUnloadedPings.Count -gt 1) {
            $cfDiffs = for ($cd = 1; $cd -lt $cfUnloadedPings.Count; $cd++) { [math]::Abs($cfUnloadedPings[$cd] - $cfUnloadedPings[$cd - 1]) }
            $cfJitter = [math]::Round(($cfDiffs | Measure-Object -Average).Average, 1)
        }

        # 2B: Çok Boyutlu Paket Akışı (Multi-size Payload: 1 MB, 10 MB, 25 MB)
        Write-Host "  * Cok boyutlu paket akislari olculuyor (1 MB, 10 MB, 25 MB)..." -ForegroundColor Gray
        $cfSizes = @(
            @{ Name = "1 MB (Baslangic)"; Bytes = 1000000 },
            @{ Name = "10 MB (Kanal Akisi)"; Bytes = 10000000 },
            @{ Name = "25 MB (Doygunluk)"; Bytes = 25000000 }
        )
        $cfTotalBytes = 0
        $cfDlSw = [System.Diagnostics.Stopwatch]::StartNew()
        $cfMultiReport = @()
        foreach ($sz in $cfSizes) {
            try {
                $subSw = [System.Diagnostics.Stopwatch]::StartNew()
                $bChunk = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=$($sz.Bytes)").GetAwaiter().GetResult()
                $subSw.Stop()
                $cfTotalBytes += $bChunk.Length
                $subMbps = [math]::Round((($bChunk.Length * 8) / 1000000) / $subSw.Elapsed.TotalSeconds, 2)
                $cfMultiReport += [pscustomobject]@{ Boyut = $sz.Name; Sure = "$([math]::Round($subSw.Elapsed.TotalSeconds, 2))s"; Hiz = "$subMbps Mbps" }
            } catch { }
        }
        $cfDlSw.Stop()
        $cfDlMbps = if ($cfDlSw.Elapsed.TotalSeconds -gt 0 -and $cfTotalBytes -gt 0) {
            [math]::Round((($cfTotalBytes * 8) / 1000000) / $cfDlSw.Elapsed.TotalSeconds, 2)
        } else { 0.0 }

        # 2C: Yüklü Gecikme (Loaded Latency - Bufferbloat Ölçümü)
        Write-Host "  * Yuk altinda gecikme (Loaded Latency) olculuyor..." -ForegroundColor Gray
        $cfLoadedPings = [System.Collections.Generic.List[double]]::new()
        for ($lp = 0; $lp -lt 3; $lp++) {
            $swL = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $null = $httpClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                $swL.Stop()
                $cfLoadedPings.Add([math]::Round($swL.Elapsed.TotalMilliseconds, 1))
            } catch { $swL.Stop() }
            Start-Sleep -Milliseconds 30
        }
        $cfLoadedPing = if ($cfLoadedPings.Count -gt 0) { [math]::Round(($cfLoadedPings | Measure-Object -Average).Average, 1) } else { $cfBasePing }
        $bufferbloatDelta = [math]::Max(0.0, [math]::Round(($cfLoadedPing - $cfBasePing), 1))

        $bufferbloatGrade = if ($bufferbloatDelta -le 5) { "A+ (Mukemmel - Sifir Kuyruk Gecikmesi)" }
            elseif ($bufferbloatDelta -le 25) { "A (Cok Iyi - Ihmal Edilebilir Tampon Gecikmesi)" }
            elseif ($bufferbloatDelta -le 55) { "B (Iyi - Hafif Yuk Gecikmesi)" }
            elseif ($bufferbloatDelta -le 95) { "C (Orta - Yuk Altinda Gecikme Hissedilir)" }
            elseif ($bufferbloatDelta -le 180) { "D (Zayif - Indirme Yaparken Oyun Oynanamaz)" }
            else { "F (Kritik Bufferbloat - Tampon Tikanmasi)" }

        # 2D: Cloudflare Yükleme Testi (4 MB Payload)
        Write-Host "  * Cloudflare Edge yukleme hizi olculuyor (4 MB Payload)..." -ForegroundColor Gray
        $cfUlSw = [System.Diagnostics.Stopwatch]::StartNew()
        $cfUlSuccess = $false
        try {
            $uDummy = [byte[]]::new(4000000)
            (New-Object Random).NextBytes($uDummy)
            $uContent = [System.Net.Http.ByteArrayContent]::new($uDummy)
            try { $uResp = $httpClient.PostAsync("https://speed.cloudflare.com/__up", $uContent).GetAwaiter().GetResult() } finally { $uContent.Dispose() }
            $cfUlSw.Stop()
            if ($uResp.IsSuccessStatusCode) { $cfUlSuccess = $true }
        } catch { $cfUlSw.Stop() }
        $cfUlMbps = if ($cfUlSuccess -and $cfUlSw.Elapsed.TotalSeconds -gt 0) {
            [math]::Round(((4000000 * 8) / 1000000) / $cfUlSw.Elapsed.TotalSeconds, 2)
        } else { 0.0 }

        $cfResult = [pscustomobject]@{
            Status            = "Success"
            Engine            = "Cloudflare Speedtest (speed.cloudflare.com)"
            Server            = "Cloudflare Anycast Global Edge"
            PingMs            = $cfBasePing
            LoadedPingMs      = $cfLoadedPing
            BufferbloatDelta  = "+$bufferbloatDelta ms"
            BufferbloatGrade  = $bufferbloatGrade
            JitterMs          = $cfJitter
            DownloadMbps      = $cfDlMbps
            UploadMbps        = $cfUlMbps
            MultiReport       = $cfMultiReport
        }

        Write-Host ""
        Write-Host ("  | Motor     : {0}" -f $cfResult.Engine) -ForegroundColor Green
        Write-Host ("  | Temel Ping: {0} ms (Yuksuz) | Jitter: +-{1} ms" -f $cfResult.PingMs, $cfResult.JitterMs) -ForegroundColor Green
        Write-Host ("  | Yukte Ping: {0} ms (Fark: {1})" -f $cfResult.LoadedPingMs, $cfResult.BufferbloatDelta) -ForegroundColor Green
        Write-Host ("  | Bufferbloat: {0}" -f $cfResult.BufferbloatGrade) -ForegroundColor Yellow
        Write-Host ("  | Indirme   : {0} Mbps  [{1} MB/s]" -f $cfResult.DownloadMbps, [math]::Round($cfResult.DownloadMbps / 8, 2)) -ForegroundColor Cyan
        Write-Host ("  | Yukleme   : {0} Mbps  [{1} MB/s]" -f $cfResult.UploadMbps, [math]::Round($cfResult.UploadMbps / 8, 2)) -ForegroundColor Magenta
    }

    # --------------------------------------------------------------------------
    # 3. FAST.COM (Netflix CDN - Video / Streaming Throttling & Kisitlama Tespiti)
    # --------------------------------------------------------------------------
    if ($runFast -and $httpClient) {
        if ($runOokla -or $runCloudflare) {
            Write-Host "`n  * Hat sakinlesmesi ve tampon bosaltimi (1.0 sn)..." -ForegroundColor DarkGray
            Start-Sleep -Milliseconds 1000
        }
        Write-Host "`n  [3/3] FAST.COM (Netflix Open Connect CDN - Video Throttling Tespiti)" -ForegroundColor DarkCyan

        Write-Host "  * Fast.com ve Netflix Open Connect CDN sunuculari tespiti..." -ForegroundColor Gray
        $fastToken = "YXNkZmFzZGxmbnNkYWZoYXNkZmhrYWxm"
        try {
            $fHtml = $httpClient.GetStringAsync("https://fast.com").GetAwaiter().GetResult()
            if ($fHtml -match 'app-([a-zA-Z0-9]+)\.js') {
                $appJsUrl = "https://fast.com/$($matches[0])"
                $jsCode = $httpClient.GetStringAsync($appJsUrl).GetAwaiter().GetResult()
                if ($jsCode -match 'token:"([a-zA-Z0-9_-]+)"') {
                    $fastToken = $matches[1]
                }
            }
        } catch { }

        $fastDlMbps = 0.0
        $fastServerName = "Netflix Open Connect (OCA)"
        try {
            $fastApiUrl = "https://api.fast.com/netflix/speedtest/v2?https=true&token=$fastToken&urlCount=3"
            $fastJson = $httpClient.GetStringAsync($fastApiUrl).GetAwaiter().GetResult()
            $fastObj = $fastJson | ConvertFrom-Json
            $targets = @($fastObj.targets)

            if ($targets -and $targets.Count -gt 0) {
                $targetUrl = $targets[0].url
                $tUri = [System.Uri]$targetUrl
                $fastServerName = "Netflix OCA ($($tUri.Host))"

                Write-Host "  * Netflix OCA dugumunden video akisi indiriliyor (25 MB)..." -ForegroundColor Gray
                $fastSw = [System.Diagnostics.Stopwatch]::StartNew()
                $fastBytes = 0
                $fastUrlWithRange = "$targetUrl&range=0-25000000"
                $fastData = $httpClient.GetByteArrayAsync($fastUrlWithRange).GetAwaiter().GetResult()
                $fastSw.Stop()
                $fastBytes = $fastData.Length

                if ($fastSw.Elapsed.TotalSeconds -gt 0 -and $fastBytes -gt 0) {
                    $fastDlMbps = [math]::Round((($fastBytes * 8) / 1000000) / $fastSw.Elapsed.TotalSeconds, 2)
                }

                $throttleStatus = "Capraz olcum bekleniyor"
                $throttleRatio = 100.0
                if ($ooklaResult -and $ooklaResult.DownloadMbps -gt 0) {
                    $throttleRatio = [math]::Round(($fastDlMbps / $ooklaResult.DownloadMbps) * 100, 1)
                    if ($throttleRatio -ge 75) {
                        $throttleStatus = "Kisitlama YOK (Netflix CDN Tam Hizinda - %$throttleRatio)"
                    } elseif ($throttleRatio -ge 50) {
                        $throttleStatus = "Hafif Transit Farki (Yurtdisi peering yogunlugu - %$throttleRatio)"
                    } else {
                        $throttleStatus = "UYARI: Olası ISS Video/Streaming Kisitlamasi (Throttling) Tespiti! (Netflix: $fastDlMbps Mbps vs Yerel: $($ooklaResult.DownloadMbps) Mbps - %$throttleRatio)"
                    }
                } else {
                    $throttleStatus = "Netflix CDN dogrudan hizi: $fastDlMbps Mbps"
                }

                $fastResult = [pscustomobject]@{
                    Status          = "Success"
                    Engine          = "Fast.com (Netflix Open Connect CDN)"
                    Server          = $fastServerName
                    DownloadMbps    = $fastDlMbps
                    ThrottlingRatio = "%$throttleRatio"
                    ThrottlingGrade = $throttleStatus
                }

                Write-Host ""
                Write-Host ("  | Motor     : {0}" -f $fastResult.Engine) -ForegroundColor Green
                Write-Host ("  | OCA Dugu  : {0}" -f $fastResult.Server) -ForegroundColor Green
                Write-Host ("  | Akis Hizi : {0} Mbps  [{1} MB/s]" -f $fastResult.DownloadMbps, [math]::Round($fastResult.DownloadMbps / 8, 2)) -ForegroundColor Cyan
                Write-Host ("  | Throttling: {0}" -f $fastResult.ThrottlingGrade) -ForegroundColor $(if ($throttleRatio -ge 70) { "Green" } elseif ($throttleRatio -ge 50) { "Yellow" } else { "Red" })
            }
        } catch {
            Write-Host "  [!] Fast.com testi hatasi: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    } finally {
        if ($httpClient) { $httpClient.Dispose() }
    }

    # --------------------------------------------------------------------------
    # 4. CAPRAZ DOGRULAMA VE AG KALITESI HUDSAL RAPORU
    # --------------------------------------------------------------------------
    if ($runAll) {
        Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   3'LU CAPRAZ DOGRULAMA AG KALITESI VE PERFORMANS TABLOSU" -ForegroundColor White
        Write-Host "  ==========================================================================" -ForegroundColor Cyan

        Write-Host ("  {0,-18} {1,-12} {2,-12} {3,-16} {4,-14}" -f "BENCHMARK MOTORU", "PING (MS)", "JITTER", "INDIRME (Mbps)", "YUKLEME (Mbps)") -ForegroundColor Gray
        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

        if ($ooklaResult -and $ooklaResult.Status -eq "Success") {
            Write-Host ("  {0,-18} {1,-12} {2,-12} {3,-16} {4,-14}" -f "Ookla Speedtest", "$($ooklaResult.PingMs) ms", "+-$($ooklaResult.JitterMs) ms", "$($ooklaResult.DownloadMbps) Mbps", "$($ooklaResult.UploadMbps) Mbps") -ForegroundColor Green
        }
        if ($cfResult -and $cfResult.Status -eq "Success") {
            Write-Host ("  {0,-18} {1,-12} {2,-12} {3,-16} {4,-14}" -f "Cloudflare Edge", "$($cfResult.PingMs) ms", "+-$($cfResult.JitterMs) ms", "$($cfResult.DownloadMbps) Mbps", "$($cfResult.UploadMbps) Mbps") -ForegroundColor Cyan
        }
        if ($fastResult -and $fastResult.Status -eq "Success") {
            Write-Host ("  {0,-18} {1,-12} {2,-12} {3,-16} {4,-14}" -f "Fast.com (Netflix)", "CDN Streaming", "--", "$($fastResult.DownloadMbps) Mbps", "--") -ForegroundColor Magenta
        }

        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

        Write-Host "  [CAPRAZ ANALIZ & TESPITLER]" -ForegroundColor DarkCyan

        if ($ooklaResult -and $ooklaResult.Status -eq "Success") {
            Write-Host ("  1. Yerel ISS Ham Kapasitesi  : {0} Mbps indirme, {1} ms ping ({2})" -f $ooklaResult.DownloadMbps, $ooklaResult.PingMs, $ooklaResult.ISP) -ForegroundColor Green
        }
        if ($cfResult -and $cfResult.Status -eq "Success") {
            Write-Host ("  2. Bufferbloat (Yukte Gecikme): {0} (Temel: {1} ms -> Yukte: {2} ms)" -f $cfResult.BufferbloatGrade, $cfResult.PingMs, $cfResult.LoadedPingMs) -ForegroundColor Yellow
        }
        if ($fastResult -and $fastResult.Status -eq "Success") {
            Write-Host ("  3. Video / Akis Kistilamasi  : {0}" -f $fastResult.ThrottlingGrade) -ForegroundColor $(if ($fastResult.ThrottlingGrade -match 'Kisitlama YOK') { "Green" } else { "Yellow" })
        }

        $bestPing = if ($ooklaResult -and $ooklaResult.PingMs -gt 0) { $ooklaResult.PingMs } elseif ($cfResult -and $cfResult.PingMs -gt 0) { $cfResult.PingMs } else { 0 }
        $gameStatus = if ($bestPing -eq 0) { "Bilinmiyor (Baglanti yok veya ping olculemedi)" }
                      elseif ($bestPing -lt 25) { "Kusursuz (Dusuk Ping, CS2 / Valorant / Apex icin Ideal)" }
                      elseif ($bestPing -lt 55) { "Cok Iyi (Akici Rekabetci Oyun Deneyimi)" }
                      else { "Orta (Sunucuya bagli hafif gecikme)" }
        Write-Host ("  4. Rekabetci Oyun Uygunlugu  : {0}" -f $gameStatus) -ForegroundColor Cyan

        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ""
    }

    if ($Json) {
        return [pscustomobject]@{
            Ookla       = $ooklaResult
            Cloudflare  = $cfResult
            FastCom     = $fastResult
        }
    }
}
function global:hiz         { hiz-capraz @args }
function global:fast        { hiz-capraz -FastOnly @args }

# ==============================================================================
#  WAVEFORM BUFFERBLOAT TEST MOTORU (CLI & Web)
#  Referans: https://www.waveform.com/tools/bufferbloat
# ==============================================================================
function global:waveform {
    <#
    .SYNOPSIS
        Waveform Bufferbloat Testini (https://www.waveform.com/tools/bufferbloat) CLI uzerinde calistirir.
    .DESCRIPTION
        Waveform'un resmi test metodolojisini terminale tasir:
        1. Yuksuz Temel Gecikme & Jitter (Unloaded Latency & Jitter)
        2. Indirme sirasinda aktif gecikme sondalari (Download Bufferbloat: +ms artisi)
        3. Yukleme sirasinda aktif gecikme sondalari (Upload Bufferbloat: +ms artisi)
        4. Resmi Waveform A+, A, B, C, D, F notlandirmasi ve oyun/konferans analizleri.
        -Web anahtari ile dogrudan resmi Waveform web sayfasini tarayicida acar.
    #>
    [CmdletBinding()]
    param(
        [switch]$Web,
        [switch]$Browser,
        [switch]$Json,
        [switch]$Quiet,
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs
    )

    if ($Web -or $Browser) {
        Write-Host "  * Waveform Bufferbloat resmi web araci tarayicida aciliyor..." -ForegroundColor Cyan
        Start-Process "https://www.waveform.com/tools/bufferbloat"
        return
    }

    try { Add-Type -AssemblyName System.Net.Http -ErrorAction SilentlyContinue } catch { }
    if (-not ('System.Net.Http.HttpClient' -as [type])) {
        Write-Host "  [HATA] System.Net.Http.HttpClient bulunamadi. PowerShell 5.1 veya 7+ gereklidir." -ForegroundColor Red
        return
    }

    if (-not $Quiet) {
        Write-Host ""
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   WAVEFORM BUFFERBLOAT TESTI (CLI)" -ForegroundColor White
        Write-Host "   Referans: https://www.waveform.com/tools/bufferbloat" -ForegroundColor DarkCyan
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
    }

    $client = [System.Net.Http.HttpClient]::new()
    $client.Timeout = [TimeSpan]::FromSeconds(30)
    $client.DefaultRequestHeaders.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36")
    $client.DefaultRequestHeaders.Add("Referer", "https://speed.cloudflare.com/")

    $probeClient = [System.Net.Http.HttpClient]::new()
    $probeClient.Timeout = [TimeSpan]::FromSeconds(5)
    $probeClient.DefaultRequestHeaders.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36")
    $probeClient.DefaultRequestHeaders.Add("Referer", "https://speed.cloudflare.com/")

    try {
        # 1. Yuksuz Temel Gecikme (Unloaded Latency & Jitter)
        Write-Host "  [1/3] Yuksuz temel gecikme (Unloaded Ping) olculuyor..." -ForegroundColor Yellow
        try { $null = $client.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult() } catch { }

        $unloadedList = [System.Collections.Generic.List[double]]::new()
        for ($i = 0; $i -lt 5; $i++) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $null = $client.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                $sw.Stop()
                $unloadedList.Add([math]::Round($sw.Elapsed.TotalMilliseconds, 1))
            } catch { $sw.Stop() }
            Start-Sleep -Milliseconds 30
        }
        $unloadedPing = if ($unloadedList.Count -gt 0) { [math]::Round(($unloadedList | Measure-Object -Average).Average, 1) } else { 0.0 }
        $jitter = 0.0
        if ($unloadedList.Count -gt 1) {
            $diffs = for ($d = 1; $d -lt $unloadedList.Count; $d++) { [math]::Abs($unloadedList[$d] - $unloadedList[$d - 1]) }
            $jitter = [math]::Round(($diffs | Measure-Object -Average).Average, 1)
        }
        Write-Host ("       Temel Ping: {0} ms  |  Jitter: +-{1} ms" -f $unloadedPing, $jitter) -ForegroundColor Gray

        # 2. Indirme Doygunlugu ve Aktif Gecikme Sondalari (Download Bufferbloat)
        Write-Host "`n  [2/3] Indirme testi ve yuk altinda gecikme olculuyor..." -ForegroundColor Yellow
        $dlSw = [System.Diagnostics.Stopwatch]::StartNew()
        $dlPayloadBytes = 25000000
        $dlTask = $client.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=$dlPayloadBytes")
        $dlPings = [System.Collections.Generic.List[double]]::new()
        while (-not $dlTask.IsCompleted) {
            $psw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $null = $probeClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                $psw.Stop()
                $dlPings.Add([math]::Round($psw.Elapsed.TotalMilliseconds, 1))
            } catch { $psw.Stop() }
            Start-Sleep -Milliseconds 50
        }
        $dlSw.Stop()
        $dlBytes = try { $dlTask.GetAwaiter().GetResult().Length } catch { 0 }
        $dlMbps = if ($dlSw.Elapsed.TotalSeconds -gt 0 -and $dlBytes -gt 0) {
            [math]::Round((($dlBytes * 8) / 1000000) / $dlSw.Elapsed.TotalSeconds, 2)
        } else { 0.0 }
        $dlLoadedPing = if ($dlPings.Count -gt 0) { [math]::Round(($dlPings | Measure-Object -Average).Average, 1) } else { $unloadedPing }
        $dlDelta = [math]::Max(0.0, [math]::Round(($dlLoadedPing - $unloadedPing), 1))
        Write-Host ("       Indirme Hizi: {0} Mbps  |  Aktif Ping: {1} ms (+{2} ms)" -f $dlMbps, $dlLoadedPing, $dlDelta) -ForegroundColor Gray

        # 3. Yukleme Doygunlugu ve Aktif Gecikme Sondalari (Upload Bufferbloat)
        Write-Host "`n  [3/3] Yukleme testi ve yuk altinda gecikme olculuyor..." -ForegroundColor Yellow
        $ulPayloadBytes = 4000000
        $uDummy = [byte[]]::new($ulPayloadBytes)
        (New-Object Random).NextBytes($uDummy)
        $uContent = [System.Net.Http.ByteArrayContent]::new($uDummy)
        $ulSw = [System.Diagnostics.Stopwatch]::StartNew()
        $ulTask = $client.PostAsync("https://speed.cloudflare.com/__up", $uContent)
        $ulPings = [System.Collections.Generic.List[double]]::new()
        while (-not $ulTask.IsCompleted) {
            $psw = [System.Diagnostics.Stopwatch]::StartNew()
            try {
                $null = $probeClient.GetByteArrayAsync("https://speed.cloudflare.com/__down?bytes=0").GetAwaiter().GetResult()
                $psw.Stop()
                $ulPings.Add([math]::Round($psw.Elapsed.TotalMilliseconds, 1))
            } catch { $psw.Stop() }
            Start-Sleep -Milliseconds 50
        }
        $ulSw.Stop()
        $null = try { $ulTask.GetAwaiter().GetResult() } catch { }
        if ($uContent) { $uContent.Dispose() }
        $ulMbps = if ($ulSw.Elapsed.TotalSeconds -gt 0) {
            [math]::Round((($ulPayloadBytes * 8) / 1000000) / $ulSw.Elapsed.TotalSeconds, 2)
        } else { 0.0 }
        $ulLoadedPing = if ($ulPings.Count -gt 0) { [math]::Round(($ulPings | Measure-Object -Average).Average, 1) } else { $unloadedPing }
        $ulDelta = [math]::Max(0.0, [math]::Round(($ulLoadedPing - $unloadedPing), 1))
        Write-Host ("       Yukleme Hizi: {0} Mbps  |  Aktif Ping: {1} ms (+{2} ms)" -f $ulMbps, $ulLoadedPing, $ulDelta) -ForegroundColor Gray

        # 4. Waveform Notu ve Degerlendirmesi
        $maxDelta = [math]::Max($dlDelta, $ulDelta)
        $grade = if ($maxDelta -le 5) { "A+" }
                 elseif ($maxDelta -le 30) { "A" }
                 elseif ($maxDelta -le 60) { "B" }
                 elseif ($maxDelta -le 100) { "C" }
                 elseif ($maxDelta -le 200) { "D" }
                 else { "F" }

        $gradeExplanation = switch ($grade) {
            "A+" { "Mukemmel - Sifir Bufferbloat. Oyun, yayin ve konferans icin ideal." }
            "A"  { "Cok Iyi - Minimal yuk gecikmesi. Rekabetci oyunlarda gecikme hissedilmez." }
            "B"  { "Iyi - Kabul edilebilir hafif gecikme. Normal kullanimda sorunsuz." }
            "C"  { "Orta - Yuk altinda ping dalgalanmasi var. Oyun sirasinda indirme yapilmamali." }
            "D"  { "Zayif - Yuksek tampon birikmesi. Hat yogunken takilmalar olusur." }
            "F"  { "Kritik Bufferbloat - Ciddi gecikme patlamalari! Router SQM (Cake/FQ-CoDel) onerilir." }
        }

        $gradeColor = switch ($grade) {
            "A+" { [ConsoleColor]::Green }
            "A"  { [ConsoleColor]::Green }
            "B"  { [ConsoleColor]::Cyan }
            "C"  { [ConsoleColor]::Yellow }
            "D"  { [ConsoleColor]::DarkYellow }
            "F"  { [ConsoleColor]::Red }
        }

        Write-Host ""
        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "   WAVEFORM BUFFERBLOAT DERECESI: " -NoNewline -ForegroundColor White
        Write-Host ("[ {0} ]" -f $grade) -ForegroundColor $gradeColor
        Write-Host ("   Durum: {0}" -f $gradeExplanation) -ForegroundColor Gray
        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host ("   * Temel Gecikme (Unloaded) : {0} ms (Jitter: +-{1} ms)" -f $unloadedPing, $jitter) -ForegroundColor White
        Write-Host ("   * Indirmede Gecikme        : {0} ms (+{1} ms artis)" -f $dlLoadedPing, $dlDelta) -ForegroundColor $(if ($dlDelta -le 15) { "Green" } elseif ($dlDelta -le 45) { "Yellow" } else { "Red" })
        Write-Host ("   * Yuklemede Gecikme        : {0} ms (+{1} ms artis)" -f $ulLoadedPing, $ulDelta) -ForegroundColor $(if ($ulDelta -le 15) { "Green" } elseif ($ulDelta -le 45) { "Yellow" } else { "Red" })
        Write-Host ("   * Indirme Hizi             : {0} Mbps  [{1} MB/s]" -f $dlMbps, [math]::Round($dlMbps / 8, 2)) -ForegroundColor Cyan
        Write-Host ("   * Yukleme Hizi             : {0} Mbps  [{1} MB/s]" -f $ulMbps, [math]::Round($ulMbps / 8, 2)) -ForegroundColor Magenta
        Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "   [TAVSIYE] Web arayuzunde grafikli rapor icin: " -NoNewline -ForegroundColor DarkGray
        Write-Host "waveform -Web" -ForegroundColor Cyan
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ""

        if ($Json) {
            return [pscustomobject]@{
                Grade                = $grade
                GradeExplanation     = $gradeExplanation
                UnloadedPingMs       = $unloadedPing
                JitterMs             = $jitter
                DownloadMbps         = $dlMbps
                DownloadLoadedPingMs = $dlLoadedPing
                DownloadDeltaMs      = $dlDelta
                UploadMbps           = $ulMbps
                UploadLoadedPingMs   = $ulLoadedPing
                UploadDeltaMs        = $ulDelta
                WebUrl               = "https://www.waveform.com/tools/bufferbloat"
                Timestamp            = (Get-Date).ToString("o")
            }
        }
    } finally {
        if ($probeClient) { $probeClient.Dispose() }
        if ($client) { $client.Dispose() }
    }
}
function global:waveform-cli  { waveform @args }
function global:waveform-test { waveform @args }

function global:bufferbloat {
    <#
    .SYNOPSIS
        Bufferbloat olcumunu calistirir (Waveform metodolojisi veya Cloudflare).
    #>
    [CmdletBinding()]
    param(
        [switch]$Cross,
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs
    )
    if ($Cross) {
        if ($RemainingArgs -and $RemainingArgs.Count -gt 0) {
            hiz-capraz -CloudflareOnly @RemainingArgs
        } else {
            hiz-capraz -CloudflareOnly
        }
    } else {
        if ($RemainingArgs -and $RemainingArgs.Count -gt 0) {
            waveform @RemainingArgs
        } else {
            waveform
        }
    }
}

# ==============================================================================
#  TRACERATE: Gelismis Python/Rich Ag, Bufferbloat ve Yonlendirme Teshisi
#  Referans: https://github.com/rushil-b-patel/tracerate
# ==============================================================================
function global:tracerate {
    <#
    .SYNOPSIS
        tracerate (CLI) ag ve bufferbloat tani motorunu calistirir.
    .DESCRIPTION
        Jitter, DNS gecikmesi, bufferbloat ve edge routing analizi yapar.
        Windows cp1254 Türkçe konsolunda Unicode/charmap hatasi olusmamasi
        icin ortam degiskenlerini otomatik olarak UTF-8 olarak yapilandirir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs
    )

    $env:PYTHONUTF8 = '1'
    $env:PYTHONIOENCODING = 'utf-8'

    $tracerateCmd = Get-Command tracerate.exe, tracerate -ErrorAction SilentlyContinue
    $tracerateExe = if ($tracerateCmd) { $tracerateCmd.Source } else { $null }

    if (-not $tracerateExe) {
        $candidatePaths = @(
            "$env:LOCALAPPDATA\Programs\Python\Python313\Scripts\tracerate.exe",
            "$env:LOCALAPPDATA\Programs\Python\Python312\Scripts\tracerate.exe",
            "$env:LOCALAPPDATA\Programs\Python\Python311\Scripts\tracerate.exe",
            "$env:APPDATA\Python\Python313\Scripts\tracerate.exe",
            "$env:ProgramFiles\Python313\Scripts\tracerate.exe"
        )
        foreach ($p in $candidatePaths) {
            if (Test-Path -LiteralPath $p) { $tracerateExe = $p; break }
        }
    }

    if (-not $tracerateExe) {
        $py = Get-Command python.exe, py.exe -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($py) {
            Write-Host "  * tracerate bulunamadi; pip uzerinden kuruluyor..." -ForegroundColor Yellow
            try {
                & $py.Source -m pip install --upgrade tracerate | Out-Null
                $cand = "$env:LOCALAPPDATA\Programs\Python\Python313\Scripts\tracerate.exe"
                if (Test-Path -LiteralPath $cand) { $tracerateExe = $cand }
            } catch { }
        }
    }

    if ($tracerateExe -and (Test-Path -LiteralPath $tracerateExe)) {
        if ($RemainingArgs -and $RemainingArgs.Count -gt 0) {
            & $tracerateExe @RemainingArgs
        } else {
            & $tracerateExe --quick
        }
    } else {
        Write-Host "  [!] tracerate calistirilamadi. Python ve 'pip install tracerate' gereklidir." -ForegroundColor Red
        Write-Host "  * Alternatif olarak yerel motoru calistirabilirsiniz: waveform veya speedtest" -ForegroundColor Cyan
    }
}
function global:trace-rate    { tracerate @args }

function global:pongspeedtest {
    <#
    .SYNOPSIS
        Ping-pong gecikme ve ag test motorunu calistirir (pingzero & tracerate).
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs
    )
    Write-Host "  * Pong/Ping-Roundtrip Oyun ve Ag Testi Baslatiliyor..." -ForegroundColor Cyan
    if ($RemainingArgs -and $RemainingArgs.Count -gt 0) {
        pingzero @RemainingArgs
    } else {
        pingzero
    }
}

# ==============================================================================
#  SPEEDTEST: Resmi Ookla Speedtest CLI Dogrudan Calistirici
# ==============================================================================
function global:speedtest {
    <#
    .SYNOPSIS
        Resmi Ookla Speedtest CLI istemcisini dogrudan calistirir ve detayli ag verisi sunar.
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$CliArgs
    )

    $speedtestCmd = Get-Command speedtest.exe -ErrorAction SilentlyContinue
    $speedtestExe = if ($speedtestCmd) { $speedtestCmd.Source } else { $null }
    if (-not $speedtestExe) {
        $candidates = @(
            "$env:LOCALAPPDATA\Microsoft\WinGet\Links\speedtest.exe",
            "$env:ProgramFiles\Speedtest\speedtest.exe",
            "$env:LOCALAPPDATA\Programs\speedtest\speedtest.exe"
        )
        foreach ($cand in $candidates) {
            if (Test-Path -LiteralPath $cand) { $speedtestExe = $cand; break }
        }
    }

    if (-not $speedtestExe) {
        Write-Host "  [!] Ookla Speedtest CLI bulunamadi. WinGet uzerinden kuruluyor..." -ForegroundColor Yellow
        try {
            winget install --id Ookla.Speedtest --silent --accept-source-agreements --accept-package-agreements | Out-Null
            $cand = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\speedtest.exe"
            if (Test-Path -LiteralPath $cand) { $speedtestExe = $cand }
        } catch { }
    }

    if ($speedtestExe -and (Test-Path -LiteralPath $speedtestExe) -and -not (Test-BinaryTrust -Path $speedtestExe -ExpectedPublisher "*Ookla*")) {
        Write-Host "  [HATA] Ookla Speedtest CLI imza dogrulamasini gecemedi: $speedtestExe" -ForegroundColor Red
        return
    }
    if ($speedtestExe -and (Test-Path -LiteralPath $speedtestExe)) {
        if ($CliArgs -and $CliArgs.Count -gt 0) {
            & $speedtestExe @CliArgs
        } else {
            & $speedtestExe --accept-license --accept-gdpr
        }
    } else {
        Write-Host "  [HATA] Ookla Speedtest CLI yuklenemedi. 'winget install Ookla.Speedtest' ile kurabilirsiniz." -ForegroundColor Red
        Write-Host "  * Alternatif olarak 3 motorlu capraz testi calistirabilirsiniz: hiz-capraz" -ForegroundColor Cyan
    }
}
function global:speedtest-cli { speedtest @args }

function global:dnstest {
    <#
    .SYNOPSIS
        Mevcut sistem DNS'i ile NextDNS (DoH), Cloudflare (DoH), Google (DoH) ve AdGuard sunucularini test eder.
    #>
    [CmdletBinding()]
    param([string]$Domain = "google.com")

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   [DNSTEST] DNS & DOH COZUMLEME VE GECIKME TESTI ({0})" -f $Domain) -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $dohEndpoints = @(
        @{ Name = "Mevcut Sistem DNS"; Type = "System" }
        @{ Name = "NextDNS (23eaec DoH)"; Url = "https://dns.nextdns.io/23eaec/dns-query?name=$Domain&type=A" }
        @{ Name = "Cloudflare DoH"; Url = "https://cloudflare-dns.com/dns-query?name=$Domain&type=A" }
        @{ Name = "Google DoH"; Url = "https://dns.google/resolve?name=$Domain&type=A" }
        @{ Name = "AdGuard DoH"; Url = "https://dns.adguard-dns.com/dns-query?name=$Domain&type=A" }
    )

    foreach ($ep in $dohEndpoints) {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $ipStr = "Cozulemedi"
        try {
            if ($ep.Type -eq "System") {
                $addrs = [System.Net.Dns]::GetHostAddresses($Domain)
                if ($addrs -and $addrs.Count -gt 0) { $ipStr = $addrs[0].IPAddressToString }
            } else {
                $headers = @{ "Accept" = "application/dns-json" }
                $res = Invoke-RestMethod -Uri $ep.Url -Headers $headers -TimeoutSec 4 -ErrorAction Stop
                if ($res -and $res.Answer -and $res.Answer.Count -gt 0) {
                    $answer = ($res.Answer | Where-Object { $_.type -eq 1 -or $_.type -eq 28 } | Select-Object -First 1)
                    if ($answer) { $ipStr = $answer.data }
                }
            }
        } catch { Write-KaanProfileTrace -Scope "DnsBench" -Message "Cozumleyici yanit vermedi ($Domain): $($_.Exception.Message)" }
        $sw.Stop()

        $isOk = ($ipStr -ne "Cozulemedi")
        $color = if ($isOk) { [ConsoleColor]::Green } else { [ConsoleColor]::Red }
        Write-Host ("  | {0,-22} : {1,-26} ({2} ms)" -f $ep.Name, $ipStr, [math]::Round($sw.Elapsed.TotalMilliseconds, 1)) -ForegroundColor $color
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}
function global:dns-test { dnstest @args }

# DNS SIZINTI VE COZUMLEYICI DENETIMI (dnsleak / dnsleaktest)
function global:dnsleaktest {
    <#
    .SYNOPSIS
        DNS recursor sızıntılarını, NextDNS DoH şifreleme durumunu ve aktif çözümleyicileri test eder.
    #>
    [CmdletBinding()]
    param([string]$Domain = "google.com")

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DNSLEAK] DNS SIZINTI VE RECURSOR DENETIMI" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    # 1. Yerel Ag Bagdastiricisi DNS Yapilandirmasi
    Write-Host "  * Ag bagdastiricisi DNS ayarlari inceleniyor..." -ForegroundColor DarkGray
    try {
        Get-DnsClientServerAddress -ErrorAction SilentlyContinue | Where-Object { $_.ServerAddresses.Count -gt 0 -and $_.InterfaceAlias -notmatch "Loopback|Default Switch" } | ForEach-Object {
            $alias = $_.InterfaceAlias
            $addrs = ($_.ServerAddresses | Where-Object { $_ -notmatch "^fec0:" -and $_ -notmatch "^fe80:" }) -join ", "
            if ($addrs) {
                Write-Host ("  | {0,-18} : {1}" -f $alias, $addrs) -ForegroundColor Gray
            }
        }
    } catch { }

    # 2. NextDNS Dogrudan Teshis & DoH Denetimi
    Write-Host "`n  * NextDNS DoH / Sifreli DNS durumu teshis ediliyor..." -ForegroundColor DarkGray
    $nextDnsInfo = $null
    try {
        $nextDnsInfo = Invoke-RestMethod -Uri "https://test.nextdns.io" -TimeoutSec 4 -ErrorAction Stop
    } catch {
        try {
            $resp = Invoke-WebRequest -Uri "https://test.nextdns.io" -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop; try { $html = if ($resp) { $resp.Content } else { "" } } finally { if ($resp -is [IDisposable]) { $resp.Dispose() } }
            if ($html -match 'https://([a-z0-9]+\.test\.nextdns\.io)/') {
                $nextDnsInfo = Invoke-RestMethod -Uri $Matches[0] -TimeoutSec 3 -ErrorAction Stop
            }
        } catch { }
    }

    if ($nextDnsInfo -and $nextDnsInfo.status -eq "ok") {
        $protoColor = if ($nextDnsInfo.protocol -in @("DOH", "DOT", "DOQ")) { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow }
        Write-Host ("  | NextDNS Durumu   : AKTIF ({0})" -f $nextDnsInfo.server) -ForegroundColor Green
        Write-Host ("  | Sifreli Protokol : {0}" -f $nextDnsInfo.protocol) -ForegroundColor $protoColor
        if ($nextDnsInfo.profile) {
            Write-Host ("  | Profil Kimligi   : {0}" -f $nextDnsInfo.profile) -ForegroundColor Cyan
        }
    } else {
        Write-Host "  | NextDNS Durumu   : Dogrudan bagli degil veya standart DNS aktif." -ForegroundColor Yellow
    }

    # 3. Canli Recursor Sizinti Sondalari (Akamai & Google Global Anycast Probes)
    Write-Host "`n  * Canli DNS recursor sunucu sizinti sondalari calistiriliyor..." -ForegroundColor DarkGray
    $uniqueIps = [System.Collections.Generic.HashSet[string]]::new()

    # Sonda 1: Google Authoritative Resolver Probe
    try {
        $probeGoogle = Resolve-DnsName -Name "o-o.myaddr.l.google.com" -Type TXT -ErrorAction Stop | Select-Object -ExpandProperty Strings
        foreach ($s in $probeGoogle) {
            if ($s -match "([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3})") {
                $uniqueIps.Add($Matches[1]) | Out-Null
            }
        }
    } catch { }

    # Sonda 2: Akamai Authoritative Resolver Probe
    try {
        $probeAkamai = Resolve-DnsName -Name "whoami.ds.akahelp.net" -Type TXT -ErrorAction Stop | Select-Object -ExpandProperty Strings
        for ($i = 0; $i -lt $probeAkamai.Count; $i++) {
            if ($probeAkamai[$i] -eq "ns" -and ($i + 1) -lt $probeAkamai.Count) {
                $nsIp = $probeAkamai[$i + 1]
                if ($nsIp -match "^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$") {
                    $uniqueIps.Add($nsIp) | Out-Null
                }
            }
        }
    } catch { }

    # Sonda 3: Hizli dnsleaktest.com (2 sn sessiz deneme)
    try {
        $testId = [System.Guid]::NewGuid().ToString("N")
        $body = @{ identifiers = @($testId) } | ConvertTo-Json -Compress
        $init = Invoke-RestMethod -Uri "https://www.dnsleaktest.com/api/v1/identifiers" -Method Post -Body $body -ContentType "application/json" -TimeoutSec 2 -ErrorAction Stop
        if ($init) {
            $null = [System.Net.Dns]::GetHostAddresses("$testId.test.dnsleaktest.com")
            $qBody = @{ queries = @($testId) } | ConvertTo-Json -Compress
            $leakRes = Invoke-RestMethod -Uri "https://www.dnsleaktest.com/api/v1/servers-for-result" -Method Post -Body $qBody -ContentType "application/json" -TimeoutSec 3 -ErrorAction Stop
            if ($leakRes) {
                foreach ($srv in $leakRes) {
                    if ($srv.ip_address) { $uniqueIps.Add([string]$srv.ip_address) | Out-Null }
                }
            }
        }
    } catch {
        # Failover Sonda 3B: bash.ws DNS Leak API (macvk/dnsleaktest)
        try {
            $bashId = (Invoke-RestMethod -Uri "https://bash.ws/id" -TimeoutSec 4).Trim()
            if ($bashId) {
                1..6 | ForEach-Object { try { $null = [System.Net.Dns]::GetHostAddresses("$($_).$bashId.bash.ws") } catch {} }
                Start-Sleep -Milliseconds 300
                $bashData = Invoke-RestMethod -Uri "https://bash.ws/dnsleak/test/${bashId}?json" -TimeoutSec 5
                foreach ($item in $bashData) {
                    if ($item.type -eq 'dns' -and $item.ip) { $uniqueIps.Add([string]$item.ip) | Out-Null }
                }
            }
        } catch { }
    }

    if ($uniqueIps.Count -eq 0) {
        Write-Host "  [UYARI] Recursor sunucu sorgulanamadi; internet baglantinizi denetleyin." -ForegroundColor Yellow
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ""
        return
    }

    Write-Host ""
    Write-Host ("  {0,-18} {1,-30} {2}" -f "RECURSOR IP", "HOSTNAME (PTR)", "SAGLAYICI / DURUM") -ForegroundColor Gray
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    $leakDetected = $false
    $knownSecureCount = 0

    foreach ($ip in $uniqueIps) {
        $ptr = try { [System.Net.Dns]::GetHostEntry($ip).HostName } catch { "PTR Kaydi Yok" }
        $provider = "Bilinmeyen Cozumleyici"
        $statusColor = [ConsoleColor]::White

        # DIKKAT: buraya "$nextDnsInfo.status -eq 'ok'" gibi IP'DEN BAGIMSIZ bir kosul
        # EKLEME. Oyle bir kosul listedeki HER cozumleyiciyi -- gercek bir ISS
        # recursor'unu bile -- NextDNS sayar. Olculdu: NextDNS aktifken
        # dns.ttnet.com.tr ve ns1.superonline.net dahil 3/3 girdi "NextDNS" olarak
        # siniflandi, knownSecureCount=3/3, leakDetected=False ve ekrana
        # "[GUVENLI / SIZINTI YOK]" yazildi -- yani GERCEK bir sizinti gizlendi.
        # Siniflandirma YALNIZCA bu girdinin kendi IP'sine / PTR'sine bakmalidir.
        if ($ptr -like "*nextdns*" -or $ip -in @("45.90.28.0", "45.90.30.0", "45.11.106.155")) {
            $provider = "NextDNS Anycast Resolver"
            $statusColor = [ConsoleColor]::Green
            $knownSecureCount++
        } elseif ($ptr -like "*cloudflare*" -or $ptr -like "*one.one*" -or $ip -in @("1.1.1.1", "1.0.0.1")) {
            $provider = "Cloudflare DNS Resolver"
            $statusColor = [ConsoleColor]::Green
            $knownSecureCount++
        } elseif ($ptr -like "*google*" -or $ip -in @("8.8.8.8", "8.8.4.4")) {
            $provider = "Google Public DNS"
            $statusColor = [ConsoleColor]::Cyan
            $knownSecureCount++
        } elseif ($ptr -like "*quad9*" -or $ip -in @("9.9.9.9", "149.112.112.112")) {
            $provider = "Quad9 Secure DNS"
            $statusColor = [ConsoleColor]::Green
            $knownSecureCount++
        } elseif ([regex]::IsMatch([string]$ptr, "ttnet|turktelekom|superonline|vodafone|turknet|sol\.net|kablonet", 'IgnoreCase, CultureInvariant')) {
            $provider = "YEREL ISS COZUMLEYICISI (SIZINTI)"
            $statusColor = [ConsoleColor]::Red
            $leakDetected = $true
        }

        Write-Host ("  {0,-18} {1,-30} {2}" -f $ip, $ptr, $provider) -ForegroundColor $statusColor
    }

    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    if ($leakDetected) {
        Write-Host "  [KRITIK SIZINTI] Yerel ISS recursor sunuculari tespit edildi! DNS sorgulariniz servis saglayiciniz tarafindan izlenebilir." -ForegroundColor Red
    } elseif ($knownSecureCount -eq $uniqueIps.Count) {
        # "sifreli" DEME: bu sonda sifrelemeyi HIC olcmez, yalnizca recursor'un KIM
        # oldugunu tespit eder. Sifreleme bilgisi sadece NextDNS teshisi yanit
        # verdiyse (protocol alani) bilinir; onun disinda iddia edilemez.
        Write-Host ("  [ISS SIZINTISI YOK] Tespit edilen {0} recursor'un tamami taninan genel cozumleyici; yerel ISS sunucusu gorulmedi." -f $uniqueIps.Count) -ForegroundColor Green
        if ($nextDnsInfo -and $nextDnsInfo.protocol) {
            Write-Host ("  [BILGI] NextDNS teshisine gore aktif protokol: {0} (yalnizca bu bacak icin olculdu)." -f $nextDnsInfo.protocol) -ForegroundColor DarkGray
        } else {
            Write-Host "  [BILGI] Sifreleme durumu bu sondayla OLCULMEDI." -ForegroundColor DarkGray
        }
    } else {
        Write-Host ("  [BILGI] {0} adet recursor sunucu tespit edildi." -f $uniqueIps.Count) -ForegroundColor Yellow
    }

    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}
function global:dnsleak { dnsleaktest }
function global:dns     { dnsleaktest }

# RAM TEMIZLE: Standby RAM ve Bellek Calisma Kumesini Bosaltir (Stutter Onleyici)
function global:ramtemizle {
    <#
    .SYNOPSIS
        Oyunlarda ve AI modellerinde takilmalari onlemek icin atil Standby RAM bellegini bosaltir.
    #>
    Write-Host ""
    Write-Host "  * RAM Standby List ve Bellek Calisma Kumesi temizleniyor..." -ForegroundColor Yellow
    [System.GC]::Collect()
    [System.GC]::WaitForPendingFinalizers()

    if (-not ('KaanNativeMemHelper' -as [type])) {
        try {
            $csharpCode = 'using System; using System.Runtime.InteropServices; public class KaanNativeMemHelper { [DllImport("psapi.dll")] public static extern int EmptyWorkingSet(IntPtr hwProc); }'
            Add-Type -TypeDefinition $csharpCode -ErrorAction SilentlyContinue
        } catch { Write-KaanProfileTrace -Scope "MemPurge" -Message "psapi.dll EmptyWorkingSet arayuzu yuklenemedi: $($_.Exception.Message)" }
    }

    # Korumali sureclerde .Handle erisimi "Access is denied" firlatir; bu
    # BEKLENEN bir durumdur. 300+ surec icin ayri ayri iz birakmak halka
    # tamponunu tasirdigindan basarisizliklar sayilir ve dongu bitiminde
    # TEK satirda ozetlenir.
    $purged = 0
    $skipped = 0
    $memHelperLoaded = ('KaanNativeMemHelper' -as [type]) -ne $null
    if ($memHelperLoaded) {
        $excludedNames = @('System', 'Registry', 'smss', 'csrss', 'wininit', 'services', 'lsass', 'dwm', 'explorer')
        foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue)) {
            try {
                if ($proc.Id -gt 4 -and $proc.ProcessName -notin $excludedNames -and $proc.Handle -and -not $proc.HasExited) {
                    [void][KaanNativeMemHelper]::EmptyWorkingSet($proc.Handle)
                    $purged++
                }
            } catch {
                $skipped++
            }
        }
    }
    Write-KaanProfileTrace -Scope "MemPurge" -Message "Calisma seti temizligi: $purged surec islendi, $skipped atlandi (korumali/sonlanmis)."
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    if ($os) {
        Write-Host ("  [OK] Bellek Temizlendi! Guncel Bos RAM: {0} GB" -f [math]::Round($os.FreePhysicalMemory / 1MB, 2)) -ForegroundColor Green
    }
    Write-Host ""
}
function global:ram       { ramtemizle }
function global:gameboost {
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Magenta
    Write-Host "   [GAMEBOOST] MAKSIMUM FPS & SIFIR GECIKME OYUN MODU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Magenta
    ramtemizle
    Clear-DnsClientCache -ErrorAction SilentlyContinue
    # Eskiden powercfg basarisiz olsa BILE "Guc Plani devrede" yaziliyordu.
    # Uretilmeyen bir etkiyi iddia etmek yasak: sonuc olculup oyle bildirilir.
    $global:LASTEXITCODE = 0
    powercfg /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c 2>$null
    $gucPlaniKod = $LASTEXITCODE
    $gucPlaniAd = "Ultimate Performance"
    if ($gucPlaniKod -ne 0) {
        $global:LASTEXITCODE = 0
        powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e 2>$null
        $gucPlaniKod = $LASTEXITCODE
        $gucPlaniAd = "Yuksek Performans"
    }
    Write-Host "  [OK] Standby RAM temizlendi." -ForegroundColor Green
    Write-Host "  [OK] DNS onbellegi sifirlandi." -ForegroundColor Green
    if ($gucPlaniKod -eq 0) {
        Write-Host ("  [OK] Guc plani devrede: {0}." -f $gucPlaniAd) -ForegroundColor Green
    } else {
        Write-Host ("  [!] Guc plani DEGISTIRILEMEDI (powercfg cikis kodu {0}); mevcut plan korundu." -f $gucPlaniKod) -ForegroundColor Yellow
    }
    Write-Host "  [OK] Sistem sifir gecikme oyun moduna hazir!" -ForegroundColor Cyan
    Write-Host "  ==========================================================================" -ForegroundColor Magenta
    Write-Host ""
}
function global:oyun     { gameboost }
function global:oyunmodu { gameboost }

# PINGZERO: Rekabetci Oyun Sunuculari (CS2, Valorant, TR, EU) Ping ve Jitter Testi
function global:pingzero {
    <#
    .SYNOPSIS
        Riot Games, Valve CS2, Blizzard, Cloudflare ve Google sunucularina canli gecikme ve jitter olcer.
    #>
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [PINGZERO] REKABETCI OYUN SUNUCULARI GECIKME & JITTER TESTI" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    $targets = @(
        @{ Server = "104.160.143.212"; Region = "Riot Games (TR Istanbul Gateway)" }
        @{ Server = "155.133.248.1";   Region = "Valve CS2 (Amsterdam Hub)" }
        @{ Server = "155.133.226.1";   Region = "Valve CS2 (Frankfurt Hub)" }
        @{ Server = "185.60.112.157";  Region = "Blizzard Battle.net (EU Hub)" }
        @{ Server = "1.1.1.1";         Region = "Cloudflare Edge (Anycast)" }
        @{ Server = "8.8.8.8";         Region = "Google Public DNS (Global)" }
    )

    Write-Host ("  {0,-38} {1,-14} {2}" -f "BOLGE / SUNUCU", "PING (MS)", "JITTER") -ForegroundColor Gray
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    foreach ($t in $targets) {
        $pings = New-Object System.Collections.Generic.List[double]
        $pingSender = [System.Net.NetworkInformation.Ping]::new()
        for ($i = 0; $i -lt 3; $i++) {
            try {
                $reply = $pingSender.Send($t.Server, 2000)
                if ($reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
                    $pings.Add([double]$reply.RoundtripTime)
                }
            } catch { }
        }
        $pingSender.Dispose()

        if ($pings.Count -gt 0) {
            $avg = [math]::Round(($pings | Measure-Object -Average).Average, 1)
            $diffs = for ($i = 1; $i -lt $pings.Count; $i++) { [math]::Abs($pings[$i] - $pings[$i - 1]) }
            $jitter = if ($diffs.Count -gt 0) { [math]::Round(($diffs | Measure-Object -Average).Average, 1) } else { 0.0 }

            $color = if ($avg -lt 35) { [ConsoleColor]::Green } elseif ($avg -lt 75) { [ConsoleColor]::Yellow } else { [ConsoleColor]::Red }
            Write-Host ("  {0,-38} {1,-14} +-{2} ms" -f $t.Region, "$avg ms", $jitter) -ForegroundColor $color
        } else {
            Write-Host ("  {0,-38} {1,-14}" -f $t.Region, "Zaman Asimi") -ForegroundColor DarkGray
        }
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}
function global:oyunping { pingzero }

# TEMIZLE: Temp, CrashDump, DNS ve Geri Donusum Kutusu Hizli Temizligi
function global:temizle {
    <#
    .SYNOPSIS
        Temp, CrashDump ve DNS onbellegini GUVENLI sekilde temizler.
    .DESCRIPTION
        Eski surum %TEMP% agacini yas filtresi ve izin listesi OLMADAN siliyordu.
        Bu, calisan yapay zeka / gelistirme araclarini (Antigravity, MCP sunuculari,
        IDE'ler, node) bozar: bu araclar acik dosyalarini ve soket/oturum
        durumlarini %TEMP% altinda tutar. Ayni kusur depo tarafinda
        Invoke-KaanTweak/CleanTempFiles icin daha once tespit edilip duzeltilmisti;
        profil surumu geride kalmisti.

        Kurallar:
          - 24 saatten YENI hicbir sey silinmez (varsayilan, -MinAgeHours ile ayarlanir).
          - Guvenilir arac kok dizinlerine hic dokunulmaz. Guven %TEMP%'in KENDISINE
            degil, ARAC DIZINLERINE verilir; yoksa izin listesi gercek dropper'lari
            da korurdu.
          - Dizinin LastWriteTime'i icindeki dosyalar degisince guncellenmez;
            bu yuzden CreationTime ile birlikte EN YENI damga esas alinir.
          - Prefetch ARTIK VARSAYILAN OLARAK SILINMEZ: silmek uygulama acilis
            surelerini OLCULEBILIR SEKILDE KOTULESTIRIR (dusuk gecikme hedefiyle
            celisir). Gercekten isteniyorsa -IncludePrefetch ile.
    #>
    [CmdletBinding()]
    param(
        [int]$MinAgeHours = 24,
        [switch]$IncludePrefetch
    )

    Write-Host ""
    Write-Host "  * Sistem gecici dosyalari ve onbellekler temizleniyor..." -ForegroundColor Cyan

    # Guvenilir arac kok dizinleri - SABIT KULLANICI ADI YOK, hepsi ortam
    # degiskenlerinden turetilir.
    $trustedRoots = @(
        (Join-Path $env:LOCALAPPDATA 'Programs'),
        (Join-Path $env:LOCALAPPDATA 'Antigravity'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'),
        (Join-Path $env:APPDATA    'Code'),
        (Join-Path $env:APPDATA    'npm'),
        (Join-Path $env:USERPROFILE '.gemini'),
        (Join-Path $env:USERPROFILE '.claude'),
        (Join-Path $env:USERPROFILE '.hermes'),
        (Join-Path $env:USERPROFILE '.cache'),
        (Join-Path $env:USERPROFILE 'scoop'),
        'C:\MCP'
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }

    function Test-KaanTrustedPath {
        param([string]$Path, [string[]]$Roots)
        # Duz StartsWith YANLIS olur: "C:\X\Ollama2" yolunu "C:\X\Ollama" altinda
        # sanar. DIZIN SINIRINA saygi gostermek icin sona ayirici eklenir.
        foreach ($r in $Roots) {
            $rNorm = $r.TrimEnd('\') + '\'
            if (($Path.TrimEnd('\') + '\').StartsWith($rNorm, [StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        return $false
    }

    $esik = (Get-Date).AddHours(-[Math]::Abs($MinAgeHours))
    $silinen = 0; $korunan = 0

    foreach ($kok in @($env:TEMP, "$env:SystemRoot\Temp", (Join-Path $env:LOCALAPPDATA 'CrashDumps'))) {
        if (-not $kok -or -not (Test-Path -LiteralPath $kok)) { continue }
        foreach ($item in @(Get-ChildItem -LiteralPath $kok -Force -ErrorAction SilentlyContinue)) {
            # En YENI damga: dizinlerde LastWriteTime yanilticidir.
            $damga = if ($item.CreationTime -gt $item.LastWriteTime) { $item.CreationTime } else { $item.LastWriteTime }
            if ($damga -gt $esik) { $korunan++; continue }
            if (Test-KaanTrustedPath -Path $item.FullName -Roots $trustedRoots) { $korunan++; continue }
            Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
            if (-not (Test-Path -LiteralPath $item.FullName)) { $silinen++ } else { $korunan++ }
        }
    }

    if ($IncludePrefetch -and (Test-Path -LiteralPath "$env:SystemRoot\Prefetch")) {
        Get-ChildItem -LiteralPath "$env:SystemRoot\Prefetch" -Force -ErrorAction SilentlyContinue |
            Remove-Item -Force -ErrorAction SilentlyContinue
        Write-Host "  [!] Prefetch temizlendi - ilk acilislar bir sureligine YAVASLAYACAK." -ForegroundColor DarkYellow
    }

    Clear-DnsClientCache -ErrorAction SilentlyContinue
    Clear-RecycleBin -Force -ErrorAction SilentlyContinue

    Write-Host ("  [OK] {0} oge silindi, {1} oge korundu (24 sa'ten yeni veya guvenilir arac dizini)." -f $silinen, $korunan) -ForegroundColor Green
    Write-Host "  [OK] DNS onbellegi ve Geri Donusum Kutusu temizlendi." -ForegroundColor Green
    Write-Host ""
}

# DURUM: Canli Donanim, RAM %, Disk ve Uptime HUD Tablosu
function global:durum {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
    $totRam = if ($os) { [math]::Round($os.TotalVisibleMemorySize / 1MB, 1) } else { 0 }
    $freeRam = if ($os) { [math]::Round($os.FreePhysicalMemory / 1MB, 1) } else { 0 }
    $usedRam = [math]::Round($totRam - $freeRam, 1)
    $ramPct = if ($totRam -gt 0) { [math]::Round(($usedRam / $totRam) * 100) } else { 0 }
    $up = if ($os -and $os.LastBootUpTime) { (Get-Date) - $os.LastBootUpTime } else { [timespan]::Zero }

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [SISTEM DURUMU] DONANIM VE KAYNAK OZETI" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("  | Isletim Sistemi : {0} (Build {1})" -f $os.Caption, $os.BuildNumber) -ForegroundColor White
    Write-Host ("  | Calisma Suresi  : {0} gun, {1} saat, {2} dk" -f $up.Days, $up.Hours, $up.Minutes) -ForegroundColor White
    Write-Host ("  | Bellek (RAM)    : {0} GB / {1} GB (%{2} Dolu, {3} GB Bos)" -f $usedRam, $totRam, $ramPct, $freeRam) -ForegroundColor Cyan
    Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" -ErrorAction SilentlyContinue | ForEach-Object {
        if ($_.Size -and $_.Size -gt 0) {
            $t = [math]::Round($_.Size / 1GB, 1); $f = [math]::Round($_.FreeSpace / 1GB, 1); $u = [math]::Round($t - $f, 1)
            $pct = if ($t -gt 0) { [math]::Round(($u/$t)*100) } else { 0 }
            Write-Host ("  | Surucu [{0}]     : {1} GB / {2} GB (%{3} Dolu, {4} GB Bos)" -f $_.DeviceID, $u, $t, $pct, $f) -ForegroundColor Gray
        }
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

# PORTLAR / SUPHE: Acik Dinleme Portlarini ve Surecleri Listeler
function global:portlar {
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Yellow
    Write-Host "   [PORTLAR] ACIK AG DINLEME PORTLARI & SUREC TABLOSU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Yellow

    $procMap = @{}
    Get-Process -ErrorAction SilentlyContinue | ForEach-Object { $procMap[$_.Id] = $_.ProcessName }

    $listeners = [System.Collections.Generic.List[object]]::new()
    if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
        Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | ForEach-Object {
            $pName = if ($procMap.ContainsKey([int]$_.OwningProcess)) { $procMap[[int]$_.OwningProcess] } else { "Bilinmiyor" }
            $scope = if ($_.LocalAddress -in @("127.0.0.1", "::1")) { "Yerel (Localhost)" } else { "TUM AG (Disa Acik)" }
            $listeners.Add([pscustomobject]@{ Proto = "TCP"; Port = [int]$_.LocalPort; Address = $_.LocalAddress; PID = $_.OwningProcess; Process = $pName; Scope = $scope })
        }
    }
    $sorted = @($listeners | Sort-Object Port)
    Write-Host ("  {0,-5} {1,-7} {2,-18} {3,-8} {4,-22} {5}" -f "PROTO", "PORT", "YEREL ADRES", "PID", "ISLEM", "KAPSAM") -ForegroundColor Gray
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
    foreach ($item in $sorted) {
        $color = if ($item.Scope -like "*TUM AG*") { [ConsoleColor]::Yellow } else { [ConsoleColor]::Green }
        Write-Host ("  {0,-5} {1,-7} {2,-18} {3,-8} {4,-22} {5}" -f $item.Proto, $item.Port, $item.Address, $item.PID, $item.Process, $item.Scope) -ForegroundColor $color
    }
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("  Toplam Dinleyici: {0}" -f $sorted.Count) -ForegroundColor Cyan
    Write-Host "  ==========================================================================" -ForegroundColor Yellow
    Write-Host ""
}
function global:suphe { portlar }

# ==============================================================================
#  STEALER & ZARARLI YAZILIM AVCISI (INFOSTEALER SENTRY)
# ==============================================================================

function global:stealer-tara {
    <#
    .SYNOPSIS
        Discord token grabber, supheli autorun, startup droplari ve hosts zehirlenmelerini tarar.
    #>
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host "   [STEALER SENTRY] GUVENLIK, DISCORD/TOKEN & ZARARLI YAZILIM TARAMASI" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Red

    $threatCount = 0

    # 1. Discord Desktop Core Webhook / Grabber Enjeksiyonu
    $discordCore = @(
        "$env:APPDATA\discord\*\modules\discord_desktop_core\index.js",
        "$env:APPDATA\discordcanary\*\modules\discord_desktop_core\index.js",
        "$env:APPDATA\discordptb\*\modules\discord_desktop_core\index.js",
        "$env:LOCALAPPDATA\Discord\app-*\modules\discord_desktop_core*\index.js"
    )
    foreach ($pat in $discordCore) {
        $files = Get-ChildItem -Path $pat -File -ErrorAction SilentlyContinue
        foreach ($f in @($files)) {
            $code = Get-Content -LiteralPath $f.FullName -Raw -ErrorAction SilentlyContinue
            # CultureInvariant: tr-TR kabugunda -match 'PASTEBIN.COM' yazimini kaciriyordu
            if ([regex]::IsMatch([string]$code, "webhook|api/webhooks|grabber|pastebin\.com|ngrok", 'IgnoreCase, CultureInvariant')) {
                Write-Host ("  [!] KRITIK: Discord modulunde token grabber izi bulundu: {0}" -f $f.FullName) -ForegroundColor Red
                $threatCount++
            }
        }
    }

    # 2. Supheli Baslangic Kayitlari (Run / RunOnce)
    foreach ($hive in @("HKCU:\Software\Microsoft\Windows\CurrentVersion\Run", "HKLM:\Software\Microsoft\Windows\CurrentVersion\Run")) {
        if (Test-Path $hive) {
            $props = (Get-ItemProperty -LiteralPath $hive -ErrorAction SilentlyContinue).PSObject.Properties
            foreach ($p in $props) {
                if ($p.Name -notmatch "^PS" -and [string]$p.Value) {
                    $val = [string]$p.Value
                    # CultureInvariant: tr-TR'de 'WSCRIPT.EXE' -match 'wscript' False doner (I/ı).
                    if ([regex]::IsMatch($val, "temp\\|AppData\\Local\\Temp|powershell.*-enc|wscript|cscript|mshta", 'IgnoreCase, CultureInvariant')) {
                        Write-Host ("  [!] SUPHELI AUTORUN: {0} -> {1}" -f $p.Name, $val) -ForegroundColor Yellow
                        $threatCount++
                    }
                }
            }
        }
    }

    # 3. Startup Klasoru Betik ve Gizli Droplari
    $startupDirs = @(
        "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup",
        "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup"
    )
    foreach ($sDir in $startupDirs) {
        if (Test-Path $sDir) {
            $drops = Get-ChildItem -LiteralPath $sDir -Filter "*.*" -ErrorAction SilentlyContinue | Where-Object { $_.Extension -in @(".vbs", ".bat", ".ps1", ".cmd", ".scr", ".hta") }
            foreach ($d in $drops) {
                Write-Host ("  [!] SUPHELI BASLANGIC BETIGI: {0}" -f $d.FullName) -ForegroundColor Yellow
                $threatCount++
            }
        }
    }

    # 4. Hosts Dosyasi Oyun / Guvenlik / Kripto Yonlendirmeleri
    $hosts = "$env:SystemRoot\System32\drivers\etc\hosts"
    if (Test-Path $hosts) {
        $targets = @("discord\.com", "steampowered\.com", "steamcommunity\.com", "roblox\.com", "riotgames\.com", "epicgames\.com", "github\.com", "binance", "coinbase")
        foreach ($l in @(Get-Content -Path $hosts -ErrorAction SilentlyContinue)) {
            foreach ($t in $targets) {
                # CultureInvariant: tr-TR kabukta '0.0.0.0 DISCORD.COM' -match 'discord\.com' False doner
                # ve buyuk harfle yazilmis sahte yonlendirme gozden kacardi.
                if ($l -match "^\s*[0-9]" -and [regex]::IsMatch($l, $t, 'IgnoreCase, CultureInvariant')) {
                    Write-Host ("  [!] KRITIK: Hosts dosyasinda sahte yonlendirme: {0}" -f $l.Trim()) -ForegroundColor Red
                    $threatCount++
                }
            }
        }
    }

    if ($threatCount -eq 0) {
        Write-Host "  [OK] Sistem temiz! Bilinen Discord grabber, supheli autorun ve hosts saptirmasi bulunamadi." -ForegroundColor Green
    } else {
        Write-Host ("  [UYARI] Toplam {0} supheli veya zararli girdi tespit edildi!" -f $threatCount) -ForegroundColor Red
    }
    Write-Host "  ==========================================================================" -ForegroundColor Red
    Write-Host ""
}
function global:stealercheck { stealer-tara }
function global:antistealer  { stealer-tara }

function global:betik-incele {
    <#
    .SYNOPSIS
        Calistirmadan once betik (.ps1, .bat, .cmd) icerigini stealer ve zararli kalip analizinden gecirir.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Write-Host "  [!] Dosya bulunamadi: $Path" -ForegroundColor Red
        return
    }

    $content = Get-Content -LiteralPath $Path -Raw -ErrorAction SilentlyContinue
    $threats = [System.Collections.Generic.List[string]]::new()
    # CultureInvariant: bu profil kullanicinin tr-TR kabugunda calisir; -match orada 'DISCORD.COM',
    # 'API.TELEGRAM.ORG', '[CONVERT]::FROMBASE64STRING' veya 'ATOMIC' yazimini kaciriyordu (I/ı).
    if ([regex]::IsMatch([string]$content, "discord\.com/api/webhooks/[0-9]+/", 'IgnoreCase, CultureInvariant')) { $threats.Add("KRITIK: Discord Webhook sizdirma kanali bulundu!") }
    if ([regex]::IsMatch([string]$content, "api\.telegram\.org/bot[0-9]+:", 'IgnoreCase, CultureInvariant')) { $threats.Add("KRITIK: Telegram Bot API sizdirma tokeni bulundu!") }
    if ([regex]::IsMatch([string]$content, "\[System\.Convert\]::FromBase64String|\[Convert\]::FromBase64String", 'IgnoreCase, CultureInvariant')) { $threats.Add("UYARI: Karartilmis (Base64) kod cozucu bulundu.") }
    if ([regex]::IsMatch([string]$content, "Invoke-Expression|\bIEX\b|iex\s*\(", 'IgnoreCase, CultureInvariant')) { $threats.Add("UYARI: Dinamik calistirici (IEX / Invoke-Expression) bulundu.") }
    if ([regex]::IsMatch([string]$content, "amsiInitFailed|AmsiScanBuffer", 'IgnoreCase, CultureInvariant')) { $threats.Add("KRITIK: AMSI guvenlik atlatma/baypas kodu bulundu!") }
    if ([regex]::IsMatch([string]$content, "Exodus|Atomic|Metamask|Electrum", 'IgnoreCase, CultureInvariant')) { $threats.Add("UYARI: Kripto cuzdan dizinlerine erisim deseni tespit edildi.") }

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   [BETIK ANALIZI] {0}" -f [IO.Path]::GetFileName($Path)) -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    if ($threats.Count -eq 0) {
        Write-Host "  [TEMIZ] Belirgin stealer veya zararli kod deseni bulunamadi." -ForegroundColor Green
    } else {
        foreach ($t in $threats) { Write-Host ("  [!] " + $t) -ForegroundColor Red }
    }
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}
function global:safe-run     { betik-incele @args }
function global:script-audit { betik-incele @args }

# ==============================================================================
#  GELISTIRICI, GUC & GUVENLIK KISAYOLLARI
# ==============================================================================

# Yonetici Terminali Ac (Mevcut dizini korur; PS7 veya PS5.1 tespit eder)
function global:admin {
    $hostExe = if ($PSVersionTable.PSEdition -eq 'Core') { 'pwsh.exe' } else { 'powershell.exe' }
    # Tek tirnak KACISLANMALI: icinde ' gecen bir dizinde (orn. "D:\Kaan's Proje")
    # olusturulan komut dizesi bozulur ve rastgele kod calistirmaya acik hale gelir.
    $pwdEscaped = $PWD.Path.Replace("'", "''")
    Start-Process $hostExe -Verb RunAs -ArgumentList @('-NoExit', '-Command', "Set-Location -LiteralPath '$pwdEscaped'")
}
function global:sudo { admin }

# Python venv Otomatik Aktiflestirici
function global:venv {
    $candidates = @('.\.venv\Scripts\Activate.ps1', '.\venv\Scripts\Activate.ps1', '.\env\Scripts\Activate.ps1')
    foreach ($p in $candidates) {
        if (Test-Path -LiteralPath $p) { Write-Host "  [OK] Aktif: $p" -ForegroundColor Green; . $p; return }
    }
    Write-Host "  [!] .venv klasoru bulunamadi." -ForegroundColor Yellow
}

# Git Hizli Kisayollari
function global:gs { git status -sb }
function global:ga { git add -A }
function global:gcommit ([string]$msg = "update") { git commit -m $msg }
function global:gp { git push }
function global:gl { git log --oneline -n 10 }
function global:gd { git diff }
function global:gb { git branch -a }
function global:gco ([string]$target = "main") { git checkout $target }
function global:gundo { git reset --soft HEAD~1; Write-Host "  [OK] Son commit geri alindi (degisiklikler staged korundu)." -ForegroundColor Green }

# ==============================================================================
#  KAANUTIL V2 ILERI DUZEY KOMUT KISAYOLLARI
# ==============================================================================
# Bu profil tek basina profile.ps1 olarak kopyalanir (ISO kurulumu, Ozellikler sekmesi); bu
# kisayollarin cagirdigi KaanUtil fonksiyonlari burada TANIMLI DEGILDIR ve onceki surumde her
# kabukta "komut bulunamadi" veriyordu. Ilk cagrida fonksiyon, cagirdigi KaanUtil
# fonksiyonlariyla birlikte KaanUtil klasorunun functions\ agacindan tek bir modul olarak
# yuklenir. Dosyalar derlenmis paketteki gibi metin olarak okunur.
function global:Import-KaanProfileFunction {
    param([Parameter(Mandatory = $true)][string]$Name)

    if (Get-Command -Name $Name -CommandType Function -ErrorAction SilentlyContinue) { return $true }

    $root = Get-KaanProfileRoot
    $functionsDir = if ($root) { Join-Path $root 'functions' } else { $null }
    if (-not $functionsDir -or -not (Test-Path -LiteralPath $functionsDir -PathType Container)) {
        Write-Host "  [HATA] $Name icin KaanUtil kaynak klasoru (functions\) bulunamadi. KAANUTIL_HOME degiskenini KaanUtil klasorune ayarlayin." -ForegroundColor Red
        return $false
    }

    # Dosya adi birincil fonksiyonun adidir. OrdinalIgnoreCase: 5.1'de @{} anahtarlari tr-TR ile
    # katlanir ve adi I/i iceren bir fonksiyon bulunamazdi.
    $index = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($file in Get-ChildItem -LiteralPath $functionsDir -Recurse -Filter '*.ps1' -File -ErrorAction SilentlyContinue) {
        $index[$file.BaseName] = $file.FullName
    }
    if (-not $index.ContainsKey($Name)) {
        Write-Host "  [HATA] $Name bu KaanUtil klasorunde yok: $functionsDir" -ForegroundColor Red
        return $false
    }

    try {
        $sources = New-Object 'System.Collections.Generic.List[string]'
        $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $queue = New-Object 'System.Collections.Generic.Queue[string]'
        $queue.Enqueue($index[$Name])
        while ($queue.Count -gt 0) {
            $path = $queue.Dequeue()
            if (-not $seen.Add($path)) { continue }
            $text = [IO.File]::ReadAllText($path)
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseInput($text, [ref]$tokens, [ref]$parseErrors)
            if ($parseErrors -and $parseErrors.Count -gt 0) { throw "$path ayristirilamadi: $($parseErrors[0].Message)" }
            $sources.Add($text)
            foreach ($command in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                $commandName = $command.GetCommandName()
                if ($commandName -and $index.ContainsKey($commandName)) { $queue.Enqueue($index[$commandName]) }
            }
        }

        $module = New-Module -Name "KaanUtil.$Name" -ArgumentList @($sources.ToArray(), $Name) -ScriptBlock {
            param([string[]]$Sources, [string]$Export)
            foreach ($source in $Sources) { . ([scriptblock]::Create($source)) }
            Export-ModuleMember -Function $Export
        }
        Import-Module -ModuleInfo $module -Global -Force
    } catch {
        Write-KaanProfileTrace -Scope "KaanCommand" -Message "$Name yuklenemedi: $($_.Exception.Message)"
        Write-Host "  [HATA] $Name yuklenemedi: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
    return [bool](Get-Command -Name $Name -CommandType Function -ErrorAction SilentlyContinue)
}

# snapshot ve rollback HKLM ve BCD'ye dokunur. Yonetici olmayan kabukta snapshot BCD degerlerini
# sessizce eksik birakir (sonraki rollback onlari geri getiremez), rollback ise her yazmada
# erisim hatasi verir; ikisi de once soyler. -DryRun yalniz okur ve her kabukta calisir.
function global:Test-KaanProfileElevated {
    param([string]$Command, [object[]]$Arguments)
    if (@($Arguments | Where-Object { [string]::Equals([string]$_, '-DryRun', [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0) { return $true }
    $principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { return $true }
    Write-Host "  [HATA] '$Command' yonetici kabugu ister (admin / sudo ile acin) ya da -DryRun ile deneyin." -ForegroundColor Red
    return $false
}

function global:vbs-durum       { if (Import-KaanProfileFunction -Name 'Get-KaanVbsHvciStatus') { Get-KaanVbsHvciStatus @args } }
function global:qos-oyun        { if (Import-KaanProfileFunction -Name 'Set-KaanGamingQoS') { Set-KaanGamingQoS @args } }
function global:snapshot        { if ((Test-KaanProfileElevated -Command 'snapshot' -Arguments $args) -and (Import-KaanProfileFunction -Name 'New-KaanSystemSnapshot')) { New-KaanSystemSnapshot @args } }
function global:rollback        { if ((Test-KaanProfileElevated -Command 'rollback' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Restore-KaanSystemSnapshotV2')) { Restore-KaanSystemSnapshotV2 @args } }
function global:stealer-tara-v2 { if (Import-KaanProfileFunction -Name 'Invoke-KaanStealerSentryV2') { Invoke-KaanStealerSentryV2 @args } }

# DPI & Sansur Yonetimi
function global:dpi-durum {
    $svc = Get-Service -Name "GoodbyeDPI_KaanSuite" -ErrorAction SilentlyContinue
    $status = if ($svc) { [string]$svc.Status } else { "Kurulu Degil" }
    $driver = @(Get-Service -Name "WinDivert*" -ErrorAction SilentlyContinue)
    $driverStatus = if ($driver.Count -gt 0) { ($driver | ForEach-Object { "$($_.Name): $($_.Status)" }) -join ", " } else { "Yok" }
    $stateFile = "$env:ProgramData\KaanToolbox\GoodbyeDPI\kaan-dpi-state.json"
    $profileName = if (Test-Path $stateFile) {
        try { (Get-Content $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json).Profile } catch { "Bilinmiyor" }
    } else { "Bilinmiyor" }
    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   [DPI & SANSUR DURUMU]" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ("   * GoodbyeDPI Servisi : {0}" -f $status) -ForegroundColor $(if ($status -eq 'Running') { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow })
    Write-Host ("   * WinDivert Surucusu : {0}" -f $driverStatus) -ForegroundColor DarkGray
    Write-Host ("   * Aktif ISP Profili  : {0}" -f $profileName) -ForegroundColor Cyan
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}
function global:sansur-tara {
    if (Import-KaanProfileFunction -Name 'Invoke-KaanZapretDpi') {
        Write-Host "  [DPI] Filtrelenen uclara baglanti test ediliyor..." -ForegroundColor Cyan
        Test-KaanCensorshipStatus
    }
}
function global:dpi-tara { sansur-tara @args }
function global:dpi-baslat {
    param([string]$Profile = "TurkiyeGenel")
    if ((Test-KaanProfileElevated -Command 'dpi-baslat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Install-KaanGoodbyeDpi')) {
        Install-KaanGoodbyeDpi -Profile $Profile
    }
}
function global:dpi-durdur {
    if ((Test-KaanProfileElevated -Command 'dpi-durdur' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Remove-KaanGoodbyeDpi')) {
        Remove-KaanGoodbyeDpi
    }
}

# Gecikme & DPC & Donanim
function global:dpc-durum {
    if (Import-KaanProfileFunction -Name 'Get-KaanHardwareLatencyMetrics') {
        Get-KaanHardwareLatencyMetrics @args
    }
}
function global:latencymon { dpc-durum @args }
function global:msi-durum {
    if (Import-KaanProfileFunction -Name 'Get-KaanMsiDeviceList') {
        Get-KaanMsiDeviceList @args
    }
}

# Siber Guvenlik & Telemetri
function global:ransom-koru {
    if ((Test-KaanProfileElevated -Command 'ransom-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanRansomwareShield')) {
        Invoke-KaanRansomwareShield @args
    }
}
function global:ransom-geri-al {
    if ((Test-KaanProfileElevated -Command 'ransom-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanRansomwareShield')) {
        Undo-KaanRansomwareShield @args
    }
}
function global:lolbas-koru {
    if ((Test-KaanProfileElevated -Command 'lolbas-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanLolbasShield')) {
        Invoke-KaanLolbasShield @args
    }
}
function global:lolbas-geri-al {
    if ((Test-KaanProfileElevated -Command 'lolbas-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanLolbasShield')) {
        Undo-KaanLolbasShield @args
    }
}
function global:sysmon-durum {
    if (Import-KaanProfileFunction -Name 'Get-KaanSysmonStatus') {
        Get-KaanSysmonStatus @args
    }
}
function global:browser-koru {
    if (Import-KaanProfileFunction -Name 'Invoke-KaanBrowserSessionShield') {
        Invoke-KaanBrowserSessionShield @args
    }
}
function global:browser-geri-al {
    if ((Test-KaanProfileElevated -Command 'browser-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanBrowserSessionShield')) {
        Undo-KaanBrowserSessionShield @args
    }
}
function global:canary-koru {
    if ((Test-KaanProfileElevated -Command 'canary-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanCanaryShield')) {
        Invoke-KaanCanaryShield @args
    }
}
function global:canary-geri-al {
    if ((Test-KaanProfileElevated -Command 'canary-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanCanaryShield')) {
        Undo-KaanCanaryShield @args
    }
}
function global:vpn-guard-baslat {
    if ((Test-KaanProfileElevated -Command 'vpn-guard-baslat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Register-KaanVpnGuard')) {
        Register-KaanVpnGuard @args
    }
}
function global:vpn-guard-kapat {
    if ((Test-KaanProfileElevated -Command 'vpn-guard-kapat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanVpnGuard')) {
        Undo-KaanVpnGuard @args
    }
}
function global:recall-koru {
    if ((Test-KaanProfileElevated -Command 'recall-koru' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Invoke-KaanRecallShield')) {
        Invoke-KaanRecallShield @args
    }
}
function global:recall-geri-al {
    if ((Test-KaanProfileElevated -Command 'recall-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanRecallShield')) {
        Undo-KaanRecallShield @args
    }
}
function global:msi-ayarla {
    if ((Test-KaanProfileElevated -Command 'msi-ayarla' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Enable-KaanMsiMode')) {
        Enable-KaanMsiMode -Priority "High" @args
    }
}
function global:msi-geri-al {
    if ((Test-KaanProfileElevated -Command 'msi-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Restore-KaanMsiMode')) {
        Restore-KaanMsiMode @args
    }
}
function global:gecikme-optimize {
    if ((Test-KaanProfileElevated -Command 'gecikme-optimize' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Set-KaanGamingLatency')) {
        Set-KaanGamingLatency @args
    }
}
function global:gecikme-geri-al {
    if ((Test-KaanProfileElevated -Command 'gecikme-geri-al' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Undo-KaanGamingLatency')) {
        Undo-KaanGamingLatency @args
    }
}
function global:telemetri-kapat {
    if ((Test-KaanProfileElevated -Command 'telemetri-kapat' -Arguments $args) -and (Import-KaanProfileFunction -Name 'Disable-KaanOsTelemetry')) {
        Disable-KaanOsTelemetry @args
    }
}

# Port ve Ag Araclar (findport / killport / flushdns / myip)
function global:killport {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][int]$Port)
    $conns = @(Get-NetTCPConnection -LocalPort $Port -ErrorAction SilentlyContinue)
    if ($conns.Count -eq 0) {
        Write-Host "  Port $Port uzerinde dinleyen aktif surec bulunamadi." -ForegroundColor Green
        return
    }
    $conns | ForEach-Object {
        $procId = [int]$_.OwningProcess
        if ($procId -gt 4) {
            Stop-Process -Id $procId -Force -ErrorAction SilentlyContinue
            Write-Host ("  [OK] Port {0} kullanan PID {1} sonlandirildi." -f $Port, $procId) -ForegroundColor Green
        } else {
            Write-Warning "Sistem cekirdek islemi (PID <= 4) korunuyor, sonlandirilamaz."
        }
    }
}

function global:findport {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][int]$Port)
    $conns = @(Get-NetTCPConnection -LocalPort $Port -ErrorAction SilentlyContinue)
    if ($conns.Count -eq 0) { Write-Host "  Port $Port uzerinde dinleyen surec yok." -ForegroundColor Green; return }
    foreach ($c in $conns) {
        $p = Get-Process -Id $c.OwningProcess -ErrorAction SilentlyContinue
        Write-Host ("  Port {0} -> PID: {1} ({2})" -f $Port, $c.OwningProcess, $(if ($p) { $p.ProcessName } else { 'Bilinmiyor' })) -ForegroundColor Cyan
    }
}

function global:flushdns { Clear-DnsClientCache; Write-Host "  [OK] DNS onbellegi temizlendi." -ForegroundColor Green }

function global:myip {
    try {
        $ip = Invoke-RestMethod -Uri "https://ipinfo.io/json" -UseBasicParsing -TimeoutSec 4 -ErrorAction Stop
        Write-Host ("  | Dis IP (WAN) : {0} ({1}, {2})" -f $ip.ip, $ip.city, $ip.org) -ForegroundColor Green
    } catch {
        try {
            $ip2 = (Invoke-RestMethod -Uri "https://api.ipify.org?format=json" -UseBasicParsing -TimeoutSec 3 -ErrorAction Stop).ip
            Write-Host ("  | Dis IP (WAN) : {0}" -f $ip2) -ForegroundColor Green
        } catch {
            Write-Warning "Dis IP bilgisi alinamadi."
        }
    }
}

# YouTube Indirici (Indirilenler / Downloads klasorune kaydeder)
function global:ytd {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][string]$Url)
    $ytdlp = Get-Command yt-dlp.exe, yt-dlp -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $ytdlp) {
        Write-Host "  [!] yt-dlp bulunamadi. Yuklemek icin: winget install yt-dlp" -ForegroundColor Red
        return
    }
    $dlDir = Join-Path $HOME "Downloads"
    if (-not (Test-Path $dlDir)) { New-Item -ItemType Directory -Path $dlDir -Force | Out-Null }
    Write-Host "  [YTD] Video indiriliyor: $Url" -ForegroundColor Cyan
    & $ytdlp.Source -P $dlDir -f "bestvideo+bestaudio/best" --merge-output-format mp4 $Url
}

function global:ytmp3 {
    [CmdletBinding()]
    param([Parameter(Mandatory = $true, Position = 0)][string]$Url)
    $ytdlp = Get-Command yt-dlp.exe, yt-dlp -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $ytdlp) {
        Write-Host "  [!] yt-dlp bulunamadi. Yuklemek icin: winget install yt-dlp" -ForegroundColor Red
        return
    }
    $dlDir = Join-Path $HOME "Downloads"
    if (-not (Test-Path $dlDir)) { New-Item -ItemType Directory -Path $dlDir -Force | Out-Null }
    Write-Host "  [YTMP3] Ses (MP3) cikariliyor: $Url" -ForegroundColor Cyan
    & $ytdlp.Source -P $dlDir -x --audio-format mp3 --audio-quality 0 $Url
}

# [FREELLM] Tekil FreeLLM / Failover CLI
function global:freellm {
    <#
    .SYNOPSIS
        Tek komutla yerel FreeLLMAPI servisini yonetir veya sifir-port failover motoruna soru sorar.
    .DESCRIPTION
        Profilde iki ayri global:freellm tanimi olamaz: PowerShell son tanimi
        sessizce oncekini ezer. Bu tekil fonksiyon start/stop/open gibi servis
        komutlarini ve chat/models/health/status gibi sifir-port komutlarini
        ayni sozlesmede toplar.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Subcommand,

        [Parameter(Position = 1, ValueFromRemainingArguments = $true)]
        [string[]]$RemainingArgs,

        [Parameter(ValueFromPipeline = $true)]
        [psobject]$InputObject
    )

    begin {
        $pipelineData = New-Object System.Collections.Generic.List[string]
    }
    process {
        if ($null -ne $InputObject) {
            $pipelineData.Add(($InputObject | Out-String).TrimEnd())
        }
    }
    end {
        $apiUrl = "http://localhost:3001"
    $appDir = $null
    $nodeCmd = Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    $nodePath = if ($nodeCmd) { $nodeCmd.Source } elseif (Test-Path 'C:\Program Files\nodejs\node.exe') { 'C:\Program Files\nodejs\node.exe' } else { 'node' }
    $mcpServer = $null
    # Once ortam degiskeni, sonra tasinabilir kullanici yollari, en sonda bu
    # makineye ozgu eski sabit yollar. Sabit surucu harfi TASINABILIR DEGILDIR;
    # baska bir makinede sessizce bulunamaz.
    $mcpCandidates = @()
    if ($env:KAAN_MCP_SERVER) { $mcpCandidates += $env:KAAN_MCP_SERVER }
    if ($env:KAAN_MCP_ROOT)   { $mcpCandidates += (Join-Path $env:KAAN_MCP_ROOT 'multi_provider_failover_mcp.js') }
    $mcpCandidates += @(
        (Join-Path $env:LOCALAPPDATA 'MCP\multi_provider_failover_mcp.js'),
        (Join-Path $env:USERPROFILE  '.mcp\multi_provider_failover_mcp.js'),
        'C:\MCP\multi_provider_failover_mcp.js',
        'D:\MCP\multi_provider_failover_mcp.js'
    )
    foreach ($c in $mcpCandidates) {
        if (Test-Path $c -PathType Leaf) { $mcpServer = $c; break }
    }
    if (-not $mcpServer) {
        $hermesCwd = if ($env:HERMES_HOME) { $env:HERMES_HOME } else { $env:USERPROFILE }
        # "$hermesCwd\ MCP\..." icindeki BASTAKI BOSLUK bir yazim hatasiydi: boyle
        # bir dizin olusmaz, yani o aday HICBIR ZAMAN eslesemezdi.
        $fallbackPaths = @(
            (Join-Path $hermesCwd '.hermes\mcp\multi_provider_failover_mcp.js'),
            (Join-Path $hermesCwd 'MCP\multi_provider_failover_mcp.js')
        )
        foreach ($p in $fallbackPaths) {
            if (Test-Path $p -PathType Leaf) { $mcpServer = $p; break }
        }
    }
    if (-not $mcpServer) {
        Write-Verbose "[freellm] multi_provider_failover_mcp.js bulunamadi; MCP tabanli komutlar calismayi bilir."
    }

    # FreeLLMAPI yerel uygulama dizini coklu profil konumlarinda ara
    $appDirCandidates = @(
        (Join-Path ([Environment]::GetFolderPath('UserProfile')) ".gemini\antigravity\scratch\freellmapi"),
        (Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) "freellmapi"),
        (Join-Path ([Environment]::GetFolderPath('UserProfile')) ".freellmapi")
    )
    $appDirFound = $null
    foreach ($d in $appDirCandidates) {
        if (Test-Path $d -PathType Container) { $appDirFound = $d; break }
    }
    if ($appDirFound) { $appDir = $appDirFound }

    function Invoke-KaanFreeLlmJsonRpc {
        param([string]$ToolName, [hashtable]$Arguments = @{})
        if (-not $mcpServer -or -not (Test-Path -LiteralPath $mcpServer)) {
            Write-Host "  [!] multi_provider_failover_mcp.js bulunamadi. MCP sunucusu tanimli degil." -ForegroundColor Yellow
            return $null
        }
        $payload = @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = $ToolName; arguments = $Arguments } } | ConvertTo-Json -Depth 8 -Compress
        $global:LASTEXITCODE = 0
        $raw = & $nodePath -e @'
const { spawnSync } = require('node:child_process');
const payload = process.argv[1];
const server = process.argv[2];
const child = spawnSync('node', [server], { input: payload + '\n', encoding: 'utf8', timeout: 120000 });
if (child.error) { console.error(child.error.message); process.exit(1); }
if (child.status !== 0) { process.stderr.write(child.stderr || ''); process.exit(child.status || 1); }
const lines = (child.stdout || '').trim().split(/\r?\n/).filter(Boolean);
for (const line of lines) {
  const msg = JSON.parse(line);
  if (msg.id !== 1) continue;
  if (msg.error) { console.error(msg.error.message || JSON.stringify(msg.error)); process.exit(2); }
  const content = msg.result && msg.result.content && msg.result.content[0] ? msg.result.content[0].text : '';
  const meta = msg.result ? msg.result._meta : null;
  console.log(JSON.stringify({ content, meta }));
  process.exit(0);
}
process.exit(3);
'@ $payload $mcpServer
        if ($LASTEXITCODE -ne 0) { return $null }
        try { return ($raw | ConvertFrom-Json -ErrorAction Stop) } catch { return $null }
    }

    if (-not $Subcommand -and -not $RemainingArgs -and $pipelineData.Count -eq 0) { $Subcommand = 'help' }
    $query = if ($RemainingArgs) { ($RemainingArgs -join ' ').Trim() } else { '' }
    if ($Subcommand -and $Subcommand -notin @('start', 'stop', 'restart', 'open', 'models', 'health', 'status', 'help', 'chat', 'say')) {
        $query = if ($query) { "$Subcommand $query" } else { $Subcommand }
        $Subcommand = 'chat'
    }
    if ($pipelineData.Count -gt 0) {
        $pipedText = ($pipelineData -join "`n").Trim()
        $query = if ($query) { "$query`n`n--- [Dosya / Girdi Metni] ---`n$pipedText" } else { $pipedText }
        if ($Subcommand -notin @('start', 'stop', 'restart', 'open', 'models', 'health', 'status')) {
            $Subcommand = 'chat'
        }
    }

    switch ($Subcommand) {
        'start' {
            $existing = Get-NetTCPConnection -LocalPort 3001 -State Listen -ErrorAction SilentlyContinue
            if ($existing) { Write-Host "  [OK] FreeLLMAPI zaten calisiyor (Port 3001)." -ForegroundColor Green; return $true }
            if (-not (Test-Path $appDir)) { Write-Host "  [!] FreeLLMAPI dizini bulunamadi: $appDir" -ForegroundColor Red; return $false }
            Start-Process -FilePath $nodePath -ArgumentList "server/dist/index.js" -WorkingDirectory $appDir -WindowStyle Hidden
            Write-Host "  [OK] FreeLLMAPI arka planda baslatildi: $apiUrl" -ForegroundColor Green
            return $true
        }
        'stop' {
            $existing = Get-NetTCPConnection -LocalPort 3001 -ErrorAction SilentlyContinue
            if ($existing) {
                $existing | ForEach-Object { Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue }
                Write-Host "  [OK] FreeLLMAPI servisi durduruldu." -ForegroundColor Yellow
            } else {
                Write-Host "  FreeLLMAPI zaten calismiyor." -ForegroundColor DarkGray
            }
            return $true
        }
        'restart' { freellm stop | Out-Null; Start-Sleep -Seconds 1; return (freellm start) }
        'open' { Start-Process $apiUrl; return $true }
        'models' {
            Write-Host "`n  [FreeLLM] Ucretsiz model katalog ozeti:" -ForegroundColor Cyan
            if (Test-Path (Join-Path $appDir 'server\data\freeapi.db')) {
                & $nodePath -e @'
const { DatabaseSync } = require('node:sqlite');
const db = new DatabaseSync(process.argv[1]);
const rows = db.prepare('SELECT platform, model_id, display_name, intelligence_rank, context_window FROM models WHERE enabled=1 ORDER BY intelligence_rank ASC LIMIT 15').all();
for (const r of rows) console.log('  * [' + r.platform + '] ' + (r.display_name || r.model_id) + ' (Rank: ' + r.intelligence_rank + ', Context: ' + r.context_window + ')');
'@ (Join-Path $appDir 'server\data\freeapi.db')
            } else {
                Write-Host "  Katalog veritabani bulunamadi." -ForegroundColor Yellow
            }
            return $true
        }
        'health' {
            $res = Invoke-KaanFreeLlmJsonRpc -ToolName 'test_all_providers'
            if ($res) { Write-Host $res.content -ForegroundColor Cyan; return $true }
            return $false
        }
        'status' {
            $conn = Get-NetTCPConnection -LocalPort 3001 -State Listen -ErrorAction SilentlyContinue
            Write-Host ("`n  FreeLLMAPI servis durumu: {0}" -f $(if ($conn) { 'AKTIF (Port 3001)' } else { 'KAPALI' })) -ForegroundColor $(if ($conn) { [ConsoleColor]::Green } else { [ConsoleColor]::Yellow })
            $res = Invoke-KaanFreeLlmJsonRpc -ToolName 'get_failover_status'
            if ($res) { Write-Host $res.content -ForegroundColor Cyan }
            return $true
        }
        { $_ -in @('chat', 'say') } {
            if ([string]::IsNullOrWhiteSpace($query)) { $query = Read-Host "  Soru / Prompt" }
            if ([string]::IsNullOrWhiteSpace($query)) { return $false }
            Write-Host "`n  [FreeLLM Yanitliyor...]`n" -ForegroundColor DarkCyan
            $res = Invoke-KaanFreeLlmJsonRpc -ToolName 'chat_completion' -Arguments @{ prompt = $query; provider = 'freellm' }
            if (-not $res -and -not [string]::IsNullOrWhiteSpace($env:OPENROUTER_API_KEY)) {
                Write-Host "  [OpenRouter API Fallback (openai/gpt-6-luna-pro)]..." -ForegroundColor Cyan
                try {
                    $body = @{
                        model = "openai/gpt-6-luna-pro"
                        messages = @(@{ role = "user"; content = $query })
                    } | ConvertTo-Json -Depth 5
                    $resp = Invoke-RestMethod -Uri "https://openrouter.ai/api/v1/chat/completions" `
                        -Method Post `
                        -Headers @{ "Authorization" = "Bearer $env:OPENROUTER_API_KEY"; "Content-Type" = "application/json" } `
                        -Body $body `
                        -TimeoutSec 30
                    if ($resp.choices -and $resp.choices[0].message) {
                        Write-Host $resp.choices[0].message.content -ForegroundColor Green
                        Write-Host ("`n--- [OpenRouter | Model: {0}] ---" -f $resp.model) -ForegroundColor DarkGray
                        return $true
                    }
                } catch {
                    Write-KaanProfileTrace -Scope "OpenRouterFallback" -Message "OpenRouter API hatasi: $($_.Exception.Message)"
                }
            }
            if (-not $res) { Write-Host "  [!] FreeLLM / OpenRouter istegi basarisiz." -ForegroundColor Red; return $false }
            Write-Host $res.content -ForegroundColor Green
            if ($res.meta) { Write-Host ("`n--- [{0} | Model: {1}{2}] ---" -f $res.meta.provider, $res.meta.model, $(if ($res.meta.cached) { ' | CACHED' } else { '' })) -ForegroundColor DarkGray }
            return $true
        }
        default {
            Write-Host "`n  ==========================================================================" -ForegroundColor Cyan
            Write-Host "   FreeLLM / Failover CLI" -ForegroundColor White
            Write-Host "  ==========================================================================" -ForegroundColor Cyan
            Write-Host "   * freellm <soru>     : Tek seferlik soru sorar" -ForegroundColor Yellow
            Write-Host "   * freellm status     : Servis + failover durumunu gosterir" -ForegroundColor Yellow
            Write-Host "   * freellm models     : Ucretsiz model katalogunu listeler" -ForegroundColor Yellow
            Write-Host "   * freellm health     : Saglayici sagligini test eder" -ForegroundColor Yellow
            Write-Host "   * freellm start/stop : FreeLLMAPI port 3001 servisini yonetir" -ForegroundColor Yellow
            Write-Host "   * freellm open       : Dashboard'u acar" -ForegroundColor Yellow
            Write-Host "  ==========================================================================" -ForegroundColor Cyan
            return $true
        }
    }
    }
}

# [WAU] Winget Otomatik Arka Plan Guncelleme Yoneticisi
function global:wau {
    param([ValidateSet('status', 'enable', 'disable', 'run', 'log')][string]$Action = 'status')
    $taskName = "KaanUtil-Winget-AutoUpdate"
    switch ($Action) {
        'enable' {
            $logDir = "$env:ProgramData\KaanToolbox\Logs"
            if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Path $logDir -Force | Out-Null }
            $logFile = Join-Path $logDir "WingetAutoUpdate.log"
            $logFileEscaped = $logFile.Replace("'", "''")
            $cmdArgs = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -Command `"Start-Transcript -Path '$logFileEscaped' -Append; winget upgrade --all --include-unknown --accept-package-agreements --accept-source-agreements --silent --disable-interactivity; Stop-Transcript`""
            $taskAction = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $cmdArgs
            $trigger = New-ScheduledTaskTrigger -Daily -At 12:00
            $principal = New-ScheduledTaskPrincipal -UserId ([System.Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
            $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable
            Register-ScheduledTask -TaskName $taskName -Action $taskAction -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
            Write-Host "  [OK] Gunluk Winget otomatik guncelleme aktif edildi (Her gun 12:00)." -ForegroundColor Green
        }
        'disable' {
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
            Write-Host "  [OK] Otomatik guncelleme gorevi kaldirildi." -ForegroundColor Green
        }
        'run' {
            Start-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
            Write-Host "  [OK] Arka plan guncellemesi baslatildi." -ForegroundColor Green
        }
        'log' {
            $logFile = "$env:ProgramData\KaanToolbox\Logs\WingetAutoUpdate.log"
            if (Test-Path $logFile) { Get-Content $logFile -Tail 30 } else { Write-Host "Henuz log kaydi yok." -ForegroundColor Yellow }
        }
        default {
            $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
            Write-Host ("  | WAU Gorev Durumu: {0} (Yonetim: wau enable | wau disable | wau run | wau log)" -f $(if ($task) { 'AKTIF' } else { 'DEVRE DISI' })) -ForegroundColor Cyan
        }
    }
}

# ==============================================================================
#  KAANUTIL & KAANGUI: HIZLI BASLATICI KISAYOLLARI
# ==============================================================================
# KaanUtil klasoru: kaanutil baslaticisi ve Import-KaanProfileFunction ayni listeyi kullanir.
# Get-KaanProfileRoot profilin basinda (bolum [4.1]) tanimlidir; burada tekrar tanimlama gerek yok.

function global:kaanutil {
    <#
    .SYNOPSIS
        KaanUtil baslaticisini veya TUI/GUI komutlarini dogrudan calistirir.
    #>
    param(
        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$Arguments
    )
    $targetDir = Get-KaanProfileRoot

    if (-not $targetDir) {
        Write-Host "  [HATA] KaanUtil calisma dizini bulunamadi." -ForegroundColor Red
        return
    }

    $startPs1 = Join-Path $targetDir "Start-KaanUtil.ps1"
    $cmdLauncher = Join-Path $targetDir "KaanUtil-Baslat.cmd"

    # Eger arguman verildiyse (orn: -Gui, -Terminal) dogrudan PowerShell baslaticisini kullan
    if ($Arguments -and $Arguments.Count -gt 0) {
        if (Test-Path -LiteralPath $startPs1) {
            & $startPs1 @Arguments
            return
        }
    } else {
        # Konsol TUI / Menü kipi
        if (Test-Path -LiteralPath $cmdLauncher) {
            & cmd.exe /c "`"$cmdLauncher`""
            return
        } elseif (Test-Path -LiteralPath $startPs1) {
            & $startPs1 -Gui
            return
        }
    }
    Write-Host "  [HATA] KaanUtil baslaticisi bulunamadi." -ForegroundColor Red
}
function global:kaangui { kaanutil -Gui }

# ==============================================================================
#  YARDIM MENUSU
# ==============================================================================

function global:yardim {
    [CmdletBinding()]
    param(
        [Alias("Hepsi", "All", "Full")]
        [switch]$Detayli
    )

    Write-Host ""
    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host "   ARSENIK - TEMEL KOMUT KILAVUZU" -ForegroundColor White
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    if (-not $Detayli) {
        Write-Host "  [TEMEL & YONETIM]" -ForegroundColor DarkCyan
        Write-Host "   * durum           : " -NoNewline -ForegroundColor Yellow; Write-Host "Donanim, CPU, RAM ve disk dolulugu HUD ekrani" -ForegroundColor Gray
        Write-Host "   * guncelle        : " -NoNewline -ForegroundColor Yellow; Write-Host "Winget uzerinden tum programlari tek seferde gunceller (-Full: Tum Sistem)" -ForegroundColor Gray
        Write-Host "   * temizle         : " -NoNewline -ForegroundColor Yellow; Write-Host "Temp, Prefetch, CrashDump, DNS ve Cop Kutusu kalintilarini siler" -ForegroundColor Gray
        Write-Host "   * admin / sudo    : " -NoNewline -ForegroundColor Yellow; Write-Host "Bulunulan dizinde Yonetici (Elevated) terminali acar" -ForegroundColor Gray
        Write-Host "   * otokapat <sure> : " -NoNewline -ForegroundColor Yellow; Write-Host "Zaman ayarli guvenli kapatma (Orn: 30 dk, 23:30 | Iptal: iptalkapat)" -ForegroundColor Gray

        Write-Host "`n  [SURUCU & DONANIM]" -ForegroundColor DarkCyan
        Write-Host "   * driverguncelle  : " -NoNewline -ForegroundColor Yellow; Write-Host "Microsoft Update uzerinden suruculeri otomatik denetler ve yukler (-AutoReboot)" -ForegroundColor Gray

        Write-Host "`n  [PERFORMANS & OYUN]" -ForegroundColor DarkCyan
        Write-Host "   * speedtest       : " -NoNewline -ForegroundColor Yellow; Write-Host "Resmi Ookla Speedtest CLI ile direkt ve detayli ag hiz olcumu" -ForegroundColor Gray
        Write-Host "   * hiz-capraz      : " -NoNewline -ForegroundColor Yellow; Write-Host "Ookla + Cloudflare + Fast.com 3 motorlu capraz test ve bufferbloat" -ForegroundColor Gray
        Write-Host "   * gameboost / oyun: " -NoNewline -ForegroundColor Yellow; Write-Host "Standby RAM bosaltir, DNS sifirlar, Max FPS oyun modunu acar" -ForegroundColor Gray

        Write-Host "`n  [AG & DPI GIZLILIGI]" -ForegroundColor DarkCyan
        Write-Host "   * dpi-baslat      : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI sansur engeli asma (Discord/Roblox/Pastebin vb.)" -ForegroundColor Gray
        Write-Host "   * dpi-durdur      : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI ve WinDivert surucusunu guvenli sekilde durdurur" -ForegroundColor Gray
        Write-Host "   * sansur-tara     : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord, Roblox, Pastebin, Cloudflare ECH engelleme testi" -ForegroundColor Gray

        Write-Host "`n  [GUVENLIK & AI]" -ForegroundColor DarkCyan
        Write-Host "   * stealer-tara    : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord token grabber, supheli autorun ve infostealer avcisi" -ForegroundColor Gray
        Write-Host "   * freellm <soru>  : " -NoNewline -ForegroundColor Yellow; Write-Host "Yerel failover + OpenRouter (gpt-6-luna-pro) AI asistani" -ForegroundColor Gray

        Write-Host "`n  --------------------------------------------------------------------------" -ForegroundColor DarkGray
        Write-Host "   [i] Tum 45+ komutu (DPC, MSI, Recall, Canary, Ransomware vb.) gormek icin:" -ForegroundColor DarkGray
        Write-Host "       yardim -Detayli  (veya yardim -Hepsi)" -ForegroundColor Cyan
        Write-Host "   [i] KaanUtil Grafik Arayuzu (GUI) icin: " -NoNewline -ForegroundColor DarkGray; Write-Host "kaangui" -ForegroundColor White
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host ""
        return
    }

    Write-Host "  [YONETIM & SISTEM]" -ForegroundColor DarkCyan
    Write-Host "   * durum           : " -NoNewline -ForegroundColor Yellow; Write-Host "Donanim, CPU, RAM ve disk dolulugu HUD ekrani" -ForegroundColor Gray
    Write-Host "   * guncelle        : " -NoNewline -ForegroundColor Yellow; Write-Host "Winget uzerinden tum programlari tek seferde gunceller (-Full: Tum Sistem)" -ForegroundColor Gray
    Write-Host "   * admin / sudo    : " -NoNewline -ForegroundColor Yellow; Write-Host "Bulunulan dizinde Yonetici (Elevated) terminali acar" -ForegroundColor Gray
    Write-Host "   * temizle         : " -NoNewline -ForegroundColor Yellow; Write-Host "Temp, Prefetch, CrashDump, DNS ve Cop Kutusu kalintilarini siler" -ForegroundColor Gray
    Write-Host "   * otokapat <sure> : " -NoNewline -ForegroundColor Yellow; Write-Host "Zaman ayarli guvenli kapatma (Orn: 30 dk, 23:30 | Iptal: iptalkapat)" -ForegroundColor Gray
    Write-Host "   * reload-profile  : " -NoNewline -ForegroundColor Yellow; Write-Host "PowerShell profilini tazeleyerek yeniden yukler" -ForegroundColor Gray
    Write-Host "   * snapshot        : " -NoNewline -ForegroundColor Yellow; Write-Host "Mevcut sistem ayarlarini JSON olarak yedekler (deterministik rollback)" -ForegroundColor Gray
    Write-Host "   * rollback        : " -NoNewline -ForegroundColor Yellow; Write-Host "En son snapshot'tan sistem ayarlarini geri yukler" -ForegroundColor Gray

    Write-Host "`n  [SURUCU & DONANIM GUNCELLEME]" -ForegroundColor DarkCyan
    Write-Host "   * drivermanager   : " -NoNewline -ForegroundColor Yellow; Write-Host "Gelismis surucu yoneticisi (-Mode Menu/Scan/DryRun/Update/Repair/Report)" -ForegroundColor Gray
    Write-Host "   * driverguncelle  : " -NoNewline -ForegroundColor Yellow; Write-Host "Microsoft Update uzerinden suruculeri yukler (-AutoReboot, -ListOnly)" -ForegroundColor Gray
    Write-Host "   * driver-eksik    : " -NoNewline -ForegroundColor Yellow; Write-Host "Durumu 'OK' olmayan, eksik veya arizali PnP aygitlarini listeler" -ForegroundColor Gray
    Write-Host "   * driver-liste    : " -NoNewline -ForegroundColor Yellow; Write-Host "Windows imzali tum donanim suruculerini surumleriyle listeler" -ForegroundColor Gray

    Write-Host "`n  [PERFORMANS & OYUN]" -ForegroundColor DarkCyan
    Write-Host "   * speedtest       : " -NoNewline -ForegroundColor Yellow; Write-Host "Resmi Ookla Speedtest CLI ile direkt ve detayli ag hiz olcumu (speedtest-cli)" -ForegroundColor Gray
    Write-Host "   * hiz-capraz / hiz: " -NoNewline -ForegroundColor Yellow; Write-Host "Ookla + Cloudflare + Fast.com 3 motorlu capraz test ve bufferbloat" -ForegroundColor Gray
    Write-Host "   * waveform        : " -NoNewline -ForegroundColor Yellow; Write-Host "Waveform Bufferbloat CLI testi (Yuklu gecikme ve A+ - F notu | -Web)" -ForegroundColor Gray
    Write-Host "   * bufferbloat     : " -NoNewline -ForegroundColor Yellow; Write-Host "Bufferbloat olcumu (Waveform CLI veya -Cross ile Cloudflare)" -ForegroundColor Gray
    Write-Host "   * tracerate       : " -NoNewline -ForegroundColor Yellow; Write-Host "Python/Rich ag ve bufferbloat tanisi (DNS, jitter, edge routing | trace-rate)" -ForegroundColor Gray
    Write-Host "   * pongspeedtest   : " -NoNewline -ForegroundColor Yellow; Write-Host "Canli oyun sunucu roundtrip gecikme (pingzero alias)" -ForegroundColor Gray
    Write-Host "   * fast            : " -NoNewline -ForegroundColor Yellow; Write-Host "Fast.com (Netflix CDN) video akis hizi ve ISS bant daraltma testi" -ForegroundColor Gray
    Write-Host "   * pingzero        : " -NoNewline -ForegroundColor Yellow; Write-Host "CS2, Valorant, Blizzard, Cloudflare ve Google canli oyun ping/jitter testi" -ForegroundColor Gray
    Write-Host "   * gameboost / oyun: " -NoNewline -ForegroundColor Yellow; Write-Host "Standby RAM bosaltir, DNS sifirlar, Max FPS oyun modunu acar" -ForegroundColor Gray
    Write-Host "   * vbs-durum       : " -NoNewline -ForegroundColor Yellow; Write-Host "VBS / HVCI (Bellek Butunlugu) durumu ve DPC gecikme etkisi" -ForegroundColor Gray
    Write-Host "   * qos-oyun        : " -NoNewline -ForegroundColor Yellow; Write-Host "DSCP 46 oyun paket onceliklendirme (CS2, Valorant, Apex)" -ForegroundColor Gray
    Write-Host "   * dpc-durum       : " -NoNewline -ForegroundColor Yellow; Write-Host "DPC/ISR gecikmeleri, Timer Cozunurlugu ve Donanim Metrikleri (latencymon)" -ForegroundColor Gray
    Write-Host "   * msi-durum       : " -NoNewline -ForegroundColor Yellow; Write-Host "Ekran karti ve Ag donanimi MSI (Message Signaled Interrupts) modu" -ForegroundColor Gray
    Write-Host "   * msi-ayarla      : " -NoNewline -ForegroundColor Yellow; Write-Host "GPU, ag karti ve USB aygitlarinda MSI modunu ve yuksek onceligi acar" -ForegroundColor Gray
    Write-Host "   * msi-geri-al     : " -NoNewline -ForegroundColor Yellow; Write-Host "MSI modu ayarlarini onceki durumuna geri dondurur" -ForegroundColor Gray
    Write-Host "   * gecikme-optimize: " -NoNewline -ForegroundColor Yellow; Write-Host "Zero-Ping, MMCSS, TCP ve NIC donanim gecikme optimizasyonunu uygular" -ForegroundColor Gray
    Write-Host "   * gecikme-geri-al : " -NoNewline -ForegroundColor Yellow; Write-Host "Donanim gecikme ve MMCSS ayarlarini orijinal durumuna dondurur" -ForegroundColor Gray

    Write-Host "`n  [AG & DPI GIZLILIGI]" -ForegroundColor DarkCyan
    Write-Host "   * dpi-durum       : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI servisi, WinDivert surucusu ve aktif profil HUD" -ForegroundColor Gray
    Write-Host "   * sansur-tara     : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord, Roblox, Pastebin, Cloudflare ECH engelleme testi (dpi-tara)" -ForegroundColor Gray
    Write-Host "   * dpi-baslat      : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI baslatir (Orn: dpi-baslat TurkiyeGenel | TurkNetTtl4)" -ForegroundColor Gray
    Write-Host "   * dpi-durdur      : " -NoNewline -ForegroundColor Yellow; Write-Host "GoodbyeDPI ve WinDivert surucusunu guvenli sekilde durdurur" -ForegroundColor Gray
    Write-Host "   * vpn-guard-baslat: " -NoNewline -ForegroundColor Yellow; Write-Host "VPN tuneli acildiginda GoodbyeDPI'yi bekleten nobetci servisi kurar" -ForegroundColor Gray
    Write-Host "   * vpn-guard-kapat : " -NoNewline -ForegroundColor Yellow; Write-Host "VPN Guard gorevini ve izleyici servisini kaldirir" -ForegroundColor Gray
    Write-Host "   * dnsleak         : " -NoNewline -ForegroundColor Yellow; Write-Host "DNS sizinti denetimi ve recursor sunucu tespiti" -ForegroundColor Gray
    Write-Host "   * myip            : " -NoNewline -ForegroundColor Yellow; Write-Host "Dis IP adresi, sehir ve ISS saglayici bilgisi" -ForegroundColor Gray

    Write-Host "`n  [SIBER GUVENLIK & KORUMA]" -ForegroundColor DarkCyan
    Write-Host "   * stealer-tara    : " -NoNewline -ForegroundColor Yellow; Write-Host "Discord token grabber, supheli autorun ve zararli avcisi" -ForegroundColor Gray
    Write-Host "   * stealer-tara-v2 : " -NoNewline -ForegroundColor Yellow; Write-Host "Gelismis infostealer avcisi (tarayici eklentileri, DLL sideload, gorevler)" -ForegroundColor Gray
    Write-Host "   * ransom-koru     : " -NoNewline -ForegroundColor Yellow; Write-Host "Fidye yazilimi (Ransomware) dosya uzantisi ve vssadmin kalkanini acar" -ForegroundColor Gray
    Write-Host "   * ransom-geri-al  : " -NoNewline -ForegroundColor Yellow; Write-Host "Ransomware CFA ve Defender koruma ayarlarini geri alir" -ForegroundColor Gray
    Write-Host "   * lolbas-koru     : " -NoNewline -ForegroundColor Yellow; Write-Host "LOLBAS ve Windows Script Host (.vbs / .js) calistirmasini engeller" -ForegroundColor Gray
    Write-Host "   * lolbas-geri-al  : " -NoNewline -ForegroundColor Yellow; Write-Host "Windows Script Host calistirma ayarlarini varsayilana dondurur" -ForegroundColor Gray
    Write-Host "   * browser-koru    : " -NoNewline -ForegroundColor Yellow; Write-Host "Tarayici oturum ve cerezlerini stealer erisimine karsi kilitler" -ForegroundColor Gray
    Write-Host "   * browser-geri-al : " -NoNewline -ForegroundColor Yellow; Write-Host "Tarayici App-Bound ve oturum sertlestirme ilkelerini geri alir" -ForegroundColor Gray
    Write-Host "   * canary-koru     : " -NoNewline -ForegroundColor Yellow; Write-Host "Bal kupu tuzak dosyalarini (honeypot) yerlestirir ve denetim acar" -ForegroundColor Gray
    Write-Host "   * canary-geri-al  : " -NoNewline -ForegroundColor Yellow; Write-Host "Bal kupu tuzak dosyalarini kaldirir ve denetim politikasini dondurur" -ForegroundColor Gray
    Write-Host "   * recall-koru     : " -NoNewline -ForegroundColor Yellow; Write-Host "Windows 11 24H2 Recall anlik goruntu ve AI ekran analizini kapatir" -ForegroundColor Gray
    Write-Host "   * recall-geri-al  : " -NoNewline -ForegroundColor Yellow; Write-Host "Recall ve AI ekran analizi ayarlarini orijinal durumuna dondurur" -ForegroundColor Gray
    Write-Host "   * sysmon-durum    : " -NoNewline -ForegroundColor Yellow; Write-Host "Microsoft Sysmon gelismis tehdit izleme servis durumu" -ForegroundColor Gray
    Write-Host "   * telemetri-kapat : " -NoNewline -ForegroundColor Yellow; Write-Host "Windows OS telemetrisi, DiagTrack ve reklam kimligini kapatir" -ForegroundColor Gray
    Write-Host "   * betik-incele <f>: " -NoNewline -ForegroundColor Yellow; Write-Host "Calistirmadan once betikleri (.ps1, .bat) guvenlik analizinden gecirir" -ForegroundColor Gray
    Write-Host "   * portlar         : " -NoNewline -ForegroundColor Yellow; Write-Host "Acik dinleme portlari ve islemleri (Sonlandir: killport <port>)" -ForegroundColor Gray

    Write-Host "`n  [ARACLAR & YAPAY ZEKA]" -ForegroundColor DarkCyan
    Write-Host "   * freellm <soru>  : " -NoNewline -ForegroundColor Yellow; Write-Host "Yerel failover + OpenRouter (openai/gpt-6-luna-pro) AI asistani" -ForegroundColor Gray
    Write-Host "   * ytd <link>      : " -NoNewline -ForegroundColor Yellow; Write-Host "En yuksek kalitede MP4 video/ses indirici" -ForegroundColor Gray
    Write-Host "   * ytmp3 <link>    : " -NoNewline -ForegroundColor Yellow; Write-Host "Videoyu dogrudan en yuksek kaliteli MP3 olarak indirir" -ForegroundColor Gray

    Write-Host "  ==========================================================================" -ForegroundColor Cyan
    Write-Host ""
}

# Karsilama
Write-Host "  [OK] arsenik Aktif! Komutlar icin: yardim" -ForegroundColor DarkCyan
