function Measure-KaanNetworkQuality {
    <#
    .SYNOPSIS
        Ping, jitter ve istege bagli indirme hizini salt-okunur olarak olcer.
    #>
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
        foreach ($reply in @(Test-Connection -ComputerName "1.1.1.1" -Count $PingCount -ErrorAction Stop)) {
            $value = if ($reply.PSObject.Properties["Latency"]) { $reply.Latency } else { $reply.ResponseTime }
            if ($null -ne $value -and [double]$value -ge 0) { $latencies.Add([double]$value) }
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
            if ($udp) { try { $udp.Close(); $udp.Dispose() } catch { $null = $null } }
        }

        $rows.Add([pscustomobject]@{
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
        })
    }

    $problemCount = @($rows | Where-Object { -not $_.Dns -or -not $_.Https }).Count
    Write-KaanUiLog -Level $(if ($problemCount -gt 0) { "WARN" } else { "SUCCESS" }) -Component "CensorshipTest" -Message "$($rows.Count) hedef denetlendi; inceleme gereken: $problemCount."
    return $rows.ToArray()
}

function Get-KaanDeviceSecurityStatus {
    <#
    .SYNOPSIS
        Secure Boot, TPM, VBS ve HVCI durumunu salt-okunur raporlar.
    #>
    [CmdletBinding()]
    param([switch]$DryRun)

    if ($DryRun) {
        Write-KaanUiLog -Level "INFO" -Component "DeviceSecurity" -Message "[DryRun] Secure Boot, TPM, VBS ve HVCI denetlenecek."
        return $null
    }

    $secureBoot = $null
    try { $secureBoot = [bool](Confirm-SecureBootUEFI -ErrorAction Stop) } catch { Write-KaanUiLog -Level "WARN" -Component "DeviceSecurity" -Message "Secure Boot durumu okunamadi: $($_.Exception.Message)" }

    $tpmPresent = $null
    $tpmReady = $null
    try {
        $tpm = Get-Tpm -ErrorAction Stop
        $tpmPresent = [bool]$tpm.TpmPresent
        $tpmReady = [bool]$tpm.TpmReady
    } catch { Write-KaanUiLog -Level "WARN" -Component "DeviceSecurity" -Message "TPM durumu okunamadi: $($_.Exception.Message)" }

    $vbsStatus = $null
    $hvciStatus = $null
    try {
        $deviceGuard = Get-CimInstance -Namespace "root\Microsoft\Windows\DeviceGuard" -ClassName "Win32_DeviceGuard" -ErrorAction Stop
        $vbsStatus = $deviceGuard.VirtualizationBasedSecurityStatus
        $hvciStatus = (@($deviceGuard.SecurityServicesRunning) -contains 2)
    } catch { Write-KaanUiLog -Level "WARN" -Component "DeviceSecurity" -Message "VBS/HVCI durumu okunamadi: $($_.Exception.Message)" }

    $result = [pscustomobject]@{
        SecureBoot = $secureBoot
        TpmPresent = $tpmPresent
        TpmReady = $tpmReady
        VbsStatus = $vbsStatus
        HvciRunning = $hvciStatus
    }
    Write-KaanUiLog -Level "INFO" -Component "DeviceSecurity" -Message ("SecureBoot={0}, TPM={1}/{2}, VBS={3}, HVCI={4}" -f $secureBoot, $tpmPresent, $tpmReady, $vbsStatus, $hvciStatus)
    return $result
}

function Test-KaanActionFailed {
    <#
    .SYNOPSIS
        Says whether a handler's result reports a failure.
    .DESCRIPTION
        Handlers return $true/$false, a New-KaanResult object (Success = $false on failure), a
        report object, rows, or nothing. 'if ($result -eq $false)' treats @($true, $false) and
        a result object with Success = $false as success; this does not. A result with no
        boolean and no Success property (a scan's rows, a report) is not a failure.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Position = 0)]
        [AllowNull()]
        [object]$Result
    )

    foreach ($item in @($Result)) {
        if ($null -eq $item) { continue }
        if ($item -is [bool]) {
            if (-not $item) { return $true }
            continue
        }
        if ($item -is [System.Collections.IDictionary]) {
            if ($item.Contains('Success') -and $item['Success'] -eq $false) { return $true }
            continue
        }
        $successProperty = $item.PSObject.Properties['Success']
        if ($null -ne $successProperty -and $successProperty.Value -eq $false) { return $true }
    }
    return $false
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

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ([string]::IsNullOrWhiteSpace($ActionKey)) {
        Write-KaanUiLog -Level "WARN" -Component "CrysisConfig" -Message "Gecersiz veya bos eylem anahtari saglandi."
        return $false
    }

    # C7: bu yedi CrysisConfig anahtari eskiden WPFInstall* ile basliyordu ve uygulama
    # anahtarlariyla karisiyordu. Eski adlar (kayitli secimler, eski menuler) yeni adlara
    # yonlendirilir.
    $legacyActionKeys = @{
        "WPFInstallNextDnsDoH"    = "WPFCrysisNextDnsDoH"
        "WPFInstallNextDnsStrict" = "WPFCrysisNextDnsStrict"
        "WPFInstallCloudflareDoH" = "WPFCrysisCloudflareDoH"
        "WPFInstallOfficeProPlus" = "WPFCrysisOfficeProPlus"
        "WPFInstallKaanLicenses"  = "WPFCrysisKaanLicenses"
        "WPFInstallKaanSysmon"    = "WPFCrysisKaanSysmon"
        "WPFInstallSysmonModular" = "WPFCrysisSysmonModular"
    }
    foreach ($legacyKey in @($legacyActionKeys.Keys)) {
        if ([string]::Equals($legacyKey, $ActionKey.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) {
            $ActionKey = $legacyActionKeys[$legacyKey]
            break
        }
    }

    Write-KaanUiLog -Level "INFO" -Component "CrysisConfig" -Message "Islem baslatildi: $ActionKey"

    $result = switch ($ActionKey) {
        "WPFCrysisNextDnsDoH" { Set-KaanNextDnsDoH -DoHPolicy 2 -AllowFallbackToUdp $true -StrictNoLeak:$false -SaveState -DryRun:$isDryRun }
        # DoHPolicy=3 yalniz bu anahtarda; -StrictNoLeak onceki DNS durumunu da kaydeder.
        "WPFCrysisNextDnsStrict" { Set-KaanNextDnsDoH -DoHPolicy 3 -AllowFallbackToUdp $false -StrictNoLeak -DryRun:$isDryRun }
        "WPFCrysisCloudflareDoH" { Set-KaanCloudflareDoH -AllowFallbackToUdp $true -DryRun:$isDryRun }
        "WPFResetDnsDhcp" { Reset-KaanDnsDhcp -DryRun:$isDryRun }
        "WPFRunSpeedTest" { Measure-KaanNetworkQuality -DryRun:$isDryRun }
        "WPFRunCensorshipScan" { Test-KaanCensorshipPath -DryRun:$isDryRun }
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
            $msiList = Get-KaanMsiDeviceList -ShowAll:$false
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
        "WPFRunVbsAudit" { Get-KaanDeviceSecurityStatus -DryRun:$isDryRun }
        "WPFAutoSelectDpi" { Install-KaanGoodbyeDpi -Profile "Auto-Select" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiTurkTelekom"       { Install-KaanGoodbyeDpi -Profile "TurkTelekom" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiTurkNet"           { Install-KaanGoodbyeDpi -Profile "TurkNet"     -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiSuperonline"       { Install-KaanGoodbyeDpi -Profile "Superonline" -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiVodafone"          { Install-KaanGoodbyeDpi -Profile "Vodafone"    -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiMillenicom"        { Install-KaanGoodbyeDpi -Profile "Millenicom"  -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiKablonet"          { Install-KaanGoodbyeDpi -Profile "Kablonet"    -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiAggressive"        { Install-KaanGoodbyeDpi -Profile "Aggressive"  -EnableVpnGuard -DryRun:$isDryRun }
        "WPFDpiStop"              { Unregister-KaanVpnGuard -DryRun:$isDryRun | Out-Null; Remove-KaanGoodbyeDpi -DryRun:$isDryRun }
        "WPFKaanVpnGuardToggle" {
            $wantEnabled = if ($null -ne $ToggleState) {
                [bool]$ToggleState
            } else {
                $guardCfg = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi) { $sync.configs.goodbyedpi.VpnGuard } else { $null }
                $taskName = if ($guardCfg -and $guardCfg.taskName) { [string]$guardCfg.taskName } else { "KaanUtil_VpnGuard" }
                -not [bool](Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue)
            }

            if ($wantEnabled) { Register-KaanVpnGuard -DryRun:$isDryRun }
            else { Unregister-KaanVpnGuard -DryRun:$isDryRun }
        }
        "WPFKaanRefreshTelemetry" {
            $telemetryOk = Update-KaanLiveTelemetry -Synchronous

            # GUI kipinde olcumun sonucu HICBIR YERDE gorunmuyordu:
            #   - konsol penceresi GUI kipinde gizli,
            #   - $sync.LogBox hicbir zaman doldurulmuyor (kontrol XAML'de yok),
            #   - Update-KaanTelemetryUi'nin yazdigi 16 WPFKaan* rozeti DERLENEN
            #     xaml/inputXML.xaml'de YOK; yalnizca (artik depodan kaldirilmis)
            #     _kaan-parts taslaklarinda tanimli ve Compile.ps1 orayi GOMMEZ.
            # Yani kullanici 4-5 saniye suren olcumden sonra ekranda hicbir
            # degisiklik gormuyordu. Ozet artik acikca gosterilir. (Rozetleri
            # XAML'e elle eklemek proje kuralini ihlal ederdi: arayuz kartlari
            # config/*.json + Invoke-WPFUIElements ile URETILIR, elle yazilmaz.)
            $snap = $sync.KaanLastSnapshot
            if ($null -ne $sync.Form -and $null -ne $snap) {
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
                    ("DPI servisi        : {0}" -f (& $fmt $snap.DpiService '')),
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
        "WPFCrysisKaanLicenses" {
            $licResult = Install-KaanLicenses -DryRun:$isDryRun
            if ($null -ne $sync.Form -and -not $isDryRun) {
                if ($licResult) {
                    Show-WinUtilMessage -Message "WinRAR ve Revo Uninstaller Pro lisanslari basariyla uygulandi ve etkinlestirildi!" -Title "Kaan Lisans Motoru" -Button "OK" -Icon "Information"
                } else {
                    Show-WinUtilMessage -Message "Lisans dosyalari uygulanamadi. Lutfen 'Belgeler\Licenses' klasorunde rarreg.key veya revouninstallerpro5.lic dosyalarinizin bulundugundan emin olun." -Title "Lisans Uyarisi" -Button "OK" -Icon "Warning"
                }
            }
            $licResult
        }
        "WPFRunDevPortAudit" {
            $audit = Get-KaanDeveloperPortListenerAudit -DryRun:$isDryRun
            if ($null -ne $sync.Form -and -not $isDryRun -and $audit) {
                Show-WinUtilMessage -Message "Gelistirici dinleme port denetimi tamamlandi: $($audit.FindingCount) eslesen dinleyici bulundu (Ag baglantili: $($audit.NetworkBoundCount))." -Title "DevPort Audit" -Button "OK" -Icon "Information"
            }
            $audit
        }
        "WPFRunTrimAudit" {
            $audit = Get-KaanTrimPolicyAudit -DryRun:$isDryRun
            if ($null -ne $sync.Form -and -not $isDryRun -and $audit) {
                $summary = ($audit.Policies | ForEach-Object { "$($_.FileSystem): $($_.Interpretation)" }) -join "`r`n"
                Show-WinUtilMessage -Message "SSD TRIM Politikasi Denetim Sonuclari:`r`n$summary" -Title "SSD TRIM Audit" -Button "OK" -Icon "Information"
            }
            $audit
        }
        "WPFUninstallSysmon" {
            Uninstall-KaanSysmon -DryRun:$isDryRun
        }
        "WPFAdobeShield" {
            Invoke-KaanAdobeShield -Undo:$Undo -DryRun:$isDryRun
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
        "WPFSetKaanWallpaper"      { Set-KaanWallpaper -DryRun:$isDryRun }
        "WPFResetKaanWallpaper"    { Reset-KaanWallpaper -DryRun:$isDryRun }
        "WPFPagefileOptimize"      { Set-KaanPagefile -DryRun:$isDryRun }
        "WPFResetPagefile"         { Reset-KaanPagefile -DryRun:$isDryRun }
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
        "WPFRunBrowserShield" {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "BrowserShield" -Message "[DryRun] Tarayici eklentileri ve oturum guvenligi denetimi planlandi."
                $true
            } else {
                $browserFindings = @(Invoke-KaanBrowserSessionShield -DeepScriptScan | Where-Object { $null -ne $_ })
                $browserLevel = if ($browserFindings.Count -gt 0) { "WARN" } else { "SUCCESS" }
                Write-KaanUiLog -Level $browserLevel -Component "BrowserShield" -Message "Tarayici oturum ve eklenti guvenlik taramasi tamamlandi: $($browserFindings.Count) bulgu."
                $true
            }
        }
        "WPFDeployCanarySentry" {
            Invoke-KaanCanarySentry -DeployDecoys -DryRun:$isDryRun
        }
        "WPFRemoveCanarySentry" {
            Invoke-KaanCanarySentry -Decommission -DryRun:$isDryRun
        }
        "WPFRunZeroPingOptimize" {
            $tcpRes = Set-KaanTcpGlobalTuning -DryRun:$isDryRun
            $ccRes = Set-KaanTcpCongestionProvider -DryRun:$isDryRun
            $nicRes = Set-KaanNicLatencyTuning -DryRun:$isDryRun
            $gameRes = Set-KaanGamingLatency -DryRun:$isDryRun

            # -or ile birlestirilirse UC adimdan biri basarili olunca digerlerinin
            # basarisizligi GIZLENIYOR ve arayuz "Zero-Ping uygulandi" diyordu.
            # Sifir ping iddiasi ancak uc adim da basariliysa dogrudur.
            $zeroPingFailed = @()
            foreach ($step in @(
                    @{ Ad = 'TCP kuresel ayarlari'; Sonuc = $tcpRes },
                    @{ Ad = 'TCP tikaniklik saglayicisi'; Sonuc = $ccRes },
                    @{ Ad = 'NIC gecikme ayarlari'; Sonuc = $nicRes },
                    @{ Ad = 'MMCSS oyun gecikmesi'; Sonuc = $gameRes })) {
                if ($step.Sonuc -is [bool] -and -not $step.Sonuc) { $zeroPingFailed += $step.Ad }
            }
            if ($zeroPingFailed.Count -gt 0) {
                Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Zero-Ping EKSIK uygulandi; basarisiz adimlar: $($zeroPingFailed -join ', ')."
                $false
            } else {
                $true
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
            if ($null -ne $sync.Form -and -not $isDryRun) {
                $statusText = if ($isSuccess) { "DNS Sizinti Testi Tamamlandi:`r`n$msg" } else { "DNS Sizinti Uyarisi:`r`n$msg" }
                Show-WinUtilMessage -Message $statusText -Title "DNS Leak Test" -Button "OK" -Icon $(if ($isSuccess) { "Information" } else { "Warning" })
            }
            $leakRes
        }
        "WPFRunRansomwareCheck" {
            $pref = Get-MpPreference -ErrorAction SilentlyContinue
            $cfa = switch ($pref.EnableControlledFolderAccess) {
                0 { 'Devre Disi' }
                1 { 'Aktif (Engelleme Modu)' }
                2 { 'Denetim Kipi (Audit Mode)' }
                default { 'Defender Bilgisi Alinamadi' }
            }
            Write-KaanUiLog -Level "INFO" -Component "Ransomware" -Message "Windows Defender Fidye Korumasi (Controlled Folder Access): $cfa"
            $cfa
        }
        "WPFRunSystemDoctor" {
            $docResult = Invoke-KaanSystemDoctor -RepairAll -DryRun:$isDryRun
            if ($null -ne $sync.Form -and -not $isDryRun) {
                $repairMsg = if ($docResult.RepairsPerformed.Count -gt 0) {
                    "Yapilan Onarimlar:`r`n- " + ($docResult.RepairsPerformed -join "`r`n- ")
                } else {
                    "Sistem bilesenleri, DISM, SFC ve WMI saglikli; ek onarim gerekmedi."
                }
                Show-WinUtilMessage -Message "Sistem Doktoru Taramasi Tamamlandi!`r`n`r`n$repairMsg" -Title "KaanUtil Sistem Doktoru" -Button "OK" -Icon "Information"
            }
            $docResult
        }
        "WPFCreateRestorePoint" {
            $rpResult = Invoke-KaanRestorePoint -Description "KaanUtil_GeriYukleme_Noktasi" -DryRun:$isDryRun
            $isSuccess = ($null -ne $rpResult -and ($rpResult -eq $true -or $rpResult.Success -eq $true))
            if ($null -ne $sync.Form -and -not $isDryRun) {
                if ($isSuccess) {
                    Show-WinUtilMessage -Message "Sistem Geri Yukleme Noktasi basariyla olusturuldu!`r`nNokta Adi: KaanUtil_GeriYukleme_Noktasi" -Title "Sistem Geri Yukleme" -Button "OK" -Icon "Information"
                } else {
                    Show-WinUtilMessage -Message "Geri yukleme noktasi olusturulamadi veya Windows Sistem Korumasi devre disi." -Title "Sistem Geri Yukleme" -Button "OK" -Icon "Warning"
                }
            }
            $rpResult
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

