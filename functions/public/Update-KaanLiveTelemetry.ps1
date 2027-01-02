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
        DpiService  = $null; DpiProfile = $null; VpnGuardTask = $null
        Score = 0; ScoreMax = 100; Errors = $errors
    }

    $snap.SecureBoot = Invoke-KaanProbe 'SecureBoot' { [bool](Confirm-SecureBootUEFI -ErrorAction Stop) }

    $snap.Tpm = Invoke-KaanProbe 'TPM' {
        $tpm = Get-Tpm -ErrorAction Stop
        [bool]($tpm.TpmPresent -and $tpm.TpmReady)
    }

    # VBS / HVCI / Credential Guard: kayit defteri POLITIKASI degil, CALISMA durumu.
    $dg = Invoke-KaanProbe 'DeviceGuard' {
        Get-KaanCachedCimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName 'Win32_DeviceGuard' -ErrorAction Stop | Select-Object -First 1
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
            @(Get-KaanMsiDeviceList -ShowAll:$false | Where-Object { $_.MSI -eq 'Enabled' }).Count
        } else { $null }
    }

    # Get-KaanCpuParkingStatus reports ParkingDisabled and the raw CpMinCores. There is no
    # MinCoresPercent property: reading it gave $null -eq 100, so parking always showed as on
    # and cost the score points on a machine where it was off. A value that could not be read
    # stays unmeasured instead.
    $snap.CoreParking = Invoke-KaanProbe 'CoreParking' {
        if (Get-Command Get-KaanCpuParkingStatus -ErrorAction SilentlyContinue) {
            $status = Get-KaanCpuParkingStatus
            if ($null -eq $status -or $null -eq $status.CpMinCores) { $null } else { [bool]$status.ParkingDisabled }
        } else { $null }
    }

    # The DoH policy Set-KaanNextDnsDoH writes (2 = allow, 3 = require). Only Dnscache\EnableAutoDoh
    # was read before, which the DoH entries never write, so they always showed as not configured;
    # it stays as the fallback for machines the standalone CrysisDaye.ps1 configured.
    $snap.DohConfigured = Invoke-KaanProbe 'DoH' {
        $policy = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient' `
                                   -Name 'DoHPolicy' -ErrorAction SilentlyContinue
        if ($null -ne $policy -and $null -ne $policy.DoHPolicy) { [int]$policy.DoHPolicy }
        else {
            $legacy = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters' `
                                       -Name 'EnableAutoDoh' -ErrorAction SilentlyContinue
            if ($null -ne $legacy -and $null -ne $legacy.EnableAutoDoh) { [int]$legacy.EnableAutoDoh } else { $null }
        }
    }

    $snap.DpiService = Invoke-KaanProbe 'DpiService' {
        $zapSvc = Get-Service -Name 'ZapretDPI_KaanSuite' -ErrorAction SilentlyContinue
        if ($zapSvc -and $zapSvc.Status -eq 'Running') { return 'Zapret:Running' }
        $name = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi -and $sync.configs.goodbyedpi.Service) {
            [string]$sync.configs.goodbyedpi.Service.name
        } else { 'GoodbyeDPI_KaanSuite' }
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($svc) { [string]$svc.Status } else { 'YOK' }
    }

    # The profile Install-KaanGoodbyeDpi recorded, so the window says which one is in use
    $snap.DpiProfile = Invoke-KaanProbe 'DpiProfile' {
        if ($snap.DpiService -eq 'Zapret:Running') {
            $zDir = if ($null -ne $sync -and $sync.configs -and $sync.configs.zapret -and $sync.configs.zapret.Service -and $sync.configs.zapret.Service.installDir) {
                [string]$sync.configs.zapret.Service.installDir
            } else { "$env:ProgramData\KaanToolbox\Zapret" }
            $zStatePath = Join-Path $zDir 'kaan-zapret-state.json'
            if (Test-Path -LiteralPath $zStatePath -PathType Leaf) {
                $zState = Get-Content -LiteralPath $zStatePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
                if (-not [string]::IsNullOrWhiteSpace([string]$zState.Profile)) { return [string]$zState.Profile }
            }
            return $null
        }
        if ($snap.DpiService -ne 'Running' -and $snap.DpiService -ne 'Stopped') { return $null }
        $installDir = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi -and $sync.configs.goodbyedpi.Service -and $sync.configs.goodbyedpi.Service.installDir) {
            [string]$sync.configs.goodbyedpi.Service.installDir
        } else { "$env:ProgramData\KaanToolbox\GoodbyeDPI" }
        $statePath = Join-Path $installDir 'kaan-dpi-state.json'
        if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) { return $null }
        $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace([string]$state.Profile)) { $null } else { [string]$state.Profile }
    }

    $snap.VpnGuardTask = Invoke-KaanProbe 'VpnGuard' {
        # The name the guard is registered under lives in config/goodbyedpi.json
        $taskName = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi -and $sync.configs.goodbyedpi.VpnGuard -and $sync.configs.goodbyedpi.VpnGuard.taskName) {
            [string]$sync.configs.goodbyedpi.VpnGuard.taskName
        } else { 'KaanUtil_VpnGuard' }
        [bool](Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue)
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
        HICBIRI XAML'de kalmadi; her yazma bir varlik korumasina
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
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
    $profileNote = if ($s.DpiProfile) { " (profil: $($s.DpiProfile))" } else { "" }
    $dpiText = switch ([string]$s.DpiService) {
        'Zapret:Running' { "Zapret (winws) aktif$profileNote" }
        'Running'        { "WinDivert surucusu aktif$profileNote" }
        'Stopped'        { "servis kurulu, durduruldu$profileNote" }
        'YOK'            { "servis kurulu degil" }
        default          { "servis: $($s.DpiService)" }
    }
    $guardText = if ($null -eq $s.VpnGuardTask) { "durum okunamadi" }
                 elseif ($s.VpnGuardTask)       { "gorev kayitli" }
                 else                           { "gorev yok" }
    Write-KaanUiLog -Level "INFO" -Component "Telemetry" -Message (
        "DNS/DPI: DoH {0} | DPI {1} | VPN Guard {2}" -f $dnsText, $dpiText, $guardText)

    if ($s.Errors.Count -gt 0) {
        Write-KaanUiLog -Level "WARN" -Component "Telemetry" -Message (
            "{0} kalem olculemedi (yonetici yetkisi gerekebilir): {1}" -f $s.Errors.Count, ($s.Errors -join '; '))
    }

    # VPN Guard anahtari XAML'de degil, crysisconfig.json'dan uretilir; gercek zamanlanmis
    # gorev durumuyla esitlenir. Deger -Parameters ile tasinir: arka plandan gonderilen bir
    # GetNewClosure blogu komut aramasini kopyalanmis bir kapsama baglardi.
    if ($null -ne $s.VpnGuardTask) {
        Invoke-WPFUIThread -Async -Parameters @{ GuardActive = [bool]$s.VpnGuardTask } -ScriptBlock {
            param($GuardActive)
            # Tip yerine ozellik varligina bakilir; WPF derlemeleri yuklu olmayan
            # baglamlarda [ToggleButton] tipi cozumlenemez ve dal duserdi.
            $guardToggle = $sync.WPFKaanVpnGuardToggle
            if ($null -ne $guardToggle -and $null -ne $guardToggle.PSObject.Properties['IsChecked'] -and ($guardToggle.IsChecked -eq $true) -ne $GuardActive) {
                $prevImport = $sync.ImportInProgress
                $sync.ImportInProgress = $true
                try {
                    $guardToggle.IsChecked = $GuardActive
                } finally {
                    $sync.ImportInProgress = $prevImport
                }
            }
        }
    }

    return $true
}


function Update-KaanTelemetryUi {
    <#
    .SYNOPSIS
        Telemetri anlik goruntusunu CrysisConfig basligindaki skor kutusuna ve ozet satirina yazar.
    .DESCRIPTION
        Hedefler xaml/inputXML.xaml'de CrysisConfig basliginda STATIK tanimlidir:
        WPFKaanScoreValue (skor), WPFKaanScoreCaption (skorun neye dayandigi) ve
        WPFKaanTelemetrySummary (cihaz, ag ve DNS/DPI ozeti).

        Eski surum XAML'de hic olmayan 20 kontrole (WPFKaanBadge*, WPFKaanPing*, ScoreText,
        PingText, ...) yaziyordu; her yazma korumaya takilip dusuyor, olcum hicbir yere
        ulasmiyordu.

        Metinler burada, cagiranin ipliginde hazirlanir; arayuz ipligine yalniz uc dize
        -Parameters ile gider. Pencere yoksa (-Preset / -Config) Invoke-WPFUIThread hicbir sey
        yapmaz. Arka plan runspace'inden cagrilir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]$Snapshot
    )

    $s = $Snapshot
    $fmt = { param($v) if ($null -eq $v) { "--" } else { [string]$v } }

    $isOffline = ($null -eq $s.PingGateway -and $null -eq $s.PingCloudflare -and $null -eq $s.PingNextDns)
    $networkText = if ($isOffline) {
        "Ag: baglanti yok"
    } else {
        "Ag: gecit $(& $fmt $s.PingGateway) ms, Cloudflare $(& $fmt $s.PingCloudflare) ms, jitter $(& $fmt $s.Jitter) ms"
    }
    $dnsText = switch ([string]$s.DohConfigured) {
        '3'     { "DoH siki" }
        '2'     { "DoH standart" }
        default { "DoH yok" }
    }
    $profileNote = if ($s.DpiProfile) { " ($($s.DpiProfile))" } else { "" }
    $dpiText = switch ([string]$s.DpiService) {
        'Zapret:Running' { "Zapret (winws) calisiyor$profileNote" }
        'Running'        { "GoodbyeDPI calisiyor$profileNote" }
        'Stopped'        { "GoodbyeDPI durdu$profileNote" }
        'YOK'            { "DPI servisi kurulu degil" }
        default          { "DPI: --" }
    }
    $summaryText = "$networkText | $dnsText | $dpiText | olcum $((Get-Date).ToString('HH:mm', [System.Globalization.CultureInfo]::InvariantCulture))"
    if ($null -ne $s.Errors -and $s.Errors.Count -gt 0) {
        $summaryText += " ($($s.Errors.Count) kalem olculemedi)"
    }

    Invoke-WPFUIThread -Async -Parameters @{
        SummaryText = $summaryText
    } -ScriptBlock {
        param($SummaryText)

        if ($null -ne $sync["WPFKaanTelemetrySummary"]) { $sync["WPFKaanTelemetrySummary"].Text = $SummaryText }
    }

    return $true
}

function Update-KaanLiveTelemetry {
    <#
    .SYNOPSIS
        CrysisConfig sekmesindeki canli gostergeleri arka planda gunceller.
    .DESCRIPTION
        Kural 2 (Sifir Donma) geregi tum olcum RunspacePool icinde yapilir;
        arayuze yalnizca Invoke-WPFUIThread -Async -Parameters uzerinden yazilir.

        NOT: Invoke-WPFRunspace manuel runspace kullandigi icin $using: CALISMAZ.
        Bu yuzden is, adlandirilmis fonksiyonlar (Get-KaanTelemetrySnapshot /
        Write-KaanTelemetryReport) uzerinden yurutulur - ikisi de adinda 'Kaan'
        gectigi icin runspace havuzuna otomatik yuklenir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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
    if ($null -ne $sync -and $sync.KaanTelemetryBusy -eq $true) {
        Write-KaanUiLog -Level "DEBUG" -Component "Telemetry" -Message "Onceki olcum surerken yeni istek atlandi."
        return $true
    }
    if ($null -ne $sync) { $sync.KaanTelemetryBusy = $true }

    # Invoke-WPFRunspace declares only ScriptBlock/ArgumentList/ParameterList. The previous
    # '-OperationName' failed to bind on every call, so no measurement ever started, and since
    # the busy flag was already set, every later request was skipped as "still measuring".
    try {
        $handle = Invoke-WPFRunspace -ScriptBlock {
            $prevCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
            $prevUiCulture = [System.Threading.Thread]::CurrentThread.CurrentUICulture
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
            try {
                $snapshot = Get-KaanTelemetrySnapshot
                if ($null -ne $sync) { $sync.KaanLastSnapshot = $snapshot }
                Write-KaanTelemetryReport -Snapshot $snapshot | Out-Null
                Update-KaanTelemetryUi -Snapshot $snapshot | Out-Null
            } finally {
                if ($null -ne $sync) { $sync.KaanTelemetryBusy = $false }
                try { [System.Threading.Thread]::CurrentThread.CurrentCulture = $prevCulture } catch { $null = $_ }
                try { [System.Threading.Thread]::CurrentThread.CurrentUICulture = $prevUiCulture } catch { $null = $_ }
            }
        }
        if ($null -eq $handle -and $null -ne $sync) {
            $sync.KaanTelemetryBusy = $false
        }
    } catch {
        # The worker never started, so its finally will not release the flag
        if ($null -ne $sync) { $sync.KaanTelemetryBusy = $false }
        Write-KaanUiLog -Level "WARN" -Component "Telemetry" -Message "Canli telemetri olcumu baslatilamadi: $($_.Exception.Message)"
        return $false
    }

    return $true
}
