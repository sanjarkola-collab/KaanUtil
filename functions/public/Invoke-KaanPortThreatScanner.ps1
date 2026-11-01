<#
.SYNOPSIS
    KaanUtil Derin Ag Tehdit Istihbarati & Supheli Port Taramasi (supheint)
.DESCRIPTION
    Tum aktif TCP ve UDP dinleyicilerini tarar, bilinen RAT/Trojan/Backdoor portlarini,
    disa acik riskli yonetim portlarini ve supheli dizinlerden dinleyen surecleri raporlar.
#>
function Invoke-KaanPortThreatScanner {
    [CmdletBinding()]
    param(
        [Parameter()]
        [switch]$All
    )

    Write-KaanUiLog "Derin Ag Tehdit ve Port Taramasi (supheint) baslatiliyor..." -Level "INFO" -Component "Security"
    
    $bilinenTehditPortlari = @{
        1337  = "Elite / DarkComet RAT Backdoor"
        31337 = "Back Orifice Trojan"
        4444  = "Metasploit Meterpreter / Reverse Shell"
        5555  = "ADB Exploitation / Trojan Backdoor"
        6666  = "IRC Botnet / DarkIRC"
        6667  = "IRC C2 Botnet Server"
        7001  = "WebLogic RCE Exploit Port"
        7777  = "Tencent Backdoor / Trojan"
        8888  = "HTTP C2 Web Shell Backdoor"
        9001  = "Tor / Cobalt Strike Reverse Listener"
        9999  = "Abyss / Urchin RAT Backdoor"
        12345 = "NetBus Trojan Backdoor"
        2323  = "Mirai Botnet Telnet Variant"
        4443  = "Cobalt Strike / SSL C2 Listener"
        8443  = "Supheli Harici SSL Dinleyicisi"
        1080  = "SOCKS Proxy / Pivoting Backdoor"
    }

    $riskliYonetimPortlari = @{
        21   = "FTP (Sifresiz Duz Metin Protokol)"
        23   = "Telnet (Guvenliksiz Duz Metin Terminal)"
        69   = "TFTP (Sifresiz Dosya Transferi)"
        135  = "MS RPC Endpoint Mapper (Aga Acik)"
        137  = "NetBIOS Name Service"
        138  = "NetBIOS Datagram Service"
        139  = "NetBIOS Session Service"
        445  = "SMB (EternalBlue / Dosya Paylasimi Riski)"
        3389 = "RDP (Uzak Masaustu - Aga Acik Dinleme)"
        5900 = "VNC (Sifresiz Uzak Masaustu)"
    }

    $guvenliDevPortlari = @(3000, 3306, 4200, 5000, 5173, 5432, 6379, 8000, 8080, 11434, 1234, 27017)

    $procCache = @{}
    Get-Process -ErrorAction SilentlyContinue | ForEach-Object {
        $procCache[$_.Id] = [PSCustomObject]@{ Name = $_.ProcessName; Path = $_.Path }
    }

    $tehditSayac = 0
    $bulgular = [System.Collections.Generic.List[object]]::new()

    $tcpConns = Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue
    $udpConns = Get-NetUDPEndpoint -ErrorAction SilentlyContinue

    $tumPortlar = [System.Collections.Generic.List[object]]::new()
    if ($tcpConns) {
        foreach ($t in $tcpConns) {
            $tumPortlar.Add([PSCustomObject]@{ Protokol = "TCP"; LocalAddr = $t.LocalAddress; Port = [int]$t.LocalPort; PID = [int]$t.OwningProcess })
        }
    }
    if ($udpConns) {
        foreach ($u in $udpConns) {
            $tumPortlar.Add([PSCustomObject]@{ Protokol = "UDP"; LocalAddr = $u.LocalAddress; Port = [int]$u.LocalPort; PID = [int]$u.OwningProcess })
        }
    }

    $riskyDirRx = [regex]::new("temp|downloads|appdata\\local\\temp", 'IgnoreCase, CultureInvariant')

    foreach ($p in $tumPortlar) {
        $port = $p.Port
        $pInfo = $procCache[$p.PID]
        $pName = if ($pInfo) { $pInfo.Name } else { "PID: " + $p.PID }
        $pPath = if ($pInfo) { $pInfo.Path } else { "" }

        $risk = "NORMAL"
        $sebep = ""

        if ($bilinenTehditPortlari.ContainsKey($port)) {
            $risk = "KRITIK"
            $sebep = $bilinenTehditPortlari[$port]
            $tehditSayac++
        } elseif ($p.LocalAddr -notin @('127.0.0.1', '::1') -and $riskliYonetimPortlari.ContainsKey($port)) {
            $risk = "YUKSEK"
            $sebep = ("Disa Acik: " + $riskliYonetimPortlari[$port])
            $tehditSayac++
        } elseif ($pPath -and $riskyDirRx.IsMatch($pPath)) {
            $risk = "YUKSEK"
            $sebep = "Gecici (%TEMP%/Downloads) dizinden dinleme yapiyor!"
            $tehditSayac++
        } elseif ($port -in $guvenliDevPortlari) {
            $risk = "DEV/GUVENLI"
            $sebep = "Bilinen Gelistirici / AI Servis Portu"
        }

        if ($risk -ne "NORMAL" -or $All) {
            $bulgular.Add([PSCustomObject]@{
                Port        = ("{0}/{1}" -f $port, $p.Protokol)
                YerelAdres  = $p.LocalAddr
                Surec       = ("{0} ({1})" -f $pName, $p.PID)
                Risk        = $risk
                TehditBilgi = $sebep
            })
        }
    }

    # Pencere bulgu listesini gostermez; riskli portlar tek tek yazilmazsa kullanici yalniz
    # sayiyi gorur. Normal ve gelistirici portlari (-All ile gelenler) gunlugu doldurmasin.
    foreach ($bulgu in $bulgular) {
        if ($bulgu.Risk -eq "KRITIK" -or $bulgu.Risk -eq "YUKSEK") {
            Write-KaanUiLog ("[{0}] {1} {2} - {3}: {4}" -f $bulgu.Risk, $bulgu.Port, $bulgu.YerelAdres, $bulgu.Surec, $bulgu.TehditBilgi) -Level "WARN" -Component "Security"
        }
    }
    Write-KaanUiLog ("Port Taramasi Tamamlandi. Riskli Port Sayisi: {0}" -f $tehditSayac) -Level $(if ($tehditSayac -gt 0) { "WARN" } else { "INFO" }) -Component "Security"
    return [PSCustomObject]@{
        TehditSayisi = $tehditSayac
        Bulgular     = $bulgular
    }
}
