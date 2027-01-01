function Test-KaanCensorshipStatus {
    <#
    .SYNOPSIS
        Test connectivity against known filtered endpoints (Discord, Roblox, Pastebin, Cloudflare ECH).
    #>
    [CmdletBinding()]
    param(
        [int]$TimeoutSeconds = 3
    )

    $endpoints = @(
        @{ Name = "Discord"; Host = "gateway.discord.gg"; Port = 443 },
        @{ Name = "Roblox"; Host = "www.roblox.com"; Port = 443 },
        @{ Name = "Pastebin"; Host = "pastebin.com"; Port = 443 },
        @{ Name = "Cloudflare ECH"; Host = "crypto.cloudflare.com"; Port = 443 }
    )

    $results = New-Object System.Collections.Generic.List[pscustomobject]

    foreach ($ep in $endpoints) {
        $accessible = $false
        try {
            $reach = Test-KaanTlsReach -Address $ep.Host -ServerName $ep.Host -TimeoutMilliseconds ([math]::Max($TimeoutSeconds, 1) * 1000)
            $accessible = ($null -ne $reach -and $reach.TcpOk -eq $true -and $reach.TlsOk -eq $true)
        } catch {
            $accessible = $false
        }

        $results.Add([pscustomobject]@{
            Target     = $ep.Name
            Host       = $ep.Host
            Accessible = $accessible
        })
    }

    return $results.ToArray()
}

function Get-KaanZapretBinary {
    <#
    .SYNOPSIS
        Zapret (bol-van/zapret) winws.exe ve WinDivert bilesenlerini hazirlar, SHA-256 ve imza dogrular.
    .DESCRIPTION
        Once yerel dogrulanmis kopyayi (assets\offline\zapret-v72.13.zip) arar; yoksa resmi
        GitHub Release arsivi ile sha256sum.txt dosyasini indirir. SHA-256 uyusmazligi veya
        gecersiz WinDivert64.sys dijital imzasi (BYOVD korumasi) kurulumu iptal eder.
    #>
    [CmdletBinding()]
    param(
        [string]$InstallDir = "$env:ProgramData\KaanToolbox\Zapret",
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
        Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message "ARM64 mimarisi algilandi: WinDivert cekirdek surucusu ARM64 Windows sistemlerde desteklenmediginden Zapret kurulumu iptal edildi."
        return $null
    }

    $zapCfg = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.zapret) { $sync.configs.zapret.Service } else { $null }
    $rel = if ($null -ne $zapCfg) { $zapCfg.release } else { $null }
    $version = if ($rel -and $rel.version) { [string]$rel.version } else { "v72.13" }
    $zipUrl = if ($rel -and $rel.zipUrl) { [string]$rel.zipUrl } else { "https://github.com/bol-van/zapret/releases/download/$version/zapret-$version.zip" }
    $checksumUrl = if ($rel -and $rel.checksumUrl) { [string]$rel.checksumUrl } else { "https://github.com/bol-van/zapret/releases/download/$version/sha256sum.txt" }
    $zipName = [IO.Path]::GetFileName(([Uri]$zipUrl).AbsolutePath)
    $exePath = Join-Path $InstallDir "winws.exe"
    $dllPath = Join-Path $InstallDir "WinDivert.dll"
    $sysPath = Join-Path $InstallDir "WinDivert64.sys"
    $cygPath = Join-Path $InstallDir "cygwin1.dll"

    if (-not $isDryRun -and -not (Set-KaanSecureDirectory -Path $InstallDir -Component "ZapretDPI")) {
        Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message "Kurulum dizini guvenli sekilde hazirlanamadi: $InstallDir"
        return $null
    }

    if ((Test-Path -LiteralPath $exePath -PathType Leaf) -and -not $Force -and -not $isDryRun) {
        $statePath = Join-Path $InstallDir "kaan-zapret-state.json"
        $expectedExeHash = $null
        if (Test-Path -LiteralPath $statePath -PathType Leaf) {
            try {
                $st = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
                $expectedExeHash = [string]$st.WinwsSha256
            } catch {
                $expectedExeHash = $null
            }
        }
        $allPresent = (Test-Path -LiteralPath $dllPath -PathType Leaf) -and (Test-Path -LiteralPath $sysPath -PathType Leaf) -and (Test-Path -LiteralPath $cygPath -PathType Leaf)
        if ($allPresent -and -not [string]::IsNullOrWhiteSpace($expectedExeHash)) {
            $actualExeHash = try { (Get-FileHash -LiteralPath $exePath -Algorithm SHA256).Hash } catch { $null }
            $sysSig = try { (Get-AuthenticodeSignature -LiteralPath $sysPath -ErrorAction SilentlyContinue).Status } catch { 'Unknown' }
            $dllSig = try { (Get-AuthenticodeSignature -LiteralPath $dllPath -ErrorAction SilentlyContinue).Status } catch { 'Unknown' }
            if ([string]::Equals($actualExeHash, $expectedExeHash, [StringComparison]::OrdinalIgnoreCase) -and $sysSig -eq 'Valid' -and ($dllSig -eq 'Valid' -or $dllSig -eq 'NotSigned')) {
                Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Mevcut winws.exe, WinDivert.dll ve WinDivert64.sys dogrulandi: $exePath"
                return $exePath
            }
        }
        Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message "Mevcut Zapret dosyalari dogrulanamadi; yeniden indirilecek."
        Remove-Item -LiteralPath $exePath -Force -ErrorAction SilentlyContinue
    }

    $localZip = if (Get-Command -Name 'Get-KaanAssetPath' -ErrorAction SilentlyContinue) {
        Get-KaanAssetPath -RelativePath ("assets\offline\" + $zipName) -Verify
    } else {
        $null
    }
    $isOffline = ($null -ne $sync -and $sync.Offline -eq $true)
    if (-not $localZip -and $isOffline) {
        Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message "Cevrimdisi kip: dogrulanmis yerel Zapret paketi yok (assets\offline\$zipName)."
        return $null
    }

    if ($isDryRun) {
        $src = if ($localZip) { "yerel kopya $localZip" } else { "$zipUrl (SHA-256: $checksumUrl)" }
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "[DryRun] Zapret winws.exe kaynagi: $src -> $InstallDir"
        return $exePath
    }

    $stagingDir = Get-KaanSecureStagingDirectory -Name 'staging' -Unique -Component "ZapretDPI"
    if ([string]::IsNullOrWhiteSpace($stagingDir)) {
        Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message "Guvenli gecici dizin hazirlanamadi; Zapret kurulmadi."
        return $null
    }

    $tempZip = Join-Path $stagingDir $zipName
    $tempExtract = Join-Path $stagingDir "extract"
    try {
        if ($localZip) {
            Copy-Item -LiteralPath $localZip -Destination $tempZip -Force -ErrorAction Stop
        } else {
            if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
                Set-KaanTlsSecurityProtocol
            }
            $prevProgress = $ProgressPreference
            $ProgressPreference = 'SilentlyContinue'
            try {
                Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret $version ve resmi SHA-256 ozeti indiriliyor..."
                $shaText = (Invoke-WebRequest -Uri $checksumUrl -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop).Content
                if ($shaText -is [byte[]]) { $shaText = [Text.Encoding]::UTF8.GetString($shaText) }
                $expectedZipHash = $null
                foreach ($line in ($shaText -split "`r?`n")) {
                    if ($line -cmatch ('^([0-9a-fA-F]{64})\s+\*?' + [regex]::Escape($zipName) + '\s*$')) {
                        $expectedZipHash = $Matches[1].ToUpperInvariant()
                        break
                    }
                }
                if ([string]::IsNullOrWhiteSpace($expectedZipHash)) {
                    throw "Resmi sha256sum.txt icinde '$zipName' ozeti bulunamadi; guvenlik nedeniyle iptal edildi."
                }

                Invoke-WebRequest -Uri $zipUrl -OutFile $tempZip -UseBasicParsing -TimeoutSec 120 -ErrorAction Stop
                $actualZipHash = (Get-FileHash -LiteralPath $tempZip -Algorithm SHA256).Hash.ToUpperInvariant()
                if ($actualZipHash -ne $expectedZipHash) {
                    throw "Zapret arsiv SHA-256 dogrulamasi BASARISIZ (beklenen: $expectedZipHash, bulunan: $actualZipHash)."
                }
                Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message "Zapret arsiv SHA-256 dogrulandi."
            } finally {
                $ProgressPreference = $prevProgress
            }
        }

        Expand-Archive -LiteralPath $tempZip -DestinationPath $tempExtract -Force -ErrorAction Stop
        $winwsFile = Get-ChildItem -LiteralPath $tempExtract -Filter 'winws.exe' -File -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.Directory.Name -match 'windows-x86_64|x86_64|winws' } |
            Select-Object -First 1
        if ($null -eq $winwsFile) {
            throw "Arsiv icinde 64-bit winws.exe bulunamadi."
        }

        $srcDir = $winwsFile.Directory.FullName
        foreach ($req in @('winws.exe', 'WinDivert.dll', 'WinDivert64.sys', 'cygwin1.dll')) {
            $srcItem = Join-Path $srcDir $req
            if (-not (Test-Path -LiteralPath $srcItem -PathType Leaf)) {
                throw "Gerekli Zapret bileseni eksik: $req"
            }
            Copy-Item -LiteralPath $srcItem -Destination (Join-Path $InstallDir $req) -Force -ErrorAction Stop
        }

        $sysSig = try { (Get-AuthenticodeSignature -LiteralPath $sysPath -ErrorAction SilentlyContinue).Status } catch { 'Unknown' }
        if ($sysSig -ne 'Valid') {
            Remove-Item -LiteralPath $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
            throw "WinDivert64.sys dijital imzasi GECERSIZ ($sysSig). BYOVD koruma geregi iptal edildi."
        }
        $dllSig = try { (Get-AuthenticodeSignature -LiteralPath $dllPath -ErrorAction SilentlyContinue).Status } catch { 'Unknown' }
        if ($dllSig -ne 'Valid' -and $dllSig -ne 'NotSigned') {
            Remove-Item -LiteralPath $InstallDir -Recurse -Force -ErrorAction SilentlyContinue
            throw "WinDivert.dll dijital imzasi GECERSIZ ($dllSig). BYOVD koruma geregi iptal edildi."
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message "Zapret winws.exe ve WinDivert64.sys kuruldu ve dogrulandi: $InstallDir"
        return $exePath
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message "Zapret ikili hazirlama hatasi: $($_.Exception.Message)"
        return $null
    } finally {
        Remove-Item -LiteralPath $stagingDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Resolve-KaanZapretArguments {
    <#
    .SYNOPSIS
        Zapret profil adindan dogrulanmis winws.exe arguman dizesini uretir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API helper aligned with Resolve-KaanDpiArguments.')]
    param(
        [Parameter(Mandatory = $true)]
        [Alias('Profile')]
        [string]$DpiProfile,

        [string]$HostlistPath = ""
    )

    $canonicalProfile = switch ($DpiProfile) {
        'General'         { 'TurkiyeGenel' }
        'Vodafone'        { 'TurkiyeGenel' }
        'TurkNet'         { 'TurkiyeGenel' }
        'Kablonet'        { 'TurkiyeGenel' }
        'Millenicom'      { 'TurkTelekom' }
        'SuperonlineAlt1' { 'Superonline' }
        'SuperonlineAlt2' { 'Superonline' }
        default           { $DpiProfile }
    }

    $cfg = if ($null -ne $sync -and $null -ne $sync.configs) { $sync.configs.zapret } else { $null }
    $baseArgs = if ($cfg -and $cfg.Profiles -and $cfg.Profiles.$canonicalProfile) {
        [string]$cfg.Profiles.$canonicalProfile.args
    } else {
        $null
    }

    if ([string]::IsNullOrWhiteSpace($baseArgs)) {
        switch ($canonicalProfile) {
            'TurkTelekom' { $baseArgs = '--wf-tcp=80,443 --wf-udp=443 --filter-tcp=80 --dpi-desync=multisplit --dpi-desync-split-pos=method+2 --new --filter-tcp=443 --dpi-desync=fake,multidisorder --dpi-desync-split-pos=1,midsld --dpi-desync-ttl=3 --dpi-desync-fooling=badseq --new --filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=6' }
            'Superonline' { $baseArgs = '--wf-tcp=80,443 --wf-udp=443 --filter-tcp=80 --dpi-desync=multisplit --dpi-desync-split-pos=method+2 --new --filter-tcp=443 --dpi-desync=fake,multidisorder --dpi-desync-split-pos=midsld --dpi-desync-repeats=8 --dpi-desync-fooling=badseq,md5sig --new --filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=8' }
            'Aggressive'  { $baseArgs = '--wf-tcp=80,443 --wf-udp=443 --filter-tcp=80 --dpi-desync=fake,fakedsplit --dpi-desync-autottl=2 --dpi-desync-fooling=badseq,md5sig --new --filter-tcp=443 --dpi-desync=fake,multidisorder --dpi-desync-split-pos=1,midsld --dpi-desync-repeats=11 --dpi-desync-fooling=badseq,md5sig --dpi-desync-fake-tls-mod=rnd,dupsid,sni=www.google.com --new --filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=11' }
            default       { $baseArgs = '--wf-tcp=80,443 --wf-udp=443 --filter-tcp=80 --dpi-desync=fake,multisplit --dpi-desync-autottl=2 --dpi-desync-fooling=md5sig --new --filter-tcp=443 --dpi-desync=fake,multisplit --dpi-desync-split-pos=1,midsld --dpi-desync-repeats=6 --dpi-desync-fooling=badseq,md5sig --new --filter-udp=443 --dpi-desync=fake --dpi-desync-repeats=6' }
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($HostlistPath)) {
        $quoted = '"{0}"' -f $HostlistPath
        $baseArgs = $baseArgs -replace '--filter-tcp=443\b', "--filter-tcp=443 --hostlist=$quoted"
        $baseArgs = $baseArgs -replace '--filter-udp=443\b', "--filter-udp=443 --hostlist=$quoted"
    }

    $tokens = @($baseArgs -split '\s+' | Where-Object { $_ -like '--*' })
    foreach ($tok in $tokens) {
        $optName = ($tok -split '=')[0]
        $valid = ($optName -eq '--new') -or
                 ($optName -eq '--hostlist') -or
                 ($optName -like '--wf-*') -or
                 ($optName -like '--filter-*') -or
                 ($optName -like '--dpi-desync*')
        if (-not $valid) {
            Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message "Gecersiz winws.exe argumani reddedildi: $optName"
            return $null
        }
    }

    return $baseArgs
}

function Invoke-KaanZapretDpi {
    <#
    .SYNOPSIS
        Gercek Zapret (winws.exe) DPI sansur asma servis motoru (bol-van/zapret + Flowseal stratejileri).
    .DESCRIPTION
        GoodbyeDPI'a sahte yonlendirme (stub) YAPMAZ. Resmi bol-van/zapret arsivini SHA-256 ve
        WinDivert64.sys dijital imza dogrulamasiyla kurar, cakisan GoodbyeDPI/WinDivert servislerini
        temizler, New-Service ile ZapretDPI_KaanSuite servisini kaydedip Running durumunu dogrular.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Alias('Profile')]
        [ValidateSet('TurkiyeGenel', 'TurkTelekom', 'Superonline', 'SuperonlineAlt1', 'SuperonlineAlt2', 'Aggressive', 'Auto-Select', 'Auto-Fallback', 'General', 'Vodafone', 'Stop')]
        [string]$DpiProfile = 'TurkiyeGenel',
        [switch]$UseHostlist,
        [switch]$EnableVpnGuard,
        [switch]$ProbeFirst,
        [switch]$Stop,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $zapCfg = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.zapret) { $sync.configs.zapret.Service } else { $null }
    $serviceName = if ($zapCfg -and $zapCfg.name) { [string]$zapCfg.name } else { "ZapretDPI_KaanSuite" }
    $displayName = if ($zapCfg -and $zapCfg.displayName) { [string]$zapCfg.displayName } else { "KaanUtil - Zapret DPI (winws)" }
    $installDir = if ($zapCfg -and $zapCfg.installDir) { [string]$zapCfg.installDir } else { "$env:ProgramData\KaanToolbox\Zapret" }

    Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret winws.exe motoru islemi: $DpiProfile (DryRun=$isDryRun)..."

    if ($Stop -or $DpiProfile -eq 'Stop') {
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret DPI durduruluyor: once Zapret servisi, sonra VPN Guard kaldiriliyor..."
        $zapRemoved = Remove-KaanZapretDpi -KeepBinaries -DryRun:$isDryRun
        if (Get-Command -Name 'Unregister-KaanVpnGuard' -ErrorAction SilentlyContinue) {
            Unregister-KaanVpnGuard -DryRun:$isDryRun | Out-Null
        }
        return ($zapRemoved -eq $true)
    }

    if ($ProbeFirst) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "[DryRun] Sansur on yoklamasi (-ProbeFirst) atlandi."
        } else {
            $probe = Test-KaanCensorshipStatus
            foreach ($p in $probe) {
                $statusStr = if ($p.Accessible) { "[ERISILEBILIR]" } else { "[ENGEL/DPI FILTRESI]" }
                Write-KaanUiLog -Level $(if ($p.Accessible) { "SUCCESS" } else { "WARN" }) -Component "ZapretDPI" -Message ("Hedef: {0} ({1}) -> {2}" -f $p.Target, $p.Host, $statusStr)
            }
        }
    }

    $effectiveProfile = $DpiProfile
    if ($effectiveProfile -in @('Auto-Select', 'Auto-Fallback')) {
        if ($isDryRun) {
            $effectiveProfile = 'TurkiyeGenel'
            Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "[DryRun] Otomatik ISS algilama simule edildi -> TurkiyeGenel"
        } else {
            $detected = if (Get-Command -Name 'Get-KaanIspProfile' -ErrorAction SilentlyContinue) { Get-KaanIspProfile } else { $null }
            $effectiveProfile = switch ([string]$detected.Profile) {
                'SuperonlineAlt1' { 'Superonline' }
                'SuperonlineAlt2' { 'Superonline' }
                'Superonline'     { 'Superonline' }
                'TurkTelekom'     { 'TurkTelekom' }
                default           { 'TurkiyeGenel' }
            }
            Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Otomatik ISS eslemesi: $effectiveProfile"
        }
    } elseif ($effectiveProfile -in @('SuperonlineAlt1', 'SuperonlineAlt2')) {
        $effectiveProfile = 'Superonline'
    } elseif ($effectiveProfile -in @('General', 'Vodafone')) {
        $effectiveProfile = 'TurkiyeGenel'
    }

    $hostlistPath = if ($UseHostlist) { Join-Path $installDir "ZapretHostlist.txt" } else { "" }
    $winwsArgs = Resolve-KaanZapretArguments -DpiProfile $effectiveProfile -HostlistPath $hostlistPath
    if ([string]::IsNullOrWhiteSpace($winwsArgs)) {
        return $false
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "[DryRun] Servis '$serviceName' su winws.exe argumanlariyla kurulacak: $winwsArgs"
        if ($EnableVpnGuard -and (Get-Command -Name 'Register-KaanVpnGuard' -ErrorAction SilentlyContinue)) {
            Register-KaanVpnGuard -DryRun | Out-Null
        }
        return $true
    }

    $serviceRegistered = $false
    try {
        $domains = @()
        if ($UseHostlist) {
            if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.zapret -and $sync.configs.zapret.Hostlist -and $sync.configs.zapret.Hostlist.domains) {
                $domains = @($sync.configs.zapret.Hostlist.domains)
            }
            if ($domains.Count -eq 0) {
                throw "Hostlist modu icin alan adi listesi bos (config/zapret.json -> Hostlist.domains)."
            }
        }

        # Once ikili dosyayi hazirla ve dogrula; indirme/SHA-256 hatasi olursa mevcut DPI servisi calismaya devam etsin
        $exePath = Get-KaanZapretBinary -InstallDir $installDir
        if (-not $exePath) { return $false }

        # Cakisan GoodbyeDPI ve eski Zapret servislerini temizle (WinDivert tek motor kurali)
        if (Get-Command -Name 'Remove-KaanGoodbyeDpi' -ErrorAction SilentlyContinue) {
            Remove-KaanGoodbyeDpi -KeepBinaries | Out-Null
        }
        Remove-KaanZapretDpi -KeepBinaries | Out-Null
        if (Get-Command -Name 'Wait-KaanWinDivertStopped' -ErrorAction SilentlyContinue) {
            Wait-KaanWinDivertStopped -TimeoutSeconds 8 -DeleteDriverService | Out-Null
        }

        if ($UseHostlist) {
            [IO.File]::WriteAllLines($hostlistPath, [string[]]$domains, (New-Object Text.UTF8Encoding($false)))
        }

        $binaryPathName = '"{0}" {1}' -f $exePath, $winwsArgs
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Servis kaydediliyor: $binaryPathName"
        New-Service -Name $serviceName `
                    -BinaryPathName $binaryPathName `
                    -DisplayName $displayName `
                    -Description "Zapret winws.exe ile DPI sansur asma servisi. KaanUtil tarafindan yonetilir." `
                    -StartupType Automatic `
                    -ErrorAction Stop | Out-Null
        $serviceRegistered = $true

        Start-Service -Name $serviceName -ErrorAction Stop
        $startSvcCmd = Get-Command -Name 'Start-Service' -ErrorAction SilentlyContinue
        if ($null -ne $startSvcCmd -and $startSvcCmd.CommandType -eq 'Cmdlet') {
            Start-Sleep -Milliseconds 350
        }

        $svc = Get-Service -Name $serviceName -ErrorAction Stop
        if ($svc.Status -ne 'Running') {
            throw "Zapret servisi kaydedildi ancak Running durumuna gecmedi (durum: $($svc.Status))."
        }

        $guardEnabled = $false
        if ($EnableVpnGuard -and (Get-Command -Name 'Register-KaanVpnGuard' -ErrorAction SilentlyContinue)) {
            $guardEnabled = [bool](Register-KaanVpnGuard -ServiceName $serviceName)
        }

        $winwsHash = try { (Get-FileHash -LiteralPath $exePath -Algorithm SHA256).Hash } catch { $null }
        $statePath = Join-Path $installDir "kaan-zapret-state.json"
        [pscustomobject]@{
            Engine      = 'Zapret'
            Profile     = $effectiveProfile
            Arguments   = $winwsArgs
            ServiceName = $serviceName
            Hostlist    = [bool]$UseHostlist
            VpnGuard    = $guardEnabled
            WinwsSha256 = $winwsHash
            InstalledAt = (Get-Date).ToString('o')
        } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $statePath -Encoding UTF8

        Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message "Zapret winws.exe servisi calisiyor. Profil: $effectiveProfile"
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "ZapretDPI" -Message "Zapret kurulum hatasi: $($_.Exception.Message)"
        if ($serviceRegistered) {
            try { Remove-KaanZapretDpi -KeepBinaries | Out-Null } catch { Write-Verbose $_.Exception.Message }
        }
        return $false
    }
}
