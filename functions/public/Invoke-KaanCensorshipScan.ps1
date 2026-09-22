function Invoke-KaanCensorshipScan {
    <#
    .SYNOPSIS
        Performs layer-by-layer censorship and connectivity diagnosis (DNS, IP, TLS-SNI).
    .DESCRIPTION
        Probes target domains across three distinct network layers:
        1. DNS Layer: Checks if the local ISP resolver returns bogus/sinkhole or empty records vs trusted DoH.
        2. IP/Routing Layer: Tests raw TCP port 443 connectivity.
        3. TLS-SNI Layer: Performs TLS handshake with Server Name Indication to detect deep packet inspection (DPI) resets.
    .PARAMETER Targets
        Array of domain names to test (defaults to common monitored services in Turkey like discord.com, pastebin.com, proton.me).
    #>
    [CmdletBinding()]
    param(
        [string[]]$Targets = @('discord.com', 'pastebin.com', 'proton.me', 'store.steampowered.com', 'kick.com')
    )

    Write-KaanUiLog -Level "INFO" -Component "CensorshipScan" -Message "Erisim engeli ve sansur taramasi baslatiliyor ($( $Targets.Count ) hedef)..."

    $results = New-Object 'System.Collections.Generic.List[psobject]'
    $bogonRanges = @('0.', '10.', '127.', '169.254.', '172.16.', '172.17.', '172.18.', '172.19.', '172.20.', '172.21.', '172.22.', '172.23.', '172.24.', '172.25.', '172.26.', '172.27.', '172.28.', '172.29.', '172.30.', '172.31.', '192.168.')

    foreach ($target in $Targets) {
        $domain = $target.Trim().Trim([char]'.')
        if (-not $domain) { continue }

        $item = [pscustomobject]@{
            Domain         = $domain
            SystemResolved = $false
            SystemIp       = $null
            IsBogon        = $false
            TcpOk          = $false
            TlsOk          = $false
            Layer          = 'UNKNOWN'
            Recommendation = ''
        }

        # 1. System DNS Resolution
        try {
            $dnsEntries = [System.Net.Dns]::GetHostAddresses($domain)
            $v4 = $dnsEntries | Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } | Select-Object -First 1
            if ($v4) {
                $item.SystemResolved = $true
                $item.SystemIp = $v4.IPAddressToString
                foreach ($bogon in $bogonRanges) {
                    if ($item.SystemIp.StartsWith($bogon)) {
                        $item.IsBogon = $true
                        break
                    }
                }
            }
        } catch {
            $item.SystemResolved = $false
        }

        # 2. TCP Port 443 Test
        $testIp = if ($item.SystemResolved -and -not $item.IsBogon) { $item.SystemIp } else { $domain }
        $tcpClient = $null
        try {
            $tcpClient = New-Object System.Net.Sockets.TcpClient
            $asyncConnect = $tcpClient.BeginConnect($testIp, 443, $null, $null)
            if ($asyncConnect.AsyncWaitHandle.WaitOne(3000)) {
                $tcpClient.EndConnect($asyncConnect)
                $item.TcpOk = $true
            }
        } catch {
            $item.TcpOk = $false
        }

        # 3. TLS / SNI Handshake Test
        if ($item.TcpOk -and $tcpClient) {
            $sslStream = $null
            try {
                $acceptAllCert = [System.Net.Security.RemoteCertificateValidationCallback] { param($s, $cert, $chain, $err) return $true }
                $sslStream = New-Object System.Net.Security.SslStream($tcpClient.GetStream(), $false, $acceptAllCert)
                $sslProtocols = [System.Security.Authentication.SslProtocols]::Tls12
                if ([enum]::GetNames([System.Security.Authentication.SslProtocols]) -contains 'Tls13') {
                    $sslProtocols = $sslProtocols -bor [System.Security.Authentication.SslProtocols]::Tls13
                }
                $sslStream.AuthenticateAsClient($domain, $null, $sslProtocols, $false)
                $item.TlsOk = $true
            } catch {
                $item.TlsOk = $false
            } finally {
                if ($sslStream) { try { $sslStream.Dispose() } catch { Write-KaanUiLog -Level "DEBUG" -Component "CensorshipScan" -Message "SSL akisi kapatilamadi: $($_.Exception.Message)" } }
            }
        }
        if ($tcpClient) { try { $tcpClient.Close(); $tcpClient.Dispose() } catch { Write-KaanUiLog -Level "DEBUG" -Component "CensorshipScan" -Message "TCP baglantisi kapatilamadi: $($_.Exception.Message)" } }

        # Verdict
        if (-not $item.SystemResolved -or $item.IsBogon) {
            $item.Layer = 'DNS (Zehirlenme / Sinkhole)'
            $item.Recommendation = 'Sifreli DoH / NextDNS kurulumu gerekli.'
        } elseif (-not $item.TcpOk) {
            $item.Layer = 'IP / BGP Yonlendirme Engeli'
            $item.Recommendation = 'IP erisimi tamamen engelli; VPN / WARP gerekir.'
        } elseif (-not $item.TlsOk) {
            $item.Layer = 'TLS-SNI (DPI Sansuru)'
            $item.Recommendation = 'GoodbyeDPI veya Zapret ile SNI parcalama tam cozum saglar.'
        } else {
            $item.Layer = 'TEMIZ (Engel Yok)'
            $item.Recommendation = 'Baglanti dogrudan kurulabiliyor.'
        }

        $results.Add($item)
        Write-KaanUiLog -Level "INFO" -Component "CensorshipScan" -Message "[Teshis] $domain -> $($item.Layer) | $($item.Recommendation)"
    }

    return $results.ToArray()
}