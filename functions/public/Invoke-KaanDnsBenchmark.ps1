function Invoke-KaanDnsBenchmark {
    <#
    .SYNOPSIS
        Measures real HTTPS DoH query latency across major DNS providers (Cloudflare, Cloudflare Malware, Quad9, AdGuard, Google).
    .DESCRIPTION
        Read-only diagnostic: sends a DNS-over-HTTPS query (?name=example.com&type=A) to each
        provider's DoH endpoint, warms up once, measures 2 probes and computes median latency (ms).
        Never modifies system DNS or registry settings.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$NoDialog,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $providers = @(
        @{ Name = "Cloudflare (1.1.1.1)";             Endpoint = "https://1.1.1.1/dns-query?name=example.com&type=A"; UseWire = $false }
        @{ Name = "Cloudflare Malware (1.1.1.2)";     Endpoint = "https://1.1.1.2/dns-query?name=example.com&type=A"; UseWire = $false }
        @{ Name = "Quad9 Security (9.9.9.9)";         Endpoint = "https://dns.quad9.net/dns-query?dns=AAABAAABAAAAAAAAB2V4YW1wbGUDY29tAAABAAE"; UseWire = $true }
        @{ Name = "AdGuard DNS (94.140.14.14)";       Endpoint = "https://dns.adguard-dns.com/resolve?name=example.com&type=A"; UseWire = $false }
        @{ Name = "Google Public DNS (8.8.8.8)";      Endpoint = "https://dns.google/resolve?name=example.com&type=A"; UseWire = $false }
    )

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "DnsBenchmark" -Message "[DryRun] $($providers.Count) DoH saglayicisi icin canli HTTPS yanit suresi olculecek."
        return @($providers | ForEach-Object {
            [pscustomobject]@{ Provider = $_.Name; LatencyMs = $null; Reachable = $null; Simulated = $true }
        })
    }

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    } catch {
        Write-Verbose "TLS protocol setup skipped: $($_.Exception.Message)"
    }

    Write-KaanUiLog -Level "INFO" -Component "DnsBenchmark" -Message "Sifreli DNS (DoH) hiz karsilastirmasi baslatiliyor ($($providers.Count) saglayici)..."
    $results = [System.Collections.Generic.List[object]]::new()
    $headers = @{ Accept = "application/dns-json" }
    $isPs7 = ($PSVersionTable.PSVersion.Major -ge 7)
    $httpClient = $null
    if ($isPs7) {
        try {
            $httpClient = [System.Net.Http.HttpClient]::new()
            $httpClient.Timeout = [TimeSpan]::FromSeconds(4)
        } catch {
            $httpClient = $null
        }
    }

    try {
        foreach ($p in $providers) {
            $samples = [System.Collections.Generic.List[double]]::new()
            $reachable = $false
            # 1 warmup + 2 measured probes
            for ($i = 0; $i -lt 3; $i++) {
                $probeOk = $false
                $sw = [System.Diagnostics.Stopwatch]::StartNew()
                try {
                    if ($p.UseWire) {
                        if ($isPs7 -and $null -ne $httpClient) {
                            $req = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, [string]$p.Endpoint)
                            $req.Version = [Version]'2.0'
                            $req.Headers.Accept.ParseAdd("application/dns-message")
                            $respMsg = $null
                            try {
                                $respMsg = $httpClient.SendAsync($req).GetAwaiter().GetResult()
                                if ($null -ne $respMsg -and [int]$respMsg.StatusCode -eq 200) {
                                    $probeOk = $true
                                }
                            } finally {
                                if ($null -ne $respMsg) { $respMsg.Dispose() }
                                $req.Dispose()
                            }
                        } else {
                            $webResp = Invoke-WebRequest -Uri $p.Endpoint -Headers @{ Accept = "application/dns-message" } -UseBasicParsing -TimeoutSec 4 -ErrorAction Stop
                            if ($null -ne $webResp -and [int]$webResp.StatusCode -eq 200) {
                                $probeOk = $true
                            }
                        }
                    } else {
                        $resp = Invoke-RestMethod -Uri $p.Endpoint -Headers $headers -TimeoutSec 4 -ErrorAction Stop
                        if ($null -ne $resp) {
                            $probeOk = $true
                        }
                    }
                } catch {
                    if ($p.UseWire -and -not $isPs7 -and $null -ne $_.Exception.Response) {
                        try {
                            if ([int]$_.Exception.Response.StatusCode -eq 505) {
                                # Quad9 TLS/443 edge responds 505 when HTTP/1.1 is used by PS 5.1; RTT is valid
                                $probeOk = $true
                            }
                        } catch { Write-Verbose "HTTP durum kodu okunamadi: $($_.Exception.Message)" }
                    }
                    if (-not $probeOk -and $i -eq 0) {
                        $sw.Stop()
                        break
                    }
                }
                $sw.Stop()
                if ($probeOk) {
                    $reachable = $true
                    if ($i -gt 0) {
                        $samples.Add([double]$sw.ElapsedMilliseconds)
                    }
                }
            }

            $medianMs = $null
            if ($samples.Count -gt 0) {
                $sorted = @($samples | Sort-Object)
                $medianMs = [math]::Round($sorted[[int][math]::Floor($sorted.Count / 2)], 1)
            }

            $results.Add([pscustomobject]@{
                Provider  = $p.Name
                LatencyMs = $medianMs
                Reachable = $reachable
                Simulated = $false
            })
        }
    } finally {
        if ($null -ne $httpClient) {
            $httpClient.Dispose()
        }
    }

    $ordered = @(
        $results | Sort-Object -Property @(
            @{ Expression = { if ($_.Reachable -and $null -ne $_.LatencyMs) { 0 } else { 1 } } },
            @{ Expression = { if ($null -ne $_.LatencyMs) { $_.LatencyMs } else { [double]::MaxValue } } }
        )
    )

    foreach ($r in $ordered) {
        if ($r.Reachable -and $null -ne $r.LatencyMs) {
            Write-KaanUiLog -Level "INFO" -Component "DnsBenchmark" -Message ("{0,-32} -> {1} ms" -f $r.Provider, $r.LatencyMs)
        } else {
            Write-KaanUiLog -Level "WARN" -Component "DnsBenchmark" -Message ("{0,-32} -> Erisilemedi / Zaman asimi" -f $r.Provider)
        }
    }

    $best = $ordered | Where-Object { $_.Reachable -and $null -ne $_.LatencyMs } | Select-Object -First 1
    if ($best) {
        Write-KaanUiLog -Level "SUCCESS" -Component "DnsBenchmark" -Message "En hizli DoH saglayicisi: $($best.Provider) ($($best.LatencyMs) ms)"
    }

    $hasForm = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['Form'])
    if ($hasForm -and -not $NoDialog) {
        $lines = @($ordered | ForEach-Object {
            if ($_.Reachable -and $null -ne $_.LatencyMs) {
                "• $($_.Provider): $($_.LatencyMs) ms"
            } else {
                "• $($_.Provider): Erişilemedi"
            }
        })
        $summaryText = "<b>Şifreli DNS (DoH) Hız Karşılaştırması</b>`n`n" +
                       ($lines -join "`n") +
                       $(if ($best) { "`n`n<b>Önerilen En Hızlı Sağlayıcı:</b> $($best.Provider) ($($best.LatencyMs) ms)" } else { "`n`nHiçbir DoH uç noktasına ulaşılamadı." })
        if (Get-Command -Name 'Show-KaanCustomDialog' -ErrorAction SilentlyContinue) {
            if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
                Invoke-WPFUIThread -ScriptBlock {
                    param($DialogTitle, $DialogMessage)
                    Show-KaanCustomDialog -Title $DialogTitle -Message $DialogMessage -Width 540 -Height 340 | Out-Null
                } -Parameters @{ DialogTitle = "DoH Hız Karşılaştırması"; DialogMessage = $summaryText }
            } else {
                Show-KaanCustomDialog -Title "DoH Hız Karşılaştırması" -Message $summaryText -Width 540 -Height 340 | Out-Null
            }
        } elseif (Get-Command -Name 'Show-WinUtilMessage' -ErrorAction SilentlyContinue) {
            Show-WinUtilMessage -Message ($lines -join "`r`n") -Title "DoH Hiz Karsilastirmasi" -Button "OK" -Icon "Information" | Out-Null
        }
    }

    return $ordered
}
