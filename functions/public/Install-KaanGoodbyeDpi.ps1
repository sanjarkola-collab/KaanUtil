function Get-KaanGoodbyeDpiBinary {
    <#
    .SYNOPSIS
        GoodbyeDPI-Turkey arsivini hazirlar: once KaanUtil ile gelen yerel kopya, yoksa resmi surum
        indirilir; SHA-256 dogrulanir ve acilir.
    .DESCRIPTION
        Onceki surumde HIC olmayan adim buydu: kod yalnizca eski SecureCore /
        CrysisDaye yollarina bakiyor, bulamazsa basarisiz donuyordu. Bu yuzden
        temiz bir makinede GoodbyeDPI asla kurulamiyordu (bulgu K-01).

        Kaynak sirasi: assets\offline altindaki, manifestte SHA-256'si sabitlenmis kopya
        (Get-KaanAssetPath -Verify); o yoksa release.url. Cevrimdisi kipte ($sync.Offline)
        yerel kopya yoksa indirme denenmez.
    #>
    [CmdletBinding()]
    param(
        [string]$InstallDir = "$env:ProgramData\KaanToolbox\GoodbyeDPI",
        [switch]$Force,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $isArm64 = ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') -or ($env:PROCESSOR_ARCHITEW6432 -eq 'ARM64')
    if (-not $isArm64) {
        try {
            if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq [System.Runtime.InteropServices.Architecture]::Arm64) {
                $isArm64 = $true
            }
        } catch {
            Write-Verbose "OSArchitecture kontrolu atlandi: $($_.Exception.Message)"
        }
    }
    if ($isArm64) {
        Write-KaanUiLog -Level "ERROR" -Component "GoodbyeDPI" -Message "ARM64 mimarisi algilandi: WinDivert cekirdek surucusu ARM64 Windows sistemlerde desteklenmediginden kurulum iptal edildi."
        return $null
    }

    $release = $null
    if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi -and $sync.configs.goodbyedpi.Service) {
        $release = $sync.configs.goodbyedpi.Service.release
    }
    $url = if ($release -and $release.url) { [string]$release.url }
           else { "https://github.com/cagritaskn/GoodbyeDPI-Turkey/releases/download/release-0.2.3rc3-turkey/goodbyedpi-0.2.3rc3-turkey.zip" }

    # Dogrulanmis referans degerler (26.08.2026 tarihinde indirilip hesaplandi).
    $expectedZipHash = "B1F93B2E9434D93C5321275C4A3D0A87F3B822C552ECEABDBEB1610C879E1863"
    $expectedExeHash = "8D412B094BB9C137FF25BA9A794D1122ECC84BB776DEBFF6C249723A13CC31CD"

    $arch    = if ([Environment]::Is64BitOperatingSystem) { "x86_64" } else { "x86" }
    $expectedWinDivertHashes = if ($arch -eq 'x86_64') {
        @{
            Exe = "8D412B094BB9C137FF25BA9A794D1122ECC84BB776DEBFF6C249723A13CC31CD"
            Dll = "6110BFA44667405179C3E15E12AF1B62037E447ED59B054B19042032995E6C7E"
            Sys = "E69B5BA3F0CD6CFB2983E442636E7F0B342B61B15264B0328317D4559C82CF50"
            SysName = "WinDivert64.sys"
        }
    } else {
        @{
            Exe = "66E202C9FCE9E769E2BC791B7FD6F56F21EAB59F607F4ED0724E0C68C430DD1F"
            Dll = "625FFDD95BFABFF32D0E8A95BEABCD303C01C8BBA73B90402D4E84D6E15DD8E5"
            Sys = "29CA5CEB59C9C6993A349E82B1FD46078E6F8A302764153AB84FA22E382FCDCA"
            SysName = "WinDivert32.sys"
        }
    }
    $expectedExeHash = $expectedWinDivertHashes.Exe
    $exePath = Join-Path $InstallDir "goodbyedpi.exe"

    # Nothing in the directory is trusted before it is hardened. A verified goodbyedpi.exe in a
    # directory a standard user can write to could be swapped after it is registered as a
    # LocalSystem service, and the WinDivert driver next to it is not hashed at all.
    if (-not $isDryRun -and -not (Set-KaanSecureDirectory -Path $InstallDir -Component "GoodbyeDPI")) {
        Write-KaanUiLog -Level "ERROR" -Component "GoodbyeDPI" -Message "Kurulum dizini guvenli sekilde hazirlanamadi; icindeki dosyalar kullanilmadi: $InstallDir"
        return $null
    }

    # In DryRun the file is neither trusted nor removed; the plan is reported below
    if ((Test-Path -LiteralPath $exePath -PathType Leaf) -and -not $Force -and -not $isDryRun) {
        # KRITIK: Bu erken donus ONCEDEN hicbir dogrulama yapmiyordu. Donen yol
        # asagida New-Service -BinaryPathName ile LocalSystem/Automatic servis
        # olarak kaydediliyor. C:\ProgramData mirasla
        # "BUILTIN\Users:(CI)(WD,AD,WEA,WA)" tasidigi icin STANDART bir kullanici
        # GoodbyeDPI dizinini olusturup icine kendi goodbyedpi.exe'sini
        # birakabilirdi; yonetici araci calistirdiginda o ikili SYSTEM olarak
        # kalici bir servise donusurdu. Artik mevcut dosya da hash'lenir.
        $existingHash = $null
        try { $existingHash = (Get-FileHash -LiteralPath $exePath -Algorithm SHA256).Hash } catch { $existingHash = $null }

        if ($existingHash -eq $expectedExeHash) {
            # BYOVD Korumasi: WinDivert surucusu ve DLL dosyalarinin varligini, SHA-256 degerini ve dijital imzasini dogrula
            $sysFileName = $expectedWinDivertHashes.SysName
            $divertSys = Join-Path $InstallDir $sysFileName
            $divertDll = Join-Path $InstallDir "WinDivert.dll"
            $driversValid = $true
            if (-not (Test-Path -LiteralPath $divertSys -PathType Leaf) -or -not (Test-Path -LiteralPath $divertDll -PathType Leaf)) {
                $driversValid = $false
            } else {
                $sysHash = try { (Get-FileHash -LiteralPath $divertSys -Algorithm SHA256).Hash } catch { $null }
                $dllHash = try { (Get-FileHash -LiteralPath $divertDll -Algorithm SHA256).Hash } catch { $null }
                $sysSig = try { (Get-AuthenticodeSignature -LiteralPath $divertSys -ErrorAction SilentlyContinue).Status } catch { 'Unknown' }
                if ($sysSig -ne 'Valid' -or $sysHash -ne $expectedWinDivertHashes.Sys -or $dllHash -ne $expectedWinDivertHashes.Dll) {
                    $driversValid = $false
                }
            }

            if ($driversValid) {
                Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "Ikili dosya ve WinDivert bilesenleri zaten mevcut ve dogrulandi: $exePath"
                return $exePath
            }
            Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "WinDivert surucu/dll eksik veya imzasi gecersiz; dosya temizlenip yeniden kurulacak."
            Remove-Item -LiteralPath $exePath -Force -ErrorAction SilentlyContinue
        }

        Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "Mevcut goodbyedpi.exe beklenen SHA-256 ile UYUSMUYOR (bulunan: $existingHash); dosya silinip yeniden indirilecek."
        Remove-Item -LiteralPath $exePath -Force -ErrorAction SilentlyContinue
    }

    # KaanUtil ile gelen, manifestte hash'i sabitlenmis kopya once; ag yalnizca o yoksa.
    # Dosya adi yapilandirilan surum adresinden gelir, boylece adres ve yerel kopya ayni surumu gosterir.
    $zipName = [IO.Path]::GetFileName(([Uri]$url).AbsolutePath)
    $localZip = Get-KaanAssetPath -RelativePath ("assets\offline\" + $zipName) -Verify
    $isOffline = ($null -ne $sync -and $sync.Offline -eq $true)
    if (-not $localZip -and $isOffline) {
        Write-KaanUiLog -Level "ERROR" -Component "GoodbyeDPI" -Message "Cevrimdisi kip: dogrulanmis yerel paket yok (assets\offline\$zipName); indirme denenmedi."
        return $null
    }

    if ($isDryRun) {
        $source = if ($localZip) { "yerel kopya $localZip" } else { $url }
        Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "[DryRun] Kaynak: $source -> $InstallDir ($arch)"
        return $exePath
    }

    # The archive is checked, extracted and copied into the service folder: in %TEMP% the user's
    # non-elevated processes could change the extracted files in between, and only goodbyedpi.exe
    # is hashed afterwards. Only SYSTEM and Administrators write the staging folder.
    $stagingDirectory = Get-KaanSecureStagingDirectory -Name 'staging' -Unique -Component "GoodbyeDPI"
    if ([string]::IsNullOrWhiteSpace($stagingDirectory)) {
        Write-KaanUiLog -Level "ERROR" -Component "GoodbyeDPI" -Message "GoodbyeDPI kurulmadi: guvenli calisma dizini hazirlanamadi."
        return $null
    }
    $tempZip = Join-Path $stagingDirectory "goodbyedpi.zip"
    $tempDir = Join-Path $stagingDirectory "extract"

    try {
        if ($localZip) {
            # Kopyalanir: finally blogu $tempZip'i siler, paketle gelen dosya silinmemeli
            Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "Yerel dogrulanmis paket kullaniliyor (indirme yok): $localZip"
            Copy-Item -LiteralPath $localZip -Destination $tempZip -Force -ErrorAction Stop
        } else {
            Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "GoodbyeDPI-Turkey indiriliyor..."

            # PowerShell 5.1'de varsayilan TLS surumu yetersiz olabilir.
            try {
                if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
                    Set-KaanTlsSecurityProtocol
                } else {
                    $tlsProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
                    if ([enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') {
                        $tlsProtocol = $tlsProtocol -bor [Net.SecurityProtocolType]::Tls13
                    }
                    [Net.ServicePointManager]::SecurityProtocol = $tlsProtocol
                }
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "GoodbyeDPI" -Message "TLS 1.2/1.3 zorlanamadi: $($_.Exception.Message)"
            }

            $previousProgress = $ProgressPreference
            $ProgressPreference = 'SilentlyContinue'
            try {
                Invoke-WebRequest -Uri $url -OutFile $tempZip -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
            } finally {
                $ProgressPreference = $previousProgress
            }
        }

        $actualZipHash = (Get-FileHash -LiteralPath $tempZip -Algorithm SHA256).Hash
        if ($actualZipHash -ne $expectedZipHash) {
            throw ("Arsiv SHA-256 dogrulamasi BASARISIZ. Beklenen {0}, gelen {1}. Kurulum durduruldu." -f $expectedZipHash, $actualZipHash)
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "GoodbyeDPI" -Message "Arsiv SHA-256 dogrulandi."

        # ZipSlip korumasi: arsivdeki hicbir girdi $tempDir disina cikamamali.
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $destPrefix = [System.IO.Path]::GetFullPath($tempDir).TrimEnd('\', '/') + [System.IO.Path]::DirectorySeparatorChar
        $zipArchive = [System.IO.Compression.ZipFile]::OpenRead($tempZip)
        try {
            foreach ($entry in $zipArchive.Entries) {
                $targetFull = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($tempDir, $entry.FullName))
                if (-not $targetFull.StartsWith($destPrefix, [StringComparison]::OrdinalIgnoreCase)) {
                    throw "Arsiv icinde guvenli olmayan yol (ZipSlip) tespit edildi: $($entry.FullName)"
                }
            }
        } finally {
            $zipArchive.Dispose()
        }

        Expand-Archive -LiteralPath $tempZip -DestinationPath $tempDir -Force -ErrorAction Stop

        $sourceDir = Get-ChildItem -LiteralPath $tempDir -Directory -Recurse -ErrorAction SilentlyContinue |
                     Where-Object { $_.Name -eq $arch } |
                     Select-Object -First 1
        if (-not $sourceDir) { throw "Arsiv icinde '$arch' klasoru bulunamadi." }

        # $InstallDir giriste Set-KaanSecureDirectory ile zaten guvenli hale getirildi.
        Copy-Item -Path (Join-Path $sourceDir.FullName '*') -Destination $InstallDir -Recurse -Force -ErrorAction Stop

        if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) { throw "goodbyedpi.exe kopyalanamadi." }

        # Hash uyusmazligi ARTIK OLUMCUL. Bu dosya LocalSystem servisi olarak
        # kaydedilecek; "surum guncellenmis olabilir" varsayimiyla devam etmek,
        # degistirilmis bir ikiliyi SYSTEM olarak kalici hale getirir.
        $actualExeHash = (Get-FileHash -LiteralPath $exePath -Algorithm SHA256).Hash
        if ($actualExeHash -ne $expectedExeHash) {
            Remove-Item -LiteralPath $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
            throw "goodbyedpi.exe SHA-256 dogrulamasindan GECEMEDI (beklenen: $expectedExeHash, bulunan: $actualExeHash). Kurulum iptal edildi."
        }

        # BYOVD Korumasi: Arsivden cikarilan WinDivert surucu ve DLL dosyalarinin varligini, SHA-256 degerini ve imzasini dogrula
        $sysFileName = $expectedWinDivertHashes.SysName
        $newSys = Join-Path $InstallDir $sysFileName
        $newDll = Join-Path $InstallDir "WinDivert.dll"
        foreach ($drvPath in @($newSys, $newDll)) {
            if (-not (Test-Path -LiteralPath $drvPath -PathType Leaf)) {
                Remove-Item -LiteralPath $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
                throw "Gerekli WinDivert bileseni bulunamadi: $drvPath. Kurulum iptal edildi."
            }
        }
        $newSysHash = (Get-FileHash -LiteralPath $newSys -Algorithm SHA256).Hash
        $newDllHash = (Get-FileHash -LiteralPath $newDll -Algorithm SHA256).Hash
        if ($newSysHash -ne $expectedWinDivertHashes.Sys -or $newDllHash -ne $expectedWinDivertHashes.Dll) {
            Remove-Item -LiteralPath $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
            throw "WinDivert SHA-256 dogrulamasindan GECEMEDI. BYOVD saldirisina karsi kurulum iptal edildi."
        }
        $newSysSig = try { (Get-AuthenticodeSignature -LiteralPath $newSys -ErrorAction SilentlyContinue).Status } catch { 'Unknown' }
        if ($newSysSig -ne 'Valid') {
            Remove-Item -LiteralPath $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
            throw "$sysFileName dijital imzasi GECERSIZ ($newSysSig). BYOVD saldirisina karsi kurulum iptal edildi."
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "GoodbyeDPI" -Message "GoodbyeDPI-Turkey kuruldu: $InstallDir ($arch)"
        return $exePath
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "GoodbyeDPI" -Message "Ikili dosya hazirlanamadi: $($_.Exception.Message)"
        return $null
    } finally {
        Remove-Item -LiteralPath $stagingDirectory -Recurse -Force -ErrorAction SilentlyContinue
    }
}


function Resolve-KaanDpiArguments {
    <#
    .SYNOPSIS
        Profil adindan tam ve GECERLI goodbyedpi.exe arguman dizesini uretir.
    .DESCRIPTION
        goodbyedpi.exe bilinmeyen bir argumanla karsilastiginda kullanim
        metnini basip exit(ERROR_DEFAULT) ile CIKAR - servis hic baslamaz.
        Bu yuzden burada bir beyaz liste dogrulamasi yapilir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [Parameter(Mandatory = $true)]
        [Alias('Profile')]
        [string]$DpiProfile,
        [string]$DnsBackend
    )

    $cfg = $null
    if ($null -ne $sync -and $sync.configs) { $cfg = $sync.configs.goodbyedpi }

    # --- Profil argumanlari ---
    $DpiProfile = switch ($DpiProfile) {
        'Superonline'     { 'SuperonlineAlt1' }
        'SuperonlineAlt4' { 'SuperonlineAlt1' }
        'TurkNet'         { 'TurkiyeGenel' }
        'TurkNetTtl4'     { 'TurkiyeGenel' }
        'Vodafone'        { 'TurkiyeGenel' }
        'Kablonet'        { 'TurkiyeGenel' }
        'Millenicom'      { 'TurkTelekom' }
        default           { $DpiProfile }
    }
    $baseArgs = $null
    $useDnsRedirect = $false
    if ($cfg -and $cfg.Profiles -and $cfg.Profiles.$DpiProfile) {
        $baseArgs       = [string]$cfg.Profiles.$DpiProfile.args
        $useDnsRedirect = ($cfg.Profiles.$DpiProfile.dnsRedirect -eq $true)
    }
    if ([string]::IsNullOrWhiteSpace($baseArgs)) {
        # Yapilandirma yuklenemediyse gomulu varsayilanlar (config/goodbyedpi.json Profiles ile BIREBIR ayni).
        switch ($DpiProfile) {
            "TurkiyeGenel"    { $baseArgs = "-5 --set-ttl 5"; $useDnsRedirect = $true }
            "TurkTelekom"     { $baseArgs = "-3 --set-ttl 3"; $useDnsRedirect = $true }
            "SuperonlineAlt1" { $baseArgs = "-5"; $useDnsRedirect = $true }
            "SuperonlineAlt2" { $baseArgs = "-5"; $useDnsRedirect = $false }
            "Aggressive"      { $baseArgs = "-9"; $useDnsRedirect = $true }
            "Minimal"         { $baseArgs = "-4"; $useDnsRedirect = $false }
            default           { $baseArgs = "-5 --set-ttl 5"; $useDnsRedirect = $true }
        }
    }

    # --- DNS yonlendirme (Turkiye fork'unun cekirdek ozelligi) ---
    # DNS backend secimi sirasi: acik parametre > profilin kendi dnsBackend
    # alani > DnsBackends icinde default:true isaretli olan > Quad9.
    if ([string]::IsNullOrWhiteSpace($DnsBackend)) {
        $profileBackend = $null
        if ($cfg -and $cfg.Profiles -and $cfg.Profiles.$DpiProfile -and $cfg.Profiles.$DpiProfile.dnsBackend) {
            $profileBackend = [string]$cfg.Profiles.$DpiProfile.dnsBackend
        }
        if ($profileBackend) {
            $DnsBackend = $profileBackend
        } elseif ($cfg -and $cfg.DnsBackends) {
            $defaultBackend = $cfg.DnsBackends.PSObject.Properties |
                Where-Object { $_.Value.default -eq $true } | Select-Object -First 1
            $DnsBackend = if ($defaultBackend) { $defaultBackend.Name } else { "Quad9" }
        } else {
            $DnsBackend = "Quad9"
        }
    }

    if ($useDnsRedirect -and $DnsBackend -ne "None") {
        $backend = $null
        if ($cfg -and $cfg.DnsBackends -and $cfg.DnsBackends.$DnsBackend) { $backend = $cfg.DnsBackends.$DnsBackend }
        $v4   = if ($backend -and $backend.ipv4) { [string]$backend.ipv4 } else { "9.9.9.9" }
        $v6   = if ($backend -and $backend.ipv6) { [string]$backend.ipv6 } else { "2620:fe::fe" }
        $port = if ($backend -and $backend.port) { [int]$backend.port }    else { 9953 }
        $baseArgs = "$baseArgs --dns-addr $v4 --dns-port $port --dnsv6-addr $v6 --dnsv6-port $port"
    }

    # --- Beyaz liste dogrulamasi ---
    $validLong = @(
        'port','dns-addr','dns-port','dnsv6-addr','dnsv6-port','dns-verb','blacklist',
        'allow-no-sni','frag-by-sni','ip-id','set-ttl','min-ttl','auto-ttl','wrong-chksum',
        'wrong-seq','native-frag','reverse-frag','max-payload','fake-from-hex',
        'fake-with-sni','fake-gen','fake-resend','debug-exit'
    )
    $validShort = 'pqrsamwn123456789fek'.ToCharArray()

    $tokens  = $baseArgs -split '\s+' | Where-Object { $_ }
    $invalid = New-Object System.Collections.Generic.List[string]
    foreach ($token in $tokens) {
        if ($token.StartsWith('--')) {
            $flagName = ($token.Substring(2) -split '=', 2)[0]
            if ($validLong -cnotcontains $flagName) { $invalid.Add($token) }
        } elseif ($token.StartsWith('-') -and $token.Length -ge 2) {
            if ($token.Length -ne 2 -or $validShort -cnotcontains $token[1]) { $invalid.Add($token) }
        }
    }
    if ($invalid.Count -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "GoodbyeDPI" -Message ("GECERSIZ arguman(lar) reddedildi: {0}. goodbyedpi.exe bunlarla baslamaz." -f ($invalid -join ', '))
        return $null
    }

    # --- Celiskili TTL kombinasyonu ---
    if ($baseArgs -match '--set-ttl' -and $baseArgs -match '--auto-ttl') {
        Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "--set-ttl ile --auto-ttl birlikte verilmis; goodbyedpi bunlari karsilikli dislar ve sonuncusu kazanir. --auto-ttl kaldirildi."
        # Istege bagli deger (a1-a2-m) bir rakamla baslar; '[0-9\-]+' sonraki bayragin
        # tirelerini de yutup '--auto-ttl -q' -> 'q', '--auto-ttl --dns-addr' -> 'dns-addr' yapiyordu.
        $baseArgs = ($baseArgs -replace '--auto-ttl(?:=\d[\d\-]*|\s+\d[\d\-]*)?', '').Trim() -replace '\s{2,}', ' '
    }

    return $baseArgs
}


function Test-KaanNextDnsActive {
    <#
    .SYNOPSIS
        Returns $true when the NextDNS CLI service is running or active Windows DoH points to NextDNS.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    try {
        $nextDnsSvc = Get-Service -Name 'NextDNS' -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -eq 'NextDNS' } |
            Select-Object -First 1
        if ($null -ne $nextDnsSvc -and $nextDnsSvc.Status -eq 'Running') {
            return $true
        }
        if (Get-Command -Name 'Get-DnsClientDohServerAddress' -ErrorAction SilentlyContinue) {
            $dohEntries = @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue | Where-Object {
                $_.DohTemplate -like '*nextdns.io*' -and $_.AutoUpgrade -eq $true
            })
            if ($dohEntries.Count -gt 0 -and (Get-Command -Name 'Get-DnsClientServerAddress' -ErrorAction SilentlyContinue)) {
                $activeV4 = @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses })
                $activeV6 = @(Get-DnsClientServerAddress -AddressFamily IPv6 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses })
                $activeIps = @($activeV4 + $activeV6)
                if ($activeIps -contains '45.90.28.0' -or $activeIps -contains '45.90.30.0' -or $activeIps -contains '127.0.0.1' -or
                    $activeIps -contains '::1' -or @($activeIps | Where-Object { [string]$_ -match '^2a07:a8c[01]:' }).Count -gt 0) {
                    return $true
                }
            }
        }
    } catch {
        return $false
    }
    return $false
}


function Test-KaanEncryptedDnsActive {
    <#
    .SYNOPSIS
        Returns $true when any encrypted DNS service (NextDNS CLI, dnscrypt-proxy) or
        active IPv4/IPv6 Windows DoH server / EnableAutoDoh policy is configured.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    if (Test-KaanNextDnsActive) {
        return $true
    }
    try {
        foreach ($svcName in @('dnscrypt-proxy')) {
            $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $svc -and $svc.Status -eq 'Running') {
                return $true
            }
        }
        if ((Get-Command -Name 'Get-DnsClientDohServerAddress' -ErrorAction SilentlyContinue) -and
            (Get-Command -Name 'Get-DnsClientServerAddress' -ErrorAction SilentlyContinue)) {
            $dohServers = @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue | Where-Object {
                $_.AutoUpgrade -eq $true -or $_.AllowFallbackToUdp -eq $false
            } | ForEach-Object { [string]$_.ServerAddress })
            if ($dohServers.Count -gt 0) {
                $activeV4 = @(Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses })
                $activeV6 = @(Get-DnsClientServerAddress -AddressFamily IPv6 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses })
                $activeAll = @($activeV4 + $activeV6)
                foreach ($srv in $dohServers) {
                    if ($activeAll -contains $srv) { return $true }
                }
            }
        }
    } catch {
        return $false
    }
    return $false
}

function Install-KaanGoodbyeDpi {
    <#
    .SYNOPSIS
        GoodbyeDPI-Turkey motorunu indirir, dogrular ve Windows servisi olarak kurar.
    .DESCRIPTION
        Onceki surume gore duzeltilenler:
          K-01  Ikili dosya indirme adimi eklendi (SHA-256 dogrulamali).
          K-02  --dns-addr / --dns-port yonlendirmesi profillere baglandi.
          K-03  --set-ttl + --auto-ttl celiskisi tespit edilip temizleniyor.
          K-04  VPN Guard artik gercekten kaydediliyor (Register-KaanVpnGuard).
          K-05  sc.exe dize kurgusu birakildi; New-Service kullaniliyor.
          K-09  Cakisan stok servisler (GoodbyeDPI/WinDivert) once temizleniyor.
          K-10  Auto-Select gercek ISS tespiti yapiyor (Get-KaanIspProfile).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [ValidateSet("TurkiyeGenel","TurkTelekom","SuperonlineAlt1","SuperonlineAlt2",
                     "Aggressive","Minimal","Auto-Select",
                     "TurkNet","TurkNetTtl4","Superonline","SuperonlineAlt4",
                     "Vodafone","Millenicom","Kablonet")]
        [Alias('Profile')]
        [string]$DpiProfile = "TurkiyeGenel",

        [ValidateSet("NextDNS","Quad9","Cloudflare","AdGuard","None")]
        [string]$DnsBackend,

        [switch]$EnableVpnGuard,
        [switch]$UseBlacklist,
        [switch]$DryRun
    )

    $isArm64 = ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') -or ($env:PROCESSOR_ARCHITEW6432 -eq 'ARM64')
    if (-not $isArm64) {
        try {
            if ([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture -eq [System.Runtime.InteropServices.Architecture]::Arm64) {
                $isArm64 = $true
            }
        } catch {
            Write-Verbose "OSArchitecture kontrolu atlandi: $($_.Exception.Message)"
        }
    }
    if ($isArm64) {
        Write-KaanUiLog -Level "ERROR" -Component "GoodbyeDPI" -Message "ARM64 mimarisi algilandi: GoodbyeDPI / WinDivert cekirdek surucusu ARM64 sistemlerde desteklenmediginden kurulum iptal edildi."
        return $false
    }

    $isDryRun    = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    try {
        $kasperskySvcs = @(Get-Service -Name 'AVP*', 'klif*' -ErrorAction SilentlyContinue)
        if ($kasperskySvcs.Count -gt 0) {
            Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "Kaspersky/KLIF surucusu algilandi: Kaspersky NDIS/WFP filtresi devre disi birakilsa bile WinDivert/GoodbyeDPI trafigini engelleyebilir."
        }
    } catch {
        Write-Verbose "Kaspersky kontrolu atlandi: $($_.Exception.Message)"
    }
    $svcCfg      = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi) { $sync.configs.goodbyedpi.Service } else { $null }
    $serviceName = if ($svcCfg -and $svcCfg.name) { [string]$svcCfg.name } else { "GoodbyeDPI_KaanSuite" }
    $displayName = if ($svcCfg -and $svcCfg.displayName) { [string]$svcCfg.displayName } else { "Kaan Windows Toolbox - GoodbyeDPI (Turkiye)" }
    $installDir  = if ($svcCfg -and $svcCfg.installDir) { [string]$svcCfg.installDir } else { "$env:ProgramData\KaanToolbox\GoodbyeDPI" }

    if ($DpiProfile -eq "Auto-Select") {
        $bench = if (Get-Command -Name Invoke-KaanAutoDpiBenchmark -ErrorAction SilentlyContinue) {
            Invoke-KaanAutoDpiBenchmark -DryRun:$isDryRun
        } else { $null }

        if ($bench -and $bench.Winner -and $bench.Winner.Profile) {
            $DpiProfile = $bench.Winner.Profile
            Write-KaanUiLog -Level "SUCCESS" -Component "GoodbyeDPI" -Message ("Auto-DPI Benchmark kazanan: {0} ({1}ms, split: {2}) -> profil '{3}'" -f $bench.Winner.Name, $bench.Winner.LatencyMs, $bench.Winner.SplitParam, $DpiProfile)
        } else {
            $detected = Get-KaanIspProfile
            $DpiProfile = $detected.Profile
            Write-KaanUiLog -Level "SUCCESS" -Component "GoodbyeDPI" -Message ("Otomatik ISS tespiti: {0} -> profil '{1}' ({2})" -f $detected.Isp, $DpiProfile, $detected.Method)
        }
    }

    $DpiProfile = switch ($DpiProfile) {
        'Superonline'     { 'SuperonlineAlt1' }
        'SuperonlineAlt4' { 'SuperonlineAlt1' }
        'TurkNet'         { 'TurkiyeGenel' }
        'TurkNetTtl4'     { 'TurkiyeGenel' }
        'Vodafone'        { 'TurkiyeGenel' }
        'Kablonet'        { 'TurkiyeGenel' }
        'Millenicom'      { 'TurkTelekom' }
        default           { $DpiProfile }
    }

    $effectiveDnsBackend = $DnsBackend
    $gdpiCfgPre = if ($null -ne $sync -and $sync.configs) { $sync.configs.goodbyedpi } else { $null }
    $profileObjPre = if ($gdpiCfgPre -and $gdpiCfgPre.Profiles) { $gdpiCfgPre.Profiles.$DpiProfile } else { $null }
    $profileRedirectsPre = if ($null -ne $profileObjPre) { $profileObjPre.dnsRedirect -eq $true } else { $DpiProfile -notin @("SuperonlineAlt2", "Minimal") }
    if (-not $profileRedirectsPre -and -not [string]::IsNullOrWhiteSpace($effectiveDnsBackend) -and $effectiveDnsBackend -ne 'None') {
        $effectiveDnsBackend = 'None'
        $DnsBackend = 'None'
    }
    if ([string]::IsNullOrWhiteSpace($effectiveDnsBackend)) {
        # Auto-detect active encrypted DNS (NextDNS CLI, dnscrypt-proxy, IPv4/IPv6 Windows DoH)
        $encryptedDnsActive = Test-KaanEncryptedDnsActive

        if ($encryptedDnsActive) {
            $effectiveDnsBackend = "None"
            $DnsBackend = "None"
            Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "Aktif sifreli DNS / NextDNS algilandi; GoodbyeDPI DNS yonlendirmesi kapatilarak yalniz DPI/SNI parcalama uygulanacak."
        } else {
            $gdpiCfg = if ($null -ne $sync -and $sync.configs) { $sync.configs.goodbyedpi } else { $null }
            $profileObj = if ($gdpiCfg -and $gdpiCfg.Profiles) { $gdpiCfg.Profiles.$DpiProfile } else { $null }
            $profileRedirects = if ($null -ne $profileObj) {
                $profileObj.dnsRedirect -eq $true
            } else {
                $DpiProfile -notin @("SuperonlineAlt2", "Minimal")
            }
            if (-not $profileRedirects) {
                $effectiveDnsBackend = "None"
            } elseif ($profileObj -and -not [string]::IsNullOrWhiteSpace([string]$profileObj.dnsBackend)) {
                $effectiveDnsBackend = [string]$profileObj.dnsBackend
            } elseif ($gdpiCfg -and $gdpiCfg.DnsBackends) {
                $defaultBackend = $gdpiCfg.DnsBackends.PSObject.Properties | Where-Object { $_.Value.default -eq $true } | Select-Object -First 1
                $effectiveDnsBackend = if ($defaultBackend) { [string]$defaultBackend.Name } else { "Quad9" }
            } else {
                $effectiveDnsBackend = "Quad9"
            }
        }
    }

    Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "Kurulum basliyor (Profil: $DpiProfile, DNS: $effectiveDnsBackend)..."

    $dpiArgs = Resolve-KaanDpiArguments -DpiProfile $DpiProfile -DnsBackend $DnsBackend
    if (-not $dpiArgs) { return $false }

    if ($UseBlacklist) {
        $blacklistPath = Join-Path $installDir "DpiBlacklist.txt"
        $dpiArgs = "$dpiArgs --blacklist `"$blacklistPath`""
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "[DryRun] Servis '$serviceName' su argumanlarla kurulacak: $dpiArgs"
        if ($EnableVpnGuard) { Register-KaanVpnGuard -DryRun | Out-Null }
        return $true
    }

    $serviceRegistered = $false
    try {
        # --- 1. Once ikili dosyayi hazirla (indirme/SHA-256 hatasi calisan DPI servisini silmesin) ---
        $exePath = Get-KaanGoodbyeDpiBinary -InstallDir $installDir
        if (-not $exePath) { return $false }

        # --- 2. Cakisan servisleri temizle (K-09 + Zapret tek motor kurali) ---
        if (Get-Command -Name 'Remove-KaanZapretDpi' -ErrorAction SilentlyContinue) {
            $zapClean = Remove-KaanZapretDpi -KeepBinaries
            if ($zapClean -eq $false) {
                throw "ZapretDPI servisi durdurulamadi/kaldirilamadi; cift WinDivert cakismasi nedeniyle GoodbyeDPI kurulmadi."
            }
        }
        $gdpClean = Remove-KaanGoodbyeDpi -KeepBinaries
        if ($gdpClean -eq $false) {
            throw "Mevcut GoodbyeDPI servisi durdurulamadi/kaldirilamadi; kurulum iptal edildi."
        }
        if (Get-Command -Name 'Wait-KaanWinDivertStopped' -ErrorAction SilentlyContinue) {
            Wait-KaanWinDivertStopped -TimeoutSeconds 8 -DeleteDriverService | Out-Null
        }

        # --- 3. Blacklist dosyasi (istege bagli) ---
        if ($UseBlacklist) {
            $domains = @()
            $gdCfg = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi) { $sync.configs.goodbyedpi } else { $null }
            if ($gdCfg -and $gdCfg.Blacklist -and $gdCfg.Blacklist.domains) {
                $domains = @($gdCfg.Blacklist.domains)
            }
            # Without a list --blacklist would point at a missing file and goodbyedpi.exe would
            # exit at start, reported only as "the service did not start"
            if ($domains.Count -eq 0) {
                throw "Blacklist modu icin alan adi listesi bos (config/goodbyedpi.json -> Blacklist.domains); servis kurulmadi."
            }
            [IO.File]::WriteAllLines((Join-Path $installDir "DpiBlacklist.txt"), [string[]]$domains, (New-Object Text.UTF8Encoding($false)))
            Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message ("Blacklist modu acik: YALNIZ listedeki {0} alan adi islenecek, diger engelli siteler islenmeyecek." -f $domains.Count)
        }

        # --- 4. Servisi kaydet (K-05: New-Service, sc.exe dize kurgusu yok) ---
        $binaryPathName = '"{0}" {1}' -f $exePath, $dpiArgs
        Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "Servis kaydediliyor: $binaryPathName"

        New-Service -Name           $serviceName `
                    -BinaryPathName $binaryPathName `
                    -DisplayName    $displayName `
                    -Description    "Turkiye ISS DPI ve DNS zorlamasini asar. KaanUtil tarafindan yonetilir." `
                    -StartupType    Automatic `
                    -ErrorAction    Stop | Out-Null
        $serviceRegistered = $true

        Start-Service -Name $serviceName -ErrorAction Stop

        # Re-check after a short settle window in live runs so an immediate crash is rolled back
        $startSvcCmd = Get-Command -Name 'Start-Service' -ErrorAction SilentlyContinue
        if ($null -ne $startSvcCmd -and $startSvcCmd.CommandType -eq 'Cmdlet') {
            Start-Sleep -Milliseconds 350
        }

        $svc = Get-Service -Name $serviceName -ErrorAction Stop
        if ($svc.Status -ne 'Running') {
            throw "Servis kaydedildi ancak calisir duruma gecmedi (durum: $($svc.Status))."
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "GoodbyeDPI" -Message "GoodbyeDPI servisi calisiyor. Profil: $DpiProfile"

        # --- 5. VPN Guard (K-04: artik gercek) ---
        if ($EnableVpnGuard) {
            $guardResult = Register-KaanVpnGuard
            if ($guardResult -ne $true) {
                Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "VPN Guard kaydedilemedi; DPI servisi yine de calisiyor."
            }
        }

        # --- 6. Durum kaydi (rollback motoru icin) ---
        try {
            $statePath = Join-Path $installDir "kaan-dpi-state.json"
            [pscustomobject]@{
                Profile     = $DpiProfile
                DnsBackend  = $effectiveDnsBackend
                Arguments   = $dpiArgs
                ServiceName = $serviceName
                InstalledAt = (Get-Date).ToString('o')
                VpnGuard    = [bool]$EnableVpnGuard
            } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $statePath -Encoding UTF8
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "GoodbyeDPI" -Message "Durum dosyasi yazilamadi: $($_.Exception.Message)"
        }

        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "GoodbyeDPI" -Message "Kurulum hatasi: $($_.Exception.Message)"
        # Servis kaydedildikten sonra basarisiz olduysa (Start-Service hata verdi veya servis
        # Running olmadi) LocalSystem altinda Otomatik bir servis, durum dosyasi olmadan kalirdi
        # ve her acilista tekrar denenirdi. $false donen bir kurulum geride servis birakmaz;
        # ikililer kalir, bir sonraki kurulum onlari yeniden kullanir.
        if ($serviceRegistered) {
            try {
                if (Remove-KaanGoodbyeDpi -KeepBinaries) {
                    Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "Basarisiz kurulumun servisi geri alindi: $serviceName"
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "Basarisiz kurulumun servisi tamamen silinemedi: $serviceName (yeniden baslatma gerekebilir)"
                }
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "Basarisiz kurulumun servisi geri alinamadi ($serviceName): $($_.Exception.Message)"
            }
        }
        return $false
    }
}
