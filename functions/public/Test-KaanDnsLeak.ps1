function Test-KaanDnsLeak {
    <#
    .SYNOPSIS
        dnsleaktest.com servisi üzerinden DNS sızıntılarını ve recursor sunucularını test eder.
    .DESCRIPTION
        Rastgele UUID alt alan adları üreterek dnsleaktest.com sunucuları üzerinden sorgular ve
        sorguların ulaştığı DNS çözümleyici sunucularını raporlar.
    .PARAMETER Extended
        Kapsamlı test modunu aktif eder (6 yerine 36 sorgu).
    .PARAMETER Json
        Sonuçları doğrudan JSON formatında döndürür.
    .EXAMPLE
        Test-KaanDnsLeak
    .EXAMPLE
        Test-KaanDnsLeak -Extended
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Alias("e")]
        [switch]$Extended,

        [Alias("j")]
        [switch]$Json,

        [switch]$DryRun
    )

    $isDryRun = [bool]$DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "DnsLeak" -Message "[DryRun] DNS sizinti denetimi calistirilacak."
        return [pscustomobject]@{
            Success = $true
            Count   = 0
            Servers = @()
            Message = "[DryRun] DNS sizinti testi tamamlandi."
        }
    }

    $testCount = if ($Extended) { 36 } else { 6 }
    $testIDs = [System.Collections.Generic.List[string]]::new()
    for ($i = 0; $i -lt $testCount; $i++) {
        $testIDs.Add([System.Guid]::NewGuid().ToString())
    }

    if (-not $Json) {
        Write-Host ""
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host "   [DNSLEAKTEST] DNS SIZINTI VE RECURSOR TEST MOTORU (dnsleaktest.com)" -ForegroundColor White
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        Write-Host "  * Test tanimlayicilari gonderiliyor ($testCount sorgu)..." -ForegroundColor Gray
    }

    $headers = @{
        "User-Agent" = "dnsleaktestcli/0.7 (KaanUtil)"
    }

    # 1. Aşama: UUID tanımlayıcılarını servise bildir
    try {
        $initBody = @{ identifiers = $testIDs } | ConvertTo-Json -Compress -Depth 4
        $null = Invoke-RestMethod -Uri "https://www.dnsleaktest.com/api/v1/identifiers" -Method Post -Body $initBody -ContentType "application/json; charset=utf-8" -UserAgent $headers["User-Agent"] -TimeoutSec 10 -ErrorAction Stop
    } catch { Write-KaanUiLog -Level "WARN" -Component "DnsLeak" -Message "DNS leak testi baslatilamadi: $($_.Exception.Message)" }

    # 2. Aşama: Her benzersiz alt alan adını çöz
    for ($i = 0; $i -lt $testCount; $i++) {
        $uuid = $testIDs[$i]
        $domain = "$uuid.test.dnsleaktest.com"
        try {
            $null = [System.Net.Dns]::GetHostAddresses($domain)
        } catch { Write-KaanUiLog -Level "WARN" -Component "DnsLeak" -Message "Alan adi cozumlenemedi ($domain): $($_.Exception.Message)" }
        if (-not $Json) {
            Write-Progress -Activity "DNS Leak Test" -Status "Sorgulaniyor ($($i+1)/$testCount)" -PercentComplete ([math]::Round((($i+1)/$testCount)*100))
        }
    }
    if (-not $Json) { Write-Progress -Activity "DNS Leak Test" -Completed }

    # 3. Aşama: Tespit edilen recursor sunucularını al
    $res = $null
    try {
        $queryBody = @{ queries = $testIDs } | ConvertTo-Json -Compress -Depth 4
        $res = Invoke-RestMethod -Uri "https://www.dnsleaktest.com/api/v1/servers-for-result" -Method Post -Body $queryBody -ContentType "application/json; charset=utf-8" -UserAgent $headers["User-Agent"] -TimeoutSec 10
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "DnsLeak" -Message "dnsleaktest.com sonuc servisine ulasilamadi, bash.ws motoruna geciliyor: $($_.Exception.Message)"
    }

    # 4. Aşama: Failover - dnsleaktest.com bos veya hataliysa bash.ws motorunu devreye al
    if (-not $res -or @($res).Count -eq 0) {
        try {
            if (-not $Json) { Write-Host "  * dnsleaktest.com yanitsiz; bash.ws motoruna geciliyor..." -ForegroundColor DarkYellow }
            $bashRaw = Invoke-RestMethod -Uri "https://bash.ws/id" -TimeoutSec 6
            $bashId = if ($null -ne $bashRaw) { ([string]$bashRaw).Trim() } else { "" }
            if ($bashId -cmatch '^[A-Za-z0-9_-]{1,64}$') {
                1..$testCount | ForEach-Object {
                    try { $null = [System.Net.Dns]::GetHostAddresses("$($_).$bashId.bash.ws") } catch { Write-Verbose "Beklenen NXDOMAIN ($($_).$bashId.bash.ws): $($_.Exception.Message)" }
                }
                Start-Sleep -Milliseconds 400
                $bashData = Invoke-RestMethod -Uri "https://bash.ws/dnsleak/test/${bashId}?json" -TimeoutSec 8
                $dnsServers = @($bashData | Where-Object { $null -ne $_ -and $null -ne $_.PSObject.Properties['type'] -and $_.type -eq 'dns' })
                $res = @($dnsServers | ForEach-Object {
                    [pscustomobject]@{
                        ip_address = $_.ip
                        hostname   = if ($_.asn) { $_.asn } else { "No PTR" }
                        isp        = if ($_.org) { $_.org } else { $_.country_name }
                        city       = $_.country
                        country    = $_.country_name
                    }
                })
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "DnsLeak" -Message "bash.ws motoru da yanit vermedi: $($_.Exception.Message)"
        }
    }

    $res = @($res | Where-Object { $null -ne $_ })
    if ($Json) {
        if ($res.Count -eq 0) { return "[]" }
        return (ConvertTo-Json -InputObject @($res) -Depth 5)
    }

    if ($res.Count -eq 0) {
        Write-Host "  [BILGI] Hicbir DNS recursor sunucusu tespit edilemedi." -ForegroundColor Yellow
        Write-Host "  ==========================================================================" -ForegroundColor Cyan
        return [pscustomobject]@{
            Success = $false
            Count   = 0
            Servers = @()
            Message = "Hicbir DNS recursor sunucusu tespit edilemedi veya baglanti zamanasimina ugradi."
        }
    }

    Write-Host "  Tespit Edilen DNS Recursor Sunuculari:" -ForegroundColor Green
    Write-Host ("  {0,-18} {1,-30} {2,-25} {3}" -f "IP ADRESI", "HOSTNAME", "ISS / SAGLAYICI", "LOKASYON") -ForegroundColor Gray
    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray

    foreach ($server in $res) {
        $ip = $server.ip_address
        $hostName = if ($server.hostname -and $server.hostname -ne "None") { $server.hostname } else { "No PTR" }
        $isp = $server.isp
        $locParts = @(@($server.city, $server.country) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
        $location = if ($locParts.Count -gt 0) { $locParts -join ", " } else { "-" }
        Write-Host ("  {0,-18} {1,-30} {2,-25} {3}" -f $ip, $hostName, $isp, $location) -ForegroundColor Cyan
    }

    Write-Host "  --------------------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host "  Toplam Gorulen DNS Sunucusu: $($res.Count)" -ForegroundColor Green
    Write-Host "  ==========================================================================" -ForegroundColor Cyan

    return [pscustomobject]@{
        Success = $true
        Count   = $res.Count
        Servers = $res
        Message = "$($res.Count) adet DNS recursor sunucusu tespit edildi."
    }
}
