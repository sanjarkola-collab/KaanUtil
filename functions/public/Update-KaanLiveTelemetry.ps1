function Get-KaanTelemetrySnapshot {
    <#
    .SYNOPSIS
        CrysisConfig gostergelerini besleyen SALT OKUNUR sistem anlik goruntusu.
    .DESCRIPTION
        Hicbir yere yazmaz. Her olcum kendi try/catch'inde izole edilir ve
        BASARISIZLIK SESSIZCE YUTULMAZ - alan degeri $null kalir, Errors
        listesine sebep eklenir. (Bulgu Y-02: Get-KaanSecurityDashboard'daki
        alti bos catch blogu, eksik veriyle hesaplanan skoru "dogru" gosteriyordu.)
    .OUTPUTS
        PSCustomObject
    #>
    [CmdletBinding()]
    param()

    $errors = New-Object System.Collections.Generic.List[string]

    function Invoke-KaanProbe {
        param([string]$Name, [scriptblock]$Probe)
        try { return & $Probe }
        catch {
            $errors.Add(("{0}: {1}" -f $Name, $_.Exception.Message))
            return $null
        }
    }

    $snap = [ordered]@{
        SecureBoot = $null; Tpm = $null; Vbs = $null; Hvci = $null
        CredGuard  = $null; LsaPpl = $null; MsiDevices = $null; CoreParking = $null
        AsrBlocked = $null; DohConfigured = $null
        PingGateway = $null; PingCloudflare = $null; PingNextDns = $null; Jitter = $null
        DpiService  = $null; VpnGuardTask = $null
        Score = 0; ScoreMax = 100; Errors = $errors
    }

    $snap.SecureBoot = Invoke-KaanProbe 'SecureBoot' { [bool](Confirm-SecureBootUEFI -ErrorAction Stop) }

    $snap.Tpm = Invoke-KaanProbe 'TPM' {
        $tpm = Get-Tpm -ErrorAction Stop
        [bool]($tpm.TpmPresent -and $tpm.TpmReady)
    }

    # VBS / HVCI / Credential Guard: kayit defteri POLITIKASI degil, CALISMA durumu.
    $dg = Invoke-KaanProbe 'DeviceGuard' {
        Get-CimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard -ErrorAction Stop
    }
    if ($dg) {
        $running = @($dg.SecurityServicesRunning)
        $snap.Vbs       = ([int]$dg.VirtualizationBasedSecurityStatus -eq 2)
        $snap.CredGuard = ($running -contains 1)
        $snap.Hvci      = ($running -contains 2)
    }

    $snap.LsaPpl = Invoke-KaanProbe 'LSA' {
        $lsa = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -ErrorAction Stop
        $ppl = if ($null -ne $lsa.RunAsPPL) { [int]$lsa.RunAsPPL }
               elseif ($null -ne $lsa.RunAsPPLBoot) { [int]$lsa.RunAsPPLBoot }
               else { 0 }
        ($ppl -gt 0)
    }

    $snap.AsrBlocked = Invoke-KaanProbe 'ASR' {
        $pref = Get-MpPreference -ErrorAction Stop
        @($pref.AttackSurfaceReductionRules_Actions | Where-Object { [int]$_ -eq 1 }).Count
    }

    $snap.MsiDevices = Invoke-KaanProbe 'MSI' {
        if (Get-Command Get-KaanMsiDeviceList -ErrorAction SilentlyContinue) {
            @(Get-KaanMsiDeviceList -ShowAll:$false | Where-Object { $_.MsiEnabled -eq $true }).Count
        } else { $null }
    }

    $snap.CoreParking = Invoke-KaanProbe 'CoreParking' {
        if (Get-Command Get-KaanCpuParkingStatus -ErrorAction SilentlyContinue) {
            $status = Get-KaanCpuParkingStatus
            [bool]($status.MinCoresPercent -eq 100)
        } else { $null }
    }

    $snap.DohConfigured = Invoke-KaanProbe 'DoH' {
        $policy = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters' `
                                   -Name 'EnableAutoDoh' -ErrorAction SilentlyContinue
        if ($null -ne $policy -and $null -ne $policy.EnableAutoDoh) { [int]$policy.EnableAutoDoh } else { $null }
    }

    $snap.DpiService = Invoke-KaanProbe 'DpiService' {
        $name = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi -and $sync.configs.goodbyedpi.Service) {
            [string]$sync.configs.goodbyedpi.Service.name
        } else { 'GoodbyeDPI_KaanSuite' }
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($svc) { [string]$svc.Status } else { 'YOK' }
    }

    $snap.VpnGuardTask = Invoke-KaanProbe 'VpnGuard' {
        [bool](Get-ScheduledTask -TaskName 'KaanUtil_VpnGuard' -ErrorAction SilentlyContinue)
    }

    # ---------- Ag olcumu ----------
    $gateway = Invoke-KaanProbe 'Gateway' {
        (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop |
            Sort-Object RouteMetric | Select-Object -First 1).NextHop
    }

    $gw = Invoke-KaanProbe 'PingGateway'    { Measure-KaanPingTarget -Target $gateway }
    $cf = Invoke-KaanProbe 'PingCloudflare' { Measure-KaanPingTarget -Target '1.1.1.1' }
    $nd = Invoke-KaanProbe 'PingNextDns'    { Measure-KaanPingTarget -Target '45.90.28.0' }

    if ($gw) { $snap.PingGateway = $gw.Avg; $snap.Jitter = $gw.Jitter }
    if ($cf) { $snap.PingCloudflare = $cf.Avg; if ($null -eq $snap.Jitter) { $snap.Jitter = $cf.Jitter } }
    if ($nd) { $snap.PingNextDns = $nd.Avg }

    # ---------- Skor: yalniz OLCULEBILEN kalemler puanlanir ----------
    # Olculemeyen bir kalem 0 puan DEGIL, skordan tamamen CIKARILIR; boylece
    # eksik veri "guvensiz" gibi gorunmez.
    $weights = [ordered]@{
        SecureBoot = 12; Tpm = 8; Vbs = 14; Hvci = 14
        CredGuard  = 10; LsaPpl = 12; CoreParking = 4
    }
    $earned   = 0
    $possible = 0
    foreach ($key in $weights.Keys) {
        if ($null -eq $snap[$key]) { continue }
        $possible += $weights[$key]
        if ($snap[$key]) { $earned += $weights[$key] }
    }
    if ($null -ne $snap.AsrBlocked) {
        $possible += 16
        $earned   += [int][math]::Round(16 * ([math]::Min([int]$snap.AsrBlocked, 19) / 19.0))
    }
    if ($null -ne $snap.DohConfigured) {
        $possible += 10
        if ([int]$snap.DohConfigured -ge 2) { $earned += 10 }
    }

    $snap.ScoreMax = $possible
    $snap.Score    = if ($possible -gt 0) { [int][math]::Round(100.0 * $earned / $possible) } else { 0 }

    return [pscustomobject]$snap
}


function Measure-KaanPingTarget {
    <#
    .SYNOPSIS
        Bir hedefe ICMP ornekleyip ortalama gecikme ve jitter dondurur.
    #>
    [CmdletBinding()]
    param(
        [string]$Target,
        [int]$Count = 4,
        [int]$TimeoutMs = 1200
    )

    if ([string]::IsNullOrWhiteSpace($Target)) { return $null }

    $ping    = New-Object System.Net.NetworkInformation.Ping
    $samples = New-Object System.Collections.Generic.List[double]
    try {
        for ($i = 0; $i -lt $Count; $i++) {
            try {
                $reply = $ping.Send($Target, $TimeoutMs)
                if ($reply.Status -eq 'Success') { $samples.Add([double]$reply.RoundtripTime) }
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "Telemetry" -Message "Ping ornegi basarisiz ($Target): $($_.Exception.Message)"
            }
        }
    } finally {
        $ping.Dispose()
    }

    if ($samples.Count -eq 0) { return $null }

    $jitter = 0
    if ($samples.Count -gt 1) {
        $deltas = 1..($samples.Count - 1) | ForEach-Object { [math]::Abs($samples[$_] - $samples[$_ - 1]) }
        $jitter = [math]::Round(($deltas | Measure-Object -Average).Average, 2)
    }

    return [pscustomobject]@{
        Avg    = [math]::Round(($samples | Measure-Object -Average).Average, 1)
        Jitter = $jitter
    }
}


function Write-KaanTelemetryReport {
    <#
    .SYNOPSIS
        Telemetri anlik goruntusunu okunabilir bir rapor olarak gunluge yazar ve
        VPN Guard anahtarini sistemin gercek durumuyla esitler.
    .DESCRIPTION
        Bu fonksiyon daha once Update-KaanTelemetryUi adiyla WPFKaanScoreValue,
        WPFKaanScoreBar, WPFKaanBadge*, WPFKaanPing*, WPFKaanDnsStatus gibi 16
        arayuz ogesine yaziyordu. Kart tabanli arayuz kaldirildiginda bu ogelerin
        HICBIRI XAML'de kalmadi; her yazma "if ($sync.WPFKaan...)" korumasina
        takilip sessizce dusuyordu. Sonuc: her 20 saniyede 12 ICMP paketi, WMI
        sorgulari ve Get-MpPreference calisiyor, uretilen veri HICBIR YERE
        ulasmiyordu (plasebo).

        Rapor artik Write-KaanUiLog uzerinden konsola ve disk gunlugune yazilir -
        CrysisConfig sekmesindeki diger tani dugmeleriyle (MSI taramasi, CPU
        parking denetimi, guvenlik panosu) ayni cikti yuzeyi.

        Ayri bir fonksiyondur cunku arka plan runspace'inden cagrilir.
        Invoke-WPFRunspace, [powershell]::Create() ile MANUEL runspace kullanir;
        orada $using: DESTEKLENMEZ. Runspace havuzu adinda 'Kaan' gecen tum
        fonksiyonlari yukledigi icin (Initialize-WinUtilRunspacePool) bu fonksiyon
        arka planda dogrudan cagrilabilir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Snapshot
    )

    $s = $Snapshot

    $mark = {
        param($value, $okText, $badText)
        if ($null -eq $value)  { return "[--] $badText" }
        if ($value -is [bool]) { if ($value) { return "[OK] $okText" } else { return "[!] $badText" } }
        return "[OK] $value"
    }
    $fmt = { param($v) if ($null -eq $v) { "--" } else { [string]$v } }

    Write-KaanUiLog -Level "INFO" -Component "Telemetry" -Message (
        "Guvenlik skoru: {0}/100 (olculebilen {1} puanlik kalem uzerinden)" -f $s.Score, $s.ScoreMax)

    Write-KaanUiLog -Level "INFO" -Component "Telemetry" -Message (
        "Cihaz: Secure Boot {0} | TPM 2.0 {1} | VBS {2} | HVCI {3} | LSA PPL {4}" -f `
            (& $mark $s.SecureBoot "Acik" "Kapali/Bilinmiyor"),
            (& $mark $s.Tpm        "Hazir" "Yok/Hazir degil"),
            (& $mark $s.Vbs        "Calisiyor" "Kapali"),
            (& $mark $s.Hvci       "Calisiyor" "Kapali"),
            (& $mark $s.LsaPpl     "Acik" "Kapali"))

    $msiText = if ($null -eq $s.MsiDevices) { "[--]" } else { "[$($s.MsiDevices) aygit]" }
    $parkingText = if ($null -eq $s.CoreParking) { "[--]" }
                   elseif ($s.CoreParking)       { "[Kapali - %100]" }
                   else                          { "[Acik]" }
    $asrText = if ($null -eq $s.AsrBlocked) { "[--]" } else { "[$($s.AsrBlocked)/19 kural Block]" }
    Write-KaanUiLog -Level "INFO" -Component "Telemetry" -Message (
        "Cekirdek: MSI Mode {0} | Core Parking {1} | Defender ASR {2}" -f $msiText, $parkingText, $asrText)

    # Baglanti koptugunda uc hedef de yanit vermez; bunu "0 ms" gibi degil
    # acikca "Baglanti Yok" olarak bildir.
    $isOffline = ($null -eq $s.PingGateway -and $null -eq $s.PingCloudflare -and $null -eq $s.PingNextDns)
    if ($isOffline) {
        Write-KaanUiLog -Level "WARN" -Component "Telemetry" -Message "Ag: uc hedefin hicbiri yanit vermedi (Baglanti Yok)."
    } else {
        Write-KaanUiLog -Level "INFO" -Component "Telemetry" -Message (
            "Ag: ISS ag gecidi {0} ms | Cloudflare {1} ms | NextDNS {2} ms | Jitter {3} ms" -f `
                (& $fmt $s.PingGateway), (& $fmt $s.PingCloudflare), (& $fmt $s.PingNextDns), (& $fmt $s.Jitter))
    }

    $dnsText = switch ([string]$s.DohConfigured) {
        '3'     { "Siki (Policy 3, sizintisiz)" }
        '2'     { "Standart (Policy 2, fallback acik)" }
        default { "yapilandirilmamis" }
    }
    $dpiText = switch ([string]$s.DpiService) {
        'Running' { "WinDivert surucusu aktif" }
        'Stopped' { "servis kurulu, durduruldu" }
        'YOK'     { "servis kurulu degil" }
        default   { "servis: $($s.DpiService)" }
    }
    $guardText = if ($null -eq $s.VpnGuardTask) { "durum okunamadi" }
                 elseif ($s.VpnGuardTask)       { "gorev kayitli" }
                 else                           { "gorev yok" }
    Write-KaanUiLog -Level "INFO" -Component "Telemetry" -Message (
        "DNS/DPI: DoH {0} | GoodbyeDPI {1} | VPN Guard {2}" -f $dnsText, $dpiText, $guardText)

    if ($s.Errors.Count -gt 0) {
        Write-KaanUiLog -Level "WARN" -Component "Telemetry" -Message (
            "{0} kalem olculemedi (yonetici yetkisi gerekebilir): {1}" -f $s.Errors.Count, ($s.Errors -join '; '))
    }

    # VPN Guard anahtari XAML'de degil, crysisconfig.json'dan dinamik uretilir ve
    # HALA MEVCUTTUR; gercek zamanlanmis gorev durumuyla esitlenmesi anlamlidir.
    if ($null -ne $s.VpnGuardTask) {
        Update-KaanUiDispatch -Action {
            # Tip yerine ozellik varligina bakilir; WPF derlemeleri yuklu olmayan
            # baglamlarda [ToggleButton] tipi cozumlenemez ve dal duserdi.
            $guardToggle = $sync.WPFKaanVpnGuardToggle
            if ($null -ne $guardToggle -and $null -ne $guardToggle.PSObject.Properties['IsChecked']) {
                $guardToggle.IsChecked = [bool]$s.VpnGuardTask
            }
        }.GetNewClosure()
    }

    return $true
}


function Update-KaanTelemetryUi {
    <#
    .SYNOPSIS
        Telemetri anlik goruntusunu CrysisConfig basligindaki gosterge seridine yazar.
    .DESCRIPTION
        Sekme govdesi (crysisconfigpanel) JSON'dan uretilir; gosterge seridi ise
        XAML'de STATIK tanimlidir cunku Invoke-WPFUIElements yalnizca etkilesimli
        kontrol uretir (CheckBox/Toggle/Button/ComboBox), salt-okunur okuma alani degil.

        Her yazma "if ($sync.WPFKaan...)" ile korunur: sekme henuz acilmadiysa veya
        arayuz yuklu degilse fonksiyon sessizce ve hatasiz gecer.

        Ayri bir fonksiyondur cunku arka plan runspace'inden cagrilir.
        Invoke-WPFRunspace manuel runspace kullanir; orada $using: DESTEKLENMEZ.
        Adinda 'Kaan' gectigi icin runspace havuzuna otomatik yuklenir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Snapshot
    )

    Update-KaanUiDispatch -Action ({
        $s = $Snapshot

        $mark = {
            param($value, $okText, $badText)
            if ($null -eq $value)  { return "[--] $badText" }
            if ($value -is [bool]) { if ($value) { return "[OK] $okText" } else { return "[!] $badText" } }
            return "[OK] $value"
        }
        $fmt = { param($v) if ($null -eq $v) { "--" } else { [string]$v } }

        if ($sync.WPFKaanScoreValue) { $sync.WPFKaanScoreValue.Text = [string]$s.Score }
        if ($sync.WPFKaanScoreBar)   { $sync.WPFKaanScoreBar.Value  = [double]$s.Score }
        if ($sync.WPFKaanScoreCaption) {
            if ($s.Errors.Count -gt 0) {
                $sync.WPFKaanScoreCaption.Text = "{0} kalem olculemedi (yonetici yetkisi gerekebilir): {1}" -f `
                    $s.Errors.Count, (($s.Errors | Select-Object -First 2) -join '; ')
            } else {
                $sync.WPFKaanScoreCaption.Text = "Olculebilen {0} puanlik kalem uzerinden hesaplandi." -f $s.ScoreMax
            }
        }

        if ($sync.WPFKaanBadgeSecureBoot) { $sync.WPFKaanBadgeSecureBoot.Text = "Secure Boot  " + (& $mark $s.SecureBoot "Acik" "Kapali/Bilinmiyor") }
        if ($sync.WPFKaanBadgeTpm)        { $sync.WPFKaanBadgeTpm.Text        = "TPM 2.0  "     + (& $mark $s.Tpm        "Hazir" "Yok/Hazir degil") }
        if ($sync.WPFKaanBadgeVbs)        { $sync.WPFKaanBadgeVbs.Text        = "VBS  "         + (& $mark $s.Vbs        "Calisiyor" "Kapali") }
        if ($sync.WPFKaanBadgeHvci)       { $sync.WPFKaanBadgeHvci.Text       = "HVCI  "        + (& $mark $s.Hvci       "Calisiyor" "Kapali") }
        if ($sync.WPFKaanBadgeLsa)        { $sync.WPFKaanBadgeLsa.Text        = "LSA PPL  "     + (& $mark $s.LsaPpl     "Acik" "Kapali") }

        if ($sync.WPFKaanBadgeMsi) {
            if ($null -eq $s.MsiDevices) { $sync.WPFKaanBadgeMsi.Text = "MSI Mode  [--]" }
            else { $sync.WPFKaanBadgeMsi.Text = "MSI Mode  [$($s.MsiDevices) aygit]" }
        }
        if ($sync.WPFKaanBadgeParking) {
            if ($null -eq $s.CoreParking) { $sync.WPFKaanBadgeParking.Text = "Core Parking  [--]" }
            elseif ($s.CoreParking)       { $sync.WPFKaanBadgeParking.Text = "Core Parking  [Kapali - %100]" }
            else                          { $sync.WPFKaanBadgeParking.Text = "Core Parking  [Acik]" }
        }

        $isOffline = ($null -eq $s.PingGateway -and $null -eq $s.PingCloudflare -and $null -eq $s.PingNextDns)
        if ($isOffline) {
            if ($sync.WPFKaanPingTT)      { $sync.WPFKaanPingTT.Text      = "ISS ag gecidi: Baglanti Yok" }
            if ($sync.WPFKaanPingCf)      { $sync.WPFKaanPingCf.Text      = "Cloudflare: Baglanti Yok" }
            if ($sync.WPFKaanPingNextDns) { $sync.WPFKaanPingNextDns.Text = "NextDNS: Baglanti Yok" }
            if ($sync.WPFKaanJitter)      { $sync.WPFKaanJitter.Text      = "Jitter: --" }
        } else {
            if ($sync.WPFKaanPingTT)      { $sync.WPFKaanPingTT.Text      = "ISS ag gecidi: $(& $fmt $s.PingGateway) ms" }
            if ($sync.WPFKaanPingCf)      { $sync.WPFKaanPingCf.Text      = "Cloudflare: $(& $fmt $s.PingCloudflare) ms" }
            if ($sync.WPFKaanPingNextDns) { $sync.WPFKaanPingNextDns.Text = "NextDNS: $(& $fmt $s.PingNextDns) ms" }
            if ($sync.WPFKaanJitter)      { $sync.WPFKaanJitter.Text      = "Jitter: $(& $fmt $s.Jitter) ms" }
        }

        if ($sync.WPFKaanDnsStatus) {
            switch ([string]$s.DohConfigured) {
                '3'     { $sync.WPFKaanDnsStatus.Text = "DoH: Siki (Policy 3, sizintisiz)" }
                '2'     { $sync.WPFKaanDnsStatus.Text = "DoH: Standart (Policy 2, fallback acik)" }
                default { $sync.WPFKaanDnsStatus.Text = "DoH: yapilandirilmamis" }
            }
        }
        if ($sync.WPFKaanDpiStatus) {
            switch ([string]$s.DpiService) {
                'Running' { $sync.WPFKaanDpiStatus.Text = "WinDivert surucusu aktif" }
                'Stopped' { $sync.WPFKaanDpiStatus.Text = "Servis kurulu, durduruldu" }
                'YOK'     { $sync.WPFKaanDpiStatus.Text = "Servis kurulu degil" }
                default   { $sync.WPFKaanDpiStatus.Text = "Servis: $($s.DpiService)" }
            }
        }

        # System Health & HUD bar gostergeleri
        if ($sync.WPFKaanHudDnsText) {
            $sync.WPFKaanHudDnsText.Text = switch ([string]$s.DohConfigured) {
                '3' { "NextDNS: Aktif (Policy 3, sizintisiz)" }
                '2' { "NextDNS: Aktif (Policy 2, fallback acik)" }
                default { "NextDNS: Yapilandirilmamis" }
            }
        }
        if ($sync.ScoreText) {
            $sync.ScoreText.Text = "Score: $($s.Score)/100"
        }
        if ($sync.PingText) {
            $pingVal = if ($null -ne $s.PingNextDns) { "$($s.PingNextDns) ms" } elseif ($null -ne $s.PingCloudflare) { "$($s.PingCloudflare) ms" } else { "-- ms" }
            $sync.PingText.Text = "Ping: $pingVal"
        }
    }.GetNewClosure())

    return $true
}

function Update-KaanLiveTelemetry {
    <#
    .SYNOPSIS
        CrysisConfig sekmesindeki canli gostergeleri arka planda gunceller.
    .DESCRIPTION
        Kural 2 (Sifir Donma) geregi tum olcum RunspacePool icinde yapilir;
        arayuze yalnizca Update-KaanUiDispatch uzerinden yazilir.

        NOT: Invoke-WPFRunspace manuel runspace kullandigi icin $using: CALISMAZ.
        Bu yuzden is, adlandirilmis fonksiyonlar (Get-KaanTelemetrySnapshot /
        Write-KaanTelemetryReport) uzerinden yurutulur - ikisi de adinda 'Kaan'
        gectigi icin runspace havuzuna otomatik yuklenir.
    #>
    [CmdletBinding()]
    param(
        [switch]$Synchronous
    )

    if ($Synchronous -or -not (Get-Command Invoke-WPFRunspace -ErrorAction SilentlyContinue)) {
        $snapshot = Get-KaanTelemetrySnapshot
        if ($null -ne $sync) { $sync.KaanLastSnapshot = $snapshot }
        Write-KaanTelemetryReport -Snapshot $snapshot | Out-Null
        Update-KaanTelemetryUi -Snapshot $snapshot | Out-Null
        return $true
    }

    # Bir olcum ~4-5 sn surer (3 hedefe 4'er ICMP). Zamanlayici bu sirada tekrar
    # tetiklerse olcumler ust uste biner; bayrak bunu engeller.
    if ($sync.KaanTelemetryBusy -eq $true) {
        Write-KaanUiLog -Level "DEBUG" -Component "Telemetry" -Message "Onceki olcum surerken yeni istek atlandi."
        return $true
    }
    $sync.KaanTelemetryBusy = $true

    # Invoke-WPFRunspace declares only ScriptBlock/ArgumentList/ParameterList. The previous
    # '-OperationName' failed to bind on every call, so no measurement ever started, and since
    # the busy flag was already set, every later request was skipped as "still measuring".
    try {
        Invoke-WPFRunspace -ScriptBlock {
            try {
                $snapshot = Get-KaanTelemetrySnapshot
                $sync.KaanLastSnapshot = $snapshot
                Write-KaanTelemetryReport -Snapshot $snapshot | Out-Null
                Update-KaanTelemetryUi -Snapshot $snapshot | Out-Null
            } finally {
                $sync.KaanTelemetryBusy = $false
            }
        } | Out-Null
    } catch {
        # The worker never started, so its finally will not release the flag
        $sync.KaanTelemetryBusy = $false
        Write-KaanUiLog -Level "WARN" -Component "Telemetry" -Message "Canli telemetri olcumu baslatilamadi: $($_.Exception.Message)"
        return $false
    }

    return $true
}
