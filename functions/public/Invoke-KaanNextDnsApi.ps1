if ($PSScriptRoot -and [string]::Equals((Split-Path -Leaf $PSScriptRoot), 'public', [System.StringComparison]::OrdinalIgnoreCase)) {
    foreach ($ndRel in @('private\Get-KaanNextDnsConfig.ps1', 'private\Show-KaanNextDnsConfigDialog.ps1')) {
        $ndPath = Join-Path (Split-Path -Parent $PSScriptRoot) $ndRel
        if (Test-Path -LiteralPath $ndPath -PathType Leaf) { . $ndPath }
    }
}

function Invoke-KaanNextDnsApi {
    <#
    .SYNOPSIS
        https://api.nextdns.io uc noktasina X-Api-Key basligi ile guvenli istek gonderir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Endpoint,

        [ValidateSet('GET', 'POST', 'PATCH', 'DELETE')]
        [string]$Method = 'GET',

        [object]$Body,

        [string]$ApiKey,

        [ValidateRange(3, 60)]
        [int]$TimeoutSeconds = 15
    )

    if ($Endpoint -cnotmatch '^/[A-Za-z0-9/_\.\-\?=&%:+]+$' -or $Endpoint -match '\.\.' -or $Endpoint -match '//' -or $Endpoint -match '(?i)%2e|%2f|%5c') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS API uc noktasi reddedildi: '$Endpoint'."
        }
        return $null
    }
    $unescapedEndpoint = try { [Uri]::UnescapeDataString($Endpoint) } catch { '' }
    if ([string]::IsNullOrEmpty($unescapedEndpoint) -or $unescapedEndpoint -match '\.\.|\\|//') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS API uc noktasi reddedildi (kodlanmis gecis): '$Endpoint'."
        }
        return $null
    }

    $resolvedKey = if (-not [string]::IsNullOrWhiteSpace($ApiKey)) {
        $ApiKey.Trim()
    } else {
        (Get-KaanNextDnsConfig -IncludeSecret).ApiKey
    }

    if ([string]::IsNullOrWhiteSpace($resolvedKey)) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS API anahtari tanimli degil; 'NextDNS Profil & API Ayarla' veya KAANUTIL_NEXTDNS_API_KEY kullanin."
        }
        return $null
    }

    try {
        if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
            Set-KaanTlsSecurityProtocol
        } else {
            $tls = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            if ([enum]::GetNames([Net.SecurityProtocolType]) -contains 'Tls13') {
                $tls = $tls -bor [Net.SecurityProtocolType]::Tls13
            }
            [Net.ServicePointManager]::SecurityProtocol = $tls
        }
    } catch {
        Write-Verbose "TLS yapilandirmasi atlandi: $($_.Exception.Message)"
    }

    $uri = "https://api.nextdns.io$Endpoint"
    $irmParams = @{
        Uri         = $uri
        Method      = $Method
        Headers     = @{
            'X-Api-Key' = $resolvedKey
            'Accept'    = 'application/json'
        }
        TimeoutSec  = $TimeoutSeconds
        ErrorAction = 'Stop'
    }
    if ($null -ne $Body -and $Method -in @('POST', 'PATCH')) {
        $irmParams['ContentType'] = 'application/json'
        $irmParams['Body'] = if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 6 -Compress }
    }

    try {
        $response = Invoke-RestMethod @irmParams
        if (($null -eq $response -or ($response -is [string] -and [string]::IsNullOrEmpty($response))) -and $Method -in @('POST', 'PATCH', 'DELETE')) {
            return [pscustomobject]@{ ok = $true; empty = $true }
        }
        return $response
    } catch {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS API istegi basarisiz ($Method $Endpoint): $($_.Exception.Message)"
        }
        return $null
    }
}

function Test-KaanNextDnsConnection {
    <#
    .SYNOPSIS
        test.nextdns.io ve yerel Windows ag/tarayici ayarlarini denetleyerek NextDNS sizintilarini (most-but-not-all) tespit eder.
    #>
    [CmdletBinding()]
    param(
        [string]$ExpectedProfileId,
        [ValidateRange(3, 30)]
        [int]$TimeoutSeconds = 10,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] test.nextdns.io canli baglanti ve tarayici/IPv6 bypass denetimi yapilacak."
        }
        return [pscustomobject]@{
            Mode                   = 'DryRun'
            Status                 = 'dryrun'
            Protocol               = $null
            Profile                = $null
            Server                 = $null
            ClientName             = $null
            Anycast                = $null
            MatchesExpectedProfile = $true
            ForeignIpv4Adapters    = @()
            ForeignIpv6Adapters    = @()
            BrowserDohPolicyCount  = 0
            Warnings               = @()
        }
    }

    if ([string]::IsNullOrWhiteSpace($ExpectedProfileId)) {
        $ExpectedProfileId = (Get-KaanNextDnsConfig).ProfileId
    }

    try {
        if (Get-Command -Name 'Set-KaanTlsSecurityProtocol' -ErrorAction SilentlyContinue) {
            Set-KaanTlsSecurityProtocol
        } else {
            $tls = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            [Net.ServicePointManager]::SecurityProtocol = $tls
        }
    } catch {
        Write-Verbose "TLS ayari atlandi: $($_.Exception.Message)"
    }

    $probe = $null
    $warnings = [System.Collections.Generic.List[string]]::new()
    try {
        $probe = Invoke-RestMethod -Uri 'https://test.nextdns.io/' -Headers @{ Accept = 'application/json' } -TimeoutSec $TimeoutSeconds -ErrorAction Stop
    } catch {
        $warnings.Add("test.nextdns.io erisilemedi: $($_.Exception.Message)")
    }

    $status        = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['status']) { [string]$probe.status } else { 'unreachable' }
    $protocol      = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['protocol']) { [string]$probe.protocol } else { '' }
    $activeProfile = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['profile']) { [string]$probe.profile } else { '' }
    $server        = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['server']) { [string]$probe.server } else { '' }
    $clientName    = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['clientName']) { [string]$probe.clientName } else { '' }
    $anycast       = if ($null -ne $probe -and $null -ne $probe.PSObject.Properties['anycast']) { [bool]$probe.anycast } else { $false }

    if ($status -ne 'ok') {
        $warnings.Add("Bu cihaz su anda NextDNS uzerinden cozumleme yapmiyor (durum: $status).")
    } elseif ($protocol -in @('UDP', 'TCP')) {
        $warnings.Add("Sorgular sifresiz $protocol protokolunu kullaniyor; DoH/DoT onerilir.")
    }

    $matchesProfile = $true
    $isHashedFingerprint = ($activeProfile -cmatch '^fp[0-9a-f]{16}$')
    if (-not [string]::IsNullOrWhiteSpace($ExpectedProfileId) -and -not [string]::IsNullOrWhiteSpace($activeProfile) -and -not $isHashedFingerprint) {
        if (-not [string]::Equals($ExpectedProfileId, $activeProfile, [StringComparison]::OrdinalIgnoreCase)) {
            $matchesProfile = $false
            $warnings.Add("Aktif profil ('$activeProfile') beklenen profilden ('$ExpectedProfileId') farkli.")
        }
    }

    # Yerel IPv4 / IPv6 sizinti denetimi
    $foreignV4 = [System.Collections.Generic.List[string]]::new()
    $foreignV6 = [System.Collections.Generic.List[string]]::new()
    if (Get-Command -Name 'Get-NetAdapter' -ErrorAction SilentlyContinue) {
        try {
            $hasVpnFilter = $null -ne (Get-Command -Name 'Test-KaanVpnOrVirtualAdapter' -ErrorAction SilentlyContinue)
            $adapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' -and (-not $hasVpnFilter -or -not (Test-KaanVpnOrVirtualAdapter -Adapter $_)) })
            foreach ($ad in $adapters) {
                $v4 = @(Get-DnsClientServerAddress -InterfaceIndex $ad.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ServerAddresses)
                foreach ($ip in $v4) {
                    if ($ip -ne '127.0.0.1' -and $ip -notmatch '^45\.90\.(28|30)\.\d+$') {
                        $foreignV4.Add("$($ad.Name):$ip")
                    }
                }
                $v6 = @(Get-DnsClientServerAddress -InterfaceIndex $ad.InterfaceIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue | Select-Object -ExpandProperty ServerAddresses)
                foreach ($ip6 in $v6) {
                    if ($ip6 -notmatch '^2a07:a8c[01]::' -and $ip6 -ne '::1' -and $ip6 -notmatch '^fec0:') {
                        $foreignV6.Add("$($ad.Name):$ip6")
                    }
                }
            }
        } catch {
            Write-Verbose "Bagdastirici DNS denetimi atlandi: $($_.Exception.Message)"
        }
    }
    if ($foreignV4.Count -gt 0) {
        $warnings.Add("NextDNS disi IPv4 DNS sunuculari bulundu: $($foreignV4 -join ', ')")
    }
    if ($foreignV6.Count -gt 0) {
        $warnings.Add("IPv6 DNS sizintisi riski (NextDNS disi IPv6 DNS): $($foreignV6 -join ', ')")
    }

    # Tarayici DoH politika denetimi (yerlesik tarayici DoH'u NextDNS'i atlayabilir)
    $browserPolicyCount = 0
    foreach ($bp in @(
        'HKLM:\SOFTWARE\Policies\Google\Chrome',
        'HKLM:\SOFTWARE\Policies\Microsoft\Edge',
        'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'
    )) {
        $pObj = Get-ItemProperty -LiteralPath $bp -ErrorAction SilentlyContinue
        if ($null -ne $pObj -and $null -ne $pObj.PSObject.Properties['DnsOverHttpsMode']) {
            $browserPolicyCount++
        }
    }
    $ffObj = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS' -ErrorAction SilentlyContinue
    if ($null -ne $ffObj -and $null -ne $ffObj.PSObject.Properties['Enabled']) {
        $browserPolicyCount++
    }
    if ($browserPolicyCount -eq 0) {
        $warnings.Add("Tarayici DoH ilkeleri tanimli degil; Chrome/Edge/Brave/Firefox yerlesik DoH ile NextDNS'i atlayabilir.")
    }

    return [pscustomobject]@{
        Status                 = $status
        Protocol               = $protocol
        Profile                = $activeProfile
        Server                 = $server
        ClientName             = $clientName
        Anycast                = $anycast
        MatchesExpectedProfile = $matchesProfile
        ForeignIpv4Adapters    = $foreignV4.ToArray()
        ForeignIpv6Adapters    = $foreignV6.ToArray()
        BrowserDohPolicyCount  = $browserPolicyCount
        Warnings               = $warnings.ToArray()
    }
}

function Get-KaanNextDnsProfileSummary {
    <#
    .SYNOPSIS
        NextDNS API uzerinden profil ayarlari ve son sorgu/engelleme/protokol istatistiklerini getirir.
    #>
    [CmdletBinding()]
    param(
        [string]$ProfileId,
        [string]$ApiKey,
        [string]$From = '-24h',
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)

    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        $ProfileId = (Get-KaanNextDnsConfig).ProfileId
    }
    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS Profil ID tanimli degil; once profil ayarlayin."
        }
        return $null
    }
    if ($ProfileId -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS Profil ID reddedildi: '$ProfileId'."
        }
        return $null
    }
    if ($From -cnotmatch '^[A-Za-z0-9\-+:._]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS zaman araligi parametresi reddedildi: '$From'."
        }
        return $null
    }

    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS API analitikleri sorgulanacak (ProfileId=$ProfileId, From=$From)."
        }
        return [pscustomobject]@{ Mode = 'DryRun'; ProfileId = $ProfileId }
    }

    $escapedFrom = [Uri]::EscapeDataString($From)
    $profRes   = Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId" -ApiKey $ApiKey
    if ($null -eq $profRes) { return $null }

    $profData  = if ($null -ne $profRes.PSObject.Properties['data']) { $profRes.data } else { $profRes }
    $statusRes = Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/analytics/status?from=$escapedFrom" -ApiKey $ApiKey
    $protoRes  = Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/analytics/protocols?from=$escapedFrom" -ApiKey $ApiKey
    $devRes    = Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/analytics/devices?from=$escapedFrom" -ApiKey $ApiKey

    $totalQueries = 0L
    $blockedQueries = 0L
    if ($null -ne $statusRes -and $null -ne $statusRes.PSObject.Properties['data']) {
        foreach ($row in @($statusRes.data)) {
            if ($null -eq $row) { continue }
            $q = if ($null -ne $row.PSObject.Properties['queries'] -and $null -ne $row.queries) { [int64]$row.queries } else { 0L }
            $rowStatus = if ($null -ne $row.PSObject.Properties['status']) { [string]$row.status } else { '' }
            $totalQueries += $q
            if ($rowStatus -eq 'blocked') { $blockedQueries += $q }
        }
    }
    $blockedPct = if ($totalQueries -gt 0) { [Math]::Round(($blockedQueries * 100.0) / $totalQueries, 1) } else { 0.0 }

    $encryptedQueries = 0L
    $unencryptedQueries = 0L
    $topProtocols = [System.Collections.Generic.List[string]]::new()
    if ($null -ne $protoRes -and $null -ne $protoRes.PSObject.Properties['data']) {
        foreach ($row in @($protoRes.data)) {
            if ($null -eq $row) { continue }
            $pName = if ($null -ne $row.PSObject.Properties['protocol']) { [string]$row.protocol } else { '' }
            $q = if ($null -ne $row.PSObject.Properties['queries'] -and $null -ne $row.queries) { [int64]$row.queries } else { 0L }
            $topProtocols.Add("${pName}:$q")
            if ($pName -in @('DoH', 'DoT', 'DoQ', 'DNS-over-HTTPS', 'DNS-over-TLS', 'DNS-over-QUIC')) {
                $encryptedQueries += $q
            } else {
                $unencryptedQueries += $q
            }
        }
    }
    $protoTotal = $encryptedQueries + $unencryptedQueries
    $encryptedPct = if ($protoTotal -gt 0) { [Math]::Round(($encryptedQueries * 100.0) / $protoTotal, 1) } else { 0.0 }

    $unidentifiedQueries = 0L
    $deviceCount = 0
    if ($null -ne $devRes -and $null -ne $devRes.PSObject.Properties['data']) {
        $devRows = @($devRes.data)
        $deviceCount = $devRows.Count
        foreach ($row in $devRows) {
            if ($null -eq $row) { continue }
            $devId = if ($null -ne $row.PSObject.Properties['id']) { [string]$row.id } else { '' }
            $devName = if ($null -ne $row.PSObject.Properties['name']) { [string]$row.name } else { '' }
            $devQueries = if ($null -ne $row.PSObject.Properties['queries'] -and $null -ne $row.queries) { [int64]$row.queries } else { 0L }
            if ($devId -eq '__UNIDENTIFIED__' -or [string]::IsNullOrWhiteSpace($devName)) {
                $unidentifiedQueries += $devQueries
            }
        }
    }

    $linkedDdns = ''
    if ($null -ne $profData -and $null -ne $profData.PSObject.Properties['setup'] -and $null -ne $profData.setup -and
        $null -ne $profData.setup.PSObject.Properties['linkedIp'] -and $null -ne $profData.setup.linkedIp -and
        $null -ne $profData.setup.linkedIp.PSObject.Properties['ddns']) {
        $linkedDdns = [string]$profData.setup.linkedIp.ddns
    }
    $profName = if ($null -ne $profData -and $null -ne $profData.PSObject.Properties['name']) { [string]$profData.name } else { '' }

    return [pscustomobject]@{
        ProfileId           = $ProfileId
        ProfileName         = $profName
        LinkedIpDdns        = $linkedDdns
        TotalQueries        = $totalQueries
        BlockedQueries      = $blockedQueries
        BlockedPercent      = $blockedPct
        EncryptedQueries    = $encryptedQueries
        UnencryptedQueries  = $unencryptedQueries
        EncryptedPercent    = $encryptedPct
        UnidentifiedQueries = $unidentifiedQueries
        TopProtocols        = ($topProtocols -join ', ')
        DeviceCount         = $deviceCount
    }
}

function Set-KaanNextDnsListEntry {
    <#
    .SYNOPSIS
        NextDNS Allowlist veya Denylist uzerine alan adi ekler ya da kaldirir.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Allowlist', 'Denylist')]
        [string]$List,

        [Parameter(Mandatory = $true)]
        [string]$Domain,

        [string]$ProfileId,
        [string]$ApiKey,
        [bool]$Active = $true,
        [switch]$Remove,
        [switch]$DryRun
    )

    $cleanDomain = $Domain.Trim().ToLowerInvariant()
    if ($cleanDomain -cnotmatch '^[a-z0-9]([a-z0-9\-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9\-]*[a-z0-9])?)+$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz alan adi: '$Domain'."
        }
        return $false
    }

    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        $ProfileId = (Get-KaanNextDnsConfig).ProfileId
    }
    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS Profil ID tanimli degil."
        }
        return $false
    }
    if ($ProfileId -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz NextDNS Profil ID reddedildi: '$ProfileId'."
        }
        return $false
    }

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    $listPath = $List.ToLowerInvariant()

    if ($isDryRun) {
        $op = if ($Remove) { 'silinecek' } else { "eklenecek (active=$Active)" }
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS $listPath -> $cleanDomain $op (ProfileId=$ProfileId)."
        }
        return $true
    }

    if (-not $PSCmdlet.ShouldProcess("$ProfileId/$listPath/$cleanDomain", $(if ($Remove) { "NextDNS listesinden kaldir" } else { "NextDNS listesine ekle" }))) {
        return $false
    }

    $res = if ($Remove) {
        Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/$listPath/$cleanDomain" -Method 'DELETE' -ApiKey $ApiKey
    } else {
        Invoke-KaanNextDnsApi -Endpoint "/profiles/$ProfileId/$listPath" -Method 'POST' -Body @{ id = $cleanDomain; active = $Active } -ApiKey $ApiKey
    }
    return ($null -ne $res)
}

function Get-KaanNextDnsProfiles {
    <#
    .SYNOPSIS
        NextDNS API uzerinden hesap profillerini listeler (salt okunur).
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [string]$ApiKey,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)
    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] NextDNS API /profiles listesi sorgulanacak."
        }
        return @()
    }

    $res = Invoke-KaanNextDnsApi -Endpoint '/profiles' -Method 'GET' -ApiKey $ApiKey
    if ($null -ne $res -and $null -ne $res.PSObject.Properties['data'] -and $null -ne $res.data) {
        return @($res.data)
    }
    return @()
}

function Set-KaanNextDnsCliConfig {
    <#
    .SYNOPSIS
        Kurulu NextDNS CLI (nextdns.exe) aracini resmi bayraklarla yapilandirir, durumunu denetler veya kaldirir.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [string]$ProfileId,
        [ValidatePattern('(?-i)^[0-9]{1,4}(?:KB|MB|GB|B)$')][string]$CacheSize = '10MB',
        [ValidatePattern('(?-i)^[0-9]{1,5}[smh]$')][string]$MaxTtl = '5s',
        [switch]$NoReportClientInfo,
        [switch]$DisableCache,
        [switch]$Uninstall,
        [switch]$StatusOnly,
        [switch]$DryRun
    )

    $syncRef = if (Test-Path 'variable:sync') { $sync } elseif (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['DryRun'] -eq $true)

    $findNextDnsCli = {
        $foundCmd = Get-Command -Name 'nextdns' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $foundCmd -and -not [string]::IsNullOrWhiteSpace($foundCmd.Source)) {
            return $foundCmd.Source
        }
        $candidates = @(
            (Join-Path $env:ProgramFiles 'NextDNS\nextdns.exe'),
            (Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Links\nextdns.exe')
        )
        if (-not [string]::IsNullOrWhiteSpace($env:ProgramData)) {
            $candidates += (Join-Path $env:ProgramData 'chocolatey\bin\nextdns.exe')
        }
        foreach ($candidate in $candidates) {
            if (-not [string]::IsNullOrWhiteSpace($candidate) -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
                return $candidate
            }
        }
        return $null
    }
    $cliPath = & $findNextDnsCli

    if ($StatusOnly) {
        if ($isDryRun) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] nextdns.exe status calistirilacak."
            }
            return $true
        }
        if ([string]::IsNullOrWhiteSpace($cliPath)) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS CLI (nextdns.exe) kurulu degil. Uygulamalar sekmesinden 'NextDNS CLI' kurabilirsiniz."
            }
            return $false
        }
        $statusOut = & $cliPath status 2>&1
        $statusExit = $LASTEXITCODE
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message ("NextDNS CLI durum: " + (($statusOut | Out-String).Trim()))
        }
        return ($statusExit -eq 0)
    }

    if ($Uninstall) {
        if ($isDryRun) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "[DryRun] nextdns.exe deactivate && nextdns.exe uninstall calistirilacak."
            }
            return $true
        }
        if (-not $PSCmdlet.ShouldProcess('NextDNS CLI', 'Devre disi birak ve kaldir')) {
            return $false
        }
        if ([string]::IsNullOrWhiteSpace($cliPath)) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS CLI (nextdns.exe) bulunamadi."
            }
            return $false
        }
        $null = & $cliPath deactivate 2>&1
        $null = & $cliPath uninstall 2>&1
        $uExit = $LASTEXITCODE
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level $(if ($uExit -eq 0) { 'SUCCESS' } else { 'WARN' }) -Component "NextDNS" -Message "NextDNS CLI kaldirma tamamlandi (cikis kodu: $uExit)."
        }
        return ($uExit -eq 0)
    }

    if ([string]::IsNullOrWhiteSpace($ProfileId)) {
        $ProfileId = (Get-KaanNextDnsConfig).ProfileId
    }
    $isUnattended = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['Unattended'] -eq $true)
    $hasGuiForm = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $null -ne $syncRef['Form'])
    if ([string]::IsNullOrWhiteSpace($ProfileId) -and -not $isDryRun -and -not $isUnattended -and ($hasGuiForm -or ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected))) {
        if (Get-Command -Name 'Show-KaanNextDnsConfigDialog' -ErrorAction SilentlyContinue) {
            $null = Show-KaanNextDnsConfigDialog -DryRun:$isDryRun
            $ProfileId = (Get-KaanNextDnsConfig).ProfileId
        }
    }
    $cleanProfile = if ($null -ne $ProfileId) { $ProfileId.Trim() } else { '' }
    if ([string]::IsNullOrWhiteSpace($cleanProfile) -or $cleanProfile -cnotmatch '^[A-Za-z0-9_-]{1,64}$') {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "Gecersiz veya eksik NextDNS Profil ID: '$ProfileId'."
        }
        return $false
    }

    $cliArgs = New-Object System.Collections.Generic.List[string]
    $cliArgs.Add('install')
    $cliArgs.Add('-config')
    $cliArgs.Add($cleanProfile)
    $cliArgs.Add('-auto-activate')
    if (-not $NoReportClientInfo) {
        $cliArgs.Add('-report-client-info')
    }
    if (-not $DisableCache) {
        $cliArgs.Add('-cache-size')
        $cliArgs.Add($CacheSize)
        $cliArgs.Add('-max-ttl')
        $cliArgs.Add($MaxTtl)
    }

    if ($isDryRun) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message ("[DryRun] nextdns.exe " + ($cliArgs -join ' '))
        }
        return $true
    }

    if (-not $PSCmdlet.ShouldProcess("NextDNS CLI ($cleanProfile)", "NextDNS CLI servisini yapilandir ve etkinlestir")) {
        return $false
    }

    $isOffline = ($null -ne $syncRef -and ($syncRef -is [System.Collections.IDictionary]) -and $syncRef['Offline'] -eq $true)
    if ([string]::IsNullOrWhiteSpace($cliPath) -and -not $isOffline) {
        $wingetExe = if (Get-Command -Name 'Get-KaanTrustedWingetPath' -ErrorAction SilentlyContinue) {
            Get-KaanTrustedWingetPath
        } else {
            $wc = Get-Command -Name 'winget.exe', 'winget' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($wc) { $wc.Source } else { $null }
        }
        if (-not [string]::IsNullOrWhiteSpace($wingetExe)) {
            if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                Write-KaanUiLog -Level "INFO" -Component "NextDNS" -Message "NextDNS CLI bulunamadi; WinGet ile otomatik kuruluyor (NextDNS.NextDNS.CLI)..."
            }
            try {
                $global:LASTEXITCODE = 0
                $null = & $wingetExe install --id NextDNS.NextDNS.CLI -e --silent --accept-source-agreements --accept-package-agreements 2>&1
                if ($LASTEXITCODE -ne 0) {
                    if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                        Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "WinGet NextDNS CLI kurulumu cikis kodu $LASTEXITCODE ile bitti."
                    }
                }
                $cliPath = & $findNextDnsCli
            } catch {
                if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                    Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "WinGet ile NextDNS CLI kurulumu basarisiz: $($_.Exception.Message)"
                }
            }
        }
    }

    if ([string]::IsNullOrWhiteSpace($cliPath)) {
        if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
            Write-KaanUiLog -Level "WARN" -Component "NextDNS" -Message "NextDNS CLI (nextdns.exe) bulunamadi. Lutfen Uygulamalar sekmesinden 'NextDNS CLI' (NextDNS.NextDNS.CLI) kurun."
        }
        return $false
    }

    $global:LASTEXITCODE = 0
    $null = & $cliPath @($cliArgs.ToArray()) 2>&1
    $cliExit = $LASTEXITCODE
    if ($cliExit -eq 0) {
        $statusText = (& $cliPath status 2>&1 | Out-String).Trim()
        if ($statusText -notmatch '(?i)running') {
            $global:LASTEXITCODE = 0
            $null = & $cliPath activate 2>&1
            $activateExit = $LASTEXITCODE
            if ($activateExit -ne 0) {
                $cliExit = $activateExit
                if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
                    Write-KaanUiLog -Level "ERROR" -Component "NextDNS" -Message "NextDNS CLI activate basarisiz (cikis kodu: $activateExit)."
                }
            }
        }
    }
    if (Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue) {
        if ($cliExit -eq 0) {
            Write-KaanUiLog -Level "SUCCESS" -Component "NextDNS" -Message "NextDNS CLI '$cleanProfile' profili ile yapilandirildi ve etkinlestirildi."
        } else {
            Write-KaanUiLog -Level "ERROR" -Component "NextDNS" -Message "NextDNS CLI yapilandirilamadi (cikis kodu: $cliExit)."
        }
    }
    return ($cliExit -eq 0)
}
