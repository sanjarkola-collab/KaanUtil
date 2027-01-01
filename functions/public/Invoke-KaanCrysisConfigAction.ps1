function Measure-KaanNetworkQuality {
    <#
    .SYNOPSIS
        Ping, jitter ve istege bagli indirme hizini salt-okunur olarak olcer.
    #>
    # 1.1.1.1 is a public anycast resolver pinged as a fixed reference; nothing about this machine is in it
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingComputerNameHardcoded', '', Justification = 'Fixed public reference host 1.1.1.1')]
    [CmdletBinding()]
    param(
        [ValidateRange(2, 20)]
        [int]$PingCount = 4,
        [ValidateRange(1000000, 50000000)]
        [int]$DownloadBytes = 5000000,
        [ValidateRange(5, 120)]
        [int]$TimeoutSeconds = 20,
        [switch]$DryRun
    )

    $isDryRun = [bool]$DryRun -or ($null -ne (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) -and ((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) -is [System.Collections.IDictionary]) -and (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)['DryRun'] -eq $true)
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "NetworkTest" -Message "[DryRun] Ping, jitter ve indirme hizi olculecek."
        return [pscustomobject]@{ Mode = "DryRun"; PingMs = $null; JitterMs = $null; DownloadMbps = $null }
    }

    $latencies = New-Object System.Collections.Generic.List[double]
    try {
        # A lost reply is skipped, not counted: PowerShell 7 returns it as Status TimedOut with
        # Latency 0, which pulled the average down; 5.1 raises an error for it, which with
        # -ErrorAction Stop threw the replies that did arrive away too.
        foreach ($reply in @(Test-Connection -ComputerName "1.1.1.1" -Count $PingCount -ErrorAction SilentlyContinue)) {
            if ($reply.PSObject.Properties["Status"] -and [string]$reply.Status -ne "Success") { continue }
            if ($reply.PSObject.Properties["StatusCode"] -and $null -ne $reply.StatusCode -and [int]$reply.StatusCode -ne 0) { continue }
            $value = if ($reply.PSObject.Properties["Latency"]) { $reply.Latency } else { $reply.ResponseTime }
            if ($null -ne $value -and [double]$value -ge 0) { $latencies.Add([double]$value) }
        }
        if ($latencies.Count -lt $PingCount) {
            Write-KaanUiLog -Level "WARN" -Component "NetworkTest" -Message ("ICMP: {0} istekten {1} yanit alindi." -f $PingCount, $latencies.Count)
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "NetworkTest" -Message "ICMP ping olcumu tamamlanamadi: $($_.Exception.Message)"
    }

    $pingMs = $null
    $jitterMs = $null
    if ($latencies.Count -gt 0) {
        $pingMs = [Math]::Round(($latencies | Measure-Object -Average).Average, 2)
        if ($latencies.Count -gt 1) {
            $differences = for ($index = 1; $index -lt $latencies.Count; $index++) {
                [Math]::Abs($latencies[$index] - $latencies[$index - 1])
            }
            $jitterMs = [Math]::Round(($differences | Measure-Object -Average).Average, 2)
        }
    }

    $downloadMbps = $null
    try {
        $uri = "https://speed.cloudflare.com/__down?bytes=$DownloadBytes"
        $watch = [Diagnostics.Stopwatch]::StartNew()
        $response = Invoke-WebRequest -Uri $uri -UseBasicParsing -TimeoutSec $TimeoutSeconds -ErrorAction Stop
        $watch.Stop()
        $receivedBytes = if ($response.RawContentLength -gt 0) { [double]$response.RawContentLength } else { [double]$response.Content.Length }
        if ($watch.Elapsed.TotalSeconds -gt 0 -and $receivedBytes -gt 0) {
            $downloadMbps = [Math]::Round((($receivedBytes * 8) / 1000000) / $watch.Elapsed.TotalSeconds, 2)
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "NetworkTest" -Message "Indirme hizi olcumu tamamlanamadi: $($_.Exception.Message)"
    }

    $result = [pscustomobject]@{
        Mode = "Cloudflare + ICMP"
        PingMs = $pingMs
        JitterMs = $jitterMs
        DownloadMbps = $downloadMbps
        Samples = $latencies.Count
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "NetworkTest" -Message ("Olcum tamamlandi: Ping={0} ms, Jitter={1} ms, Indirme={2} Mbps" -f $pingMs, $jitterMs, $downloadMbps)
    return $result
}

function Test-KaanCensorshipPath {
    <#
    .SYNOPSIS
        DNS ve HTTPS erisilebilirligini katman bazinda salt-okunur denetler.
    .NOTES
        Basarisiz bir sonuc tek basina sansur kaniti degildir; ag veya sunucu
        arizasi da ayni sonucu uretebilir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string[]]$Domains = @("github.com", "microsoft.com", "roblox.com"),
        [ValidateRange(2, 30)]
        [int]$TimeoutSeconds = 8,
        [switch]$DryRun
    )

    $isDryRun = [bool]$DryRun -or ($null -ne (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) -and ((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) -is [System.Collections.IDictionary]) -and (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)['DryRun'] -eq $true)
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "CensorshipTest" -Message "[DryRun] DNS ve HTTPS erisim testi calistirilacak."
        return @()
    }

    $rows = New-Object System.Collections.Generic.List[object]
    foreach ($domain in @($Domains | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)) {
        $dnsOk = $false
        $addresses = @()
        try {
            $addresses = @([Net.Dns]::GetHostAddresses($domain) | ForEach-Object { $_.IPAddressToString })
            $dnsOk = $addresses.Count -gt 0
        } catch { Write-KaanUiLog -Level "WARN" -Component "CensorshipTest" -Message "DNS cozumleme basarisiz ($domain): $($_.Exception.Message)" }

        $httpsOk = $false
        $httpStatus = $null
        try {
            $response = Invoke-WebRequest -Uri ("https://" + $domain) -Method Head -UseBasicParsing -TimeoutSec $TimeoutSeconds -ErrorAction Stop
            $httpStatus = [int]$response.StatusCode
            $httpsOk = $true
        } catch {
            if ($_.Exception.Response) {
                try { $httpStatus = [int]$_.Exception.Response.StatusCode } catch { Write-KaanUiLog -Level "WARN" -Component "CensorshipTest" -Message "HTTP durum kodu okunamadi ($domain): $($_.Exception.Message)" }
                $httpsOk = $true
            }
        }

        # UDP port 443 probe: QUIC/HTTP3 uses UDP/443, but PowerShell 5.1 / .NET
        # Framework cannot perform a real HTTP/3 handshake. This is therefore a
        # conservative outbound UDP socket/send probe only. It must never be logged
        # as proof that QUIC itself is reachable; it only separates "TCP works" from
        # "local/network path appears to allow a UDP/443 datagram to be sent".
        $udpOk = $false
        $udp = $null
        try {
            $udp = New-Object System.Net.Sockets.UdpClient
            $udp.Client.SendTimeout = $TimeoutSeconds * 1000
            $udp.Connect($domain, 443)
            $payload = [byte[]](0xC3,0x00,0x00,0x00)
            $sent = $udp.Send($payload, $payload.Length)
            $udpOk = ($sent -eq $payload.Length)
        } catch {
            $udpOk = $false
        } finally {
            if ($udp) { try { $udp.Close(); $udp.Dispose() } catch { Write-KaanUiLog -Level "DEBUG" -Component "CensorshipTest" -Message "UDP soketi kapatilamadi: $($_.Exception.Message)" } }
        }

        $row = [pscustomobject]@{
            Domain       = $domain
            Dns          = $dnsOk
            Https        = $httpsOk
            Udp443Send   = $udpOk
            HttpStatus   = $httpStatus
            Addresses    = ($addresses -join ", ")
            Interpretation = if ($dnsOk -and $httpsOk -and $udpOk) { "Erisilebilir (TCP; UDP/443 datagram gonderimi basarili)" }
                              elseif ($dnsOk -and $httpsOk) { "Erisilebilir (TCP; UDP/443 gonderimi basarisiz veya yerel ag tarafindan engelli)" }
                              elseif ($dnsOk -and -not $httpsOk) { "HTTPS engelli; ag/SNI/sunucu incelenmeli" }
                              elseif (-not $dnsOk) { "DNS cozumlenemedi; ag/DNS ilkesi incelenmeli" }
                              else { "Erisim kontrol edilmedi" }
        }
        $rows.Add($row)
        # The rows are not shown anywhere else in the window: without this line the log said
        # how many targets need a look but not which
        Write-KaanUiLog -Level $(if ($dnsOk -and $httpsOk) { "INFO" } else { "WARN" }) -Component "CensorshipTest" -Message ("{0}: {1}" -f $domain, $row.Interpretation)
    }

    $problemCount = @($rows | Where-Object { -not $_.Dns -or -not $_.Https }).Count
    Write-KaanUiLog -Level $(if ($problemCount -gt 0) { "WARN" } else { "SUCCESS" }) -Component "CensorshipTest" -Message "$($rows.Count) hedef denetlendi; inceleme gereken: $problemCount."
    return $rows.ToArray()
}

function Invoke-KaanCrysisConfigAction {
    <#
    .SYNOPSIS
        CrysisConfig dugmelerini dogru parametrelerle tek merkezden yonlendirir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $false)]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$ActionKey = "",

        # ToggleButton tipindeki ogeler icin tiklamadan SONRAKI istenen durum.
        # WPF bagimlilik ozellikleri yalniz UI ipliginden okunabildigi icin bu
        # deger cagiran tarafta (Invoke-WPFButton) okunup buraya tasinir.
        [AllowNull()]
        [object]$ToggleState,

        [switch]$Undo,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync }
               elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) }
               else { $null }
    $syncDryRun = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['DryRun'] } else { $null }
    $isDryRun = [bool]$DryRun -or ($syncDryRun -eq $true)
    $hasForm = $null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and ($null -ne $syncRef['Form'])

    if ([string]::IsNullOrWhiteSpace($ActionKey)) {
        Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "Gecersiz veya bos eylem anahtari saglandi."
        return $false
    }

    # Yeniden adlandirilmis anahtarlar (or. C7'deki WPFInstall* -> WPFCrysis*) kayitli secimlerde
    # ve eski menulerde kalir; tek tablo Get-KaanLegacyKeyMap'tir. Birden cok ayara bolunmus
    # bir anahtar tek bir CrysisConfig islemi degildir ve burada cevrilmez.
    $legacyTarget = $null
    if ((Get-KaanLegacyKeyMap).TryGetValue($ActionKey.Trim(), [ref]$legacyTarget) -and @($legacyTarget.Keys).Count -eq 1) {
        $ActionKey = [string]@($legacyTarget.Keys)[0]
    }

    # Cross-tab legacy target: WPFCreateRestorePoint now lives in tweaks.json as WPFTweaksRestorePoint.
    # Handle before the CrysisConfig switch so legacy callers/presets keep working without adding a
    # non-crysisconfig label to the dispatch switch.
    if (-not $Undo -and $ActionKey -eq "WPFTweaksRestorePoint") {
        Write-KaanUiLog -Level "INFO" -Component "CrysisConfig" -Message "Islem baslatildi: $ActionKey"
        $rpResult = Invoke-KaanRestorePoint -Description "KaanUtil_GeriYukleme_Noktasi" -DryRun:$isDryRun
        $isSuccess = ($null -ne $rpResult -and ($rpResult -eq $true -or ($null -ne $rpResult.PSObject.Properties['Success'] -and $rpResult.Success -eq $true)))
        if ($hasForm -and -not $isDryRun) {
            if ($isSuccess) {
                Show-WinUtilMessage -Message "Sistem Geri Yukleme Noktasi basariyla olusturuldu!`r`nNokta Adi: KaanUtil_GeriYukleme_Noktasi" -Title "Sistem Geri Yukleme" -Button "OK" -Icon "Information"
            } else {
                Show-WinUtilMessage -Message "Geri yukleme noktasi olusturulamadi veya Windows Sistem Korumasi devre disi." -Title "Sistem Geri Yukleme" -Button "OK" -Icon "Warning"
            }
        }
        return $rpResult
    }

    if (-not $Undo -and $ActionKey -eq "WPFRunDriverRepair") {
        Write-KaanUiLog -Level "INFO" -Component "CrysisConfig" -Message "Islem baslatildi: $ActionKey"
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "DriverManager" -Message "[DryRun] Surucu onarim araci (DriverManager.ps1) baslatilacakti."
            return $true
        }
        $dmPath = if (Get-Command -Name 'Resolve-KaanBundledScript' -ErrorAction SilentlyContinue) {
            Resolve-KaanBundledScript -Name 'DriverManager.ps1'
        } else { $null }
        if ([string]::IsNullOrWhiteSpace($dmPath) -or -not (Test-Path -LiteralPath $dmPath -PathType Leaf)) {
            Write-KaanUiLog -Level "WARN" -Component "DriverManager" -Message "DriverManager.ps1 bulunamadi."
            return $false
        }
        $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $quotedDmPath = '"{0}"' -f $dmPath
        try {
            Start-Process -FilePath $psExe -ArgumentList @('-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $quotedDmPath, '-Mode', 'Repair') -Verb RunAs -ErrorAction Stop | Out-Null
            return $true
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "DriverManager" -Message "Surucu onarimi baslatilamadi (UAC iptal veya hata): $($_.Exception.Message)"
            return $false
        }
    }

    # Static XAML HUD button (not a crysisconfig card). Handle before the dispatch switch so
    # the live refresh stays wired without adding a non-crysisconfig label to switch ($ActionKey).
    if (-not $Undo -and $ActionKey -eq "WPFKaanRefreshTelemetry") {
        Write-KaanUiLog -Level "INFO" -Component "CrysisConfig" -Message "Islem baslatildi: $ActionKey"
        $telemetryOk = Update-KaanLiveTelemetry -Synchronous

        $snap = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['KaanLastSnapshot'] } elseif ($null -ne $syncRef) { $syncRef.KaanLastSnapshot } else { $null }
        if ($hasForm -and $null -ne $snap) {
            $fmt = {
                param($value, $unit)
                if ($null -eq $value) { "olculemedi" } else { "$value$unit" }
            }
            $lines = @(
                ("Guvenlik Skoru : {0} / {1}" -f (& $fmt $snap.Score ''), (& $fmt $snap.ScoreMax '')),
                "",
                ("Secure Boot    : {0}" -f (& $fmt $snap.SecureBoot '')),
                ("TPM 2.0        : {0}" -f (& $fmt $snap.Tpm '')),
                ("VBS / HVCI     : {0} / {1}" -f (& $fmt $snap.Vbs ''), (& $fmt $snap.Hvci '')),
                ("LSA PPL        : {0}" -f (& $fmt $snap.LsaPpl '')),
                ("ASR engelleme  : {0}" -f (& $fmt $snap.AsrBlocked '')),
                "",
                ("Ping Cloudflare: {0}" -f (& $fmt $snap.PingCloudflare ' ms')),
                ("Ping NextDNS   : {0}" -f (& $fmt $snap.PingNextDns ' ms')),
                ("Ping Ag Gecidi : {0}" -f (& $fmt $snap.PingGateway ' ms')),
                ("Jitter         : {0}" -f (& $fmt $snap.Jitter ' ms')),
                "",
                ("DoH yapilandirildi : {0}" -f (& $fmt $snap.DohConfigured '')),
                ("DPI servisi        : {0}{1}" -f (& $fmt $snap.DpiService ''), $(if ($snap.DpiProfile) { " ($($snap.DpiProfile))" } else { "" })),
                ("MSI aygit sayisi   : {0}" -f (& $fmt $snap.MsiDevices ''))
            )
            if (@($snap.Errors).Count -gt 0) {
                $lines += ""
                $lines += "Olculemeyenler: $((@($snap.Errors) | Select-Object -First 5) -join '; ')"
            }
            if (-not $isDryRun) {
                Show-WinUtilMessage -Message ($lines -join "`r`n") -Title "KaanUtil Canli Telemetri" -Button "OK" -Icon "Information"
            }
        }

        if (Test-KaanActionFailed $telemetryOk) {
            Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "CrysisConfig islemi basarisiz veya uyarili sonuc bildirdi: $ActionKey"
        } else {
            Write-KaanUiLog -Level "SUCCESS" -Component "CrysisConfig" -Message "Islem tamamlandi: $ActionKey"
        }
        return $telemetryOk
    }

    # -Undo runs only the undo Get-KaanCrysisConfigUndoKind names; every other branch below
    # would apply the entry again, so an entry without one is refused and nothing changes
    if ($Undo) {
        $undoKind = Get-KaanCrysisConfigUndoKind -ActionKey $ActionKey
        if ($null -eq $undoKind) {
            Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "'$ActionKey' icin geri alma yok; sistem degistirilmedi."
            return $false
        }
        Write-KaanUiLog -Level "INFO" -Component "CrysisConfig" -Message "Geri alma baslatildi: $ActionKey ($undoKind)"
        $undoResult = switch ($undoKind) {
            "StopDpi" {
                $guardOff = Unregister-KaanVpnGuard -DryRun:$isDryRun
                $gdpOff = Remove-KaanGoodbyeDpi -DryRun:$isDryRun
                $zapOff = if (Get-Command -Name 'Remove-KaanZapretDpi' -ErrorAction SilentlyContinue) { Remove-KaanZapretDpi -KeepBinaries -DryRun:$isDryRun } else { $true }
                ($guardOff -ne $false -and $gdpOff -eq $true -and $zapOff -eq $true)
            }
            "RestoreDnsState" { Restore-KaanDnsState -DryRun:$isDryRun }
            "ResetDnsDhcp" { Reset-KaanDnsDhcp -DryRun:$isDryRun }
            "RestoreDnsStateOrDhcp" {
                if (Test-Path -LiteralPath (Get-KaanDnsStatePath) -PathType Leaf) { Restore-KaanDnsState -DryRun:$isDryRun }
                else { Reset-KaanDnsDhcp -DryRun:$isDryRun }
            }
            "ResetPagefile" { Reset-KaanPagefile -DryRun:$isDryRun }
        "RemoveCanarySentry" {
            Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "CanarySentry kaldirma araci bu surumde yerlesik degil; geri alma yapilmadi."
            $false
        }
        "UninstallSysmon" {
            Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "Sysmon kaldirma araci bu surumde yerlesik degil; geri alma yapilmadi."
            $false
        }
            "ResetWallpaper" { Reset-KaanWallpaper -DryRun:$isDryRun }
            "UnregisterVpnGuard" { Unregister-KaanVpnGuard -DryRun:$isDryRun }
            "UninstallNextDnsCli" { Set-KaanNextDnsCliConfig -Uninstall -DryRun:$isDryRun }
        }
        if (Test-KaanActionFailed $undoResult) {
            Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "Geri alma basarisiz veya uyarili sonuc bildirdi: $ActionKey"
        } else {
            Write-KaanUiLog -Level "SUCCESS" -Component "CrysisConfig" -Message "Geri alindi: $ActionKey"
        }
        return $undoResult
    }

    Write-KaanUiLog -Level "INFO" -Component "CrysisConfig" -Message "Islem baslatildi: $ActionKey"

    $result = switch ($ActionKey) {
        "WPFCrysisNextDnsDoH" { Set-KaanNextDnsDoH -Provider "NextDNS" -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$isDryRun }
        # DoHPolicy=3 yalniz acik siki anahtarlarda; -StrictNoLeak onceki DNS durumunu da kaydeder.
        "WPFCrysisNextDnsStrict" { Set-KaanNextDnsDoH -DoHPolicy 3 -Provider "NextDNS" -AllowFallbackToUdp $false -StrictNoLeak -DryRun:$isDryRun }
        "WPFCrysisPurgeNonNextDns" { Reset-KaanDnsDhcp -DryRun:$isDryRun }
        "WPFCrysisNextDnsCli" { Set-KaanNextDnsCliConfig -DryRun:$isDryRun }
        "WPFConfigureNextDnsApi" { Show-KaanNextDnsConfigDialog -DryRun:$isDryRun }
        "WPFRunNextDnsDiagnostics" {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] test.nextdns.io ve NextDNS API analitik ozeti calistirilacak."
                $true
            } else {
                $conn = Test-KaanNextDnsConnection
                $cfg = Get-KaanNextDnsConfig
                $endpoints = if (-not [string]::IsNullOrWhiteSpace([string]$cfg.ProfileId) -and (Get-Command -Name 'Get-KaanNextDnsEndpoints' -ErrorAction SilentlyContinue)) {
                    Get-KaanNextDnsEndpoints -ProfileId $cfg.ProfileId -DeviceName $cfg.DeviceName
                } else {
                    $null
                }
                $apiSummary = if ($cfg.HasApiKey -and -not [string]::IsNullOrWhiteSpace([string]$cfg.ProfileId)) {
                    Get-KaanNextDnsProfileSummary -ProfileId $cfg.ProfileId
                } else {
                    $null
                }

                $cliCmd = Get-Command -Name 'nextdns' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
                $cliPath = if ($null -ne $cliCmd) { $cliCmd.Source } else { $null }
                if ([string]::IsNullOrWhiteSpace($cliPath)) {
                    foreach ($candidate in @(
                        (Join-Path $env:ProgramFiles 'NextDNS\nextdns.exe'),
                        (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\nextdns.exe')
                    )) {
                        if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
                            $cliPath = $candidate
                            break
                        }
                    }
                }
                $cliInstalled = -not [string]::IsNullOrWhiteSpace($cliPath)
                $cliStatus = if ($cliInstalled) {
                    try {
                        $rawCli = (& $cliPath status 2>&1 | Out-String).Trim()
                        if ([string]::IsNullOrWhiteSpace($rawCli)) { 'kurulu' } else { $rawCli }
                    } catch {
                        'durum okunamadi'
                    }
                } else {
                    'Kurulu degil'
                }

                $lines = [System.Collections.Generic.List[string]]::new()
                $lines.Add("Durum          : $($conn.Status)")
                $lines.Add("Protokol       : $(if ($conn.Protocol) { $conn.Protocol } else { '-' })")
                $lines.Add("Profil         : $(if ($conn.Profile) { $conn.Profile } else { '-' })")
                $lines.Add("Sunucu / PoP   : $(if ($conn.Server) { $conn.Server } else { '-' }) (Anycast: $($conn.Anycast))")
                $lines.Add("Tarayici DoH   : $($conn.BrowserDohPolicyCount) ilke")
                $lines.Add("NextDNS CLI    : $cliStatus")
                if ($null -ne $endpoints) {
                    $lines.Add("")
                    $lines.Add("--- Resmi Uc Noktalar ---")
                    $lines.Add("DoH            : $($endpoints.DoHUrl)")
                    $lines.Add("DoT / DoQ      : $($endpoints.DoTHostname)")
                    if (@($endpoints.Ipv6Servers).Count -gt 0) {
                        $lines.Add("IPv6           : $(@($endpoints.Ipv6Servers) -join ', ')")
                    }
                }
                if ($null -ne $apiSummary) {
                    $lines.Add("")
                    $lines.Add("--- Son 24 Saat API Ozeti ($($apiSummary.ProfileName)) ---")
                    $lines.Add("Toplam Sorgu   : $($apiSummary.TotalQueries) | Engellenen: $($apiSummary.BlockedQueries) (%$($apiSummary.BlockedPercent))")
                    $lines.Add("Sifreli Oran   : %$($apiSummary.EncryptedPercent) (Sifreli: $($apiSummary.EncryptedQueries), Acik: $($apiSummary.UnencryptedQueries))")
                    $lines.Add("Tanimsiz Cihaz : $($apiSummary.UnidentifiedQueries) sorgu | Cihaz sayisi: $($apiSummary.DeviceCount)")
                    if (-not [string]::IsNullOrWhiteSpace($apiSummary.TopProtocols)) {
                        $lines.Add("Protokoller    : $($apiSummary.TopProtocols)")
                    }
                } elseif (-not $cfg.HasApiKey) {
                    $lines.Add("")
                    $lines.Add("Not: API analitigi icin 'NextDNS Profil & API Ayarla' dugmesinden API anahtarinizi kaydedin.")
                }
                if (@($conn.Warnings).Count -gt 0) {
                    $lines.Add("")
                    $lines.Add("Uyarilar:")
                    foreach ($w in @($conn.Warnings)) { $lines.Add("- $w") }
                }

                $reportText = $lines -join "`r`n"
                Write-KaanUiLog -Level $(if (@($conn.Warnings).Count -gt 0) { "WARN" } else { "SUCCESS" }) -Component "NextDNS" -Message ("NextDNS Teshis -> Status=$($conn.Status), Protocol=$($conn.Protocol), Profile=$($conn.Profile), CLI=$cliStatus")
                if ($hasForm) {
                    $icon = if (@($conn.Warnings).Count -gt 0) { "Warning" } else { "Information" }
                    Show-WinUtilMessage -Message $reportText -Title "NextDNS Canli Durum & API Analitiği" -Button "OK" -Icon $icon | Out-Null
                }
                [pscustomobject]@{
                    Connection   = $conn
                    ApiSummary   = $apiSummary
                    Endpoints    = $endpoints
                    CliInstalled = $cliInstalled
                    CliStatus    = $cliStatus
                }
            }
        }
        "WPFResetDnsDhcp" { Reset-KaanDnsDhcp -DryRun:$isDryRun }
        "WPFRunSpeedTest" { Measure-KaanNetworkQuality -DryRun:$isDryRun }
        "WPFRunCensorshipLayerScan" {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "CensorshipScan" -Message "[DryRun] Katmanli sansur teshisi (DNS / IP / TLS-SNI) calistirilacak."
                $true
            } else {
                $layerScan = @(Invoke-KaanCensorshipScan)
                if ($hasForm -and $layerScan.Count -gt 0) {
                    $layerLines = @($layerScan | ForEach-Object { "{0}: {1}" -f $_.Domain, $_.Layer })
                    $layerAdvice = @($layerScan | Where-Object { -not $_.TlsOk } | ForEach-Object { [string]$_.Recommendation } | Select-Object -Unique)
                    $layerText = $layerLines -join "`r`n"
                    if ($layerAdvice.Count -gt 0) { $layerText += "`r`n`r`n" + ($layerAdvice -join "`r`n") }
                    Show-WinUtilMessage -Message $layerText -Title "Sansur Katmani Teshisi" -Button "OK" -Icon $(if ($layerAdvice.Count -gt 0) { "Warning" } else { "Information" })
                }
                $layerScan
            }
        }
        "WPFRunFirewallScan" {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Gelismis port/tehdit tarayicisi sadeleştirme kapsaminda kaldirildi; Windows Guvenlik Duvarini kontrol edin."
            $true
        }
        "WPFAutoSelectDpi" { Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiTurkTelekom"       { Install-KaanGoodbyeDpi -Profile "TurkTelekom" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiSuperonline"       { Install-KaanGoodbyeDpi -Profile "SuperonlineAlt1" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiTurkiyeGenel"      { Install-KaanGoodbyeDpi -Profile "TurkiyeGenel" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiBlacklistOnly"     { Install-KaanGoodbyeDpi -Profile "TurkiyeGenel" -UseBlacklist -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiAggressive"        { Install-KaanGoodbyeDpi -Profile "Aggressive"  -EnableVpnGuard -DryRun:$isDryRun }
        "WPFRunZapretDpi"         { Invoke-KaanZapretDpi -DpiProfile "TurkiyeGenel" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiStop"              {
            $guardOff = Unregister-KaanVpnGuard -DryRun:$isDryRun
            $gdpRemoved = Remove-KaanGoodbyeDpi -DryRun:$isDryRun
            $zapRemoved = if (Get-Command -Name 'Remove-KaanZapretDpi' -ErrorAction SilentlyContinue) { Remove-KaanZapretDpi -KeepBinaries -DryRun:$isDryRun } else { $true }
            if ($hasForm -and -not $isDryRun -and (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue)) {
                Invoke-WPFUIThread -Async -Parameters @{ ClearGuard = ($guardOff -ne $false) } -ScriptBlock {
                    param($ClearGuard)
                    if (Get-Command -Name 'Update-KaanCrysisStatusBadges' -ErrorAction SilentlyContinue) {
                        Update-KaanCrysisStatusBadges -TabName "KaanConfig"
                    }
                    if ($ClearGuard -and $sync -and $sync['WPFKaanVpnGuardToggle']) {
                        $sync['WPFKaanVpnGuardToggle'].IsChecked = $false
                    }
                    if (Get-Command -Name 'Update-KaanNetworkCardBadges' -ErrorAction SilentlyContinue) {
                        Update-KaanNetworkCardBadges
                    }
                }
            }
            ($guardOff -ne $false -and $gdpRemoved -eq $true -and $zapRemoved -eq $true)
        }
        "WPFKaanVpnGuardToggle" {
            $wantEnabled = if ($null -ne $ToggleState) {
                [bool]$ToggleState
            } else {
                $configs = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['configs'] } else { $null }
                $goodbyeDpi = if ($null -ne $configs -and ($configs -is [System.Collections.IDictionary])) { $configs['goodbyedpi'] } elseif ($null -ne $configs) { $configs.goodbyedpi } else { $null }
                $guardCfg = if ($null -ne $goodbyeDpi -and ($goodbyeDpi -is [System.Collections.IDictionary])) { $goodbyeDpi['VpnGuard'] } elseif ($null -ne $goodbyeDpi) { $goodbyeDpi.VpnGuard } else { $null }
                $taskName = if ($guardCfg -and $guardCfg.taskName) { [string]$guardCfg.taskName } else { "KaanUtil_VpnGuard" }
                -not [bool](Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue)
            }

            if ($wantEnabled) { Register-KaanVpnGuard -DryRun:$isDryRun }
            else { Unregister-KaanVpnGuard -DryRun:$isDryRun }
        }
        "WPFRunDriverManager" {
            $driverManagerPath = Resolve-KaanBundledScript -Name 'DriverManager.ps1'
            if ([string]::IsNullOrWhiteSpace($driverManagerPath) -or -not (Test-Path -LiteralPath $driverManagerPath -PathType Leaf)) {
                Write-KaanUiLog -Level "ERROR" -Component "DriverManager" -Message "DriverManager.ps1 bulunamadi (tools\DriverManager.ps1 veya derlenmis betige gomulu kopya yok); Surucu Yoneticisi baslatilamadi."
                $false
            } else {
                $driverManagerMode = if ($isDryRun) { 'DryRun' } else { 'Menu' }
                # Etkilesimli bir aractir (menu); C13 geregi is katmanina degil KENDI konsoluna
                # acilir. Windows PowerShell 5.1 kullanilir ve PATH aramasi yerine System32
                # altindaki tam yol verilir.
                $driverManagerHost = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
                # Windows PowerShell 5.1 Start-Process dizi elemanlarini tirnaklamadan birlestirir;
                # bosluk iceren bir yol tirnaklanmazsa -File yanlis bir dosyaya bakar.
                $driverManagerArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $driverManagerPath), '-Mode', $driverManagerMode)
                try {
                    Start-Process -FilePath $driverManagerHost -ArgumentList $driverManagerArgs -ErrorAction Stop | Out-Null
                    Write-KaanUiLog -Level "INFO" -Component "DriverManager" -Message "Surucu Yoneticisi yeni pencerede acildi (Mode=$driverManagerMode): $driverManagerPath"
                    $true
                } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "DriverManager" -Message "Surucu Yoneticisi baslatilamadi: $($_.Exception.Message)"
                    $false
                }
            }
        }
        "WPFRunDnsLeakTest" {
            $leakRes = Test-KaanDnsLeak -DryRun:$isDryRun
            $isSuccess = ($null -ne $leakRes -and $leakRes.Success -eq $true)
            $msg = if ($isSuccess) {
                if ($leakRes.Message) { $leakRes.Message } else { "$($leakRes.Count) DNS sunucusu tespit edildi." }
            } else {
                if ($null -ne $leakRes -and $leakRes.Message) { $leakRes.Message } else { "DNS sunucusu yanit vermedi." }
            }
            Write-KaanUiLog -Level $(if ($isSuccess) { "SUCCESS" } else { "WARN" }) -Component "DnsLeak" -Message "DNS Leak Test: $msg"
            if ($hasForm -and -not $isDryRun) {
                $statusText = if ($isSuccess) { "DNS Sizinti Testi Tamamlandi:`r`n$msg" } else { "DNS Sizinti Uyarisi:`r`n$msg" }
                Show-WinUtilMessage -Message $statusText -Title "DNS Leak Test" -Button "OK" -Icon $(if ($isSuccess) { "Information" } else { "Warning" })
            }
            $leakRes
        }
        "WPFRunSystemDoctor" {
            $docResult = Invoke-KaanSystemDoctor -RepairAll -DryRun:$isDryRun
            if ($hasForm -and -not $isDryRun) {
                $issues = @($docResult.IssuesFound | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
                $repairs = @($docResult.RepairsPerformed | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
                $hasUnhealthy = ($issues.Count -gt 0) -or (-not $docResult.ComponentStoreHealthy) -or (-not $docResult.WmiRepositoryHealthy) -or (-not $docResult.NetworkStackHealthy) -or (-not $docResult.WindowsUpdateHealthy)
                $bodyParts = [System.Collections.Generic.List[string]]::new()
                if ($repairs.Count -gt 0) {
                    $bodyParts.Add("Yapilan Onarimlar:`r`n- " + ($repairs -join "`r`n- "))
                }
                if ($issues.Count -gt 0) {
                    $bodyParts.Add("Kalan / Tespit Edilen Sorunlar:`r`n- " + ($issues -join "`r`n- "))
                }
                if ($bodyParts.Count -eq 0) {
                    $bodyParts.Add("Sistem bilesenleri, DISM, SFC ve WMI saglikli; ek onarim gerekmedi.")
                }
                $icon = if ($hasUnhealthy) { "Warning" } else { "Information" }
                Show-WinUtilMessage -Message ("Sistem Doktoru Taramasi Tamamlandi!`r`n`r`n" + ($bodyParts -join "`r`n`r`n")) -Title "KaanUtil Sistem Doktoru" -Button "OK" -Icon $icon
            }
            $docResult
        }
        default {
            Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "Bilinmeyen CrysisConfig islemi: $ActionKey"
            $false
        }
    }

    if (Test-KaanActionFailed $result) {
        Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "CrysisConfig islemi basarisiz veya uyarili sonuc bildirdi: $ActionKey"
    } else {
        Write-KaanUiLog -Level "SUCCESS" -Component "CrysisConfig" -Message "Islem tamamlandi: $ActionKey"
    }
    return $result
}
