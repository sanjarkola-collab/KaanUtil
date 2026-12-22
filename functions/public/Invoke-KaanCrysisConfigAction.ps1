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

    if ($DryRun) {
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
    param(
        [string[]]$Domains = @("github.com", "microsoft.com", "roblox.com"),
        [ValidateRange(2, 30)]
        [int]$TimeoutSeconds = 8,
        [switch]$DryRun
    )

    if ($DryRun) {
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
               elseif (Test-Path 'variable:global:sync') { $global:sync }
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
        $isSuccess = ($null -ne $rpResult -and ($rpResult -eq $true -or $rpResult.Success -eq $true))
        if ($hasForm -and -not $isDryRun) {
            if ($isSuccess) {
                Show-WinUtilMessage -Message "Sistem Geri Yukleme Noktasi basariyla olusturuldu!`r`nNokta Adi: KaanUtil_GeriYukleme_Noktasi" -Title "Sistem Geri Yukleme" -Button "OK" -Icon "Information"
            } else {
                Show-WinUtilMessage -Message "Geri yukleme noktasi olusturulamadi veya Windows Sistem Korumasi devre disi." -Title "Sistem Geri Yukleme" -Button "OK" -Icon "Warning"
            }
        }
        return $rpResult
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
            "StopDpi" { Unregister-KaanVpnGuard -DryRun:$isDryRun | Out-Null; Remove-KaanGoodbyeDpi -DryRun:$isDryRun }
            "RestoreDnsState" { Restore-KaanDnsState -DryRun:$isDryRun }
            "ResetDnsDhcp" { Reset-KaanDnsDhcp -DryRun:$isDryRun }
            "RestoreDnsStateOrDhcp" {
                if (Test-Path -LiteralPath (Get-KaanDnsStatePath) -PathType Leaf) { Restore-KaanDnsState -DryRun:$isDryRun }
                else { Reset-KaanDnsDhcp -DryRun:$isDryRun }
            }
            "ResetPagefile" { Reset-KaanPagefile -DryRun:$isDryRun }
            "RemoveCanarySentry" { Invoke-KaanCanarySentry -Decommission -DryRun:$isDryRun }
            "UninstallSysmon" { Uninstall-KaanSysmon -DryRun:$isDryRun }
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
        "WPFCrysisPublicDoH" { Set-KaanNextDnsDoH -Provider "Cloudflare" -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$isDryRun }
        "WPFCrysisQuad9DoH" { Set-KaanNextDnsDoH -Provider "Quad9" -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$isDryRun }
        "WPFCrysisAdGuardDoH" { Set-KaanNextDnsDoH -Provider "AdGuard" -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$isDryRun }
        "WPFCrysisPublicDoHStrict" { Set-KaanNextDnsDoH -Provider "Cloudflare" -DoHPolicy 3 -AllowFallbackToUdp $false -StrictNoLeak -DryRun:$isDryRun }
        "WPFCrysisNextDnsDoH" { Set-KaanNextDnsDoH -Provider "NextDNS" -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$isDryRun }
        # DoHPolicy=3 yalniz acik siki anahtarlarda; -StrictNoLeak onceki DNS durumunu da kaydeder.
        "WPFCrysisNextDnsStrict" { Set-KaanNextDnsDoH -DoHPolicy 3 -Provider "NextDNS" -AllowFallbackToUdp $false -StrictNoLeak -DryRun:$isDryRun }
        "WPFCrysisPurgeNonNextDns" { Clear-KaanNonNextDns -DryRun:$isDryRun }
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
        "WPFRunDnsBenchmark" { Invoke-KaanDnsBenchmark -DryRun:$isDryRun }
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
        "WPFRunSecurityDashboard" {
            $dash = Get-KaanSecurityDashboard
            Write-KaanUiLog -Level "SUCCESS" -Component "Security" -Message ("Güvenlik Skoru: {0}/100 [SecureBoot={1}, TPM={2}, VBS={3}, HVCI={4}, LSA={5}, ASR={6}]" -f $dash.SecurityScore, $dash.SecureBoot, $dash.TpmReady, $dash.VbsRunning, $dash.HvciRunning, $dash.LsaProtection, $dash.AsrRulesActiveCount)
            $dash
        }
        "WPFRunSecurityAudit" {
            if ($isDryRun) { Write-KaanUiLog -Level "INFO" -Component "Diagnostics" -Message "[DryRun] Guvenlik raporu olusturulacak."; $true }
            else { Export-KaanDiagnosticsReport }
        }
        "WPFRunMsiScan" {
            $msiList = @(Get-KaanMsiDeviceList -ShowAll:$false)
            Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "$($msiList.Count) adet MSI destekli PCI aygıtı bulundu."
            foreach ($m in $msiList) {
                Write-KaanUiLog -Level "INFO" -Component "MSI" -Message ("[{0}] {1} -> MSI: {2}, Öncelik: {3}" -f $m.Category, $m.Name, $m.MSI, $m.Priority)
            }
            $msiList
        }
        "WPFRunCpuParkingAudit" {
            $cp = Get-KaanCpuParkingStatus
            Write-KaanUiLog -Level "INFO" -Component "Power" -Message ("CPU Parking: {0}, Max Perf EPP: {1}, MinCores={2}, PerfEpp={3}, Hibrit={4}" -f $cp.ParkingDisabled, $cp.MaxPerformanceEpp, $cp.CpMinCores, $cp.PerfEpp, $cp.IsHybridCpu)
            $cp
        }
        "WPFRunFirewallScan" { Invoke-KaanPortThreatScanner -All }
        "WPFAutoSelectDpi" { Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiTurkTelekom"       { Install-KaanGoodbyeDpi -Profile "TurkTelekom" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiTurkNet"           { Install-KaanGoodbyeDpi -Profile "TurkNet"     -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiSuperonline"       { Install-KaanGoodbyeDpi -Profile "Superonline" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiTurkiyeGenel"      { Install-KaanGoodbyeDpi -Profile "TurkiyeGenel" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiBlacklistOnly"     { Install-KaanGoodbyeDpi -Profile "TurkiyeGenel" -UseBlacklist -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiAggressive"        { Install-KaanGoodbyeDpi -Profile "Aggressive"  -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiStop"              { Unregister-KaanVpnGuard -DryRun:$isDryRun | Out-Null; Remove-KaanGoodbyeDpi -DryRun:$isDryRun }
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
        "WPFKaanRefreshTelemetry" {
            $telemetryOk = Update-KaanLiveTelemetry -Synchronous

            # Update-KaanLiveTelemetry skoru ve ozeti CrysisConfig basligina yazar; tiklanan
            # yenilemede ayrintili dokum ayrica bir mesaj kutusunda gosterilir.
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

            $telemetryOk
        }
        "WPFRunPersistenceScan"   { Invoke-KaanPersistenceScan -DryRun:$isDryRun }
        "WPFCrysisOfficeProPlus" {
            $officeResult = Install-KaanOfficeC2R -DryRun:$isDryRun
            if ($officeResult -eq $true -and -not $isDryRun) { Get-KaanOfficeStatus | Out-Null }
            $officeResult
        }
        "WPFRunDevPortAudit" {
            $audit = Get-KaanDeveloperPortListenerAudit -DryRun:$isDryRun
            if ($hasForm -and -not $isDryRun -and $audit) {
                Show-WinUtilMessage -Message "Gelistirici dinleme port denetimi tamamlandi: $($audit.FindingCount) eslesen dinleyici bulundu (Ag baglantili: $($audit.NetworkBoundCount))." -Title "DevPort Audit" -Button "OK" -Icon "Information"
            }
            $audit
        }
        "WPFRunTrimAudit" {
            $audit = Get-KaanTrimPolicyAudit -DryRun:$isDryRun
            if ($hasForm -and -not $isDryRun -and $audit) {
                $summary = ($audit.Policies | ForEach-Object { "$($_.FileSystem): $($_.Interpretation)" }) -join "`r`n"
                Show-WinUtilMessage -Message "SSD TRIM Politikasi Denetim Sonuclari:`r`n$summary" -Title "SSD TRIM Audit" -Button "OK" -Icon "Information"
            }
            $audit
        }
        "WPFUninstallSysmon" {
            Uninstall-KaanSysmon -DryRun:$isDryRun
        }
        "WPFCrysisKaanSysmon" {
            Install-KaanSysmon -RuleSet "SwiftOnSecurity" -DryRun:$isDryRun
        }
        "WPFCrysisSysmonModular" {
            Install-KaanSysmon -RuleSet "Modular" -DryRun:$isDryRun
        }
        "WPFRepoPersistenceSniper" { Invoke-KaanPersistenceSniper -DryRun:$isDryRun }
        "WPFRepoHardeningKitty"    { Invoke-KaanHardeningAudit -DryRun:$isDryRun }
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
        "WPFRunDriverRepair" {
            # driverguncelle ag testini, onceki/sonraki cihaz raporunu ve DriverManager'i birlikte
            # yurutur; KaanUtil klasoru yoksa (yalniz derlenmis betik) DriverManager dogrudan acilir.
            $kaanRoot = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and -not [string]::IsNullOrWhiteSpace([string]$syncRef['KaanRoot'])) { [string]$syncRef['KaanRoot'] } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['KaanRoot'] -and -not [string]::IsNullOrWhiteSpace([string]$syncRef.KaanRoot)) { [string]$syncRef.KaanRoot } else { $null }
            $repairScript = if ($kaanRoot) { Join-Path $kaanRoot 'scripts\driverguncelle.ps1' } else { $null }
            $repairHost = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            if ($repairScript -and (Test-Path -LiteralPath $repairScript -PathType Leaf)) {
                # DryRun: betik -DryRun ile acilir ve yalniz plani gosterir
                $repairArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', ('"{0}"' -f $repairScript))
                $repairArgs += $(if ($isDryRun) { '-DryRun' } else { '-Install' })
                # KaanUtil -Offline: driverguncelle must not test or use the network either
                $isOffline = if ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary])) { $syncRef['Offline'] -eq $true } elseif ($null -ne $syncRef -and $null -ne $syncRef.PSObject.Properties['Offline']) { $syncRef.Offline -eq $true } else { $false }
                if ($isOffline) { $repairArgs += '-Offline' }
                $repairLabel = "driverguncelle$(if ($isDryRun) { ' (plan)' } else { ' -Install' })"
            } else {
                $repairManager = Resolve-KaanBundledScript -Name 'DriverManager.ps1'
                $repairArgs = $null
                if (-not [string]::IsNullOrWhiteSpace($repairManager)) {
                    $repairArgs = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-NoExit', '-File', ('"{0}"' -f $repairManager), '-Mode', $(if ($isDryRun) { 'DryRun' } else { 'Repair' }))
                    $repairLabel = "DriverManager -Mode $(if ($isDryRun) { 'DryRun' } else { 'Repair' })"
                }
            }
            if ($null -eq $repairArgs) {
                Write-KaanUiLog -Level "ERROR" -Component "DriverManager" -Message "Ne scripts\driverguncelle.ps1 ne DriverManager.ps1 bulunabildi; surucu onarimi baslatilamadi."
                $false
            } else {
                try {
                    # Kurulum yonetici ister; KaanUtil zaten yuksek haklarla calisir ve alt pencere onlari devralir
                    Start-Process -FilePath $repairHost -ArgumentList $repairArgs -ErrorAction Stop | Out-Null
                    Write-KaanUiLog -Level "INFO" -Component "DriverManager" -Message "Surucu onarimi yeni pencerede acildi: $repairLabel"
                    $true
                } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "DriverManager" -Message "Surucu onarimi baslatilamadi: $($_.Exception.Message)"
                    $false
                }
            }
        }
        "WPFSetKaanWallpaper"      { Set-KaanWallpaper -DryRun:$isDryRun }
        "WPFResetKaanWallpaper"    { Reset-KaanWallpaper -DryRun:$isDryRun }
        "WPFRunStealerHunter" {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "StealerHunter" -Message "[DryRun] Stealer ve bellek tehdit avcisi calistirilacak."
                $true
            } else {
                $scanResult = Invoke-KaanStealerHunter -DeepScan
                if ($scanResult -and $scanResult.Count -gt 0) {
                    Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "$($scanResult.Count) potansiyel stealer izi tespit edildi!"
                } else {
                    Write-KaanUiLog -Level "SUCCESS" -Component "StealerHunter" -Message "Sistem temiz: Calisan aktif InfoStealer sureci bulunamadi."
                }
                $true
            }
        }
        "WPFRunStealerSentryV2" {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "StealerSentryV2" -Message "[DryRun] Stealer Sentry V2 derin taramasi planlandi."
                $true
            } else {
                $report = Invoke-KaanStealerSentryV2
                if ($hasForm -and $report) {
                    $summary = $report.Summary
                    $msg = "Stealer Sentry V2 Taraması Tamamlandı:`r`n`r`n" +
                           "Toplam Bulgu: $($summary.TotalFindings)`r`n" +
                           "- Kritik Seviye: $($summary.CriticalCount)`r`n" +
                           "- Şüpheli Seviye: $($summary.SuspiciousCount)`r`n" +
                           "- Sahte Eklentiler: $($summary.ExtensionFindings)`r`n" +
                           "- Obfuskeli Autorun: $($summary.AutorunFindings)`r`n" +
                           "- Şüpheli Görevler: $($summary.ScheduledTaskFindings)`r`n" +
                           "- Sideload DLL'ler: $($summary.SideloadFindings)`r`n" +
                           "- WMI Kalıcılığı: $($summary.WmiFindings)"
                    $icon = if ($summary.CriticalCount -gt 0) { "Warning" } else { "Information" }
                    Show-WinUtilMessage -Message $msg -Title "Stealer Sentry V2" -Button "OK" -Icon $icon | Out-Null
                }
                $true
            }
        }
        "WPFDeployCanarySentry" {
            Invoke-KaanCanarySentry -DeployDecoys -DryRun:$isDryRun
        }
        "WPFRemoveCanarySentry" {
            Invoke-KaanCanarySentry -Decommission -DryRun:$isDryRun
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
        "WPFRunRansomwareCheck" {
            $pref = Get-MpPreference -ErrorAction SilentlyContinue
            $cfaVal = if ($null -ne $pref -and $null -ne $pref.PSObject.Properties['EnableControlledFolderAccess']) { $pref.EnableControlledFolderAccess } else { $null }
            $cfa = switch ($cfaVal) {
                0 { 'Devre Disi' }
                1 { 'Aktif (Engelleme Modu)' }
                2 { 'Denetim Kipi (Audit Mode)' }
                # Set-MpPreference BlockDiskModificationOnly / AuditDiskModificationOnly
                3 { 'Yalniz Disk Degisikligi Engelleme' }
                4 { 'Yalniz Disk Degisikligi Denetimi' }
                default { 'Defender Bilgisi Alinamadi' }
            }
            Write-KaanUiLog -Level "INFO" -Component "Ransomware" -Message "Windows Defender Fidye Korumasi (Controlled Folder Access): $cfa"
            $cfa
        }
        "WPFRunSystemDoctor" {
            $docResult = Invoke-KaanSystemDoctor -RepairAll -DryRun:$isDryRun
            if ($hasForm -and -not $isDryRun) {
                $repairMsg = if ($docResult.RepairsPerformed.Count -gt 0) {
                    "Yapilan Onarimlar:`r`n- " + ($docResult.RepairsPerformed -join "`r`n- ")
                } else {
                    "Sistem bilesenleri, DISM, SFC ve WMI saglikli; ek onarim gerekmedi."
                }
                Show-WinUtilMessage -Message "Sistem Doktoru Taramasi Tamamlandi!`r`n`r`n$repairMsg" -Title "KaanUtil Sistem Doktoru" -Button "OK" -Icon "Information"
            }
            $docResult
        }
        "WPFRunOrphanAudit" {
            $auditResult = Invoke-KaanOrphanAudit -DryRun:$isDryRun
            if ($hasForm -and -not $isDryRun -and $null -ne $auditResult) {
                $detailLines = [System.Collections.Generic.List[string]]::new()
                foreach ($dp in @($auditResult.DeadPathEntries | Select-Object -First 3)) {
                    $detailLines.Add("  * [Olu PATH/$($dp.Scope)] $($dp.Raw)")
                }
                foreach ($bs in @($auditResult.BrokenShortcuts | Select-Object -First 2)) {
                    $detailLines.Add("  * [Kirik .lnk] $([IO.Path]::GetFileName($bs.ShortcutPath)) -> $($bs.TargetPath)")
                }
                foreach ($gs in @($auditResult.GhostServices | Select-Object -First 2)) {
                    $detailLines.Add("  * [Hayalet Servis] $($gs.ServiceName) -> $($gs.ImagePath)")
                }
                $sampleBlock = if ($detailLines.Count -gt 0) {
                    "`r`n`r`nOrnek Bulgular:`r`n" + ($detailLines -join "`r`n")
                } else {
                    ""
                }
                $summaryText = "Artik & Hayalet Kalinti Denetimi (Salt Okunur):`r`n`r`n" +
                               "- Olu / Eksik PATH Girdisi  : $($auditResult.DeadPathEntries.Count)`r`n" +
                               "- Yinelenen PATH Girdisi    : $($auditResult.DuplicatePathEntries.Count)`r`n" +
                               "- Kirik Kisayol (.lnk)      : $($auditResult.BrokenShortcuts.Count)`r`n" +
                               "- Yetim Uninstall Kaydi     : $($auditResult.OrphanUninstallEntries.Count)`r`n" +
                               "- Hayalet Servis (ImagePath): $($auditResult.GhostServices.Count)`r`n" +
                               "- CrashDump / WER Dokumleri : $($auditResult.StaleDumpFileCount) dosya ($($auditResult.StaleDumpSizeMB) MB)`r`n`r`n" +
                               "Toplam Bulgu: $($auditResult.TotalFindings) (Salt okunur; hicbir oge silinmedi)." + $sampleBlock
                $icon = if ($auditResult.TotalFindings -gt 0) { "Warning" } else { "Information" }
                Show-WinUtilMessage -Message $summaryText -Title "KaanUtil Artik Kalinti Denetimi" -Button "OK" -Icon $icon | Out-Null
            }
            $auditResult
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
