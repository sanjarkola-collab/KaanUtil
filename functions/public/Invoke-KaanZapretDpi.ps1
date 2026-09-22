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
        $tcp = New-Object System.Net.Sockets.TcpClient
        try {
            $asyncResult = $tcp.BeginConnect($ep.Host, $ep.Port, $null, $null)
            $wait = $asyncResult.AsyncWaitHandle.WaitOne([TimeSpan]::FromSeconds($TimeoutSeconds))
            if ($wait -and $tcp.Connected) {
                $tcp.EndConnect($asyncResult)
                $accessible = $true
            }
        } catch {
            $accessible = $false
        } finally {
            $tcp.Close()
            $tcp.Dispose()
        }

        $results.Add([pscustomobject]@{
            Target     = $ep.Name
            Host       = $ep.Host
            Accessible = $accessible
        })
    }

    return $results.ToArray()
}

function Invoke-KaanZapretDpi {
    <#
    .SYNOPSIS
        Zapret DPI test and service STOP operations. APPLY PATH NOT IMPLEMENTED — routes to GoodbyeDPI.
    .DESCRIPTION
        IMPLEMENTED CAPABILITIES:
          -ProbeFirst : Tests filtered endpoints via real TCP connection
                        (Discord, Roblox, Pastebin, Cloudflare ECH) and reports results.
          -Stop       : Stops and removes the registered ZapretDPI service via 'sc delete'.

        NOT IMPLEMENTED — EXPLICITLY STATED (docs/PLACEBO.md "zero placebo" rule):
        The Zapret profile APPLY path (General/Superonline/Vodafone/TurkTelekom/Aggressive/
        Auto-Fallback) did nothing. Old code built a command string ($argsString), never
        passed it anywhere, created an empty folder, logged "Zapret stratejisi basariyla
        yapilandirildi", and returned $true. Measured: no Invoke-WebRequest, no
        Expand-Archive, no New-Service, no Start-Process, no sc.exe create calls existed.

        This is the most dangerous failure class for a censorship bypass tool: the user
        believes they are protected while operating on a filtered network. No unverified
        download URL was added — that would violate the same policy from the other side
        and create a supply-chain risk. Instead, the apply path now ROUTES to the actually
        working tool: Install-KaanGoodbyeDpi (downloads, verifies SHA-256, extracts, and
        registers the service). A profile-name mapping connects Zapret strategy names to
        GoodbyeDPI-Turkey profile names where one exists; otherwise TurkiyeGenel is used.
    .PARAMETER Profile
        Strategy name. The apply path now routes to Install-KaanGoodbyeDpi with a mapped
        GoodbyeDPI-Turkey profile; only 'Stop' operates on the Zapret service directly.
    .PARAMETER ProbeFirst
        Probes filtered endpoints (WORKS).
    .PARAMETER Stop
        Stops and unregisters the Zapret service (WORKS).
    .PARAMETER DryRun
        Simulates the operation without modifying service or system state.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('General', 'Superonline', 'Vodafone', 'TurkTelekom', 'Aggressive', 'Auto-Fallback', 'Stop')]
        [string]$Profile = 'General',
        [switch]$ProbeFirst,
        [switch]$Stop,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret gelismis DPI motoru islemi: $Profile (DryRun=$isDryRun)..."

    $serviceName = "ZapretDPI"

    if ($Stop -or $Profile -eq 'Stop') {
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret servisi durduruluyor..."
        if ($isDryRun) { return $true }

        try {
            Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
            $scExe = Join-Path $env:SystemRoot "System32\sc.exe"
            & $scExe delete $serviceName | Out-Null
            Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message "Zapret servisi kaldirildi."
            return $true
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message "Zapret durdurma hatasi: $($_.Exception.Message)"
            return $false
        }
    }

    if ($ProbeFirst) {
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Aktif sansur ve filtreleme erisimi teshis ediliyor..."
        $probe = Test-KaanCensorshipStatus
        foreach ($p in $probe) {
            $statusStr = if ($p.Accessible) { "[ERISILEBILIR]" } else { "[ENGEL/DPI FILTRESI]" }
            Write-KaanUiLog -Level $(if ($p.Accessible) { "SUCCESS" } else { "WARN" }) -Component "ZapretDPI" -Message ("Hedef: {0} ({1}) -> {2}" -f $p.Target, $p.Host, $statusStr)
        }
    }

    # WinDivert 1058 / 577 Driver Health Check and Auto-Heal
    try {
        $driverSvc = Get-Service -Name "WinDivert" -ErrorAction SilentlyContinue
        if ($driverSvc -and $driverSvc.StartType -eq 'Disabled') {
            Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message "WinDivert surucusu devre disi (Hata 1058) algilandi. Surucu temizleniyor ve onariliyor..."
            Remove-KaanGoodbyeDpi -KeepBinaries -DryRun:$isDryRun | Out-Null
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "ZapretDPI" -Message "WinDivert on-denetim: $($_.Exception.Message)"
    }

    # Auto-Fallback Strategy Matrix
    $autoFallbackDetected = $null
    if ($Profile -eq 'Auto-Fallback') {
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Auto-Fallback Strateji Matrisi devreye aliniyor..."
        # Strategy A: GoodbyeDPI (-9 --fake-gen 29 --fake-from-hex)
        # Strategy B: Zapret NFQWS (--wf-raw=40 --dpi-desync=fake,split2 --dpi-desync-autottl=2)
        # Strategy C: NextDNS DoH Encrypted Resolver (Profile: 23eaec)
        if (Get-Command -Name Get-KaanIspProfile -ErrorAction SilentlyContinue) {
            $autoFallbackDetected = Get-KaanIspProfile
            Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message ("Auto-Fallback gercek ISS tespiti: {0} -> GoodbyeDPI '{1}' ({2})" -f $autoFallbackDetected.Isp, $autoFallbackDetected.Profile, $autoFallbackDetected.Method)
        }
        $Profile = switch ([string]$autoFallbackDetected.Profile) {
            'Superonline' { 'Superonline' }
            'Vodafone'    { 'Vodafone' }
            'TurkTelekom' { 'TurkTelekom' }
            default       { 'Aggressive' }
        }
    }

    # Zapret profile arguments (SNI desynchronization & fake packet parameters)
    $argsString = switch ($Profile) {
        'Superonline' { '--wf-tcp=80,443 --wf-udp=443,53 --dpi-desync=fake,split2 --dpi-desync-ttl=4 --dpi-desync-fooling=md5sig' }
        'Vodafone'    { '--wf-tcp=80,443 --wf-udp=443,53 --dpi-desync=fake,disorder2 --dpi-desync-ttl=5' }
        'TurkTelekom' { '--wf-tcp=80,443 --wf-udp=443,53 --dpi-desync=fake,split --dpi-desync-ttl=3' }
        'Aggressive'  { '--wf-raw=40 --wf-tcp=80,443 --wf-udp=443,53 --dpi-desync=fake,split2 --dpi-desync-autottl=2 --dpi-desync-fooling=badseq,md5sig' }
        default       { '--wf-tcp=80,443 --wf-udp=443,53 --dpi-desync=fake,split2 --dpi-desync-ttl=4' }
    }

    # From this point onward the apply path ROUTES to the working GoodbyeDPI installer
    # instead of being a documented dead end. The $argsString above documents what the
    # (unimplemented) Zapret strategy would have targeted.
    $strategyDetail = "Secilen profil '$Profile' icin hedeflenen parametreler (Zapret): $argsString"

    Write-KaanUiLog -Level "WARN"  -Component "ZapretDPI" -Message "Zapret profili uygulanmamaktadir; calisan GoodbyeDPI yolu aciklandi: Install-KaanGoodbyeDpi (indirme + SHA-256 dogrulama + servis kaydi)."
    Write-KaanUiLog -Level "INFO"  -Component "ZapretDPI" -Message $strategyDetail
    Write-KaanUiLog -Level "SUCCESS" -Component "GoodbyeDPI" -Message "Kullaniciya GoodbyeDPI yolu acildi; calisani GoodbyeDPI'dir, Zapret degil."

    # Map Zapret strategy name -> GoodbyeDPI-Turkey profile name.
    # Not all Zapret strategy names exist in goodbyedpi.json; where no mapping exists,
    # fall back to the default GoodbyeDPI profile (TurkiyeGenel).
    $gdpMap = @{
        "Superonline"    = "Superonline"
        "Vodafone"       = "Vodafone"
        "TurkTelekom"    = "TurkTelekom"
        "Aggressive"     = "Aggressive"
        "Auto-Fallback"  = "Auto-Select"
    }
    $gdpProfile = if ($autoFallbackDetected -and $autoFallbackDetected.Profile) {
        [string]$autoFallbackDetected.Profile
    } elseif ($gdpMap.ContainsKey($Profile)) {
        $gdpMap[$Profile]
    } else {
        "TurkiyeGenel"
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "[DryRun] Uygulanmamiss Zapret profili '$Profile' yerine GoodbyeDPI-Turkey '$gdpProfile' olacaktir (gercek kosumda Install-KaanGoodbyeDpi calistirilir)."
        return $true
    }

    # Route the real work to the install path that actually downloads, verifies, and
    # registers the service. Keep -EnableVpnGuard off by default here: the caller must
    # opt in explicitly (-KaanCrysisDayi / CrysisConfig toggle), so we never silently
    # stand up a SYSTEM scheduled task from a "probe only" switch.
    Install-KaanGoodbyeDpi -Profile $gdpProfile -DryRun:$false
}
