function Resolve-KaanSystemAddress {
    <#
    .SYNOPSIS
        The first IPv4 address the system resolver gives for a name, or $null.
    #>
    param([Parameter(Mandatory = $true)][string]$Name)

    try {
        $v4 = [System.Net.Dns]::GetHostAddresses($Name) |
            Where-Object { $_.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } |
            Select-Object -First 1
        if ($v4) { return $v4.IPAddressToString }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "CensorshipScan" -Message "Sistem DNS cozumlemesi basarisiz ($Name): $($_.Exception.Message)"
    }
    return $null
}

function Resolve-KaanDohAddress {
    <#
    .SYNOPSIS
        IPv4 addresses Cloudflare's DNS-over-HTTPS resolver gives for a name.
    .DESCRIPTION
        Queried at https://1.1.1.1/dns-query by IP, so the system resolver being checked cannot
        redirect the query. Returns nothing for a name without A records and throws when the
        resolver cannot be reached. Read-only; nothing is cached or changed.
    #>
    param([Parameter(Mandatory = $true)][string]$Name)

    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $uri = 'https://1.1.1.1/dns-query?name={0}&type=A' -f [Uri]::EscapeDataString($Name)
    $answer = Invoke-RestMethod -Uri $uri -Headers @{ accept = 'application/dns-json' } -TimeoutSec 5 -ErrorAction Stop
    return @($answer.Answer | Where-Object { $_.type -eq 1 } | ForEach-Object { [string]$_.data })
}

function Test-KaanTlsReach {
    <#
    .SYNOPSIS
        Whether a TCP connection to port 443 and a TLS handshake with the given SNI both succeed.
    .DESCRIPTION
        The handshake has a read timeout: a DPI box that drops packets instead of resetting the
        connection would otherwise hold the scan on one target indefinitely. The certificate is
        not validated; only whether the handshake completes is measured.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Address,
        [Parameter(Mandatory = $true)][string]$ServerName,
        [int]$TimeoutMilliseconds = 3000
    )

    $reach = [pscustomobject]@{ TcpOk = $false; TlsOk = $false; CertValid = $null; SslError = $null }
    $tcpClient = $null
    $asyncConnect = $null
    try {
        $tcpClient = New-Object System.Net.Sockets.TcpClient
        $asyncConnect = $tcpClient.BeginConnect($Address, 443, $null, $null)
        if ($asyncConnect.AsyncWaitHandle.WaitOne($TimeoutMilliseconds)) {
            $tcpClient.EndConnect($asyncConnect)
            $reach.TcpOk = $true
        }
    } catch {
        $reach.TcpOk = $false
    } finally {
        if ($asyncConnect -and $asyncConnect.AsyncWaitHandle) {
            try { $asyncConnect.AsyncWaitHandle.Close() } catch { $null = $_ }
        }
    }

    if ($reach.TcpOk) {
        $sslStream = $null
        try {
            $tcpClient.ReceiveTimeout = $TimeoutMilliseconds
            $tcpClient.SendTimeout = $TimeoutMilliseconds
            $certErr = [System.Net.Security.SslPolicyErrors]::None
            $recordCertCallback = [System.Net.Security.RemoteCertificateValidationCallback] {
                param($s, $cert, $chain, $err)
                $null = $s, $cert, $chain
                $script:KaanLastSslErr = $err
                return $true
            }
            $script:KaanLastSslErr = [System.Net.Security.SslPolicyErrors]::None
            $sslStream = New-Object System.Net.Security.SslStream($tcpClient.GetStream(), $false, $recordCertCallback)
            $sslProtocols = [System.Security.Authentication.SslProtocols]::Tls12
            if ([enum]::GetNames([System.Security.Authentication.SslProtocols]) -contains 'Tls13') {
                $sslProtocols = $sslProtocols -bor [System.Security.Authentication.SslProtocols]::Tls13
            }
            $sslStream.AuthenticateAsClient($ServerName, $null, $sslProtocols, $false)
            $certErr = $script:KaanLastSslErr
            $reach.CertValid = ($certErr -eq [System.Net.Security.SslPolicyErrors]::None)
            $reach.SslError = [string]$certErr
            $reach.TlsOk = $true
        } catch {
            $reach.TlsOk = $false
        } finally {
            if ($sslStream) { try { $sslStream.Dispose() } catch { Write-KaanUiLog -Level "DEBUG" -Component "CensorshipScan" -Message "SSL akisi kapatilamadi: $($_.Exception.Message)" } }
        }
    }
    if ($tcpClient) { try { $tcpClient.Close(); $tcpClient.Dispose() } catch { Write-KaanUiLog -Level "DEBUG" -Component "CensorshipScan" -Message "TCP baglantisi kapatilamadi: $($_.Exception.Message)" } }

    return $reach
}

function Invoke-KaanCensorshipScan {
    <#
    .SYNOPSIS
        Performs layer-by-layer censorship and connectivity diagnosis (DNS, IP, TLS-SNI).
    .DESCRIPTION
        Probes target domains across three distinct network layers:
        1. DNS Layer: an empty or private/bogon system answer is DNS blocking. A public answer
           is compared with Cloudflare's DNS-over-HTTPS answer (Resolve-KaanDohAddress). When it
           is not among the DoH addresses, fails the handshake and the DoH address completes it,
           the system resolver is poisoned: Turkish DNS blocks answer with a public warning-page
           address, which the bogon check alone took for a TLS-SNI block. Differing addresses
           alone prove nothing, since CDNs answer each resolver differently.
        2. IP/Routing Layer: Tests raw TCP port 443 connectivity.
        3. TLS-SNI Layer: Performs TLS handshake with Server Name Indication to detect deep packet inspection (DPI) resets.
        Without a DoH answer (no network, or 1.1.1.1 itself blocked) the DNS layer is the
        empty/bogon check alone. Read-only.
    .PARAMETER Targets
        Array of domain names to test (defaults to common monitored services in Turkey like discord.com, pastebin.com, proton.me).
    .OUTPUTS
        One object per target: Domain, SystemResolved, SystemIp, IsBogon, DohIp, DnsMismatch,
        TcpOk, TlsOk (both through the system address), Layer and Recommendation.
    #>
    [CmdletBinding()]
    param(
        [string[]]$Targets = @('discord.com', 'pastebin.com', 'proton.me', 'store.steampowered.com', 'kick.com')
    )

    Write-KaanUiLog -Level "INFO" -Component "CensorshipScan" -Message "Erisim engeli ve sansur taramasi baslatiliyor ($( $Targets.Count ) hedef)..."

    $results = New-Object 'System.Collections.Generic.List[psobject]'
    $dohUnavailable = $false
    $bogonRanges = @('0.', '10.', '127.', '169.254.', '172.16.', '172.17.', '172.18.', '172.19.', '172.20.', '172.21.', '172.22.', '172.23.', '172.24.', '172.25.', '172.26.', '172.27.', '172.28.', '172.29.', '172.30.', '172.31.', '192.168.')

    foreach ($target in $Targets) {
        $domain = $target.Trim().Trim([char]'.')
        if (-not $domain) { continue }

        $item = [pscustomobject]@{
            Domain         = $domain
            SystemResolved = $false
            SystemIp       = $null
            IsBogon        = $false
            DohIp          = $null
            DnsMismatch    = $false
            TcpOk          = $false
            TlsOk          = $false
            Layer          = 'UNKNOWN'
            Recommendation = ''
        }

        # 1. System and DoH DNS resolution
        $systemIp = Resolve-KaanSystemAddress -Name $domain
        if ($systemIp) {
            $item.SystemResolved = $true
            $item.SystemIp = $systemIp
            foreach ($bogon in $bogonRanges) {
                if ($systemIp.StartsWith($bogon, [StringComparison]::Ordinal)) {
                    $item.IsBogon = $true
                    break
                }
            }
        }
        # An unreachable resolver is reported once and not asked again, so a blocked 1.1.1.1
        # does not add its timeout to every target
        $dohAddresses = @()
        if (-not $dohUnavailable) {
            try {
                $dohAddresses = @(Resolve-KaanDohAddress -Name $domain)
            } catch {
                $dohUnavailable = $true
                Write-KaanUiLog -Level "WARN" -Component "CensorshipScan" -Message "DoH (1.1.1.1) yanit vermedi; DNS katmani yalniz bos/ozel adres denetimiyle yapiliyor: $($_.Exception.Message)"
            }
        }
        if ($dohAddresses.Count -gt 0) { $item.DohIp = $dohAddresses[0] }

        # 2-3. TCP port 443 and TLS/SNI through the address the system gave
        $testIp = if ($item.SystemResolved -and -not $item.IsBogon) { $item.SystemIp } else { $domain }
        $reach = Test-KaanTlsReach -Address $testIp -ServerName $domain
        $item.TcpOk = $reach.TcpOk
        $item.TlsOk = $reach.TlsOk
        $certInvalid = ($null -ne $reach.PSObject.Properties['CertValid'] -and $reach.CertValid -eq $false)

        # A public system answer DoH does not give, that fails where the DoH address succeeds
        if ($item.SystemResolved -and -not $item.IsBogon -and (-not $item.TlsOk -or $certInvalid) -and
            $dohAddresses.Count -gt 0 -and $dohAddresses -notcontains $item.SystemIp) {
            $dohReach = Test-KaanTlsReach -Address $dohAddresses[0] -ServerName $domain
            $dohCertOk = (-not ($null -ne $dohReach.PSObject.Properties['CertValid'] -and $dohReach.CertValid -eq $false))
            $item.DnsMismatch = ($dohReach.TlsOk -and $dohCertOk)
        }

        # Verdict
        if ($item.DnsMismatch) {
            $item.Layer = 'DNS (Zehirlenme / Sinkhole)'
            $item.Recommendation = ('Sistem DNS {0} veriyor, DoH {1}; DoH adresine baglanti kuruluyor. Sifreli DoH / NextDNS kurulumu yeterli.' -f $item.SystemIp, $item.DohIp)
        } elseif (-not $item.SystemResolved -or $item.IsBogon) {
            $item.Layer = 'DNS (Zehirlenme / Sinkhole)'
            $item.Recommendation = 'Sifreli DoH / NextDNS kurulumu gerekli.'
        } elseif (-not $item.TcpOk) {
            $item.Layer = 'IP / BGP Yonlendirme Engeli'
            $item.Recommendation = 'IP erisimi tamamen engelli; VPN / WARP gerekir.'
        } elseif (-not $item.TlsOk) {
            $item.Layer = 'TLS-SNI (DPI Sansuru)'
            $item.Recommendation = 'GoodbyeDPI ile SNI parcalama tam cozum saglar.'
        } elseif ($certInvalid) {
            $item.Layer = 'TLS / Sertifika Uyusmazligi (Olasi MITM / Blok Sayfasi)'
            $item.Recommendation = 'Sertifika dogrulanamadi; DoH/DNS ve ag yolunu kontrol edin.'
        } else {
            $item.Layer = 'TEMIZ (Engel Yok)'
            $item.Recommendation = 'Baglanti dogrudan kurulabiliyor.'
        }

        $results.Add($item)
        Write-KaanUiLog -Level "INFO" -Component "CensorshipScan" -Message "[Teshis] $domain -> $($item.Layer) | $($item.Recommendation)"
    }

    return $results.ToArray()
}
