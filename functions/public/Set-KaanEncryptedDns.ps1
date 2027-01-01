function Get-KaanActiveDnsSummary {
    <#
    .SYNOPSIS
        Salt-okunur olarak aktif DNS saglayicisini, IPv4/IPv6 adreslerini ve DoH/NextDNS CLI durumunu dondurur.
    #>
    [CmdletBinding()]
    param()

    $serversV4 = @()
    $serversV6 = @()
    $dohActive = $false
    $cliRunning = $false
    $provider = 'DHCP / Sistem'

    try {
        $nextSvc = Get-Service -Name 'NextDNS' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($null -ne $nextSvc -and $nextSvc.Status -eq 'Running') {
            $cliRunning = $true
            $provider = 'NextDNS CLI'
        }
    } catch {
        Write-Verbose "NextDNS servis okuma hatasi: $($_.Exception.Message)"
    }

    try {
        if (Get-Command -Name 'Get-NetAdapter' -ErrorAction SilentlyContinue) {
            $upIfaces = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' } | Select-Object -ExpandProperty InterfaceIndex)
            if ($upIfaces.Count -gt 0 -and (Get-Command -Name 'Get-DnsClientServerAddress' -ErrorAction SilentlyContinue)) {
                $serversV4 = @(Get-DnsClientServerAddress -InterfaceIndex $upIfaces -AddressFamily IPv4 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses } | Where-Object { $_ } | Select-Object -Unique)
                $serversV6 = @(Get-DnsClientServerAddress -InterfaceIndex $upIfaces -AddressFamily IPv6 -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses } | Where-Object { $_ } | Select-Object -Unique)
            }
        }
    } catch {
        Write-Verbose "DNS sunucu okuma hatasi: $($_.Exception.Message)"
    }

    if (Get-Command -Name 'Test-KaanEncryptedDnsActive' -ErrorAction SilentlyContinue) {
        $dohActive = [bool](Test-KaanEncryptedDnsActive)
    }

    if (-not $cliRunning) {
        $all = @($serversV4 + $serversV6)
        if ($all -contains '1.1.1.1' -or $all -contains '1.0.0.1' -or $all -contains '2606:4700:4700::1111' -or $all -contains '2606:4700:4700::1001') {
            $provider = 'Cloudflare'
        } elseif ($all -contains '9.9.9.9' -or $all -contains '149.112.112.112' -or $all -contains '2620:fe::fe' -or $all -contains '2620:fe::9') {
            $provider = 'Quad9'
        } elseif ($all -contains '94.140.14.14' -or $all -contains '94.140.15.15' -or $all -contains '2a10:50c0::ad1:ff' -or $all -contains '2a10:50c0::ad2:ff') {
            $provider = 'AdGuard DNS'
        } elseif ($all -contains '45.90.28.0' -or $all -contains '45.90.30.0' -or @($all | Where-Object { $_ -match '^2a07:a8c[01]:' }).Count -gt 0) {
            $provider = 'NextDNS'
        }
    }

    return [pscustomobject]@{
        Provider          = $provider
        DohActive         = $dohActive
        NextDnsCliRunning = $cliRunning
        Ipv4Servers       = $serversV4
        Ipv6Servers       = $serversV6
    }
}

function Set-KaanEncryptedDns {
    <#
    .SYNOPSIS
        Tek merkezli coklu sifreli DNS (DoH) yoneticisi: DHCP, Cloudflare, Quad9, AdGuard, NextDNS.
    .DESCRIPTION
        5 ayri cakisan NextDNS/DHCP onay kutusunun yerini alir. Tum IPv4/IPv6 saglayicilarini
        tek arayuzden (Windows Yerel DoH, Siki Mod veya NextDNS CLI) geri alinabilir ve
        -DryRun uyumlu sekilde uygular.
    #>
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'DNS is an acronym ending in S.')]
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('DHCP', 'Cloudflare', 'Quad9', 'AdGuard', 'NextDNS')]
        [string]$Provider,

        [ValidateSet('NativeDoH', 'StrictDoH', 'NextDnsCli')]
        [string]$Mode = 'NativeDoH',

        [AllowEmptyString()]
        [string]$ProfileId = '',

        [AllowEmptyString()]
        [string]$DeviceName = '',

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "DNS" -Message "Sifreli DNS islemi: Provider=$Provider, Mode=$Mode, DryRun=$isDryRun"

    if ($Provider -eq 'DHCP') {
        if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess('DNS', 'DHCP varsayilanina sifirla')) { return $false }
        return [bool](Reset-KaanDnsDhcp -DryRun:$isDryRun)
    }

    if ($Mode -eq 'NextDnsCli') {
        if ($Provider -ne 'NextDNS') {
            Write-KaanUiLog -Level "WARN" -Component "DNS" -Message "NextDNS CLI modu yalnizca NextDNS saglayicisi ile kullanilabilir; Windows Yerel DoH uygulanacak."
            $Mode = 'NativeDoH'
        } else {
            if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess('NextDNS CLI', 'Yapilandir ve baslat')) { return $false }
            $cliParams = @{ DryRun = $isDryRun }
            if (-not [string]::IsNullOrWhiteSpace($ProfileId)) { $cliParams['ProfileId'] = $ProfileId }
            return [bool](Set-KaanNextDnsCliConfig @cliParams)
        }
    }

    $isStrict = ($Mode -eq 'StrictDoH')
    $policy = if ($isStrict) { 3 } else { 2 }
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("$Provider ($Mode)", 'Sifreli DNS (DoH) uygula')) { return $false }

    $params = @{
        Provider           = $Provider
        DoHPolicy          = $policy
        AllowFallbackToUdp = (-not $isStrict)
        StrictNoLeak       = $isStrict
        SaveState          = $true
        PurgeStaleDns      = $true
        DryRun             = $isDryRun
    }
    if ($Provider -eq 'NextDNS' -and -not [string]::IsNullOrWhiteSpace($ProfileId)) {
        $params['ProfileId'] = $ProfileId
    }
    if ($Provider -eq 'NextDNS' -and -not [string]::IsNullOrWhiteSpace($DeviceName)) {
        $params['DeviceName'] = $DeviceName
    }

    return [bool](Set-KaanNextDnsDoH @params)
}
