function Test-KaanHealthCheck {
    <#
    .SYNOPSIS
        SALT OKUNUR canli teshis: DNS/DoH, VPN uyumu, DPI surucu cakismasi, tunel kalintilari ve loopback.
    .DESCRIPTION
        Hicbir kontrol sistemde DEGISIKLIK YAPMAZ ve yonetici GEREKTIRMEZ.
        Bu bilinclidir: kullanici "bir sey bozuldu mu?" diye bakarken yeniden
        sertlestirme yapmak zorunda kalmamalidir.

        Denetlenenler:
          1. DoHPolicy degeri ve VPN ile UYUMU
             DoHPolicy=3 (No-Leak) duz metin UDP/53'u kapatir. Proton gibi
             WireGuard tabanli VPN'ler tunel DNS'ini duz metin olarak surer;
             tunel ACIKKEN 3 degeri ad cozumlemesini tamamen durdurur.
             Bu yuzden tunel varken 3 bir ARIZADIR, 2 dogru degerdir.
          2. NextDNS canli dogrulama (test.nextdns.io)
             Registry'ye DoH sablonu YAZILMIS olmasi, isletim sisteminin onu
             KULLANDIGI anlamina GELMEZ. Bu kontrol sorgunun gercekten sifreli
             gidip gitmedigini olcer. Ag yoksa SKIP'tir, FAIL degil.
          3. WinDivert / tunel surucu cakismasi
             GoodbyeDPI ve Zapret WinDivert ile paket yakalar; ayni anda calisan
             bir WireGuard tuneli ile WFP katmaninda cakisabilir.
          4. Tunel kartlarinda KALINTI statik DNS
             wintun/wgproton/TAP kartlarina statik DNS enjekte edilmisse VPN
             kapandiktan sonra cozumleme kirilir. Tunel kartlari DNS'ini
             tunelden almalidir.
          5. localhost / loopback cozumlemesi
             hosts dosyasi kurcalanmis veya DNS ilkesi asiri sikilastirilmissa
             127.0.0.1 cozumlemesi bozulur ve yerel gelistirme sunuculari calismaz.

        CIKIS KODU: Fonksiyon bir SONUC NESNESI doner (FailCount dahil).
        -SetExitCode verilirse $global:LASTEXITCODE, FAIL sayisina esitlenir;
        boylece betikten cagrildiginda CI/otomasyon karar verebilir.
    .PARAMETER SetExitCode
        $global:LASTEXITCODE degerini FAIL sayisina esitler.
    .PARAMETER SkipOnline
        Ag gerektiren kontrolleri (NextDNS canli dogrulama) atlar.
    .OUTPUTS
        [pscustomobject] Results, PassCount, FailCount, WarnCount, SkipCount
    #>
    [CmdletBinding()]
    param(
        [switch]$SetExitCode,
        [switch]$SkipOnline
    )

    $results = [System.Collections.Generic.List[object]]::new()

    function New-KaanHealthResult {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param(
            [Parameter(Mandatory)][string]$Name,
            [Parameter(Mandatory)][ValidateSet('PASS', 'FAIL', 'WARN', 'SKIP')][string]$Status,
            [string]$Summary = '',
            [string]$Evidence = '',
            [string]$Remedy = ''
        )
        [pscustomobject]@{ Name = $Name; Status = $Status; Summary = $Summary; Evidence = $Evidence; Remedy = $Remedy }
    }

    # Tunel/VPN kartlarini tanimlayan desenler (Register-KaanVpnGuard ile ayni sozlesme).
    $rxTunnel = [regex]::new('WireGuard|OpenVPN|TAP-Windows|Wintun|wgproton|ProtonVPN|Mullvad|Cisco AnyConnect', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

    $tunnelAdapters = @()
    try {
        $tunnelAdapters = @(Get-NetAdapter -ErrorAction Stop | Where-Object {
            $a = $_
            $a.Status -eq 'Up' -and ($rxTunnel.IsMatch([string]$a.InterfaceDescription) -or $rxTunnel.IsMatch([string]$a.Name))
        })
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "HealthCheck" -Message "Ag kartlari listelenemedi: $($_.Exception.Message)"
    }
    $vpnUp = ($tunnelAdapters.Count -gt 0)

    # =========================================================================
    # 1. DoHPolicy ve VPN uyumu
    # =========================================================================
    $dohPolicy = $null
    try {
        $dohPolicy = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "DoHPolicy" -ErrorAction SilentlyContinue).DoHPolicy
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "HealthCheck" -Message "DoHPolicy okunamadi: $($_.Exception.Message)"
    }

    if ($null -eq $dohPolicy) {
        $results.Add((New-KaanHealthResult -Name 'DoHPolicy tanimli' -Status 'WARN' `
            -Summary 'DoHPolicy ilkesi tanimli degil; sifreli DNS zorunlu kilinmamis.' `
            -Evidence 'DoHPolicy = (yok)' `
            -Remedy 'DNS menusunden bir DoH saglayicisi uygulayin.'))
    } elseif ([int]$dohPolicy -eq 3 -and $vpnUp) {
        $results.Add((New-KaanHealthResult -Name 'DoHPolicy VPN ile uyumlu' -Status 'FAIL' `
            -Summary 'DoHPolicy=3 (No-Leak) ve AKTIF bir VPN tuneli birlikte: ad cozumlemesi kirilabilir.' `
            -Evidence "DoHPolicy=3, acik tunel: $(($tunnelAdapters | ForEach-Object { $_.Name }) -join ', ')" `
            -Remedy 'DoHPolicy 2 yapilmali. Invoke-KaanLegacyCleanup bunu otomatik duzeltir.'))
    } elseif ([int]$dohPolicy -eq 3) {
        $results.Add((New-KaanHealthResult -Name 'DoHPolicy VPN ile uyumlu' -Status 'WARN' `
            -Summary 'DoHPolicy=3 (No-Leak) etkin. VPN baglaninca ad cozumlemesi durabilir.' `
            -Evidence 'DoHPolicy=3, acik tunel yok' `
            -Remedy 'VPN kullaniyorsaniz Invoke-KaanLegacyCleanup ile 2 degerine cekin.'))
    } else {
        $results.Add((New-KaanHealthResult -Name 'DoHPolicy VPN ile uyumlu' -Status 'PASS' `
            -Summary "DoHPolicy=$dohPolicy; VPN tunelleriyle uyumlu." `
            -Evidence "DoHPolicy=$dohPolicy, acik tunel: $($tunnelAdapters.Count)"))
    }

    # =========================================================================
    # 2. NextDNS canli dogrulama (ag gerektirir)
    # =========================================================================
    $isOffline = ($null -ne $sync -and $sync.Offline -eq $true)
    if ($SkipOnline -or $isOffline) {
        $skipReason = if ($SkipOnline) { '-SkipOnline verildi; cevrimici kontrol atlandi.' } else { 'Cevrimdisi kip ($sync.Offline); cevrimici DNS dogrulama atlandi.' }
        $results.Add((New-KaanHealthResult -Name 'DNS sifreleme canli dogrulama' -Status 'SKIP' `
            -Summary $skipReason))
    } else {
        # Rastgele alt alan adi: ONBELLEKLENMEMIS taze bir cozumleme zorlar.
        $alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789'
        $random = -join (1..20 | ForEach-Object { $alphabet[(Get-Random -Minimum 0 -Maximum $alphabet.Length)] })
        $probe = $null
        $probeError = ''
        try {
            $probe = Invoke-RestMethod -Uri "https://$random.test.nextdns.io/" -TimeoutSec 10 -UseBasicParsing -ErrorAction Stop
        } catch { $probeError = $_.Exception.Message }

        if ($null -eq $probe) {
            # Ag yoksa bu bir sertlestirme ARIZASI DEGILDIR; SKIP dogru siniflandirmadir.
            $results.Add((New-KaanHealthResult -Name 'DNS sifreleme canli dogrulama' -Status 'SKIP' `
                -Summary 'Dogrulama uc noktasina ulasilamadi; canli DNS olcumu yapilamadi.' `
                -Evidence $probeError `
                -Remedy 'Ag baglantisini kontrol edin.'))
        } else {
            # Alan adlari saglayici tarafinda degisebilir; savunmali okunur.
            $protocol = ''
            foreach ($field in @('protocol', 'Protocol')) {
                if ($probe.PSObject.Properties[$field]) { $protocol = [string]$probe.$field; break }
            }
            # Registry'de DoH sablonu OLMASI, OS'un onu KULLANDIGINI kanitlamaz.
            # CultureInvariant: tr-TR'de 'quic' -match 'QUIC' False doner (I/ı).
            $encrypted = [System.Text.RegularExpressions.Regex]::IsMatch($protocol, 'DOH|DOT|DOQ|HTTPS|TLS|QUIC', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $results.Add((New-KaanHealthResult -Name 'DNS sifreleme canli dogrulama' `
                -Status $(if ($encrypted) { 'PASS' } else { 'FAIL' }) `
                -Summary $(if ($encrypted) { "DNS trafigi sifreli: $protocol" } else { 'DNS duz metin (UDP/53) gidiyor; sifreleme DOGRULANAMADI.' }) `
                -Evidence "protocol=$protocol" `
                -Remedy 'DNS menusunden DoH saglayicisini yeniden uygulayin. Windows 10''da yerli DoH istemcisi YOKTUR; ayar yazilir ama etkisiz kalir.'))
        }
    }

    # =========================================================================
    # 3. WinDivert (GoodbyeDPI / Zapret) ile tunel surucu cakismasi
    # =========================================================================
    $dpiRunning = @()
    foreach ($svcName in @('GoodbyeDPI', 'WinDivert', 'WinDivert14', 'zapret', 'winws')) {
        try {
            $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
            if ($svc -and $svc.Status -eq 'Running') { $dpiRunning += $svcName }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "HealthCheck" -Message "Servis sorgulanamadi ($svcName): $($_.Exception.Message)"
        }
    }

    if ($dpiRunning.Count -gt 0 -and $vpnUp) {
        $results.Add((New-KaanHealthResult -Name 'DPI surucusu / VPN tuneli cakismasi' -Status 'WARN' `
            -Summary 'WinDivert tabanli DPI motoru ve VPN tuneli AYNI ANDA calisiyor; WFP katmaninda cakisabilir.' `
            -Evidence "calisan: $($dpiRunning -join ', ')  |  tunel: $(($tunnelAdapters | ForEach-Object { $_.Name }) -join ', ')" `
            -Remedy 'VPN kullanirken DPI motorunu durdurun (DNS menusu > GoodbyeDPI durdur) veya VPN Guard''i etkinlestirin.'))
    } elseif ($dpiRunning.Count -gt 0) {
        $results.Add((New-KaanHealthResult -Name 'DPI surucusu / VPN tuneli cakismasi' -Status 'PASS' `
            -Summary 'DPI motoru calisiyor, acik VPN tuneli yok; cakisma riski yok.' `
            -Evidence "calisan: $($dpiRunning -join ', ')"))
    } else {
        $results.Add((New-KaanHealthResult -Name 'DPI surucusu / VPN tuneli cakismasi' -Status 'PASS' `
            -Summary 'Calisan WinDivert tabanli DPI servisi yok.' -Evidence 'servis yok'))
    }

    # =========================================================================
    # 4. Tunel kartlarinda KALINTI statik DNS
    # =========================================================================
    if ($tunnelAdapters.Count -eq 0) {
        $results.Add((New-KaanHealthResult -Name 'Tunel kartlarinda kalinti DNS' -Status 'SKIP' `
            -Summary 'Acik tunel karti yok.'))
    } else {
        $polluted = @()
        foreach ($adapter in $tunnelAdapters) {
            try {
                $dns = Get-DnsClientServerAddress -InterfaceIndex $adapter.ifIndex -AddressFamily IPv4 -ErrorAction Stop
                $servers = @($dns.ServerAddresses | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                if ($servers.Count -gt 0) { $polluted += "$($adapter.Name)=$($servers -join ',')" }
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "HealthCheck" -Message "Tunel DNS okunamadi ($($adapter.Name)): $($_.Exception.Message)"
            }
        }
        if ($polluted.Count -gt 0) {
            $results.Add((New-KaanHealthResult -Name 'Tunel kartlarinda kalinti DNS' -Status 'WARN' `
                -Summary 'Tunel kartina STATIK DNS enjekte edilmis; VPN kapaninca cozumleme kirilabilir.' `
                -Evidence ($polluted -join '  |  ') `
                -Remedy 'Invoke-KaanLegacyCleanup tunel kartlarindaki statik DNS''i temizler.'))
        } else {
            $results.Add((New-KaanHealthResult -Name 'Tunel kartlarinda kalinti DNS' -Status 'PASS' `
                -Summary 'Tunel kartlari DNS''ini tunelden aliyor; statik enjeksiyon yok.' `
                -Evidence "denetlenen tunel: $($tunnelAdapters.Count)"))
        }
    }

    # =========================================================================
    # 5. localhost / loopback cozumlemesi
    # =========================================================================
    $loopbackOk = $false
    $loopbackEvidence = ''
    try {
        $addresses = @([System.Net.Dns]::GetHostAddresses('localhost') | ForEach-Object { $_.IPAddressToString })
        $loopbackEvidence = ($addresses -join ', ')
        $loopbackOk = (@($addresses | Where-Object { $_ -eq '127.0.0.1' -or $_ -eq '::1' }).Count -gt 0)
    } catch {
        $loopbackEvidence = $_.Exception.Message
    }
    $results.Add((New-KaanHealthResult -Name 'localhost cozumlemesi' `
        -Status $(if ($loopbackOk) { 'PASS' } else { 'FAIL' }) `
        -Summary $(if ($loopbackOk) { 'localhost dogru sekilde loopback adresine cozuluyor.' } else { 'localhost loopback adresine COZULMUYOR; yerel gelistirme sunuculari calismaz.' }) `
        -Evidence "localhost -> $loopbackEvidence" `
        -Remedy 'hosts dosyasini kontrol edin: %WINDIR%\System32\drivers\etc\hosts icinde "127.0.0.1 localhost" satiri bulunmali.'))

    # =========================================================================
    # 6. Gelistirici portlari icin guvenlik duvari izni
    # =========================================================================
    $devRuleName = 'KaanUtil_DevPorts_Allow'
    $devRule = $null
    try { $devRule = Get-NetFirewallRule -DisplayName $devRuleName -ErrorAction SilentlyContinue } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "HealthCheck" -Message "Guvenlik duvari kurali sorgulanamadi: $($_.Exception.Message)"
    }
    $results.Add((New-KaanHealthResult -Name 'Gelistirici portlari izin kurali' `
        -Status $(if ($devRule) { 'PASS' } else { 'WARN' }) `
        -Summary $(if ($devRule) { 'Gelistirici portlari icin izin kurali tanimli.' } else { 'Gelistirici portlari icin izin kurali YOK; yerel sunucular engellenebilir.' }) `
        -Evidence "kural: $devRuleName" `
        -Remedy 'Windows Defender Guvenlik Duvari kurallarini kontrol edin.'))

    # =========================================================================
    $passCount = @($results | Where-Object { $_.Status -eq 'PASS' }).Count
    $failCount = @($results | Where-Object { $_.Status -eq 'FAIL' }).Count
    $warnCount = @($results | Where-Object { $_.Status -eq 'WARN' }).Count
    $skipCount = @($results | Where-Object { $_.Status -eq 'SKIP' }).Count

    Write-KaanUiLog -Level $(if ($failCount -gt 0) { "WARN" } else { "SUCCESS" }) -Component "HealthCheck" `
        -Message "Teshis tamamlandi: $passCount PASS, $failCount FAIL, $warnCount WARN, $skipCount SKIP."

    if ($SetExitCode) { $global:LASTEXITCODE = $failCount }

    return [pscustomobject]@{
        Results    = $results.ToArray()
        PassCount  = $passCount
        FailCount  = $failCount
        WarnCount  = $warnCount
        SkipCount  = $skipCount
    }
}
