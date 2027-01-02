<#
.SYNOPSIS
    driverguncelle - Windows sıfırlama / temiz kurulum sonrası eksik sürücüleri bulur ve onarır.

.DESCRIPTION
    Önce sarı ünlemli (durumu OK olmayan) cihazları listeler. Sonra ağı sınar: 1.1.1.1:53 adresine
    1,5 saniyelik bir TCP bağlantısı. Bağlantı yoksa veya -Offline verildiyse doğrudan çevrimdışı
    moda geçer ve hiçbir internet çağrısı yapmaz. Bitişte hangi cihazların düzeldiğini, hangilerinin
    hâlâ eksik olduğunu yazar.

      Çevrimdışı: KaanUtil\Drivers altındaki .inf paketleri tools\DriverManager.ps1 -Offline ile
                  kurulur. DriverManager yoksa pnputil /add-driver <klasör>\*.inf /subdirs /install
                  kullanılır.
      Çevrimiçi : TLS 1.2 açılır. DriverManager, Windows Update'in yerleşik API'si
                  (Microsoft.Update.Session) ile Type='Driver' güncellemelerini arar ve yerel depoyla
                  birlikte kurar. PSGallery'den modül (PSWindowsUpdate) kurulmaz: aynı API zaten
                  Windows'ta var ve modül KaanUtil klasörünün dışına yazılırdı.

    -Install verilmezse hiçbir şey değişmez; yalnızca plan gösterilir (DriverManager -Mode DryRun).

    Yerel depo (KaanUtil\Drivers): Chipset, GPU, Network, Audio, Storage, Other alt klasörleri
    yalnızca düzen içindir; her .inf okunur ve yalnızca bu bilgisayardaki bir aygıtın HardwareID /
    CompatibleID'si ile eşleşen paket kurulur. Paketi internete bağlı bir bilgisayarda üreticinin
    resmi sayfasından indirip AÇILMIŞ olarak koyun (.inf, .sys ve .cat aynı klasörde); .exe
    çalıştırılmaz. Intel Chipset: SetupChipset.exe -extract <klasör>. NVIDIA: kurulum dosyasını
    NanaZip ile açın, INF'ler Display.Driver klasöründedir. İmzası doğrulanamayan paket otomatik
    kurulmaz. Klasörün tamamı USB belleğe taşınabilir; yollar her çalıştırmada bulunur. Paketler
    üretici lisanslıdır ve git'e girmez.

    Profilden kullanım: bu dosya nokta ile yüklendiğinde (. .\driverguncelle.ps1) yalnızca
    driverguncelle komutunu tanımlar, çalıştırmaz. Köprüyü kurmak için:
        . .\scripts\driverguncelle.ps1; Register-KaanDriverCommand -AllEditions

.PARAMETER Install
    Planı uygular (DriverManager -Mode Repair: sorunlu ve sürücüsü eksik cihazlar). Yönetici gerekir;
    değilse komut yükseltilmiş bir pencerede yeniden açılır. Etkileşimli oturumda plan onaylatılır.

.PARAMETER AutoReboot
    Kurulum yeniden başlatma gerektiriyorsa 60 saniye sonra yeniden başlatır ('shutdown /a' ile
    iptal edilebilir). Yalnızca -Install ile anlamlıdır.

.PARAMETER Offline
    Ağ testini atlar; internet kullanılmaz, yalnızca yerel depo.

.PARAMETER ListAll
    Yüklü tüm sürücülerin dökümünü verir (Win32_PnPSignedDriver).

.PARAMETER Advanced
    -Install ile: çalışan cihazlar için de daha yeni sürücüleri kurar (DriverManager -Mode Update).
    Ayrıca cihazların HardwareID / CompatibleID listelerini ve DriverManager ayrıntılarını gösterir.

.PARAMETER DriversPath
    Yerel sürücü deposu. Varsayılan: KaanUtil\Drivers.

.PARAMETER DryRun
    Yalnızca plan: -Install verilse bile hiçbir şey kurulmaz (KaanUtil penceresi DryRun kipinde bunu geçer).

.EXAMPLE
    driverguncelle                      # tanı + plan, hiçbir şey değişmez
.EXAMPLE
    driverguncelle -Install -Offline    # internet yok: Drivers\ klasöründen kur
.EXAMPLE
    driverguncelle -Install -AutoReboot
#>
[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$AutoReboot,
    [switch]$Offline,
    [switch]$ListAll,
    [switch]$Advanced,
    [string]$DriversPath,
    [switch]$DryRun
)

function Get-KaanDriverRoot {
    <# KaanUtil kökü: <kök>\scripts\driverguncelle.ps1 için iki üst klasör. Hiçbir yol sabit değildir. #>
    param([Parameter(Mandatory = $true)][string]$ScriptFile)
    return (Split-Path -Parent (Split-Path -Parent $ScriptFile))
}

function Test-KaanDriverAdmin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-KaanDriverNetwork {
    <# Ham TCP denemesi (varsayılan www.catalog.update.microsoft.com:443 / 1.1.1.1:443, 1,5 sn). #>
    param([string]$HostName = 'www.catalog.update.microsoft.com', [int]$Port = 443, [int]$TimeoutMs = 1500)
    $hosts = if ($PSBoundParameters.ContainsKey('HostName')) { @($HostName) } else { @('www.catalog.update.microsoft.com', '1.1.1.1') }
    foreach ($targetHost in $hosts) {
        $client = New-Object System.Net.Sockets.TcpClient
        $attempt = $null
        try {
            $attempt = $client.BeginConnect($targetHost, $Port, $null, $null)
            if ($attempt.AsyncWaitHandle.WaitOne($TimeoutMs) -and $client.Connected) {
                $client.EndConnect($attempt)
                return $true
            }
        } catch {
            $null = $_
        } finally {
            if ($null -ne $attempt -and $null -ne $attempt.AsyncWaitHandle) {
                try { $attempt.AsyncWaitHandle.Close() } catch { $null = $_ }
            }
            $client.Close()
        }
    }
    return $false
}

function Get-KaanDriverProblemDevice {
    <# Takılı ve durumu OK olmayan cihazlar; Get-PnpDevice olmayan sistemlerde Win32_PnPEntity. #>
    if (Get-Command -Name Get-PnpDevice -ErrorAction SilentlyContinue) {
        return @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'OK' } |
                ForEach-Object {
                    $probVal = if ($null -ne $_.PSObject.Properties['ConfigManagerErrorCode'] -and [int]$_.ConfigManagerErrorCode -ne 0) {
                        [int]$_.ConfigManagerErrorCode
                    } elseif ($null -ne $_.PSObject.Properties['Problem']) {
                        [int]$_.Problem
                    } else { 0 }
                    [pscustomobject]@{ InstanceId = [string]$_.InstanceId; Name = [string]$_.FriendlyName; Class = [string]$_.Class; Status = [string]$_.Status; Problem = $probVal }
                })
    }
    return @(Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction SilentlyContinue | Where-Object { $_.ConfigManagerErrorCode -ne 0 } |
            ForEach-Object { [pscustomobject]@{ InstanceId = [string]$_.PNPDeviceID; Name = [string]$_.Name; Class = [string]$_.PNPClass; Status = [string]$_.Status; Problem = [int]$_.ConfigManagerErrorCode } })
}

function Get-KaanDriverInfPackage {
    <# Depodaki tüm .inf dosyaları, alt klasörlerle birlikte. Klasör yoksa boş. #>
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return @() }
    return @(Get-ChildItem -LiteralPath $Path -Recurse -File -Filter '*.inf' -ErrorAction SilentlyContinue)
}

function Get-KaanDriverManagerMode {
    <# driverguncelle bayraklarının DriverManager -Mode karşılığı. #>
    param([switch]$Install, [switch]$Advanced)
    if (-not $Install) { return 'DryRun' }
    if ($Advanced) { return 'Update' }
    return 'Repair'
}

function Invoke-KaanDriverManager {
    <# tools\DriverManager.ps1'i Windows PowerShell 5.1 ile aynı konsolda çalıştırır; çıkış kodunu döndürür. #>
    param([Parameter(Mandatory = $true)][string]$Path, [Parameter(Mandatory = $true)][string[]]$Arguments)
    $windowsPowerShell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    # Aynı konsol, yönlendirme yok: DriverManager'ın onay soruları doğrudan kullanıcıya gelir.
    # Windows PowerShell 5.1 Start-Process argümanları tırnaklamadan birleştirir; boşluklu yollar tırnaklanır.
    $quoted = foreach ($argument in @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Path) + @($Arguments)) {
        if ($argument -match '\s') {
            $escArg = $argument
            if ($escArg.EndsWith('\')) { $escArg += '\' }
            '"{0}"' -f $escArg
        } else {
            $argument
        }
    }
    $process = $null
    try {
        $process = Start-Process -FilePath $windowsPowerShell -ArgumentList $quoted -NoNewWindow -Wait -PassThru
        return $process.ExitCode
    } finally {
        if ($process -is [System.IDisposable]) { $process.Dispose() }
    }
}

function Invoke-KaanDriverPnpUtil {
    <# DriverManager yoksa: .cat imzasi ve mevcut donanim HardwareID eslesmesi dogrulanarak pnputil /add-driver <inf> /install. -Apply yoksa yalnizca plan. #>
    param([Parameter(Mandatory = $true)][string]$Path, [switch]$Apply)
    $infs = @(Get-KaanDriverInfPackage -Path $Path | Where-Object { [string]::Equals($_.Extension, '.inf', [StringComparison]::OrdinalIgnoreCase) })
    if ($infs.Count -eq 0) {
        Write-Host ("  {0} içinde .inf yok. Nasil konulacagi: Get-Help driverguncelle -Full." -f $Path) -ForegroundColor Yellow
        return 0
    }

    # Mevcut takili aygitlarin HardwareID / CompatibleID kumesini topla
    $presentHwIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    try {
        if (Get-Command -Name Get-PnpDevice -ErrorAction SilentlyContinue) {
            foreach ($dev in @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue)) {
                try {
                    $props = @(Get-PnpDeviceProperty -InstanceId $dev.InstanceId -KeyName 'DEVPKEY_Device_HardwareIds', 'DEVPKEY_Device_CompatibleIds' -ErrorAction SilentlyContinue)
                    foreach ($p in $props) {
                        foreach ($id in @($p.Data)) {
                            if (-not [string]::IsNullOrWhiteSpace($id)) { [void]$presentHwIds.Add(([string]$id).Trim()) }
                        }
                    }
                } catch { $null = $_ }
            }
        } else {
            foreach ($ent in @(Get-CimInstance -ClassName Win32_PnPEntity -ErrorAction SilentlyContinue)) {
                foreach ($id in @($ent.HardwareID) + @($ent.CompatibleID)) {
                    if (-not [string]::IsNullOrWhiteSpace($id)) { [void]$presentHwIds.Add(([string]$id).Trim()) }
                }
            }
        }
    } catch {
        Write-Host ("  Donanim kimlikleri okunamadi: {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    }

    $verifiedInfs = New-Object System.Collections.Generic.List[System.IO.FileInfo]
    $resolveInfToken = {
        param([string]$Val, [hashtable]$Strings)
        if ([string]::IsNullOrWhiteSpace($Val)) { return '' }
        $tokenMap = $Strings
        $v = $Val.Trim().Trim('"')
        $v = [regex]::Replace($v, '%([^%]+)%', {
            param($m)
            $tk = $m.Groups[1].Value.ToLowerInvariant()
            if ($tokenMap.ContainsKey($tk)) { return [string]$tokenMap[$tk] }
            return $m.Value
        })
        return $v.Trim().Trim('"')
    }
    foreach ($inf in $infs) {
        $infText = ''
        try { $infText = [System.IO.File]::ReadAllText($inf.FullName) } catch { $infText = '' }
        if ([string]::IsNullOrWhiteSpace($infText)) {
            Write-Host ("  [Atlandi] {0}: INF okunamadi." -f $inf.Name) -ForegroundColor Yellow
            continue
        }

        # INF bolumlerini yorumlardan temizleyerek ayristir
        $sections = @{}
        $curSec = ''
        foreach ($rawLine in ($infText -split "`r?`n")) {
            $cleanLine = $rawLine
            $inQuote = $false
            for ($ci = 0; $ci -lt $cleanLine.Length; $ci++) {
                $ch = $cleanLine[$ci]
                if ($ch -eq '"') { $inQuote = -not $inQuote }
                elseif ($ch -eq ';' -and -not $inQuote) { $cleanLine = $cleanLine.Substring(0, $ci); break }
            }
            $cleanLine = $cleanLine.Trim()
            if ([string]::IsNullOrWhiteSpace($cleanLine)) { continue }
            if ($cleanLine -match '^\[([^\]]+)\]$') {
                $curSec = $Matches[1].Trim().ToLowerInvariant()
                if (-not $sections.ContainsKey($curSec)) { $sections[$curSec] = New-Object System.Collections.Generic.List[string] }
                continue
            }
            if ($curSec) { $sections[$curSec].Add($cleanLine) }
        }
        $stringsMap = @{}
        if ($sections.ContainsKey('strings')) {
            foreach ($sl in $sections['strings']) {
                $eq = $sl.IndexOf('=')
                if ($eq -gt 0) { $stringsMap[$sl.Substring(0, $eq).Trim().ToLowerInvariant()] = $sl.Substring($eq + 1).Trim().Trim('"') }
            }
        }
        $verMap = @{}
        if ($sections.ContainsKey('version')) {
            foreach ($vl in $sections['version']) {
                $eq = $vl.IndexOf('=')
                if ($eq -gt 0) { $verMap[$vl.Substring(0, $eq).Trim().ToLowerInvariant()] = $vl.Substring($eq + 1).Trim() }
            }
        }

        # 1. INF [Version] CatalogFile bildirimi, dizin siniri ve imza + katalog ozet dogrulamasi
        $catKeyList = New-Object System.Collections.Generic.List[string]
        foreach ($bk in @($verMap.Keys | Where-Object { $_ -like 'catalogfile.ntamd64.*' } | Sort-Object Length -Descending)) { $catKeyList.Add([string]$bk) }
        foreach ($ck in @('catalogfile.ntamd64', 'catalogfile.nt', 'catalogfile')) { if (-not $catKeyList.Contains($ck)) { $catKeyList.Add($ck) } }
        $declaredCat = ''
        foreach ($ck in $catKeyList) {
            if ($verMap.ContainsKey($ck) -and -not [string]::IsNullOrWhiteSpace([string]$verMap[$ck])) {
                $declaredCat = & $resolveInfToken ([string]$verMap[$ck]) $stringsMap
                break
            }
        }
        if ([string]::IsNullOrWhiteSpace($declaredCat)) {
            Write-Host ("  [Atlandi] {0}: INF icinde CatalogFile tanimli degil." -f $inf.Name) -ForegroundColor Yellow
            continue
        }
        $dirFull = [System.IO.Path]::GetFullPath($inf.DirectoryName).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
        $catFull = if ([System.IO.Path]::IsPathRooted($declaredCat)) { [System.IO.Path]::GetFullPath($declaredCat) } else { [System.IO.Path]::GetFullPath((Join-Path $inf.DirectoryName $declaredCat)) }
        if (-not $catFull.StartsWith($dirFull, [StringComparison]::OrdinalIgnoreCase)) {
            Write-Host ("  [Atlandi] {0}: CatalogFile dizin disina cikiyor ({1})." -f $inf.Name, $declaredCat) -ForegroundColor Yellow
            continue
        }
        if (-not (Test-Path -LiteralPath $catFull -PathType Leaf)) {
            Write-Host ("  [Atlandi] {0}: beyan edilen .cat dosyasi bulunamadi ({1})." -f $inf.Name, $declaredCat) -ForegroundColor Yellow
            continue
        }
        $catValid = $false
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $catFull -ErrorAction Stop
            $catValid = ($sig.Status -eq 'Valid')
        } catch { $catValid = $false }
        if (-not $catValid) {
            Write-Host ("  [Atlandi] {0}: .cat imzasi gecerli degil (Status != Valid)." -f $inf.Name) -ForegroundColor Yellow
            continue
        }
        if (Get-Command -Name 'Test-FileCatalog' -ErrorAction SilentlyContinue) {
            $catVerified = $false
            try {
                $catRes = Test-FileCatalog -CatalogFilePath $catFull -Path $inf.DirectoryName -Detailed -ErrorAction Stop
                if ($catRes.Status -eq 'Valid') {
                    $catVerified = $true
                } else {
                    $hasMismatch = ($null -ne $catRes.PSObject.Properties['HashMismatch'] -and $catRes.HashMismatch -and @($catRes.HashMismatch).Count -gt 0)
                    $hasUncatalogedCode = $false
                    if (-not $hasMismatch -and $catRes.CatalogItems -and $catRes.PathItems) {
                        $catNormMap = [System.Collections.Generic.Dictionary[string, string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                        foreach ($ckItem in $catRes.CatalogItems.Keys) {
                            $ckNorm = ([string]$ckItem).Replace('/', '\').TrimStart('\')
                            $catNormMap[$ckNorm] = [string]$catRes.CatalogItems[$ckItem]
                        }
                        $codeExtRx = [regex]::new('\.(sys|dll|exe|drv|ocx|cpl|scr|cat|msi|inf|ps1|psm1|psd1|bat|cmd|vbs|vbe|js|jse|wsf|wsh|hta|msc|reg|sct|wsc)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
                        foreach ($pkItem in $catRes.PathItems.Keys) {
                            $pkNorm = ([string]$pkItem).Replace('/', '\').TrimStart('\')
                            if ($catNormMap.ContainsKey($pkNorm)) {
                                if (-not [string]::Equals($catNormMap[$pkNorm], [string]$catRes.PathItems[$pkItem], [StringComparison]::OrdinalIgnoreCase)) {
                                    $hasMismatch = $true
                                    break
                                }
                            } elseif ($codeExtRx.IsMatch($pkNorm)) {
                                $hasUncatalogedCode = $true
                                break
                            }
                        }
                        if (-not $hasMismatch -and -not $hasUncatalogedCode) {
                            $dirPrefixLen = [System.IO.Path]::GetFullPath($inf.DirectoryName).TrimEnd('\', '/').Length + 1
                            $infFullNorm = [System.IO.Path]::GetFullPath($inf.FullName)
                            $infRel = if ($infFullNorm.Length -gt $dirPrefixLen) { $infFullNorm.Substring($dirPrefixLen).Replace('/', '\') } else { $inf.Name }
                            $ck = @($catRes.CatalogItems.Keys | Where-Object {
                                $kn = ([string]$_).Replace('/', '\').TrimStart('\')
                                [string]::Equals($kn, $infRel, [StringComparison]::OrdinalIgnoreCase)
                            }) | Select-Object -First 1
                            $pk = @($catRes.PathItems.Keys | Where-Object {
                                $pn = ([string]$_).Replace('/', '\').TrimStart('\')
                                [string]::Equals($pn, $infRel, [StringComparison]::OrdinalIgnoreCase)
                            }) | Select-Object -First 1
                            if ($ck -and $pk -and [string]::Equals([string]$catRes.CatalogItems[$ck], [string]$catRes.PathItems[$pk], [StringComparison]::OrdinalIgnoreCase)) {
                                $catVerified = $true
                            }
                        }
                    }
                }
            } catch { $catVerified = $false }
            if (-not $catVerified) {
                Write-Host ("  [Atlandi] {0}: INF dosyasi .cat katalog ozetiyle eslesmedi." -f $inf.Name) -ForegroundColor Yellow
                continue
            }
        }

        # 2. [Manufacturer] model bolumlerinden gercek HardwareID eslesmesi (fail-closed)
        if ($presentHwIds.Count -eq 0) {
            Write-Host ("  [Atlandi] {0}: donanim kimlikleri alinamadi; guvenlik geregi kurulmadi." -f $inf.Name) -ForegroundColor Yellow
            continue
        }
        $infHwIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        if ($sections.ContainsKey('manufacturer')) {
            $modelSecs = New-Object System.Collections.Generic.List[string]
            foreach ($ml in $sections['manufacturer']) {
                $eq = $ml.IndexOf('=')
                if ($eq -lt 0) { continue }
                $parts = @($ml.Substring($eq + 1).Split(',') | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                if ($parts.Count -eq 0) { continue }
                $baseModel = (& $resolveInfToken $parts[0] $stringsMap).ToLowerInvariant()
                if (-not $modelSecs.Contains($baseModel)) { $modelSecs.Add($baseModel) }
                for ($pi = 1; $pi -lt $parts.Count; $pi++) {
                    $decModel = ($baseModel + '.' + $parts[$pi].Trim().ToLowerInvariant())
                    if (-not $modelSecs.Contains($decModel)) { $modelSecs.Add($decModel) }
                }
            }
            foreach ($ms in $modelSecs) {
                if (-not $sections.ContainsKey($ms)) { continue }
                foreach ($dl in $sections[$ms]) {
                    $eq = $dl.IndexOf('=')
                    if ($eq -lt 0) { continue }
                    $vals = $dl.Substring($eq + 1).Split(',')
                    for ($vi = 1; $vi -lt $vals.Count; $vi++) {
                        $hid = $vals[$vi].Trim().Trim('"')
                        if ($hid.Length -ge 4) { [void]$infHwIds.Add($hid) }
                    }
                }
            }
        }
        $matchesHw = $false
        foreach ($hid in $infHwIds) {
            if ($presentHwIds.Contains($hid)) { $matchesHw = $true; break }
        }
        if (-not $matchesHw) {
            Write-Host ("  [Atlandi] {0}: bu bilgisayardaki takili bir aygitla eslesmedi." -f $inf.Name) -ForegroundColor DarkGray
            continue
        }

        $verifiedInfs.Add($inf)
    }

    if ($verifiedInfs.Count -eq 0) {
        Write-Host '  Imzasi gecerli ve mevcut donanimla eslesen .inf paketi bulunamadi.' -ForegroundColor Yellow
        return 0
    }

    if (-not $Apply) {
        Write-Host ("  [Plan] pnputil ile {0}/{1} dogrulanmis INF eklenecek ve eslesen cihazlara kurulacak." -f $verifiedInfs.Count, $infs.Count) -ForegroundColor Cyan
        return 0
    }

    $pnputil = Join-Path $env:SystemRoot 'System32\pnputil.exe'
    $lastCode = 0
    foreach ($inf in $verifiedInfs) {
        $global:LASTEXITCODE = 0
        $output = & $pnputil /add-driver $inf.FullName /install 2>&1 | Out-String
        $code = $LASTEXITCODE
        Write-Host ($output.Trim()) -ForegroundColor DarkGray
        switch ($code) {
            0 { Write-Host ("  pnputil ({0}): paket eklendi." -f $inf.Name) -ForegroundColor Green }
            3010 { Write-Host ("  pnputil ({0}): kuruldu, yeniden başlatma gerekli." -f $inf.Name) -ForegroundColor Yellow; if ($lastCode -in @(0, 259, 1641)) { $lastCode = 3010 } }
            1641 { Write-Host ("  pnputil ({0}): kuruldu, yeniden başlatma başlatıldı." -f $inf.Name) -ForegroundColor Yellow; if ($lastCode -eq 0) { $lastCode = 1641 } }
            259 { Write-Host ("  pnputil ({0}): paket eklendi ama hiçbir cihaz güncellenmedi (daha iyi eşleşme yok)." -f $inf.Name) -ForegroundColor Yellow }
            default { Write-Host ("  pnputil ({0}) başarısız (çıkış kodu {1})." -f $inf.Name, $code) -ForegroundColor Red; $lastCode = $code }
        }
    }
    return $lastCode
}

function Show-KaanDriverDevice {
    param([object[]]$Devices, [string]$Title, [switch]$Advanced)
    Write-Host ''
    Write-Host ("{0} ({1})" -f $Title, @($Devices).Count) -ForegroundColor Cyan
    if (@($Devices).Count -eq 0) { Write-Host '  Sorunlu cihaz yok.' -ForegroundColor Green; return }
    foreach ($d in $Devices) {
        $name = if ([string]::IsNullOrWhiteSpace($d.Name)) { '(adsız cihaz)' } else { $d.Name }
        # 28 = sürücü yüklü değil, 22 = devre dışı, 14 = yeniden başlatma bekliyor
        $hint = switch ($d.Problem) { 28 { 'sürücü yok' } 22 { 'devre dışı' } 14 { 'yeniden başlatma bekliyor' } 0 { $d.Status } default { "kod $($d.Problem)" } }
        Write-Host ("  [!] {0}  <{1}>  {2}" -f $name, $d.Class, $hint) -ForegroundColor Yellow
        if (-not $Advanced) { continue }
        try {
            $ids = @(Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName 'DEVPKEY_Device_HardwareIds', 'DEVPKEY_Device_CompatibleIds' -ErrorAction Stop)
            foreach ($p in $ids) {
                $label = if ($p.KeyName -eq 'DEVPKEY_Device_HardwareIds') { 'HardwareID  ' } else { 'CompatibleID' }
                foreach ($id in @($p.Data)) { if ($id) { Write-Host ("        {0}: {1}" -f $label, $id) -ForegroundColor DarkGray } }
            }
        } catch {
            Write-Host ("        InstanceId  : {0}" -f $d.InstanceId) -ForegroundColor DarkGray
        }
    }
}

function driverguncelle {
    [CmdletBinding()]
    param(
        [switch]$Install,
        [switch]$AutoReboot,
        [switch]$Offline,
        [switch]$ListAll,
        [switch]$Advanced,
        [string]$DriversPath,
        [switch]$DryRun
    )

    # -DryRun her zaman kazanır: plan gösterilir, hiçbir şey kurulmaz
    if ($DryRun) { $Install = $false }

    # Nokta ile yüklenmiş olsa da fonksiyonun tanımlandığı dosya bilinir; kök oradan bulunur
    $scriptFile = $MyInvocation.MyCommand.ScriptBlock.File
    $root = Get-KaanDriverRoot -ScriptFile $scriptFile
    if ([string]::IsNullOrWhiteSpace($DriversPath)) { $DriversPath = Join-Path $root 'Drivers' }
    if ($DriversPath -cnotmatch '^[A-Za-z]:\\$') { $DriversPath = $DriversPath.TrimEnd('\') }
    $driverManager = Join-Path $root 'tools\DriverManager.ps1'
    $localAppData = if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) { $env:LOCALAPPDATA } else { [Environment]::GetFolderPath('LocalApplicationData') }
    $localStateFile = Join-Path $localAppData 'KaanUtil\DriverManager\State\DriverManager-state.json'
    $legacyStateFile = Join-Path $root 'tools\State\DriverManager-state.json'
    $stateFile = if ((Test-Path -LiteralPath $localStateFile) -or (-not (Test-Path -LiteralPath $legacyStateFile))) { $localStateFile } else { $legacyStateFile }

    Write-Host ''
    Write-Host '=== driverguncelle: KaanUtil sürücü onarımı ===' -ForegroundColor Cyan

    if ($Install -and -not (Test-KaanDriverAdmin)) {
        # Kurulum yönetici ister; aynı komut yükseltilmiş pencerede yeniden açılır
        $relaunch = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', ('"{0}"' -f $scriptFile))
        foreach ($name in @('Install', 'AutoReboot', 'Offline', 'ListAll', 'Advanced')) {
            if ($PSBoundParameters.ContainsKey($name) -and $PSBoundParameters[$name]) { $relaunch += "-$name" }
        }
        if ($PSBoundParameters.ContainsKey('DriversPath')) {
            $relaunchDrv = if ($DriversPath.EndsWith('\')) { $DriversPath + '\' } else { $DriversPath }
            $relaunch += @('-DriversPath', ('"{0}"' -f $relaunchDrv))
        }
        # Dosya olarak çalıştırılınca 'exit $LASTEXITCODE' bu değeri döndürür; atanmazsa önceki bir
        # komutun kodu kalır ve reddedilen UAC isteği çağırana başarı gibi görünür
        try {
            Start-Process -FilePath (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList $relaunch -Verb RunAs -ErrorAction Stop | Out-Null
            Write-Host 'Kurulum yönetici izni istiyor; yükseltilmiş pencerede devam ediliyor.' -ForegroundColor Yellow
            $global:LASTEXITCODE = 0
        } catch {
            Write-Host "PowerShell'i Yönetici olarak açıp tekrar deneyin (yükseltme reddedildi)." -ForegroundColor Red
            $global:LASTEXITCODE = 1
        }
        return
    }

    $before = @(Get-KaanDriverProblemDevice)
    Show-KaanDriverDevice -Devices $before -Title 'Başlangıçta sorunlu cihazlar' -Advanced:$Advanced

    if ($ListAll) {
        Write-Host ''
        Write-Host 'Yüklü sürücüler (Win32_PnPSignedDriver)' -ForegroundColor Cyan
        Get-CimInstance -ClassName Win32_PnPSignedDriver -ErrorAction SilentlyContinue |
            Where-Object { $_.DeviceName } |
            Sort-Object DeviceClass, DeviceName |
            Select-Object DeviceClass, DeviceName, DriverVersion, @{ Name = 'DriverDate'; Expression = { if ($_.DriverDate) { $_.DriverDate.ToString('yyyy-MM-dd') } } }, DriverProviderName, InfName |
            Format-Table -AutoSize | Out-String -Width 220 | Write-Host
    }

    $online = $false
    Write-Host ''
    if ($Offline) {
        Write-Host 'Çevrimdışı mod (-Offline): ağ testi yapılmadı, internet kullanılmayacak.' -ForegroundColor Yellow
    } elseif (Test-KaanDriverNetwork) {
        $online = $true
        Write-Host 'Ağ var (443): Windows Update ve yerel depo birlikte kullanılacak.' -ForegroundColor Green
        # Eski sistemlerde varsayılan TLS 1.0 olabilir; Microsoft Update TLS 1.2 ister
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } else {
        Write-Host 'Ağ yok (443 yanıt vermedi): çevrimdışı moda geçildi.' -ForegroundColor Yellow
    }

    $mode = Get-KaanDriverManagerMode -Install:$Install -Advanced:$Advanced
    Write-Host ("Sürücü deposu: {0}{1}" -f $DriversPath, $(if (Test-Path -LiteralPath $DriversPath -PathType Container) { '' } else { ' (klasör yok)' }))

    $exitCode = 0
    if (Test-Path -LiteralPath $driverManager -PathType Leaf) {
        $dmArgs = @('-Mode', $mode, '-DriversPath', $DriversPath, '-NoElevate')
        if (-not $online) { $dmArgs += '-Offline' }
        Write-Host ("DriverManager çalıştırılıyor: -Mode {0}{1}" -f $mode, $(if (-not $online) { ' -Offline' } else { '' })) -ForegroundColor Cyan
        $exitCode = [int](Invoke-KaanDriverManager -Path $driverManager -Arguments $dmArgs)
    } else {
        Write-Host ("tools\DriverManager.ps1 bulunamadı ({0}); yerel pnputil kullanılıyor." -f $driverManager) -ForegroundColor Yellow
        if ($online) { Write-Host '  pnputil yalnızca yerel depoyu kurar; Windows Update için DriverManager gerekir.' -ForegroundColor DarkGray }
        $pnpCode = Invoke-KaanDriverPnpUtil -Path $DriversPath -Apply:$Install
        if (@(0, 3010, 1641, 259) -notcontains $pnpCode) { $exitCode = 2 }
    }

    $after = @(Get-KaanDriverProblemDevice)
    $afterIds = [System.Collections.Generic.Dictionary[string, bool]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($d in $after) { $afterIds[$d.InstanceId] = $true }
    $fixed = @($before | Where-Object { -not $afterIds.ContainsKey($_.InstanceId) })

    Write-Host ''
    Write-Host ("Düzelen cihazlar ({0})" -f $fixed.Count) -ForegroundColor Cyan
    foreach ($d in $fixed) { Write-Host ("  [OK] {0}" -f $d.Name) -ForegroundColor Green }
    if ($fixed.Count -eq 0) { Write-Host '  (yok)' -ForegroundColor DarkGray }
    Show-KaanDriverDevice -Devices $after -Title 'Hâlâ sorunlu cihazlar' -Advanced:$Advanced

    if (-not $Install) {
        Write-Host ''
        Write-Host 'Hiçbir şey değiştirilmedi. Uygulamak için: driverguncelle -Install' -ForegroundColor Cyan
    }

    $rebootNeeded = @($after | Where-Object { $_.Problem -eq 14 }).Count -gt 0
    if ($Install -and (Test-Path -LiteralPath $stateFile -PathType Leaf)) {
        try {
            $state = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($state.RebootRequired -eq $true) { $rebootNeeded = $true }
        } catch {
            Write-Host ("DriverManager durum dosyası okunamadı: {0}" -f $_.Exception.Message) -ForegroundColor DarkGray
        }
    }
    if ($rebootNeeded) {
        if ($Install -and $AutoReboot) {
            Write-Host 'Yeniden başlatma gerekli: 60 saniye sonra yeniden başlatılacak. İptal: shutdown /a' -ForegroundColor Yellow
            & (Join-Path $env:SystemRoot 'System32\shutdown.exe') /r /t 60 /c 'KaanUtil driverguncelle: surucu kurulumu icin yeniden baslatma'
        } else {
            Write-Host 'Yeniden başlatma gerekli. Kurulumun tamamlanması için bilgisayarı yeniden başlatın.' -ForegroundColor Yellow
        }
    }

    $global:LASTEXITCODE = $exitCode
}

function Get-KaanDriverAnsiEncoding {
    <# BOM'suz profili Windows PowerShell 5.1 sistemin ANSI kod sayfasıyla (GetACP) okur. Encoding.Default 5.1'de o sayfadır ama PowerShell 7'de UTF-8'dir; bu yüzden sayfa kayıt defterinden alınır. Okunamazsa bayt-bayta kayıpsız Latin1. #>
    try {
        $codePage = [int](Get-ItemPropertyValue -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\CodePage' -Name 'ACP' -ErrorAction Stop)
        if ($codePage -gt 0 -and $codePage -ne 65001) { return [System.Text.Encoding]::GetEncoding($codePage) }
    } catch {
        Write-Verbose ('ANSI kod sayfası okunamadı: ' + $_.Exception.Message)
    }
    return [System.Text.Encoding]::GetEncoding(28591)
}

function Register-KaanDriverCommand {
    <#
    .SYNOPSIS
        driverguncelle komutunu PowerShell profiline tek satırlık bir köprüyle ekler (veya kaldırır).

    .DESCRIPTION
        Profile kod kopyalanmaz; yalnızca bu dosyanın O ANKİ yolunu koşullu yükleyen bir satır yazılır:
            if (Test-Path '<yol>\scripts\driverguncelle.ps1') { . '<yol>\scripts\driverguncelle.ps1' }  # KaanUtil driverguncelle
        Yol sabit yazılmaz, bu dosyanın bulunduğu yerden bulunur. KaanUtil başka bir sürücüye
        (ör. USB bellek E: yerine F:) taşınınca komut yeniden çalıştırılır ve eski satır yenisiyle
        değiştirilir. Bellek takılı değilken Test-Path yüzünden profil hata vermez.

        Profil değişmeden önce %LocalAppData%\KaanUtil\DriverManager\ProfileBackups altına yedeklenir;
        KaanUtil klasörü içine çalışma verisi bırakılmaz. Mevcut satırlar ve dosyanın kodlaması korunur; yalnızca köprü
        satırı ASCII dışı karakter içeriyorsa (ör. Masaüstü) dosya UTF-8 BOM ile yazılır, çünkü
        Windows PowerShell 5.1 BOM'suz dosyayı ANSI okur ve yolu bozar.

    .PARAMETER ProfilePath
        Değiştirilecek profil dosyası. Varsayılan: $PROFILE (bu PowerShell'in CurrentUserCurrentHost profili).

    .PARAMETER AllEditions
        Hem Windows PowerShell 5.1 hem PowerShell 7 profiline ekler.

    .PARAMETER Remove
        Köprü satırını kaldırır.

    .EXAMPLE
        Register-KaanDriverCommand -AllEditions
    .EXAMPLE
        Register-KaanDriverCommand -Remove -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [string]$ProfilePath,
        [switch]$AllEditions,
        [switch]$Remove
    )

    $marker = '# KaanUtil driverguncelle'
    $scriptFile = $MyInvocation.MyCommand.ScriptBlock.File
    $quoted = $scriptFile.Replace("'", "''")
    $bridge = "if (Test-Path -LiteralPath '$quoted') { . '$quoted' }  $marker"

    $targets = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($ProfilePath)) {
        $targets.Add($ProfilePath)
    } elseif ($AllEditions) {
        # Belgeler klasörü OneDrive'a yönlendirilmiş olabilir; ortam değişkeni değil kabuk klasörü kullanılır
        $documents = [Environment]::GetFolderPath('MyDocuments')
        $targets.Add((Join-Path $documents 'WindowsPowerShell\Microsoft.PowerShell_profile.ps1'))
        $targets.Add((Join-Path $documents 'PowerShell\Microsoft.PowerShell_profile.ps1'))
    } else {
        $targets.Add([string]$PROFILE)
    }

    foreach ($target in $targets) {
        $exists = Test-Path -LiteralPath $target -PathType Leaf
        # Bir if ifadesinden dönen boş dizi $null'a açılır; boş dizi ayrıca atanır
        $bytes = New-Object byte[] 0
        if ($exists) { $bytes = [IO.File]::ReadAllBytes($target) }

        # Kodlamayı koru: BOM varsa ona göre, yoksa geçerli UTF-8 mi diye bakılır; değilse ANSI
        $encoding = New-Object System.Text.UTF8Encoding($true)
        $preamble = 0
        if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
            $preamble = 3
        } elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
            $encoding = New-Object System.Text.UnicodeEncoding($false, $true); $preamble = 2
        } elseif ($bytes.Length -gt 0) {
            try {
                $null = (New-Object System.Text.UTF8Encoding($false, $true)).GetString($bytes)
                $encoding = New-Object System.Text.UTF8Encoding($false)
            } catch {
                $encoding = Get-KaanDriverAnsiEncoding
            }
        }
        $text = $encoding.GetString($bytes, $preamble, $bytes.Length - $preamble)
        $newline = if ($text.Contains("`r`n") -or -not $text.Contains("`n")) { "`r`n" } else { "`n" }
        $lines = @($text -split "\r?\n")
        if ($lines.Count -gt 0 -and $lines[-1] -eq '') { $lines = @($lines[0..($lines.Count - 2)]) }
        if ($text.Length -eq 0) { $lines = @() }

        # -eq ile karşılaştırma: tr-TR altında -like/-match 'I' harfinde eşleşmeyebilir
        $kept = @($lines | Where-Object { -not $_.TrimEnd().EndsWith($marker, [StringComparison]::Ordinal) })
        $hadBridge = $kept.Count -ne $lines.Count
        $current = @($lines | Where-Object { $_ -eq $bridge }).Count -eq 1 -and $hadBridge -and ($lines.Count - $kept.Count) -eq 1

        if ($Remove) {
            if (-not $hadBridge) { Write-Host "Köprü yok: $target" -ForegroundColor DarkGray; continue }
            $result = $kept
            $verb = 'kaldırıldı'
        } else {
            if ($current) { Write-Host "Köprü zaten güncel: $target" -ForegroundColor Green; continue }
            $result = @($kept) + $bridge
            $verb = if ($hadBridge) { 'yeni konumla güncellendi' } else { 'eklendi' }
        }

        if (-not $PSCmdlet.ShouldProcess($target, "driverguncelle profil köprüsü $verb")) { continue }

        if ($exists) {
            $localRoot = if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
                Join-Path $env:LOCALAPPDATA 'KaanUtil\DriverManager'
            } else {
                Join-Path (Get-KaanDriverRoot -ScriptFile $scriptFile) 'tools\State'
            }
            $backupDir = Join-Path $localRoot 'ProfileBackups'
            $null = New-Item -ItemType Directory -Path $backupDir -Force
            $editionTag = if ([regex]::IsMatch($target, 'WindowsPowerShell', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))) { 'winps51' } else { 'ps7' }
            $backupName = '{0}-{1}-{2}.ps1' -f ([IO.Path]::GetFileNameWithoutExtension($target)), $editionTag, (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
            [IO.File]::WriteAllBytes((Join-Path $backupDir $backupName), $bytes)
        } else {
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force
        }

        # Windows PowerShell 5.1 okur BOM'suz dosyayı ANSI sayar: köprü satırında ASCII dışı karakter
        # (ör. Masaüstü) varsa UTF-8 BOM'suz ya da ANSI bir profilde bozulur. Dosya UTF-8 BOM ile
        # yazılır; mevcut satırlar kendi kodlamalarıyla çözüldüğü için karakterleri korunur.
        # UTF-16 (BOM'lu) profil olduğu gibi kalır.
        $bridgeNeedsBom = (-not $Remove) -and $preamble -eq 0 -and ($bridge -match '[^\x00-\x7F]')
        if ($bridgeNeedsBom) { $encoding = New-Object System.Text.UTF8Encoding($true) }
        $body = if (@($result).Count -gt 0) { (@($result) -join $newline) + $newline } else { '' }
        $out = New-Object System.Collections.Generic.List[byte]
        if ($preamble -gt 0 -or -not $exists -or $bridgeNeedsBom) { $out.AddRange($encoding.GetPreamble()) }
        $out.AddRange($encoding.GetBytes($body))
        [IO.File]::WriteAllBytes($target, $out.ToArray())
        Write-Host "Köprü ${verb}: $target" -ForegroundColor Green
    }
}

# Nokta ile yüklenince (profil köprüsü) yalnızca komutlar tanımlanır; dosya çalıştırılınca komut çalışır
if ($MyInvocation.InvocationName -ne '.') {
    driverguncelle @PSBoundParameters
    exit $LASTEXITCODE
}
