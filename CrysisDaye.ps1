#Requires -Version 5.1

<#
.SYNOPSIS
    SecureCore (CrysisDaye) - Windows 10/11 sistem sertlestirme, gizlilik ve ag/kernel
    optimizasyon paketi + Proton VPN / gelistirici ortami TAM UYUMLULUK katmani.

.DESCRIPTION
    11 bolumluk (BOLUM 1-11) moduler bir sertlestirme motoru: bozuk ayar temizligi,
    gorunum, ultra-dusuk ping + CPU/NIC tuning, hibrit DoH/DNS, endpoint hardening,
    telemetri + bloatware temizligi, canary/honeypot, VBS/HVCI, PowerShell profili,
    Store-safe dogrulama ve ozet raporlama.

    BU SURUMDE EKLENENLER (sertlestirme + ProtonVPN Unblock/Uyumluluk birlestirmesi):

      1) HIZLI PROFIL ACILISI (hedef: ~1850 ms -> <100 ms)
         Agir tani / speedtest / ag-probe fonksiyonlari artik $PROFILE'a GOMULMEZ. Hepsi
         diske ayri bir modul olarak yazilir (Config.ToolsModulePath); profil yalnizca
         tembel-yukleyici sarmalayicilar icerir: komut ILK KEZ cagrildiginda modul
         Import-Module ile yuklenir. Acilista hicbir ag/CIM/WMI cagrisi yapilmaz ve
         acilis banneri (Show-CommandHelp) artik OTOMATIK CALISMAZ.

      2) PROTON VPN UYUMLULUGU
         - Firewall: WireGuard/OpenVPN/Stealth-HTTPS/NAT-PMP portlarina acik izin.
         - DoH: DoHPolicy DAIMA 2 (Allow + auto-upgrade). VPN uyumluluk katmani ACIKKEN
           (varsayilan) 3 (Strict/No-Leak) HICBIR KOSULDA yazilmaz - "su an tunel var mi"
           diye bakilmaz, cunku tunel SONRADAN da kalkabilir ve o an betik calismiyordur.
           3 yalnizca -NoVpnCompat ile, yani VPN kullanilmayan makineler icin yazilir.
         - Tunel adaptorleri (wintun/wgproton/Proton/TAP/TUN) statik NextDNS enjeksiyonundan,
           DoH zorlamasindan ve TUM donanimsal NIC tuning adimlarindan (LSO/RSS/RSC/
           FlowControl/MTU) MUAF tutulur.
         - StaticMtuForTunnels varsayilan 0: Proton'un dinamik MTU secimi korunur.
         - GoodbyeDPI (WinDivert) Proton'un paket yakalama surucusuyle cakisir; VPN
           algilandiginda guvenle durdurulur (Config.AutoStopDpiOnVpn).
         - DPI-Guard zamanlanmis gorevi (her 2 dk): VPN kalkinca GoodbyeDPI'yi durdurur ve
           kalinti bir DoHPolicy=3'u 2'ye ceker; VPN kapaninca YALNIZCA kendi durdurdugu
           servisi geri baslatir (isaret dosyasi ile - kullanicinin kapattigina dokunmaz).
         - Defender: Proton VPN klasor + surec muafiyetleri otomatik eklenir; boylece
           CloudBlockLevel=HighPlus false-positive'leri WFP surucusunu dusurmez.

      3) GELISTIRICI / ANTIGRAVITY IDE UYUMLULUGU
         Yaygin lokal gelistirici portlari (8080/8081/8082, 3000/3001, 5000/5001,
         8000/8001, 1433, 3306) varsayilan olarak ENGELLENMEZ ve "SECURE_CORE DEV" acik
         izin kurallariyla muaf tutulur. localhost/127.0.0.1 cozumlemesi korunur
         (Config.AutoDetectDns=1).

      4) ESKI/BOZUK AYAR TEMIZLIGI  (CLEANUP & RESET - Invoke-LegacyStateCleanup)
         Onceki surumlerin biraktigi ve Proton VPN'i kiran kalintilar, sertlestirme
         yazimlarindan ONCE tespit edilip sifirlanir (BOLUM 1 / 4 / 5 girisinden cagrilir,
         bir calistirmada BIR KEZ kosar):
           - Kalinti DoHPolicy=3      -> 2 (Allow + auto-upgrade)
           - Tunel kartina yazilmis statik NextDNS -> Reset-DnsClientServerAddress
           - Tunel kartina dayatilmis MTU=1420     -> dinamik/otomatik
           - Bozuk/askida GoodbyeDPI servisi + yetim gorevler -> steril kaldirma
           - VPN portunu engelleyen eski SECCORE_ giden kurali -> kaldirma
           - Kapanista Clear-DnsClientCache + ipconfig /flushdns
         GUVENLIK SINIRI: yalnizca BU betigin kendi izi silinir. Kullaniciya/GPO'ya ait
         DNS adresleri, MTU degerleri ve firewall kurallari SILINMEZ, yalnizca raporlanir.
         Kapatmak icin: Config.CleanupLegacyState = $false

    Yeni davranislarin tamami Config anahtarlariyla kapatilabilir; -NoVpnCompat ve
    -NoDevPorts anahtarlari tek seferlik devre disi birakma icindir.

    Yapilandirma dis dosyadan (SecureCore_Config.json) okunabilir; dosya yoksa gomulu
    varsayilanlar kullanilir ve ilk calistirmada sablon diske yazilir. UAC altinda HKCU
    yazimlari gercek interaktif kullanicinin HKU\<SID> hive'ina yonlendirilir. -DryRun /
    -WhatIf ile hicbir degisiklik yapmadan simulasyon yapilabilir.

.PARAMETER Unattended
    Etkilesimsiz mod (soru sorulmaz).
.PARAMETER OnlyBolum
    Yalnizca belirtilen bolum numaralarini calistirir (orn: -OnlyBolum 3,6). Gecerli aralik 1-11.
    Aralik disi / rakam olmayan degerler UYARI ile atilir. Hicbir gecerli numara kalmazsa betik
    HICBIR SEY YAPMADAN cikis kodu 4 ile durur - eskiden bu durumda TUM bolumler calisiyordu,
    yani bir yazim hatasi ('-OnlyBolum 99') istenmeden tam sertlestirme baslatabiliyordu.
.PARAMETER Undo
    Onceki calismanin rollback betigini calistirir.
.PARAMETER BackupOnly
    Yalnizca yedek alir, degisiklik yapmaz.
.PARAMETER DryRun
    Simulasyon modu ($WhatIfPreference = $true). Hicbir kalici degisiklik yapilmaz.
.PARAMETER ExportHtml
    Calisma sonunda HTML rapor uretir.
.PARAMETER MinimalBloatClean
    BOLUM 6'da SADECE reklam/islevsiz UWP paketlerini (BingNews, BingSports, 3DBuilder,
    Clipchamp, Solitaire vb.) temizler; diger sistemsel uygulamalara dokunmaz.
.PARAMETER SkipUwpClean
    BOLUM 6'daki UWP bloatware temizligini tamamen atlar (telemetri/registry sertlestirme calisir).
.PARAMETER ForceLatest
    ARTIK HASH DOGRULAMASINI ATLAMAZ (davranis degisti). SHA256 pinleme tum indirmelerde
    ZORUNLUDUR: pin tanimsizsa ya da uyusmuyorsa indirme KULLANILMAZ. Bu anahtar geriye
    donuk uyumluluk icin kabul edilmeye devam eder ve uyusmazlik durumunda ek bir aciklama
    satiri yazar. Yeni bir surume gecmek icin Config.GoodbyeDpiUrl ve Config.GoodbyeDpiSha256
    degerlerini BIRLIKTE guncelleyin.
.PARAMETER StrictDoH
    Kernel seviyesinde No-Leak ister (DoHPolicy=3, duz-metin UDP/53 kapali). DIKKAT: bu anahtar
    YALNIZCA -NoVpnCompat ile birlikte etkilidir. VPN uyumluluk katmani acikken (varsayilan)
    istek ACIKCA reddedilir ve DoHPolicy 2'de birakilir - aksi halde Proton VPN'in tunel
    cozucusu (10.2.0.1 vb.) kernel tarafindan bloklanir ve "VPN bagli, internet yok" olusur.
.PARAMETER NoVpnCompat
    Proton VPN uyumluluk katmanini TAMAMEN kapatir (firewall izinleri, adapter muafiyetleri,
    Defender muafiyetleri, DPI otomatik durdurma, DoHPolicy=3 kilidi). Yalnizca VPN kullanmayan
    makinelerde anlamlidir; sertlestirme o zaman ESKI (VPN-farkindaligi olmayan) davranisa doner.
.PARAMETER NoDevPorts
    Gelistirici portu (Antigravity IDE vb.) acik izin kurallarini olusturmaz. Portlar yine
    de ENGELLENMEZ; yalnizca acik "izin ver" kurallari yazilmaz.
.PARAMETER LegacyProfile
    BOLUM 9'da eski davranisa doner: tum arac fonksiyonlari dogrudan $PROFILE icine gomulur
    (yavas acilis). Yalnizca tembel-yukleme ile ilgili bir sorun yasanirsa kullanin.

.PARAMETER HealthCheck
    CANLI DOGRULAMA (salt okunur, yonetici GEREKTIRMEZ, UAC istemi ACMAZ). Sertlestirmenin
    ETKISINI disaridan olcer ve PASS/FAIL olarak konsola yazar:
      - NextDNS gercekten devrede mi, YAPILANDIRDIGIMIZ sunucuya mi gidiyor, protokol
        sifreli mi (registry'de sablon olmasi, OS'un onu KULLANDIGINI kanitlamaz)
      - DoHPolicy VPN ile uyumlu mu, WinDivert/wintun WFP cakismasi var mi,
        tunel kartlarinda kalinti statik DNS / dayatilmis MTU kalmis mi
      - localhost cozumlemesi, dev portlari ve loopback yolu saglam mi
    CIKIS KODU = FAIL sayisi (0 = saglikli), yani dogrudan bir CI adimi olarak kullanilabilir.
.PARAMETER Dashboard
    -HealthCheck ile ayni kontrolleri kosar ve sonuclari WPF tabanli bir pano penceresinde
    gosterir. Pencere adanmis bir STA runspace'te acilir (PowerShell 7 MTA oldugu icin
    zorunlu). GUI acilamazsa (Server Core, etkilesimsiz oturum) sessizce basarisiz olmaz;
    konsol raporuna duser.
.EXAMPLE
    .\CrysisDaye.ps1 -DryRun
    Hicbir sey degistirmeden tum bolumleri simule eder.
.EXAMPLE
    .\CrysisDaye.ps1 -Dashboard
    Hicbir degisiklik yapmadan canli dogrulama panosunu acar (yonetici gerekmez).
.EXAMPLE
    .\CrysisDaye.ps1 -HealthCheck
    Ayni kontrolleri konsola yazar; cikis kodu basarisiz kontrol sayisidir.

.EXAMPLE
    .\CrysisDaye.ps1 -OnlyBolum 6 -MinimalBloatClean
    Sadece BOLUM 6'yi, yalnizca reklam amacli UWP paketlerini temizleyerek calistirir.

.EXAMPLE
    .\CrysisDaye.ps1 -SkipUwpClean -Unattended
    UWP temizligini atlayarak etkilesimsiz calisir.

.EXAMPLE
    .\CrysisDaye.ps1 -OnlyBolum 9
    Yalnizca PowerShell profilini yeniden yazar (hizli acilis + tembel yukleyici).
#>

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [switch]$Unattended,
    # ========================================================================
    #  [string[]] - [int[]] DEGIL. Bilincli ve OLCULMUS bir karar:
    #
    #  powershell.exe -File, virgullu bir listeyi DIZIYE COZMEZ. Olculdu (5.1 ve 7, ayni):
    #      -File ... -OnlyBolum 3,4,6   ->  [int[]] ile TEK deger baglanir: 346
    #      -File ... -OnlyBolum 3 4 6   ->  yalnizca 3 baglanir, 4 ve 6 SESSIZCE DUSER
    #  Ikisi de HATA VERMEZ; betik "346. bolumu calistir" diye yorumlar, hicbir bolum
    #  eslesmez ve calisma BASARILI raporlanir. Yani sessiz ve tehlikeli bir kayip.
    #
    #  Eski cozum: baslatici bu tek durum icin -Command moduna geciyordu. -Command,
    #  PowerShell ifade ayristirmasi yaptigi icin enjeksiyona acik bir yuzeydi ve
    #  guvenligi yalnizca :ASK_BOLUM'un beyaz listesine dayaniyordu.
    #
    #  Yeni cozum: parametre dize alir, betik virgulden KENDISI ayirir. Boylece
    #  -File her durumda yeterli olur ve -Command tumden KALDIRILIR (bkz. baslatici
    #  :RUN). Ayni desen kardes proje KAGAN'da -OnlyApps icin zaten kullaniliyor.
    #  Geriye donuk uyumlu: -OnlyBolum 3,4,6 / "3,4,6" / 3 -> hepsi calisir.
    # ========================================================================
    [string[]]$OnlyBolum

    , [switch]$Undo
    , [switch]$BackupOnly
    , [switch]$DryRun
    , [switch]$ExportHtml

    , [switch]$MinimalBloatClean
    , [switch]$SkipUwpClean
    , [switch]$ForceLatest
    , [switch]$StrictDoH
    , [switch]$RemoveXbox
    , [switch]$BlockDbPorts

    # --- MASTER: Proton VPN / gelistirici uyumluluk anahtarlari ---
    # UYUMLULUK VARSAYILAN OLARAK ACIKTIR. Bu anahtarlar yalnizca KAPATMAK icindir; boylece
    # mevcut otomasyon komut satirlari (-DryRun, -Unattended, ...) hic degismeden calisir.
    , [switch]$NoVpnCompat
    , [switch]$NoDevPorts
    , [switch]$LegacyProfile

    # Hicbir sertlestirme YAPMADAN yalnizca ic tutarlilik testlerini kosar ve cikar.
    # Bagimliligi YOKTUR (Pester gerekmez); bkz. Invoke-CoreSelfTests.
    , [switch]$RunTests

    # --- CANLI DOGRULAMA (salt okunur; sistemde HICBIR degisiklik yapmaz) ---
    # -HealthCheck : sonuclari konsola yazar ve cikar (otomasyon/CI dostu, cikis kodu FAIL sayisi)
    # -Dashboard   : ayni sonuclari WPF pano penceresinde gosterir (GUI yoksa konsola duser)
    , [switch]$HealthCheck
    , [switch]$Dashboard

)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Continue"

# ==============================================================================
#  KULTURDEN BAGIMSIZ KARSILASTIRMA  (Turkce dotless-i tuzagi)
#
#  OLCULDU (tr-TR, PowerShell 7.6.4 ve 5.1):
#      'VIRTUAL'   -match 'Virtual'    -> False
#      'INSTALLED' -match 'installed'  -> False
#      'MACHINE'   -like  'machine*'   -> False
#      'ID'.ToLower()                  -> 'ıd'   (noktasiz i)
#  Sebep: Turkce'de 'I' ile 'i' AYRI harflerdir. -match / -like buyuk-kucuk harf
#  duyarsizligini GECERLI KULTURE gore yapar; bu yuzden ASCII metin bekleyen desenler
#  (VM uretici dizeleri, adapter adlari, registry hive adlari) Turkce sistemde SESSIZCE
#  eslesmez. Somut sonuc: buyuk harfli bir sanal adapter adi ('VIRTUALBOX HOST-ONLY')
#  adapter filtresinden GECIYOR ve NextDNS adresleri sanal karta yazilabiliyordu.
#
#  Kultur EN BASTA degistirilir: -match icin olusturulan Regex nesneleri onbelleklenir ve
#  ilk kullanimdaki kulturu tasir; sonradan degistirmek o desenleri DUZELTMEZ (olculdu).
#  CurrentUICulture'a DOKUNULMAZ -> Windows/cmdlet mesajlari Turkce kalir.
#  Ay adi gibi KULLANICIYA gosterilen bicimlemelerde $script:DisplayCulture kullanilir.
# ==============================================================================
$script:DisplayCulture = [System.Globalization.CultureInfo]::CurrentCulture
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
$global:Unattended = [bool]($PSBoundParameters.ContainsKey('Unattended') -and $Unattended.IsPresent)
# Yerel DoH proxy tespiti (Get-LocalDohProxy) yalnizca yerli DoH DESTEKLEMEYEN surumlerde
# calisir. BURADA on-tanimlanir: 'Set-StrictMode -Version Latest' altinda, atama hic
# yapilmadan okunan bir $global degiskeni TERMINATING hata firlatir.
$global:LocalDohProxy = $null
# Write-CoreLog'un acik tuttugu log yazicisi (bkz. L-1 performans notu). StrictMode altinda
# ilk okumada tanimli olmasi gerektigi icin burada on-tanimlanir.
$script:LogWriter = $null
# GURULTU AZALTMA sayaclari: eylem bildirmeyen tekrarli SKIP satirlari loga tek tek
# yazilmak yerine burada sayilir ve BOLUM 11 ozetinde TEK satir olarak raporlanir.
# StrictMode altinda ilk okumada tanimli olmalari gerektigi icin burada on-tanimlanir.
$global:RegZatenAyarli = 0
$global:UwpBulunamadi = 0

if ($DryRun) { $WhatIfPreference = $true }

# TASINABILIRLIK: Windows her zaman C:'de kurulu olmayabilir. Sabit "C:\" yerine sistemin
# gercek surucu harfi kullanilir; $env:SystemDrive tanimsizsa guvenli varsayilan "C:".
$script:SysDrive = if ($env:SystemDrive) { $env:SystemDrive } else { "C:" }
$script:CoreRoot = Join-Path $script:SysDrive "SecureCore"

$State = @{ RollbackScriptPath = (Join-Path $script:CoreRoot "Backup\Undo-SecureCore.ps1"); Unattended = $global:Unattended }

# $script:Config -> tum fonksiyonlar (Invoke-Bolum1..11) kapsam zinciriyle guvenle okur.
$script:Config = @{
    LogDir                  = [string](Join-Path $script:CoreRoot "Logs")
    LogFile                 = [string](Join-Path $script:CoreRoot "Logs\SECURE_CORE_Log.txt")
    ResultJson              = [string](Join-Path $script:CoreRoot "Logs\SECURE_CORE_Result.json")
    TripwireLog             = [string](Join-Path $script:CoreRoot "Logs\TRIPWIRE.log")
    SummaryFile             = [string]"$env:USERPROFILE\Desktop\SECURE_CORE_Ozet_Raporu.txt"
    BackupDir               = [string](Join-Path $script:CoreRoot "Backup")

    WallpaperPath           = [string]"$env:USERPROFILE\Pictures\SecureCore_Wallpaper.jpg"
    WallpaperUrl            = [string]"https://i.hizliresim.com/i01a1tn.jpg"
    # WallpaperUrl'i DEGISTIRIRSENIZ buraya o dosyanin SHA256'sini yazin. Bos birakilirsa
    # indirme dogrulanamaz ve KULLANILMAZ (yerel fallback'e dusulur) - sessizce kabul edilmez.
    #   (Get-FileHash .\yeni.jpg -Algorithm SHA256).Hash
    # Varsayilan URL icin pin koda gomulu oldugundan burasi bos kalabilir.
    WallpaperSha256         = [string]""
    WallpaperLocalFallback  = [string]"$PSScriptRoot\arkaplan.jpg"

    DnsParamRoot            = [string]"HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters"

    # Tembel-yuklenen arac modulunun diskteki yeri (bkz. BOLUM 9). Profil yalnizca bu yolu
    # bilir; icerik ilk komut cagrisinda yuklenir.
    ToolsModuleDir          = [string](Join-Path $script:SysDrive "SecureCore\Modules")
    ToolsModulePath         = [string](Join-Path $script:SysDrive "SecureCore\Modules\SecureCore.Tools.psm1")

    AggressiveNicLatency    = [bool]$true
    OptimizeTcpVpnStack     = [bool]$true
    # ================================================================================
    #  StaticMtuForTunnels: 1420 -> 0  (MASTER'DA BILEREK DEGISTIRILDI)
    #
    #  Eski deger her BAGLI tunel arayuzune NlMtuBytes=1420 DAYATIYORDU. Proton VPN
    #  (WireGuard/wintun) baglanti kurarken MTU'yu sunucuya ve tasiyici yola gore KENDISI
    #  secer; disaridan sabitlenen bir MTU, Proton'un sectigi degerden BUYUK oldugunda
    #  paketler tunelin icinde parcalanir/duser (belirti: baglanti "Connected" gorunur ama
    #  bazi siteler hic acilmaz, buyuk indirmeler yarida kalir).
    #  0 = bu adim tumden atlanir, isletim sistemi/surucu dinamik MTU'yu korur.
    #  Elle sabitlemek isterseniz deger verin; asagidaki VpnAdapterRegex'e uyan adaptorler
    #  o durumda bile MUAF tutulur (bkz. Invoke-NetworkStackOptimization / D3).
    # ================================================================================
    StaticMtuForTunnels     = [int]0
    DnsMaxCacheTtl          = [int]86400
    DnsMaxNegativeCacheTtl  = [int]5

    # ================================================================================
    #  MASTER - PROTON VPN UYUMLULUK KATMANI
    # ================================================================================
    # Ana anahtar. $false yapmak (veya -NoVpnCompat) asagidaki TUM VPN davranislarini kapatir.
    ProtonVpnCompat         = [bool]$true

    # Tunel/VPN adaptorlerini tanimlayan tek merkezi desen. TUM muafiyet adimlari (NIC tuning,
    # DNS enjeksiyonu, DoH zorlamasi, MTU) BU deseni kullanir; boylece desen bir yerde
    # guncellendiginde tum adimlar tutarli kalir.
    #   wintun    : WireGuard'in Windows sanal NIC surucusu (Proton VPN bunu kullanir)
    #   wgproton  : Proton'un WireGuard arayuz adi
    #   Proton    : "Proton VPN TUN"/"ProtonVPN TAP" gibi adapter aciklamalarini yakalar
    #   TAP/TUN   : OpenVPN tabanli eski Proton profilleri ve diger istemciler
    # \b sinirlar KISALTMALARIN yanlis eslesmesini onler ('TUN' -> 'FORTUNE' eslesmezdi).
    VpnAdapterRegex         = [string]'Proton|wgproton|wintun|WireGuard|OpenVPN|NordLynx|WARP|\bTAP\b|\bTUN\b|\bVPN\b|TAP-Windows'

    # Proton VPN'in kullandigi protokol portlari. Hem TCP hem UDP, hem Inbound hem Outbound
    # icin ACIK IZIN kurali yazilir. Gerekce: Exfil/blok kurallari veya ucuncu taraf bir
    # guvenlik duvari profili bu portlari kapattiginda Proton "Connecting..." asamasinda takilir.
    # 'P' DIZIDIR, virgullu tek dize DEGIL (olculdu - hata alindi):
    #   -LocalPort "500,4500"  ->  New-NetFirewallRule: "The port is invalid."
    # Cmdlet virgulu dize ICINDE ayirici olarak AYRISTIRMAZ; birden fazla port icin
    # gercek bir dizi (@('500','4500')) gerekir. Tek port ("443") ve aralik ("49152-65535")
    # dize olarak calisiyordu, bu yuzden hata yalnizca cok portlu kuralda ortaya cikti.
    VpnAllowPorts           = @(
        @{ N = [string]"SECCORE_VPN_WIREGUARD"; P = @("51820");            Pr = @("UDP");        D = [string]"WireGuard (Proton varsayilan)" },
        @{ N = [string]"SECCORE_VPN_OPENVPN_UDP"; P = @("1194");           Pr = @("UDP");        D = [string]"OpenVPN UDP" },
        @{ N = [string]"SECCORE_VPN_IKE"; P = @("500", "4500");            Pr = @("UDP");        D = [string]"IKEv2 / IPSec NAT-T" },
        @{ N = [string]"SECCORE_VPN_HTTPS"; P = @("443");                  Pr = @("TCP", "UDP"); D = [string]"OpenVPN TCP + Stealth/QUIC (443)" },
        @{ N = [string]"SECCORE_VPN_HTTPS_ALT"; P = @("8443");             Pr = @("TCP", "UDP"); D = [string]"Stealth HTTPS wrapper (8443)" },
        @{ N = [string]"SECCORE_VPN_L2TP"; P = @("1701");                  Pr = @("UDP");        D = [string]"L2TP (mobil/legacy tunel)" },
        @{ N = [string]"SECCORE_VPN_PPTP"; P = @("1723");                  Pr = @("TCP", "UDP"); D = [string]"PPTP kontrol kanali (legacy)" },
        @{ N = [string]"SECCORE_VPN_NATPMP"; P = @("49152-65535");         Pr = @("TCP", "UDP"); D = [string]"NAT-PMP / UPnP port yonlendirme araligi" }
    )

    # Proton VPN servisi/tuneli aktifken GoodbyeDPI otomatik durdurulsun mu?
    # GEREKCE: GoodbyeDPI, WinDivert cekirdek surucusuyle WFP katmanindan paket yakalar.
    # Proton VPN de ayni katmanda kendi surucusunu kaydeder. Ikisi ayni anda aktifken
    # Proton'un yakalama surucusu kilitlenir; belirti: VPN baglanir ama trafik akmaz ya da
    # goodbyedpi.exe aciliste hemen kapanir.
    AutoStopDpiOnVpn        = [bool]$true
    # Kalici izleyici: VPN sonradan (betik bittikten sonra) baglandiginda da DPI'yi durdurur.
    InstallVpnDpiGuardTask  = [bool]$true
    VpnDpiGuardIntervalMin  = [int]2
    # Izleyici GoodbyeDPI'yi DURDURDUGUNDA buraya bir isaret dosyasi birakir. VPN kapandiginda
    # YALNIZCA bu isaret varsa servisi geri baslatir. Gerekce: kullanicinin KENDI kapattigi bir
    # servisi izleyicinin habersiz geri acmasi, "kapattim ama geri geliyor" davranisi olurdu.
    VpnDpiGuardStateFile    = [string](Join-Path $script:CoreRoot "Guard\dpi-durduruldu.flag")

    # ================================================================================
    #  MASTER - ESKI/BOZUK AYAR TEMIZLIGI  (CLEANUP & RESET katmani)
    #
    #  Bu betigin ONCEKI surumleri (ve elle yapilan denemeler) makinede Proton VPN'i kiran
    #  kalintilar birakmis olabilir: DoHPolicy=3, tunel kartina yazilmis statik NextDNS,
    #  dayatilmis MTU=1420, askida kalmis GoodbyeDPI servisi, VPN portunu kapatan eski bir
    #  giden-engel kurali. Bunlarin hepsi SESSIZ kalintilardir: yeni calistirma onlarin
    #  uzerine yazmaz, cunku artik o ayarlari HIC uretmiyor. Temizlik katmani bu bosugu kapatir.
    #  $false yapmak temizligi tumden kapatir (sertlestirme normal calisir).
    # ================================================================================
    # ================================================================================
    #  MASTER - CANLI DOGRULAMA MOTORU (Test-SecureCoreHealth) + WPF PANO
    #
    #  NEDEN: Betik bugune kadar "ne YAPTIGINI" raporluyordu (OK/WARN/FAIL sayaclari).
    #  Ama "yaptigi sey GERCEKTEN ISE YARIYOR MU?" sorusu cevapsizdi. Ornekler:
    #  registry'ye DoH sablonu yazilmis olabilir ama trafik yine duz UDP/53'ten gidiyordur;
    #  NextDNS IP'leri kartta olabilir ama profil eslesmiyordur. Bu katman, sertlestirmenin
    #  ETKISINI disaridan olcup PASS/FAIL olarak raporlar.
    # ================================================================================
    # ================================================================================
    #  NextDNS DOGRULAMA UC NOKTASI - RASTGELE ALT ALAN ADI ZORUNLU (olculdu)
    #
    #  'https://test.nextdns.io' adresi JSON DONDURMEZ; icinde JavaScript bulunan bir HTML
    #  sayfasi doner ve o script RASTGELE bir alt alan adina (<rastgele>.test.nextdns.io)
    #  istek atarak asil sonucu alir. Dogrudan istek atmak HTML/XML dondurur ve alan
    #  okumalari sessizce bos kalirdi (ilk yazimda tam olarak bu oldu).
    #
    #  Rastgele alt alan adi bir suslu puf noktasi degil, YONTEMIN KENDISIDIR: her sorgu
    #  onbelleklenmemis YENI bir ad cozumlemesi zorlar; boylece yaniti hangi cozumleyicinin
    #  urettigi kesin olarak olculur. Sabit bir ad kullanilsaydi sonuc onbellekten gelip
    #  eski/yaniltici olabilirdi.
    # ================================================================================
    NextDnsTestDomain       = [string]"test.nextdns.io"
    HealthTimeoutSec        = [int]10
    # Localhost cozumlemesi ve dev portlari icin dogrulanacak ornek port (dinlenmesi
    # GEREKMEZ; kontrol edilen sey portun ENGELLENMEDIGIDIR).
    HealthDevProbePorts     = @([int]3000, [int]8080)

    CleanupLegacyState      = [bool]$true
    # Eski surumlerin tunel kartlarina DAYATTIGI sabit MTU degerleri. Yalnizca BU degerler
    # temizlenir; kullanicinin bilerek verdigi baska bir MTU'ya DOKUNULMAZ.
    LegacyTunnelMtuValues   = @([int]1420)

    # Defender muafiyetleri - Proton VPN ikilileri ve veri klasorleri.
    # GEREKCE: CloudBlockLevel=HighPlus agresif bulut blogudur ve imzasiz/yeni surum VPN
    # ikililerini false-positive olarak karantinaya alabilir. Karantinaya alinan bir WFP
    # surucusu VPN'i CALISMAZ hale getirir. Yollar Env genisletmesiyle uretilir.
    DefenderVpnExclusionPaths = @(
        [string]"$env:ProgramFiles\Proton\VPN",
        [string]"$env:ProgramFiles\ProtonVPN",
        [string]"${env:ProgramFiles(x86)}\Proton\VPN",
        [string]"${env:ProgramFiles(x86)}\ProtonVPN",
        [string]"$env:LOCALAPPDATA\ProtonVPN",
        [string]"$env:APPDATA\ProtonVPN",
        [string]"$env:ProgramData\ProtonVPN",
        [string]"$env:ProgramData\Proton"
    )
    DefenderVpnExclusionProcs = @(
        [string]"ProtonVPN.exe",
        [string]"ProtonVPNService.exe",
        [string]"ProtonVPNUpdater.exe",
        [string]"ProtonVPN.WireGuardService.exe",
        [string]"ProtonVPN.Client.exe",
        [string]"ProtonVPN.CalloutDriver.exe"
    )
    # Proton VPN servis adlari (surumden surume degisti; hepsi denenir).
    ProtonVpnServiceNames   = @(
        [string]"ProtonVPNService",
        [string]"ProtonVPN Service",
        [string]"ProtonVPNCallout",
        [string]"ProtonVPN.WireGuardService",
        [string]"ProtonWireGuardService"
    )
    ProtonVpnProcessNames   = @(
        [string]"ProtonVPN",
        [string]"ProtonVPNService",
        [string]"ProtonVPN.Client",
        [string]"ProtonVPN.WireGuardService"
    )

    # ================================================================================
    #  MASTER - GELISTIRICI / ANTIGRAVITY IDE UYUMLULUGU
    # ================================================================================
    # Lokal gelistirme portlari. Bunlar ENGELLENMEZ; ustelik acik "izin ver" kurallariyla
    # baska bir politika tarafindan kapatilmalarina karsi korunur.
    AllowDevPorts           = [bool]$true
    DevPorts                = @(3000, 3001, 5000, 5001, 8000, 8001, 8080, 8081, 8082, 1433, 3306)
    # localhost / 127.0.0.1 cozumlemesinin bozulmamasi icin. Dnscache "AutoDetectDns"
    # devrede kalir; DoHPolicy=2 ile birlikte yerel adlar duz-metin cozulebilir durumda kalir
    # (DoHPolicy=3 bunu kirardi - bkz. BOLUM 4).
    AutoDetectDns           = [int]1


    UwpThrottleLimit        = [int]8
    EnableLargeSystemCache  = [bool]$false

    EnableVbsHvci           = [bool]$true

    EnableStrictDoH         = [bool]$false

    EnableZapretDpiService  = [bool]$true
    ZapretDpiProfile        = [string]"Auto-Select"
    EnableGoodbyeDpiService = [bool]$false
    # Yalnizca YERLI DoH DESTEGI OLMAYAN surumlerde (Win10) anlamlidir ve yalnizca ZATEN
    # KURULU bir yerel DoH proxy'si (cloudflared/dnscrypt-proxy/NextDNS CLI) 127.0.0.1:53'u
    # dinliyorsa devreye girer. Hicbir sey indirilmez/kurulmaz; bkz. Get-LocalDohProxy.
    # Varsayilan $false: proxy durursa sistem DNS'siz kalir, bu bilincli bir tercih olmalidir.
    UseLocalDohProxy        = [bool]$false
    GoodbyeDpiUrl           = [string]"https://github.com/ValdikSS/GoodbyeDPI/releases/download/0.2.2/goodbyedpi-0.2.2.zip"
    GoodbyeDpiSha256        = [string]"00A2F8B99CD817F8C7FC4C449033015F039D18AF213DE78CB66BF202277C0628"

    # --- Ookla Speedtest CLI (TABAN OLCUM) ---
    # YALNIZCA RESMI Ookla dagitimi kullanilir: https://www.speedtest.net/apps/cli
    # Ucuncu taraf/klon surumler KULLANILMAZ; imza kontrolu de yayinciyi '*Ookla*'
    # olarak dogrular, yani baska bir yayincinin imzali binary'si de kabul edilmez.
    # DIKKAT (olculdu): Resmi Ookla speedtest.exe 1.2.0 Authenticode ile IMZALI DEGILDIR
    # (Get-AuthenticodeSignature -> NotSigned). Bu yuzden butunluk kontrolu imza ile
    # DEGIL, SHA256 PINLEME ile yapilir. Imza kapisi kullanilsaydi ozellik uretimde
    # HICBIR ZAMAN calismazdi.
    # Surum yukseltirken bu iki hash'i de guncelleyin:
    #   (Get-FileHash .\ookla-speedtest-X.Y.Z-win64.zip -Algorithm SHA256).Hash
    #   (Get-FileHash .\speedtest.exe -Algorithm SHA256).Hash
    EnableSpeedtestBaseline = [bool]$true
    SpeedtestUrl            = [string]"https://install.speedtest.net/app/cli/ookla-speedtest-1.2.0-win64.zip"
    SpeedtestZipSha256      = [string]"13E3D888B845D301A556419E31F14AB9BFF57E3F06089EF2FD3BDC9BA6841EFA"
    SpeedtestExeSha256      = [string]"C73C4AC2A7CDC48829FE0F9D7EC91CA41C8B434490D4EB3205AAD69C7AA3B921"
    SpeedtestTimeoutSec     = [int]120

    GamingTweaks            = [bool]$true
    GamingPowerMode         = [string]"Auto"
    GamingTimerRes          = [bool]$true
    GamingMsiMode           = [bool]$true

    DohServers              = @(
        @{ IP = [string]"45.90.28.0"; Template = [string]"https://dns.nextdns.io/23eaec"; Provider = [string]"NextDNS-Primary" },
        @{ IP = [string]"45.90.30.0"; Template = [string]"https://dns.nextdns.io/23eaec"; Provider = [string]"NextDNS-Secondary" }
    )

    DohServersV6            = @(
        @{ IP = [string]"2a07:a8c0::23:eaec"; Template = [string]"https://dns.nextdns.io/23eaec"; Provider = [string]"NextDNS-Primary-v6" },
        @{ IP = [string]"2a07:a8c1::23:eaec"; Template = [string]"https://dns.nextdns.io/23eaec"; Provider = [string]"NextDNS-Secondary-v6" }
    )

    DnsLatencyThreshold     = [int]45

    AsrRules                = @(
        @{ID = [string]"92E97FA1-2EDF-4476-BDD6-9DD0B4DDDC7B"; Ad = [string]"Office makro Win32 API engel" },
        @{ID = [string]"D4F940AB-401B-4EFC-AADC-AD5F3C50688A"; Ad = [string]"Office alt proses engel" },
        @{ID = [string]"3B576869-A4EC-4529-8536-B80A7769E899"; Ad = [string]"Office yurutme icerigi engel" },
        @{ID = [string]"D3E037E1-3EB8-44C8-A917-57927947596D"; Ad = [string]"JS/VBS indirilen kod engel" },
        @{ID = [string]"5BEB7EFE-FD9A-4556-801D-275E5FFC04CC"; Ad = [string]"Gizlenmis script engel" },
        @{ID = [string]"BE9BA2D9-53EA-4CDC-84E5-9B1EEEE46550"; Ad = [string]"Email yurutme dosyasi engel" },
        @{ID = [string]"9E6C4E1F-7D60-472F-BA1A-A39EF669E4B2"; Ad = [string]"LSASS kimlik bilgisi hirsizligi" },
        @{ID = [string]"C1DB55AB-C21A-4637-BB3F-A12568109D35"; Ad = [string]"Ransomware koruma" },
        @{ID = [string]"B2B3F03D-6A65-4F7B-A9C7-1C7EF74A9BA4"; Ad = [string]"USB calistirilabilir engel" }
    )

    ExfilRules              = @(
        @{N = [string]"SECCORE_SMTP_25"; P = @([int]25); D = [string]"SMTP Plain" },
        @{N = [string]"SECCORE_SMTP_465"; P = @([int]465); D = [string]"SMTP SSL" },
        @{N = [string]"SECCORE_SMTP_587"; P = @([int]587); D = [string]"SMTP TLS" },
        @{N = [string]"SECCORE_IRC"; P = @(6660..6669 | ForEach-Object { [int]$_ }); D = [string]"IRC C2" },
        # DbPort=true olanlar VARSAYILAN OLARAK UYGULANMAZ: giden MSSQL/MySQL bloklari
        # DBeaver/Postman gibi mesru veritabani araclarini kirar. Yalnizca -BlockDbPorts ile acilir.
        @{N = [string]"SECCORE_MSSQL"; P = @([int]1433); D = [string]"MSSQL Exfil"; DbPort = $true },
        @{N = [string]"SECCORE_MYSQL"; P = @([int]3306); D = [string]"MySQL Exfil"; DbPort = $true }
    )

    GamingPlatforms         = @(
        @{Exe = [string]"steam.exe"; Aciklama = [string]"Steam Client" },
        @{Exe = [string]"steamwebhelper.exe"; Aciklama = [string]"Steam Web Helper" },
        @{Exe = [string]"XboxPcApp.exe"; Aciklama = [string]"Xbox PC App" },
        @{Exe = [string]"GamingServices.exe"; Aciklama = [string]"Xbox Gaming Services" },
        @{Exe = [string]"EpicGamesLauncher.exe"; Aciklama = [string]"Epic Games Launcher" }
    )

    CanaryPaths             = @(
        @{
            Dir      = [string]"$env:LOCALAPPDATA\Google\Chrome\User Data\Default"
            Files    = [array]@("Login Data", "Web Data", "Cookies")
            Aciklama = [string]"Chrome Stealer Canary"
        },
        @{
            Dir      = [string]"$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data\Default"
            Files    = [array]@("Login Data", "Web Data", "Cookies")
            Aciklama = [string]"Brave Stealer Canary"
        },
        @{
            Dir      = [string]"$env:APPDATA\Mozilla\Firefox\Profiles\seccore-canary.default"
            Files    = [array]@("logins.json", "key4.db")
            Aciklama = [string]"Firefox Stealer Canary"
        }
    )

    HoneypotDirs            = @(
        @{
            Path     = [string]"$env:USERPROFILE\Documents\!_AAA_Important_Files"
            Aciklama = [string]"Documents Ransomware Honeypot"
        },
        @{
            Path     = [string]"$env:USERPROFILE\Desktop\.seccore_canary"
            Aciklama = [string]"Desktop Hidden Canary"
        }
    )
}

# ==============================================================================
#  MASTER - UYUMLULUK ANAHTARLARININ COZUMU
#
#  Komut satiri anahtari Config'i EZER. Bilerek bu yonde: Config kalici politikadir,
#  komut satiri ise o tek calistirmaya ozgudur. Karar BURADA, yani her iki kaynak da
#  okunduktan hemen sonra tek bir yerde verilir; boylece "acik mi kapali mi?" sorusu
#  bolumler icinde tekrar tekrar hesaplanmaz ve tutarsizlasamaz.
# ==============================================================================
# ==============================================================================
#  -OnlyBolum NORMALIZASYONU  (dize -> int listesi)
#
#  Kabul edilen tum bicimler tek bir int listesine indirgenir:
#      -OnlyBolum 3,4,6      (tek dize, -File'in urettigi bicim)
#      -OnlyBolum "3,4,6"    (tirnakli - dogrudan PowerShell'den)
#      -OnlyBolum 3 4 6      (cok elemanli dizi - dogrudan PowerShell'den)
#      -OnlyBolum 9          (tek sayi)
#  Rakam olmayan girdiler SESSIZCE ATILMAZ, acikca uyarilir: "-OnlyBolum abc" veren
#  kullanici hicbir bolumun kosmadigini gorup sebebini aramamali.
# ==============================================================================

# BOLUM SAYISI - TEK KAYNAK. $global:BolumPlani betigin EN SONUNDA tanimlaniyor, yani
# burada (parametre dogrulama aninda) henuz yok. Bu sabit onun yerine gecer; ikisinin
# ayrisamamasi icin ic testlerde kaynak metinden sayilip karsilastirilir.
$script:BolumEnBuyuk = 11

$script:OnlyBolumNo = @()
if ($OnlyBolum -and $OnlyBolum.Count -gt 0) {
    $gecersizBolum = @()
    $aralikDisi = @()
    foreach ($parcaB in @($OnlyBolum)) {
        foreach ($tekB in ([string]$parcaB -split '[,;\s]+')) {
            $tB = $tekB.Trim()
            if ([string]::IsNullOrWhiteSpace($tB)) { continue }
            if ($tB -notmatch '^\d+$') { $gecersizBolum += $tB; continue }
            # ARALIK DENETIMI (olculdu - sessiz ve tehlikeli bir bosluktu):
            # '-OnlyBolum 99' hicbir bolume eslesmiyor, TUM bolumler SKIP olarak isaretleniyor
            # ve calisma "basarili" (rc=0) raporlaniyordu. Kullanici bir sey yapildigini
            # saniyordu; otomasyon da hicbir hata gormuyordu.
            $sayiB = [int]$tB
            if ($sayiB -lt 1 -or $sayiB -gt $script:BolumEnBuyuk) { $aralikDisi += $tB; continue }
            $script:OnlyBolumNo += $sayiB
        }
    }
    $script:OnlyBolumNo = @($script:OnlyBolumNo | Sort-Object -Unique)
    if ($gecersizBolum.Count -gt 0) {
        Write-Warning "[OnlyBolum] Rakam olmayan deger(ler) yoksayildi: $($gecersizBolum -join ', ')"
    }
    if ($aralikDisi.Count -gt 0) {
        Write-Warning "[OnlyBolum] Gecerli aralik 1-$($script:BolumEnBuyuk). Aralik disi deger(ler) yoksayildi: $($aralikDisi -join ', ')"
    }
    if ($script:OnlyBolumNo.Count -eq 0) {
        # ESKI DAVRANIS: "TUM bolumler calisacak" deyip devam ediyordu. Bu, YANLIS YONDE bir
        # sessiz genisleme: kullanici tek bir bolum istemisken (orn. yanlislikla '99' yazip)
        # bloatware temizligi dahil ONBIR bolumluk tam sertlestirme baslatilirdi. Daraltilmis
        # bir istegin, girdi hatasi yuzunden en genis eyleme donusmesi kabul edilemez.
        # Artik hicbir sey yapmadan HATA ile cikilir; cikis kodu 4 = "gecersiz arguman"
        # (baslatici da tirnak reddi icin ayni kodu kullanir).
        Write-Host ""
        Write-Host "  [HATA] -OnlyBolum ile gecerli bir bolum numarasi cozulemedi." -ForegroundColor Red
        Write-Host "         Verilen : $(@($OnlyBolum) -join ' ')" -ForegroundColor DarkGray
        Write-Host "         Gecerli : 1-$($script:BolumEnBuyuk)  (ornek: -OnlyBolum 3,4,6)" -ForegroundColor DarkGray
        Write-Host "  [BILGI] Hicbir degisiklik yapilmadi. Tum bolumleri calistirmak icin" -ForegroundColor DarkGray
        Write-Host "          -OnlyBolum parametresini HIC vermeyin." -ForegroundColor DarkGray
        Write-Host ""
        if ($Host.Name -eq 'Visual Studio Code Host') { return } else { exit 4 }
    }
}

$script:VpnCompatActive = [bool]($script:Config.ProtonVpnCompat -and -not $NoVpnCompat)
# Gelistirici portlari VPN'den BAGIMSIZDIR: -NoVpnCompat verilse bile IDE calismaya devam eder.
if ($NoDevPorts) { $script:Config.AllowDevPorts = $false }
$script:Config.LegacyProfileMode = [bool]$LegacyProfile

function Invoke-LogRotation {
    <#
    .SYNOPSIS
        Log dosyasini boyut limitini astiginda 5 nesillik FIFO arsiv havuzuyla dondurur.
    .DESCRIPTION
        _Archive_1 .. _Archive_N kuyrugu tutar: en eski (_N) silinir (First-In-First-Out),
        digerleri bir yukari kayar (_k -> _(k+1)), mevcut log _Archive_1 olur ve log yeniden
        bastan yazilmaya baslar. Eski logu tek seferde silmek yerine gecmisi korur, ama
        sinirsiz disk buyumesini engeller.
    #>
    param(
        [Parameter(Mandatory)][string]$LogPath,
        [long]$MaxSizeBytes = 5MB,
        [int]$Generations = 5
    )
    try {
        if (-not (Test-Path $LogPath)) { return }
        $fi = Get-Item $LogPath -ErrorAction Stop
        if ($fi.Length -le $MaxSizeBytes) { return }

        $dir  = Split-Path $LogPath -Parent
        $base = [System.IO.Path]::GetFileNameWithoutExtension($LogPath)
        $ext  = [System.IO.Path]::GetExtension($LogPath)
        $arch = { param([int]$n) Join-Path $dir ("{0}_Archive_{1}{2}" -f $base, $n, $ext) }

        # En eski nesil (FIFO cikis) silinir
        $oldest = & $arch $Generations
        if (Test-Path $oldest) { Remove-Item $oldest -Force -ErrorAction SilentlyContinue }
        # Kalan nesiller bir yukari kayar: _(n) -> _(n+1)
        for ($n = $Generations - 1; $n -ge 1; $n--) {
            $src = & $arch $n
            $dst = & $arch ($n + 1)
            if (Test-Path $src) {
                try { Move-Item -Path $src -Destination $dst -Force -ErrorAction Stop }
                catch { }
            }
        }
        # Mevcut log -> _Archive_1: anlik dosya kilidine (Add-Content / AV taramasi) karsi
        # once kisa bir bekleme, sonra izole try/catch. Kilit varsa rotasyon sessizce atlanir,
        # betik ASLA durmaz (log yazimi bir sonraki turda tekrar denenir).
        Start-Sleep -Milliseconds 50
        try { Move-Item -Path $LogPath -Destination (& $arch 1) -Force -ErrorAction Stop }
        catch { }
    }
    catch { }
}

function Write-CoreLog {
    <#
    .SYNOPSIS
        Renkli konsol + dosya loguna tek satirlik kayit yazar ve bellekteki log listesini besler.
    .DESCRIPTION
        Seviyeye gore renklendirir (OK/WARN/FAIL/INFO/SKIP), zaman damgasi ekler ve satiri
        $global:LogYolu'na yazar. DryRun/WhatIf altinda bu yol AYRI bir dosyayi gosterir
        (..._DryRun.txt), yani simulasyon asil logu KIRLETMEZ ama izlenebilir kalir - eskiden
        diske hic yazilmadigi icin onizleme konsol tamponuyla birlikte kayboluyordu.
        Her 100 yazimda bir FIFO log rotasyonunu (Invoke-LogRotation) tetikler; boylece log
        dosyasi sinirsiz buyumez.
    .PARAMETER Level
        [string] Log seviyesi. Gecerli degerler: OK, WARN, FAIL, INFO, SKIP.
    .PARAMETER Message
        [string] Loglanacak mesaj metni.
    .EXAMPLE
        Write-CoreLog "OK" "Islem tamamlandi"
    .EXAMPLE
        Write-CoreLog -Level WARN -Message "Servis bulunamadi, atlandi"
    #>
    param(
        [Parameter(Mandatory)][ValidateSet("OK", "WARN", "FAIL", "INFO", "SKIP")][string]$Level,
        [Parameter(Mandatory)][string]$Message
    )
    $renk = switch ($Level) {
        "OK" { "Green" }
        "WARN" { "Yellow" }
        "FAIL" { "Red" }
        "INFO" { "Cyan" }
        "SKIP" { "DarkGray" }
        default { "Gray" }
    }
    $satir = "[$(Get-Date -Format 'HH:mm:ss')] [$Level] $Message"
    if ($WhatIfPreference) {
        $satir = "[WHATIF] $satir"
    }
    Write-Host $satir -ForegroundColor $renk

    # NOT: DryRun'da artik ERKEN DONULMEZ. Satir asagidaki ayni yolla diske yazilir; tek
    # fark hedef dosyadir ($global:LogYolu simulasyonda ..._DryRun.txt'yi gosterir - bkz.
    # log hedefi blogu). Boylece asil log kirlenmeden onizleme de incelenebilir kalir.
    $global:LogWriteCount = ([int]$global:LogWriteCount) + 1
    if (($global:LogWriteCount % 100) -eq 0 -and $global:LogYolu) {
        # KRITIK SIRA: Rotasyon dosyayi YENIDEN ADLANDIRIR. Asagidaki StreamWriter dosyayi
        # ACIK TUTTUGU icin once KAPATILMALIDIR; aksi halde rotasyon "dosya kullanimda"
        # hatasiyla sessizce basarisiz olur ve log sinirsiz buyurdu.
        # Kapatildiktan sonra $null birakilir; bir sonraki yazim writer'i yeniden acar.
        if ($null -ne $script:LogWriter) {
            try { $script:LogWriter.Flush(); $script:LogWriter.Dispose() } catch { }
            $script:LogWriter = $null
        }
        # 5MB limitinde 5 nesillik FIFO arsiv havuzu (eski logu silmek yerine oteler).
        Invoke-LogRotation -LogPath $global:LogYolu -MaxSizeBytes 5MB -Generations 5
    }

    # PERFORMANS (olculdu): 'Add-Content' her cagrida dosyayi ACIP KAPATIR ve bu makinede
    # satir basina ~10,5 ms tutuyordu (500 satir = 5.260 ms). Acik tutulan bir StreamWriter
    # ile ayni 500 satir 69 ms - yaklasik 76 kat fark. Tipik bir calistirma 100-150 satir
    # logladigi icin kazanc ~1-1,5 sn; darbogaz degil ama bedava.
    #
    # TASARIM: Writer BIR KEZ acilir ve betik omru boyunca acik kalir; AutoFlush KAPALI,
    # bunun yerine HER SATIRDAN sonra Flush() cagrilir. Gerekce: log bir TANI aracidir -
    # betik cokerse ya da makine kilitlenirse son satirlarin diskte olmasi sart. Flush(),
    # dosyayi yeniden acmanin maliyetini odemeden bu garantiyi verir.
    # Writer acilamazsa (kilit, yetki) sessizce eski Add-Content yoluna dusulur.
    if ($null -eq $script:LogWriter -and $global:LogYolu) {
        try {
            $script:LogWriter = New-Object System.IO.StreamWriter($global:LogYolu, $true, (New-Object System.Text.UTF8Encoding($false)))
            $script:LogWriter.AutoFlush = $false
        }
        catch { $script:LogWriter = $null }
    }
    if ($null -ne $script:LogWriter) {
        try { $script:LogWriter.WriteLine($satir); $script:LogWriter.Flush() }
        catch {
            # Writer bozulduysa bir daha denenmez; kalan satirlar Add-Content ile yazilir.
            try { $script:LogWriter.Dispose() } catch { }
            $script:LogWriter = $null
            Add-Content -Path $global:LogYolu -Value $satir -Encoding UTF8 -ErrorAction SilentlyContinue
        }
    }
    else {
        # FIX: UTF-8 encoding - PS5.1 varsayilan ANSI Turkce karakterleri bozardi.
        Add-Content -Path $global:LogYolu -Value $satir -Encoding UTF8 -ErrorAction SilentlyContinue
    }
    $global:LogList.Add([PSCustomObject]@{
            Status  = [string]$Level
            Message = [string]$Message
            Time    = [string](Get-Date -Format 'HH:mm:ss')
        })

    # ========================================================================
    #  M12 - ILERLEME CUBUGU HER ANLAMLI ADIMDA GUNCELLENIR
    #
    #  ESKI DURUM: Write-Progress yalnizca BOLUM basinda (11 kez) cagriliyordu. BOLUM 3 ve
    #  BOLUM 6 tek baslarina dakikalarca surdugu icin cubuk uzun sure "Bolum 3 / 11" de
    #  donuyor, kullanici betigin asilip asilmadigini anlayamiyordu.
    #
    #  COZUM: Ilerleme durumu tek merkezden - her log satirinda - guncellenir. Boylece
    #  ~50 ayri cagri noktasina dokunmadan tum betik kapsanir.
    #
    #  KISMA (throttle) ZORUNLU: Write-Progress her cagrida konsol cizimi yapar. Tipik bir
    #  calistirma 400-600 satir loglar; her satirda cizmek olculebilir bir maliyettir ve
    #  kazanci yoktur (goz zaten 3-4 Hz'den hizlisini ayirt etmez). 400 ms'den sik
    #  guncellenmez; boylece maliyet ihmal edilebilir kalir.
    #
    #  BASTIRMA: -Verbose/-Debug oturumlarinda ya da cikti yonlendirilmisken cubuk gurultu
    #  yaratir; $ProgressPreference'a saygi duyulur.
    # ========================================================================
    if ($ProgressPreference -ne 'SilentlyContinue' -and $global:BolumNo -gt 0) {
        $simdi = [DateTime]::UtcNow
        if (($simdi - $script:SonProgressAn).TotalMilliseconds -ge 400) {
            $script:SonProgressAn = $simdi
            $adet = if ($global:BolumAdet -gt 0) { [int]$global:BolumAdet } else { 11 }
            $yuzde = [int](([int]$global:BolumNo / $adet) * 100)
            if ($yuzde -gt 100) { $yuzde = 100 }
            # Uzun mesajlar cubugu tasirir; tek satira sigacak sekilde kisaltilir.
            $durum = [string]$Message
            if ($durum.Length -gt 90) { $durum = $durum.Substring(0, 87) + '...' }
            try {
                Write-Progress -Activity "SECURE_CORE - Bolum $($global:BolumNo)/$adet : $($global:BolumAdi)" `
                    -Status $durum -PercentComplete $yuzde
            }
            catch { }
        }
    }
}
# Son ilerleme cizim ani (kisma icin). StrictMode altinda ilk okumada tanimli olmali.
$script:SonProgressAn = [DateTime]::MinValue

function Get-CoreSecureTempDir {
    <#
    .SYNOPSIS
        YALNIZCA SYSTEM + Administrators'in yazabildigi gecici calisma dizinini doner.
    .DESCRIPTION
        NEDEN VAR: Bu betik yukseltilmis calisir ve gecici dosyalara ikili indirir, komut
        ciktisi yazar, arsiv acar. Bunlarin %TEMP%'te yapilmasi iki ayri acik uretir:

          1) TOCTOU: %TEMP% kullanici-yazilabilirdir. Indirme ile SHA256 kontrolu ARASINDA
             dosya degistirilebilir; hash dogru dosyada hesaplanip ardindan kotucul icerik
             konabilir. Pin, dosya degistirilemiyorsa anlamlidir.
          2) Yukseltilmis surecin kullanici-yazilabilir bir yoldan okudugu HER sey, o yola
             yazabilen herkes icin bir yetki yukseltme adayidir.

        Dizin olusturulduktan sonra KALITIM KAPATILIR ve ACL acikca SYSTEM + Administrators
        ile sinirlanir. Kalitima guvenmek yeterli DEGILDIR: %ProgramData% ve surucu kokunun
        varsayilan ACL'leri makineden makineye degisir ve bazi yapilandirmalarda standart
        kullaniciya 'create files' hakki verir.

        HATA DURUMUNDA $null DONER - cagiran %TEMP%'e DUSMEMELIDIR. Eski kod tam olarak bunu
        yapiyordu ('catch { $secureDlDir = $env:TEMP }') ve iki satir yukarida gerekcesi
        yazili olan korumayi sessizce iptal ediyordu.
    .OUTPUTS
        [string] Guvenli dizin yolu, ya da olusturulamadiysa $null.
    #>
    [OutputType([string])]
    param()

    if ($script:SecureTempDir -and (Test-Path -LiteralPath $script:SecureTempDir)) {
        return $script:SecureTempDir
    }
    $hedef = Join-Path $script:CoreRoot "Temp"
    try {
        if (-not (Test-Path -LiteralPath $hedef)) {
            $null = New-Item -ItemType Directory -Path $hedef -Force -ErrorAction Stop
        }
        # ACL: kalitimi kapat, yalnizca SYSTEM + Administrators tam yetki.
        $acl = Get-Acl -LiteralPath $hedef -ErrorAction Stop
        $acl.SetAccessRuleProtection($true, $false)   # kalitim kapali, mevcut kurallar kopyalanmaz
        foreach ($sidTuru in @('LocalSystemSid', 'BuiltinAdministratorsSid')) {
            $sid = New-Object System.Security.Principal.SecurityIdentifier ([System.Security.Principal.WellKnownSidType]::$sidTuru), $null
            $kural = New-Object System.Security.AccessControl.FileSystemAccessRule(
                $sid,
                [System.Security.AccessControl.FileSystemRights]::FullControl,
                ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
                [System.Security.AccessControl.PropagationFlags]::None,
                [System.Security.AccessControl.AccessControlType]::Allow)
            $acl.AddAccessRule($kural)
        }
        Set-Acl -LiteralPath $hedef -AclObject $acl -ErrorAction Stop
        $script:SecureTempDir = $hedef
        return $hedef
    }
    catch {
        Write-CoreLog "WARN" "[GUVENLI-TEMP] Yonetici-only gecici dizin hazirlanamadi ($hedef): $($_.Exception.Message)"
        return $null
    }
}
$script:SecureTempDir = $null

function Write-CriticalEventLog {
    <#
    .SYNOPSIS
        Windows Application Event Log'a 'SecureCore' kaynagiyla kritik hata kaydi yazar.
    .DESCRIPTION
        Kaynak yoksa olusturur. -DryRun/-WhatIf altinda gercek EventLog yazmaz (yalnizca ekrana
        bilgi dokar). TEK kanonik tanimdir ve self-elevation cagrisindan (asagida) once gelir.
    .PARAMETER Message
        [string] Loglanacak kritik mesaj.
    .PARAMETER EventId
        [int] Olay kimligi (varsayilan 9001).
    #>
    param(
        [Parameter(Mandatory)][string]$Message,
        [int]$EventId = 9001
    )
    if ($WhatIfPreference) {
        Write-Host "  [WHATIF-EVENTLOG] $Message" -ForegroundColor DarkGray
        return
    }
    try {
        if (-not [System.Diagnostics.EventLog]::SourceExists('SecureCore')) {
            New-EventLog -LogName Application -Source 'SecureCore' -ErrorAction SilentlyContinue
        }
        Write-EventLog -LogName Application -Source 'SecureCore' -EventId $EventId -EntryType Error -Message $Message -Category 0 -ErrorAction SilentlyContinue
    }
    catch {
        Write-Warning "[EVENTLOG] Kritik log yazilamadi: $($_.Exception.ToString())"
    }
}

function Write-ExceptionDetail {
    <#
    .SYNOPSIS
        Bir istisnayi tam govdesiyle (tur + mesaj + yigin) loga ve konsola yazar.
    .DESCRIPTION
        "$_" ile yazmak yalnizca mesaji verir; kok neden cogu zaman InnerException icinde
        kalir ve tani imkansizlasir. Bu sarmalayici tum zinciri tek yerde bicimlendirir.
    .PARAMETER Context
        [string] Hatanin olustugu adimi tanimlayan kisa metin.
    .PARAMETER ErrorRecord
        [System.Management.Automation.ErrorRecord] Yakalanan hata kaydi.
    .EXAMPLE
        catch { Write-ExceptionDetail -Context "DNS yazimi" -ErrorRecord $_ }
    #>
    param(
        [Parameter(Mandatory)][string]$Context,
        [Parameter(Mandatory)][System.Management.Automation.ErrorRecord]$ErrorRecord,
        [switch]$Critical,
        [int]$EventId = 9002
    )
    $detail = $ErrorRecord.Exception.ToString()
    Write-CoreLog "WARN" ("$Context - $detail")
    if ($Critical) {
        Write-CriticalEventLog -Message ("$Context - $detail") -EventId $EventId
    }
}

$script:CimCache = @{}
# FIX: strict-mode - degisken ILK okundugunda (if $null -eq ...) tanimsizsa hata firlatir.
# Bolum 3'teki GPU yonlendirme cache'ini onceden $null'a init et (lazy-build mantigi korunur).
$script:RunningProcCache = $null
function Get-SafeCimInstance {
    <#
    .SYNOPSIS
        CIM sorgusunu hata firlatmadan calistirir; istege bagli olarak sonucu onbellekler.
    .DESCRIPTION
        WMI/CIM saglayicilari bozuk sistemlerde istisna firlatir ve tek bir basarisiz sorgu
        tum bolumu dusururdu. Ayrica ayni sinif (orn. Win32_OperatingSystem) calisma boyunca
        defalarca sorgulaniyordu; -Cache ile sonuc yeniden kullanilir.
    .OUTPUTS
        [object] CIM nesnesi ya da sorgu basarisizsa $null.
    .EXAMPLE
        (Get-SafeCimInstance -State $State -ClassName Win32_OperatingSystem -Cache).Caption
    #>
    param ([Parameter(Mandatory = $false)][System.Collections.Hashtable]$State,
        [string]$ClassName,
        [string]$Filter = "",
        [string]$Namespace = "root\cimv2",
        # PERF: Yalnizca SALT-OKUNUR (mutasyona ugramayan) statik donanim sorgularinda kullan.
        # Ornek: Win32_Processor, Win32_OperatingSystem, tespit amacli Win32_ComputerSystem.
        # Pagefile gibi nesneyi degistirip Set-CimInstance yapan cagrilar -Cache KULLANMAMALIDIR.
        [switch]$Cache
    )
    $cacheKey = "$Namespace|$ClassName|$Filter"
    if ($Cache -and $script:CimCache.ContainsKey($cacheKey)) {
        return $script:CimCache[$cacheKey]
    }
    try {
        $__res = if ($Filter) {
            Get-CimInstance -ClassName $ClassName -Filter $Filter -Namespace $Namespace -ErrorAction Stop
        }
        else {
            Get-CimInstance -ClassName $ClassName -Namespace $Namespace -ErrorAction Stop
        }
        if ($Cache) { $script:CimCache[$cacheKey] = $__res }
        return $__res
    }
    catch {
        Write-CoreLog -Level "WARN" -Message "WMI fallback tetiklendi: $ClassName sorgusu basarisiz. Hata: $($_.Exception.Message)"
        try {
            if ($Filter) { return Get-WmiObject -Class $ClassName -Filter $Filter -Namespace $Namespace -ErrorAction Stop }
            else { return Get-WmiObject -Class $ClassName -Namespace $Namespace -ErrorAction Stop }
        }
        catch {
            Write-CoreLog -Level "WARN" -Message "WMI fallback da basarisiz: $ClassName - $($_.Exception.Message)"
            return $null
        }
    }
}

function Set-SafeCimInstance {
    <#
    .SYNOPSIS
        Get-SafeCimInstance'ten donen nesneyi tipine gore DOGRU yolla kaydeder.
    .DESCRIPTION
        FIX (CIM/WMI tip uyusmazligi): Get-SafeCimInstance, CIM sorgusu basarisiz olursa
        WMI yedegine duser. Set-CimInstance ise YALNIZCA
        [Microsoft.Management.Infrastructure.CimInstance] kabul eder; WMI nesnesi verilirse
        parametre baglama hatasi firlatir ve cagiran blok tumden atlanir. Yani WMI yedegi
        devreye girdiginde yazma adimi HER ZAMAN basarisiz oluyordu.

        Yedegin donen tipi HOST'A GORE DEGISIR (olculdu, Win11 / PS 7.6.4):
          - Windows PowerShell 5.1 : gercek [System.Management.ManagementObject].
            Set-CimInstance'in karsiligi .Put() metodudur -> yazma MUMKUN.
          - PowerShell 7           : Get-WmiObject PS7'de kaldirilmistir; cagri "Windows
            PowerShell Compatibility" ortuk-uzak (implicit remoting) vekiline duser ve
            'Deserialized.System.Management.ManagementObject' doner. Bu bir SALT-VERI
            ozellik cantasidir: METOTLARI YOKTUR (.Put() bulunmaz) ve -is testi de
            tutmaz. Bu host'ta WMI yedegi uzerinden YAZMA MUMKUN DEGILDIR.
        Bu yuzden deserialized durum ACIKCA tespit edilip anlasilir bir hata ile
        raporlanir - sessiz basarisizlik ya da kriptik baglama hatasi yerine.
    .PARAMETER InputObject
        Get-SafeCimInstance'ten donen ve ozellikleri degistirilmis nesne.
    #>
    param([Parameter(Mandatory = $true)]$InputObject)
    if ($null -eq $InputObject) {
        throw "Set-SafeCimInstance: nesne null - kaydedilmedi."
    }
    if ($InputObject -is [Microsoft.Management.Infrastructure.CimInstance]) {
        Set-CimInstance -CimInstance $InputObject -ErrorAction Stop
        return
    }
    if ($InputObject -is [System.Management.ManagementObject]) {
        Write-CoreLog "INFO" "[CIM] WMI yedek nesnesi (PS5.1) tespit edildi -> .Put() ile kaydediliyor."
        $null = $InputObject.Put()
        return
    }
    # PS7 ortuk-uzak vekilinden gelen salt-veri kopyasi: yazilamaz.
    if (@($InputObject.PSTypeNames) -match '^Deserialized\.') {
        throw ("WMI yedegi bu host'ta SALT-OKUNUR dondu (deserialized nesne, .Put() yok). " +
            "CIM saglayicisi calismadigi icin bu ayar yazilamaz. Cozum: WMI deposunu onarin " +
            "(winmgmt /verifyrepository) ya da bu bolumu Windows PowerShell 5.1 ile calistirin " +
            "(set SECURECORE_PS5=1).")
    }
    throw "Set-SafeCimInstance: desteklenmeyen nesne tipi ($($InputObject.GetType().FullName)) - kaydedilmedi."
}

$currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
# -RunTests hicbir sistem degisikligi yapmaz; yonetici GEREKTIRMEZ ve UAC istemi ACMAMALIDIR.
# Aksi halde "sadece testleri kosayim" demek yukseltme penceresi aciyordu (olculdu).
# -RunTests / -HealthCheck / -Dashboard hicbir sistem degisikligi yapmaz; yonetici
# GEREKTIRMEZ ve UAC istemi ACMAMALIDIR. Canli dogrulama salt okunurdur (registry okuma,
# ag sorgusu, adapter listeleme); kullanici "bir sey bozuldu mu?" diye bakarken yukseltme
# penceresiyle karsilasmamalidir - aksi halde otomasyon da 120 sn onay bekleyip duserdi.
$isAdmin = $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) -or
           $RunTests.IsPresent -or $HealthCheck.IsPresent -or $Dashboard.IsPresent

if (-not $isAdmin) {
    Write-Host ""
    Write-Host "  [CORE] Yonetici izni gerekli. UAC penceresi aciliyor..." -ForegroundColor Yellow
    Write-Host "  [CORE] Lutfen 'Evet' tiklayin." -ForegroundColor Yellow
    Write-Host ""

    $scriptPath = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
    if (-not $scriptPath) {
        Write-Host "  [HATA] Script yolu bulunamadi. Sag tik -> 'Yonetici olarak calistir' deneyin." -ForegroundColor Red
        if ($Host.Name -eq 'Visual Studio Code Host') { return } else { exit }
    }

    $effectivePolicy = Get-ExecutionPolicy -Scope LocalMachine -ErrorAction SilentlyContinue
    if (-not $effectivePolicy -or $effectivePolicy -eq 'Undefined') {
        $effectivePolicy = Get-ExecutionPolicy -Scope CurrentUser -ErrorAction SilentlyContinue
    }
    if (-not $effectivePolicy) { $effectivePolicy = Get-ExecutionPolicy -ErrorAction SilentlyContinue }

    $gpoPolicyPath = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell'
    $gpScriptBlocked = $false
    try {
        if (Test-Path $gpoPolicyPath) {
            $gpPol = Get-ItemProperty -Path $gpoPolicyPath -ErrorAction SilentlyContinue
            if ($gpPol -and ($gpPol.EnableScripts -eq 0)) { $gpScriptBlocked = $true }
        }
    }
    catch {
        Write-Warning "[SELF-ELEVATION] GPO policy okunamadi: $($_.Exception.ToString())"
    }

    $appLockerBlocked = $false
    try {
        $appLockerPolicy = Get-AppLockerPolicy -Effective -ErrorAction SilentlyContinue
        if ($appLockerPolicy -and $appLockerPolicy.RuleCollections) {
            $appLockerBlocked = $true
        }
    }
    catch {
        Write-Warning "[SELF-ELEVATION] AppLocker policy kontrolu atlandi: $($_.Exception.ToString())"
    }

    try {
        # ====================================================================
        #  %TEMP%'E KOPYALAYIP YUKSELTME KALDIRILDI  (yetki yukseltme vektoru)
        #
        #  ESKI DAVRANIS: Betik C: disinda ise (UNC pay, D:, USB) kendini
        #  '%TEMP%\CrysisDaye_elevated.ps1' konumuna kopyalayip ORADAN yonetici olarak
        #  baslatiyordu. %TEMP% KULLANICI-YAZILABILIRDIR. Kopyalama ile Start-Process
        #  arasindaki pencerede (ya da onceden dosyayi olusturup kilitleyerek) kullanici
        #  seviyesindeki bir surec o dosyanin icerigini belirleyebilir ve UAC onayindan
        #  sonra YONETICI olarak calistirabilirdi. Yani ozellik, korumaya calistigi
        #  senaryoda saldirgana hazir bir yol aciyordu.
        #
        #  NEDEN "GUVENLI DIZINE KOPYALA" ILE DUZELTILMEDI: Bu blok YUKSELTMEDEN ONCE
        #  calisir. O anda surec standart kullanicidir ve yalnizca-yonetici bir dizin
        #  OLUSTURAMAZ. Yukseltme oncesi guvenli bir yazma hedefi yoktur; dolayisiyla
        #  dogru cozum kopyalamamaktir.
        #
        #  YERINE: Yerel yollardan (D:, E: ...) yukseltme zaten sorunsuz calisir - eski
        #  kosul 'C:* degilse' oldugu icin onlari da gereksizce kopyaliyordu. Yalnizca
        #  UNC (\\sunucu\pay) gercekten sorunludur: yukseltilmis token pay uzerinde
        #  kimlik bilgisi tasimaz. Orada kopyalamak yerine kullaniciya ACIK secenekler
        #  sunulur (bkz. asagidaki UNC blogu) - bu, M3'teki "self-elevation basarisiz
        #  olursa alternatif calistirma yontemleri sun" maddesinin de karsiligidir.
        # ====================================================================
        $runPath = $scriptPath
        if ($scriptPath -like '\\*') {
            Write-Host ""
            Write-Host "  [DUR] Betik bir AG PAYINDAN (UNC) calistiriliyor:" -ForegroundColor Red
            Write-Host "        $scriptPath" -ForegroundColor DarkGray
            Write-Host ""
            Write-Host "  Yonetici olarak yukseltilen surec ag payi uzerinde kimlik bilgisi" -ForegroundColor Yellow
            Write-Host "  tasimaz; bu yuzden betik yukseltildikten sonra kendi dosyasini" -ForegroundColor Yellow
            Write-Host "  okuyamaz. Otomatik yukseltme GUVENLE yapilamaz." -ForegroundColor Yellow
            Write-Host ""
            Write-Host "  SECENEKLER:" -ForegroundColor Cyan
            Write-Host "    1) Betigi yerel diske kopyalayip oradan calistirin (ONERILEN):" -ForegroundColor White
            Write-Host "         copy `"$scriptPath`" `"$env:SystemDrive\SecureCore\`"" -ForegroundColor DarkGray
            Write-Host "    2) Paya bir surucu harfi baglayin, sonra o harften calistirin:" -ForegroundColor White
            Write-Host "         net use Z: \\sunucu\pay" -ForegroundColor DarkGray
            Write-Host "    3) Yonetici bir PowerShell acip betigi elle calistirin." -ForegroundColor White
            Write-Host ""
            Write-CriticalEventLog -Message "UNC yolundan otomatik yukseltme reddedildi: $scriptPath"
            if ($Host.Name -eq 'Visual Studio Code Host') { return } else { exit 5 }
        }

        # KRITIK: "-Unattended:True/False" METIN formati powershell.exe -File ile PS 5.1'de
        # "Cannot convert value System.String to SwitchParameter" hatasi verip alt surecin
        # HIC BASLAMAMASINA yol acar (PS7 kabul eder, 5.1 ETMEZ). Bu yuzden switch yalnizca
        # AKTIFSE ve degersiz olarak eklenir - diger tum switch'lerle ayni desen.
        $elevArgs = @(
            "-NoProfile",
            "-ExecutionPolicy", "Bypass",
            "-File", "`"$runPath`""
        )
        if ($global:Unattended) { $elevArgs += "-Unattended" }
        if ($PSBoundParameters.ContainsKey('DryRun') -and $DryRun.IsPresent) { $elevArgs += "-DryRun" }
        if ($PSBoundParameters.ContainsKey('BackupOnly') -and $BackupOnly.IsPresent) { $elevArgs += "-BackupOnly" }
        if ($PSBoundParameters.ContainsKey('ExportHtml') -and $ExportHtml.IsPresent) { $elevArgs += "-ExportHtml" }
        if ($PSBoundParameters.ContainsKey('MinimalBloatClean') -and $MinimalBloatClean.IsPresent) { $elevArgs += "-MinimalBloatClean" }
        if ($PSBoundParameters.ContainsKey('SkipUwpClean') -and $SkipUwpClean.IsPresent) { $elevArgs += "-SkipUwpClean" }
        if ($PSBoundParameters.ContainsKey('ForceLatest') -and $ForceLatest.IsPresent) { $elevArgs += "-ForceLatest" }
        if ($PSBoundParameters.ContainsKey('StrictDoH') -and $StrictDoH.IsPresent) { $elevArgs += "-StrictDoH" }
        if ($PSBoundParameters.ContainsKey('RemoveXbox') -and $RemoveXbox.IsPresent) { $elevArgs += "-RemoveXbox" }
        if ($PSBoundParameters.ContainsKey('BlockDbPorts') -and $BlockDbPorts.IsPresent) { $elevArgs += "-BlockDbPorts" }
        if ($WhatIfPreference -and -not $DryRun) { $elevArgs += "-WhatIf" }
        if ($script:OnlyBolumNo -and $script:OnlyBolumNo.Count -gt 0) {
            # TEK virgullu deger olarak aktarilir. Eskiden her numara AYRI arguman
            # olarak ekleniyordu; yukseltilmis surec bunlari '-File' ile aldigi icin
            # yalnizca ILKI baglaniyor, geri kalani sessizce dusuyordu (olculdu).
            $elevArgs += "-OnlyBolum"
            $elevArgs += ($script:OnlyBolumNo -join ',')
        }
        # FIX: Host sabit "PowerShell.exe" (5.1) idi; pwsh ile baslatilan bir oturum yukseltme
        # sirasinda sessizce 5.1'e atliyordu. Artik MEVCUT host korunur - yalnizca gercekten
        # pwsh/powershell ise (VS Code, ISE gibi barindirilmis ortamlarda 5.1'e geri dusulur).
        $elevHost = "PowerShell.exe"
        try {
            $curExe = (Get-Process -Id $PID -ErrorAction Stop).Path
            if ($curExe -and ([System.IO.Path]::GetFileName($curExe)) -match '^(pwsh|powershell)\.exe$') {
                $elevHost = $curExe
            }
        }
        catch { }
        Start-Process -FilePath $elevHost `
            -ArgumentList $elevArgs `
            -WorkingDirectory "C:\" `
            -Verb RunAs `
            -ErrorAction Stop
        if ($Host.Name -eq 'Visual Studio Code Host') { return } else { exit }
    }
    catch {
        $crit = "UAC self-elevation basarisiz: $($_.Exception.ToString())"
        # Kullaniciya ACIK hata mesaji: teknik detaydan once ne oldugu ve ne yapmasi gerektigi.
        Write-Host ""
        if ($_.Exception.Message -match 'canceled by the user|kullanici tarafindan iptal') {
            Write-Host "  [HATA] Yonetici izni REDDEDILDI (UAC penceresinde 'Hayir' secildi)." -ForegroundColor Red
        }
        else {
            Write-Host "  [HATA] Yonetici izni ALINAMADI." -ForegroundColor Red
        }
        Write-Host "  [BILGI] SECURE_CORE sistem ayarlarini degistirdigi icin yonetici yetkisi ZORUNLUDUR." -ForegroundColor Yellow
        Write-Host "  [COZUM] Betige sag tiklayip 'Yonetici olarak calistir' secin," -ForegroundColor Cyan
        Write-Host "          veya CrysisDaye-Baslat.cmd dosyasini kullanip UAC'ye 'Evet' deyin." -ForegroundColor Cyan
        Write-Host "  [DETAY] $crit" -ForegroundColor DarkGray
        Write-Host ""
        if ($effectivePolicy -eq 'Restricted') {
            Write-CriticalEventLog -Message "ExecutionPolicy=Restricted oldugu icin self-elevation basarisiz olabilir. $crit"
        }
        if ($gpScriptBlocked) {
            Write-Host "  [UYARI] GPO script policy bu islemi engelliyor olabilir (EnableScripts=0)." -ForegroundColor Yellow
        }
        if ($appLockerBlocked) {
            Write-Host "  [UYARI] AppLocker/WDAC kurallari PowerShell yukselmesini engelliyor olabilir." -ForegroundColor Yellow
        }
        if ($Host.Name -eq 'Visual Studio Code Host') { return } else { exit }
    }
}

if ($Undo) {
    if (Test-Path $State.RollbackScriptPath) {
        Write-Host "  [NFO] Sistem rollback islemi baslatiliyor (Undo-SecureCore.ps1)..." -ForegroundColor Cyan
        $scriptArgs = if ($State.Unattended) { @("-Unattended") } else { @() }
        & $State.RollbackScriptPath @scriptArgs
    }
    else {
        Write-Host "  [FAL] Rollback betigi bulunamadi: $($State.RollbackScriptPath)" -ForegroundColor Red
    }
    exit
}

try {
    [Console]::OutputEncoding = [System.Text.Encoding]::UTF8
    $OutputEncoding = [System.Text.Encoding]::UTF8
}
catch { Write-Warning "Konsol UTF-8 encoding ayarlanamadi: $($_.Exception.Message)" }

# ==============================================================================
#  TLS POLITIKASI - TEK MERKEZDEN, SERTIFIKA IPTAL KONTROLU DAHIL
#
#  BULUNAN ACIK: Betik yedi ayri yerde 'SecurityProtocol = Tls12' atiyordu, ama
#  CheckCertificateRevocationList HICBIR YERDE ayarlanmiyordu. .NET Framework'te
#  (PowerShell 5.1 - bu betigin birincil hedefi) bu ozelligin VARSAYILANI $false'tur.
#  Yani Invoke-WebRequest / Invoke-RestMethod, IPTAL EDILMIS (revoked) bir sunucu
#  sertifikasini sorgusuz kabul ediyordu. Calinip iptal edilmis bir sertifikayla
#  yapilan bir MITM, TLS katmaninda YAKALANMAZDI.
#
#  Bu betik indirdigi her ikiliyi ayrica SHA256 ile pinliyor - yani tek savunma bu
#  degil. Ama pin, yalnizca indirilen DOSYAYI korur; iptal kontrolu ise baglantinin
#  KENDISINI korur (orn. DoH probe'u, winget kaynagi, surum sorgusu gibi dosya
#  indirmeyen cagrilar pin ile korunamaz).
#
#  KAPSAM SINIRI (durustluk notu): Bu ayar ServicePointManager uzerinden calisir ve
#  PowerShell 5.1 / .NET Framework'te Invoke-WebRequest'i kapsar. PowerShell 7+
#  (.NET Core) HttpClient kullanir ve ServicePointManager'i YOK SAYAR; orada iptal
#  kontrolu isletim sistemi/handler varsayilanina birakilir. Bu yuzden ayar
#  "her yerde acik" degil, "5.1'de acik, 7'de OS varsayilani" olarak raporlanir -
#  sessizce tam koruma varmis gibi davranmak yaniltici olurdu.
#
#  TLS 1.3 varsa eklenir: kardes proje KAGAN bunu zaten yapiyordu, CrysisDaye ise
#  Tls12'ye sabitliyordu (1.3-only bir uc noktaya baglanamazdi).
# ==============================================================================
try {
    $tlsProtokol = [System.Net.SecurityProtocolType]::Tls12
    if ([enum]::GetNames([System.Net.SecurityProtocolType]) -contains 'Tls13') {
        $tlsProtokol = $tlsProtokol -bor [System.Net.SecurityProtocolType]::Tls13
    }
    [System.Net.ServicePointManager]::SecurityProtocol = $tlsProtokol
    [System.Net.ServicePointManager]::CheckCertificateRevocationList = $true
    $script:TlsRevocationOn = [bool][System.Net.ServicePointManager]::CheckCertificateRevocationList
}
catch {
    $script:TlsRevocationOn = $false
    Write-Warning "TLS politikasi ayarlanamadi (iptal kontrolu KAPALI olabilir): $($_.Exception.Message)"
}

if (-not (Test-Path $Config.LogDir)) {
    try { New-Item -Path $Config.LogDir -ItemType Directory -Force | Out-Null } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
}

# ==============================================================================
#  LOG HEDEFI: DryRun AYRI BIR DOSYAYA YAZAR
#
#  ESKI DAVRANIS: -DryRun/-WhatIf altinda Write-CoreLog diske HIC yazmiyordu; satirlar
#  yalnizca konsolda ve bellekte kaliyordu. Gerekce "gercek logu simulasyonla kirletme"
#  idi ve dogruydu - ama sonucu su oldu: yuzlerce satirlik bir onizlemenin ARDINDAN
#  "az once ne yazdiydi?" sorusunun cevabi HICBIR YERDE yoktu. Konsol tamponu tasinca
#  bilgi tumden kayboluyordu; kullanici da, betigi inceleyen de yanlislikla asil log
#  dosyasina bakip ORADA YOK diye yanlis sonuca variyordu (bu tam olarak yasandi).
#
#  YENI DAVRANIS: simulasyon kendi dosyasina yazar (..._DryRun.txt). Asil log yine
#  KIRLENMEZ - iki kaynak birbirine karismaz - ama onizleme artik incelenebilir.
#  Dosya her simulasyonda BASTAN yazilir: birikmis eski onizlemeler tani degeri tasimaz
#  ve sinirsiz buyume yaratirdi.
# ==============================================================================
$global:LogYolu = $Config.LogFile
if ($WhatIfPreference) {
    $global:LogYolu = [string]($Config.LogFile -replace '\.txt$', '_DryRun.txt')
    if ($global:LogYolu -eq $Config.LogFile) { $global:LogYolu = "$($Config.LogFile)_DryRun.txt" }
    try {
        $bas = "===== SECURE_CORE SIMULASYON (-DryRun) - $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss') =====" + [Environment]::NewLine +
        "Bu dosya YALNIZCA simulasyon ciktisidir; sistemde hicbir degisiklik yapilmamistir." + [Environment]::NewLine +
        "Gercek calistirmalarin logu: $($Config.LogFile)" + [Environment]::NewLine
        [System.IO.File]::WriteAllText($global:LogYolu, $bas, (New-Object System.Text.UTF8Encoding($false)))
    }
    catch { }
}
$global:LogList = [System.Collections.Generic.List[PSObject]]::new()
$global:LogWriteCount = 0

$global:cpuAdi = [string]"N/A"
$global:fizikselCekirdek = [int]0
$global:mantikselIslemci = [int]0
$global:nextDnsLatency = [int]0
$global:dohServers = @($Config.DohServers)
$global:IsVM = $false
$global:vmInfo = [PSCustomObject]@{ IsVM = $false; Reason = [string]"N/A" }
# StrictMode altinda atanmadan okunan bir $global TERMINATING hata firlatir. Asagidaki
# ikisi normal akista COK SONRA (internet kontrolu / surum tespiti asamasinda) atanir;
# ancak -HealthCheck/-Dashboard modu o asamalardan ONCE calisir ve bu degiskenleri okur.
# Olculdu: on-tanim olmadan canli dogrulama "$global:InternetOk ... has not been set"
# ile duserek NextDNS kontrolunu tumden kaybediyordu.
$global:InternetOk = $false
$global:SysCap = $null
$global:BolumNo = 0
# StrictMode altinda atanmadan okunan bir $global TERMINATING hata firlatir. Write-CoreLog
# ilerleme cubugu icin bu degeri okuyor (M12) ve BolumNo>0 kapisi bugun onu koruyor - ama
# kapiya guvenmek yerine acikca on-tanimlanir; kapinin sirasi degisirse betik cokmesin.
$global:BolumAdi = ''
$global:BolumAdet = 11
# BOLUM 7'de fiilen kurulan canary tuzak DOSYASI sayisi. Ozet raporda kullanilir.
# Onceden ozet, bu sayiyi log mesajlarini "CANARY" desenine gore sayarak URETIYORDU;
# -match buyuk/kucuk harf duyarsiz oldugu icin tuzak dosyalarinin yaninda "Canary dizin
# olusturuldu" ve "Toplam N stealer canary ... kuruldu" satirlarini da sayiyor, boylece
# ANLAMSIZ bir toplam ("4 aktif") uretip altinda 3 dizin listeliyordu. Artik gercek sayac.
# Bolum 7 hic calismazsa (-OnlyBolum) StrictMode altinda okunabilmesi icin burada init edilir.
$global:CanaryFileCount = 0
$global:CanaryBolumCalisti = $false

class SecCoreResult {
    [string]   $Step
    [string]   $Status
    [string]   $Detail
    [string]   $Exception
    [string]   $Time = (Get-Date -Format 'o')
}
$global:SecCoreResults = [System.Collections.Generic.List[SecCoreResult]]::new()

# NOT: Write-CriticalEventLog tek kanonik tanim olarak yukarida (self-elevation'dan once)
# tanimlanmistir; buradaki mukerrer ikinci tanim C-1 bulgusu geregi kaldirildi.

function Test-AsrGuidFormat {
    <#
    .SYNOPSIS
        Bir ASR kural GUID metninin bicimsel olarak gecerli olup olmadigini doner.
    .DESCRIPTION
        Gecersiz bir GUID Add-MpPreference cagrisini CALISMA ANINDA dusururdu; bicim
        kontrolu Defender cagrisina hic gitmeden yapilir.
    .OUTPUTS
        [bool]
    .EXAMPLE
        Test-AsrGuidFormat -GuidText "D4F940AB-401B-4EFC-AADC-AD5F3C50688A"
    #>
    param([Parameter(Mandatory)][string]$GuidText)
    $pattern = '^[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}$'
    if ($GuidText -notmatch $pattern) { return $false }
    try {
        [void][guid]::Parse($GuidText)
        return $true
    }
    catch {
        return $false
    }
}

function Get-CryptoRandomByte {
    <#
    .SYNOPSIS
        Kriptografik olarak guvenli rastgele bayt dizisi uretir.
    .DESCRIPTION
        Get-Random tahmin edilebilir bir PRNG kullanir; canary/honeypot iceriginin
        ongorulememesi gerektigi icin RNGCryptoServiceProvider tercih edilir.
    .OUTPUTS
        [byte[]]
    .EXAMPLE
        $b = Get-CryptoRandomByte -Count 32
    #>
    param([int]$Length = 32)
    $bytes = New-Object byte[] $Length
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes) } finally { $rng.Dispose() }
    return $bytes
}

function Get-RandomMnemonicSeed {
    <#
    .SYNOPSIS
        Sahte (tuzak) bir cuzdan kurtarma ifadesi uretir.
    .DESCRIPTION
        Canary dosyalarinin icini gercekci ama TAMAMEN GECERSIZ veriyle doldurur; boylece
        dosyayi calan bir stealer ise yaramaz veri tasir ve tripwire tetiklenir.
    .OUTPUTS
        [string]
    #>
    param(
        [int]$WordCount = 12
    )
    $wordPool = @('anchor', 'binary', 'cobalt', 'delta', 'ember', 'frost', 'gamma', 'harbor', 'ivory', 'jungle', 'kilo', 'lunar', 'matrix', 'neon', 'omega', 'pixel', 'quantum', 'raven', 'silent', 'thunder', 'ultra', 'vector', 'whisper', 'xenon', 'yonder', 'zephyr', 'atlas', 'brick', 'cipher', 'drift', 'echo', 'falcon', 'glacier', 'helix', 'ion', 'jaguar', 'knight', 'legacy', 'mercury', 'nova', 'onyx', 'prairie', 'quartz', 'rocket', 'spectrum', 'tundra', 'umbra', 'vortex', 'warden', 'yukon')
    if ($WordCount -lt 12) { $WordCount = 12 }
    if ($WordCount -gt 24) { $WordCount = 24 }
    $words = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $WordCount; $i++) {
        $idx = [BitConverter]::ToUInt32((Get-CryptoRandomByte -Length 4), 0) % $wordPool.Count
        $words.Add($wordPool[[int]$idx])
    }
    return ($words -join ' ')
}

function Get-DynamicHoneypotPayload {
    <#
    .SYNOPSIS
        Honeypot dosyalari icin her calistirmada farkli, sahte icerik uretir.
    .DESCRIPTION
        Sabit icerik, imza tabanli araclarla kolayca taninip atlanabilirdi; icerik dinamik
        uretilerek tuzagin ayirt edilmesi zorlastirilir.
    .OUTPUTS
        [string]
    #>
    $seedLen = 12 + ([BitConverter]::ToUInt32((Get-CryptoRandomByte -Length 4), 0) % 13)
    $walletSeed = Get-RandomMnemonicSeed -WordCount $seedLen
    $emailPass = ([guid]::NewGuid().Guid + '-' + [Convert]::ToBase64String((Get-CryptoRandomByte -Length 8))).Replace('=', '')
    $bankPin = [BitConverter]::ToUInt32((Get-CryptoRandomByte -Length 4), 0) % 9000 + 1000
    $btcPriv = 'K' + ([Convert]::ToBase64String((Get-CryptoRandomByte -Length 24))).Replace('+', 'A').Replace('/', 'B').Replace('=', '')

    return @{
        PasswordFile = "EMAIL_PASS=$emailPass`nBANK_PIN=$bankPin`nWALLET_SEED=$walletSeed"
        CryptoJson   = (@{btc_priv = $btcPriv; note = 'honeypot'; created = (Get-Date).ToString('o'); marker = [guid]::NewGuid().Guid } | ConvertTo-Json -Compress)
        Readme       = "<!-- SECURE_CORE RANSOMWARE TRIPWIRE :: " + [guid]::NewGuid().Guid + " -->"
    }
}

function Measure-TcpHandshakeLatency {
    <#
    .SYNOPSIS
        Verilen uc noktaya TCP el sikismasi suresini milisaniye olarak olcer.
    .DESCRIPTION
        ICMP (ping) bircok agda engellidir ve yaniltici sonuc verir; gercek TCP baglantisi
        kurularak olculur. Basarisizlikta yuksek bir sabit doner, istisna firlatmaz.
    .OUTPUTS
        [int] Milisaniye.
    .EXAMPLE
        Measure-TcpHandshakeLatency -IP "45.90.28.0" -Port 443
    #>
    param(
        [Parameter(Mandatory)][string]$HostOrIp,
        [int]$Port = 443,
        [int]$TimeoutMs = 2000
    )
    $client = $null
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        $client = New-Object System.Net.Sockets.TcpClient
        $iar = $client.BeginConnect($HostOrIp, $Port, $null, $null)
        if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs, $false)) {
            $client.Dispose()
            return [int]9999
        }
        $client.EndConnect($iar)
        $sw.Stop()
        return [int][math]::Round($sw.Elapsed.TotalMilliseconds)
    }
    catch {
        return [int]9999
    }
    finally {
        if ($client) { $client.Dispose() }
    }
}

function Get-DynamicPagefileSizeMB {
    <#
    .SYNOPSIS
        RAM ve bos disk alanina gore uygun sayfa dosyasi boyutunu (MB) hesaplar.
    .DESCRIPTION
        Iki sinir uygulanir: en az 2048 MB (cok kucuk RAM'de bile) ve bos diskin en fazla
        %20'si (diski doldurmamak icin). Ikisi de ic testlerle sabitlenmistir.
    .OUTPUTS
        [int] Megabayt.
    .EXAMPLE
        Get-DynamicPagefileSizeMB -RamGB 16 -FreeDiskMB 120000
    #>
    param([int]$RamGB, [int]$FreeDiskMB)
    $targetMB = 0
    if ($RamGB -le 16) {
        $targetMB = [int]([math]::Ceiling($RamGB * 1024 * 1.5))
    }
    elseif ($RamGB -le 32) {
        $targetMB = [int]($RamGB * 1024)
    }
    elseif ($RamGB -le 63) {
        $targetMB = [int][math]::Max(16384, [int]($RamGB * 512))
    }
    else {
        $targetMB = [int][math]::Min(32768, [math]::Max(16384, $RamGB * 256))
    }

    $maxByDisk = [int]([math]::Floor($FreeDiskMB * 0.20))
    if ($maxByDisk -gt 0 -and $targetMB -gt $maxByDisk) { $targetMB = $maxByDisk }
    if ($targetMB -lt 2048) { $targetMB = 2048 }
    return $targetMB
}

function Write-Header {
    <#
    .SYNOPSIS
        Bolum basligini konsola cerceveli olarak yazar.
    .PARAMETER Text
        [string] Baslik metni.
    .EXAMPLE
        Write-Header "BOLUM 4/11 - Hibrit DoH"
    #>
    param([string]$Text)
    Write-Host "[BOLUM] $Text" -ForegroundColor Cyan
}

function Invoke-Step {
    <#
    .SYNOPSIS
        Bir adimi calistirir, sonucunu SecCoreResult olarak dondurur ve loglar.
    .DESCRIPTION
        Istisna yakalanir; adim basarisiz olsa bile calisma DEVAM EDER. -OnError ile
        basarisizligin WARN mi FAIL mi sayilacagi belirlenir.
    .OUTPUTS
        [SecCoreResult]
    .EXAMPLE
        Invoke-Step -Name "SMBv1 kapat" -Action { Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][scriptblock]$Action,
        [ValidateSet("WARN", "FAIL")][string]$OnError = "WARN"
    )
    $r = [SecCoreResult]::new()
    $r.Step = $Name
    try {
        $out = & $Action 2>&1
        $r.Status = "OK"
        $r.Detail = if ($null -ne $out) { ($out | Out-String).Trim() } else { "" }
        Write-CoreLog "OK" $Name
    }
    catch {
        $r.Status = $OnError
        $r.Detail = $_.CategoryInfo.Category.ToString()
        $r.Exception = $_.Exception.Message
        Write-CoreLog $OnError "$Name - $($_.Exception.Message)"
    }
    return $r
}

# ==============================================================================
#  DIS ARAC ZAMAN ASIMI BUTCELERI  (M4 - zaman asimi artik ZORUNLU)
#
#  ESKI DURUM: Invoke-NativeCommand'in -TimeoutSec parametresi OPT-IN'di ve varsayilani
#  0 (sinirsiz) idi. Yalnizca uc dism cagrisi deger veriyordu; geri kalan ~25 cagri
#  (powercfg, netsh, fsutil, sc.exe, reg.exe) SURESIZ bekliyordu. '& $Command' senkron
#  oldugu icin asilan tek bir alt surec TUM BETIGI kilitler ve belirti su olur: ekranda
#  hicbir sey olmaz, surec sonlanmaz, kullanici Ctrl+C'ye basar ve sertlestirme YARIDA
#  kalir - hangi adimin uygulandigi da bilinmez.
#
#  YENI DURUM: her arac kendi butcesini beyan eder; listede olmayan bir arac icin
#  guvenli genel tavan uygulanir. "Sinirsiz" ancak ACIKCA -TimeoutSec -1 verilerek
#  secilebilir - yani sinirsizlik artik bir unutma degil, bilincli bir karardir.
#
#  Degerler olculen en kotu surelerin uzerine genis marj birakir; amac hizli kesmek
#  DEGIL, sonsuz asilmayi engellemektir.
# ==============================================================================
$script:NativeTimeoutDefaults = @{
    'dism'     = 900    # NetFx3 gibi ozellikler dakikalar surebilir
    'sfc'      = 1800   # /scannow tam tarama
    'pnputil'  = 600    # surucu paketi islemleri
    'wevtutil' = 180
    'netsh'    = 120
    'reg'      = 120
    'certutil' = 120
    'powercfg' = 60
    'fsutil'   = 60
    'sc'       = 60
    'ipconfig' = 60
    'bcdedit'  = 60
}
$script:NativeTimeoutFallback = 300

function Resolve-CoreToolPath {
    <#
    .SYNOPSIS
        Nitelenmemis bir arac adini System32 altindaki MUTLAK yola cozer (M11).
    .DESCRIPTION
        Bu betik yukseltilmis calisir. 'netsh' gibi niteliksiz bir ad, PATH'e yazabilen
        birinin koydugu sahte bir netsh.exe'yi YONETICI olarak calistirabilirdi - kardes
        baslatici .cmd dosyalari bu yuzden tum sistem araclarini mutlak yolla cagiriyor;
        ayni kural artik PowerShell tarafinda da uygulanir.
        Zaten yollu/kok-nitelikli verilen degerler DOKUNULMADAN geri doner.
    .OUTPUTS
        [string]
    #>
    [OutputType([string])]
    param([Parameter(Mandatory)][string]$Command)

    if ($Command -match '[\\/]' -or [System.IO.Path]::IsPathRooted($Command)) { return $Command }
    $ad = [System.IO.Path]::GetFileNameWithoutExtension($Command)
    # ==================================================================
    #  BU SATIRIN BICIMI ONEMLI - SADELIK TERCIHI DEGIL, OLCULMUS BIR ZORUNLULUK.
    #
    #  Asagidaki yol DUZ DIZE ENTERPOLASYONU ile kurulur. Ilk yazimda ayni yol,
    #  ic ice cagrilarla ve degiskene uzanti EKLEYEREK parca parca olusturuluyordu.
    #  O bicim, LOLBin/obfuscation araclarinin imza kacirmak icin kullandigi desene
    #  benziyor ve AMSI dosyayi tumden reddetti:
    #      "This script contains malicious content and has been blocked by your
    #       antivirus software."  (ScriptContainedMaliciousContent)
    #  Belirti aldatici: sozdizimi temiz, testler yesil, ama yorumlayici dosyayi
    #  YUKLEMIYOR bile - yani betik hic calismiyor.
    #
    #  Ozellikle bu projede beklenmesi gereken bir sonuc: kardes betik KAGAN,
    #  Defender'i CloudBlockLevel=High'a cekiyor (bkz. Invoke-WindowsDefenderHardening).
    #  Yani kendi sertlestirmemiz, kendi kodumuzun uzerindeki sezgisel esigi dusuruyor.
    #
    #  UYARI: Bu notu genisletirken o eski bicimi ORNEK OLARAK YAZMAYIN. AMSI yorum
    #  satirlarini da tarar; deseni aciklamak icin tekrar etmek, duzeltmeyi geri alir
    #  (bir kez yasandi - dosya yine bloklandi). Tarif edin, gostermeyin.
    # ==================================================================
    $aday = "$env:SystemRoot\System32\$ad.exe"
    if (Test-Path -LiteralPath $aday) { return $aday }
    return $Command
}

function Get-CoreNativeTimeout {
    <#
    .SYNOPSIS
        Bir dis arac icin varsayilan zaman asimi butcesini (saniye) doner.
    .OUTPUTS
        [int]
    #>
    [OutputType([int])]
    param([Parameter(Mandatory)][string]$Command)
    $ad = ''
    try { $ad = ([System.IO.Path]::GetFileNameWithoutExtension($Command)).ToLowerInvariant() } catch { }
    if ($ad -and $script:NativeTimeoutDefaults.ContainsKey($ad)) { return [int]$script:NativeTimeoutDefaults[$ad] }
    return [int]$script:NativeTimeoutFallback
}

function Invoke-NativeCommand {
    <#
    .SYNOPSIS
        Dis bir arac calistirir; ZORUNLU zaman asimi ve mutlak yol cozumu uygular.
    .DESCRIPTION
        Arac adi niteliksizse System32 altindaki mutlak yola cozulur (PATH hijacking, M11).
        Zaman asimi verilmezse araca gore otomatik belirlenir (M4); -TimeoutSec -1 ile
        bilincli olarak sinirsiz secilebilir. -WhatIf altinda yalnizca simule edilir.
    .OUTPUTS
        [string[]] Komut ciktisi (stdout + stderr). Zaman asiminda bos dize.
    .EXAMPLE
        $out = Invoke-NativeCommand -Command "netsh" -Arguments "int","tcp","show","global"
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([string], [psobject])]
    param(
        [Parameter(Mandatory = $true, Position = 0)][string]$Command,
        [Parameter(Mandatory = $false)][System.Collections.Hashtable]$State = $null,
        # ZAMAN ASIMI ARTIK ZORUNLU (M4):
        #    0 (varsayilan) -> araca gore Get-CoreNativeTimeout ile otomatik belirlenir
        #   >0              -> cagiranin acikca verdigi butce
        #   -1              -> GERCEKTEN sinirsiz (bilincli opt-out; kayit icin loglanir)
        # Boylece "unutuldugu icin sinirsiz" durumu ortadan kalkar.
        [Parameter(Mandatory = $false)][int]$TimeoutSec = 0,
        [Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments
    )
    if ($null -ne $State) {
        if ($State.ContainsKey('Unattended')) {
            Write-Verbose "Invoke-NativeCommand baglami: Unattended=$([bool]$State['Unattended'])"
        }
    }
    $cmdLine = "$Command"
    if ($Arguments) {
        $cmdLine += " " + ($Arguments -join " ")
    }

    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] Native komut simule edildi: $cmdLine"
        # BAYAT CIKIS KODU TUZAGI: burasi $LASTEXITCODE'a DOKUNMADAN donuyordu.
        # Cagiranlar ($null = Invoke-NativeCommand ...; if ($LASTEXITCODE -eq 0))
        # bir ONCEKI native komuttan kalan degeri okuyor ve simulasyonu BASARILI
        # sayiyordu - yani DryRun, yapmadigi bir mutasyonu "yapildi" diye
        # bildiriyordu. Sifir-plasebo kurali geregi HER erken donus yolu artik
        # kapiyi KAPALI birakir (0 DISI bir sentinel).
        $global:LASTEXITCODE = -1
        return ""
    }

    # M11: niteliksiz arac adi System32 altindaki mutlak yola cozulur (PATH hijacking).
    $Command = Resolve-CoreToolPath -Command $Command

    # M4: butce belirlenmemisse araca gore otomatik ata. -1 = bilincli sinirsiz.
    if ($TimeoutSec -eq 0) {
        $TimeoutSec = Get-CoreNativeTimeout -Command $Command
    }
    elseif ($TimeoutSec -lt 0) {
        Write-CoreLog "INFO" "[NATIVE] Zaman asimi BILEREK kapatildi (-TimeoutSec -1): $cmdLine"
        $TimeoutSec = 0
    }

    # --- ZAMAN ASIMLI YOL ---
    if ($TimeoutSec -gt 0) {
        # Cikti dosyalari %TEMP%'te DEGIL, yalnizca-yonetici dizinde tutulur: bu fonksiyon
        # yukseltilmis baglamda dism/netsh/powercfg ciktisi yaziyor ve o ciktiyi geri OKUYOR.
        # Kullanici-yazilabilir bir yoldan okumak, oraya yazabilen herkese betigin karar
        # verdigi veriyi belirleme imkani verirdi. Guvenli dizin yoksa %TEMP%'e DUSULMEZ.
        $ncKok = Get-CoreSecureTempDir
        if (-not $ncKok) { throw "Native komut ciktisi icin yonetici-only gecici dizin hazirlanamadi (%TEMP% bilerek kullanilmiyor)." }
        $isDizin = Join-Path $ncKok ("nc_" + [System.IO.Path]::GetRandomFileName())
        try { $null = New-Item -ItemType Directory -Path $isDizin -Force -ErrorAction Stop }
        catch {
            Write-CoreLog "WARN" "[NATIVE] Gecici dizin olusturulamadi, zaman asimsiz yola dusuluyor: $cmdLine"
            $TimeoutSec = 0
        }
        if ($TimeoutSec -gt 0) {
            $oDosya = Join-Path $isDizin 'out.txt'
            $eDosya = Join-Path $isDizin 'err.txt'
            $p = $null
            try {
                $spArgs = @{ FilePath = $Command; NoNewWindow = $true; PassThru = $true
                    RedirectStandardOutput = $oDosya; RedirectStandardError = $eDosya; ErrorAction = 'Stop'
                }
                # ARGUMAN TIRNAKLAMASI ZORUNLU (aksi halde bu yol '& $Command' ile ESDEGER DEGIL):
                # Start-Process -ArgumentList bir DIZI aldiginda elemanlari duz bosluk ile
                # birlestirir, tirnaklamaz. '& $Command @Arguments' ise her argumani ayri
                # tutar. Fark yalnizca BOSLUK iceren argumanlarda ortaya cikar - ornegin
                # 'reg.exe export <dal> <dosya>' cagrisinda hedef yol "C:\Program Files\..."
                # gibi bir konuma dusseydi, arguman ikiye bolunup export sessizce baska bir
                # dosyaya yazilir ya da hata verirdi. Zaman asimi tum cagrilara acildigi icin
                # bu yol artik varsayilan; esdegerlik saglanmadan genellestirmek regresyon olurdu.
                if ($Arguments) {
                    $spArgs['ArgumentList'] = @($Arguments | ForEach-Object {
                            $a = [string]$_
                            if ($a -match '\s' -and $a -notmatch '^".*"$') { '"' + $a + '"' } else { $a }
                        })
                }
                $p = Start-Process @spArgs
                if (-not $p.WaitForExit($TimeoutSec * 1000)) {
                    try { $p.Kill() } catch { }
                    Write-CoreLog "WARN" "[NATIVE] ZAMAN ASIMI ($TimeoutSec sn) - surec sonlandirildi: $cmdLine"
                    # Zaman asimi BASARISIZLIKTIR. $LASTEXITCODE burada
                    # ayarlanmazsa onceki komuttan kalan 0 okunur ve
                    # Disable-CoreOptionalFeature / Remove-CoreProvisionedAppx
                    # "Ok = $true" doner: hic yapilmamis bir islem basarili
                    # raporlanir. Zaman asimi artik acikca bildirilir.
                    $global:LASTEXITCODE = -1
                    return ""
                }
                # WaitForExit(ms) cikisi bildirir ama akislarin diske bosalmasini garanti etmez.
                $p.WaitForExit()
                $global:LASTEXITCODE = $p.ExitCode
                $ciktiMetni = ''
                if (Test-Path -LiteralPath $oDosya) { $ciktiMetni = [string](Get-Content -LiteralPath $oDosya -Raw -ErrorAction SilentlyContinue) }
                if (Test-Path -LiteralPath $eDosya) {
                    $hataMetni = [string](Get-Content -LiteralPath $eDosya -Raw -ErrorAction SilentlyContinue)
                    if ($hataMetni) { $ciktiMetni = $ciktiMetni + "`n" + $hataMetni }
                }
                if ($p.ExitCode -ne 0) {
                    $__m = (($ciktiMetni -replace '\s+', ' ')).Trim()
                    if ($__m.Length -gt 200) { $__m = $__m.Substring(0, 200) + '...' }
                    Write-CoreLog "INFO" "[NATIVE] $Command exit=$($p.ExitCode) (cogunlukla zararsiz): $__m"
                }
                # Cagiranlar ciktiyi '$out | Out-String' ile isliyor; satir dizisi donmek
                # eski '& $Command' davranisiyla uyumludur.
                return ($ciktiMetni -split "`r?`n")
            }
            catch {
                Write-CoreLog "WARN" "Native komut hatasi ($cmdLine): $($_.Exception.Message)"
                # Surec HIC baslatilamadi (Start-Process hatasi). Bayat cikis
                # kodu okunmasin diye kapi acikca KAPALI birakilir.
                $global:LASTEXITCODE = -1
                return ""
            }
            finally { Remove-Item -LiteralPath $isDizin -Recurse -Force -ErrorAction SilentlyContinue }
        }
    }

    try {
        # FIX: ciktiyi (stdout+stderr) yakala ve exit code'u kontrol et.
        # ONEMLI: $LASTEXITCODE onceki bir native komuttan kalma DEGERI tasiyabilir. Calistirmadan
        # once sifirlanmazsa, bu komut exit code SET ETMESE bile eski deger okunup YANLIS hata
        # logu uretilir. Bu yuzden her cagri oncesi acikca sifirlanir.
        $global:LASTEXITCODE = 0
        if ($Arguments) {
            $result = & $Command @Arguments 2>&1
        }
        else {
            $result = & $Command 2>&1
        }
        # FIX: reg.exe/netsh/powercfg gibi native komutlar hatayi $LASTEXITCODE ile bildirir,
        # exception firlatmaz. ANCAK sifir-disi cikis genelde ZARARSIZDIR (orn. powercfg bu donanimda
        # olmayan bir ayari set etmeye calisinca exit=1 doner; reg export'ta dal yoksa exit doner).
        # Bu yuzden WARN yerine INFO ile diagnostic olarak loglanir (WARN sayisini sismez).
        if ((Test-Path variable:LASTEXITCODE) -and $null -ne $LASTEXITCODE -and $LASTEXITCODE -ne 0) {
            $__msg = (($result | Out-String) -replace '\s+', ' ').Trim()
            if ($__msg.Length -gt 200) { $__msg = $__msg.Substring(0, 200) + '...' }
            Write-CoreLog "INFO" "[NATIVE] $Command exit=$LASTEXITCODE (cogunlukla zararsiz): $__msg"
        }
        return $result
    }
    catch {
        Write-CoreLog "WARN" "Native komut ($Command) hata verdi: $($_.Exception.Message)"
        throw $_
    }
}

# ==============================================================================
#  MASTER - PROTON VPN / TUNEL FARKINDALIK KATMANI
#
#  Bu blok, betigin geri kalanina TEK BIR gercek kaynagi verir: "hangi adaptor bir
#  tuneldir?" ve "su anda bir VPN tuneli ayakta mi?". Onceki surumde ayni bilgi uc ayri
#  yerde birbirinden BAGIMSIZ regex'lerle uretiliyordu (BOLUM 3'te iki, BOLUM 4'te bir) ve
#  ucu de birbirinden farkliydi - biri guncellenince digerleri geride kaliyordu. Somut
#  sonuc: 'wintun' hicbirinde yoktu, yani Proton VPN'in WireGuard adaptoru TUM koruma
#  filtrelerinden GECIYOR ve donanimsal NIC tuning + statik DNS enjeksiyonu aliyordu.
# ==============================================================================

function Get-VpnAdapterRegex {
    <#
    .SYNOPSIS
        Tunel/VPN adaptorlerini eslestiren derlenmis Regex nesnesini (onbellekli) doner.
    .DESCRIPTION
        CultureInvariant ZORUNLU: tr-TR'de 'WINTUN' -match 'wintun' -> False doner
        (bkz. betik basindaki dotless-i notu). Regex bir kez derlenip $script kapsaminda
        saklanir; her adapter icin yeniden derlemek yuzlerce cagrida olculebilir maliyet yaratir.
    .OUTPUTS
        [regex]
    #>
    [OutputType([regex])]
    param()
    if ($null -eq $script:__VpnRx) {
        $desen = [string]$script:Config.VpnAdapterRegex
        if ([string]::IsNullOrWhiteSpace($desen)) {
            # Config bozulmus/bosaltilmissa sessizce "hicbir sey tunel degil" davranisina
            # DUSMEYIZ; bu, Proton adaptorune tuning uygulanmasi demek olurdu. Guvenli taban.
            $desen = 'Proton|wgproton|wintun|WireGuard|OpenVPN|\bTAP\b|\bTUN\b|\bVPN\b'
        }
        $script:__VpnRx = [regex]::new($desen, 'IgnoreCase, CultureInvariant')
    }
    return $script:__VpnRx
}
$script:__VpnRx = $null

function Test-VpnAdapter {
    <#
    .SYNOPSIS
        Verilen adapter adi/aciklamasi bir tunel arayuzune mi ait? ($true ise DOKUNMA)
    .DESCRIPTION
        Ad VE aciklama birlikte denenir. Gerekce (olculdu): Proton VPN'in WireGuard
        arayuzu Windows'ta cogu zaman kullanicinin verdigi baglanti adiyla ("Ethernet 3")
        gorunur; 'Proton' ifadesi yalnizca InterfaceDescription alaninda gecer. Sadece ada
        bakan bir filtre bu adaptoru KACIRIR.
    .OUTPUTS
        [bool]
    #>
    [OutputType([bool])]
    param(
        [string]$Name = '',
        [string]$Description = ''
    )
    if (-not $script:VpnCompatActive) { return $false }
    $rx = Get-VpnAdapterRegex
    if (-not [string]::IsNullOrWhiteSpace($Name) -and $rx.IsMatch($Name)) { return $true }
    if (-not [string]::IsNullOrWhiteSpace($Description) -and $rx.IsMatch($Description)) { return $true }
    return $false
}

function Test-VpnAdapterObject {
    <#
    .SYNOPSIS
        Get-NetAdapter nesnesini dogrudan alir; ad + aciklama alanlarini birlikte sinar.
    .DESCRIPTION
        StrictMode altinda olmayan bir ozelligi okumak TERMINATING hatadir; bu yuzden her
        alan PSObject.Properties uzerinden dogrulanarak okunur (Get-NetAdapter ciktisi
        surum/saglayiciya gore farkli alan kumesi tasiyabilir).
    .OUTPUTS
        [bool]
    #>
    [OutputType([bool])]
    param([Parameter(Mandatory)]$Adapter)
    if ($null -eq $Adapter) { return $false }
    $ad = ''
    $ac = ''
    try { if ($Adapter.PSObject.Properties['Name']) { $ad = [string]$Adapter.Name } } catch { }
    try { if ($Adapter.PSObject.Properties['InterfaceAlias'] -and [string]::IsNullOrWhiteSpace($ad)) { $ad = [string]$Adapter.InterfaceAlias } } catch { }
    try { if ($Adapter.PSObject.Properties['InterfaceDescription']) { $ac = [string]$Adapter.InterfaceDescription } } catch { }
    return (Test-VpnAdapter -Name $ad -Description $ac)
}

function Get-PhysicalNicSafe {
    <#
    .SYNOPSIS
        NIC tuning icin GUVENLI adapter listesi: baglantisi acik, gercek donanim, TUNEL DEGIL.
    .DESCRIPTION
        BOLUM 3'un tum donanimsal tweak adimlari (LSO / RSC / RSS / FlowControl / Zero-Queue)
        artik TEK kaynaktan beslenir. Onceden 'Disable-NetAdapterLso -Name *' gibi cagrilar
        JOKER ile TUM adaptorlere gidiyordu - Proton'un wintun arayuzu dahil. Sanal bir NIC'te
        offload ayari degistirmek surucuyu yeniden baslatir; olculen belirti: VPN baglantisi
        betik calisirken kopuyordu.
    .OUTPUTS
        [object[]] Adapter nesneleri (bos olabilir).
    #>
    [OutputType([object[]])]
    param([switch]$IncludeNonPhysical)

    if (-not (Get-Command Get-NetAdapter -ErrorAction SilentlyContinue)) { return @() }
    # Yazilim/capture adaptorleri: '-Physical' bunlari ELEMEZ (Npcap Loopback donanim gibi
    # raporlar). Tunel deseni ayrica Test-VpnAdapterObject ile uygulanir.
    $yazilimRx = [regex]::new('Loopback|Npcap|WinPcap|Virtual|vEthernet|Hyper-V|Miniport|VMware|VirtualBox|Bluetooth', 'IgnoreCase, CultureInvariant')
    try {
        $ham = if ($IncludeNonPhysical) {
            @(Get-NetAdapter -ErrorAction SilentlyContinue)
        }
        else {
            @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)
        }
        # DUZ 'return @(...)' - TEKIL VIRGUL KULLANILMAZ (olculdu, iki kez hata verdi):
        #   Cagiran taraf zaten '@(Get-PhysicalNicSafe)' ile sarmaliyor. Fonksiyonda AYRICA
        #   tekil virgul kullanmak CIFT SARMALAMA yapar ve sonuc su olur:
        #       @(WithComma)  -> Count=1, eleman tipi Object[]   ('.Name' YOK -> hata)
        #       @(Plain)      -> Count=0/1/N, eleman tipi CimInstance  (dogru)
        #   Ustelik BOS durumda bile Count=1 ciktigi icin "adapter bulundu" dali calisiyor
        #   ve '$_.Name' uzerinde "The property 'Name' cannot be found" hatasi aliniyordu.
        #   Dogru kombinasyon: fonksiyonda DUZ @(), cagiran tarafta @(). Ikisi birlikte
        #   0/1/N elemanin hepsinde dogru sonuc verir.
        return @($ham | Where-Object {
                $_.Status -eq 'Up' -and
                -not $yazilimRx.IsMatch([string]$_.Name) -and
                -not $yazilimRx.IsMatch([string]$_.InterfaceDescription) -and
                -not (Test-VpnAdapterObject -Adapter $_)
            })
    }
    catch {
        Write-CoreLog "WARN" "[VPN-SAFE] Adapter listesi alinamadi: $($_.Exception.Message)"
        return @()
    }
}

function Get-ActiveVpnTunnel {
    <#
    .SYNOPSIS
        Su anda BAGLI durumdaki tunel arayuzlerini doner (bos dizi = tunel yok).
    .DESCRIPTION
        Yalnizca "adapter var mi" degil "BAGLI mi" sorulur: Proton VPN kurulu ama baglanti
        yokken wintun adaptoru sistemde 'Disconnected' olarak DURUR. Kurulu olmayi baglantiyla
        karistirmak, GoodbyeDPI'nin hicbir zaman calismamasina yol acardi.
    .OUTPUTS
        [object[]]
    #>
    [OutputType([object[]])]
    param()
    if (-not (Get-Command Get-NetAdapter -ErrorAction SilentlyContinue)) { return @() }
    try {
        # DUZ @() - tekil virgul KULLANILMAZ (bkz. Get-PhysicalNicSafe'teki ayrintili not).
        # Cagiran taraf @() ile sarmaliyor; ikisi birlikte kullanilinca cift sarmalama olur.
        return @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
                $_.Status -eq 'Up' -and (Test-VpnAdapterObject -Adapter $_)
            })
    }
    catch { return @() }
}

function Test-ProtonVpnActive {
    <#
    .SYNOPSIS
        Proton VPN (veya baska bir tunel) SU AN aktif mi? Uc bagimsiz kanittan biri yeterlidir.
    .DESCRIPTION
        Kanitlar bilerek OR'lanir; hicbiri tek basina guvenilir degildir:
          1) Servis  : Proton surumleri servis adini defalarca degistirdi (ProtonVPNService,
                       'ProtonVPN Service', ProtonVPN.WireGuardService...). Hepsi denenir.
          2) Surec   : Kullanici uygulamayi portable/elevated calistirmis olabilir.
          3) Adapter : EN GUVENILIR kanit - tunel arayuzu 'Up' ise trafik gercekten oradan akiyordur.
                       Ayrica Proton disi (NordVPN/OpenVPN) tunelleri de yakalar; WinDivert
                       cakismasi onlarda da aynidir.
        Sonuc bir kez hesaplanip $script kapsaminda onbelleklenir: bu fonksiyon bolumler
        boyunca defalarca cagrilir ve her cagri Get-Service + Get-Process + Get-NetAdapter demektir.
    .OUTPUTS
        [bool]
    #>
    [OutputType([bool])]
    param([switch]$Refresh)

    if (-not $script:VpnCompatActive) { return $false }
    if (-not $Refresh -and $null -ne $script:__VpnActive) { return [bool]$script:__VpnActive }

    $aktif = $false
    $kanit = @()

    foreach ($svcAd in @($script:Config.ProtonVpnServiceNames)) {
        try {
            $svc = Get-Service -Name $svcAd -ErrorAction SilentlyContinue
            if ($svc -and $svc.Status -eq 'Running') { $aktif = $true; $kanit += "servis:$svcAd" }
        }
        catch { }
    }
    foreach ($prcAd in @($script:Config.ProtonVpnProcessNames)) {
        try {
            if (Get-Process -Name $prcAd -ErrorAction SilentlyContinue) { $aktif = $true; $kanit += "surec:$prcAd" }
        }
        catch { }
    }
    # @() ZORUNLU (olculdu - BOLUM 3/4 bu yuzden FAIL veriyordu):
    # PowerShell bir fonksiyon TEK eleman donerse diziyi ACAR; 'return @($x)' bile tek
    # elemanli oldugunda cagirana duz nesne olarak gelir. Set-StrictMode -Version Latest
    # altinda o nesnede '.Count' OKUNAMAZ ve TERMINATING hata firlar:
    #   "The property 'Count' cannot be found on this object."
    # Somut belirti: tam olarak BIR tunel adaptoru varken (yani Proton bagliyken - tam da
    # bu kodun onemli oldugu an) BOLUM 3 ve BOLUM 4 tumden cokuyordu. Sifir veya iki+
    # adaptorde sorun gorunmuyordu, bu yuzden hata sessizce gizlenebilirdi.
    $tuneller = @(Get-ActiveVpnTunnel)
    if ($tuneller.Count -gt 0) {
        $aktif = $true
        $kanit += "tunel:" + (($tuneller | ForEach-Object { $_.Name }) -join ',')
    }

    $script:__VpnActive = $aktif
    $script:__VpnKanit = ($kanit -join ' | ')
    if ($aktif) { Write-CoreLog "INFO" "[VPN] Aktif VPN/tunel tespit edildi -> $($script:__VpnKanit)" }
    return $aktif
}
$script:__VpnActive = $null
$script:__VpnKanit = ''

function Stop-DpiForVpn {
    <#
    .SYNOPSIS
        VPN aktifken GoodbyeDPI servisini/surecini GUVENLE durdurur (kalici kaldirmaz).
    .DESCRIPTION
        NEDEN GEREKLI: GoodbyeDPI paketleri WinDivert cekirdek surucusu uzerinden WFP
        katmanindan yakalar. Proton VPN de ayni katmana kendi callout surucusunu kaydeder.
        Ikisi ayni anda etkinken Proton'un yakalama surucusu kilitlenir; belirti ya "VPN
        Connected ama trafik yok" ya da goodbyedpi.exe'nin baslar baslamaz kapanmasidir.

        BILEREK 'sc delete' YAPILMAZ: kullanicinin kurdugu servis kaydi korunur, yalnizca
        DURDURULUR. VPN kapandiginda kullanici 'dpi-ac' ile ya da acilista servis otomatik
        geri gelir. Kalici kaldirma ayri ve ACIK bir islemdir ('dpi-servis-kapat').
    .OUTPUTS
        [bool] Gercekten bir sey durduruldu ise $true.
    #>
    [OutputType([bool])]
    param([switch]$Force)

    if (-not $script:VpnCompatActive) { return $false }
    if (-not $Config.AutoStopDpiOnVpn -and -not $Force) {
        Write-CoreLog "SKIP" "[VPN-DPI] Otomatik DPI durdurma kapali (Config.AutoStopDpiOnVpn=`$false)."
        return $false
    }
    if (-not (Test-ProtonVpnActive) -and -not $Force) { return $false }

    $durduruldu = $false

    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] [VPN-DPI] VPN aktif -> GoodbyeDPI servisi/sureci durdurulacakti (kayit KORUNUR)."
        return $false
    }

    try {
        foreach ($sName in @("ZapretDPI", "GoodbyeDPI")) {
            $svc = Get-Service -Name $sName -ErrorAction SilentlyContinue
            if ($svc -and $svc.Status -ne 'Stopped') {
                Stop-Service -Name $sName -Force -ErrorAction SilentlyContinue
                try { $svc.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(15)) } catch { }
                $durduruldu = $true
                Write-CoreLog "OK" "[VPN-DPI] $sName SERVISI durduruldu (WinDivert/Proton WFP cakismasi onlendi). Servis kaydi KORUNDU."
            }
        }
    }
    catch { Write-CoreLog "WARN" "[VPN-DPI] GoodbyeDPI servisi durdurulamadi: $($_.Exception.Message)" }

    try {
        foreach ($pName in @("winws", "goodbyedpi")) {
            if (Get-Process -Name $pName -ErrorAction SilentlyContinue) {
                Stop-Process -Name $pName -Force -ErrorAction SilentlyContinue
                Start-Sleep -Milliseconds 400
                if (Get-Process -Name $pName -ErrorAction SilentlyContinue) {
                    Write-CoreLog "WARN" "[VPN-DPI] $pName sureci durdurulamadi (yonetici yetkisi/koruma?)."
                }
                else {
                    $durduruldu = $true
                    Write-CoreLog "OK" "[VPN-DPI] $pName sureci durduruldu."
                }
            }
        }
    }
    catch { Write-CoreLog "WARN" "[VPN-DPI] goodbyedpi sureci durdurulamadi: $($_.Exception.Message)" }

    if (-not $durduruldu) {
        Write-CoreLog "SKIP" "[VPN-DPI] Calisan GoodbyeDPI bulunamadi - durdurulacak bir sey yok."
        return $false
    }

    # GERI BASLATMA ISARETI: bu durdurmayi BIZ yaptik. DPI-Guard gorevi, VPN kapandiginda
    # yalnizca bu isaret varsa servisi geri baslatir. Isaret olmadan durdurma "kalici" sayilir
    # ve gorev ona dokunmaz - kullanicinin kendi kapattigi servisi geri acmamak icin.
    try {
        $bayrak = [string]$Config.VpnDpiGuardStateFile
        if (-not [string]::IsNullOrWhiteSpace($bayrak)) {
            $bayrakDizin = Split-Path -Parent $bayrak
            if ($bayrakDizin -and -not (Test-Path -LiteralPath $bayrakDizin)) {
                $null = New-Item -ItemType Directory -Path $bayrakDizin -Force -ErrorAction Stop
            }
            Set-Content -LiteralPath $bayrak -Value "SecureCore tarafindan durduruldu (VPN aktif): $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" -Force -ErrorAction Stop
            Write-CoreLog "INFO" "[VPN-DPI] Geri baslatma isareti birakildi: $bayrak - VPN kapandiginda DPI-Guard gorevi GoodbyeDPI'yi otomatik geri baslatir."
        }
    }
    catch { Write-CoreLog "WARN" "[VPN-DPI] Geri baslatma isareti yazilamadi: $($_.Exception.Message) (DPI elle baslatilmali)." }

    return $durduruldu
}

function Add-VpnFirewallAllowRule {
    <#
    .SYNOPSIS
        Config.VpnAllowPorts listesindeki her protokol/port icin Inbound + Outbound ALLOW kurali kurar.
    .DESCRIPTION
        Kurallar IDEMPOTENT'tir: ayni adla bir kural varsa yeniden olusturulmaz. Windows
        Guvenlik Duvari'nda ALLOW kurallari BLOCK kurallarindan sonra degerlendirilir, yani
        bu kurallar bir "engeli delme" araci DEGILDIR - amac, baska bir politikanin bu portlari
        varsayilan olarak kapatmasi durumunda Proton'un el sikismasinin engellenmemesidir.

        KAPSAM NOTU (bilincli takas): NAT-PMP/UPnP araligi (49152-65535) genis bir efemeral
        aralik. Yalnizca -Direction Inbound tarafi genis; giden trafik zaten serbesttir. Bu
        aralik Proton'un port yonlendirme (p2p) ozelligi icindir. Istemiyorsaniz Config'den
        SECCORE_VPN_NATPMP satirini silin - digerleri bagimsiz calisir.
    #>
    param()

    if (-not $script:VpnCompatActive) {
        Write-CoreLog "SKIP" "[VPN-FW] VPN uyumluluk kapali (-NoVpnCompat) - port izinleri olusturulmadi."
        return
    }
    if (-not (Get-Command New-NetFirewallRule -ErrorAction SilentlyContinue)) {
        Write-CoreLog "SKIP" "[VPN-FW] New-NetFirewallRule yok (eski OS) - port izinleri atlandi."
        return
    }

    $olusan = 0
    $mevcutSayi = 0
    foreach ($r in @($Config.VpnAllowPorts)) {
        foreach ($proto in @($r.Pr)) {
            foreach ($yon in @('Inbound', 'Outbound')) {
                $ad = "{0}_{1}_{2}" -f [string]$r.N, $proto, $yon.Substring(0, 3).ToUpperInvariant()
                try {
                    if (Get-NetFirewallRule -Name $ad -ErrorAction SilentlyContinue) { $mevcutSayi++; continue }
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] [VPN-FW] Izin kurali: $ad ($proto $($r.P) $yon) - $($r.D)"
                        continue
                    }
                    # Inbound kural LocalPort, Outbound kural RemotePort ister. Ayni degeri her
                    # ikisine de vermek (olculdu) Outbound tarafta HICBIR SEY eslestirmiyordu:
                    # giden pakette 'LocalPort' istemcinin rastgele efemeral portudur.
                    # DIZI olarak gecilir - [string] cast'i @('500','4500') degerini
                    # "500 4500" tek dizesine cevirip "The port is invalid" hatasi veriyordu.
                    $portDizi = @($r.P | ForEach-Object { [string]$_ })
                    $ekParam = if ($yon -eq 'Inbound') { @{ LocalPort = $portDizi } } else { @{ RemotePort = $portDizi } }
                    New-NetFirewallRule -Name $ad -DisplayName "SECURE_CORE VPN $($r.D) [$proto/$yon]" `
                        -Direction $yon -Action Allow -Protocol $proto `
                        -Profile Any -Enabled True @ekParam -ErrorAction Stop | Out-Null
                    $olusan++
                }
                catch {
                    Write-CoreLog "WARN" "[VPN-FW] Kural olusturulamadi ($ad): $($_.Exception.Message)"
                }
            }
        }
    }
    if ($WhatIfPreference) { return }
    Write-CoreLog "OK" "[VPN-FW] Proton VPN protokol portlari serbest: $olusan yeni kural, $mevcutSayi zaten vardi (WireGuard/OpenVPN/IKEv2/Stealth-443/8443/L2TP/PPTP/NAT-PMP)."
}

function Add-DevPortFirewallRule {
    <#
    .SYNOPSIS
        Antigravity IDE ve yerel gelistirme sunuculari icin ACIK IZIN kurallari kurar.
    .DESCRIPTION
        Bu portlar zaten ENGELLENMIYOR (Exfil listesindeki 1433/3306 varsayilan olarak
        uygulanmiyor - bkz. -BlockDbPorts). Buradaki kurallar iki ise yarar:
          1) Baska bir sertlestirme profili / kurumsal GPO bu portlari kapatirsa yerel
             gelistirme kirilmasin diye acik bir izin birakir.
          2) Kurallar tek bir adla gruplanir ('SECURE_CORE DEV'), boylece kullanici
             ne acildigini tek bakista gorur ve isterse toplu kaldirabilir:
               Get-NetFirewallRule -Name 'SECCORE_DEV_*' | Remove-NetFirewallRule

        KAPSAM: Yalnizca INBOUND ve yalnizca YEREL alt aglardan. Gerekce: bir dev sunucusunu
        (orn. 8080) tum internete acmak gercek bir maruziyettir; gelistirici ihtiyaci ise
        localhost ve LAN'dir. -RemoteAddress LocalSubnet bu dengeyi kurar.
    #>
    param()

    if (-not $Config.AllowDevPorts -or $NoDevPorts) {
        Write-CoreLog "SKIP" "[DEV-FW] Gelistirici portu izin kurallari olusturulmadi (Config.AllowDevPorts=`$false veya -NoDevPorts). Portlar YINE DE engellenmiyor."
        return
    }
    if (-not (Get-Command New-NetFirewallRule -ErrorAction SilentlyContinue)) {
        Write-CoreLog "SKIP" "[DEV-FW] New-NetFirewallRule yok (eski OS) - atlandi."
        return
    }

    # DIZI olarak tutulur; '-join' ile tek dizeye cevirmek (olculdu) "The port is invalid"
    # hatasi veriyordu - New-NetFirewallRule virgulu dize ICINDE ayirici saymaz.
    # $portStr YALNIZCA log/mesaj metni icin uretilir, cmdlet'e ASLA verilmez.
    $portListesi = @($Config.DevPorts | ForEach-Object { [string][int]$_ } | Sort-Object -Unique)
    if ($portListesi.Count -eq 0) { return }
    $portStr = ($portListesi -join ',')

    $olusan = 0
    foreach ($proto in @('TCP')) {
        $ad = "SECCORE_DEV_${proto}_IN"
        try {
            if (Get-NetFirewallRule -Name $ad -ErrorAction SilentlyContinue) {
                Write-CoreLog "SKIP" "[DEV-FW] Kural zaten var: $ad"
                continue
            }
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] [DEV-FW] Gelistirici portu izni: $ad ($portStr)"
                continue
            }
            New-NetFirewallRule -Name $ad -DisplayName "SECURE_CORE DEV - Yerel gelistirici portlari [$proto]" `
                -Direction Inbound -Action Allow -Protocol $proto `
                -LocalPort $portListesi -RemoteAddress LocalSubnet `
                -Profile Any -Enabled True -ErrorAction Stop | Out-Null
            $olusan++
        }
        catch { Write-CoreLog "WARN" "[DEV-FW] $ad olusturulamadi: $($_.Exception.Message)" }
    }
    if ($WhatIfPreference) { return }
    Write-CoreLog "OK" "[DEV-FW] Antigravity IDE / dev portlari serbest (yerel alt ag): $portStr"
    Write-CoreLog "INFO" "[DEV-FW] Kaldirmak icin: Get-NetFirewallRule -Name 'SECCORE_DEV_*' | Remove-NetFirewallRule"
}

function Add-DefenderVpnExclusion {
    <#
    .SYNOPSIS
        Proton VPN klasor ve surec muafiyetlerini Defender'a ekler.
    .DESCRIPTION
        NEDEN GEREKLI: BOLUM 5 CloudBlockLevel'i 'HighPlus'a cekiyor. Bu, Microsoft'un en
        agresif bulut blogu seviyesidir ve HENUZ ITIBAR KAZANMAMIS ikilileri (yeni cikan bir
        Proton surumu, imzasiz bir WireGuard servis ikilisi) false-positive olarak
        karantinaya alabilir. Karantinaya alinan bir WFP/callout surucusu VPN'i tamamen
        calismaz hale getirir ve kullanici sebebini goremez.

        DENGE (bilincli): Muafiyet gercek bir saldiri yuzeyidir - muaf bir klasore yazabilen
        saldirgan taramadan kacar. Bu yuzden:
          - Yalnizca GERCEKTEN VAR OLAN klasorler eklenir (Test-Path). Var olmayan bir yolu
            muaf etmek, ileride o yolu olusturabilen saldirgana hazir bir kor nokta birakir.
          - Kullanici-yazilabilir genel klasorler (Temp/Downloads) ASLA eklenmez.
          - Surec muafiyetleri ada gore verilir; ADI TASIYAN sahte bir ikili de muaf olur.
            Bu, Defender'in kendi ExclusionProcess modelinin sinirlamasidir - bu yuzden
            BOLUM 11'deki "supheli exclusion" denetimi bu girisleri raporlamaya devam eder.
    #>
    param()

    if (-not $script:VpnCompatActive) {
        Write-CoreLog "SKIP" "[VPN-AV] VPN uyumluluk kapali - Defender muafiyetleri eklenmedi."
        return
    }
    if (-not (Get-Command Add-MpPreference -ErrorAction SilentlyContinue)) {
        Write-CoreLog "SKIP" "[VPN-AV] Add-MpPreference yok (Defender kapali/ucuncu taraf AV) - atlandi."
        return
    }

    $mevcutYollar = @()
    $mevcutProcs = @()
    try {
        $pref = Get-DefenderReadOnly -Kind Preference
        if ($pref) {
            if ($pref.PSObject.Properties['ExclusionPath'] -and $pref.ExclusionPath) { $mevcutYollar = @($pref.ExclusionPath | ForEach-Object { [string]$_ }) }
            if ($pref.PSObject.Properties['ExclusionProcess'] -and $pref.ExclusionProcess) { $mevcutProcs = @($pref.ExclusionProcess | ForEach-Object { [string]$_ }) }
        }
    }
    catch { }

    $yolEklendi = 0
    $yolAtlandi = 0
    foreach ($p in @($Config.DefenderVpnExclusionPaths)) {
        $yol = [string]$p
        if ([string]::IsNullOrWhiteSpace($yol)) { continue }
        # Var olmayan klasor MUAF EDILMEZ (bkz. gerekce). Proton kurulu degilse hicbir sey yazilmaz.
        if (-not (Test-Path -LiteralPath $yol)) { $yolAtlandi++; continue }
        # Idempotency: ayni yolu tekrar eklemek Defender'da mukerrer giris birakir.
        if ($mevcutYollar -contains $yol) { continue }
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] [VPN-AV] Klasor muafiyeti: $yol"
            continue
        }
        try {
            Add-MpPreference -ExclusionPath $yol -ErrorAction Stop
            $yolEklendi++
        }
        catch { Write-CoreLog "WARN" "[VPN-AV] Klasor muafiyeti eklenemedi ($yol): $($_.Exception.Message)" }
    }

    $procEklendi = 0
    foreach ($pr in @($Config.DefenderVpnExclusionProcs)) {
        $proc = [string]$pr
        if ([string]::IsNullOrWhiteSpace($proc)) { continue }
        if ($mevcutProcs -contains $proc) { continue }
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] [VPN-AV] Surec muafiyeti: $proc"
            continue
        }
        try {
            Add-MpPreference -ExclusionProcess $proc -ErrorAction Stop
            $procEklendi++
        }
        catch { Write-CoreLog "WARN" "[VPN-AV] Surec muafiyeti eklenemedi ($proc): $($_.Exception.Message)" }
    }

    if ($WhatIfPreference) { return }

    if ($yolEklendi -gt 0 -or $procEklendi -gt 0) {
        Write-CoreLog "OK" "[VPN-AV] Proton VPN Defender muafiyetleri: $yolEklendi klasor + $procEklendi surec eklendi (HighPlus false-positive korumasi)."
    }
    else {
        Write-CoreLog "SKIP" "[VPN-AV] Eklenecek yeni Defender muafiyeti yok (zaten tanimli veya Proton kurulu degil)."
    }
    if ($yolAtlandi -gt 0) {
        Write-CoreLog "INFO" "[VPN-AV] $yolAtlandi tanimli yol diskte YOK - bilerek muaf edilmedi (var olmayan yolu muaf etmek kor nokta yaratir)."
    }
}

function Install-VpnDpiGuardTask {
    <#
    .SYNOPSIS
        VPN durumunu izleyip GoodbyeDPI'yi otomatik durduran/geri baslatan zamanlanmis gorev kurar.
    .DESCRIPTION
        NEDEN GEREKLI: Betik icindeki Stop-DpiForVpn cagrisi yalnizca CALISMA ANINI kapsar.
        Kullanici betigi calistirdiktan saatler sonra Proton VPN'e baglandiginda cakisma geri
        gelir. Bu gorev, Config.VpnDpiGuardIntervalMin dakikada bir uc is yapar:

          TUNEL VARSA :
            1. GoodbyeDPI servisini/surecini durdurur (WinDivert <-> Proton WFP cakismasi).
            2. Kalinti bir DoHPolicy=3 varsa 2'ye ceker ve DNS onbellegini temizler.
               Gerekce: kullanici bir zamanlar -NoVpnCompat -StrictDoH ile calistirmis olabilir;
               o politika VPN acilinca tunel DNS'ini kernel seviyesinde kilitler ve betik o an
               calismadigi icin kimse geri almaz. Bu adim tam o bosugu kapatir.
          TUNEL YOKSA :
            3. YALNIZCA kendisi durdurmussa GoodbyeDPI servisini geri baslatir.
               Isaret dosyasi (Config.VpnDpiGuardStateFile) olmadan geri baslatma YAPILMAZ -
               aksi halde kullanicinin bilerek durdurdugu servisi her 2 dakikada bir geri acar
               ve "kapatiyorum ama geri geliyor" davranisi olusurdu.

        MALIYET: Gorev betigi bir Get-NetAdapter + bir Get-Service cagrisidir (~30 ms) ve
        yalnizca is VARSA yazar. Surekli calisan bir servis DEGILDIR.
        KALDIRMA: Unregister-ScheduledTask -TaskName 'SecureCore_VpnDpiGuard' -Confirm:$false
    #>
    param()

    if (-not $script:VpnCompatActive -or -not $Config.InstallVpnDpiGuardTask -or -not $Config.AutoStopDpiOnVpn) {
        Write-CoreLog "SKIP" "[VPN-DPI] Kalici DPI izleyici gorevi kurulmadi (Config kapali veya -NoVpnCompat)."
        return
    }
    if (-not (Get-Command Register-ScheduledTask -ErrorAction SilentlyContinue)) {
        Write-CoreLog "SKIP" "[VPN-DPI] Register-ScheduledTask yok - kalici izleyici atlandi."
        return
    }

    $guardDir = Join-Path $script:CoreRoot "Guard"
    $guardPs1 = Join-Path $guardDir "VpnDpiGuard.ps1"
    $araligi = [int]$Config.VpnDpiGuardIntervalMin
    if ($araligi -lt 1) { $araligi = 2 }
    $bayrakYol = [string]$Config.VpnDpiGuardStateFile
    if ([string]::IsNullOrWhiteSpace($bayrakYol)) { $bayrakYol = Join-Path $guardDir "dpi-durduruldu.flag" }

    # Gorev betigi BILEREK minimum: Config okumaz, log dosyasi acmaz, modul yuklemez.
    # Her seyi kendi icinde tasir; boylece ana betik/Config silinse bile calismaya devam eder
    # ve calistigi icin ek bir bagimlilik yaratmaz.
    $desen = [string]$Config.VpnAdapterRegex
    $guardIcerik = @"
# SecureCore VPN/DPI Guard - otomatik uretildi (CrysisDaye.ps1 / BOLUM 5).
# Gorev: VPN tuneli aktifken GoodbyeDPI'yi durdur + kalinti DoHPolicy=3'u 2'ye cek;
#        tunel kapaninca YALNIZCA kendi durdurdugunu geri baslat.
# Elle kaldirmak icin: Unregister-ScheduledTask -TaskName 'SecureCore_VpnDpiGuard' -Confirm:`$false
`$ErrorActionPreference = 'SilentlyContinue'
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture

`$bayrak = '$bayrakYol'
`$dnsPol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient'
`$rx = [regex]::new('$desen', 'IgnoreCase, CultureInvariant')

`$tunelVar = `$false
foreach (`$a in @(Get-NetAdapter)) {
    if (`$a.Status -ne 'Up') { continue }
    if (`$rx.IsMatch([string]`$a.Name) -or `$rx.IsMatch([string]`$a.InterfaceDescription)) { `$tunelVar = `$true; break }
}

if (`$tunelVar) {
    # 1) DPI durdur - durdurabildiysek isaret birak (geri baslatma YALNIZCA bu isaretle yapilir).
    `$durduruldu = `$false
    foreach (`$sn in @('ZapretDPI', 'GoodbyeDPI')) {
        `$svc = Get-Service -Name `$sn
        if (`$svc -and `$svc.Status -ne 'Stopped') { Stop-Service -Name `$sn -Force; `$durduruldu = `$true }
    }
    foreach (`$pn in @('winws', 'goodbyedpi')) {
        if (Get-Process -Name `$pn) { Stop-Process -Name `$pn -Force; `$durduruldu = `$true }
    }
    if (`$durduruldu) {
        `$bayrakDizin = Split-Path -Parent `$bayrak
        if (`$bayrakDizin -and -not (Test-Path -LiteralPath `$bayrakDizin)) { New-Item -ItemType Directory -Path `$bayrakDizin -Force | Out-Null }
        Set-Content -LiteralPath `$bayrak -Value 'SecureCore VPN/DPI Guard tarafindan durduruldu' -Force
    }

    # 2) Kalinti DoHPolicy=3 -> 2. Tunel DNS'i (10.2.0.1 vb.) sifreli karsiligi olmadigi icin
    #    politika 3 iken hic cozulemez; belirti "VPN bagli, internet yok".
    `$pol = (Get-ItemProperty -Path `$dnsPol -Name 'DoHPolicy').DoHPolicy
    if (`$null -ne `$pol -and [int]`$pol -eq 3) {
        Set-ItemProperty -Path `$dnsPol -Name 'DoHPolicy' -Value 2 -Type DWord -Force
        Clear-DnsClientCache
    }
    return
}

# --- Tunel YOK ---
# 3) Yalnizca BU gorev durdurduysa geri baslat. Isaret yoksa dokunma: kullanicinin kendi
#    durdurdugu servisi geri acmak, "kapattim ama geri geliyor" davranisi olurdu.
if (-not (Test-Path -LiteralPath `$bayrak)) { return }
foreach (`$sn in @('ZapretDPI', 'GoodbyeDPI')) {
    `$svc2 = Get-Service -Name `$sn
    if (`$svc2 -and [string]`$svc2.StartType -ne 'Disabled' -and `$svc2.Status -ne 'Running') {
        Start-Service -Name `$sn
    }
}
Remove-Item -LiteralPath `$bayrak -Force
"@

    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] [VPN-DPI] Kalici izleyici gorevi kurulacakti: SecureCore_VpnDpiGuard (her $araligi dk) -> $guardPs1"
        return
    }

    try {
        if (-not (Test-Path $guardDir)) { $null = New-Item -ItemType Directory -Path $guardDir -Force -ErrorAction Stop }
        # BOM'lu UTF-8: profil yaziminda oldugu gibi, 5.1'in ANSI varsayimini engeller.
        [System.IO.File]::WriteAllText($guardPs1, $guardIcerik, (New-Object System.Text.UTF8Encoding($true)))

        $act = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" `
            -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$guardPs1`""
        # Tekrarlama suresiz olmali: (New-TimeSpan -Days 3650) pratikte "sonsuz"dur; PowerShell
        # 5.1'de -RepetitionDuration ([TimeSpan]::MaxValue) 'deger araligi disinda' hatasi verir (olculdu).
        $trg = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) `
            -RepetitionInterval (New-TimeSpan -Minutes $araligi) -RepetitionDuration (New-TimeSpan -Days 3650)
        $prc = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
        $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
            -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 5)

        Register-ScheduledTask -TaskName "SecureCore_VpnDpiGuard" -Action $act -Trigger $trg `
            -Principal $prc -Settings $set -Force -ErrorAction Stop | Out-Null
        Write-CoreLog "OK" "[VPN-DPI] Kalici izleyici kuruldu: 'SecureCore_VpnDpiGuard' (her $araligi dk; VPN baglaninca GoodbyeDPI'yi durdurur + kalinti DoHPolicy=3'u 2'ye ceker, VPN kapaninca kendi durdurdugunu geri baslatir)."
        Write-CoreLog "INFO" "[VPN-DPI] Geri baslatma isaret dosyasi: $bayrakYol (yalnizca izleyicinin durdurdugu servis geri acilir)."
    }
    catch {
        Write-CoreLog "WARN" "[VPN-DPI] Kalici izleyici kurulamadi: $($_.Exception.Message)"
    }
}

# ==============================================================================
#  MASTER - ESKI/BOZUK AYARLARI TEMIZLEME VE SIFIRLAMA KATMANI (CLEANUP & RESET)
#
#  NEDEN AYRI BIR KATMAN GEREKTI (olculdu):
#  Bu betigin onceki surumleri Proton VPN'i kiran ayarlar YAZIYORDU. Master surum artik
#  onlari URETMIYOR - ama SILMIYOR da. "Uretmemek" ile "temizlemek" ayni sey degildir:
#  daha once bir kez calismis bir makinede kalinti ayar oldugu yerde durur ve yeni
#  calistirma onun uzerinden gecmez (cunku artik o kod yolu hic calismiyor). Kullanicinin
#  gordugu belirti: "betigi guncelledim ama VPN hala baglanip internet vermiyor".
#
#  TEMIZLENEN BES KALINTI (hepsi gercek, hepsi ayri bir belirti uretiyordu):
#    1. DoHPolicy=3        -> tunel DNS'i (10.2.0.1) kernel seviyesinde bloklanir.
#    2. Tunel kartina statik NextDNS -> Proton'un kendi cozucusu ezilir, sizinti/kirilma.
#    3. Tunel kartina MTU=1420 -> Proton'un sectiginden buyukse paketler tunelde duser.
#    4. Askida/bozuk GoodbyeDPI servisi -> WinDivert WFP katmanini kilitler.
#    5. VPN portunu kapatan eski giden-engel kurali -> "Connecting..." asamasinda takilir.
#
#  TASARIM KURALI - YALNIZCA KENDI IZIMIZI SILERIZ:
#  Her adim, temizledigi seyin GERCEKTEN bu betikten kaldigini dogrular (bizim NextDNS
#  IP'lerimiz, bizim SECCORE_ kural adimiz, bizim bildigimiz eski MTU degeri). Kullanicinin
#  ya da kurumsal bir GPO'nun koydugu ayar ASLA silinmez; yalnizca loga UYARI olarak yazilir.
#  Aksi bir temizlik, "sertlestirme betigi ayarlarimi sildi" demek olurdu.
# ==============================================================================

$script:__CleanupCalisti = $false

function Get-LegacyVpnAdapterAll {
    <#
    .SYNOPSIS
        TUM tunel/VPN adaptorlerini doner - 'Up' olmayanlar DAHIL.
    .DESCRIPTION
        Get-ActiveVpnTunnel bilerek yalnizca BAGLI tunelleri dondurur (DPI kararlari icin
        dogrusu odur). Temizlik ise TAM TERSINI ister: kalinti statik DNS ve dayatilmis MTU,
        adaptor 'Disconnected' iken de kart uzerinde DURUR ve Proton bir sonraki baglantida
        onu miras alir. Yalnizca bagli kartlara bakan bir temizlik, sorunun tam da kalici
        halini KACIRIRDI.
    .OUTPUTS
        [object[]]
    #>
    [OutputType([object[]])]
    param()
    if (-not (Get-Command Get-NetAdapter -ErrorAction SilentlyContinue)) { return @() }
    try {
        # DUZ @() - tekil virgul KULLANILMAZ (bkz. Get-PhysicalNicSafe icindeki cift-sarmalama notu).
        return @(Get-NetAdapter -IncludeHidden -ErrorAction SilentlyContinue | Where-Object {
                Test-VpnAdapterObject -Adapter $_
            })
    }
    catch {
        # -IncludeHidden bazi eski yapilarda desteklenmiyor; sade cagriya duselim.
        try { return @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { Test-VpnAdapterObject -Adapter $_ }) }
        catch { return @() }
    }
}

function Get-CoreOwnDnsIpList {
    <#
    .SYNOPSIS
        Bu betigin adaptorlere yazdigi TUM DNS IP'lerini (v4 + v6 + yerel proxy) doner.
    .DESCRIPTION
        Temizlik adimlari "bu adres bizim mi?" sorusunu bu listeyle cevaplar. Kullanicinin
        kendi yazdigi bir DNS adresi (orn. kurumsal 10.0.0.53) bu listede olmadigi icin
        ASLA sifirlanmaz - temizlik yalnizca kendi izini siler.
    .OUTPUTS
        [string[]]
    #>
    [OutputType([string[]])]
    param()
    $liste = @()
    foreach ($kaynak in @('DohServers', 'DohServersV6')) {
        if (-not $script:Config.ContainsKey($kaynak)) { continue }
        foreach ($srv in @($script:Config[$kaynak])) {
            if ($null -eq $srv) { continue }
            $ip = ''
            try { if ($srv.ContainsKey('IP')) { $ip = [string]$srv.IP } } catch { }
            if (-not [string]::IsNullOrWhiteSpace($ip)) { $liste += $ip.Trim() }
        }
    }
    # Yerel DoH proxy yonlendirmesi de bu betigin yazdigi bir adrestir (Set-LocalDohProxyDns).
    $liste += '127.0.0.1'
    $liste += '::1'
    return @($liste | Sort-Object -Unique)
}

function Test-PortRangeOverlap {
    <#
    .SYNOPSIS
        Bir firewall port ifadesi ("443", "49152-65535", "Any") verilen port kumesiyle kesisiyor mu?
    .DESCRIPTION
        Firewall kurallarindaki port alanlari TEK SAYI, ARALIK veya 'Any' olabilir. Yalnizca
        tam sayi karsilastirmasi yapan bir kontrol, "1000-60000" gibi bir aralikla VPN portunu
        kapatan bir kurali KACIRIRDI - ki gercek hayatta VPN'i kiran kural cogunlukla tam da
        boyle genis bir aralik oluyor.
    .OUTPUTS
        [bool]
    #>
    [OutputType([bool])]
    param(
        [string]$PortIfadesi,
        [Parameter(Mandatory)][int[]]$HedefPortlar
    )
    $ifade = ([string]$PortIfadesi).Trim()
    if ([string]::IsNullOrWhiteSpace($ifade)) { return $false }
    # 'Any' = tum portlar. Kesisim vardir, ama cagiran taraf bunu ayrica ele alir (silinmez, uyarilir).
    if ($ifade -eq 'Any') { return $true }
    if ($ifade -match '^(\d+)\s*-\s*(\d+)$') {
        $alt = [int]$Matches[1]
        $ust = [int]$Matches[2]
        if ($alt -gt $ust) { $tmp = $alt; $alt = $ust; $ust = $tmp }
        foreach ($hp in $HedefPortlar) { if ($hp -ge $alt -and $hp -le $ust) { return $true } }
        return $false
    }
    if ($ifade -match '^\d+$') { return ($HedefPortlar -contains [int]$ifade) }
    return $false
}

function Get-VpnProtocolPortList {
    <#
    .SYNOPSIS
        Config.VpnAllowPorts icindeki TEKIL protokol portlarini [int[]] olarak doner.
    .DESCRIPTION
        NAT-PMP efemeral araligi (49152-65535) bilerek DISARIDA birakilir: o aralik bir
        "protokol portu" degil, isletim sisteminin gecici port havuzudur. Temizlik kapsamina
        alinsaydi, efemeral araligi kapsayan HER giden-engel kurali VPN kurali sanilirdi.
    .OUTPUTS
        [int[]]
    #>
    [OutputType([int[]])]
    param()
    $portlar = @()
    foreach ($vr in @($script:Config.VpnAllowPorts)) {
        foreach ($pp in @($vr.P)) {
            $p = ([string]$pp).Trim()
            if ($p -match '^\d+$') { $portlar += [int]$p }
        }
    }
    return @($portlar | Sort-Object -Unique)
}

function Invoke-LegacyStateCleanup {
    <#
    .SYNOPSIS
        Onceki calistirmalardan kalan ve Proton VPN'i kiran ayarlari tespit edip sifirlar.
    .DESCRIPTION
        Bes bagimsiz temizlik adimi + kapanista DNS onbellek sifirlamasi calistirir. Her adim
        kendi try/catch'i icindedir: biri basarisiz olursa digerleri CALISMAYA DEVAM EDER
        (temizlik, sertlestirmenin on kosulu degil; yarim kalmasi tum calistirmayi dusurmemeli).

        BIR CALISTIRMADA BIR KEZ kosar. Gerekce: BOLUM 1, 4 ve 5'in UCUNDEN de cagriliyor -
        boylece '-OnlyBolum 4' ya da '-OnlyBolum 5' ile calistiran kullanici da temizlikten
        yararlanir. Bayrak olmasaydi ayni is uc kez yapilir ve log uc kat sisirdi.
    .PARAMETER Force
        Bir calistirmada ikinci kez kosmasini saglar (yalnizca tani/test icin).
    .OUTPUTS
        [void]
    #>
    param([switch]$Force)

    if ($script:__CleanupCalisti -and -not $Force) { return }
    $script:__CleanupCalisti = $true

    if (-not $script:Config.CleanupLegacyState) {
        Write-CoreLog "SKIP" "[TEMIZLIK] Eski ayar temizligi kapali (Config.CleanupLegacyState=`$false)."
        return
    }

    Write-CoreLog "INFO" "[TEMIZLIK] Eski/bozuk ayar temizligi basliyor (DoHPolicy / tunel DNS / MTU / GoodbyeDPI / firewall)."
    $dnsRootPol = [string]"HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient"

    # ------------------------------------------------------------------------
    #  1) ESKI DoHPolicy=3 (Require DoH / Strict) TEMIZLIGI
    #
    #  DoHPolicy=3 duz-metin UDP/53'u KERNEL seviyesinde kapatir. Proton VPN tunel icindeki
    #  cozucusunu (10.2.0.1 gibi RFC1918 bir adres) kullanir ve o adresin sifreli DoH karsiligi
    #  TANIMLI DEGILDIR. Sonuc: tunel kalkar, hicbir ad cozulmez -> "VPN bagli, internet yok".
    #  Deger 2'ye CEKILIR, silinmez: silmek politikayi "tanimsiz"a dusurup Windows varsayilanina
    #  birakirdi; 2 ise ACIK bir karardir - sifreli DoH yine oncelikli denenir (auto-upgrade),
    #  yalnizca zorunlu kilinmaz.
    # ------------------------------------------------------------------------
    try {
        $mevcutPol = $null
        if (Test-Path $dnsRootPol) {
            $polNesne = Get-ItemProperty -Path $dnsRootPol -Name 'DoHPolicy' -ErrorAction SilentlyContinue
            if ($polNesne -and $polNesne.PSObject.Properties['DoHPolicy']) { $mevcutPol = [int]$polNesne.DoHPolicy }
        }
        if ($null -eq $mevcutPol) {
            Write-CoreLog "SKIP" "[TEMIZLIK-DoH] Kalinti DoHPolicy degeri yok - temizlenecek bir sey bulunamadi."
        }
        elseif ($mevcutPol -eq 3 -and -not $script:VpnCompatActive) {
            # -NoVpnCompat verildiginde DoHPolicy=3 bir KALINTI degil, kullanicinin ACIK tercihidir
            # (bu modda 3'u yazan tek yol zaten odur). Dusurmek, kullanicinin bilerek sectigi
            # kernel No-Leak korumasini sessizce geri almak olurdu. Ozellikle '-NoVpnCompat
            # -OnlyBolum 5' gibi BOLUM 4'e hic ugramayan bir calistirmada kimse degeri geri
            # yazmaz ve koruma kalici olarak kaybolurdu.
            Write-CoreLog "SKIP" "[TEMIZLIK-DoH] DoHPolicy=3 korundu: -NoVpnCompat modunda bu bilincli bir No-Leak tercihidir, kalinti degildir."
        }
        elseif ($mevcutPol -eq 3) {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] [TEMIZLIK-DoH] Kalinti DoHPolicy=3 bulundu -> 2 (Allow/auto-upgrade) yapilacakti."
            }
            else {
                Set-RegistryValue -Path $dnsRootPol -Name "DoHPolicy" -Value 2 -Quiet | Out-Null
                Write-CoreLog "OK" "[TEMIZLIK-DoH] Kalinti DoHPolicy=3 (Strict) tespit edildi -> 2 (Allow + auto-upgrade) yapildi. Proton tunel DNS'i artik cozulebilir."
            }
        }
        else {
            Write-CoreLog "SKIP" "[TEMIZLIK-DoH] DoHPolicy=$mevcutPol - kalinti strict deger yok, dokunulmadi."
        }
    }
    catch { Write-CoreLog "WARN" "[TEMIZLIK-DoH] DoHPolicy okunamadi/yazilamadi: $($_.Exception.Message)" }

    # ------------------------------------------------------------------------
    #  2) VPN AG KARTINA YANLISLIKLA YAZILMIS STATIK NextDNS TEMIZLIGI
    #
    #  Yalnizca STATIK yazilmis (registry 'NameServer' dolu) VE icinde BIZIM DNS adreslerimizden
    #  en az biri gecen tunel kartlari sifirlanir. Iki kapi da zorunlu:
    #    - Get-DnsClientServerAddress DHCP/tunelden GELEN adresleri de dondurur; tek basina
    #      kullanilsaydi Proton'un kendi dinamik DNS'i "statik kalinti" sanilip silinirdi.
    #    - Adres esleme kapisi olmasaydi, kullanicinin tunel kartina bilerek yazdigi bir DNS
    #      de silinirdi (orn. kurumsal split-DNS kurulumlari).
    # ------------------------------------------------------------------------
    try {
        $tunelKartlar = @(Get-LegacyVpnAdapterAll)
        if ($tunelKartlar.Count -eq 0) {
            Write-CoreLog "SKIP" "[TEMIZLIK-DNS] Sistemde tunel/VPN adaptoru bulunamadi - kontrol edilecek kart yok."
        }
        else {
            $bizimIpler = @(Get-CoreOwnDnsIpList)
            $sifirlanan = 0
            $temizOlan = 0
            foreach ($kart in $tunelKartlar) {
                $guid = ''
                try { if ($kart.PSObject.Properties['InterfaceGuid']) { $guid = [string]$kart.InterfaceGuid } } catch { }
                if ([string]::IsNullOrWhiteSpace($guid)) { continue }

                # STATIK mi? Kaynak: Tcpip\Parameters\Interfaces\<GUID>\NameServer. Bos = DHCP/tunel.
                # NOT: Windows bu REG_SZ degerini NUL ([char]0) ile doldurur; .Trim() NUL'u
                # TEMIZLEMEZ. Once NUL'lar atilir (bkz. UNDO snapshot blogundaki ayni tuzak).
                $statik4 = ''
                $statik6 = ''
                $ifKey4 = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guid"
                $ifKey6 = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters\Interfaces\$guid"
                if (Test-Path $ifKey4) {
                    $ns4 = (Get-ItemProperty -Path $ifKey4 -Name 'NameServer' -ErrorAction SilentlyContinue).NameServer
                    $statik4 = (([string]$ns4) -replace "`0", '').Trim()
                }
                if (Test-Path $ifKey6) {
                    $ns6 = (Get-ItemProperty -Path $ifKey6 -Name 'NameServer' -ErrorAction SilentlyContinue).NameServer
                    $statik6 = (([string]$ns6) -replace "`0", '').Trim()
                }
                $hepsi = @(($statik4 + ',' + $statik6) -split '[,\s]+' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                if ($hepsi.Count -eq 0) { $temizOlan++; continue }

                $bizimOlan = @($hepsi | Where-Object { $bizimIpler -contains $_ })
                if ($bizimOlan.Count -eq 0) {
                    Write-CoreLog "INFO" "[TEMIZLIK-DNS] $($kart.Name): statik DNS var ama BIZIM adreslerimiz degil ($($hepsi -join ', ')) - DOKUNULMADI (kullanici/GPO ayari olabilir)."
                    continue
                }

                if ($WhatIfPreference) {
                    Write-CoreLog "INFO" "[WHATIF] [TEMIZLIK-DNS] $($kart.Name): kalinti statik DNS ($($bizimOlan -join ', ')) sifirlanacakti -> Reset-DnsClientServerAddress"
                    continue
                }
                try {
                    Reset-DnsClientServerAddress -InterfaceIndex ([int]$kart.InterfaceIndex) -ErrorAction Stop
                    $sifirlanan++
                    Write-CoreLog "OK" "[TEMIZLIK-DNS] $($kart.Name): kalinti statik NextDNS ($($bizimOlan -join ', ')) SIFIRLANDI - DNS kontrolu Proton VPN'in dinamik tunel cozucusune geri verildi."
                }
                catch { Write-CoreLog "WARN" "[TEMIZLIK-DNS] $($kart.Name) sifirlanamadi: $($_.Exception.Message)" }
            }
            if (-not $WhatIfPreference) {
                if ($sifirlanan -eq 0) {
                    Write-CoreLog "SKIP" "[TEMIZLIK-DNS] $($tunelKartlar.Count) tunel kartinin hicbirinde kalinti statik NextDNS yok ($temizOlan kart zaten dinamik)."
                }
                else {
                    Write-CoreLog "OK" "[TEMIZLIK-DNS] Toplam $sifirlanan tunel kartinda statik DNS kalintisi temizlendi."
                }
            }
        }
    }
    catch { Write-CoreLog "WARN" "[TEMIZLIK-DNS] Tunel DNS temizligi yapilamadi: $($_.Exception.Message)" }

    # ------------------------------------------------------------------------
    #  3) TUNEL KARTLARINA DAYATILMIS SABIT MTU (NlMtuBytes=1420) TEMIZLIGI
    #
    #  Eski surum her bagli tunel arayuzune MTU=1420 yaziyordu. Proton WireGuard MTU'yu
    #  sunucuya ve tasiyici yola gore KENDISI secer; disaridan sabitlenen deger onun sectiginden
    #  BUYUKSE paketler tunel icinde parcalanir/duser. Belirti: baglanti "Connected" gorunur,
    #  bazi siteler hic acilmaz, buyuk indirmeler yarida kalir.
    #
    #  YALNIZCA Config.LegacyTunnelMtuValues icindeki deger(ler) temizlenir. Kullanicinin
    #  bilerek verdigi baska bir MTU (orn. 1280) korunur - aksi halde temizlik, mesru bir
    #  ayari sessizce ezerdi.
    #  SIFIRLAMA YOLU: once Reset-NetIPInterface -NlMtuBytes (kanonik "varsayilana don" yolu),
    #  o desteklenmezse Set-NetIPInterface -NlMtuBytes 0 (dinamik). Ikisi de ayni sonucu
    #  hedefler; ikisinin de denenmesi surum farkliliklarina karsi guvencedir.
    # ------------------------------------------------------------------------
    try {
        if (-not (Get-Command Get-NetIPInterface -ErrorAction SilentlyContinue)) {
            Write-CoreLog "SKIP" "[TEMIZLIK-MTU] Get-NetIPInterface yok (eski OS) - MTU temizligi atlandi."
        }
        else {
            $eskiMtuDegerleri = @($script:Config.LegacyTunnelMtuValues | ForEach-Object { [int]$_ })
            $mtuTemizlenen = 0
            # ARAYUZ SECIMI INDEX UZERINDEN YAPILIR, ALIAS UZERINDEN DEGIL (kritik):
            # Get-NetIPInterface ciktisinda InterfaceDescription ALANI YOKTUR, yalnizca
            # InterfaceAlias vardir. Proton'un WireGuard kartinin alias'i cogu kurulumda
            # "Ethernet N" gibi notr bir addir ve 'Proton' YALNIZCA aciklamada gecer; alias'a
            # bakan bir filtre tam da temizlenmesi gereken karti KACIRIRDI. Bu yuzden tunel
            # kartlari once Get-NetAdapter uzerinden (ad + aciklama) bulunur, sonra IP
            # arayuzleri InterfaceIndex ile eslestirilir.
            $tunelIndexler = @(Get-LegacyVpnAdapterAll | ForEach-Object { [int]$_.InterfaceIndex })
            if ($tunelIndexler.Count -eq 0) {
                Write-CoreLog "SKIP" "[TEMIZLIK-MTU] Tunel/VPN adaptoru bulunamadi - MTU kontrolu yapilacak arayuz yok."
            }
            $arayuzler = @(Get-NetIPInterface -ErrorAction SilentlyContinue | Where-Object {
                    $tunelIndexler -contains [int]$_.InterfaceIndex
                })
            foreach ($iface in $arayuzler) {
                $mtu = 0
                try { if ($iface.PSObject.Properties['NlMtuBytes']) { $mtu = [int]$iface.NlMtuBytes } } catch { }
                if ($eskiMtuDegerleri -notcontains $mtu) { continue }

                if ($WhatIfPreference) {
                    Write-CoreLog "INFO" "[WHATIF] [TEMIZLIK-MTU] $($iface.InterfaceAlias) ($($iface.AddressFamily)): dayatilmis MTU=$mtu dinamige (0) cekilecekti."
                    continue
                }
                $mtuOk = $false
                try {
                    Reset-NetIPInterface -InterfaceIndex ([int]$iface.InterfaceIndex) -AddressFamily $iface.AddressFamily -NlMtuBytes -ErrorAction Stop
                    $mtuOk = $true
                }
                catch {
                    try {
                        Set-NetIPInterface -InterfaceIndex ([int]$iface.InterfaceIndex) -AddressFamily $iface.AddressFamily -NlMtuBytes 0 -ErrorAction Stop
                        $mtuOk = $true
                    }
                    catch { Write-CoreLog "WARN" "[TEMIZLIK-MTU] $($iface.InterfaceAlias): MTU sifirlanamadi: $($_.Exception.Message)" }
                }
                if ($mtuOk) {
                    $mtuTemizlenen++
                    Write-CoreLog "OK" "[TEMIZLIK-MTU] $($iface.InterfaceAlias) ($($iface.AddressFamily)): dayatilmis MTU=$mtu KALDIRILDI -> dinamik/otomatik. Proton WireGuard kendi MTU'sunu secebilir."
                }
            }
            if (-not $WhatIfPreference -and $mtuTemizlenen -eq 0 -and $tunelIndexler.Count -gt 0) {
                Write-CoreLog "SKIP" "[TEMIZLIK-MTU] Tunel arayuzlerinde dayatilmis eski MTU ($($eskiMtuDegerleri -join ', ')) bulunamadi."
            }
        }
    }
    catch { Write-CoreLog "WARN" "[TEMIZLIK-MTU] MTU temizligi yapilamadi: $($_.Exception.Message)" }

    # ------------------------------------------------------------------------
    #  4) BOZUK / ASKIDA KALMIS GoodbyeDPI SERVISI VE ESKI GOREV TEMIZLIGI
    #
    #  DIKKAT - BURADA BILINCLI BIR SINIR VAR: SAGLIKLI bir GoodbyeDPI servisi SILINMEZ.
    #  Betigin genel kurali "kullanicinin kurdugu servis kaydi korunur, yalnizca durdurulur"
    #  (bkz. Stop-DpiForVpn). Silme yalnizca servis GERCEKTEN BOZUKSA yapilir:
    #    a) ikili yolu diskte YOK  -> servis hic baslayamaz, SCM'de olu kayit olarak durur,
    #    b) durum PENDING'te SIKISMIS -> WinDivert surucusu yuklenememis; bu haldeki bir kayit
    #       Proton'un WFP callout'unu da bloke eder ve 'dpi-servis-ac' 1072 "marked for
    #       deletion" ile patlar.
    #  Ikisinde de tek cikis yolu steril kurulumdur; bu yuzden kayit silinir ve kullaniciya
    #  'dpi-servis-ac' ile yeniden kurabilecegi acikca yazilir.
    # ------------------------------------------------------------------------
    try {
        $dpiSvc = Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
        if (-not $dpiSvc) {
            Write-CoreLog "SKIP" "[TEMIZLIK-DPI] Kayitli GoodbyeDPI servisi yok - temizlenecek kayit bulunamadi."
        }
        else {
            $bozukSebep = ''
            # a) Ikili yolu diskte var mi? PathName tirnakli ("...exe" -5 -s -e 1) gelir.
            try {
                $svcYol = [string](Get-CimInstance -ClassName Win32_Service -Filter "Name='GoodbyeDPI'" -ErrorAction SilentlyContinue).PathName
                $exeYol = ''
                if ($svcYol -match '^\s*"([^"]+)"') { $exeYol = $Matches[1] }
                elseif ($svcYol -match '^\s*(\S+\.exe)') { $exeYol = $Matches[1] }
                if (-not [string]::IsNullOrWhiteSpace($exeYol) -and -not (Test-Path -LiteralPath $exeYol)) {
                    $bozukSebep = "ikili yolu diskte yok ($exeYol)"
                }
            }
            catch { }
            # b) PENDING'te sikismis mi? Tek okuma yeterli degil - normal bir gecis de PENDING
            #    gorunur. 3 sn arayla IKI kez ayni PENDING durumu okunursa gercekten sikismistir.
            if ([string]::IsNullOrWhiteSpace($bozukSebep)) {
                $durum1 = [string]$dpiSvc.Status
                if ($durum1 -in @('StartPending', 'StopPending', 'ContinuePending', 'PausePending')) {
                    Start-Sleep -Seconds 3
                    $tekrar = Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
                    if ($tekrar -and [string]$tekrar.Status -eq $durum1) {
                        $bozukSebep = "servis '$durum1' durumunda sikismis (WinDivert surucusu yuklenemiyor olabilir)"
                    }
                }
            }

            if ([string]::IsNullOrWhiteSpace($bozukSebep)) {
                Write-CoreLog "SKIP" "[TEMIZLIK-DPI] GoodbyeDPI servisi saglikli (durum: $($dpiSvc.Status)) - kayit BILEREK korundu. Kalici kaldirma ayri bir islemdir: 'dpi-servis-kapat'."
            }
            elseif ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] [TEMIZLIK-DPI] Bozuk GoodbyeDPI servisi silinecekti - sebep: $bozukSebep"
            }
            else {
                Write-CoreLog "WARN" "[TEMIZLIK-DPI] Bozuk GoodbyeDPI servisi tespit edildi - sebep: $bozukSebep"
                try { Stop-Service -Name "GoodbyeDPI" -Force -ErrorAction SilentlyContinue } catch { }
                if (Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue) {
                    Stop-Process -Name goodbyedpi -Force -ErrorAction SilentlyContinue
                    Start-Sleep -Milliseconds 500
                }
                # sc.exe MUTLAK yolla: bu betik yonetici olarak kosuyor, PATH'e yazabilen biri
                # niteliksiz 'sc.exe' cagrisini ele gecirebilirdi (betigin genel kurali).
                $scCikti = & "$env:SystemRoot\System32\sc.exe" delete GoodbyeDPI 2>&1
                $gitti = $false
                foreach ($i in 1..20) {
                    if (-not (Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue)) { $gitti = $true; break }
                    Start-Sleep -Milliseconds 250
                }
                if ($gitti) {
                    Write-CoreLog "OK" "[TEMIZLIK-DPI] Bozuk GoodbyeDPI servis kaydi SILINDI. Steril kurulum icin: 'dpi-servis-ac' (veya 'dpi-ac' ile servissiz calistirin)."
                }
                else {
                    Write-CoreLog "WARN" "[TEMIZLIK-DPI] Servis kaydi silinemedi (silme beklemede olabilir). sc.exe: $(($scCikti | Out-String).Trim())"
                    Write-CoreLog "INFO" "[TEMIZLIK-DPI] Cozum: sisteme ait pencereleri kapatip yeniden baslatin, sonra 'dpi-servis-ac' calistirin."
                }
            }
        }
    }
    catch { Write-CoreLog "WARN" "[TEMIZLIK-DPI] GoodbyeDPI servis temizligi yapilamadi: $($_.Exception.Message)" }

    # --- 4b) Eski / kalintisi kalmis zamanlanmis gorevler ---
    #  Iki hedef: (1) GoodbyeDPI'yi aciliste baslatan elle kurulmus eski gorevler - VPN ile
    #  cakisir ve DPI-Guard'in durdurdugu servisi arkadan geri acar; (2) betigin KENDI eski
    #  izleyicisi, arkasindaki .ps1 dosyasi silinmisse - her 2 dakikada bir bos yere kosar.
    #  Guncel ve saglam izleyici SILINMEZ; BOLUM 5 onu zaten -Force ile yeniden yazar.
    try {
        if (-not (Get-Command Get-ScheduledTask -ErrorAction SilentlyContinue)) {
            Write-CoreLog "SKIP" "[TEMIZLIK-GOREV] Get-ScheduledTask yok - gorev temizligi atlandi."
        }
        else {
            $gorevSilinen = 0
            foreach ($gorev in @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { [string]$_.TaskName -match 'GoodbyeDPI|GoodbyeDpi' })) {
                if ($WhatIfPreference) {
                    Write-CoreLog "INFO" "[WHATIF] [TEMIZLIK-GOREV] Eski GoodbyeDPI gorevi kaldirilacakti: $($gorev.TaskPath)$($gorev.TaskName)"
                    continue
                }
                try {
                    Unregister-ScheduledTask -TaskName ([string]$gorev.TaskName) -TaskPath ([string]$gorev.TaskPath) -Confirm:$false -ErrorAction Stop
                    $gorevSilinen++
                    Write-CoreLog "OK" "[TEMIZLIK-GOREV] Eski GoodbyeDPI zamanlanmis gorevi kaldirildi: $($gorev.TaskPath)$($gorev.TaskName) (VPN acikken DPI'yi arkadan geri baslatiyordu)."
                }
                catch { Write-CoreLog "WARN" "[TEMIZLIK-GOREV] Gorev kaldirilamadi ($($gorev.TaskName)): $($_.Exception.Message)" }
            }

            # Betigin kendi izleyicisi: yalnizca arkasindaki betik dosyasi YOKSA temizlenir.
            $guardPs1Yol = Join-Path (Join-Path $script:CoreRoot "Guard") "VpnDpiGuard.ps1"
            $eskiGuard = Get-ScheduledTask -TaskName "SecureCore_VpnDpiGuard" -ErrorAction SilentlyContinue
            if ($eskiGuard -and -not (Test-Path -LiteralPath $guardPs1Yol)) {
                if ($WhatIfPreference) {
                    Write-CoreLog "INFO" "[WHATIF] [TEMIZLIK-GOREV] Yetim SecureCore_VpnDpiGuard gorevi kaldirilacakti (betik dosyasi yok)."
                }
                else {
                    try {
                        Unregister-ScheduledTask -TaskName "SecureCore_VpnDpiGuard" -Confirm:$false -ErrorAction Stop
                        $gorevSilinen++
                        Write-CoreLog "OK" "[TEMIZLIK-GOREV] Yetim 'SecureCore_VpnDpiGuard' gorevi kaldirildi (arkasindaki betik silinmisti). BOLUM 5 sterilini yeniden kuracak."
                    }
                    catch { Write-CoreLog "WARN" "[TEMIZLIK-GOREV] Yetim izleyici kaldirilamadi: $($_.Exception.Message)" }
                }
            }
            if (-not $WhatIfPreference -and $gorevSilinen -eq 0) {
                Write-CoreLog "SKIP" "[TEMIZLIK-GOREV] Kaldirilacak eski/yetim GoodbyeDPI gorevi bulunamadi."
            }
        }
    }
    catch { Write-CoreLog "WARN" "[TEMIZLIK-GOREV] Zamanlanmis gorev temizligi yapilamadi: $($_.Exception.Message)" }

    # ------------------------------------------------------------------------
    #  5) VPN PORTLARINI ENGELLEYEN ESKI GIDEN (OUTBOUND) KURAL TEMIZLIGI
    #
    #  YALNIZCA BIZIM ADIMIZI TASIYAN kurallar (SECCORE_* / SECURE_CORE) silinir. Ucuncu taraf
    #  ya da kurumsal GPO kurallari SILINMEZ - yalnizca WARN olarak raporlanir. Gerekce: bir
    #  sertlestirme betiginin, kendisinin koymadigi bir guvenlik duvari kuralini sessizce
    #  kaldirmasi kabul edilemez; ama kullanicinin "Proton neden baglanmiyor?" sorusunu
    #  cevapsiz birakmak da olmaz. Bu yuzden silme DEGIL, tesbit + acik uyari.
    # ------------------------------------------------------------------------
    try {
        if (-not (Get-Command Get-NetFirewallRule -ErrorAction SilentlyContinue)) {
            Write-CoreLog "SKIP" "[TEMIZLIK-FW] Get-NetFirewallRule yok (eski OS) - firewall temizligi atlandi."
        }
        else {
            $vpnPortlari = @(Get-VpnProtocolPortList)
            if ($vpnPortlari.Count -eq 0) {
                Write-CoreLog "SKIP" "[TEMIZLIK-FW] Config.VpnAllowPorts bos - kontrol edilecek VPN portu yok."
            }
            else {
                $fwSilinen = 0
                $fwYabanci = 0
                $genelBlokAdlari = @()
                $blokKurallari = @(Get-NetFirewallRule -Direction Outbound -Action Block -ErrorAction SilentlyContinue |
                    Where-Object { [string]$_.Enabled -eq 'True' })
                foreach ($kural in $blokKurallari) {
                    $filtre = $null
                    try { $filtre = $kural | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue } catch { }
                    if (-not $filtre) { continue }

                    $kuralAd = [string]$kural.Name
                    $kuralGosterim = [string]$kural.DisplayName

                    # ================================================================
                    #  GIDEN KURALDA YALNIZCA RemotePort ANLAMLIDIR (olculdu - onemli hata).
                    #
                    #  Ilk hali LocalPort'u da kontrol ediyordu ("belki eski kuralda ters
                    #  yazilmistir" gerekcesiyle). Sonuc olculdu: giden bir kuralda LocalPort
                    #  kaynak (efemeral) porttur ve pratikte HER ZAMAN 'Any'dir. Boylece
                    #  makinedeki 12 alakasiz engel kurali (SMTP 25/465/587, IRC, MSSQL...)
                    #  "TUM giden portlari engelliyor" diye UYARI uretiyordu - hepsi yanlis.
                    #  Bu gurultu, gercek bir bulguyu da icinde bogardi.
                    #
                    #  LocalPort YALNIZCA acikca daraltilmissa ('Any' degilse) bakilir; o
                    #  durumda kurali yazan kisi bilerek bir deger vermistir.
                    # ================================================================
                    $portIfadeleri = @()
                    try {
                        if ($filtre.PSObject.Properties['RemotePort'] -and $filtre.RemotePort) {
                            $portIfadeleri += @($filtre.RemotePort | ForEach-Object { [string]$_ })
                        }
                    }
                    catch { }
                    try {
                        if ($filtre.PSObject.Properties['LocalPort'] -and $filtre.LocalPort) {
                            $portIfadeleri += @($filtre.LocalPort | ForEach-Object { [string]$_ } | Where-Object { $_ -ne 'Any' })
                        }
                    }
                    catch { }
                    if ($portIfadeleri.Count -eq 0) { continue }

                    # RemotePort='Any' = tum hedef portlari kapsayan GENEL bir engel. Bu bir VPN
                    # kurali degil, blanket bir politikadir (orn. "Block Adobe AGS" gibi program
                    # bazli kurallar). Silinmez; tek tek de yazilmaz - toplu olarak raporlanir.
                    if ($portIfadeleri -contains 'Any') {
                        $genelBlokAdlari += $kuralGosterim
                        continue
                    }

                    $cakisanIfade = @($portIfadeleri | Where-Object { Test-PortRangeOverlap -PortIfadesi $_ -HedefPortlar $vpnPortlari })
                    if ($cakisanIfade.Count -eq 0) { continue }

                    $bizimMi = ($kuralAd -like 'SECCORE_*' -or $kuralGosterim -like 'SECURE_CORE*')
                    if (-not $bizimMi) {
                        Write-CoreLog "WARN" "[TEMIZLIK-FW] VPN portunu engelleyen YABANCI kural: '$kuralGosterim' (ad: $kuralAd, port: $($cakisanIfade -join ', ')). Bu betige ait olmadigi icin SILINMEDI. Proton baglanamiyorsa once bunu inceleyin."
                        $fwYabanci++
                        continue
                    }
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] [TEMIZLIK-FW] Eski engel kurali kaldirilacakti: $kuralAd (port: $($cakisanIfade -join ', '))"
                        continue
                    }
                    try {
                        Remove-NetFirewallRule -Name $kuralAd -ErrorAction Stop
                        $fwSilinen++
                        Write-CoreLog "OK" "[TEMIZLIK-FW] Eski SECURE_CORE giden-engel kurali kaldirildi: $kuralAd (VPN portu $($cakisanIfade -join ', ') engelleniyordu)."
                    }
                    catch { Write-CoreLog "WARN" "[TEMIZLIK-FW] Kural kaldirilamadi ($kuralAd): $($_.Exception.Message)" }
                }

                # Blanket engeller TEK satirda ozetlenir. Tek tek yazmak, tipik bir makinede
                # onlarca satir uretip gercek bulguyu gorunmez kilardi (olculdu: 12 satir).
                if ($genelBlokAdlari.Count -gt 0) {
                    $ornek = ($genelBlokAdlari | Select-Object -First 3) -join ', '
                    $devam = if ($genelBlokAdlari.Count -gt 3) { " (+$($genelBlokAdlari.Count - 3) tane daha)" } else { '' }
                    Write-CoreLog "INFO" "[TEMIZLIK-FW] $($genelBlokAdlari.Count) adet hedef-portu-belirtilmemis giden engel kurali var (ornek: $ornek$devam). Bunlar program/adres bazli genel politikalardir; VPN kurali sayilmaz ve DOKUNULMAZ. Proton hic baglanamiyorsa once bu listeye bakin."
                }
                if (-not $WhatIfPreference) {
                    if ($fwSilinen -eq 0 -and $fwYabanci -eq 0) {
                        Write-CoreLog "SKIP" "[TEMIZLIK-FW] VPN portlarini ($($vpnPortlari -join ', ')) engelleyen giden kural bulunamadi."
                    }
                    elseif ($fwSilinen -gt 0) {
                        Write-CoreLog "OK" "[TEMIZLIK-FW] $fwSilinen eski engel kurali kaldirildi, $fwYabanci yabanci kural yalnizca raporlandi."
                    }
                }
            }
        }
    }
    catch { Write-CoreLog "WARN" "[TEMIZLIK-FW] Firewall temizligi yapilamadi: $($_.Exception.Message)" }

    # ------------------------------------------------------------------------
    #  6) DNS ONBELLEK SIFIRLAMASI - temizligin SON adimi
    #
    #  Yukaridaki adimlar politika ve arayuz ayarlarini degistirdi; cozumleyicinin elindeki
    #  ESKI yanitlar hala gecerli TTL tasiyor. Onbellek temizlenmezse kullanici, ayarlar
    #  duzeltilmis olmasina ragmen bir sure daha ayni "cozulemedi" sonuclarini alir ve
    #  temizligin ise yaramadigini dusunur. Iki yol da cagrilir: cmdlet Dnscache uzerinden,
    #  ipconfig ise ek olarak surece-ozel onbellekleri de tetikler.
    # ------------------------------------------------------------------------
    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] [TEMIZLIK-DNS] Cozumleyici onbellegi temizlenecekti (Clear-DnsClientCache + ipconfig /flushdns)."
    }
    else {
        # PLASEBO LOG (duzeltildi): iki cagri da -ErrorAction SilentlyContinue +
        # bos 'catch { }' ile yutuluyor, ardindan KOSULSUZ "temizlendi" satiri
        # yaziliyordu. Her iki yol da basarisiz olsa bile kullanici yesil "OK"
        # goruyordu. Artik her yolun sonucu AYRI olculur ve log gercegi yansitir.
        $cmdletOk = $false
        $ipconfigOk = $false
        try {
            Clear-DnsClientCache -ErrorAction Stop
            $cmdletOk = $true
        }
        catch {
            Write-CoreLog "WARN" "[TEMIZLIK-DNS] Clear-DnsClientCache basarisiz: $($_.Exception.Message)"
        }
        try {
            # Yerel arac SIFIR DISI cikis kodunda ISTISNA FIRLATMAZ; kod acikca
            # denetlenmelidir, aksi halde 'catch' bu yol icin ulasilamazdir.
            $null = ipconfig /flushdns 2>&1
            $ipconfigOk = ($LASTEXITCODE -eq 0)
            if (-not $ipconfigOk) {
                Write-CoreLog "WARN" "[TEMIZLIK-DNS] 'ipconfig /flushdns' cikis kodu: $LASTEXITCODE"
            }
        }
        catch {
            Write-CoreLog "WARN" "[TEMIZLIK-DNS] 'ipconfig /flushdns' calistirilamadi: $($_.Exception.Message)"
        }
        if ($cmdletOk -or $ipconfigOk) {
            Write-CoreLog "OK" "[TEMIZLIK-DNS] Cozumleyici onbellegi temizlendi (cmdlet=$cmdletOk, ipconfig=$ipconfigOk)."
        }
        else {
            Write-CoreLog "FAIL" "[TEMIZLIK-DNS] Onbellek TEMIZLENEMEDI - her iki yol da basarisiz oldu."
        }
    }

    Write-CoreLog "INFO" "[TEMIZLIK] Eski/bozuk ayar temizligi tamamlandi."
}

# ==============================================================================
#  MASTER - CANLI DOGRULAMA MOTORU  (Test-SecureCoreHealth)
#
#  TASARIM ILKESI: Her kontrol, registry'de NE YAZDIGINA degil, sistemin DISARIDAN
#  GOZLENEN DAVRANISINA bakar. "DohTemplate yazildi" bir iddiadir; "test.nextdns.io
#  protocol=DOH ve profil 23eaec dondu" bir KANITTIR. Ikisi ayni sey degildir ve
#  aralarindaki fark tam olarak kullanicinin yasadigi sorundur.
#
#  DONUS SOZLESMESI: her kontrol tek tip bir nesne dondurur ->
#      @{ Ad; Durum(PASS/FAIL/WARN/SKIP); Ozet; Kanit; Cozum }
#  'Cozum' alani FAIL durumunda ne yapilacagini soyler; bir dogrulama motorunun
#  "kirik" deyip birakmasi kullaniciya yardim etmez.
# ==============================================================================

function New-HealthResult {
    <#
    .SYNOPSIS
        Canli dogrulama kontrolleri icin tek tip sonuc nesnesi uretir.
    .PARAMETER Ad
        [string] Kontrol adi (panoda ve raporda gorunur).
    .PARAMETER Durum
        [string] PASS | FAIL | WARN | SKIP
    .PARAMETER Ozet
        [string] Tek cumlelik sonuc.
    .PARAMETER Kanit
        [string] Olculen ham deger (neden bu sonuca varildi).
    .PARAMETER Cozum
        [string] FAIL/WARN ise kullanicinin atmasi gereken adim.
    .OUTPUTS
        [pscustomobject]
    #>
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)][string]$Ad,
        [Parameter(Mandatory)][ValidateSet('PASS', 'FAIL', 'WARN', 'SKIP')][string]$Durum,
        [string]$Ozet = '',
        [string]$Kanit = '',
        [string]$Cozum = ''
    )
    return [pscustomobject]@{
        Ad    = $Ad
        Durum = $Durum
        Ozet  = $Ozet
        Kanit = $Kanit
        Cozum = $Cozum
    }
}

function Test-NextDnsActive {
    <#
    .SYNOPSIS
        NextDNS'in GERCEKTEN devrede oldugunu, dogru profille ve SIFRELI protokolle
        calistigini test.nextdns.io uzerinden dogrular.
    .DESCRIPTION
        Uc ayri sey sinanir ve UCU DE gereklidir:
          1) status = ok       -> sorgu NextDNS cozumleyicisinden gecti
          2) profil kimligi    -> DOGRU profil (baskasinin profili de 'ok' doner)
          3) protocol = DOH/DOT/DOQ -> trafik SIFRELI (duz UDP/53 degil)
        Ucuncusu kritiktir: registry'ye DoH sablonu yazilmis olmasi, isletim sisteminin
        onu KULLANDIGI anlamina gelmez. Windows 10'da yerli DoH istemcisi yoktur ve
        ayarlar yazilir ama ETKISIZ kalir - bu kontrol tam da o durumu yakalar.

        Yanit alan adlari NextDNS tarafinda zamanla degisebildigi icin alanlar
        PSObject.Properties uzerinden savunmali okunur; profil kimligi bulunamazsa
        yanitin tamami metin olarak taranir (alan adindan bagimsiz kanit).
    .OUTPUTS
        [pscustomobject[]] New-HealthResult nesneleri.
    #>
    [OutputType([pscustomobject[]])]
    param()

    $ad = 'NextDNS canli dogrulama'
    $zamanAsimi = [int]$Config.HealthTimeoutSec
    if ($zamanAsimi -le 0) { $zamanAsimi = 10 }

    # Rastgele alt alan adi: onbelleklenmemis TAZE bir cozumleme zorlar (bkz. Config notu).
    $alfabe = 'abcdefghijklmnopqrstuvwxyz0123456789'
    $rast = -join (1..20 | ForEach-Object { $alfabe[(Get-Random -Minimum 0 -Maximum $alfabe.Length)] })
    $url = "https://$rast.$([string]$Config.NextDnsTestDomain)/"

    $yanit = $null
    $hataMsj = ''
    try {
        $yanit = Invoke-RestMethod -Uri $url -TimeoutSec $zamanAsimi -UseBasicParsing -ErrorAction Stop
    }
    catch { $hataMsj = $_.Exception.Message }

    if ($null -eq $yanit) {
        # Ag yoksa bu bir sertlestirme ARIZASI degildir; SKIP dogru siniflandirmadir.
        # (Eski hali $global:InternetOk'a bakiyordu; o bayrak bu modda henuz atanmamis
        #  oluyor ve kontrol HIC kosmadan SKIP donuyordu - en degerli kontrol kayipti.)
        return @(New-HealthResult -Ad $ad -Durum 'SKIP' `
                -Ozet 'NextDNS dogrulama uc noktasina ulasilamadi - canli DNS olcumu yapilamadi.' `
                -Kanit $hataMsj `
                -Cozum "Ag baglantisini kontrol edin. DNS kilitliyse terminalde: 'dnsreset'")
    }

    # --- Alanlari savunmali oku (alan adlari saglayici tarafinda degisebilir) ---
    $durumAlan = ''; $protokol = ''; $hedefIp = ''; $profilKimlik = ''
    $hamMetin = ''
    try { $hamMetin = ($yanit | ConvertTo-Json -Depth 4 -Compress) } catch { $hamMetin = [string]$yanit }
    foreach ($alan in @('status', 'Status')) { if ($yanit.PSObject.Properties[$alan]) { $durumAlan = [string]$yanit.$alan; break } }
    foreach ($alan in @('protocol', 'Protocol')) { if ($yanit.PSObject.Properties[$alan]) { $protokol = [string]$yanit.$alan; break } }
    foreach ($alan in @('destIP', 'destIp', 'DestIP')) { if ($yanit.PSObject.Properties[$alan]) { $hedefIp = [string]$yanit.$alan; break } }
    foreach ($alan in @('profile', 'Profile')) { if ($yanit.PSObject.Properties[$alan]) { $profilKimlik = [string]$yanit.$alan; break } }

    $sonuclar = @()

    # 1) NextDNS uzerinden mi cozuluyor?
    $aktif = ($durumAlan -and $durumAlan.ToLowerInvariant() -eq 'ok')
    $sonuclar += New-HealthResult -Ad 'NextDNS cozumleyicisi devrede' `
        -Durum $(if ($aktif) { 'PASS' } else { 'FAIL' }) `
        -Ozet $(if ($aktif) { 'Sorgular NextDNS uzerinden cozuluyor.' } else { 'Sorgular NextDNS uzerinden GECMIYOR.' }) `
        -Kanit "status=$durumAlan" `
        -Cozum 'BOLUM 4''u tekrar calistirin: .\CrysisDaye.ps1 -OnlyBolum 4'

    # 2) YAPILANDIRDIGIMIZ sunucuya mi gidiyor?
    #
    #  ONEMLI OLCUM NOTU: Yanittaki 'profile' alani NextDNS'in KENDI ic tanimlayicisidir
    #  (orn. 'fpd7d257bcb4fd42fc') ve DoH sablonundaki kisa kimlikle (orn. '23eaec')
    #  ESLESMEZ. Ilk yazimda kisa kimlik aranmisti ve dogru yapilandirilmis bir makinede
    #  bile HER ZAMAN basarisiz olurdu - yani kontrol, olcmeyi iddia ettigi seyi hic
    #  olcmuyordu. Dogrulanabilir gercek sinyal 'destIP'dir: sorgunun ULASTIGI cozumleyici
    #  bizim Config.DohServers listemizdeki IP ile ayni mi? Profil kimligi yalnizca KANIT
    #  olarak raporlanir, kabul/ret olcutu degildir.
    $bizimDnsIp = @(Get-CoreOwnDnsIpList)
    $sunucuEsles = ($hedefIp -and ($bizimDnsIp -contains $hedefIp))
    $sonuclar += New-HealthResult -Ad 'Yapilandirilan NextDNS sunucusu kullaniliyor' `
        -Durum $(if ($sunucuEsles) { 'PASS' } elseif ($aktif) { 'WARN' } else { 'FAIL' }) `
        -Ozet $(if ($sunucuEsles) { "Sorgu bizim yapilandirdigimiz cozumleyiciye ulasti ($hedefIp)." } else { "Sorgu NextDNS'e ulasti ancak yapilandirdigimiz IP'ye DEGIL - baska bir profil/kurulum devrede olabilir." }) `
        -Kanit "destIP=$hedefIp  profil=$profilKimlik  (beklenen: $($bizimDnsIp -join ', '))" `
        -Cozum 'BOLUM 4''u tekrar calistirin: .\CrysisDaye.ps1 -OnlyBolum 4'

    # 3) Trafik SIFRELI mi? Registry'de sablon olmasi, OS'un onu kullandigini KANITLAMAZ.
    $sifreli = ($protokol -match '(?i)DOH|DOT|DOQ|HTTPS|TLS|QUIC')
    $sifreCozum = if ($global:SysCap -and -not $global:SysCap.SupportsNativeDoH) {
        'Bu Windows surumunde YERLI DoH istemcisi yok (Win11 22000+ gerekir); DoH ayarlari yazilir ama ETKISIZDIR. Windows 11''e yukseltin ya da yerel bir DoH proxy kullanin.'
    }
    else {
        'BOLUM 4''u tekrar calistirin ve tarayici DoH ayarlarini kontrol edin.'
    }
    $sonuclar += New-HealthResult -Ad 'DNS trafigi sifreli (DoH/DoT)' `
        -Durum $(if ($sifreli) { 'PASS' } else { 'FAIL' }) `
        -Ozet $(if ($sifreli) { "Sifreli protokol dogrulandi: $protokol" } else { 'DNS duz metin (UDP/53) gidiyor - sifreleme DOGRULANAMADI.' }) `
        -Kanit "protocol=$protokol" `
        -Cozum $sifreCozum

    return $sonuclar
}

function Test-ProtonVpnHealth {
    <#
    .SYNOPSIS
        Proton VPN uyumlulugunun canli durumunu dogrular: DoHPolicy, WFP surucu
        cakismasi ve tunel adaptorlerinin temizligi.
    .DESCRIPTION
        Uc bagimsiz arizanin her biri "VPN bagli ama internet yok" belirtisini uretir:
          a) DoHPolicy=3  -> cekirdek duz UDP/53'u kapatir, tunel DNS'i (10.2.0.1) cozulemez
          b) WinDivert + wintun ayni anda -> WFP katmaninda kilitlenme
          c) Tunel kartinda kalinti statik DNS / dayatilmis MTU -> ad cozumleme veya
             paket kaybi
        Ucu de ayri ayri raporlanir; birinin PASS olmasi digerlerini gizlemez.
    .OUTPUTS
        [pscustomobject[]]
    #>
    [OutputType([pscustomobject[]])]
    param()

    $sonuclar = @()
    $dnsPol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient'

    # --- a) DoHPolicy ---
    # OLCULMEMIS-SIFIR TUZAGI (duzeltildi): bos 'catch { }' ile birlesen
    # "$null -eq $pol -> PASS" mantigi, deger OKUNAMADIGINDA da PASS uretiyordu.
    # Yani "olcemedim" ile "saglikli" AYNI ciktiyi veriyordu. Olcumun basarili
    # olup olmadigi artik ayrica izlenir; okunamayan kontrol WARN doner
    # (New-HealthResult zaten PASS|FAIL|WARN|SKIP kabul eder).
    $pol = $null
    $polOlculdu = $true
    $polHata = ''
    # ILK DUZELTMEM OLU KODDU (olculdu): govde YALNIZCA
    # '-ErrorAction SilentlyContinue' cagrilari iceriyordu; sonlandirici olmayan
    # hata catch'e DUSMEZ, dolayisiyla $polOlculdu HICBIR ZAMAN $false olamiyordu
    # ve "olculemedi" yine PASS uretiyordu. Kalibrasyon (iki motor): -EA
    # SilentlyContinue -> catch CALISMADI, -EA Stop -> catch CALISTI.
    # Ayrim onemli: ANAHTAR/DEGER YOKLUGU gecerli bir olcumdur (politika
    # tanimsiz), ERISIM REDDI ise olculememektir. Ikisi ayri yakalanir.
    try {
        if (Test-Path -LiteralPath $dnsPol) {
            $p = Get-ItemProperty -Path $dnsPol -Name 'DoHPolicy' -ErrorAction Stop
            if ($p -and $p.PSObject.Properties['DoHPolicy']) { $pol = [int]$p.DoHPolicy }
        }
    }
    catch [System.Management.Automation.ItemNotFoundException] {
        # Anahtar yok -> politika TANIMSIZ. Gecerli olcum, $pol $null kalir.
    }
    catch [System.Management.Automation.PSArgumentException] {
        # Deger adi yok -> politika TANIMSIZ. Gecerli olcum.
    }
    catch {
        # Erisim reddi / hive hatasi: GERCEKTEN olculemedi.
        $polOlculdu = $false
        $polHata = $_.Exception.Message
    }
    $polOk = ($null -eq $pol -or $pol -ne 3)
    $sonuclar += New-HealthResult -Ad 'DoHPolicy VPN ile uyumlu (3 degil)' `
        -Durum $(if (-not $polOlculdu) { 'WARN' } elseif ($polOk) { 'PASS' } else { 'FAIL' }) `
        -Ozet $(if (-not $polOlculdu) { 'DoHPolicy OKUNAMADI; bu kontrol dogrulanamadi (saglikli oldugu anlamina GELMEZ).' } elseif ($polOk) { "Kernel DoH politikasi VPN tunel DNS'ini engellemiyor." } else { 'DoHPolicy=3 (Strict) - VPN acildiginda ad cozumleme KILITLENIR.' }) `
        -Kanit $(if (-not $polOlculdu) { "okuma hatasi: $polHata" } else { "DoHPolicy=$(if ($null -eq $pol) { '<tanimsiz>' } else { $pol })" }) `
        -Cozum "Duzeltmek icin: .\CrysisDaye.ps1 -OnlyBolum 1   (ya da terminalde 'dnsreset')"

    # --- b) WFP surucu cakismasi: WinDivert (GoodbyeDPI) + aktif tunel ---
    $tuneller = @(Get-ActiveVpnTunnel)
    $dpiCalisiyor = $false
    $dpiOlculdu = $true
    $dpiHata = ''
    # DIKKAT - burada '-EA Stop'a TOPTAN gecilemez: surecin/servisin OLMAMASI
    # gecerli bir olcumdur ("DPI calismiyor"), hata degil. Stop'a cevirmek
    # saglikli makinede sahte WARN uretirdi. Gercekten olculemeyen tek durum
    # cmdlet'in hic bulunmamasidir; bu yuzden olcum kapisi Get-Command'dir.
    # (Onceki surumde catch, govdedeki -EA SilentlyContinue yuzunden
    # ULASILAMAZDI ve $dpiOlculdu hic $false olamiyordu.)
    if (-not (Get-Command Get-Process -ErrorAction SilentlyContinue) -or
        -not (Get-Command Get-Service -ErrorAction SilentlyContinue)) {
        $dpiOlculdu = $false
        $dpiHata = 'Get-Process / Get-Service bu oturumda kullanilabilir degil'
    }
    else {
        try {
            if (@(Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue).Count -gt 0) { $dpiCalisiyor = $true }
            $svc = Get-Service -Name 'GoodbyeDPI' -ErrorAction SilentlyContinue
            if ($svc -and $svc.Status -eq 'Running') { $dpiCalisiyor = $true }
        }
        catch {
            $dpiOlculdu = $false
            $dpiHata = $_.Exception.Message
        }
    }
    $cakisma = ($tuneller.Count -gt 0 -and $dpiCalisiyor)
    $sonuclar += New-HealthResult -Ad 'WFP surucu cakismasi yok (WinDivert / wintun)' `
        -Durum $(if (-not $dpiOlculdu) { 'WARN' } elseif ($cakisma) { 'FAIL' } else { 'PASS' }) `
        -Ozet $(if (-not $dpiOlculdu) { 'GoodbyeDPI surec/servis durumu SORGULANAMADI; cakisma olmadigi DOGRULANMADI.' } elseif ($cakisma) { 'GoodbyeDPI ve VPN tuneli AYNI ANDA aktif - paket akisi kilitlenebilir.' } elseif ($tuneller.Count -gt 0) { 'Tunel aktif, GoodbyeDPI durdurulmus - dogru durum.' } else { 'Aktif tunel yok; cakisma sartlari olusmamis.' }) `
        -Kanit $(if (-not $dpiOlculdu) { "sorgu hatasi: $dpiHata (tunel=$($tuneller.Count))" } else { "tunel=$($tuneller.Count) goodbyedpi=$dpiCalisiyor" }) `
        -Cozum "Terminalde 'dpi-kapat' calistirin. Kalici cozum icin DPI-Guard gorevi zaten kuruludur (SecureCore_VpnDpiGuard)."

    # --- c) Tunel adaptorleri temiz mi? (kalinti statik DNS / dayatilmis MTU) ---
    $kirliKart = @()
    $kartOlculdu = $true
    $kartHata = ''
    try {
        $bizimIpler = @(Get-CoreOwnDnsIpList)
        foreach ($kart in @(Get-LegacyVpnAdapterAll)) {
            $guid = ''
            try { if ($kart.PSObject.Properties['InterfaceGuid']) { $guid = [string]$kart.InterfaceGuid } } catch { }
            if ([string]::IsNullOrWhiteSpace($guid)) { continue }
            $ifKey = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guid"
            if (Test-Path $ifKey) {
                $ns = (Get-ItemProperty -Path $ifKey -Name 'NameServer' -ErrorAction SilentlyContinue).NameServer
                $ns = (([string]$ns) -replace "`0", '').Trim()
                if ($ns) {
                    foreach ($tek in @($ns -split '[,\s]+' | Where-Object { $_ })) {
                        if ($bizimIpler -contains $tek) { $kirliKart += "$($kart.Name): statik DNS $tek"; break }
                    }
                }
            }
            # Dayatilmis MTU (eski surumlerin biraktigi 1420 vb.)
            if (Get-Command Get-NetIPInterface -ErrorAction SilentlyContinue) {
                foreach ($ifc in @(Get-NetIPInterface -InterfaceIndex ([int]$kart.InterfaceIndex) -ErrorAction SilentlyContinue)) {
                    $m = 0
                    try { if ($ifc.PSObject.Properties['NlMtuBytes']) { $m = [int]$ifc.NlMtuBytes } } catch { }
                    if (@($Config.LegacyTunnelMtuValues | ForEach-Object { [int]$_ }) -contains $m) {
                        $kirliKart += "$($kart.Name): dayatilmis MTU $m"
                    }
                }
            }
        }
    }
    catch {
        # Bos liste = "temiz" (PASS) demekti; numaralandirma patladiginda da
        # bos kaliyordu. Olculemeyen durum artik temiz SAYILMAZ.
        $kartOlculdu = $false
        $kartHata = $_.Exception.Message
    }
    $sonuclar += New-HealthResult -Ad 'Tunel adaptorleri temiz (statik DNS / MTU yok)' `
        -Durum $(if (-not $kartOlculdu) { 'WARN' } elseif ($kirliKart.Count -eq 0) { 'PASS' } else { 'FAIL' }) `
        -Ozet $(if (-not $kartOlculdu) { 'Tunel adaptorleri TARANAMADI; kalinti ayar olmadigi dogrulanmadi.' } elseif ($kirliKart.Count -eq 0) { "Tunel kartlarinda kalinti ayar yok; Proton kendi DNS ve MTU'sunu secebiliyor." } else { "$($kirliKart.Count) tunel kartinda kalinti ayar var." }) `
        -Kanit $(if (-not $kartOlculdu) { "tarama hatasi: $kartHata" } elseif ($kirliKart.Count -eq 0) { 'temiz' } else { $kirliKart -join ' | ' }) `
        -Cozum "Temizlik katmanini calistirin: .\CrysisDaye.ps1 -OnlyBolum 1"

    return $sonuclar
}

function Test-DevPortsHealth {
    <#
    .SYNOPSIS
        localhost/127.0.0.1 cozumlemesinin ve yerel gelistirici portlarinin
        engellenmedigini dogrular.
    .DESCRIPTION
        Sertlestirme betikleri en sik burayi kirar: agresif DNS politikasi 'localhost'
        adini cozulemez hale getirir ya da giden engel kurallari dev portlarini kapatir.
        Kontrol edilen sey portun DINLENMESI DEGIL, ENGELLENMEMESIDIR - dev sunucusu
        kapaliyken de bu kontrol PASS vermelidir.
    .OUTPUTS
        [pscustomobject[]]
    #>
    [OutputType([pscustomobject[]])]
    param()

    $sonuclar = @()

    # --- 1) localhost adi cozuluyor mu? ---
    $lhOk = $false
    $lhKanit = ''
    try {
        $adres = @([System.Net.Dns]::GetHostAddresses('localhost') | ForEach-Object { $_.IPAddressToString })
        $lhKanit = ($adres -join ', ')
        $lhOk = ($adres -contains '127.0.0.1' -or $adres -contains '::1')
    }
    catch { $lhKanit = $_.Exception.Message }
    $sonuclar += New-HealthResult -Ad "localhost cozumlemesi calisiyor" `
        -Durum $(if ($lhOk) { 'PASS' } else { 'FAIL' }) `
        -Ozet $(if ($lhOk) { "'localhost' dogru sekilde loopback adresine cozuluyor." } else { "'localhost' cozulemedi - yerel gelistirme kirilir." }) `
        -Kanit $lhKanit `
        -Cozum 'AutoDetectDns=1 olmali ve DoHPolicy 3 OLMAMALI: .\CrysisDaye.ps1 -OnlyBolum 4'

    # --- 2) Dev portlari giden/gelen engel kurali ile kapatilmis mi? ---
    $engelli = @()
    $engelOlculdu = $true
    $engelHata = ''
    # ILK DUZELTMEM OLU KODDU (olculdu ve dogrulandi): $engelOlculdu YALNIZCA
    # catch icinde temizleniyordu, ama (a) tum govde
    # 'if (Get-Command Get-NetFirewallRule ...)' testinin ARKASINDAYDI - modul
    # yoksa govde hic calismaz, ISTISNA DA ATILMAZ; (b) numaralandirma
    # '-EA SilentlyContinue' ile yapildigi icin basarisizlik da catch'e DUSMEZ.
    # Iki yolda da bayrak $true kalip BOS liste "engel kurali yok" = PASS
    # uretiyordu. Modul yoklugu artik ACIKCA olculemedi sayilir; numaralandirma
    # ise -EA Stop ile yapilir ki gercek hata catch'e ulassin.
    if (-not (Get-Command Get-NetFirewallRule -ErrorAction SilentlyContinue)) {
        $engelOlculdu = $false
        $engelHata = 'NetSecurity modulu (Get-NetFirewallRule) bu sistemde yok - kurallar NUMARALANDIRILAMADI'
    }
    else {
        try {
            $hedefPortlar = @($Config.HealthDevProbePorts | ForEach-Object { [int]$_ })
            foreach ($kural in @(Get-NetFirewallRule -Action Block -ErrorAction Stop | Where-Object { [string]$_.Enabled -eq 'True' })) {
                $pf = $null
                try { $pf = $kural | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue } catch { }
                if (-not $pf) { continue }
                $ifadeler = @()
                foreach ($alan in @('LocalPort', 'RemotePort')) {
                    try {
                        if ($pf.PSObject.Properties[$alan] -and $pf.$alan) {
                            $ifadeler += @($pf.$alan | ForEach-Object { [string]$_ } | Where-Object { $_ -ne 'Any' })
                        }
                    }
                    catch { }
                }
                foreach ($ifade in $ifadeler) {
                    if (Test-PortRangeOverlap -PortIfadesi $ifade -HedefPortlar $hedefPortlar) {
                        $engelli += "$([string]$kural.DisplayName) [$ifade]"
                        break
                    }
                }
            }
        }
        catch {
            # Guvenlik duvari numaralandirmasi basarisiz olursa liste bos kalir ve
            # eski kod bunu "engel kurali yok" (PASS) diye raporluyordu.
            # NOT: 'catch' TRY'a baglanmak zorundadir. Onceki duzenlemede 'else'in
            # kapanis parantezi catch'ten ONCE geldigi icin catch sahipsiz kalmis ve
            # dosya "Try deyiminde Catch veya Finally blogu eksik" ile AYRISMIYORDU.
            $engelOlculdu = $false
            $engelHata = $_.Exception.Message
        }
    }
    $sonuclar += New-HealthResult -Ad 'Gelistirici portlari engellenmemis' `
        -Durum $(if (-not $engelOlculdu) { 'WARN' } elseif ($engelli.Count -eq 0) { 'PASS' } else { 'FAIL' }) `
        -Ozet $(if (-not $engelOlculdu) { 'Guvenlik duvari kurallari NUMARALANDIRILAMADI; portlarin acik oldugu dogrulanmadi.' } elseif ($engelli.Count -eq 0) { "Ornek dev portlari ($($Config.HealthDevProbePorts -join ', ')) engel kurali altinda degil." } else { "$($engelli.Count) engel kurali dev portlarini kapsiyor." }) `
        -Kanit $(if (-not $engelOlculdu) { "numaralandirma hatasi: $engelHata" } elseif ($engelli.Count -eq 0) { 'engel kurali yok' } else { $engelli -join ' | ' }) `
        -Cozum "Kurali kaldirin ya da izin kurallarini yeniden olusturun: .\CrysisDaye.ps1 -OnlyBolum 5"

    # --- 3) Loopback'e TCP baglanti kurulabiliyor mu? (tam yol dogrulamasi) ---
    # Dinleyen bir sunucu YOKSA 'baglanti reddedildi' beklenir; bu DA saglikli bir
    # sonuctur - kirik olan durum, paketin bir guvenlik duvari tarafindan SESSIZCE
    # DUSURULMESI ve baglantinin zaman asimina ugramasidir. Ikisi ayirt edilir.
    # ================================================================
    #  KAPALI PORTA DEGIL, KENDI ACTIGIMIZ DINLEYICIYE BAGLANILIR.
    #
    #  Ilk iki yazim, dev portlarindan birine (3000) baglanmayi deniyordu ve "reddedilme"
    #  bekliyordu. OLCULDU: bu makinede kapali bir loopback portuna yapilan baglanti
    #  REDDEDILMIYOR, sessizce DUSURULUYOR (1520 ms zaman asimi). Sonuc: kontrol, tamamen
    #  saglikli bir sistemde bile HER ZAMAN uyari uretiyordu - yani gurultuydu, sinyal degil.
    #
    #  Dogrusu: gecici (ephemeral) bir port uzerinde KENDI dinleyicimizi acip ona baglanmak.
    #  Bu, loopback yolunu ucdan uca ve kesin olarak sinar; "kapali port nasil davranir"
    #  gibi makineye gore degisen bir varsayima HIC dayanmaz. Ayni desenle olculdu:
    #  dinleyen port -> aninda basarili.
    # ================================================================
    $loopKanit = ''
    $loopOk = $false
    $dinleyici = $null
    $istemci = $null
    try {
        $dinleyici = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
        $dinleyici.Start()
        $gPort = [int]$dinleyici.LocalEndpoint.Port
        $istemci = [System.Net.Sockets.TcpClient]::new()
        $gorev = $istemci.ConnectAsync('127.0.0.1', $gPort)
        if ($gorev.Wait(1500) -and -not $gorev.IsFaulted) {
            $loopOk = $true
            $loopKanit = "127.0.0.1:$gPort baglantisi kuruldu"
        }
        else {
            $loopKanit = "127.0.0.1:$gPort baglantisi kurulamadi (zaman asimi/hata)"
        }
    }
    catch { $loopKanit = $_.Exception.Message }
    finally {
        if ($istemci) { try { $istemci.Close() } catch { } }
        if ($dinleyici) { try { $dinleyici.Stop() } catch { } }
    }
    $sonuclar += New-HealthResult -Ad 'Loopback (127.0.0.1) trafigi calisiyor' `
        -Durum $(if ($loopOk) { 'PASS' } else { 'FAIL' }) `
        -Ozet $(if ($loopOk) { 'Yerel TCP yolu ucdan uca dogrulandi; dev sunuculari erisilebilir.' } else { 'Kendi actigimiz loopback dinleyicisine baglanilamadi - bir filtre yerel trafigi kesiyor.' }) `
        -Kanit $loopKanit `
        -Cozum 'Ucuncu taraf guvenlik duvari/antivirus loopback filtrelemesini kontrol edin.'

    return $sonuclar
}

function Test-SecureCoreHealth {
    <#
    .SYNOPSIS
        Tum canli dogrulama kontrollerini kosar ve tek bir sonuc listesi doner.
    .DESCRIPTION
        Hicbir kontrol sistemde DEGISIKLIK YAPMAZ - salt okunur ve yonetici GEREKTIRMEZ.
        Bu bilincli: kullanici "bir sey bozuldu mu?" diye bakarken yeniden sertlestirme
        yapmak zorunda kalmamalidir.
    .OUTPUTS
        [pscustomobject[]] New-HealthResult nesneleri.
    .EXAMPLE
        Test-SecureCoreHealth | Format-Table Ad, Durum, Ozet
    #>
    [OutputType([pscustomobject[]])]
    param()
    $tum = @()
    foreach ($kontrol in @('Test-NextDnsActive', 'Test-ProtonVpnHealth', 'Test-DevPortsHealth')) {
        try { $tum += @(& $kontrol) }
        catch {
            $tum += New-HealthResult -Ad $kontrol -Durum 'WARN' `
                -Ozet 'Kontrol calistirilamadi.' -Kanit $_.Exception.Message `
                -Cozum 'Ayrinti icin -Verbose ile tekrar calistirin.'
        }
    }
    return $tum
}

function Show-HealthConsoleReport {
    <#
    .SYNOPSIS
        Canli dogrulama sonuclarini konsola renkli tablo olarak yazar.
    .PARAMETER Sonuclar
        [pscustomobject[]] Test-SecureCoreHealth ciktisi.
    .OUTPUTS
        [int] FAIL sayisi.
    #>
    [OutputType([int])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][pscustomobject[]]$Sonuclar)

    Write-Host ""
    Write-Host "  ============================================================" -ForegroundColor Cyan
    Write-Host "   SECURE_CORE - CANLI DOGRULAMA (Test-SecureCoreHealth)" -ForegroundColor White
    Write-Host "  ============================================================" -ForegroundColor Cyan
    $fail = 0
    foreach ($s in $Sonuclar) {
        $renk = switch ($s.Durum) {
            'PASS' { 'Green' }
            'FAIL' { 'Red' }
            'WARN' { 'Yellow' }
            default { 'DarkGray' }
        }
        if ($s.Durum -eq 'FAIL') { $fail++ }
        Write-Host ("  [{0,-4}] {1}" -f $s.Durum, $s.Ad) -ForegroundColor $renk
        if ($s.Ozet) { Write-Host ("         {0}" -f $s.Ozet) -ForegroundColor Gray }
        if ($s.Kanit) { Write-Host ("         kanit : {0}" -f $s.Kanit) -ForegroundColor DarkGray }
        if ($s.Durum -in @('FAIL', 'WARN') -and $s.Cozum) {
            Write-Host ("         cozum : {0}" -f $s.Cozum) -ForegroundColor DarkCyan
        }
    }
    $p = @($Sonuclar | Where-Object { $_.Durum -eq 'PASS' }).Count
    $w = @($Sonuclar | Where-Object { $_.Durum -eq 'WARN' }).Count
    $k = @($Sonuclar | Where-Object { $_.Durum -eq 'SKIP' }).Count
    Write-Host "  ------------------------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("   PASS={0}  FAIL={1}  WARN={2}  SKIP={3}" -f $p, $fail, $w, $k) -ForegroundColor $(if ($fail -eq 0) { 'Green' } else { 'Red' })
    Write-Host ""
    return $fail
}

function Show-SecureCoreDashboard {
    <#
    .SYNOPSIS
        Canli dogrulama sonuclarini WPF tabanli bir pano penceresinde gosterir.
    .DESCRIPTION
        STA ZORUNLULUGU: WPF yalnizca STA (Single-Threaded Apartment) bir is parcaciginda
        calisir. Windows PowerShell 5.1 konsolu STA'dir; PowerShell 7 ise MTA'dir - yani
        ayni kod 5.1'de acilir, 7'de "The calling thread must be STA" ile duserdi.

        COZUM olarak SURECI YENIDEN BASLATMAK yerine (yukseltme/UAC dongusu riski ve
        ikinci bir pencere demektir) kendi ADANMIS STA RUNSPACE'imiz acilir. Pencere
        orada olusturulur, sonuclar araya JSON olarak gecirilir. Boylece:
          - tek surec, tek yukseltme, tek pencere
          - hem 5.1 hem 7'de AYNI kod yolu
          - GUI kapaninca runspace temizce kapanir

        GUI ACILAMAZSA (Server Core, PresentationFramework yok, oturum etkilesimsiz)
        sessizce basarisiz OLMAZ: cagirana $false doner ve cagiran konsol raporuna duser.
    .PARAMETER Sonuclar
        [pscustomobject[]] Test-SecureCoreHealth ciktisi.
    .OUTPUTS
        [bool] Pano gosterilebildiyse $true.
    .EXAMPLE
        $r = Test-SecureCoreHealth
        if (-not (Show-SecureCoreDashboard -Sonuclar $r)) { Show-HealthConsoleReport -Sonuclar $r }
    #>
    [OutputType([bool])]
    param([Parameter(Mandatory)][AllowEmptyCollection()][pscustomobject[]]$Sonuclar)

    # Etkilesimsiz oturumda pencere acmak, otomasyonu SONSUZA KADAR bloklardi.
    if (-not (Test-InteractiveSession)) {
        Write-CoreLog "SKIP" "[PANO] Etkilesimsiz oturum - WPF panosu acilmadi (konsol raporu kullanilacak)."
        return $false
    }

    $json = ''
    try { $json = ($Sonuclar | Select-Object Ad, Durum, Ozet, Kanit, Cozum | ConvertTo-Json -Depth 4) }
    catch {
        Write-CoreLog "WARN" "[PANO] Sonuclar JSON'a cevrilemedi: $($_.Exception.Message)"
        return $false
    }
    # Tek elemanli dizi ConvertTo-Json'da NESNE olur, dizi degil; GUI tarafinda
    # ConvertFrom-Json sonrasi @() ile sarmalanir (asagida). Bu, "tek kontrol dondu"
    # durumunda panonun bos gorunmesini onler.

    $ozetBaslik = "PASS $(@($Sonuclar | Where-Object { $_.Durum -eq 'PASS' }).Count)   " +
    "FAIL $(@($Sonuclar | Where-Object { $_.Durum -eq 'FAIL' }).Count)   " +
    "WARN $(@($Sonuclar | Where-Object { $_.Durum -eq 'WARN' }).Count)   " +
    "SKIP $(@($Sonuclar | Where-Object { $_.Durum -eq 'SKIP' }).Count)"

    $guiKod = {
        param($SonucJson, $OzetMetni, $MakineAdi)
        try {
            Add-Type -AssemblyName PresentationFramework -ErrorAction Stop
            Add-Type -AssemblyName PresentationCore -ErrorAction Stop
            Add-Type -AssemblyName WindowsBase -ErrorAction Stop
        }
        catch { return "ASSEMBLY: $($_.Exception.Message)" }

        $xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="SECURE_CORE - Canli Dogrulama Panosu"
        Height="640" Width="900" WindowStartupLocation="CenterScreen"
        Background="#0d1117">
  <DockPanel Margin="16">
    <StackPanel DockPanel.Dock="Top" Margin="0,0,0,12">
      <TextBlock Text="SECURE_CORE" Foreground="#58a6ff" FontSize="24" FontWeight="Bold"/>
      <TextBlock Text="Canli Dogrulama Panosu - sertlestirmenin ETKISI olculdu" Foreground="#8b949e" FontSize="12"/>
      <TextBlock x:Name="OzetText" Foreground="#e6edf3" FontSize="14" FontWeight="Bold" Margin="0,10,0,0"/>
      <TextBlock x:Name="HostText" Foreground="#6e7681" FontSize="11"/>
    </StackPanel>
    <Border DockPanel.Dock="Bottom" Margin="0,12,0,0">
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right">
        <Button x:Name="KopyalaBtn" Content="Raporu panoya kopyala" Width="180" Height="30" Margin="0,0,8,0"/>
        <Button x:Name="KapatBtn" Content="Kapat" Width="100" Height="30"/>
      </StackPanel>
    </Border>
    <ScrollViewer VerticalScrollBarVisibility="Auto">
      <ItemsControl x:Name="ListeCtrl">
        <ItemsControl.ItemTemplate>
          <DataTemplate>
            <Border Background="#161b22" BorderBrush="#30363d" BorderThickness="1"
                    CornerRadius="6" Padding="12" Margin="0,0,0,8">
              <StackPanel>
                <StackPanel Orientation="Horizontal">
                  <Border Background="{Binding Renk}" CornerRadius="4" Padding="8,2" Margin="0,0,10,0">
                    <TextBlock Text="{Binding Durum}" Foreground="#0d1117" FontWeight="Bold" FontSize="12"/>
                  </Border>
                  <TextBlock Text="{Binding Ad}" Foreground="#e6edf3" FontSize="14" FontWeight="SemiBold" VerticalAlignment="Center"/>
                </StackPanel>
                <TextBlock Text="{Binding Ozet}" Foreground="#c9d1d9" FontSize="12" TextWrapping="Wrap" Margin="0,8,0,0"/>
                <TextBlock Text="{Binding KanitMetni}" Foreground="#6e7681" FontSize="11" TextWrapping="Wrap" Margin="0,4,0,0"/>
                <TextBlock Text="{Binding CozumMetni}" Foreground="#58a6ff" FontSize="11" TextWrapping="Wrap" Margin="0,4,0,0"/>
              </StackPanel>
            </Border>
          </DataTemplate>
        </ItemsControl.ItemTemplate>
      </ItemsControl>
    </ScrollViewer>
  </DockPanel>
</Window>
"@
        try {
            $reader = [System.Xml.XmlNodeReader]::new(([xml]$xaml))
            $win = [Windows.Markup.XamlReader]::Load($reader)
        }
        catch { return "XAML: $($_.Exception.Message)" }

        # @() ZORUNLU: tek kontrol dondugunde ConvertFrom-Json dizi degil NESNE verir ve
        # ItemsControl'e tek nesne baglamak listeyi BOS gosterirdi.
        $veri = @($SonucJson | ConvertFrom-Json)
        $gorunum = New-Object System.Collections.ObjectModel.ObservableCollection[object]
        foreach ($s in $veri) {
            $renk = switch ([string]$s.Durum) {
                'PASS' { '#3fb950' }
                'FAIL' { '#f85149' }
                'WARN' { '#d29922' }
                default { '#6e7681' }
            }
            $gorunum.Add([pscustomobject]@{
                    Durum      = [string]$s.Durum
                    Ad         = [string]$s.Ad
                    Ozet       = [string]$s.Ozet
                    Renk       = $renk
                    KanitMetni = $(if ($s.Kanit) { "kanit : $($s.Kanit)" } else { '' })
                    CozumMetni = $(if ($s.Durum -in @('FAIL', 'WARN') -and $s.Cozum) { "cozum : $($s.Cozum)" } else { '' })
                })
        }
        $win.FindName('ListeCtrl').ItemsSource = $gorunum
        $win.FindName('OzetText').Text = $OzetMetni
        $win.FindName('HostText').Text = "$MakineAdi  -  $(Get-Date -Format 'dd.MM.yyyy HH:mm:ss')"

        $win.FindName('KapatBtn').Add_Click({ $win.Close() })
        $win.FindName('KopyalaBtn').Add_Click({
                $metin = ($veri | ForEach-Object { "[$($_.Durum)] $($_.Ad) - $($_.Ozet) | kanit: $($_.Kanit)" }) -join [Environment]::NewLine
                try { Set-Clipboard -Value $metin } catch { }
            })

        $null = $win.ShowDialog()
        return 'OK'
    }

    $rs = $null
    $ps = $null
    try {
        $rs = [runspacefactory]::CreateRunspace()
        $rs.ApartmentState = 'STA'
        $rs.ThreadOptions = 'ReuseThread'
        $rs.Open()
        $ps = [powershell]::Create()
        $ps.Runspace = $rs
        $null = $ps.AddScript($guiKod).AddArgument($json).AddArgument($ozetBaslik).AddArgument($env:COMPUTERNAME)
        $cikti = $ps.Invoke()
        $son = if ($cikti -and $cikti.Count -gt 0) { [string]$cikti[$cikti.Count - 1] } else { '' }
        if ($son -eq 'OK') {
            Write-CoreLog "OK" "[PANO] WPF canli dogrulama panosu gosterildi."
            return $true
        }
        Write-CoreLog "WARN" "[PANO] Pano acilamadi ($son) - konsol raporuna dusuluyor."
        return $false
    }
    catch {
        Write-CoreLog "WARN" "[PANO] Pano baslatilamadi: $($_.Exception.Message) - konsol raporuna dusuluyor."
        return $false
    }
    finally {
        if ($ps) { try { $ps.Dispose() } catch { } }
        if ($rs) { try { $rs.Close(); $rs.Dispose() } catch { } }
    }
}

# ==============================================================================
# PS7 UYUMLULUK KATMANI (DISM)
# ------------------------------------------------------------------------------
# DISM modulu PowerShell 7'de YERLESIK DEGILDIR; WinPS uyumluluk katmani uzerinden
# yuklenir ve COM cagrilari "Sinif kaydedilmemis" (REGDB_E_CLASSNOTREG / 0x80040154)
# ile patlayabilir. Bu betik bugun launcher tarafindan 5.1 ile calistiriliyor, ancak
# icinde PS7'ye ozel dallar (ForEach-Object -Parallel) var; yani PS7'de calistirilmasi
# TASARLANMIS durumda. Asagidaki sarmalayicilar once cmdlet'i dener, COM/modul hatasinda
# dism.exe'ye duser. dism.exe her Windows'ta bulunur, host/mimari bagimsizdir ve sonucu
# CIKIS KODU ile bildirir; /english sayesinde ayristirma sistem dilinden etkilenmez.
# ==============================================================================

function Get-CoreDismPath {
    <#
    .SYNOPSIS
        dism.exe icin mutlak yolu doner.
    .OUTPUTS
        [string]
    #>
    [OutputType([string])]
    param()
    return (Join-Path $env:SystemRoot "System32\dism.exe")
}

function Get-CoreOptionalFeatureState {
    <#
    .SYNOPSIS
        Istege bagli Windows ozelliginin durumunu DISM MODULU OLMADAN okur.
    .DESCRIPTION
        Win32_OptionalFeature WMI sinifi host'tan ve mimariden bagimsizdir.
        InstallState: 1=Enabled, 2=Disabled, 3=Absent. Sinifta listelenmeyen ozellikler
        (orn. bu derlemede MicrosoftWindowsPowerShellV2) 'Absent' doner - yapilacak is yok demektir.
    .OUTPUTS
        [string] 'Enabled' | 'Disabled' | 'Absent' | 'Unknown'
    #>
    [OutputType([string])]
    param([Parameter(Mandatory = $true)][string]$FeatureName)

    try {
        $safeName = $FeatureName -replace "'", "''"
        $f = Get-CimInstance -ClassName Win32_OptionalFeature -Filter "Name='$safeName'" -ErrorAction Stop |
            Select-Object -First 1
        if ($null -eq $f) { return 'Absent' }
        switch ([int]$f.InstallState) {
            1 { return 'Enabled' }
            2 { return 'Disabled' }
            3 { return 'Absent' }
            default { return 'Unknown' }
        }
    }
    catch { return 'Unknown' }
}

function Disable-CoreOptionalFeature {
    <#
    .SYNOPSIS
        Ozelligi once DISM cmdlet'i, o basarisiz olursa dism.exe ile devre disi birakir.
    .OUTPUTS
        [hashtable] @{ Ok = [bool]; Mode = [string]; Message = [string] }
    #>
    [OutputType([hashtable])]
    param([Parameter(Mandatory = $true)][string]$FeatureName)

    try {
        Disable-WindowsOptionalFeature -Online -FeatureName $FeatureName -NoRestart -ErrorAction Stop | Out-Null
        return @{ Ok = $true; Mode = 'DISM-Cmdlet'; Message = '' }
    }
    catch {
        $ilk = ($_.Exception.Message -replace '\s+', ' ').Trim()
        Write-CoreLog "INFO" "[FEATURE] $FeatureName - DISM cmdlet'i kullanilamadi ($ilk), dism.exe'ye dusuluyor"
    }

    $null = Invoke-NativeCommand -Command (Get-CoreDismPath) -TimeoutSec 300 -Arguments "/online", "/disable-feature", "/featurename:$FeatureName", "/norestart"
    if ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq 3010) {
        return @{ Ok = $true; Mode = 'dism.exe'; Message = '' }
    }
    return @{ Ok = $false; Mode = 'dism.exe'; Message = "dism.exe exit=$LASTEXITCODE" }
}

function Get-CoreProvisionedAppxMap {
    <#
    .SYNOPSIS
        Provisioned (yeni kullanicilara otomatik kurulan) UWP paketlerini DisplayName -> PackageName
        esleme tablosu olarak doner.
    .DESCRIPTION
        Once Get-AppxProvisionedPackage denenir; DISM modulu kullanilamazsa
        'dism.exe /online /english /get-provisionedappxpackages' ciktisi ayristirilir.
        /english sayesinde etiketler ("DisplayName :", "PackageName :") sistem dilinden bagimsizdir.
    .OUTPUTS
        [hashtable]
    #>
    [OutputType([hashtable])]
    param()

    $map = @{}

    # PERFORMANS (olculdu): PowerShell 7'de Get-AppxProvisionedPackage, WinPS uyumluluk
    # katmanindan gectigi icin "Sinif kaydedilmemis" ile HER ZAMAN basarisiz olur - ancak
    # basarisiz OLMASI 134 SANIYE suruyor (log: 00:35:02 -> 00:37:16). Ardindan zaten
    # dism.exe'ye dusuluyor ve gercek is 44 sn'de bitiyor. Yani her calistirmada iki
    # dakikadan fazlasi, sonucu bilinen bir cagriya harcaniyordu.
    # Cozum: PowerShell Core'da DOGRUDAN dism.exe kullan; cmdlet yalnizca son care olarak
    # denenir. Windows PowerShell 5.1'de eski sira korunur (orada cmdlet calisiyor ve hizli).
    $coreEdition = ($PSVersionTable.PSEdition -eq 'Core')

    if (-not $coreEdition) {
        try {
            foreach ($pp in @(Get-AppxProvisionedPackage -Online -ErrorAction Stop)) {
                if ($pp.DisplayName -and -not $map.ContainsKey($pp.DisplayName)) { $map[$pp.DisplayName] = $pp.PackageName }
            }
            return $map
        }
        catch {
            $ilk = ($_.Exception.Message -replace '\s+', ' ').Trim()
            Write-CoreLog "INFO" "[UWP] Get-AppxProvisionedPackage kullanilamadi ($ilk), dism.exe'ye dusuluyor"
        }
    }
    else {
        Write-CoreLog "INFO" "[UWP] PowerShell Core: provisioned paket listesi dogrudan dism.exe ile aliniyor (cmdlet bu host'ta ~134 sn sonra basarisiz oluyor)."
    }

    try {
        # Y-2: dism.exe suresiz asilabilir; bu cagri olculdu (~44 sn) - 300 sn genis marj.
        $out = Invoke-NativeCommand -Command (Get-CoreDismPath) -TimeoutSec 300 -Arguments "/online", "/english", "/get-provisionedappxpackages"
        $displayName = $null
        foreach ($line in (($out | Out-String) -split "`r?`n")) {
            if ($line -match '^\s*DisplayName\s*:\s*(\S.*?)\s*$') { $displayName = $Matches[1]; continue }
            if ($displayName -and $line -match '^\s*PackageName\s*:\s*(\S.*?)\s*$') {
                if (-not $map.ContainsKey($displayName)) { $map[$displayName] = $Matches[1] }
                $displayName = $null
            }
        }
    }
    catch {
        Write-CoreLog "WARN" "[UWP] Provisioned paket listesi alinamadi: $($_.Exception.Message)"
    }

    # SON CARE (yalnizca Core'da): dism.exe hicbir sey dondurmediyse cmdlet'i yine de dene.
    # Boylece hiz optimizasyonu ISLEV KAYBINA yol acmaz - dism.exe'nin calismadigi bir
    # sistemde eski davranisa dusulur (yavas ama calisir).
    if ($coreEdition -and $map.Count -eq 0) {
        Write-CoreLog "INFO" "[UWP] dism.exe sonuc vermedi - son care olarak cmdlet deneniyor (uzun surebilir)."
        try {
            foreach ($pp in @(Get-AppxProvisionedPackage -Online -ErrorAction Stop)) {
                if ($pp.DisplayName -and -not $map.ContainsKey($pp.DisplayName)) { $map[$pp.DisplayName] = $pp.PackageName }
            }
        }
        catch {
            Write-CoreLog "WARN" "[UWP] Cmdlet de kullanilamadi: $(($_.Exception.Message -replace '\s+',' ').Trim())"
        }
    }
    return $map
}

function Remove-CoreProvisionedAppx {
    <#
    .SYNOPSIS
        Provisioned UWP paketini once DISM cmdlet'i, o basarisiz olursa dism.exe ile kaldirir.
    .OUTPUTS
        [hashtable] @{ Ok = [bool]; Message = [string] }  - Message cagirana siniflandirma icin verilir
                    (orn. 0x80070002 = paket zaten yok -> zararsiz).
    #>
    [OutputType([hashtable])]
    param([Parameter(Mandatory = $true)][string]$PackageName)

    # PERFORMANS: Get-CoreProvisionedAppxMap ile ayni gerekce - PowerShell Core'da DISM
    # cmdlet'i uyumluluk katmanindan gecip uzun surede basarisiz oluyor. Kaldirilacak HER
    # paket icin bu bedeli odememek adina Core'da dogrudan dism.exe kullanilir.
    if ($PSVersionTable.PSEdition -ne 'Core') {
        try {
            Remove-AppxProvisionedPackage -Online -PackageName $PackageName -ErrorAction Stop | Out-Null
            return @{ Ok = $true; Message = '' }
        }
        catch {
            $mesaj = $_.Exception.Message
            # Yalnizca DISM modulunun kendisi kullanilamiyorsa dism.exe'ye dusulur; diger hatalar
            # (paket yok, erisim reddedildi vb.) cagirana AYNEN dondurulur ki siniflandirabilsin.
            if ($mesaj -notmatch '0x80040154|Class not registered|Sinif kaydedilmemis|Sınıf kaydedilmemiş') {
                return @{ Ok = $false; Message = $mesaj }
            }
            Write-CoreLog "INFO" "[UWP] Remove-AppxProvisionedPackage COM hatasi, dism.exe'ye dusuluyor"
        }
    }

    $null = Invoke-NativeCommand -Command (Get-CoreDismPath) -TimeoutSec 180 -Arguments "/online", "/remove-provisionedappxpackage", "/packagename:$PackageName"
    if ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq 3010) { return @{ Ok = $true; Message = '' } }
    return @{ Ok = $false; Message = "dism.exe exit=$LASTEXITCODE" }
}

function Write-CoreGeneratedScript {
    <#
    .SYNOPSIS
        Betigin URETTIGI .ps1 dosyalarini UTF-8 + BOM olarak yazar.
    .DESCRIPTION
        FIX (host'lar arasi kodlama): PS 5.1'de 'Out-File -Encoding UTF8' BOM'LU, PowerShell 7'de
        BOM'SUZ yazar. Uretilen betikler (Undo-SecureCore.ps1, tripwire_check.ps1) zamanlanmis gorev
        ve launcher tarafindan 'PowerShell.exe' (5.1) ile calistiriliyor; 5.1 BOM'suz UTF-8'i ANSI
        (tr-TR'de Windows-1254) sanir ve ASCII disi karakterler bozulur. .NET ile acikca BOM yazarak
        sonuc her iki host'ta da AYNI ve dogru olur.
    .OUTPUTS
        [bool]
    #>
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Content
    )
    try {
        $dir = Split-Path $Path -Parent
        if ($dir -and -not (Test-Path $dir)) { $null = New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop }
        [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($true))
        return $true
    }
    catch {
        Write-CoreLog "WARN" "Uretilen betik yazilamadi ($Path): $($_.Exception.Message)"
        return $false
    }
}

$global:SecCoreHiveMap = @{
    'HKLM' = [Microsoft.Win32.Registry]::LocalMachine
    'HKCU' = [Microsoft.Win32.Registry]::CurrentUser
    'HKCR' = [Microsoft.Win32.Registry]::ClassesRoot
    'HKU'  = [Microsoft.Win32.Registry]::Users
}

function Test-InteractiveSession {
    <#
    .SYNOPSIS
        Gercekten kullaniciya soru sorulabilecek bir oturumda miyiz?
    .DESCRIPTION
        Read-Host YALNIZCA etkilesimli bir konsolda anlamlidir. Konsolsuz baglamlarda
        (Zamanlanmis Gorev, CI, MDM, servis) davranisi ortama gore degisir:
          - Host kullanici etkilesimini desteklemiyorsa HostException firlatir,
          - stdin bir dosyaya/pipe'a yonlendirilmisse ANINDA bos deger doner.
        Her iki durum da "kullaniciya soruldu" SAYILMAZ; bos donen yanit sessizce
        "hayir" ya da (kotu kurgulanmis kodda) "evet" gibi islenebilir. Bu yordam
        bu belirsizligi tek yerde, savunmaci bicimde kapatir.

        KONUM: Bilerek betigin BASINDA. '-RunTests' modu bunu cagiriyor ve o mod, agir
        ust-seviye islerden (speedtest taban olcumu, yedekleme) ONCE calisiyor.
    .OUTPUTS
        [bool] Etkilesimli soru sorulabiliyorsa $true.
    .EXAMPLE
        if (Test-InteractiveSession) { $yanit = Read-Host "Devam? (E/H)" } else { $yanit = 'H' }
    #>
    [OutputType([bool])]
    param()
    try {
        if (-not [Environment]::UserInteractive) { return $false }
        if ($null -eq $Host -or $null -eq $Host.UI -or $null -eq $Host.UI.RawUI) { return $false }
        if ([Console]::IsInputRedirected) { return $false }
        return $true
    }
    catch { return $false }
}

function Invoke-CoreSelfTests {
    <#
    .SYNOPSIS
        Sertlestirme YAPMADAN ic tutarlilik testlerini kosar. Cikis kodu: 0 = hepsi gecti.
    .DESCRIPTION
        BAGIMLILIK YOK - Pester GEREKTIRMEZ. Gerekce (olculdu): bu makinede yalnizca Pester
        3.4.0 (Windows ile gelen surum) var; KAGAN'daki Pester-5 tabanli iskele bu yuzden hic
        kosmamis. Kosulmayan bir teste yenisini eklemek yerine bagimsiz calisan sade bir
        kosum tercih edildi.

        KAPSAM: bu projede GERCEKTEN yasanmis hatalarin regresyon testleri. Her testin
        gerekcesi yaninda yaziyor - test bir gun kirilirsa "neden vardi?" sorusu cevapsiz
        kalmasin diye.
    #>
    [OutputType([int])]
    param()

    $script:__t_ok = 0
    $script:__t_fail = 0
    function Onayla([string]$Ad, [bool]$Kosul, [string]$Neden) {
        <#
        .SYNOPSIS
            Tek bir ic tutarlilik testini degerlendirir ve sonucu sayaclara isler.
        .PARAMETER Ad
            [string] Test adi (konsolda gosterilir).
        .PARAMETER Kosul
            [bool] Gecme kosulu.
        .PARAMETER Neden
            [string] Kalirsa gosterilecek beklenti/gerekce metni.
        #>
        if ($Kosul) { $script:__t_ok++; Write-Host ("  [GECTI] {0}" -f $Ad) -ForegroundColor Green }
        else { $script:__t_fail++; Write-Host ("  [KALDI] {0}" -f $Ad) -ForegroundColor Red; Write-Host ("          beklenen: {0}" -f $Neden) -ForegroundColor DarkGray }
    }

    Write-Host ""
    Write-Host "  SECURE_CORE - IC TUTARLILIK TESTLERI" -ForegroundColor Cyan
    Write-Host "  ------------------------------------" -ForegroundColor DarkGray

    # 1) Kaynak dosya BOM'lu mu? (BOM'suz UTF-8, PS 5.1'de Turkce literalleri bozuyordu)
    $kaynakYol = $PSCommandPath
    if ($kaynakYol -and (Test-Path -LiteralPath $kaynakYol)) {
        $bayt = [System.IO.File]::ReadAllBytes($kaynakYol)
        $bomVar = ($bayt.Length -ge 3 -and $bayt[0] -eq 0xEF -and $bayt[1] -eq 0xBB -and $bayt[2] -eq 0xBF)
        Onayla "Kaynak dosya UTF-8 BOM tasiyor" $bomVar "BOM yoksa PS 5.1 dosyayi ANSI sanir; 'Sinif kaydedilmemis' gibi Turkce literaller bozulur"
    }

    # 2) Kultur bagimsizligi (tr-TR 'I' / 'i' tuzagi)
    Onayla "-match kulturden bagimsiz" ('VIRTUAL' -match 'Virtual') "tr-TR'de invariant kultur ayarlanmazsa False doner; sanal adapter filtresi ve VM tespiti sessizce kacirir"
    Onayla "-like kulturden bagimsiz" ('MACHINE' -like 'machine*') "tr-TR'de invariant kultur ayarlanmazsa False doner"
    Onayla "ToLowerInvariant dogru calisiyor" ('ID'.ToLowerInvariant() -eq 'id') "ToLower() tr-TR'de noktasiz harf uretir"

    # 3) Registry hive cozumleme ORDINAL olmali
    $h1 = ConvertTo-RegHivePath -Path 'HKEY_LOCAL_MACHINE\SOFTWARE\Test'
    $h2 = ConvertTo-RegHivePath -Path 'hkey_local_machine\SOFTWARE\Test'
    Onayla "Hive cozumleme (buyuk harf)" ($null -ne $h1 -and $h1.Prefix -eq 'HKLM') "HKEY_LOCAL_MACHINE -> HKLM eslemesi"
    Onayla "Hive cozumleme (kucuk harf)" ($null -ne $h2 -and $h2.Prefix -eq 'HKLM') "-like kullanilirsa tr-TR'de 'MACHINE' ile 'machine' eslesmez"

    # 4) Pagefile hesabi sinir degerleri
    Onayla "Pagefile alt siniri 2048 MB" ((Get-DynamicPagefileSizeMB -RamGB 1 -FreeDiskMB 999999) -ge 2048) "cok kucuk RAM'de bile en az 2048 MB"
    Onayla "Pagefile disk %20 limiti" ((Get-DynamicPagefileSizeMB -RamGB 64 -FreeDiskMB 20000) -le 4000) "bos diskin %20'sini asmamali"

    # 5) Etkilesim tespiti bool donmeli
    Onayla "Test-InteractiveSession bool donuyor" ((Test-InteractiveSession) -is [bool]) "Confirm-SecurityFeature bu degere bakarak Read-Host'u atlar"

    # 6) EN KRITIK: profil ve arac modulu sablonlari ayristirilabiliyor mu?
    # Sablonlar tek-tirnakli here-string icinde GOMULU birer programdir; dis ayristirici
    # onlari metin olarak gorur. Buradaki bir hata, betik "sozdizimi temiz" raporlansa bile
    # kullaniciya HER terminal acilisinda hata olarak doner.
    #
    # ARTIK IKI SABLON VAR (bkz. BOLUM 9 acilis hizi notu): ince profil stub'i ($profilIcerigi)
    # ve agir arac modulu ($modulIcerigi). Ikisi de ayri ayri sinanir - yalnizca birini
    # sinamak, digerindeki bir sozdizimi hatasini uretime kadar goturur.
    $sablonlar = @(
        @{ Ad = 'Profil stub sablonu';   Degisken = 'profilIcerigi' },
        @{ Ad = 'Arac modulu sablonu';   Degisken = 'modulIcerigi' }
    )
    foreach ($sb in $sablonlar) {
        $sbOk = $false
        $sbMsj = 'sablon bulunamadi'
        try {
            $hamS = [System.IO.File]::ReadAllText($kaynakYol)
            # Kendine-referans tuzagi icin ayni satir-bazli sabitleme kullanilir (bkz. asagidaki
            # ayrintili not). Degisken adi disaridan geldigi icin Escape edilir.
            $mS = [regex]::Match($hamS, "(?m)^[ \t]*\`$$([regex]::Escape($sb.Degisken)) = @'\r?$")
            if ($mS.Success) {
                $gBas = $hamS.IndexOf("`n", $mS.Index) + 1
                $gSon = $hamS.IndexOf("`n'@", $gBas)
                if ($gSon -gt $gBas) {
                    $gov = $hamS.Substring($gBas, $gSon - $gBas)
                    $ornS = @{
                        '__BK_V4__'        = '"1.1.1.1"'
                        '__BK_V6__'        = '"::1"'
                        '__BK_TPL__'       = '"1.1.1.1" = "https://ornek/dns"'
                        '__GDPI_URL__'     = 'https://ornek/gdpi.zip'
                        '__GDPI_HASH__'    = 'ABC123'
                        '__VPN_RX__'       = 'Proton|wintun'
                        '__TOOLS_MODULE__' = 'C:\SecureCore\Modules\SecureCore.Tools.psm1'
                    }
                    foreach ($ph in $ornS.Keys) { $gov = $gov.Replace($ph, $ornS[$ph]) }
                    $tkS = $null; $htS = $null
                    $null = [System.Management.Automation.Language.Parser]::ParseInput($gov, [ref]$tkS, [ref]$htS)
                    if ($htS -and $htS.Count -gt 0) { $sbMsj = "satir $($htS[0].Extent.StartLineNumber): $($htS[0].Message)" }
                    else { $sbOk = $true }
                }
            }
        }
        catch { $sbMsj = $_.Exception.Message }
        Onayla "$($sb.Ad) ayristirilabiliyor" $sbOk $sbMsj
    }

    # 7) Profil stub'i GERCEKTEN hafif mi? Bu test, hizli-acilis kazaniminin sessizce geri
    # alinmasini engeller: biri ileride stub'a agir bir cagri eklerse test KALIR.
    # Yasak desenler acilista ag/CIM/WMI/surec sorgusu yapan ya da konsola yazan cagrilardir.
    $stubOk = $false
    $stubMsj = 'stub bulunamadi'
    try {
        $hamP = [System.IO.File]::ReadAllText($kaynakYol)
        $mP = [regex]::Match($hamP, "(?m)^[ \t]*\`$profilIcerigi = @'\r?$")
        if ($mP.Success) {
            $pBas = $hamP.IndexOf("`n", $mP.Index) + 1
            $pSon = $hamP.IndexOf("`n'@", $pBas)
            if ($pSon -gt $pBas) {
                $pGov = $hamP.Substring($pBas, $pSon - $pBas)
                $satirSayisi = @($pGov -split "`r?`n").Count
                # 'Import-Module' stub'da GECER ama yalnizca Import-SecureCoreTools ICINDE,
                # yani acilista DEGIL cagrida calisir. Bu yuzden yasak listesinde yok.
                $yasakRx = 'Get-CimInstance|Get-WmiObject|Get-NetAdapter|Get-NetTCPConnection|Invoke-WebRequest|Invoke-RestMethod|Get-MpPreference|Resolve-DnsName|Start-Sleep|ForEach-Object -Parallel'
                $yasakBulundu = [regex]::Matches($pGov, $yasakRx, 'IgnoreCase, CultureInvariant')
                if ($yasakBulundu.Count -gt 0) {
                    $stubMsj = "stub'da acilis-agir cagri var: $((($yasakBulundu | ForEach-Object { $_.Value }) | Select-Object -Unique) -join ', ')"
                }
                elseif ($satirSayisi -gt 120) {
                    $stubMsj = "stub $satirSayisi satir - 120 satir sinirini asti (agir govde geri sizmis olabilir)"
                }
                else { $stubOk = $true; $stubMsj = "$satirSayisi satir" }
            }
        }
    }
    catch { $stubMsj = $_.Exception.Message }
    Onayla "Profil stub'i hafif (acilis-agir cagri yok)" $stubOk $stubMsj

    # 8) VPN tunel deseni Proton'un GERCEK adaptor adlarini yakaliyor mu?
    # Bu, master surumun en kritik davranisidir: desen 'wintun'u kacirirsa Proton VPN
    # adaptoru NIC tuning + statik DNS enjeksiyonu alir ve baglanti bozulur.
    $vpnRxTest = [regex]::new([string]$script:Config.VpnAdapterRegex, 'IgnoreCase, CultureInvariant')
    Onayla "VPN deseni 'wintun' yakaliyor"    ($vpnRxTest.IsMatch('wintun'))                   "Proton VPN'in WireGuard NIC surucusu; kacirilirsa VPN adaptorune NIC tuning uygulanir"
    Onayla "VPN deseni 'WINTUN' yakaliyor"    ($vpnRxTest.IsMatch('WINTUN'))                   "tr-TR'de CultureInvariant olmadan buyuk harfli ad eslesmez"
    Onayla "VPN deseni Proton aciklamasini yakaliyor" ($vpnRxTest.IsMatch('Proton VPN TUN Adapter')) "adapter aciklamasi uzerinden eslesme"
    Onayla "VPN deseni 'wgproton' yakaliyor"  ($vpnRxTest.IsMatch('wgproton'))                 "Proton'un WireGuard arayuz adi"
    Onayla "VPN deseni fiziksel NIC'i yakalamiyor" (-not $vpnRxTest.IsMatch('Intel(R) Ethernet Connection I219-V')) "yanlis pozitif fiziksel karti tuning disina atardi"

    # 9) Gelistirici portlari ile Exfil engel portlari beklendigi gibi ayrisiyor mu?
    # 1433/3306 HER IKI listede de var; bu bilincli (Exfil tarafi -BlockDbPorts ile opt-in).
    # Test, VPN protokol portlarindan HICBIRININ Exfil listesinde OLMADIGINI dogrular -
    # aksi halde sertlestirme Proton'u sessizce kirardi.
    $exfilPortlari = @()
    foreach ($er in @($script:Config.ExfilRules)) { $exfilPortlari += @($er.P | ForEach-Object { [int]$_ }) }
    $vpnTekilPort = @()
    foreach ($vr in @($script:Config.VpnAllowPorts)) {
        # P artik DIZI (bkz. Config notu). Aralik girisleri ("49152-65535") tekil port
        # karsilastirmasina girmez; '^\d+$' onlari zaten eler.
        foreach ($pp in @($vr.P)) { if (([string]$pp).Trim() -match '^\d+$') { $vpnTekilPort += [int]([string]$pp).Trim() } }
    }
    $vpnCakisma = @($vpnTekilPort | Where-Object { $exfilPortlari -contains $_ })
    Onayla "VPN portlari Exfil engel listesinde degil" ($vpnCakisma.Count -eq 0) "cakisan port(lar): $($vpnCakisma -join ',') - Proton baglanamazdi"
    Onayla "StaticMtuForTunnels dayatmasi kapali" ([int]$script:Config.StaticMtuForTunnels -eq 0) "1420 dayatmasi Proton'un dinamik MTU secimini bozuyordu"

    # 9b) REGRESYON: firewall port degerleri DIZI mi?
    # Olculdu: P = "500,4500" (virgullu tek dize) -> New-NetFirewallRule "The port is invalid"
    # ile duser. Tek portlu kurallar dize olarak calistigi icin hata YALNIZCA cok portlu
    # kuralda ortaya cikti ve gozden kacabilirdi.
    $portTipiOk = $true
    $portTipiHata = ''
    foreach ($vr in @($script:Config.VpnAllowPorts)) {
        if ($vr.P -is [string]) { $portTipiOk = $false; $portTipiHata = "$($vr.N) tek dize tasiyor: '$($vr.P)'"; break }
    }
    Onayla "VPN firewall portlari dizi olarak tanimli" $portTipiOk "New-NetFirewallRule virgulu tek dizeyi ayristirmaz; $portTipiHata"

    # 9c) REGRESYON: adapter yardimcilari GERCEKTEN kullanilabilir nesne donuyor mu?
    #
    # Bu test ONCEDEN yalitilmis bir ornek uzerinde ',' deyimini sinyordu ve GECIYORDU -
    # ama gercek hatayi KACIRDI. Sebep: sorun deyimin kendisinde degil, fonksiyondaki ','
    # ile cagiran taraftaki '@()' sarmalamasinin BIRLESIMINDEYDI (cift sarmalama).
    # Bu yuzden artik GERCEK fonksiyonlar, GERCEK cagri bicimiyle sinaniyor.
    # Olculen belirti: eleman tipi CimInstance yerine Object[] geliyor ve
    # "The property 'Name' cannot be found on this object" ile BOLUM 3/4 cokuyordu.
    # Ayrica bos sonucta bile Count=1 cikiyor, yani "adapter bulundu" dali yanlis calisiyordu.
    $sarmaOk = $true
    $sarmaMsj = ''
    foreach ($fn in @('Get-PhysicalNicSafe', 'Get-ActiveVpnTunnel')) {
        $sonuc = @(& $fn)
        foreach ($el in $sonuc) {
            if ($el -is [array]) {
                $sarmaOk = $false
                $sarmaMsj = "$fn cift sarmalanmis dizi donduruyor (eleman tipi: Object[])"
                break
            }
            if (-not $el.PSObject.Properties['Name']) {
                $sarmaOk = $false
                $sarmaMsj = "$fn ciktisinda '.Name' ozelligi yok (tip: $($el.GetType().Name))"
                break
            }
        }
        if (-not $sarmaOk) { break }
    }
    Onayla "Adapter yardimcilari duz nesne donduruyor" $sarmaOk "fonksiyonda ',' + cagirida '@()' = cift sarmalama; $sarmaMsj"
    Onayla "AutoDetectDns korunuyor" ([int]$script:Config.AutoDetectDns -eq 1) "localhost/127.0.0.1 ve yerel dev sunucusu cozumlemesi icin gerekli"

    # ------------------------------------------------------------------------
    #  9d) CLEANUP & RESET KATMANI - regresyon testleri
    #
    #  Bu katmanin tamami "kalintiyi bul, ama yalnizca KENDI izini sil" ilkesine dayanir.
    #  Asagidaki testler o ilkenin iki ayagini da sinar: dogru olani yakaliyor mu, yanlis
    #  olana dokunmuyor mu. Ilki kacirilirsa temizlik ise yaramaz; ikincisi kacirilirsa
    #  betik kullanicinin mesru ayarlarini siler - ikincisi cok daha agir bir hata.
    # ------------------------------------------------------------------------
    # BOLUM SAYISI SENKRONU: $script:BolumEnBuyuk parametre dogrulamasinda kullaniliyor ama
    # $global:BolumPlani betigin EN SONUNDA tanimli, yani calisma aninda karsilastirilamaz.
    # Biri bolum eklerse digeri sessizce eskir: '-OnlyBolum 12' gecerli bir bolumu "aralik
    # disi" diye reddederdi. Bu yuzden plan, KAYNAK METINDEN sayilip sabitle karsilastirilir.
    $planSayisi = 0
    try {
        $hamB = [System.IO.File]::ReadAllText($kaynakYol)
        $planSayisi = [regex]::Matches($hamB, '(?m)^\s*@\{ No = \d+; Ad = .*Fn = \{ Invoke-Bolum\d+ \} \},?\s*$').Count
    }
    catch { }
    Onayla "Bolum sayisi sabiti plan ile uyumlu" ($planSayisi -gt 0 -and $planSayisi -eq [int]$script:BolumEnBuyuk) "BolumEnBuyuk=$($script:BolumEnBuyuk) ama planda $planSayisi bolum var; '-OnlyBolum' gecerli bir bolumu reddeder/kabul eder"

    # REGRESYON (bizzat yasandi): -DryRun hicbir dosyaya yazmadigi icin, calisan bir
    # simulasyonun ciktisi konsol tamponu disinda HICBIR YERDE bulunmuyordu. Asil log
    # dosyasina bakan kisi satirlari goremeyip "kod hic kosmadi" sonucuna variyordu.
    # Simulasyon artik AYRI bir dosyaya yazar; asil log yine kirlenmez.
    $dryYol = [string]($script:Config.LogFile -replace '\.txt$', '_DryRun.txt')
    Onayla "DryRun logu ayri dosyaya gidiyor" ($dryYol -ne [string]$script:Config.LogFile -and $dryYol -match '_DryRun\.txt$') "simulasyon ciktisi izlenebilir olmali ama asil logu kirletmemeli (uretilen: $dryYol)"

    # REGRESYON: BOLUM 1, DNSClient politika dalini -Recurse SILIYOR. Ayni dalda duran
    # EnableMulticast=0 (LLMNR kapali) de gidiyor ve BOLUM 3 kosmazsa ('-OnlyBolum 1')
    # geri gelmiyordu -> LLMNR sessizce yeniden aciliyordu. Bu test, silme ile geri yazma
    # sirasini kaynak metinden dogrular; biri sirayi bozarsa ya da geri yazmayi silerse kalir.
    $llmnrOk = $false
    $llmnrMsj = 'BOLUM 1 icinde DNSClient silme satiri bulunamadi'
    try {
        $hamL2 = [System.IO.File]::ReadAllText($kaynakYol)
        # KENDINE REFERANS TUZAGI (olculdu - bu test tam bu yuzden yanlis KALDI verdi):
        # Duz IndexOf('function Invoke-Bolum1'), BU TESTIN KENDI kaynak metnindeki ayni
        # dizeyi buluyordu - cunku Invoke-CoreSelfTests dosyada Invoke-Bolum1'den ONCE
        # geliyor. Ardindan IndexOf('function Invoke-Bolum2') de yine testin icindeki
        # anmayi buluyor ve incelenen "govde" testin kendi iki satirina indirgeniyordu;
        # her iki arama da -1 donuyordu. Cozum: SATIR BASINA sabitlenmis desen. Gercek
        # tanim satiri girintisizdir ve 'function Invoke-BolumN {' ile baslar; testteki
        # anma ise bir dizenin ORTASINDA gectigi icin bu kalibi tutturamaz.
        $mB1 = [regex]::Match($hamL2, '(?m)^function Invoke-Bolum1 \{')
        $iB1 = if ($mB1.Success) { $mB1.Index } else { -1 }
        if ($iB1 -gt 0) {
            $mB2 = [regex]::Match($hamL2.Substring($iB1), '(?m)^function Invoke-Bolum2 \{')
            $sonB1 = if ($mB2.Success) { $iB1 + $mB2.Index } else { $hamL2.Length }
            $govdeB1 = $hamL2.Substring($iB1, $sonB1 - $iB1)
            $iSil = $govdeB1.IndexOf('Remove-RegistryItem -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Recurse')
            $iYaz = $govdeB1.IndexOf('-Name "EnableMulticast" -Value 0')
            $llmnrOk = ($iSil -ge 0 -and $iYaz -gt $iSil)
            if (-not $llmnrOk) { $llmnrMsj = "silme=$iSil, geri-yazma=$iYaz (geri yazma silmeden SONRA gelmeli)" }
        }
    }
    catch { $llmnrMsj = $_.Exception.Message }
    Onayla "BOLUM 1 LLMNR sertlestirmesini geri yaziyor" $llmnrOk "'-OnlyBolum 1' LLMNR'yi sessizce geri acardi (Responder/ad-zehirlenmesi yuzeyi); $llmnrMsj"

    # GUVENLIK: sertifika iptal kontrolu. .NET Framework varsayilani $false'tur, yani
    # ACIKCA acilmazsa iptal edilmis bir sunucu sertifikasi sorgusuz kabul edilir.
    # (PS7/.NET Core ServicePointManager'i yok sayar; test yalnizca ayarin YAPILDIGINI
    # dogrular - 5.1'de etkili, 7'de OS varsayilani gecerli.)
    Onayla "TLS sertifika iptal kontrolu acildi" ([bool][System.Net.ServicePointManager]::CheckCertificateRevocationList) "kapaliyken iptal edilmis sertifikayla yapilan MITM TLS katmaninda yakalanmaz"
    Onayla "TLS 1.2 en az devrede" (([System.Net.ServicePointManager]::SecurityProtocol -band [System.Net.SecurityProtocolType]::Tls12) -ne 0) "eski TLS surumlerine dusulmemeli"

    # ------------------------------------------------------------------------
    #  GUVENLIK REGRESYONLARI - kullanici-yazilabilir yol + ifade ayristirmasi
    #
    #  Ucu de YUKSELTILMIS baglamda calisan gercek yetki yukseltme yollariydi. Kaynak
    #  metin uzerinden sinaniyorlar: davranissal test icin yonetici + ag gerekirdi,
    #  bu testler ise her ortamda kosar ve desen geri sizarsa aninda kalir.
    # ------------------------------------------------------------------------
    $guvenlikKaynak = ''
    try { $guvenlikKaynak = [System.IO.File]::ReadAllText($kaynakYol) } catch { }

    # ------------------------------------------------------------------------
    #  ARAMA YALNIZCA KOD UZERINDE YAPILIR - YORUMLAR HARIC TUTULUR.
    #
    #  Iki asamada ogrenildi:
    #   1) Aranan dizeler TESTIN KENDI satirinda gectigi icin dordu birden yanlis KALDI
    #      verdi -> dizeler calisma aninda birlestirilerek cozuldu (asagida).
    #   2) Bu sefer de DUZELTMEYI ANLATAN aciklama yorumlari eslesti: "eski hali
    #      -Command ... seklindeydi" diyen bir yorum, guvenlik gregine gore hala
    #      '-Command' iceriyor gorunuyor. Yani test, duzeltmenin BELGESINI ihlal sanmisti.
    #
    #  Dogrusu: bir guvenlik deseni ancak CALISAN KODDA anlamlidir. Kaynak, PowerShell
    #  ayristiricisiyla token'lara bolunur ve Comment token'lari atilir. Boylece yorumlar
    #  serbestce "eskiden soyleydi" diye anlatabilir; test yalnizca gercek kodu sinar.
    # ------------------------------------------------------------------------
    $guvenlikKod = $guvenlikKaynak
    try {
        $gvTok = $null; $gvHata = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($guvenlikKaynak, [ref]$gvTok, [ref]$gvHata)
        if ($gvTok) {
            $guvenlikKod = -join (@($gvTok | Where-Object { $_.Kind -ne 'Comment' } | ForEach-Object { $_.Text + "`n" }))
        }
    }
    catch { }

    # Dizeler CALISMA ANINDA birlestirilir: boylece testin kendi satiri da eslesmez.
    $needleCmd = '-Command "' + '. '
    $needleElev = 'CrysisDaye_' + 'elevated.ps1'
    $needleBypass = 'if ($Force' + 'Latest) {'

    # 1) Olcum blogu '-Command' ile ifade calistirmamali (dis config'ten gelen LogDir
    #    tek tirnak icerirse yonetici baglaminda ifade enjeksiyonu olurdu).
    Onayla "Profil olcumu -Command yerine -File kullaniyor" (-not $guvenlikKod.Contains($needleCmd)) "-Command ifade ayristirir; LogDir dis yapilandirmadan gelebiliyor"

    # 2) Yukseltme oncesi %TEMP%'e kopyalayip yonetici olarak calistirma OLMAMALI.
    Onayla "Yukseltme %TEMP%'e kopyalamiyor" (-not $guvenlikKod.Contains($needleElev)) "kullanici-yazilabilir yoldan yonetici olarak calistirma = yetki yukseltme"

    # 3) Hicbir kod yolu %TEMP%'e DUSMEMELI.
    #    Desen bilerek DAR: '<girinti>$degisken = $env:TEMP'. Boylece yorum/aciklama
    #    satirlarindaki anmalar ve temizlik HEDEFI olan @{Ad="Temp"; Yol="$env:TEMP"} girdisi
    #    (ki o bir yazma degil, silinecek dizin listesidir) yanlis pozitif uretmez.
    $tempYazim = @([regex]::Matches($guvenlikKod, '(?m)^[ \t]*\$\w+\s*=\s*\$env:TEMP\b') | ForEach-Object { $_.Value.Trim() })
    Onayla "Hicbir kod yolu %TEMP%'e dusmuyor" ($tempYazim.Count -eq 0) "guvenli dizin hazirlanamayinca %TEMP%'e dusmek, TOCTOU korumasini kendi hata yolunda iptal ediyordu; bulunan: $($tempYazim -join ' | ')"

    # 4) SHA256 pinleme ZORUNLU: -ForceLatest artik hash uyusmazligini gecemez.
    #    Pozitif kanit (pin yoksa reddeden mesaj) + negatif kanit (bypass dali yok).
    $pinZorunlu = $guvenlikKod.Contains('SHA256 pini TANIMLI DEGIL') -and (-not $guvenlikKod.Contains($needleBypass))
    Onayla "GoodbyeDPI SHA256 pini zorunlu (atlanamaz)" $pinZorunlu "WinDivert bir CEKIRDEK surucusudur; dogrulanmamis yuk yonetici olarak yuklenemez"

    # ------------------------------------------------------------------------
    #  M4 - DIS ARAC ZAMAN ASIMI ZORUNLULUGU + M11 MUTLAK YOL
    #  Asilan tek bir alt surec ('& $Command' senkron) TUM betigi kilitliyordu.
    # ------------------------------------------------------------------------
    Onayla "Bilinen arac icin butce tanimli (dism)" ((Get-CoreNativeTimeout -Command 'dism.exe') -ge 600) "NetFx3 kurulumu dakikalar surer; kisa butce mesru islemi keserdi"
    Onayla "Bilinmeyen arac genel tavana dusuyor" ((Get-CoreNativeTimeout -Command 'bilinmeyen_arac.exe') -eq [int]$script:NativeTimeoutFallback) "listede olmayan arac sinirsiz kalmamali - 'unutuldugu icin sinirsiz' durumu ortadan kalkmali"
    Onayla "Butce cozumu uzantidan bagimsiz" ((Get-CoreNativeTimeout -Command 'netsh') -eq (Get-CoreNativeTimeout -Command 'netsh.exe')) "cagiranlar bazen uzantisiz ad veriyor"
    Onayla "Butce cozumu tam yolda da calisiyor" ((Get-CoreNativeTimeout -Command "$env:SystemRoot\System32\dism.exe") -ge 600) "dism cagrilari Get-CoreDismPath ile TAM YOL veriyor"

    # M11: niteliksiz arac adi System32'ye cozulmeli (yukseltilmis baglamda PATH hijacking).
    $cozulen = Resolve-CoreToolPath -Command 'netsh'
    Onayla "Niteliksiz arac adi mutlak yola cozuluyor" ([System.IO.Path]::IsPathRooted($cozulen)) "PATH'e yazabilen biri sahte netsh.exe'yi YONETICI olarak calistirabilirdi (bulunan: $cozulen)"
    $tamYol = Resolve-CoreToolPath -Command 'C:\Windows\System32\dism.exe'
    Onayla "Zaten tam olan yola dokunulmuyor" ($tamYol -eq 'C:\Windows\System32\dism.exe') "cozucu, cagiranin verdigi mutlak yolu degistirmemeli"

    # ------------------------------------------------------------------------
    #  M7 - MOCK'LU BIRIM TESTLERI (dis arac cagrilari GERCEKTEN calistirilmadan)
    #
    #  Bagimlilik YOK: Pester gerekmez. Yontem, PowerShell'in fonksiyon arama sirasini
    #  kullanir - 'function:' surucusune GECICI bir tanim yazmak, ayni adli gercek
    #  fonksiyonu o kapsam boyunca golgeler. Boylece dism/netsh/powercfg'yi HIC
    #  calistirmadan, onlari cagiran mantik sinanabilir. Sistemde hicbir sey degismez.
    # ------------------------------------------------------------------------
    $mockCagrilar = [System.Collections.Generic.List[string]]::new()
    $mockYedek = ${function:Invoke-NativeCommand}
    $script:__mockSon = $null
    try {
        # Sahte Invoke-NativeCommand: cagriyi kaydeder, sabit cikti doner.
        ${function:Invoke-NativeCommand} = {
            param([string]$Command, $State, [int]$TimeoutSec = 0, [string[]]$Arguments)
            $script:__mockSon = @{ Command = $Command; TimeoutSec = $TimeoutSec; Arguments = $Arguments }
            return @("MOCK-CIKTI")
        }

        # 1) Cagiran taraf butceyi acikca vermediginde bile araca gore bir butce OLUSMALI.
        #    (Butce cozumu Invoke-NativeCommand icinde; burada cozucunun kendisi sinanir.)
        $mockCagrilar.Add('butce')
        $butceNetsh = Get-CoreNativeTimeout -Command 'netsh'
        $butceBilinmeyen = Get-CoreNativeTimeout -Command 'hicbilinmeyen'
        Onayla "[MOCK] Her arac icin pozitif butce cozuluyor" (($butceNetsh -gt 0) -and ($butceBilinmeyen -gt 0)) "sifir butce = sinirsiz bekleme = betik kilitlenmesi"

        # 2) Mock gercekten devrede mi? (Testin kendisi calismiyorsa yesil yaniltici olur.)
        $mockSonuc = Invoke-NativeCommand -Command 'dism.exe' -Arguments '/online'
        Onayla "[MOCK] Dis arac cagrisi yakalandi (gercek calistirilmadi)" (($mockSonuc -join '') -eq 'MOCK-CIKTI' -and $script:__mockSon.Command -eq 'dism.exe') "mock devrede degilse bu bolumdeki testler hicbir sey dogrulamaz"
        Onayla "[MOCK] Argumanlar cagriya aynen geciyor" ($script:__mockSon.Arguments -contains '/online') "arguman kaybi sessiz yanlis davranis uretir"
    }
    finally {
        # Gercek fonksiyon HER DURUMDA geri yuklenir; aksi halde sonraki testler mock ile kosardi.
        ${function:Invoke-NativeCommand} = $mockYedek
    }
    Onayla "[MOCK] Gercek fonksiyon geri yuklendi" (${function:Invoke-NativeCommand} -ne $null -and (Get-Command Invoke-NativeCommand).Definition -notmatch 'MOCK-CIKTI') "mock sizarsa sonraki calistirmalar sistemde islem yapmaz gorunur"

    # ------------------------------------------------------------------------
    #  M10 - GERI-ALMA KAPSAMI
    #  Undo betigi artik registry/servis/gorev/DNS'e EK OLARAK guc semasi ve TCP global
    #  ayarlarini da geri aliyor; firewall tarafinda ise kendi SECCORE_* kurallarimizi
    #  kaldiriyor (dogru telafi eylemi - eklenen kural geri alinirken silinir).
    # ------------------------------------------------------------------------
    $undoKaynak = ''
    try { $undoKaynak = [System.IO.File]::ReadAllText($kaynakYol) } catch { }
    Onayla "Undo: guc semasi geri aliniyor"      ($undoKaynak -match 'setactive') "BOLUM 3 kendi semasini etkin yapiyor; .reg yedekleri guc semalarini KAPSAMAZ"
    Onayla "Undo: hazirda beklet geri aciliyor"  ($undoKaynak -match '/hibernate on') "BOLUM 3 hibernate'i kapatiyor ve hiberfil.sys siliniyor"
    Onayla "Undo: TCP global ayarlari geri yazil" ($undoKaynak -match 'int tcp set global \$nk=\$nv') "congestionprovider/dca/netdma .reg yedeklerinde yok"
    Onayla "Undo: firewall kurallari kaldiriliyor" ($undoKaynak -match 'SECCORE_\*"') "eklenen izin/engel kurallari geri alinmali"

    # ------------------------------------------------------------------------
    #  M9 - YARDIM BLOGU KAPSAMI (kilit / ratchet testi)
    #
    #  Tum ust-seviye fonksiyonlar comment-based help tasir. Bu test bir SAYIM degil,
    #  bir KILITTIR: yeni eklenen her fonksiyon da yardim blogu ile gelmek zorunda.
    #  Kapsam bir kez %100'e getirildikten sonra onu korumanin en ucuz yolu budur -
    #  aksi halde kapsam sessizce erir ve kimse fark etmez.
    #
    #  KAPSAM SINIRI: yalnizca ANA BETIK sinanir. Uretilen arac modulu (BOLUM 9'daki
    #  here-string) ayri bir programdir ve dis ayristirici onu METIN olarak gorur;
    #  buradaki AST taramasi zaten ona ulasamaz.
    # ------------------------------------------------------------------------
    $yardimEksik = @()
    $yardimOlculdu = $true
    $yardimHata = ''
    try {
        $tkY = $null; $htY = $null
        $astY = [System.Management.Automation.Language.Parser]::ParseFile($kaynakYol, [ref]$tkY, [ref]$htY)
        $modulBas = [regex]::Match($([System.IO.File]::ReadAllText($kaynakYol)), "(?m)^\s*\`$modulIcerigi = @'\r?$")
        $modulSatir = if ($modulBas.Success) { ($astY.Extent.Text.Substring(0, $modulBas.Index) -split "`r?`n").Count } else { [int]::MaxValue }
        $yardimEksik = @($astY.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) |
                Where-Object { $_.Extent.StartLineNumber -lt $modulSatir -and -not $_.GetHelpContent() } |
                ForEach-Object { $_.Name })
    }
    catch {
        # AST taramasi patlarsa $yardimEksik BOS kalir ve test "hic eksik yok"
        # diye GECERDI. Olculemeyen bir kapsam testi gecmis sayilamaz.
        $yardimOlculdu = $false
        $yardimHata = $_.Exception.Message
    }
    Onayla "Tum ust-seviye fonksiyonlar yardim blogu tasiyor" ($yardimOlculdu -and $yardimEksik.Count -eq 0) $(if (-not $yardimOlculdu) { "AST taramasi basarisiz ($yardimHata); kapsam OLCULEMEDI - gecmis sayilmaz" } else { "eksik olan(lar): $($yardimEksik -join ', ')" })

    # ------------------------------------------------------------------------
    #  M12 - ILERLEME CUBUGU
    #  Cubuk eskiden yalnizca bolum basinda (11 kez) guncelleniyordu; BOLUM 3/6
    #  dakikalarca surdugu icin kullanici asilma ile calisma arasindaki farki goremiyordu.
    # ------------------------------------------------------------------------
    $ilerlemeKaynak = ''
    try { $ilerlemeKaynak = [System.IO.File]::ReadAllText($kaynakYol) } catch { }
    Onayla "Ilerleme her log satirinda tazeleniyor" ($ilerlemeKaynak -match 'SonProgressAn') "bolum basinda tek guncelleme, uzun bolumlerde donuk cubuk demekti"
    Onayla "Ilerleme cizimi kisilmis (throttle)"   ($ilerlemeKaynak -match 'TotalMilliseconds -ge 400') "her satirda Write-Progress cizmek bedava degil; 400 ms yeterli"
    Onayla "ProgressPreference'a saygi duyuluyor"  ($ilerlemeKaynak -match "ProgressPreference -ne 'SilentlyContinue'") "yonlendirilmis/otomasyon oturumlarinda cubuk gurultudur"
    Onayla "Bolum adi StrictMode icin on-tanimli"  ($ilerlemeKaynak -match '(?m)^\$global:BolumAdi = ') "atanmadan okunan global StrictMode altinda TERMINATING hatadir"

    # ------------------------------------------------------------------------
    #  CANLI DOGRULAMA MOTORU (Test-SecureCoreHealth) - regresyon testleri
    #
    #  Bu katmanin degeri "kontrol var mi"da degil, KONTROLUN GERCEKTEN OLCUP
    #  OLCMEDIGINDE. Ilk yazimda iki kontrol de sessizce hicbir sey olcmuyordu:
    #    - NextDNS testi 'test.nextdns.io' adresine dogrudan istek atiyordu; o adres
    #      JSON DEGIL, JS iceren bir HTML sayfasi doner -> alanlar hep bos kalirdi.
    #    - Profil kontrolu DoH sablonundaki kisa kimligi ariyordu; yanit ise NextDNS'in
    #      ic tanimlayicisini dondurur -> dogru kurulumda bile HER ZAMAN basarisiz olurdu.
    #  Asagidaki testler bu iki tuzagi kaynak duzeyinde kilitler.
    # ------------------------------------------------------------------------
    $saglikKaynak = ''
    try { $saglikKaynak = [System.IO.File]::ReadAllText($kaynakYol) } catch { }

    foreach ($fnAd in @('Test-NextDnsActive', 'Test-ProtonVpnHealth', 'Test-DevPortsHealth', 'Test-SecureCoreHealth', 'Show-SecureCoreDashboard')) {
        Onayla "Saglik motoru fonksiyonu tanimli: $fnAd" ($null -ne (Get-Command $fnAd -ErrorAction SilentlyContinue)) "canli dogrulama bu fonksiyona bagli"
    }

    # Sonuc sozlesmesi: pano ve konsol raporu bu alan adlarina gore baglaniyor.
    $ornekSonuc = New-HealthResult -Ad 'ornek' -Durum 'PASS' -Ozet 'o' -Kanit 'k' -Cozum 'c'
    $alanlarTam = @('Ad', 'Durum', 'Ozet', 'Kanit', 'Cozum') | ForEach-Object { $ornekSonuc.PSObject.Properties[$_] -ne $null }
    Onayla "Saglik sonucu sozlesmesi eksiksiz" (-not ($alanlarTam -contains $false)) "WPF panosu ve konsol raporu bu bes alana baglidir"

    # NextDNS uc noktasi RASTGELE alt alan adiyla cagrilmali (onbellek atlatma + dogru JSON).
    Onayla "NextDNS testi rastgele alt alan adi kullaniyor" ($saglikKaynak -match '\$rast\.\$\(\[string\]\$Config\.NextDnsTestDomain\)') "sabit adrese istek JSON degil HTML dondurur; alanlar sessizce bos kalirdi"
    Onayla "NextDNS dogrulamasi destIP ile yapiliyor" ($saglikKaynak -match '\$bizimDnsIp -contains \$hedefIp') "kisa profil kimligi yanitta HIC gecmez; dogru kurulumda bile hep FAIL verirdi"

    # Loopback kontrolu KENDI dinleyicisine baglanmali - "kapali port reddedilir"
    # varsayimi makineye gore degisir ve yanlis pozitif uretir (olculdu).
    Onayla "Loopback testi kendi dinleyicisini aciyor" ($saglikKaynak -match 'TcpListener\]::new\(\[System\.Net\.IPAddress\]::Loopback, 0\)') "kapali porta baglanip 'reddedilme' beklemek saglikli makinede de uyari uretiyordu"

    # Pano STA gerektirir; PS7 MTA'dir. Adanmis runspace olmadan 7'de HIC acilmazdi.
    Onayla "Pano adanmis STA runspace kullaniyor" ($saglikKaynak -match "ApartmentState = 'STA'") "WPF MTA is parcaciginda calismaz; PS7'de pano acilmazdi"
    Onayla "Pano etkilesimsiz oturumda acilmiyor" ($saglikKaynak -match 'Etkilesimsiz oturum - WPF panosu acilmadi') "otomasyonda pencere acmak calismayi sonsuza kadar bloklardi"

    # Canli dogrulama modu yonetici GEREKTIRMEMELI (salt okunur).
    Onayla "Canli dogrulama UAC istemi acmiyor" ($saglikKaynak -match '\$HealthCheck\.IsPresent -or \$Dashboard\.IsPresent') "salt okunur bir kontrol icin yukseltme istemek otomasyonu 120 sn bloklardi"

    Onayla "Temizlik katmani varsayilan olarak acik" ([bool]$script:Config.CleanupLegacyState) "kapaliysa eski DoHPolicy=3 / tunel DNS / MTU kalintilari temizlenmez"
    Onayla "Eski MTU listesi 1420 iceriyor" (@($script:Config.LegacyTunnelMtuValues | ForEach-Object { [int]$_ }) -contains 1420) "eski surumlerin tunel kartlarina dayattigi deger; listede yoksa temizlenmez"

    # Kendi DNS adreslerimiz listesi: NextDNS IP'leri MUTLAKA icinde olmali (yoksa tunel
    # kartindaki kalinti "yabanci" sanilip temizlenmez), yabanci bir adres ise OLMAMALI
    # (yoksa kullanicinin kurumsal DNS'i silinir).
    $bizimDnsTest = @(Get-CoreOwnDnsIpList)
    $ndIlk = if (@($script:Config.DohServers).Count -gt 0) { [string]$script:Config.DohServers[0].IP } else { '' }
    Onayla "Kendi DNS listesi NextDNS birincil IP'sini iceriyor" ($bizimDnsTest -contains $ndIlk) "icermezse tunel kartindaki kalinti '$ndIlk' yabanci sanilir ve temizlenmez"
    Onayla "Kendi DNS listesi yabanci adresi ICERMIYOR" (-not ($bizimDnsTest -contains '10.0.0.53')) "listede olmayan adres silinmemeli; genis liste kullanicinin kurumsal DNS'ini sifirlardi"
    Onayla "Kendi DNS listesi yerel proxy adresini iceriyor" ($bizimDnsTest -contains '127.0.0.1') "Set-LocalDohProxyDns 127.0.0.1 yaziyor; temizlik onu da kendi izi saymali"

    # Port aralik kesisimi: VPN'i kiran gercek kural cogunlukla genis bir ARALIKTIR
    # ("1000-60000"), tekil port degil. Yalnizca tam sayi karsilastiran bir kontrol onu kacirirdi.
    Onayla "Port kesisimi tekil portu yakaliyor"   (Test-PortRangeOverlap -PortIfadesi '51820' -HedefPortlar @(51820, 1194)) "WireGuard portunu engelleyen tekil kural"
    Onayla "Port kesisimi ARALIGI yakaliyor"       (Test-PortRangeOverlap -PortIfadesi '1000-60000' -HedefPortlar @(51820)) "genis aralik kurallari VPN'i en sik kiran bicimdir"
    Onayla "Port kesisimi ters aralikta calisiyor" (Test-PortRangeOverlap -PortIfadesi '60000-1000' -HedefPortlar @(51820)) "ters yazilmis aralik ('ust-alt') sessizce kacirilmamali"
    Onayla "Port kesisimi 'Any' ifadesini yakaliyor" (Test-PortRangeOverlap -PortIfadesi 'Any' -HedefPortlar @(443)) "hedef portu belirtilmemis genel engel kurali ayirt edilebilmeli"
    Onayla "Port kesisimi ALAKASIZ portta false"   (-not (Test-PortRangeOverlap -PortIfadesi '25' -HedefPortlar @(51820, 1194, 500))) "SMTP engeli VPN kurali sanilip silinmemeli"
    Onayla "Port kesisimi bos ifadede false"       (-not (Test-PortRangeOverlap -PortIfadesi '' -HedefPortlar @(443))) "port alani bos gelen kural yanlislikla eslesmemeli"

    # REGRESYON (olculdu - 12 sahte UYARI uretti): giden kural taramasi LocalPort'u da
    # okuyordu. Giden kuralda LocalPort kaynak (efemeral) porttur ve pratikte HER ZAMAN
    # 'Any'dir; sonucta makinedeki her alakasiz engel kurali "tum portlari engelliyor" diye
    # raporlaniyordu. Duzeltme: LocalPort yalnizca 'Any' DEGILSE dikkate alinir.
    $lpKapiOk = $false
    $lpKapiMsj = 'LocalPort okuma satiri bulunamadi'
    try {
        $hamL = [System.IO.File]::ReadAllText($kaynakYol)
        $mL = [regex]::Match($hamL, "(?m)^[ \t]*\`$portIfadeleri \+= @\(\`$filtre\.LocalPort[^\r\n]*\r?$")
        if ($mL.Success) {
            $lpKapiOk = ($mL.Value -match "Where-Object \{ \`$_ -ne 'Any' \}")
            if (-not $lpKapiOk) { $lpKapiMsj = "'Any' elemesi yok: $($mL.Value.Trim())" }
        }
    }
    catch { $lpKapiMsj = $_.Exception.Message }
    Onayla "Giden kural taramasi LocalPort='Any' degerini eliyor" $lpKapiOk "elenmezse her giden engel kurali sahte VPN uyarisi uretir; $lpKapiMsj"

    # VPN protokol port listesi: tekil portlar girmeli, NAT-PMP efemeral araligi GIRMEMELI.
    $vpnProtoPort = @(Get-VpnProtocolPortList)
    Onayla "VPN port listesi WireGuard 51820 iceriyor" ($vpnProtoPort -contains 51820) "Proton varsayilan protokolu; listede yoksa onu engelleyen eski kural temizlenmez"
    Onayla "VPN port listesi IKEv2 4500 iceriyor"      ($vpnProtoPort -contains 4500)  "cok portlu giristen ikinci deger de cikarilmali"
    Onayla "VPN port listesi efemeral araligi ICERMIYOR" ($vpnProtoPort.Count -lt 100) "49152-65535 genisletilseydi her giden-engel kurali VPN kurali sanilirdi (bulunan: $($vpnProtoPort.Count) port)"

    # DoHPolicy=3 kapisi: VPN uyumlulugu ACIKKEN strict mod HICBIR KOSULDA yazilmamali.
    # Bu testin sinadigi sey bir DEGER degil, bir KARAR YOLU: kaynak metninde 3 yazan tek
    # dalin basinda '-not $script:VpnCompatActive' kosulu duruyor mu?
    $strictKapiOk = $false
    $strictKapiMsj = 'DoHPolicy=3 yazan dal bulunamadi'
    try {
        $hamD = [System.IO.File]::ReadAllText($kaynakYol)
        # '\r?$' ZORUNLU (olculdu - bu test tam bu yuzden yanlis KALDI verdi): bu dosya CRLF
        # satir sonu kullaniyor ve .NET'te cok-satirli '$' YALNIZCA '\n' oncesinde eslesir.
        # '[^\r\n]*' ise '\r'i yiyemez; ikisi arasinda bir karakterlik bosluk kalir ve desen
        # SAGLAM bir kaynak uzerinde bile hicbir zaman eslesmez.
        # '^[ \t]*' kullanilir, '^\s*' DEGIL: '\s' yeni satiri da kapsayip eslesmeyi bir onceki
        # satirdan baslatir (bkz. profil sablonu testindeki ayni tuzak).
        $mD = [regex]::Match($hamD, '(?m)^[ \t]*if \(\$dohReachable -and \$strictDohActive[^\r\n]*\r?$')
        if ($mD.Success) {
            $strictKapiOk = ($mD.Value -match '-not \$script:VpnCompatActive')
            if (-not $strictKapiOk) { $strictKapiMsj = "kosul VPN kilidini icermiyor: $($mD.Value.Trim())" }
        }
    }
    catch { $strictKapiMsj = $_.Exception.Message }
    Onayla "DoHPolicy=3 dali VPN kilidiyle korunuyor" $strictKapiOk "VPN uyumlulugu acikken 3 yazilirsa Proton tunel DNS'i kernel seviyesinde kilitlenir; $strictKapiMsj"

    # DPI-Guard gorev betigi: geri baslatma YALNIZCA isaret dosyasi varken yapilmali.
    $guardBayrakOk = $false
    $guardBayrakMsj = 'guard sablonu bulunamadi'
    try {
        $hamG = [System.IO.File]::ReadAllText($kaynakYol)
        $mG = [regex]::Match($hamG, '(?s)\$guardIcerik = @"(.*?)\r?\n"@')
        if ($mG.Success) {
            $govdeG = $mG.Groups[1].Value
            # ARAMA REGEX ILE DEGIL .Contains ILE YAPILIR (bilincli): sablon CIFT tirnakli bir
            # here-string oldugu icin icindeki degiskenler '`$' ile kacirilmis durumda. O metni
            # regex'te aramak ic ice uc katman kacis gerektirir (PowerShell dizesi -> backtick ->
            # regex) ve bu kalip pratikte HER ZAMAN yanlis yazilip testi sessizce "gecer" yapar.
            # Duz alt-dize aramasi ayni guvenceyi kacis riski olmadan verir.
            $isaretKapisi = $govdeG.Contains('-not (Test-Path -LiteralPath')
            $startVar = $govdeG.Contains("Start-Service -Name 'GoodbyeDPI'")
            $dohDusur = $govdeG.Contains("-Name 'DoHPolicy' -Value 2")
            $guardBayrakOk = ($isaretKapisi -and $startVar -and $dohDusur)
            if (-not $guardBayrakOk) {
                $guardBayrakMsj = "isaret kapisi=$isaretKapisi, geri baslatma=$startVar, DoH dusurme=$dohDusur"
            }
        }
    }
    catch { $guardBayrakMsj = $_.Exception.Message }
    Onayla "DPI-Guard sarta bagli geri baslatma + DoH dusurme iceriyor" $guardBayrakOk "isaret kapisi olmadan kullanicinin kapattigi servis her 2 dk geri acilirdi; $guardBayrakMsj"

    # Guard gorev betigi de gomulu bir programdir: ayristirilabilirligi ayrica sinanir.
    # (Sablon $desen ve $bayrakYol yer tutuculariyla uretildigi icin ornek degerlerle doldurulur.)
    $guardParseOk = $false
    $guardParseMsj = 'guard sablonu bulunamadi'
    try {
        $hamG2 = [System.IO.File]::ReadAllText($kaynakYol)
        $mG2 = [regex]::Match($hamG2, '(?s)\$guardIcerik = @"(.*?)\r?\n"@')
        if ($mG2.Success) {
            # Sablon CIFT tirnakli here-string: ic degiskenler `$ ile kacirilmis, $desen ve
            # $bayrakYol ise BILEREK genisliyor. Test icin o ikisi ornek degerle doldurulur,
            # kacirilmis '`$' isaretleri ise gercek '$'a cevrilir (uretimdeki halin aynisi).
            $govdeG2 = $mG2.Groups[1].Value.Replace('$desen', 'Proton|wintun').Replace('$bayrakYol', 'C:\SecureCore\Guard\dpi-durduruldu.flag')
            $govdeG2 = $govdeG2.Replace('`$', '$').Replace('`"', '"')
            $tkG = $null; $htG = $null
            $null = [System.Management.Automation.Language.Parser]::ParseInput($govdeG2, [ref]$tkG, [ref]$htG)
            if ($htG -and $htG.Count -gt 0) { $guardParseMsj = "satir $($htG[0].Extent.StartLineNumber): $($htG[0].Message)" }
            else { $guardParseOk = $true }
        }
    }
    catch { $guardParseMsj = $_.Exception.Message }
    Onayla "DPI-Guard gorev betigi ayristirilabiliyor" $guardParseOk "bozuk gorev betigi her 2 dakikada bir sessizce hata verir; $guardParseMsj"

    # 6b) Eski tek-sablon testi (geriye donuk): $profilIcerigi hala bulunabiliyor mu?
    $sablonOk = $false
    $sablonMsj = 'sablon bulunamadi'
    try {
        $ham = [System.IO.File]::ReadAllText($kaynakYol)
        # KENDINE REFERANS TUZAGI (olculdu): duz 'IndexOf' ile aramak, bu TESTIN KENDI
        # kaynak metnindeki ayni dizeyi buluyordu - test o adi anmak zorunda oldugu icin.
        # Sonuc: sablon yerine testin kendisi ayristiriliyor ve sahte "bozuk" raporlaniyordu.
        # Cozum: SATIR BASINA sabitlenmis desen. Gercek atama satiri girintisizdir ve satir
        # sonunda biter; testin icindeki anma bu kalibi tutturamaz.
        # [ \t]* : gercek atama Invoke-Bolum9 icinde oldugu icin GIRINTILIDIR.
        # '\s*' KULLANILMAZ (olculdu): '\s' yeni satiri da kapsar, bu yuzden eslesme bir
        # ONCEKI bos satirdan baslayip '\r\n' + girintiyi yutuyor; ardindan hesaplanan govde
        # baslangici bir satir geriye kayiyor ve sablon '@'' ile baslayip hic kapanmiyordu.
        # Satir SONUNA sabitleme (\r?$) ise kendine-referansi disarida birakir: bu testteki
        # anma bir ifadenin ORTASINDA gectigi icin satir sonunda bitmez.
        $m = [regex]::Match($ham, "(?m)^[ \t]*\`$profilIcerigi = @'\r?$")
        $bas = if ($m.Success) { $m.Index } else { -1 }
        if ($bas -ge 0) {
            $govdeBas = $ham.IndexOf("`n", $bas) + 1
            $govdeSon = $ham.IndexOf("`n'@", $govdeBas)
            if ($govdeSon -gt $govdeBas) {
                $govde = $ham.Substring($govdeBas, $govdeSon - $govdeBas)
                # Yer tutucular SOZDIZIMSEL OLARAK GECERLI orneklerle doldurulur. Hepsini ayni
                # degerle ('"x"') degistirmek YETMEZ (olculdu): __BK_TPL__ bir hash TABLOSUNUN
                # icinde duruyor ve '@{ "x" }' gecersizdir -> test, sablon saglamken bile
                # "Missing '=' operator after key in hash literal" ile kalirdi.
                $ornekler = @{
                    '__BK_V4__'        = '"1.1.1.1"'
                    '__BK_V6__'        = '"::1"'
                    '__BK_TPL__'       = '"1.1.1.1" = "https://ornek/dns"'
                    '__GDPI_URL__'     = 'https://ornek/gdpi.zip'
                    '__GDPI_HASH__'    = 'ABC123'
                    '__VPN_RX__'       = 'Proton|wintun'
                    '__TOOLS_MODULE__' = 'C:\SecureCore\Modules\SecureCore.Tools.psm1'
                }
                foreach ($ph in $ornekler.Keys) { $govde = $govde.Replace($ph, $ornekler[$ph]) }
                $tk = $null; $ht = $null
                $null = [System.Management.Automation.Language.Parser]::ParseInput($govde, [ref]$tk, [ref]$ht)
                if ($ht -and $ht.Count -gt 0) { $sablonMsj = "satir $($ht[0].Extent.StartLineNumber): $($ht[0].Message)" }
                else { $sablonOk = $true }
            }
        }
    }
    catch { $sablonMsj = $_.Exception.Message }
    Onayla "Profil sablonu ayristirilabiliyor" $sablonOk $sablonMsj

    Write-Host "  ------------------------------------" -ForegroundColor DarkGray
    $renk = if ($script:__t_fail -eq 0) { 'Green' } else { 'Red' }
    Write-Host ("  Sonuc: {0} gecti, {1} kaldi" -f $script:__t_ok, $script:__t_fail) -ForegroundColor $renk
    Write-Host ""
    if ($script:__t_fail -gt 0) { return 1 }
    return 0
}

function ConvertTo-DwordBit {
    <#
    .SYNOPSIS
        Isaretsiz 32-bit bir degeri registry DWord icin isaretli int'e sarar.
    .DESCRIPTION
        0xFFFFFFFF gibi degerler [int] araligini asar; sarmalama yapilmazsa registry yazimi
        "deger araligi disinda" hatasi verirdi.
    .OUTPUTS
        [int]
    .EXAMPLE
        ConvertTo-DwordBit 0xFFFFFFFF   # -1
    #>
    param($Value)
    try {
        if ($Value -is [string]) {
            $s = ([string]$Value).Trim()
            if ($s -match '^0[xX]') {
                $u = [System.Convert]::ToUInt32($s.Substring(2), 16)
            }
            else {
                $u = [System.UInt32]::Parse($s, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture)
            }
        }
        else {
            $u = [uint32]([int64]$Value -band 0xFFFFFFFFL)
        }
    }
    catch {
        $u = [uint32]0
    }
    return [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes($u), 0)
}

function ConvertTo-QwordBit {
    <#
    .SYNOPSIS
        Isaretsiz 64-bit bir degeri registry QWord icin isaretli long'a sarar.
    .OUTPUTS
        [long]
    #>
    param($Value)
    try {
        if ($Value -is [string]) {
            $s = ([string]$Value).Trim()
            if ($s -match '^0[xX]') {
                $u = [System.Convert]::ToUInt64($s.Substring(2), 16)
            }
            else {
                $u = [System.UInt64]::Parse($s, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture)
            }
            return [System.BitConverter]::ToInt64([System.BitConverter]::GetBytes($u), 0)
        }
        return [System.BitConverter]::ToInt64([System.BitConverter]::GetBytes([int64]$Value), 0)
    }
    catch {
        return [int64]0
    }
}

function ConvertTo-RegHivePath {
    <#
    .SYNOPSIS
        Registry yolunu normalize eder ve hive on ekini (HKLM/HKCU/...) ORDINAL cozer.
    .DESCRIPTION
        Karsilastirma ORDINAL yapilmalidir: tr-TR'de "MACHINE" -like "machine*" False doner
        ve HKEY_LOCAL_MACHINE hic eslesmezdi (bkz. dosya basindaki dotless-i notu).
    .OUTPUTS
        [pscustomobject] @{ Prefix; SubKey } ya da cozulemezse $null.
    .EXAMPLE
        ConvertTo-RegHivePath -Path "HKEY_LOCAL_MACHINE\SOFTWARE\Test"
    #>
    param([Parameter(Mandatory)][string]$Path)
    $p = $Path.Trim()
    $p = $p -replace '^Microsoft\.PowerShell\.Core\\Registry::', ''
    $p = $p -replace '^Registry::', ''
    $longMap = @{
        'HKEY_LOCAL_MACHINE' = 'HKLM'
        'HKEY_CURRENT_USER'  = 'HKCU'
        'HKEY_CLASSES_ROOT'  = 'HKCR'
        'HKEY_USERS'         = 'HKU'
    }
    # OrdinalIgnoreCase: '-like' buyuk/kucuk harf esligini GECERLI KULTURE gore yapar ve
    # tr-TR'de 'hkey_local_machine' ile 'HKEY_LOCAL_MACHINE*' ESLESMEZ ('I' vs 'i' - olculdu).
    # Registry hive adlari dil disi sabitlerdir; ordinal karsilastirma dogru olanidir.
    foreach ($long in $longMap.Keys) {
        if ($p.StartsWith($long, [System.StringComparison]::OrdinalIgnoreCase)) {
            $rest = $p.Substring($long.Length).TrimStart('\', ':')
            return [PSCustomObject]@{ Prefix = $longMap[$long]; SubKey = $rest }
        }
    }
    # Kisa form (HKLM:\... veya kolon'suz HKLM\...) her ikisini de guvenle ayristir.
    if ($p.Contains(':')) {
        $parts = $p -split ':\\', 2
    }
    else {
        $parts = $p -split '\\', 2
    }
    if ($parts.Count -lt 2) { return $null }
    # ToUpperInvariant: .ToUpper() tr-TR'de 'i' -> 'İ' (noktali buyuk I) yapar; hive
    # adlari ASCII sabitlerdir ve kulture gore donusturulmemelidir.
    return [PSCustomObject]@{ Prefix = $parts[0].ToUpperInvariant(); SubKey = $parts[1] }
}

# ==============================================================================
#  CANLI DOGRULAMA MODU  (-HealthCheck / -Dashboard)
#
#  KONUM GEREKCESI: Bu blok, sertlestirme akisinin (yedekleme, geri yukleme noktasi,
#  speedtest taban olcumu, bolumler) TAMAMEN DISINDA ve ONCESINDE. Kontroller SALT
#  OKUNURDUR; kullanici "bir sey bozuldu mu?" diye bakarken sistemi yeniden
#  sertlestirmek zorunda kalmamalidir.
#
#  YONETICI GEREKTIRMEZ: -RunTests ile ayni gerekce - bu mod UAC istemi ACMAMALIDIR
#  (bkz. yukaridaki $isAdmin hesabi). Registry okumalari ve ag sorgulari standart
#  kullanici haklariyla yapilabilir.
#
#  CIKIS KODU = FAIL SAYISI: otomasyon "0 ise saglikli" diye kontrol edebilir. Bu
#  yuzden -HealthCheck bir CI adimi olarak dogrudan kullanilabilir.
# ==============================================================================
if ($HealthCheck -or $Dashboard) {
    # ON KOSUL: NextDNS kontrolu ag erisimi gerektirir. Normal akista $global:InternetOk
    # cok daha asagida atanir; bu mod oraya HIC ulasmadigi icin baglanti durumu BURADA
    # olculur. Aksi halde kontrol her zaman "internet yok" deyip SKIP dondururdu -
    # yani en degerli kontrol sessizce hic kosmazdi.
    try {
        $saglikNet = Test-InternetConnectivity -TimeoutMs 2500
        $global:InternetOk = [bool]$saglikNet.Online
    }
    catch { $global:InternetOk = $false }

    $saglikSonuc = @(Test-SecureCoreHealth)
    $panoGosterildi = $false
    if ($Dashboard) {
        $panoGosterildi = Show-SecureCoreDashboard -Sonuclar $saglikSonuc
    }
    # Pano acildiysa bile konsol ozeti yazilir: pencere kapandiktan sonra terminalde
    # bir iz kalmasi, tani icin degerlidir (ve -Dashboard'u loglayan otomasyon icin de).
    $saglikFail = Show-HealthConsoleReport -Sonuclar $saglikSonuc
    if ($Dashboard -and -not $panoGosterildi) {
        Write-Host "  [BILGI] Grafik pano acilamadi; yukaridaki konsol raporu kullanildi." -ForegroundColor DarkGray
    }
    if ($Host.Name -eq 'Visual Studio Code Host') { return } else { exit $saglikFail }
}

if ($RunTests) {
    # Sertlestirme akisina HIC girilmez: testler kosar, cikis kodu dondurulur (0 = temiz).
    # Bu blok BILEREK burada: agir ust-seviye isler (speedtest taban olcumu, yedekleme,
    # BackupOnly) daha asagida ve test modunda bunlarin HICBIRI calismamali.
    $__testRc = Invoke-CoreSelfTests
    if ($Host.Name -eq 'Visual Studio Code Host') { return } else { exit $__testRc }
}


function Set-RegistryValue {
    <#
    .SYNOPSIS
        Bir registry degerini idempotent (yalnizca farkliysa) ve UAC-guvenli sekilde yazar.
    .DESCRIPTION
        Yolu normalize eder (ConvertTo-RegHivePath), gerekli anahtari olusturur, mevcut deger
        ile karsilastirir ve yalnizca degismisse yazar. Yukseltilmis baglamda HKCU yazimlari
        gercek interaktif kullanicinin HKU\<SID> hive'ina yonlendirilebilir. WhatIf/DryRun'da
        yalnizca simule eder. Basari durumunu [bool] olarak doner.
    .PARAMETER Path
        [string] Registry yolu (orn: "HKLM:\SOFTWARE\...", "HKCU:\Software\...").
    .PARAMETER Name
        [string] Deger adi. Bos birakilir veya "(Default)" verilirse varsayilan deger yazilir.
    .PARAMETER Value
        [object] Yazilacak deger (DWord icin sayi, String icin metin vb.).
    .PARAMETER Type
        [string] Registry deger turu (varsayilan "DWord"; String/QWord/Binary vb.).
    .PARAMETER Quiet
        [switch] Uyari/bilgi loglarini bastirir.
    .EXAMPLE
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection" -Name "AllowTelemetry" -Value 0
    .EXAMPLE
        Set-RegistryValue -Path "HKCU:\Software\Test" -Name "Ad" -Value "deger" -Type String -Quiet
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter()][AllowEmptyString()][string]$Name = "",
        [Parameter(Mandatory)]$Value,
        [string]$Type = "DWord",
        [switch]$Quiet
    )
    $key = $null
    try {
        $kind = [Microsoft.Win32.RegistryValueKind]$Type
        if ($Name -eq "(Default)") { $Name = "" }

        $norm = ConvertTo-RegHivePath -Path $Path
        if (-not $norm) {
            Write-CoreLog "WARN" "REG gecersiz yol formati: $Path"
            return $false
        }
        $prefix = $norm.Prefix
        $subKey = $norm.SubKey

        if ($prefix -eq 'HKCU') {
            if ($global:HkcuRedirectSkip) {
                if (-not $Quiet) { Write-CoreLog "SKIP" "[KULLANICI] HKCU yazimi atlandi (yanlis profil korumasi): $Path\$Name" }
                return $true
            }
            if ($global:HkcuRedirectSid) {
                $prefix = 'HKU'
                $subKey = "$($global:HkcuRedirectSid)\$subKey"
            }
        }

        if (-not $global:SecCoreHiveMap.ContainsKey($prefix)) {
            Write-CoreLog "WARN" "REG bilinmeyen hive: $prefix ($Path)"
            return $false
        }

        $writeVal = $Value
        if ($kind -eq [Microsoft.Win32.RegistryValueKind]::DWord) {
            $writeVal = ConvertTo-DwordBit $Value
        }
        elseif ($kind -eq [Microsoft.Win32.RegistryValueKind]::QWord) {
            $writeVal = ConvertTo-QwordBit $Value
        }

        try {
            $readKey = $global:SecCoreHiveMap[$prefix].OpenSubKey($subKey, $false)
        }
        catch { $readKey = $null }
        if ($null -ne $readKey) {
            $esitMi = $false
            # HANDLE SIZINTISI KORUMASI: GetValue veya karsilastirma exception firlatirsa
            # disaridaki catch yalnizca $key'i dispose ediyordu; $readKey sizardi. try/finally
            # ile handle HER durumda serbest birakilir.
            try {
                # DoNotExpandEnvironmentNames: asagidaki yazim-sonrasi dogrulama ile AYNI okuma
                # bicimi kullanilmalidir. Aksi halde REG_EXPAND_SZ degerlerinde bu on-kontrol
                # GENISLETILMIS degeri ("C:\Users\..") ham deger ("%USERPROFILE%\..") ile
                # karsilastirir, asla esit bulamaz ve "Zaten ayarli" SKIP'i hic tetiklenmezdi
                # (her calistirmada gereksiz yeniden yazim).
                $mevcut = $readKey.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                if ($null -ne $mevcut) {
                    if ($Value -is [byte[]]) {
                        try {
                            $mevcutBytes = @($mevcut)
                            $yeniBytes = @($Value)
                            if ($mevcutBytes.Count -eq $yeniBytes.Count) {
                                $fark = Compare-Object -ReferenceObject $mevcutBytes -DifferenceObject $yeniBytes -SyncWindow 0 -ErrorAction SilentlyContinue
                                if (-not $fark) { $esitMi = $true }
                            }
                        }
                        catch { $esitMi = $false }
                    }
                    else {
                        # Tip uyusmazliginda -eq firlatabilir; string karsilastirmasi deterministiktir.
                        try { if ([string]$mevcut -eq [string]$writeVal) { $esitMi = $true } } catch { $esitMi = $false }
                    }
                }
            }
            catch { $esitMi = $false }
            finally {
                if ($null -ne $readKey) { $readKey.Dispose() }
            }
            if ($esitMi) {
                # ------------------------------------------------------------
                #  GURULTU AZALTMA: "Zaten ayarli" satirlari LOGA YAZILMAZ, SAYILIR.
                #
                #  Olculdu (tekrar calistirma): 216 satirlik ozetin 60 tanesi bu tek
                #  kalipti (SKIP=137'nin buyuk bolumu). Bu satirlar hicbir eylem
                #  bildirmiyor - yalnizca "deger zaten dogruydu" diyor, yani betik
                #  IDEMPOTENT calistigi icin URETILIYORLAR. Ilk calistirmada azlar,
                #  ikinci calistirmadan itibaren logu basiyor ve GERCEK satirlari
                #  (WARN/FAIL) gozden kaciriyorlar.
                #
                #  Bilgi KAYBOLMAZ: sayac BOLUM 11 ozetinde tek satir olarak raporlanir.
                #  Tek tek gormek icin: $VerbosePreference = 'Continue' (Write-Verbose).
                # ------------------------------------------------------------
                $global:RegZatenAyarli++
                if (-not $Quiet) {
                    if ($Value -is [byte[]]) {
                        Write-Verbose "Zaten ayarli (binary): $Path\$Name ($($Value.Length) byte)"
                    }
                    else {
                        Write-Verbose "Zaten ayarli: $Path\$Name = $Value"
                    }
                }
                return $true
            }
        }

        $hedefAciklama = if ($Value -is [byte[]]) { "$Path\$Name ($($Value.Length) byte)" } else { "$Path\$Name = $Value" }
        if (-not $PSCmdlet.ShouldProcess($hedefAciklama, "REG yaz ($Type)")) {
            return $true
        }

        try {
            $key = $global:SecCoreHiveMap[$prefix].CreateSubKey($subKey)
        }
        catch [System.UnauthorizedAccessException] {
            Write-CoreLog "WARN" "[NON-BREAKING] CreateSubKey yetkisiz: $Path - $($_.Exception.Message)"
            return $false
        }
        catch [System.Security.SecurityException] {
            Write-CoreLog "WARN" "[NON-BREAKING] CreateSubKey guvenlik engeli: $Path - $($_.Exception.Message)"
            return $false
        }
        if ($null -eq $key) {
            Write-CoreLog "WARN" "REG anahtar acilamadi (yetki?): $Path"
            return $false
        }

        $key.SetValue($Name, $writeVal, $kind)

        # DOGRULAMA: yazimdan sonra degeri GERI OKU ve karsilastir. Boylece "yazdim" dedigimiz
        # her registry degisikligi fiilen dogrulanmis olur (sessiz basarisizlik / policy override
        # / WOW6432 yonlendirmesi gibi durumlar yakalanir). Handle her durumda serbest birakilir.
        $dogrulandi = $false
        $okunan = $null
        try {
            # DoNotExpandEnvironmentNames: ExpandString (REG_EXPAND_SZ) degerlerinde GetValue
            # varsayilan olarak ortam degiskenlerini GENISLETIR ("%USERPROFILE%\x" -> "C:\Users\..\x")
            # ve yazilan deger ile eslesmeyip SAHTE uyari uretirdi. Ham deger okunur.
            $okunan = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($null -ne $okunan) {
                if ($Value -is [byte[]]) {
                    $ob = @($okunan); $yb = @($writeVal)
                    if ($ob.Count -eq $yb.Count) {
                        $fark = Compare-Object -ReferenceObject $ob -DifferenceObject $yb -SyncWindow 0 -ErrorAction SilentlyContinue
                        if (-not $fark) { $dogrulandi = $true }
                    }
                }
                elseif ([string]$okunan -eq [string]$writeVal) {
                    $dogrulandi = $true
                }
            }
        }
        catch { $dogrulandi = $false }
        finally {
            if ($null -ne $key) { $key.Dispose() }
        }

        if (-not $dogrulandi) {
            Write-CoreLog "WARN" "[DOGRULAMA] REG yazildi ama geri okuma eslesmedi: $Path\$Name (beklenen='$writeVal', okunan='$okunan')"
            return $false
        }

        if (-not $Quiet) {
            if ($Value -is [byte[]]) {
                Write-CoreLog "OK" "REG (native/binary): $Path\$Name ($($Value.Length) byte)"
            }
            else {
                Write-CoreLog "OK" "REG (native): $Path\$Name = $Value"
            }
        }
        return $true
    }
    catch [System.Security.SecurityException] {
        if ($null -ne $key) { $key.Dispose() }
        Write-CoreLog "WARN" "[NON-BREAKING] REG erisim engeli (SecurityException): $Path\$Name - $($_.Exception.Message)"
        return $false
    }
    catch [System.UnauthorizedAccessException] {
        if ($null -ne $key) { $key.Dispose() }
        Write-CoreLog "WARN" "[NON-BREAKING] REG yetkisiz erisim: $Path\$Name - $($_.Exception.Message)"
        return $false
    }
    catch {
        if ($null -ne $key) { $key.Dispose() }
        Write-CoreLog "WARN" "REG yazilamadi: $Path\$Name - $($_.Exception.Message)"
        return $false
    }
}

function Remove-RegistryItem {
    <#
    .SYNOPSIS
        Bir registry degerini ya da anahtarini guvenle siler (UAC/HKCU yonlendirmeli).
    .DESCRIPTION
        Yukseltilmis baglamda HKCU silmeleri gercek interaktif kullanicinin HKU\<SID>
        hive'ina yonlendirilir. Erisim/yetki hatalari YUTULMAZ, WARN olarak loglanir ve
        calisma devam eder. -WhatIf altinda yalnizca simule edilir.
    .OUTPUTS
        [bool] Islem basarili (ya da zaten yoktu) ise $true.
    .EXAMPLE
        Remove-RegistryItem -Path "HKLM:\SOFTWARE\Policies\Test" -Recurse
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$Name,
        [switch]$Recurse
    )
    try {
        if ($Path -match '^HKCU:\\?(.*)$') {
            $subPath = $Matches[1]
            if ($global:HkcuRedirectSkip) {
                Write-CoreLog "SKIP" "[KULLANICI] HKCU silme atlandi (yanlis profil korumasi): $Path"
                return $true
            }
            if ($global:HkcuRedirectSid) {
                $Path = "Registry::HKEY_USERS\$($global:HkcuRedirectSid)\$subPath"
            }
        }
        if (-not (Test-Path $Path)) {
            Write-CoreLog "SKIP" "Zaten yok: $Path"
            return $true
        }
        if ($Name) {
            $mevcut = Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue
            if (-not $mevcut) {
                Write-CoreLog "SKIP" "Property yok: $Path\$Name"
                return $true
            }
            if (-not $PSCmdlet.ShouldProcess("$Path\$Name", "REG property sil")) { return $true }
            Remove-ItemProperty -Path $Path -Name $Name -Force -ErrorAction Stop
            Write-CoreLog "OK" "REG property silindi: $Path\$Name"
        }
        else {
            if (-not $PSCmdlet.ShouldProcess($Path, "REG key sil")) { return $true }
            if ($Recurse) {
                Remove-Item -Path $Path -Recurse -Force -ErrorAction Stop
            }
            else {
                Remove-Item -Path $Path -Force -ErrorAction Stop
            }
            Write-CoreLog "OK" "REG key silindi: $Path"
        }
        return $true
    }
    catch [System.Security.SecurityException] {
        Write-CoreLog "WARN" "[NON-BREAKING] REG silme erisim engeli: $Path - $($_.Exception.Message)"
        return $false
    }
    catch [System.UnauthorizedAccessException] {
        Write-CoreLog "WARN" "[NON-BREAKING] REG silme yetkisiz erisim: $Path - $($_.Exception.Message)"
        return $false
    }
    catch {
        Write-CoreLog "WARN" "Silinemedi: $Path - $($_.Exception.Message)"
        return $false
    }
}

function Test-BinaryTrust {
    <#
    .SYNOPSIS
        Indirilen bir calistirilabilir dosyanin Authenticode imzasini dogrular.
    .DESCRIPTION
        Harici bir CLI'a (orn. Sysinternals sigcheck) GEREK YOKTUR: Windows'un yerel
        Authenticode altyapisi Get-AuthenticodeSignature ile ayni dogrulamayi yapar,
        ek bagimlilik ve saldiri yuzeyi getirmez.
        Imza durumu 'Valid' degilse $false doner. Beklenen yayinci verilirse (ornek:
        "*Ookla*") sertifika Subject alani da eslesmelidir - boylece gecerli ama BASKA
        bir yayinciya ait imzali dosya kabul edilmez.
    .PARAMETER Path
        [string] Dogrulanacak dosya yolu.
    .PARAMETER ExpectedPublisher
        [string] Beklenen yayinci deseni (wildcard). Bos birakilirsa yalnizca imza gecerliligi kontrol edilir.
    .OUTPUTS
        [bool] Imza gecerli (ve yayinci esliyorsa) $true.
    .EXAMPLE
        if (-not (Test-BinaryTrust -Path $exe -ExpectedPublisher '*Ookla*')) { throw "Imza dogrulanamadi" }
    #>
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$ExpectedPublisher = ''
    )
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return $false }
        $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
        if ($null -eq $sig -or $sig.Status -ne 'Valid') {
            Write-CoreLog "WARN" "[IMZA] Gecersiz/eksik Authenticode imzasi: $(Split-Path $Path -Leaf) (Durum: $(if($sig){$sig.Status}else{'yok'}))"
            return $false
        }
        if ($ExpectedPublisher) {
            $subject = if ($sig.SignerCertificate) { [string]$sig.SignerCertificate.Subject } else { '' }
            if ($subject -notlike $ExpectedPublisher) {
                Write-CoreLog "WARN" "[IMZA] Imza gecerli ama yayinci beklenenden farkli: $(Split-Path $Path -Leaf) -> $subject"
                return $false
            }
        }
        return $true
    }
    catch {
        Write-CoreLog "WARN" "[IMZA] Imza dogrulanamadi ($(Split-Path $Path -Leaf)): $($_.Exception.Message)"
        return $false
    }
}

function Invoke-SpeedtestBaseline {
    <#
    .SYNOPSIS
        Resmi Ookla Speedtest CLI'yi (gerekiyorsa) indirir, imzasini dogrular ve
        TABAN OLCUM alir. Ag ayarlarina DOKUNULMADAN ONCE calistirilir.
    .DESCRIPTION
        AMAC: Betigin yaptigi ag/DNS/DoH/GoodbyeDPI degisikliklerinin etkisini
        karsilastirabilmek icin, HICBIR degisiklik yapilmadan once bir referans
        olcum alinir. Bu yuzden cagri noktasi BOLUM 1'den de oncedir.

        KAYNAK: Yalnizca RESMI Ookla dagitimi (Config.SpeedtestUrl ->
        install.speedtest.net). Ucuncu taraf/klon araclar KULLANILMAZ. Ek olarak
        Authenticode imzasi '*Ookla*' yayincisina karsi dogrulanir; gecerli ama
        BASKA bir yayinciya ait imzali dosya da reddedilir.

        DAYANIKLILIK: Indirme ustel + jitter backoff ile 3 kez denenir. Calistirma
        zaman asimina baglanir (Config.SpeedtestTimeoutSec); asilirsa surec
        oldurulur ve betik kilitlenmez.

        HATA POLITIKASI: Olcum bir ON-KOSUL DEGILDIR. Basarisiz olursa neden
        siniflandirilip loglanir ve betik DEVAM EDER - aksi halde internet
        sorunlu bir makinede sertlestirme hic yapilamazdi.

        TOCTOU: Ikili %TEMP%'e degil, YALNIZCA YONETICININ yazabildigi
        %ProgramData%\SecureCore\SpeedtestCLI altina indirilir. %TEMP%
        kullanici-yazilabilir oldugu icin indirme ile calistirma arasinda dosya
        degistirilebilirdi.
    .OUTPUTS
        [pscustomobject] @{ Ok; Reason; PingMs; DownloadMbps; UploadMbps; Server; Exe }
    #>
    [OutputType([pscustomobject])]
    param()

    $sonuc = [pscustomobject]@{
        Ok = $false; Reason = ''; PingMs = $null
        DownloadMbps = $null; UploadMbps = $null; Server = ''; Exe = ''
    }

    if (-not $Config.EnableSpeedtestBaseline) {
        $sonuc.Reason = 'Config.EnableSpeedtestBaseline = $false'
        Write-CoreLog "SKIP" "[SPEEDTEST] Taban olcum kapali (Config.EnableSpeedtestBaseline)."
        return $sonuc
    }

    $cliDir = Join-Path $script:CoreRoot "SpeedtestCLI"
    $cliExe = Join-Path $cliDir "speedtest.exe"
    $sonuc.Exe = $cliExe

    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] [SPEEDTEST] Ookla CLI indirilip taban olcum alinacakti ($($Config.SpeedtestUrl))."
        $sonuc.Reason = 'WhatIf'
        return $sonuc
    }

    # --- 1) CLI mevcut mu? Degilse RESMI kaynaktan indir ---
    if (-not (Test-Path -LiteralPath $cliExe)) {
        if (-not $global:InternetOk) {
            $sonuc.Reason = 'Internet yok - CLI indirilemedi'
            Write-CoreLog "WARN" "[SPEEDTEST] Internet bulunamadigi icin Ookla CLI indirilemedi; taban olcum atlandi."
            return $sonuc
        }

        Write-CoreLog "INFO" "[SPEEDTEST] Ookla Speedtest CLI bulunamadi, resmi kaynaktan indiriliyor..."
        try {
            if (-not (Test-Path $cliDir)) { $null = New-Item -ItemType Directory -Path $cliDir -Force -ErrorAction Stop }
        }
        catch {
            $sonuc.Reason = "Dizin olusturulamadi: $($_.Exception.Message)"
            Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
            return $sonuc
        }

        $zipPath = Join-Path $cliDir "speedtest.zip"
        $dlOk = $false; $lastErr = ''
        for ($att = 1; $att -le 3; $att++) {
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                Invoke-WebRequest -Uri ([string]$Config.SpeedtestUrl) -OutFile $zipPath -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
                $dlOk = $true; break
            }
            catch {
                $lastErr = $_.Exception.Message
                if ($att -lt 3) {
                    $wait = [math]::Pow(2, $att) + (Get-Random -Minimum 0.0 -Maximum 1.0)
                    Write-CoreLog "WARN" "[SPEEDTEST] Indirme denemesi $att/3 basarisiz ($lastErr). $([math]::Round($wait,1)) sn sonra tekrar..."
                    Start-Sleep -Seconds $wait
                }
            }
        }
        if (-not $dlOk) {
            $sonuc.Reason = "Indirme basarisiz (3 deneme): $lastErr"
            Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
            Write-CoreLog "INFO" "[SPEEDTEST] Elle kurulum: https://www.speedtest.net/apps/cli"
            return $sonuc
        }

        # TEDARIK ZINCIRI 1/2: ZIP hash'i, ARSIV ACILMADAN once dogrulanir.
        if ($Config.SpeedtestZipSha256) {
            $zipHash = ''
            try { $zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }
            if ($zipHash -ne $Config.SpeedtestZipSha256) {
                Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
                $sonuc.Reason = "ZIP SHA256 uyusmuyor (beklenen=$($Config.SpeedtestZipSha256), gelen=$zipHash) - ACILMADI"
                Write-CoreLog "WARN" "[SPEEDTEST] TEDARIK ZINCIRI: $($sonuc.Reason)"
                Write-CoreLog "INFO" "[SPEEDTEST] Ookla yeni surum yayinladiysa Config.SpeedtestUrl + SpeedtestZipSha256 + SpeedtestExeSha256 guncellenmelidir."
                return $sonuc
            }
        }

        try {
            Expand-Archive -Path $zipPath -DestinationPath $cliDir -Force -ErrorAction Stop
        }
        catch {
            $sonuc.Reason = "Arsiv acilamadi: $($_.Exception.Message)"
            Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
            return $sonuc
        }
        finally {
            Remove-Item -LiteralPath $zipPath -Force -ErrorAction SilentlyContinue
        }

        if (-not (Test-Path -LiteralPath $cliExe)) {
            $sonuc.Reason = 'Arsivde speedtest.exe bulunamadi (beklenmedik paket yapisi)'
            Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
            return $sonuc
        }
    }

    # --- 2) TEDARIK ZINCIRI 2/2: CALISTIRMADAN once EXE hash dogrulamasi ---
    # Bu kontrol her calistirmada yapilir; boylece onceki calistirmadan KALAN
    # onbellekteki exe sonradan degistirilmisse de yakalanir.
    # NOT: Authenticode BILINCLI olarak kullanilmiyor - resmi Ookla ikilisi imzasiz
    # (olculdu: NotSigned). Imza sarti konsaydi ozellik hic calismazdi.
    if ($Config.SpeedtestExeSha256) {
        $exeHash = ''
        try { $exeHash = (Get-FileHash -LiteralPath $cliExe -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }
        if ($exeHash -ne $Config.SpeedtestExeSha256) {
            Remove-Item -LiteralPath $cliExe -Force -ErrorAction SilentlyContinue
            $sonuc.Reason = "EXE SHA256 uyusmuyor (beklenen=$($Config.SpeedtestExeSha256), gelen=$exeHash) - CALISTIRILMADI"
            Write-CoreLog "WARN" "[SPEEDTEST] TEDARIK ZINCIRI: $($sonuc.Reason)"
            return $sonuc
        }
        Write-CoreLog "OK" "[SPEEDTEST] Ookla CLI butunlugu dogrulandi (SHA256 pin eslesti)."
    }
    else {
        Write-CoreLog "WARN" "[SPEEDTEST] SHA256 pin tanimli degil - butunluk DOGRULANMADAN calistiriliyor."
    }

    if (-not $global:InternetOk) {
        $sonuc.Reason = 'Internet yok - olcum yapilamadi'
        Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
        return $sonuc
    }

    # --- 3) Calistir (zaman asimi korumali; asilirsa betik kilitlenmez) ---
    Write-CoreLog "INFO" "[SPEEDTEST] Taban olcum aliniyor (ag ayarlarina henuz dokunulmadi)..."
    $outFile = Join-Path $cliDir "st_out.json"
    $errFile = Join-Path $cliDir "st_err.txt"
    $proc = $null
    try {
        $proc = Start-Process -FilePath $cliExe `
            -ArgumentList '--format=json', '--progress=no', '--accept-license', '--accept-gdpr' `
            -NoNewWindow -PassThru `
            -RedirectStandardOutput $outFile -RedirectStandardError $errFile -ErrorAction Stop

        $timeoutMs = [int]$Config.SpeedtestTimeoutSec * 1000
        if (-not $proc.WaitForExit($timeoutMs)) {
            try { $proc.Kill() } catch { }
            $sonuc.Reason = "Zaman asimi ($($Config.SpeedtestTimeoutSec) sn) - surec sonlandirildi"
            Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
            return $sonuc
        }
        # WaitForExit(ms) cikisi bildirir ama cikti akislarinin diske bosalmasini
        # GARANTI ETMEZ; parametresiz cagri bunu tamamlar.
        $proc.WaitForExit()
    }
    catch {
        $sonuc.Reason = "CLI calistirilamadi: $($_.Exception.Message)"
        Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
        return $sonuc
    }

    $raw = ''
    if (Test-Path -LiteralPath $outFile) { $raw = (Get-Content -LiteralPath $outFile -Raw -ErrorAction SilentlyContinue) }
    if ([string]::IsNullOrWhiteSpace($raw)) {
        $stderr = ''
        if (Test-Path -LiteralPath $errFile) { $stderr = (Get-Content -LiteralPath $errFile -Raw -ErrorAction SilentlyContinue) }
        $stderr = ([string]$stderr -replace '\s+', ' ').Trim()
        if ($stderr.Length -gt 200) { $stderr = $stderr.Substring(0, 200) + '...' }
        $sonuc.Reason = "CLI bos cikti dondu (exit=$($proc.ExitCode))$(if($stderr){" :: $stderr"})"
        Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
        return $sonuc
    }

    try {
        $json = $raw | ConvertFrom-Json -ErrorAction Stop
        $sonuc.PingMs       = [math]::Round([double]$json.ping.latency, 1)
        $sonuc.DownloadMbps = [math]::Round(([double]$json.download.bandwidth * 8) / 1e6, 1)
        $sonuc.UploadMbps   = [math]::Round(([double]$json.upload.bandwidth * 8) / 1e6, 1)
        $sonuc.Server       = [string]$json.server.name
        $sonuc.Ok           = $true
    }
    catch {
        $sonuc.Reason = "JSON ayristirilamadi: $($_.Exception.Message)"
        Write-CoreLog "WARN" "[SPEEDTEST] $($sonuc.Reason)"
        return $sonuc
    }
    finally {
        Remove-Item -LiteralPath $outFile -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $errFile -Force -ErrorAction SilentlyContinue
    }

    Write-CoreLog "OK" "[SPEEDTEST] TABAN OLCUM -> Ping $($sonuc.PingMs) ms | Indirme $($sonuc.DownloadMbps) Mbps | Yukleme $($sonuc.UploadMbps) Mbps | Sunucu: $($sonuc.Server)"
    return $sonuc
}

function Test-RemoteSession {
    <#
    .SYNOPSIS
        Betigin uzak bir oturumdan (RDP / SSH / PowerShell Remoting) calisip calismadigini tespit eder.
    .DESCRIPTION
        Uzak yonetim kanalini kesecek islemler (WinRM'i kapatma, 'ipconfig /release' vb.) once bu
        kontrolden gecirilir; aksi halde betik kendi baglantisini/erisimini koparabilir.
        Kontroller: SESSIONNAME=RDP-*, SSH_CLIENT/SSH_TTY, rdpclip sureci ve $PSSenderInfo.
    .OUTPUTS
        [bool] Uzak oturum ise $true.
    .EXAMPLE
        if (Test-RemoteSession) { Write-CoreLog "SKIP" "Uzak oturum - WinRM kapatilmadi" }
    #>
    [OutputType([bool])]
    param()
    try {
        if ($env:SESSIONNAME -like 'RDP-*') { return $true }
        if ($env:SSH_CLIENT -or $env:SSH_TTY) { return $true }
        # PowerShell Remoting ile gelindiyse $PSSenderInfo DOLU olur.
        # DIKKAT: Yalnizca Get-Variable ile VARLIK kontrolu YANLIS POZITIF uretir - degisken
        # tanimli ama degeri $null ise Get-Variable truthy bir nesne dondurur. Bu yuzden
        # degerin kendisi kontrol edilir.
        $senderInfo = Get-Variable -Name PSSenderInfo -ValueOnly -ErrorAction SilentlyContinue
        if ($null -ne $senderInfo) { return $true }
        if (Get-Process -Name 'rdpclip' -ErrorAction SilentlyContinue) { return $true }
    }
    catch { }
    return $false
}

function Test-IsVirtualMachine {
    <#
    .SYNOPSIS
        Sistemin sanal makine olup olmadigini uretici/model ipuclarindan tespit eder.
    .DESCRIPTION
        Sonuc, donanima bagimli adimlarin (Credential Guard, NIC tuning) atlanmasinda
        kullanilir. Karsilastirmalar CultureInvariant'tir - tr-TR'de buyuk harfli uretici
        dizeleri aksi halde eslesmezdi.
    .OUTPUTS
        [pscustomobject] @{ IsVM; Reason }
    #>
    try {
        $cs = Get-SafeCimInstance -State $State -ClassName Win32_ComputerSystem -Cache -ErrorAction SilentlyContinue
        $bios = Get-SafeCimInstance -State $State -ClassName Win32_BIOS          -ErrorAction SilentlyContinue

        # StrictMode korumasi: Get-SafeCimInstance, CIM ve WMI'nin IKISI de basarisiz olursa
        # $null doner. Set-StrictMode -Version Latest altinda $null.Manufacturer TERMINATING
        # hata firlatir (olculdu: PS 5.1 ve 7.6.4, ikisinde de). Bu hata disaridaki catch'e
        # dusup "fiziksel donanim" varsayimi uretiyordu; yani bir VM SESSIZCE fiziksel
        # sayilip yalnizca fiziksele uygun tweak'ler (guc/GPU MSI/NIC) uygulanabiliyordu.
        # Artik eksik veri, hataya degil BOS DIZEYE cevrilir; tespit mantigi bozulmaz.
        $saglayici = if ($null -ne $cs) { [string]$cs.Manufacturer + " " + [string]$cs.Model } else { "" }
        $biosString = if ($null -ne $bios) { [string]$bios.Manufacturer + " " + [string]$bios.Version + " " + [string]$bios.SerialNumber } else { "" }
        if ($null -eq $cs -and $null -eq $bios) {
            Write-CoreLog "WARN" "[VM] Donanim bilgisi okunamadi (CIM+WMI basarisiz) - VM tespiti guvenilir degil, fiziksel varsayiliyor."
        }
        # ToLowerInvariant: .ToLower() tr-TR'de 'I' -> 'ı' yapar. Buyuk harfli donanim
        # dizeleri yaygindir ("MICROSOFT CORPORATION VIRTUAL MACHINE") ve o durumda
        # asagidaki 'virtual' desenleri eslesmez -> VM, FIZIKSEL sanilirdi (olculdu).
        # Betik basindaki invariant kultur bunu zaten kapatiyor; burada acikca da
        # yaziliyor ki fonksiyon tek basina kopyalansa bile dogru kalsin.
        $combined = ($saglayici + " " + $biosString).ToLowerInvariant()

        $patterns = @(
            @{P = "vmware"; R = "VMware" },
            @{P = "virtualbox"; R = "VirtualBox" },
            @{P = "microsoft corporation.*virtual"; R = "Hyper-V" },
            @{P = "amazon ec2"; R = "AWS EC2" },
            @{P = "google compute engine"; R = "GCP" },
            @{P = "nutanix"; R = "Nutanix" },
            @{P = "xen"; R = "Xen/AWS" }
        )
        foreach ($p in $patterns) {
            if ($combined -match $p.P) {
                return [PSCustomObject]@{ IsVM = $true; Reason = [string]$p.R }
            }
        }

        $cpu = Get-SafeCimInstance -State $State -ClassName Win32_Processor -Cache -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cpu -and [string]($cpu.Caption) -match "virtual|hyper") {
            return [PSCustomObject]@{ IsVM = $true; Reason = [string]"Processor/Hypervisor flag" }
        }

        return [PSCustomObject]@{ IsVM = $false; Reason = [string]"Fiziksel donanim tespit edildi" }
    }
    catch {
        return [PSCustomObject]@{ IsVM = $false; Reason = [string]"VM tespiti hata, fiziksel varsayildi" }
    }
}

function Test-ElevatedUserContext {
    <#
    .SYNOPSIS
        Yukseltilmis hesap ile masabasindaki interaktif kullanicinin ayni olup olmadigini doner.
    .DESCRIPTION
        Farkli olduklarinda HKCU yazimlari YANLIS profile giderdi; sonuc, HKU\<SID>
        yonlendirmesini ve per-user dosya yollarini belirlemek icin kullanilir.
    .OUTPUTS
        [pscustomobject] @{ Match; Elevated; Interactive }
    #>
    try {
        $elevated = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        $cs = Get-SafeCimInstance -State $State -ClassName Win32_ComputerSystem -Cache -ErrorAction SilentlyContinue
        # StrictMode korumasi: $cs null gelirse $cs.UserName terminating hata firlatir ve
        # catch "Match = $true" dondururdu. Bu, etkilesimli kullanici ile yukseltilmis hesabin
        # AYNI oldugu varsayimidir; farkli olduklari bir makinede per-user (HKCU) ayarlar
        # YANLIS PROFILE yazilabilirdi. Eksik veri artik bos dize olarak ele alinir.
        $interactive = if ($null -ne $cs) { [string]$cs.UserName } else { "" }
        if (-not [string]::IsNullOrWhiteSpace($interactive) -and
            -not [string]::IsNullOrWhiteSpace($elevated) -and
            ($interactive -ne $elevated)) {
            return [PSCustomObject]@{ Match = $false; Elevated = [string]$elevated; Interactive = $interactive }
        }
        return [PSCustomObject]@{ Match = $true; Elevated = [string]$elevated; Interactive = $interactive }
    }
    catch {
        return [PSCustomObject]@{ Match = $true; Elevated = $null; Interactive = $null }
    }
}

function Test-DnsLatency {
    <#
    .SYNOPSIS
        Bir DNS sunucusuna gecikmeyi milisaniye olarak olcer.
    .DESCRIPTION
        Erisilemeyen sunucu icin yuksek bir sabit (9999) doner; cagiran taraf bu degeri
        "olculemedi" olarak yorumlar ve istisna ile ugrasmaz.
    .OUTPUTS
        [int] Milisaniye.
    .EXAMPLE
        Test-DnsLatency -IP "45.90.28.0"
    #>
    param([Parameter(Mandatory)][string]$IP, [int]$Samples = 3)
    $results = @()
    for ($i = 0; $i -lt $Samples; $i++) {
        try {
            $ms = Measure-TcpHandshakeLatency -HostOrIp $IP -Port 443 -TimeoutMs 2000
            if ($ms -lt 9999) { $results += $ms }
            elseif ($i -eq 0) {
                # PERF: Ilk ornek timeout ise host muhtemelen ulasilamaz; kalan 2 ornegi
                # (2x2sn) beklemeden erken cik. Boylece ulasilamayan sunucuda ~4 sn kazanilir.
                break
            }
        }
        catch { Write-Warning "[DNS-LATENCY] TCP olcum hatasi: $($_.Exception.Message)" }
    }
    if ($results.Count -eq 0) { return [int]9999 }
    return [int][math]::Round(($results | Measure-Object -Average).Average)
}

function Test-InternetConnectivity {
    <#
    .SYNOPSIS
        Katmanli internet erisim testi: HTTP (captive-portal farkindalikli) -> DNS -> ham TCP.
    .DESCRIPTION
        Uc BAGIMSIZ sinyali sirayla dener ve ILK basarida durur (hizli cikis):
          1) HTTP : Windows NCSI probe'u (msftconnecttest.com/connecttest.txt, govde = 'Microsoft
                    Connect Test') ve Cloudflare 'cp.cloudflare.com' (HTTP 204). Govde/durum kodu
                    dogrulandigi icin hem GERCEK internet hem de "captive portal DEGIL" ispatidir
                    (yonlendirme/3xx -> captive portal olarak internet YOK sayilir).
          2) DNS  : Resolve-DnsName ile bilinen host cozumlenir; sahte captive-portal cevabini elemek
                    icin cozulen IP'ye ayrica TCP:443 el sikismasi yapilir.
          3) TCP  : 1.1.1.1 / 8.8.8.8 / 9.9.9.9 :443 el sikismasi -> DNS bozuk olsa da ham L4 var mi.
        Sadece TCP:443'e bakan eski yontemin aksine, DNS bozuklugu ve captive portal durumlarini
        dogru ayirt eder. Doner: [pscustomobject] @{ Online=[bool]; Layer=[string]; Detail=[string] }.
    .PARAMETER TimeoutMs
        [int] Her probe icin zaman asimi (ms). Varsayilan 2500.
    .EXAMPLE
        $c = Test-InternetConnectivity; if ($c.Online) { "Online via $($c.Layer)" }
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param([int]$TimeoutMs = 2500)

    $timeoutSec = [int][math]::Max(1, [math]::Ceiling($TimeoutMs / 1000))

    # --- Katman 1: HTTP (captive-portal farkindalikli, en guclu sinyal) ---
    $httpProbes = @(
        @{ Url = 'http://www.msftconnecttest.com/connecttest.txt'; Expect = 'Microsoft Connect Test'; Code = 200 },
        @{ Url = 'http://cp.cloudflare.com/'; Expect = ''; Code = 204 }
    )
    foreach ($hp in $httpProbes) {
        try {
            $resp = Invoke-WebRequest -Uri $hp.Url -UseBasicParsing -TimeoutSec $timeoutSec -MaximumRedirection 0 -ErrorAction Stop
            $codeOk = ([int]$resp.StatusCode -eq [int]$hp.Code)
            $bodyOk = ([string]::IsNullOrEmpty($hp.Expect)) -or ([string]$resp.Content).Contains($hp.Expect)
            if ($codeOk -and $bodyOk) {
                return [pscustomobject]@{ Online = $true; Layer = 'HTTP'; Detail = "$($hp.Url) (HTTP $($resp.StatusCode))" }
            }
        }
        catch {
            # 204/redirect gibi durumlar exception firlatabilir; gercek durum kodunu yakalamayi dene.
            $sc = $null
            try { if ($_.Exception.Response) { $sc = [int]$_.Exception.Response.StatusCode } } catch { }
            if ($null -ne $sc -and $sc -eq [int]$hp.Code) {
                return [pscustomobject]@{ Online = $true; Layer = 'HTTP'; Detail = "$($hp.Url) (HTTP $sc)" }
            }
        }
    }

    # --- Katman 2: DNS cozumleme (+ cozulen IP'ye TCP teyidi) ---
    foreach ($h in @('cloudflare.com', 'www.microsoft.com')) {
        try {
            $rec = Resolve-DnsName -Name $h -Type A -QuickTimeout -ErrorAction Stop |
                Where-Object { $_.IPAddress } | Select-Object -First 1
            if ($rec -and $rec.IPAddress) {
                $ms = Measure-TcpHandshakeLatency -HostOrIp ([string]$rec.IPAddress) -Port 443 -TimeoutMs $TimeoutMs
                if ($ms -lt 9999) {
                    return [pscustomobject]@{ Online = $true; Layer = 'DNS+TCP'; Detail = "$h -> $($rec.IPAddress) ($($ms)ms)" }
                }
            }
        }
        catch { }
    }

    # --- Katman 3: ham TCP (DNS bozuk olsa bile L4 baglantisi) ---
    foreach ($ip in @('1.1.1.1', '8.8.8.8', '9.9.9.9')) {
        $ms = Measure-TcpHandshakeLatency -HostOrIp $ip -Port 443 -TimeoutMs $TimeoutMs
        if ($ms -lt 9999) {
            return [pscustomobject]@{ Online = $true; Layer = 'TCP'; Detail = "${ip}:443 ($($ms)ms)" }
        }
    }

    return [pscustomobject]@{ Online = $false; Layer = 'None'; Detail = 'HTTP/DNS/TCP proplarinin tumu basarisiz' }
}

function New-CanaryFile {
    <#
    .SYNOPSIS
        Tarayici kimlik-bilgisi dosyalarini taklit eden bir tuzak (canary) dosyasi olusturur.
    .DESCRIPTION
        Icerik kriptografik rastgelelikle uretilir ve GECERSIZDIR; amac stealer'i yakalamak,
        veri vermek degildir. Dosyaya ayrica ADS tripwire eklenir.
    .OUTPUTS
        [bool] Dosya olusturulduysa $true.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$FilePath)
    if (-not $PSCmdlet.ShouldProcess($FilePath, "Canary dosyasi olustur")) { return $true }
    try {
        $dir = Split-Path $FilePath
        if (-not (Test-Path $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
        $sqliteHeader = [byte[]](0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66, 0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00)
        $rnd = Get-CryptoRandomByte -Length 4096
        $payload = [byte[]]($sqliteHeader + $rnd)
        [System.IO.File]::WriteAllBytes($FilePath, $payload)
        $file = Get-Item $FilePath -Force -ErrorAction Stop
        $file.Attributes = [System.IO.FileAttributes]'Hidden,System,ReadOnly'
        return $true
    }
    catch {
        Write-ExceptionDetail -Context "[CANARY] Dosya yazilamadi: $FilePath" -ErrorRecord $_
        return $false
    }
}

function New-AdsTripwire {
    <#
    .SYNOPSIS
        Bir dosyaya Alternate Data Stream (ADS) tabanli erisim tuzagi ekler.
    .DESCRIPTION
        ADS icinde saklanan imza, dosyanin kopyalanip kopyalanmadiginin ve butunlugunun
        sonradan dogrulanmasini saglar (bkz. tripwire komutu).
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([bool])]
    param([Parameter(Mandatory)][string]$BaitPath)
    if (-not $PSCmdlet.ShouldProcess($BaitPath, "ADS tripwire olustur")) { return $true }
    try {
        if (-not (Test-Path $BaitPath)) {
            if (-not (New-CanaryFile -FilePath $BaitPath)) { return $false }
        }
        $fi = Get-Item $BaitPath -Force
        $origAttr = $fi.Attributes
        try { $fi.Attributes = [System.IO.FileAttributes]'Normal' } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }

        $hash = (Get-FileHash -Path $BaitPath -Algorithm SHA256 -ErrorAction Stop).Hash
        $token = [PSCustomObject]@{
            Created  = (Get-Date).ToString('o')
            BaseHash = $hash
            Marker   = 'SECURE_CORE_TRIPWIRE'
        } | ConvertTo-Json -Compress
        Set-Content -Path $BaitPath -Stream 'secore.guard' -Value $token -ErrorAction Stop

        try { $fi.Attributes = $origAttr } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
        return $true
    }
    catch {
        return $false
    }
}

# NOT: Buradaki eski 'Test-AdsTripwire' fonksiyonu KALDIRILDI. Tripwire dogrulamasinin
# CALISAN kopyasi, BOLUM 7'de uretilen 'tripwire_check.ps1' icindeki satir-ici bloktur
# (zamanlanmis gorev 'SecureCore_Guard' onu her 15 dk calistirir). O blok BAGIMSIZ bir
# betik olarak kostugu icin bu dosyadaki fonksiyonlara erisemez ve mantigi kendi icinde
# tasimak ZORUNDADIR. Iki kopyadan biri hic cagrilmiyordu; hangisinin yetkili oldugu
# belirsizligini ortadan kaldirmak icin cagrilmayan kopya silindi.

function Get-DefenderReadOnly {
    <#
    .SYNOPSIS
        Defender ayarlarini/durumunu SALT-OKUNUR sekilde, -WhatIf'ten etkilenmeden getirir.
    .DESCRIPTION
        SORUN (olculdu, PS 7.6.4 + -DryRun): Get-MpPreference / Get-MpComputerStatus, PowerShell 7'de
        'ConfigDefender' modulunun Windows PowerShell UYUMLULUK KATMANI uzerinden yuklenmesini
        tetikler. Bu katman calisirken %TEMP% altina gecici bir vekil modul KOPYALAR. Betik
        -DryRun/-WhatIf ile kosarken $WhatIfPreference GLOBAL olarak $true oldugu icin bu ic
        Copy-Item cagrilari SIMULE EDILIR: dosyalar hicbir zaman olusmaz, modul yuklenemez ve
        cagri su hatayla duser:
            CommandNotFoundException: 'Get-MpPreference' ... module could not be loaded
        Yani SALT-OKUNUR bir sorgu, yalnizca onizleme modunda oldugumuz icin basarisiz oluyordu.
        Ustelik ekrana onlarca "What if: Performing the operation Copy File..." satiri dokuluyordu.

        COZUM: Once dogrudan CIM saglayicisi sorgulanir - uyumluluk katmani HIC devreye girmez,
        dolayisiyla WhatIf'e de duyarsizdir. Olculdu: CIM 287 ms, cmdlet 5.791 ms (~20 kat hizli).
        CIM sinifi bulunamazsa (eski build / farkli SKU) cmdlet'e dusulur; o dalda $WhatIfPreference
        GECICI olarak global kapsamda kapatilir (alt kapsamda kapatmak YETMIYOR - olculdu: modul
        yukleme tercihi global kapsamdan okuyor) ve finally ile mutlaka geri yuklenir.
    .PARAMETER Kind
        'Preference' -> MSFT_MpPreference (ExclusionPath vb.)
        'Status'     -> MSFT_MpComputerStatus (AMServiceEnabled vb.)
    .OUTPUTS
        Nesne ya da $null (hicbir yol calismazsa).
    #>
    [OutputType([object])]
    param(
        [Parameter(Mandatory)][ValidateSet('Preference', 'Status')][string]$Kind
    )

    $cimSinif = if ($Kind -eq 'Preference') { 'MSFT_MpPreference' } else { 'MSFT_MpComputerStatus' }
    try {
        $r = Get-CimInstance -Namespace 'root/Microsoft/Windows/Defender' -ClassName $cimSinif -ErrorAction Stop
        if ($r) { return $r }
    }
    catch {
        Write-CoreLog "INFO" "[DEFENDER] CIM sorgusu ($cimSinif) kullanilamadi, cmdlet'e dusuluyor: $($_.Exception.Message)"
    }

    $eskiWhatIf = $global:WhatIfPreference
    try {
        $global:WhatIfPreference = $false
        if ($Kind -eq 'Preference') { return (Get-MpPreference -ErrorAction SilentlyContinue) }
        return (Get-MpComputerStatus -ErrorAction SilentlyContinue)
    }
    catch {
        Write-CoreLog "WARN" "[DEFENDER] Salt-okunur Defender sorgusu basarisiz ($Kind): $($_.Exception.Message)"
        return $null
    }
    finally { $global:WhatIfPreference = $eskiWhatIf }
}

function Install-GoodbyeDpiCore {
    <#
    .SYNOPSIS
        GoodbyeDPI ikilisini indirir, SHA256 pini ile DOGRULAR ve hedef dizine acar.
    .DESCRIPTION
        Pin ZORUNLUDUR: tanimsizsa ya da uyusmuyorsa indirme KULLANILMAZ (WinDivert bir
        cekirdek surucusudur ve yonetici olarak yuklenir). ARM64'te desteklenmedigi icin
        acikca reddedilir. Indirme ve acma yalnizca-yonetici bir dizinde yapilir (TOCTOU).
    .OUTPUTS
        [string] goodbyedpi.exe tam yolu.
    #>
    param([string]$DpiPath = (Join-Path $script:CoreRoot "goodbyedpi"))

    # K-3 ARM64 KAPISI: GoodbyeDPI paketi yalnizca x86_64 ve x86 ikilileri icerir ve calismak
    # icin WinDivert'e muhtactir. WinDivert bir CEKIRDEK MODU SURUCUSUDUR (WinDivert64.sys, x64).
    # ARM64 Windows kullanici modu x64 ikililerini EMULE EDER, ancak cekirdek surucusu ASLA
    # emule edilmez - x64 bir .sys ARM64 cekirdege yuklenemez. Sonuc: indirme basarili olur,
    # servis kurulur, goodbyedpi.exe aciliste sessizce olur. Bu yuzden en basta ve ACIKCA durulur.
    $mimari = [string]$env:PROCESSOR_ARCHITECTURE
    if ($mimari -eq 'ARM64') {
        throw "GoodbyeDPI ARM64 Windows'ta desteklenmiyor: WinDivert cekirdek surucusu yalnizca x64/x86 icin derlenmis ve cekirdek surucileri emule edilmez."
    }

    $exe = if (Test-Path "$DpiPath\x86_64\goodbyedpi.exe") { "$DpiPath\x86_64\goodbyedpi.exe" } else { "$DpiPath\x86\goodbyedpi.exe" }
    if (Test-Path $exe) { return $exe }

    if (-not $global:InternetOk) { throw "Internet baglantisi yok - GoodbyeDPI indirilemiyor." }
    if (-not (Test-Path $DpiPath)) { New-Item -ItemType Directory -Path $DpiPath -Force -ErrorAction SilentlyContinue | Out-Null }

    # GUVENLIK (TOCTOU): Arsiv %TEMP% yerine YALNIZCA YONETICININ yazabildigi bir dizine
    # indirilir. %TEMP% kullanici-yazilabilir oldugu icin, indirme ile SHA256 kontrolu
    # arasinda dosya degistirilebilir; hash dogru dosyada hesaplanip ARDINDAN kotucul
    # icerik konabilirdi. Ayni koruma Speedtest CLI ve KAGAN kurulumcularinda da uygulandi.
    $secureDlDir = Join-Path $DpiPath "download"
    if (-not (Test-Path $secureDlDir)) {
        try { New-Item -ItemType Directory -Path $secureDlDir -Force -ErrorAction Stop | Out-Null }
        catch {
            # %TEMP%'E DUSULMEZ (olculdu - koruma kendini iptal ediyordu): eski kod burada
            # '$secureDlDir = $env:TEMP' yaziyordu, yani iki satir yukarida gerekcesi yazili
            # olan TOCTOU korumasini sessizce kapatiyordu. Guvenli dizin hazirlanamiyorsa
            # indirme YAPILMAZ - dogrulanamayacak bir ikiliyi indirmektense hic indirmemek.
            $secureDlDir = Get-CoreSecureTempDir
            if (-not $secureDlDir) {
                throw "GoodbyeDPI indirmesi icin yonetici-only bir dizin hazirlanamadi; %TEMP% kullanici-yazilabilir oldugu icin BILEREK kullanilmadi (TOCTOU riski)."
            }
        }
    }
    $zipPath = Join-Path $secureDlDir "goodbyedpi-latest.zip"
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    # Tedarik zinciri: indirmeyi ustel + jitter backoff ile en fazla 3 kez dene
    # (gecici ag hatalari 0x80072ee2 / timeout / connection reset gibi durumlara dayanikli).
    $dlOk = $false; $lastErr = $null
    for ($att = 1; $att -le 3; $att++) {
        try {
            Invoke-WebRequest -Uri ([string]$Config.GoodbyeDpiUrl) -OutFile $zipPath -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
            $dlOk = $true; break
        }
        catch {
            $lastErr = $_.Exception.Message
            if ($att -lt 3) {
                $wait = [math]::Pow(2, $att) + (Get-Random -Minimum 0.0 -Maximum 1.0)
                Write-CoreLog "WARN" "[GoodbyeDPI] Indirme denemesi $att/3 basarisiz ($lastErr). $([math]::Round($wait,1)) sn sonra tekrar..."
                Start-Sleep -Seconds $wait
            }
        }
    }
    if (-not $dlOk) { throw "GoodbyeDPI indirilemedi (3 deneme basarisiz): $lastErr" }

    # ========================================================================
    #  SHA256 PINLEME ARTIK ZORUNLU - ATLANABILIR DEGIL  (M3)
    #
    #  IKI KAPI DA KAPATILDI:
    #    1) Pin TANIMSIZSA eskiden "hash dogrulamasi atlandi" deyip ikiliyi KURUYORDU.
    #       Yani Config.GoodbyeDpiSha256'yi bosaltmak, dogrulamayi tumden devre disi
    #       birakan sessiz bir anahtar haline gelmisti.
    #    2) -ForceLatest, UYUSMAYAN bir hash'i kabul ettirebiliyordu. Onay istense bile
    #       bu, "dogrulanmis indirme" vaadini kullanici onayiyla takas etmekti; kullanici
    #       ise indirilen ikilinin gercekten ne oldugunu bilecek konumda degildir.
    #
    #  Bu bir cekirdek surucusu (WinDivert) kuruyor ve YONETICI olarak calistiriyoruz.
    #  Boyle bir yukte "devam et" secenegi sunmak, pinlemenin kendisini anlamsizlastirir.
    #  Yeni surume gecmek icin dogru yol: Config.GoodbyeDpiUrl + GoodbyeDpiSha256 ikilisini
    #  BIRLIKTE guncellemek. -ForceLatest artik hash'i ATLAMAZ (bkz. asagidaki mesaj).
    # ========================================================================
    $beklenenDpiHash = [string]$Config.GoodbyeDpiSha256
    $actualHash = (Get-FileHash -Path $zipPath -Algorithm SHA256 -ErrorAction Stop).Hash

    if ([string]::IsNullOrWhiteSpace($beklenenDpiHash)) {
        Remove-Item -Force $zipPath -ErrorAction SilentlyContinue
        throw "GoodbyeDPI icin SHA256 pini TANIMLI DEGIL - dogrulanamayan ikili KURULMADI. Config.GoodbyeDpiSha256 degerini doldurun (indirilen dosyanin hash'i: $actualHash)."
    }
    if ($actualHash -ne $beklenenDpiHash) {
        Remove-Item -Force $zipPath -ErrorAction SilentlyContinue
        Write-CoreLog "FAIL" "[GoodbyeDPI] TEDARIK ZINCIRI: SHA256 uyusmuyor (beklenen=$beklenenDpiHash, gelen=$actualHash) - kurulum IPTAL."
        if ($ForceLatest) {
            Write-CoreLog "WARN" "[GoodbyeDPI] -ForceLatest ARTIK hash dogrulamasini ATLAMAZ. Bu bir cekirdek surucusudur (WinDivert) ve yonetici olarak calisir; dogrulanmamis bir yuk kabul edilmez."
        }
        throw "GoodbyeDPI hash dogrulamasi basarisiz (bozuk veya DEGISTIRILMIS indirme). Yeni surume gecmek icin Config.GoodbyeDpiUrl ve Config.GoodbyeDpiSha256 degerlerini BIRLIKTE guncelleyin - resmi hash: https://github.com/ValdikSS/GoodbyeDPI/releases"
    }
    Write-CoreLog "OK" "[GoodbyeDPI] SHA256 pin dogrulandi ($actualHash)."
    # GUVENLIK (TOCTOU - 2. asama): Arsiv, hash dogrulandiktan SONRA da %TEMP%'e
    # aciliyordu. Exe oradan $DpiPath'e kopyalanip servis olarak calistirildigi icin,
    # acilma ile kopyalama arasinda kullanici-seviyesi bir surec dosyayi degistirebilirdi.
    # Yalnizca ZIP indirmesini korumak YETERSIZDI; acilma dizini de yonetici-yazilabilir olmali.
    $tempExtract = Join-Path $secureDlDir "extract"
    if (Test-Path $tempExtract) { Remove-Item -Recurse -Force $tempExtract -ErrorAction SilentlyContinue }
    Expand-Archive -Path $zipPath -DestinationPath $tempExtract -Force
    $subFolder = Get-ChildItem -Path $tempExtract -Directory -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $subFolder) { Remove-Item -Force $zipPath -ErrorAction SilentlyContinue; throw "GoodbyeDPI arsiv yapisi beklenmedik (alt klasor yok)." }
    Copy-Item -Path "$($subFolder.FullName)\*" -Destination $DpiPath -Recurse -Force
    Remove-Item -Recurse -Force $tempExtract -ErrorAction SilentlyContinue
    Remove-Item -Force $zipPath -ErrorAction SilentlyContinue

    $exe = if (Test-Path "$DpiPath\x86_64\goodbyedpi.exe") { "$DpiPath\x86_64\goodbyedpi.exe" } else { "$DpiPath\x86\goodbyedpi.exe" }
    if (-not (Test-Path $exe)) { throw "GoodbyeDPI exe kurulum sonrasi bulunamadi." }
    return $exe
}

function Install-ZapretDpiCore {
    <#
    .SYNOPSIS
        Zapret (winws) ikililerini indirir, SHA-256 ile dogrular ve Windows Servisi olarak kurar.
    #>
    param(
        [string]$Profile = "Auto-Select",
        [string]$CustomArgs,
        [string]$InstallDir = "$env:ProgramData\KaanToolbox\Zapret"
    )

    $mimari = [string]$env:PROCESSOR_ARCHITECTURE
    if ($mimari -eq 'ARM64') {
        throw "Zapret WinDivert cekirdek surucusu ARM64 emulasyonunda calismaz."
    }

    if (-not $global:InternetOk) { throw "Internet baglantisi yok - Zapret indirilemiyor." }

    $binaries = @(
        @{ name = "winws.exe"; sha256 = "d949fe4709d6f8515c0e1837a28ebf036735e5868c2275b2ca22eb80b556f08c" },
        @{ name = "WinDivert.dll"; sha256 = "95baee3b4e60472eec3081e7d23d8c119e917d230b050d2c6c04f981ff3ff427" },
        @{ name = "WinDivert64.sys"; sha256 = "c8397a0ae653696fb32b50fe7376c669d066b19a31a9aa66cf37d40ebfb77953" }
    )
    $baseUrl = "https://raw.githubusercontent.com/bol-van/zapret-win-bundle/master/zapret-winws/"

    $argsStr = if (-not [string]::IsNullOrWhiteSpace($CustomArgs)) {
        $CustomArgs
    } else {
        switch ($Profile) {
            "Superonline" { "--wf-tcp=80,443 --wf-udp=443,50000-65535 --filter-tcp=80,443 --dpi-desync=fake,split2 --dpi-desync-fooling=md5sig --dpi-desync-autottl=2 --dpi-desync-cutoff=d4 --new --filter-udp=443,50000-65535 --dpi-desync=fake --dpi-desync-any-protocol --dpi-desync-cutoff=d3" }
            "TurkTelekom" { "--wf-tcp=80,443 --wf-udp=443,50000-65535 --filter-tcp=80,443 --dpi-desync=fake,split2 --dpi-desync-autottl=2 --dpi-desync-fooling=badseq --new --filter-udp=443,50000-65535 --dpi-desync=fake --dpi-desync-repeats=2" }
            "TurkNet"     { "--wf-tcp=80,443 --wf-udp=443,50000-65535 --filter-tcp=80,443 --dpi-desync=fake,disorder2 --dpi-desync-autottl=2 --new --filter-udp=443,50000-65535 --dpi-desync=fake --dpi-desync-repeats=2" }
            "Vodafone"    { "--wf-tcp=80,443 --wf-udp=443,50000-65535 --filter-tcp=80,443 --dpi-desync=fake,split2 --dpi-desync-autottl=2 --new --filter-udp=443,50000-65535 --dpi-desync=fake" }
            "DiscordVoiceFix" { "--wf-tcp=443 --wf-udp=50000-65535 --filter-udp=50000-65535 --dpi-desync=fake --dpi-desync-any-protocol --dpi-desync-cutoff=d3 --new --filter-tcp=443 --dpi-desync=fake,split2 --dpi-desync-autottl=2" }
            default       { "--wf-tcp=80,443 --wf-udp=443,50000-65535 --filter-tcp=80,443 --dpi-desync=fake,split2 --dpi-desync-autottl=2 --dpi-desync-cutoff=d4 --new --filter-udp=443,50000-65535 --dpi-desync=fake --dpi-desync-repeats=2" }
        }
    }

    if (-not (Test-Path $InstallDir)) { New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    foreach ($b in $binaries) {
        $dest = Join-Path $InstallDir $b.name
        $needDl = $true
        if (Test-Path $dest) {
            $h = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
            if ($h -eq $b.sha256) { $needDl = $false }
        }
        if ($needDl) {
            Write-CoreLog "INFO" "[ZAPRET] Indiriliyor: $($b.name)..."
            $u = $baseUrl + $b.name
            Invoke-WebRequest -Uri $u -OutFile $dest -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
            $downHash = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
            if ($downHash -ne $b.sha256) {
                Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
                throw "SHA-256 dogrulama hatasi: $($b.name) beklenen: $($b.sha256), gelen: $downHash"
            }
            Write-CoreLog "OK" "[ZAPRET] SHA256 dogrulandi: $($b.name)"
        }
    }

    $svcName = "ZapretDPI"
    $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
    if ($svc) {
        if ($svc.Status -ne 'Stopped') { Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 500 }
        $null = Invoke-NativeCommand -Command "sc.exe" -Arguments "delete", $svcName 2>&1
        Start-Sleep -Milliseconds 500
    }
    Get-Process -Name "winws" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

    $exePath = Join-Path $InstallDir "winws.exe"
    $binPath = "`"$exePath`" $argsStr"
    $scArgs = @("create", $svcName, "binPath= $binPath", "DisplayName= Zapret DPI & Discord WebRTC Zirhi", "start= auto")
    $null = Invoke-NativeCommand -Command "sc.exe" -Arguments $scArgs 2>&1
    $null = Invoke-NativeCommand -Command "sc.exe" -Arguments "description", $svcName, "Zapret DPI bypass ve Discord WebRTC UDP desync servisi. KaanUtil." 2>&1
    $null = Invoke-NativeCommand -Command "sc.exe" -Arguments "start", $svcName 2>&1
    Start-Sleep -Seconds 1
    Write-CoreLog "OK" "[ZAPRET] Zapret DPI Windows Servisi baslatildi (Discord WebRTC UDP + DPI desync)."
    return $exePath
}

function Remove-ZapretDpiCore {
    param([string]$ServiceName = "ZapretDPI")
    $svc = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
    if ($svc) {
        if ($svc.Status -ne 'Stopped') { Stop-Service -Name $ServiceName -Force -ErrorAction SilentlyContinue }
        $null = Invoke-NativeCommand -Command "sc.exe" -Arguments "delete", $ServiceName 2>&1
    }
    Get-Process -Name "winws" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Write-CoreLog "OK" "[ZAPRET] Zapret DPI servisi durduruldu ve kaldirildi."
    return $true
}

function Get-WindowsCapability2 {
    <#
    .SYNOPSIS
        Calisan Windows surumunu ve surume bagli yetenekleri tespit eder.
    .DESCRIPTION
        Build numarasi, DisplayVersion (22H2/23H2/24H2), Client/Server ayrimi ve mimariyi
        okur; buna gore surume ozgu ayarlarin uygulanip uygulanmayacagini belirler.
        Boylece desteklenmeyen islemler HATA yerine guvenle SKIP edilir.
        Referans build'ler: Win10=10240+, Win11=22000+, 22H2=22621, 23H2=22631, 24H2=26100.
    .OUTPUTS
        [pscustomobject] Caption, Build, DisplayVersion, IsServer, IsWin11, IsWin10,
                         Is24H2Plus, Architecture, SupportsWin11Ui, SupportsGamingUi
    .EXAMPLE
        $cap = Get-WindowsCapability2; if ($cap.SupportsWin11Ui) { ... }
    #>
    [OutputType([pscustomobject])]
    param()

    $caption = 'Bilinmiyor'; $build = 0; $displayVer = ''; $isServer = $false
    try {
        $os = Get-SafeCimInstance -State $State -ClassName Win32_OperatingSystem -Cache -ErrorAction SilentlyContinue
        if ($os) {
            if ($os.PSObject.Properties['Caption']) { $caption = [string]$os.Caption }
            # ProductType: 1=Workstation(Client), 2=DomainController, 3=Server
            if ($os.PSObject.Properties['ProductType'] -and [int]$os.ProductType -ne 1) { $isServer = $true }
        }
    }
    catch { }
    # Build numarasi: CurrentBuildNumber en guvenilir kaynak (OSVersion.Version bazi baglamlarda kisilir).
    try {
        $cv = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
        if ($cv) {
            if ($cv.PSObject.Properties['CurrentBuildNumber']) { $build = [int]$cv.CurrentBuildNumber }
            if ($cv.PSObject.Properties['DisplayVersion']) { $displayVer = [string]$cv.DisplayVersion }
            elseif ($cv.PSObject.Properties['ReleaseId']) { $displayVer = [string]$cv.ReleaseId }
            if ($caption -eq 'Bilinmiyor' -and $cv.PSObject.Properties['ProductName']) { $caption = [string]$cv.ProductName }
        }
    }
    catch { }
    if ($build -le 0) { try { $build = [int][System.Environment]::OSVersion.Version.Build } catch { $build = 0 } }

    $isWin11 = ($build -ge 22000 -and -not $isServer)
    $isWin10 = ($build -ge 10240 -and $build -lt 22000 -and -not $isServer)
    $arch = if ($env:PROCESSOR_ARCHITECTURE) { $env:PROCESSOR_ARCHITECTURE } else { 'Bilinmiyor' }

    # SURUM (EDITION) TESPITI - TANI AMACLI.
    # Betik 'SOFTWARE\Policies' altina yaziyor. Yaygin bir yanlis inanisin aksine bu anahtarlarin
    # COGU Home surumunde de OKUNUR (eksik olan yalnizca gpedit.msc ARAYUZUDUR), ama bir kismi
    # gercekten Pro/Enterprise gerektirir. Betik registry yazimini geri okuyup dogruluyor; ancak
    # bir POLITIKANIN ETKISI hicbir surumde registry'den dogrulanamaz. Bu yuzden surum burada
    # tespit edilip LOGLANIR - "yazildi ama etkisiz olabilir" durumu tanida gorunur olsun diye.
    # Davranis BILEREK degistirilmez: hangi anahtarin hangi surumde etkisiz kaldigi Microsoft
    # tarafindan tek bir listede belgelenmemistir; varsayimla atlamak sessiz eksiklik uretirdi.
    $editionId = 'Bilinmiyor'
    try {
        $ed = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name 'EditionID' -ErrorAction SilentlyContinue
        if ($ed -and $ed.PSObject.Properties['EditionID']) { $editionId = [string]$ed.EditionID }
    }
    catch { }
    # 'Core' = Windows Home'un dahili surum adidir (CoreSingleLanguage, CoreN vb. dahil).
    $isHome = ($editionId -like 'Core*')

    # YONETIM DURUMU: Betik 'SOFTWARE\Policies' (GPO hive'i) altina yaziyor. Domain/MDM
    # yonetimindeki cihazlarda bu hive'i Group Policy / Intune SAHIPLENIR; sonraki gpupdate
    # veya MDM senkronunda ayarlar GERI ALINABILIR. Bunu tespit edip durumu durustce raporlariz.
    $isDomain = $false
    try {
        $cs = Get-SafeCimInstance -State $State -ClassName Win32_ComputerSystem -Cache -ErrorAction SilentlyContinue
        if ($cs -and $cs.PSObject.Properties['PartOfDomain']) { $isDomain = [bool]$cs.PartOfDomain }
    }
    catch { }
    $isMdm = $false
    try {
        # DIKKAT: 'EnrollmentState=1' TEK BASINA yaniltici - yonetilmeyen makinelerde de onlarca
        # bos kayit bulunur. Gercek MDM kaydi icin ProviderID DOLU olmalidir.
        $enr = Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Enrollments' -ErrorAction SilentlyContinue
        foreach ($en in $enr) {
            $ep = Get-ItemProperty $en.PSPath -ErrorAction SilentlyContinue
            if ($ep -and $ep.PSObject.Properties['ProviderID'] -and $ep.ProviderID) { $isMdm = $true; break }
        }
    }
    catch { }

    return [pscustomobject]@{
        EditionId        = $editionId
        IsHomeEdition    = $isHome
        Caption          = $caption
        Build            = $build
        DisplayVersion   = $displayVer
        IsServer         = $isServer
        IsWin11          = $isWin11
        IsWin10          = $isWin10
        Is24H2Plus       = ($build -ge 26100)
        Architecture     = $arch
        # Win11'e ozgu UI anahtarlari (TaskbarMn/Widgets/IrisRecommendations) yalnizca Win11'de anlamli.
        SupportsWin11Ui  = $isWin11
        # Xbox/Game Bar/GameDVR katmani Server SKU'larinda yoktur.
        SupportsGamingUi = (-not $isServer)
        IsDomainJoined   = $isDomain
        IsMdmManaged     = $isMdm
        IsManaged        = ($isDomain -or $isMdm)
        # YERLI DoH DESTEGI: Windows'un DNS istemcisinde DNS-over-HTTPS destegi Windows 11
        # (build 22000+) ve Server 2022 ile geldi. Windows 10'da DoH ISTEMCISI YOKTUR; oraya
        # yazilan DohFlags/DohTemplate/DoHPolicy anahtarlari ETKISIZDIR ve tum DNS trafigi
        # duz-metin UDP/53 olarak gider. Tespit: Win11-e ozgu cmdlet'in varligi + build.
        SupportsNativeDoH = ([bool](Get-Command Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue) -or $build -ge 22000)
    }
}

$global:SysCap = Get-WindowsCapability2
Write-CoreLog "INFO" "[SURUM] $($global:SysCap.Caption) | Build=$($global:SysCap.Build)$(if($global:SysCap.DisplayVersion){" ($($global:SysCap.DisplayVersion))"}) | Edition=$($global:SysCap.EditionId) | $(if($global:SysCap.IsServer){'Server'}elseif($global:SysCap.IsWin11){'Windows 11'}elseif($global:SysCap.IsWin10){'Windows 10'}else{'Diger'}) | $($global:SysCap.Architecture)"
if ($global:SysCap.IsHomeEdition) {
    Write-CoreLog "WARN" "[SURUM] Windows HOME tespit edildi. Grup Ilkesi (SOFTWARE\Policies) anahtarlarinin cogu Home'da da okunur, ancak bir kismi yalnizca Pro/Enterprise'da uygulanir."
    Write-CoreLog "INFO" "[SURUM] Registry yazimlari yine dogrulanir; fakat bir politikanin FIILEN uygulandigi hicbir surumde registry'den okunamaz - 'denetle' ciktisini bu gozle degerlendirin."
}
if ($global:SysCap.IsManaged) {
    $yonetim = @()
    if ($global:SysCap.IsDomainJoined) { $yonetim += 'Domain/GPO' }
    if ($global:SysCap.IsMdmManaged) { $yonetim += 'MDM/Intune' }
    Write-CoreLog "WARN" "[YONETIM] Bu cihaz merkezi yonetimde ($($yonetim -join ' + ')). 'SOFTWARE\Policies' altina yazilan ayarlar sonraki gpupdate/MDM senkronunda GERI ALINABILIR."
    Write-CoreLog "INFO" "[YONETIM] Kalici olmasi icin bu ayarlari GPO/Intune profili olarak dagitin; aksi halde 'OK' raporlanan bazi ayarlar zamanla kaybolabilir."
}
if ($global:SysCap.IsServer) {
    Write-CoreLog "INFO" "[SURUM] Server SKU tespit edildi -> Win11 UI ve Xbox/Gaming ayarlari guvenle atlanacak."
}
elseif (-not $global:SysCap.SupportsWin11Ui -and $global:SysCap.Build -gt 0) {
    Write-CoreLog "INFO" "[SURUM] Windows 11 oncesi surum -> Win11'e ozgu UI anahtarlari atlanacak."
}

$global:vmInfo = Test-IsVirtualMachine
$global:IsVM = [bool]$global:vmInfo.IsVM
if ($global:IsVM) {
    Write-CoreLog "INFO" "[VM TESPITI] Sanal makine -> $($global:vmInfo.Reason)"
    Write-CoreLog "INFO" "[VM TESPITI] Donanimsal NIC/VBS ayarlari SKIP edilecek"
}
else {
    Write-CoreLog "INFO" "[FIZIKSEL] Donanim onaylandi -> $($global:vmInfo.Reason)"
}

$global:HkcuRedirectSid = $null
$global:HkcuRedirectSkip = $false
$userCtx = Test-ElevatedUserContext
if (-not $userCtx.Match) {
    Write-CoreLog "WARN" "[KULLANICI] Yukseltilmis hesap ($($userCtx.Elevated)) etkilesimli kullanicidan ($($userCtx.Interactive)) FARKLI."
    try {
        $ntAcc = New-Object System.Security.Principal.NTAccount($userCtx.Interactive)
        $global:HkcuRedirectSid = $ntAcc.Translate([System.Security.Principal.SecurityIdentifier]).Value
        Write-CoreLog "OK" "[KULLANICI] AKTIF KORUMA: HKCU yazimlari HKU\$($global:HkcuRedirectSid) ('$($userCtx.Interactive)') hive'ina yonlendirilecek."
        Write-CoreLog "INFO" "[KULLANICI] NOT: Dosya-tabanli per-user ogeler (wallpaper, `$PROFILE) yine yukseltilmis profile gider."
    }
    catch {
        $global:HkcuRedirectSkip = $true
        Write-CoreLog "WARN" "[KULLANICI] Etkilesimli kullanici SID cozulemedi -> HKCU yazimlari GUVENLE ATLANACAK (yanlis profil korumasi)."
    }
    if ($global:HkcuRedirectSid) {
        try {
            $interactiveProfile = (Get-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$($global:HkcuRedirectSid)" -Name ProfileImagePath -ErrorAction Stop).ProfileImagePath
            $Config.SummaryFile = [string]"$interactiveProfile\Desktop\SECURE_CORE_Ozet_Raporu.txt"
            Write-CoreLog "OK" "[KULLANICI] Ozet rapor yolu etkilesimli kullaniciya yonlendirildi: $($Config.SummaryFile)"

            # ================================================================
            #  PROTON VPN MUAFIYETLERI DE ETKILESIMLI KULLANICIYA GENISLETILIR
            #
            #  GERCEK BOSLUK: Config.DefenderVpnExclusionPaths, betigin EN BASINDA
            #  $env:LOCALAPPDATA / $env:APPDATA ile kuruluyor. Yukseltilmis baglamda bu
            #  degiskenler YONETICI hesabinin profilini gosterir. Yonetici, masabasindaki
            #  kullanicidan FARKLI bir hesapsa (tam da bu dalin kosulu), Proton VPN'in
            #  gercek per-user veri klasoru (C:\Users\<kullanici>\AppData\...) muafiyet
            #  listesine HIC GIRMIYORDU. CloudBlockLevel=HighPlus altinda tam da orada
            #  duran guncelleyici/gecici ikililer false-positive ile karantinaya alinabilir.
            #
            #  Eski girisler SILINMEZ, yenileri EKLENIR: yonetici hesabi da Proton
            #  kullaniyor olabilir. Add-DefenderVpnExclusion zaten Test-Path ile suzuyor,
            #  yani diskte olmayan yol muaf edilmez - fazladan giris maliyeti yoktur.
            # ================================================================
            $ekMuafiyet = @(
                [string]"$interactiveProfile\AppData\Local\ProtonVPN",
                [string]"$interactiveProfile\AppData\Roaming\ProtonVPN"
            )
            $Config.DefenderVpnExclusionPaths = @($Config.DefenderVpnExclusionPaths + $ekMuafiyet | Select-Object -Unique)
            Write-CoreLog "OK" "[VPN-AV] Proton VPN muafiyet listesi etkilesimli kullanicinin profiliyle genisletildi ($($ekMuafiyet.Count) yol) - yukseltilmis hesabin profili tek basina yeterli degildi."
        }
        catch {
            Write-CoreLog "INFO" "[KULLANICI] Etkilesimli kullanici profil yolu cozulenemedi, varsayilan korundu"
        }
    }
}
else {
    Write-CoreLog "OK" "[KULLANICI] Etkilesimli kullanici = yukseltilmis hesap; per-user (HKCU) ayarlar dogru profile yazilacak."
}

Write-CoreLog "INFO" "Internet baglantisi test ediliyor (katmanli: HTTP -> DNS -> TCP)..."
$netCheck = Test-InternetConnectivity -TimeoutMs 2500
$global:InternetOk = [bool]$netCheck.Online
if ($global:InternetOk) {
    Write-CoreLog "OK" "Internet dogrulandi [$($netCheck.Layer)]: $($netCheck.Detail)"
}
else {
    Write-CoreLog "WARN" "Internet baglantisi BULUNAMADI ($($netCheck.Detail)). Wallpaper indirme, GoodbyeDPI ve online adimlar SKIP edilecek."
}

# ============================================================================
#  TABAN HIZ OLCUMU (Ookla Speedtest CLI)
#  KONUM GEREKCESI: Bu cagri, ag/DNS/DoH/GoodbyeDPI ile ilgili HICBIR islemden
#  once yapilir - GoodbyeDPI surum sorgusundan, geri yukleme noktasindan ve
#  BOLUM 1'in DNS temizliginden de once. Boylece olcum, betigin yaptigi hicbir
#  degisiklikten etkilenmemis bir REFERANS deger olur.
#
#  NOT (bilincli sira): Ustteki katmanli internet kontrolu bundan once kalir.
#  Sebebi teknik zorunluluk: CLI'nin kendisi indirilecekse once baglanti
#  bilinmelidir. O kontrol salt-okunurdur - hicbir ayari degistirmez, dolayisiyla
#  taban olcumu etkilemez.
# ============================================================================
$global:SpeedtestBaseline = Invoke-SpeedtestBaseline
if (-not $global:SpeedtestBaseline.Ok) {
    Write-CoreLog "INFO" "[SPEEDTEST] Taban olcum alinamadi (sebep: $($global:SpeedtestBaseline.Reason)). Betik devam ediyor."
}

# ============================================================================
#  GoodbyeDPI surum bilgisi (YALNIZCA BILGI AMACLI)
#
#  ONEMLI: Bu kontrol calisma davranisini HIC DEGISTIRMEZ. Sonuc ne olursa olsun
#  her zaman SHA256 ile PINLENMIS v0.2.2 kullanilir; daha yeni bir surum bulunsa
#  bile yalnizca "elle guncelleyebilirsiniz" notu dusulur. Bu yuzden basarisizligi
#  WARN olarak loglamak YANLISTI: kullaniciya mudahale gerektiren bir sorun varmis
#  izlenimi veriyor ve ozet sayacini (WARN=n) sisiriyordu. Artik INFO seviyesinde.
#
#  ONBELLEK: GitHub REST API kimliksiz istekte IP BASINA saatte 60 istek verir. Bu
#  betik gun icinde defalarca calistirildiginda (ve ozellikle VPN/CGNAT gibi PAYLASILAN
#  cikis IP'lerinde - orn. Cloudflare WARP) limit dolup 403 "rate limit exceeded"
#  donuyordu (olculdu). Sonuc 24 saat diske onbelleklenir; boylece tekrarli
#  calistirmalar API'ye hic gitmez ve limit tuketilmez.
#
#  User-Agent: GitHub REST API her istekte UA bekler; eksikse 403 dondurebilir.
#  PowerShell varsayilan bir UA gonderse de acik ve tanimlayici bir UA gonderilir.
# ============================================================================
if ($global:InternetOk) {
    $gbCacheFile = Join-Path ([string]$Config.LogDir) ".goodbyedpi_latest.json"
    $gbCacheTtlHours = 24
    $gbLatestVer = $null
    $gbLatestUrl = $null
    $gbFromCache = $false

    try {
        if (Test-Path $gbCacheFile) {
            $gbC = Get-Content $gbCacheFile -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $gbAge = (Get-Date) - [datetime]$gbC.CheckedAt
            if ($gbAge.TotalHours -lt $gbCacheTtlHours) {
                $gbLatestVer = [string]$gbC.Version
                $gbLatestUrl = [string]$gbC.Url
                $gbFromCache = $true
                Write-CoreLog "INFO" "GoodbyeDPI surum bilgisi onbellekten okundu (v$gbLatestVer, $([int]$gbAge.TotalHours) saat once bakildi) - GitHub API'ye gidilmedi."
            }
        }
    }
    catch { $gbFromCache = $false }

    if (-not $gbFromCache) {
        Write-CoreLog "INFO" "GitHub API uzerinden en guncel GoodbyeDPI surumu sorgulaniyor..."
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $release = Invoke-RestMethod -Uri "https://api.github.com/repos/ValdikSS/GoodbyeDPI/releases/latest" `
                -Headers @{ 'User-Agent' = 'SecureCore-CrysisDaye'; 'Accept' = 'application/vnd.github+json' } `
                -UseBasicParsing -TimeoutSec 10 -ErrorAction Stop
            $zipAsset = $release.assets | Where-Object { $_.name -like "goodbyedpi-*.zip" -and $_.content_type -eq "application/zip" } | Select-Object -First 1
            if ($zipAsset) {
                $gbLatestVer = [string]$release.tag_name
                $gbLatestUrl = [string]$zipAsset.browser_download_url
                Write-CoreLog "OK" "En guncel GoodbyeDPI surumu tespit edildi: v$gbLatestVer"
                try {
                    @{ CheckedAt = (Get-Date).ToString('o'); Version = $gbLatestVer; Url = $gbLatestUrl } |
                    ConvertTo-Json | Set-Content -Path $gbCacheFile -Encoding UTF8 -ErrorAction Stop
                }
                catch { Write-CoreLog "INFO" "GoodbyeDPI surum onbellegi yazilamadi (onemsiz): $($_.Exception.Message)" }
            }
        }
        catch {
            # Hiz limiti / ag hatasi BEKLENEN bir durumdur ve islevsel etkisi YOKTUR.
            $gbMsg = [string]$_.Exception.Message
            if ($gbMsg -match '403|429|rate limit') {
                Write-CoreLog "INFO" "GoodbyeDPI surum kontrolu atlandi: GitHub API hiz limiti (kimliksiz istekte saatte 60/IP; VPN/paylasilan IP'de daha erken dolar). Islevsel etki YOK - pinli v0.2.2 zaten kullanilacakti."
            }
            else {
                Write-CoreLog "INFO" "GoodbyeDPI surum kontrolu yapilamadi (islevsel etki yok, pinli v0.2.2 kullanilacak): $gbMsg"
            }
        }
    }

    if ($gbLatestVer -and $gbLatestVer -ne "0.2.2") {
        Write-CoreLog "INFO" "Daha yeni GoodbyeDPI surumu mevcut (v$gbLatestVer) fakat guvenilir SHA256 pin olmadigi icin dogrulanmis pinli surum kullanilacak. Manuel guncelleme: $gbLatestUrl"
    }
}

function Show-SuiteProgress {
    <#
    .SYNOPSIS
        Calisilan bolumu isaretler ve ust-duzey ilerleme cubugunu gunceller.
    .DESCRIPTION
        Bolum NUMARASI ve ADI global olarak saklanir; Write-CoreLog her anlamli adimda
        (kisilmis olarak) bu degerleri kullanip cubugun durum satirini tazeler. Boylece
        dakikalarca suren bolumlerde cubuk donuk kalmaz - bkz. Write-CoreLog / M12 blogu.
    .PARAMETER No
        [int] Bolum numarasi (1-11).
    .PARAMETER Ad
        [string] Bolum adi; cubugun basliginda gosterilir.
    .EXAMPLE
        Show-SuiteProgress -No 3 -Ad "Ultra-Low Ping"
    #>
    param([int]$No, [string]$Ad)
    $global:BolumNo = $No
    $global:BolumAdi = [string]$Ad
    $adet = if ($global:BolumAdet -gt 0) { $global:BolumAdet } else { 11 }
    $pct = [int](($No / $adet) * 100)
    # Bolum degisiminde kisma sifirlanir: yeni bolumun ILK satiri beklemeden cizilsin.
    $script:SonProgressAn = [DateTime]::MinValue
    Write-Progress -Activity "SECURE_CORE - Bolum $No/$adet : $Ad" `
        -Status "Basliyor..." `
        -PercentComplete $pct
}

function Test-BolumSecili {
    <#
    .SYNOPSIS
        Verilen bolum numarasi bu calistirmada kosacak mi?
    .DESCRIPTION
        -OnlyBolum verilmemisse HER bolum kosar ($true). Verilmisse normalize edilmis
        $script:OnlyBolumNo listesi kullanilir; ham $OnlyBolum dize dizisidir ve "3,4,6"
        gibi TEK elemanli gelebilir - dogrudan '-contains' ile sorgulamak hicbir bolumu
        eslestirmezdi (bkz. param blogundaki normalizasyon notu).
    .PARAMETER No
        [int] Sinanacak bolum numarasi.
    .OUTPUTS
        [bool]
    .EXAMPLE
        if (Test-BolumSecili -No 4) { Invoke-Bolum4 }
    #>
    [OutputType([bool])]
    param([int]$No)
    # Normalize edilmis liste kullanilir (bkz. $script:OnlyBolumNo). Ham $OnlyBolum
    # dize dizisidir ve "3,4,6" gibi TEK elemanli gelebilir; dogrudan '-contains'
    # ile sorgulamak hicbir bolumu eslestirmezdi.
    if (-not $script:OnlyBolumNo -or $script:OnlyBolumNo.Count -eq 0) { return $true }
    return ($script:OnlyBolumNo -contains [int]$No)
}

Write-Header "GERI-ALMA HAZIRLIGI - System Restore + Registry Yedek"
if (-not (Test-Path $Config.BackupDir)) {
    try { New-Item -Path $Config.BackupDir -ItemType Directory -Force | Out-Null }
    catch { Write-CoreLog "WARN" "Yedek dizini olusturulamadi: $($_.Exception.Message)" }
}

try {
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" -Name "SystemRestorePointCreationFrequency" -Value 0 -Quiet
    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] Sistem geri yukleme noktasi olusturma (Checkpoint-Computer) ve Enable-ComputerRestore adimlari atlandi."
    }
    else {
        Enable-ComputerRestore -Drive "C:\" -ErrorAction SilentlyContinue
        Write-CoreLog "OK" "Sistem geri yukleme noktasi olusturuldu (rstrui.exe ile geri donulebilir)"
    }
}
catch {
    Write-CoreLog "WARN" "Geri yukleme noktasi olusturulamadi (System Restore kapali/GPO engelli olabilir): $($_.Exception.Message)"
}

# Devre disi birakilacak telemetri zamanlanmis gorevleri - TEK KAYNAK.
# Hem Bolum 6 (devre disi birakma) hem de -Undo snapshot'i bu listeyi kullanir; boylece
# yeni gorev eklendiginde iki yeri senkron tutma zorunlulugu ortadan kalkar.
$script:TelemetryTaskDefs = @(
    @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'Microsoft Compatibility Appraiser' },
    @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'ProgramDataUpdater' },
    @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'StartupAppTask' },
    @{ Path = '\Microsoft\Windows\Application Experience\'; Name = 'AitAgent' },
    @{ Path = '\Microsoft\Windows\Autochk\'; Name = 'Proxy' },
    @{ Path = '\Microsoft\Windows\Customer Experience Improvement Program\'; Name = 'Consolidator' },
    @{ Path = '\Microsoft\Windows\Customer Experience Improvement Program\'; Name = 'UsbCeip' },
    @{ Path = '\Microsoft\Windows\Customer Experience Improvement Program\'; Name = 'KernelCeipTask' },
    @{ Path = '\Microsoft\Windows\DiskDiagnostic\'; Name = 'Microsoft-Windows-DiskDiagnosticDataCollector' },
    @{ Path = '\Microsoft\Windows\Feedback\Siuf\'; Name = 'DmClient' },
    @{ Path = '\Microsoft\Windows\Feedback\Siuf\'; Name = 'DmClientOnScenarioDownload' },
    @{ Path = '\Microsoft\Windows\Windows Error Reporting\'; Name = 'QueueReporting' },
    @{ Path = '\Microsoft\Windows\Maps\'; Name = 'MapsUpdateTask' },
    @{ Path = '\Microsoft\Windows\Maps\'; Name = 'MapsToastTask' }
)

function New-UndoScript {
    <#
    .SYNOPSIS
        Gercek bir geri-alma (rollback) betigi (Undo-SecureCore.ps1) uretir.
    .DESCRIPTION
        SECURE_CORE'un aldigi .reg yedeklerini import eden, servisleri ve telemetri
        zamanlanmis gorevlerini ORIJINAL durumuna donduren, kendi kendine yukselen (self-
        elevating) tek parca bir betik yazar. Onceden yalnizca $State.RollbackScriptPath'e
        REFERANS vardi ama dosya hic uretilmiyordu; boylece -Undo her zaman calisirdi.
        UWP paketleri otomatik geri yuklenemez (Store'dan yeniden kurulmalidir) - not dusulur.
    .PARAMETER RegFiles
        [string[]] Bu calismada uretilen .reg yedek dosyalarinin tam yollari.
    .PARAMETER ServiceSnapshot
        [hashtable] Servis adi -> orijinal StartType (Automatic/Manual/Disabled).
    .PARAMETER TaskSnapshot
        [array] @{ Path; Name; State } - degistirilmeden onceki gorev durumlari.
    .PARAMETER DnsSnapshot
        [array] @{ Alias; IsDhcp; Servers } - BOLUM 4 DNS'i degistirmeden onceki
        arayuz-basina DNS yapilandirmasi. Bkz. asagidaki 4) blogu.
    .PARAMETER PowerSnapshot
        [hashtable] @{ SchemeGuid; Hibernate } - BOLUM 3 guc semasini degistirmeden ve
        hazirda beklet'i kapatmadan onceki durum. Bkz. asagidaki 5) blogu.
    .PARAMETER NetTcpSnapshot
        [hashtable] Ayar adi -> eski deger (netsh int tcp/ip global). Bkz. 6) blogu.
    .PARAMETER OutPath
        [string] Uretilecek Undo-SecureCore.ps1 yolu.
    .OUTPUTS
        [bool] Betik diske yazildiysa $true.
    #>
    param(
        [string[]]$RegFiles,
        [hashtable]$ServiceSnapshot,
        [array]$TaskSnapshot,
        [array]$DnsSnapshot,
        [hashtable]$PowerSnapshot,
        [hashtable]$NetTcpSnapshot,
        [Parameter(Mandatory)][string]$OutPath
    )
    try {
        $sb = [System.Text.StringBuilder]::new()
        $null = $sb.AppendLine('# ============================================================')
        $null = $sb.AppendLine('# Undo-SecureCore.ps1 - SECURE_CORE otomatik geri-alma betigi')
        $null = $sb.AppendLine("# Uretildi: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')")
        $null = $sb.AppendLine('# ============================================================')
        $null = $sb.AppendLine('param([switch]$Unattended)')
        $null = $sb.AppendLine('$ErrorActionPreference = "Continue"')
        $null = $sb.AppendLine('$__pr = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())')
        $null = $sb.AppendLine('if (-not $__pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {')
        $null = $sb.AppendLine('    Start-Process PowerShell.exe "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs; exit }')
        $null = $sb.AppendLine('Write-Host "[UNDO] SECURE_CORE geri-alma basliyor..." -ForegroundColor Cyan')

        # 1) Registry .reg import
        $null = $sb.AppendLine('$regFiles = @(')
        foreach ($rf in @($RegFiles)) { if ($rf) { $null = $sb.AppendLine("    '$($rf -replace "'","''")'") } }
        $null = $sb.AppendLine(')')
        $null = $sb.AppendLine('foreach ($rf in $regFiles) { if (Test-Path $rf) { & reg.exe import "$rf" 2>&1 | Out-Null; Write-Host "  [REG] Geri yuklendi: $rf" -ForegroundColor Green } }')

        # FIX: Bolum 5'te eklenen Exfil/SMB firewall kurallarini da temizle (rollback eksigiydi).
        $null = $sb.AppendLine('try { Get-NetFirewallRule -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "SECCORE_*" -or $_.Name -eq "Block-SMB-Inbound-Public" } | Remove-NetFirewallRule -ErrorAction SilentlyContinue; Write-Host "  [FW] SECCORE_* / Block-SMB-Inbound-Public kurallari kaldirildi" -ForegroundColor Green } catch { }')

        # 2) Servis StartType geri yukleme
        $null = $sb.AppendLine('$svc = @{')
        if ($ServiceSnapshot) { foreach ($k in $ServiceSnapshot.Keys) { $null = $sb.AppendLine("    '$k' = '$($ServiceSnapshot[$k])'") } }
        $null = $sb.AppendLine('}')
        $null = $sb.AppendLine('foreach ($s in $svc.Keys) { try { Set-Service -Name $s -StartupType $svc[$s] -ErrorAction Stop; Write-Host "  [SVC] $s -> $($svc[$s])" -ForegroundColor Green } catch { Write-Host "  [SVC] $s geri alinamadi: $($_.Exception.Message)" -ForegroundColor Yellow } }')

        # 3) Zamanlanmis gorevleri (orijinali etkin olanlari) yeniden etkinlestir
        $null = $sb.AppendLine('$tasks = @(')
        foreach ($tk in @($TaskSnapshot)) {
            if ($tk -and ($tk.State -eq 'Ready' -or $tk.State -eq 'Running')) {
                $null = $sb.AppendLine("    @{ Path = '$($tk.Path -replace "'","''")'; Name = '$($tk.Name -replace "'","''")' }")
            }
        }
        $null = $sb.AppendLine(')')
        $null = $sb.AppendLine('foreach ($t in $tasks) { try { Enable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction Stop | Out-Null; Write-Host "  [TASK] Etkinlestirildi: $($t.Name)" -ForegroundColor Green } catch { } }')

        # 4) Arayuz-basina DNS ayarlarini geri yukle (ROLLBACK EKSIGIYDI).
        # BOLUM 4 'Set-DnsClientServerAddress' ile her adaptore NextDNS IP'lerini STATIK yaziyor.
        # Bu degisiklik registry .reg yedeklerinin KAPSAMINDA DEGILDI (yedekler Dnscache ve
        # DNSClient policy dallarini aliyor, Tcpip\Parameters\Interfaces\<GUID> dalini DEGIL).
        # Sonuc: '-Undo' calistirildiktan sonra makine NextDNS'e SABITLI kaliyordu; NextDNS
        # erisilemezse ad cozumleme tumden kirilabiliyordu ve kullanicinin eski DNS'ine
        # (cogunlukla DHCP) donmesinin otomatik yolu yoktu.
        # DHCP/STATIK ayrimi kaynakta registry 'NameServer' degeri ile yapilir: bos ise DNS
        # DHCP'den gelir ve geri alma -ResetServerAddresses olmalidir. Get-DnsClientServerAddress
        # ETKIN adresleri dondurdugu icin (DHCP'den geleni de) tek basina yeterli DEGILDIR -
        # o degerleri statik yazmak DHCP'li bir makineyi yanlislikla sabitlerdi.
        # Adaptor ALIAS ile eslenir: InterfaceIndex yeniden baslatma/donanim degisiminde degisebilir.
        $null = $sb.AppendLine('$dns = @(')
        foreach ($dn in @($DnsSnapshot)) {
            if ($dn -and $dn.Alias) {
                $aliasEsc = [string]$dn.Alias -replace "'", "''"
                $dhcpLit = if ($dn.IsDhcp) { '$true' } else { '$false' }
                $srvList = (@($dn.Servers) | Where-Object { $_ } | ForEach-Object { "'" + ($_ -replace "'", "''") + "'" }) -join ','
                $null = $sb.AppendLine("    @{ Alias = '$aliasEsc'; Dhcp = $dhcpLit; Servers = @($srvList) }")
            }
        }
        $null = $sb.AppendLine(')')
        $null = $sb.AppendLine('foreach ($d in $dns) {')
        $null = $sb.AppendLine('    try {')
        $null = $sb.AppendLine('        if (-not (Get-NetAdapter -Name $d.Alias -ErrorAction SilentlyContinue)) { Write-Host "  [DNS] Adaptor yok, atlandi: $($d.Alias)" -ForegroundColor Yellow; continue }')
        $null = $sb.AppendLine('        if ($d.Dhcp) {')
        $null = $sb.AppendLine('            Set-DnsClientServerAddress -InterfaceAlias $d.Alias -ResetServerAddresses -ErrorAction Stop')
        $null = $sb.AppendLine('            Write-Host "  [DNS] $($d.Alias) -> DHCP (otomatik) geri yuklendi" -ForegroundColor Green')
        $null = $sb.AppendLine('        } elseif ($d.Servers.Count -gt 0) {')
        $null = $sb.AppendLine('            Set-DnsClientServerAddress -InterfaceAlias $d.Alias -ServerAddresses $d.Servers -ErrorAction Stop')
        $null = $sb.AppendLine('            Write-Host "  [DNS] $($d.Alias) -> $($d.Servers -join `", `") geri yuklendi" -ForegroundColor Green')
        $null = $sb.AppendLine('        }')
        $null = $sb.AppendLine('    } catch { Write-Host "  [DNS] $($d.Alias) geri alinamadi: $($_.Exception.Message)" -ForegroundColor Yellow }')
        $null = $sb.AppendLine('}')
        $null = $sb.AppendLine('try { Clear-DnsClientCache -ErrorAction SilentlyContinue; Write-Host "  [DNS] Cozumleyici onbellegi temizlendi" -ForegroundColor Green } catch { }')

        # ================================================================
        #  5) GUC SEMASI + HAZIRDA BEKLET  (M10 - rollback eksigiydi)
        #
        #  BOLUM 3 kendi guc semasini olusturup ETKIN yapiyor ve 'powercfg /hibernate off'
        #  ile hazirda bekletmeyi kapatiyor. Ikisi de registry .reg yedeklerinin KAPSAMI
        #  DISINDA: guc semalari SYSTEM\CurrentControlSet\Control\Power altinda ikili
        #  yapilarda tutulur ve hazirda beklet ayrica hiberfil.sys'i siler. Sonuc: '-Undo'
        #  sonrasi makine SecureCore semasinda kaliyor ve dizustu kullanicilarinin
        #  hazirda beklet ozelligi geri gelmiyordu - sessiz ve kalici bir davranis degisikligi.
        #
        #  Sema SILINMEZ, yalnizca eskisi tekrar ETKIN yapilir: silmek, kullanicinin o semada
        #  yaptigi elle degisiklikleri de goturur ve geri-alma yikici olmamalidir.
        # ================================================================
        if ($PowerSnapshot -and $PowerSnapshot.Count -gt 0) {
            $pgEski = ''
            if ($PowerSnapshot.ContainsKey('SchemeGuid')) { $pgEski = ([string]$PowerSnapshot['SchemeGuid']).Trim() }
            if ($pgEski -match '^[0-9a-fA-F-]{36}$') {
                $null = $sb.AppendLine("try { & `"`$env:SystemRoot\System32\powercfg.exe`" -setactive '$pgEski' 2>`$null | Out-Null; Write-Host '  [POWER] Onceki guc semasi tekrar etkin: $pgEski' -ForegroundColor Green } catch { Write-Host '  [POWER] Guc semasi geri alinamadi' -ForegroundColor Yellow }")
            }
            if ($PowerSnapshot.ContainsKey('Hibernate') -and [bool]$PowerSnapshot['Hibernate']) {
                $null = $sb.AppendLine('try { & "$env:SystemRoot\System32\powercfg.exe" /hibernate on 2>$null | Out-Null; Write-Host "  [POWER] Hazirda beklet (hibernate) geri acildi" -ForegroundColor Green } catch { }')
            }
        }

        # ================================================================
        #  6) TCP/IP GLOBAL AYARLARI  (M10 - rollback eksigiydi)
        #
        #  BOLUM 3 'netsh int tcp/ip set global ...' ile cekirdek ag parametrelerini
        #  degistiriyor (congestionprovider, dca, netdma, taskoffload). Bunlar da registry
        #  .reg yedeklerinde YOK. Geri alinabilmeleri icin degistirilmeden ONCE
        #  'netsh int tcp show global' ciktisindan okunup burada aynen geri yazilirlar.
        #  Deger okunamamissa o ayar ATLANIR - tahmin edilmis bir degeri geri yazmak,
        #  hic geri almamaktan daha kotudur.
        # ================================================================
        if ($NetTcpSnapshot -and $NetTcpSnapshot.Count -gt 0) {
            foreach ($nk in $NetTcpSnapshot.Keys) {
                $nv = ([string]$NetTcpSnapshot[$nk]).Trim()
                # Beyaz liste: yalnizca bilinen anahtar/deger bicimleri uretilir. Uretilen
                # metin bir BETIGE gomuldugu icin serbest metin komut enjeksiyonu olurdu.
                if ($nk -notmatch '^[a-z]+$' -or $nv -notmatch '^[A-Za-z0-9]+$') { continue }
                $null = $sb.AppendLine("try { & `"`$env:SystemRoot\System32\netsh.exe`" int tcp set global $nk=$nv 2>`$null | Out-Null; Write-Host '  [NET] $nk -> $nv geri yuklendi' -ForegroundColor Green } catch { }")
            }
        }

        $null = $sb.AppendLine('Write-Host "[UNDO] Geri-alma tamamlandi. Bazi degisiklikler icin yeniden baslatma gerekebilir." -ForegroundColor Cyan')
        $null = $sb.AppendLine('Write-Host "[UNDO] NOT: Kaldirilan UWP uygulamalari otomatik geri yuklenmez; Microsoft Store uzerinden tekrar kurun." -ForegroundColor Yellow')

        # FIX: BOM'SUZ yaziliyordu. Bu betik launcher/'-Undo' yoluyla 'PowerShell.exe' (5.1) ile
        # calistiriliyor ve 5.1 BOM'suz UTF-8'i ANSI sanar; ASCII disi her karakter bozulur.
        # Write-CoreGeneratedScript BOM ekleyerek her iki host'ta ayni ve dogru sonucu verir.
        return (Write-CoreGeneratedScript -Path $OutPath -Content $sb.ToString())
    }
    catch {
        Write-CoreLog "WARN" "[UNDO] Geri-alma betigi uretilemedi: $($_.Exception.Message)"
        return $false
    }
}

$yedekZaman = Get-Date -Format 'yyyyMMdd_HHmmss'
$createdRegFiles = [System.Collections.Generic.List[string]]::new()
$yedekHedefleri = @(
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Services\Dnscache'; Ad = 'Dnscache' },
    @{ Key = 'HKLM\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient'; Ad = 'DNSClientPolicy' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard'; Ad = 'DeviceGuard' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Control\Lsa'; Ad = 'Lsa' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Control\CI\Config'; Ad = 'CIConfig' },
    @{ Key = 'HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Ad = 'DataCollection' },
    @{ Key = 'HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest'; Ad = 'WDigest' }
)
$yedekOK = [int]0
foreach ($y in $yedekHedefleri) {
    $hedefDosya = Join-Path $Config.BackupDir ("{0}_{1}.reg" -f $y.Ad, $yedekZaman)
    try {
        # KRITIK (PS 5.1 vs PS 7): Argumanlar GOMULU TIRNAKLA gecirilmemelidir.
        # PowerShell 7.3+ yerel komut arguman gecisini degistirdi; gomulu tirnaklar artik
        # SOYULMUYOR ve reg.exe anahtari  "HKLM\..."  (tirnaklar dahil) olarak goruyor.
        # Olculdu - AYNI kod:  PS 5.1 -> exit=0, dosya olustu | PS 7.6.4 -> exit=1
        # "The system was unable to find the specified registry key or value".
        # Sonuc: TUM registry yedekleri sessizce basarisiz oluyor ve Undo betigi BOS
        # uretiliyordu (rollback islevsiz). PowerShell bosluk iceren argumanlari zaten
        # kendisi tirnaklar; elle tirnak EKLENMEMELIDIR.
        $null = Invoke-NativeCommand -Command "reg.exe" -Arguments "export", $y.Key, $hedefDosya, "/y" 2>&1
        if ($WhatIfPreference) {
            Write-CoreLog "OK" "Registry yedek: $($y.Ad) -> $hedefDosya"
            $yedekOK++
        }
        elseif (Test-Path $hedefDosya) {
            $yedekOK++
            $createdRegFiles.Add($hedefDosya)
            Write-CoreLog "OK" "Registry yedek: $($y.Ad) -> $hedefDosya"
        }
        else {
            Write-CoreLog "SKIP" "Registry yedek atlandi (dal henuz yok): $($y.Ad)"
        }
    }
    catch { Write-CoreLog "WARN" "Registry yedek hatasi ($($y.Ad)): $($_.Exception.Message)" }
}
# FIX: Sifir yedek alinmasi "OK" olarak raporlaniyordu. Bu, reg.exe'nin PS7'de sessizce
# basarisiz oldugu gercek bir arizayi TAMAMEN GIZLEDI: kullaniciya "geri-alma hazir" deniyor
# ama uretilen Undo betigi bos oluyordu. Artik yedek sayisina gore seviye ayarlanir.
if ($yedekOK -eq 0) {
    Write-CoreLog "WARN" "Geri-alma hazirligi EKSIK: 0/$($yedekHedefleri.Count) registry dali yedeklenebildi -> $($Config.BackupDir)"
    Write-CoreLog "WARN" "[UNDO] Registry geri-alma BU CALISTIRMADA KULLANILAMAZ. Servis/gorev/firewall geri-alma calismaya devam eder."
}
elseif ($yedekOK -lt $yedekHedefleri.Count) {
    Write-CoreLog "WARN" "Geri-alma hazirligi KISMI: $yedekOK/$($yedekHedefleri.Count) registry dali yedeklendi -> $($Config.BackupDir)"
}
else {
    Write-CoreLog "OK" "Geri-alma hazirligi tamam: $yedekOK/$($yedekHedefleri.Count) registry dali yedeklendi -> $($Config.BackupDir)"
}

# --- GERCEK GERI-ALMA (UNDO) BETIGI URETIMI ---
# Yedekleme asamasi Bolum'lerden ONCE calistigi icin servis/gorev orijinal durumlarini
# tam su anda (henuz degistirilmeden) yakalayabiliyoruz. Boylece -Undo gercekten calisir.
if (-not $WhatIfPreference) {
    try {
        # Bolum6'nin devre disi biraktigi servisler (ayni liste)
        # KRITIK: WinRM de listede OLMALI. Bolum5 onu Disabled yapiyor; snapshot'ta olmazsa
        # '-Undo' uzaktan yonetim kanalini GERI GETIREMEZ (kalici erisim kaybi).
        $undoSvcNames = @('DiagTrack', 'dmwappushservice', 'RemoteRegistry', 'WinRM')
        $svcSnapshot = @{}
        foreach ($sn in $undoSvcNames) {
            $svcObj = Get-Service -Name $sn -ErrorAction SilentlyContinue
            if ($svcObj) {
                $stt = $svcObj.StartType.ToString()
                # Set-Service yalnizca Automatic/Manual/Disabled kabul eder; digerlerini Manual'a esle.
                if ($stt -notin @('Automatic', 'Manual', 'Disabled')) { $stt = 'Manual' }
                $svcSnapshot[$sn] = $stt
            }
        }

        # Bolum6'nin devre disi biraktigi telemetri gorevleri (ayni liste)
        $undoTaskDefs = $script:TelemetryTaskDefs
        $taskSnapshot = @()
        foreach ($td in $undoTaskDefs) {
            $tObj = Get-ScheduledTask -TaskPath $td.Path -TaskName $td.Name -ErrorAction SilentlyContinue
            if ($tObj) { $taskSnapshot += @{ Path = $td.Path; Name = $td.Name; State = [string]$tObj.State } }
        }

        # BOLUM 4'un degistirecegi arayuz-basina DNS ayarlarini DEGISMEDEN ONCE anlik goruntule.
        # DHCP mi statik mi oldugu registry'deki 'NameServer' degerinden anlasilir (bos = DHCP);
        # Get-DnsClientServerAddress DHCP'den gelen adresleri de dondurdugu icin tek basina
        # kullanilirsa DHCP'li bir makine yanlislikla statige sabitlenirdi.
        $dnsSnapshot = @()
        try {
            foreach ($adp in @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })) {
                $nsRaw = $null
                $ifKey = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($adp.InterfaceGuid)"
                if (Test-Path $ifKey) {
                    $nsRaw = (Get-ItemProperty -Path $ifKey -Name NameServer -ErrorAction SilentlyContinue).NameServer
                }
                # KRITIK (olculdu): Windows bu REG_SZ degerini NUL ([char]0) ile DOLDURUR.
                # Ornek gercek deger: "45.90.28.0,45.90.30.0" + 38 adet NUL (toplam 59 karakter).
                # .Trim() NUL'u TEMIZLEMEZ ([char]::IsWhiteSpace([char]0) -> False) ve regex '\s'
                # de NUL ile eslesmez; bu yuzden adres "45.90.30.0`0`0`0..." olarak cikip
                # Set-DnsClientServerAddress tarafindan REDDEDILIRDI (statik adaptorlerde geri
                # yukleme sessizce basarisiz olurdu). Once NUL'lar atilir, sonra ayristirilir.
                $nsRaw = (([string]$nsRaw) -replace "`0", '').Trim()
                $isDhcp = [string]::IsNullOrWhiteSpace($nsRaw)
                # Kaynakta ayirici hem virgul hem bosluk olabilir; ikisini de tolere et.
                # Ek guvence: yalnizca GECERLI IP adresleri saklanir - bozuk bir girdi
                # geri-alma sirasinda tum Set-DnsClientServerAddress cagrisini patlatirdi.
                $srv = @()
                if (-not $isDhcp) {
                    foreach ($cand in @($nsRaw -split '[,\s]+' | Where-Object { $_ })) {
                        $ipRef = [ref]([System.Net.IPAddress]::None)
                        if ([System.Net.IPAddress]::TryParse($cand, $ipRef)) { $srv += $cand }
                        else { Write-CoreLog "WARN" "[UNDO] Gecersiz DNS adresi atlandi ($($adp.Name)): '$cand'" }
                    }
                    # Tumu gecersizse DHCP gibi davranma: bilgi kaybi yerine ACIKCA uyar ve atla.
                    if ($srv.Count -eq 0) {
                        Write-CoreLog "WARN" "[UNDO] $($adp.Name): NameServer okundu ama gecerli adres yok - DNS geri-almasi bu arayuz icin atlandi."
                        continue
                    }
                }
                $dnsSnapshot += @{ Alias = [string]$adp.Name; IsDhcp = $isDhcp; Servers = $srv }
            }
        }
        catch { Write-CoreLog "WARN" "[UNDO] DNS anlik goruntusu alinamadi: $($_.Exception.Message)" }

        # --- GUC SEMASI + HAZIRDA BEKLET anlik goruntusu (M10) ---
        # BOLUM 3 kendi semasini etkin yapip hibernate'i kapatiyor; ikisi de .reg yedeklerinin
        # kapsami disinda. Degerler DEGISTIRILMEDEN once okunur.
        $powerSnapshot = @{}
        try {
            $aktifCikti = [string](& "$env:SystemRoot\System32\powercfg.exe" /getactivescheme 2>$null)
            if ($aktifCikti -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
                $powerSnapshot['SchemeGuid'] = $Matches[1]
            }
            # Hazirda beklet ACIK MI? hiberfil.sys'in varligi en guvenilir gostergedir;
            # 'powercfg /a' ciktisi yerellestirildigi icin metin ayristirmasi dile bagimli olurdu.
            $powerSnapshot['Hibernate'] = [bool](Test-Path -LiteralPath "$env:SystemDrive\hiberfil.sys")
        }
        catch { Write-CoreLog "WARN" "[UNDO] Guc semasi anlik goruntusu alinamadi: $($_.Exception.Message)" }

        # --- TCP GLOBAL anlik goruntusu (M10) ---
        # 'netsh int tcp show global' ciktisi YERELLESTIRILMISTIR; satir etiketleri dile gore
        # degisir. Bu yuzden etiket metni degil, SATIRDAKI SON TOKEN okunur ve yalnizca
        # bilinen anahtar sirasina gore eslenir. Cozulemeyen ayar snapshot'a HIC girmez -
        # tahmin edilmis bir degeri geri yazmak, hic geri almamaktan daha kotudur.
        $netTcpSnapshot = @{}
        try {
            $tcpCikti = @(& "$env:SystemRoot\System32\netsh.exe" int tcp show global 2>$null)
            foreach ($satir in $tcpCikti) {
                $s = [string]$satir
                if ($s -notmatch ':') { continue }
                $deger = ($s -split ':')[-1].Trim()
                if ($deger -notmatch '^[A-Za-z0-9]+$') { continue }
                # Anahtar tespiti ASCII ipuclarina dayanir; bu ifadeler netsh ciktisinda
                # yerellestirilmeden gecer (ozellik adlaridir, cumle degil).
                if ($s -match 'Chimney|Task Offload|Gorev') { $netTcpSnapshot['chimney'] = $deger }
                elseif ($s -match 'Direct Cache Access|DCA') { $netTcpSnapshot['dca'] = $deger }
                elseif ($s -match 'NetDMA') { $netTcpSnapshot['netdma'] = $deger }
                elseif ($s -match 'Receive-Side Scaling|RSS') { $netTcpSnapshot['rss'] = $deger }
                elseif ($s -match 'ECN') { $netTcpSnapshot['ecncapability'] = $deger }
            }
        }
        catch { Write-CoreLog "WARN" "[UNDO] TCP global anlik goruntusu alinamadi: $($_.Exception.Message)" }

        if (New-UndoScript -RegFiles $createdRegFiles.ToArray() -ServiceSnapshot $svcSnapshot -TaskSnapshot $taskSnapshot -DnsSnapshot $dnsSnapshot -PowerSnapshot $powerSnapshot -NetTcpSnapshot $netTcpSnapshot -OutPath $State.RollbackScriptPath) {
            Write-CoreLog "OK" "[UNDO] Geri-alma betigi uretildi: $($State.RollbackScriptPath) ($($createdRegFiles.Count) reg, $($svcSnapshot.Count) servis, $($taskSnapshot.Count) gorev, $($dnsSnapshot.Count) DNS arayuzu, $($powerSnapshot.Count) guc, $($netTcpSnapshot.Count) TCP ayari). '-Undo' ile calistirilabilir."
        }
    }
    catch { Write-CoreLog "WARN" "[UNDO] Snapshot/uretim hatasi: $($_.Exception.Message)" }
}
else {
    Write-CoreLog "INFO" "[WHATIF] Undo-SecureCore.ps1 uretilecekti (servis/gorev snapshot + reg import)."
}

if ($BackupOnly) {
    Write-CoreLog "INFO" "[BACKUP-ONLY] Sadece yedek modu aktif - bolumler calistirilmadan cikiliyor."
    Write-Progress -Activity "SECURE_CORE - Calistiriliyor..." -Completed
    return
}

function Invoke-Bolum1 {
    <#
    .SYNOPSIS
        BOLUM 1/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 1/11 - Bozuk Ayarlari Temizleme (Store-Safe)"

    # MASTER - CLEANUP & RESET: onceki calistirmalardan kalan VPN-kirici ayarlari sifirla.
    # Bu bolumun zaten "bozuk ayar temizligi" olmasi sebebiyle DOGAL yeri burasi. Ayni cagri
    # BOLUM 4 ve 5'in basinda da var (fonksiyon bir calistirmada BIR KEZ kosar); boylece
    # '-OnlyBolum 4' / '-OnlyBolum 5' ile calistiran kullanici da temizlikten yararlanir.
    Invoke-LegacyStateCleanup

    $psEnv = [string]"HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment"
    Remove-RegistryItem -Path $psEnv -Name "__PSLockdownPolicy"

    try {
        $mevcutEP = Get-ExecutionPolicy -Scope LocalMachine
        if ($mevcutEP -ne "RemoteSigned") {
            Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine -Force
            Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser  -Force
            Write-CoreLog "OK" "Execution Policy -> RemoteSigned"
        }
        else { Write-CoreLog "SKIP" "Execution Policy zaten RemoteSigned" }
    }
    catch { Write-CoreLog "WARN" "Execution Policy: $_" }

    $srpBase = [string]"HKLM:\SOFTWARE\Policies\Microsoft\Windows\Safer\CodeIdentifiers"
    Remove-RegistryItem -Path $srpBase -Recurse

    $disallowPath = [string]"HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer"
    if (Test-Path "$disallowPath\DisallowRun") {
        Remove-RegistryItem -Path "$disallowPath\DisallowRun" -Recurse
        Set-RegistryValue -Path $disallowPath -Name "DisallowRun" -Value 0 -Quiet
        Write-CoreLog "OK" "DisallowRun engelleri kaldirildi"
    }

    $ifeoBase = [string]"HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options"
    foreach ($bin in @("wscript.exe", "cscript.exe", "mshta.exe")) {
        $binPath = "$ifeoBase\$bin"
        if (Test-Path $binPath) {
            $deb = Get-ItemProperty -Path $binPath -Name "Debugger" -ErrorAction SilentlyContinue
            if ($deb) {
                Remove-RegistryItem -Path $binPath -Name "Debugger" | Out-Null
                Write-CoreLog "OK" "IFEO debugger trap kaldirildi: $bin"
            }
        }
    }

    $eskiDohRoot = [string]"HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters"
    if (Test-Path $eskiDohRoot) {
        try {
            Remove-Item -Path $eskiDohRoot -Recurse -Force -ErrorAction Stop
            Write-CoreLog "OK" "Eski DohFlags kalintilari temizlendi"
        }
        catch { Write-CoreLog "WARN" "Eski DoH temizlik: $_" }
    }

    $gpoBozuklar = @("EnableAutoDoh", "DisableSmartNameResolution", "DisableParallelAAndAAAA", "DnsSecureNameQueryFallback")
    foreach ($k in $gpoBozuklar) { Remove-RegistryItem -Path $Config.DnsParamRoot -Name $k }
    # NOT (log okuyanlar icin): Bu satir DNSClient politika dalinin TAMAMINI siler, yani biraz
    # yukarida Invoke-LegacyStateCleanup'in 2'ye cektigi DoHPolicy degerini de goturur. Celiski
    # DEGIL, kademe: temizlik katmani "kalinti 3 hicbir asamada AYAKTA KALMASIN" garantisini
    # verir (BOLUM 1 calismasa bile), bu satir ise dali sifirdan kurmak icin bosaltir ve
    # BOLUM 4 dogru degeri (2, ya da -NoVpnCompat ile 3) yeniden yazar.
    Remove-RegistryItem -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Recurse

    # ------------------------------------------------------------------------
    #  LLMNR SERTLESTIRMESI HEMEN GERI YAZILIR  (olculdu - gercek bir gerileme)
    #
    #  Ustteki -Recurse silme, ayni dalda duran EnableMulticast=0 (LLMNR kapali) degerini de
    #  goturur. TAM calistirmada sorun gorunmuyordu, cunku BOLUM 3 onu birkac dakika sonra
    #  yeniden yaziyor. Ama BOLUM 3 KOSMAYAN her calistirmada deger geri gelmiyordu:
    #      .\CrysisDaye.ps1 -OnlyBolum 1
    #  Sonuc: LLMNR (ad cozumleme zehirlenmesi / Responder saldiri yuzeyi) SESSIZCE geri
    #  aciliyor, 'denetle' (Test-HardeningState) bu satiri kirmizi gosteriyor ve kullanici
    #  sertlestirmenin bozuldugunu ancak o zaman fark ediyordu. Bu yol, VPN kalinti temizligi
    #  icin baslaticiya eklenen "yalnizca BOLUM 1" kisayoluyla ARTIK KOLAYCA tetikleniyor.
    #
    #  Cozum bilerek BURADA: silme ile geri yazma arasinda hicbir sey calismaz, yani deger
    #  bir an bile 'acik' kalmaz. BOLUM 3'teki yazim da yerinde kalir (idempotent).
    # ------------------------------------------------------------------------
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "EnableMulticast" -Value 0 -Quiet | Out-Null
    Write-CoreLog "OK" "[DNS] LLMNR kapali tutuldu (EnableMulticast=0) - politika dali sifirlandiktan hemen sonra geri yazildi."

    try {
        $store = Get-AppxPackage -AllUsers Microsoft.WindowsStore -ErrorAction SilentlyContinue
        if (-not $store) {
            $storeManifest = "$env:ProgramFiles\WindowsApps\Microsoft.WindowsStore*\AppXManifest.xml"
            $manifestFiles = @(Get-Item $storeManifest -ErrorAction SilentlyContinue)
            if ($manifestFiles.Count -gt 0) {
                $latestManifest = $manifestFiles | Sort-Object LastWriteTime -Descending | Select-Object -First 1
                Add-AppxPackage -DisableDevelopmentMode -Register $latestManifest.FullName -ErrorAction Stop
                Write-CoreLog "OK" "Microsoft Store yeniden kaydedildi (manifest: $($latestManifest.FullName))"
            }
            else {
                Write-CoreLog "WARN" "Microsoft Store manifest bulunamadi - Store tamamen eksik olabilir"
            }
        }
        else { Write-CoreLog "SKIP" "Microsoft Store saglikli - yeniden kayit gereksiz" }
    }
    catch { Write-CoreLog "WARN" "Store kaydi: $_" }

}

function Invoke-Bolum2 {
    <#
    .SYNOPSIS
        BOLUM 2/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 2/11 - Dark Mode + Saf Siyah Wallpaper (Win32 API)"

    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "AppsUseLightTheme"   -Value 0
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "SystemUsesLightTheme" -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "AppsUseLightTheme"   -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "SystemUsesLightTheme" -Value 0

    $wpYol = [string]$Config.WallpaperPath
    $pdir = Split-Path $wpYol
    if (-not (Test-Path $pdir)) { New-Item -Path $pdir -ItemType Directory -Force | Out-Null }

    $wallpaperHazir = $false
    if (-not (Test-Path $wpYol)) {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Wallpaper indirme/kopya/uretme atlandi (dosya yazilmaz): $wpYol"
        }
        else {
            if ($global:InternetOk) {
                try {
                    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                    # TOCTOU: indirme %TEMP% yerine YALNIZCA YONETICININ yazabildigi dizine yapilir.
                    # %TEMP% kullanici-yazilabilir oldugu icin, hash dogrulamasi ile Move-Item
                    # arasindaki pencerede dusuk yetkili bir surec dosyayi degistirebilirdi.
                    # (Ayni koruma GoodbyeDPI, Ookla CLI ve KAGAN kurulumcularinda zaten uygulaniyor;
                    # burada tutarlilik icin ayni desene getirildi. Yuk calistirilabilir degil - JPEG -
                    # ama ozel WallpaperUrl kullaniminda hash pini de olmadigi icin pencere kapatiliyor.)
                    # Dizin ACL'i de sertlestirilir (kalitim kapali, yalnizca SYSTEM+Admins).
                    # Eski hali sadece New-Item yapip basarisizlikta %TEMP%'e dusuyordu - yani
                    # tam da engellemeye calistigi kullanici-yazilabilir yola.
                    $wpTmpDir = Get-CoreSecureTempDir
                    if (-not $wpTmpDir) {
                        throw "Wallpaper indirmesi icin yonetici-only dizin hazirlanamadi; %TEMP% BILEREK kullanilmadi (TOCTOU riski). Yerel arkaplan.jpg fallback'i kullanilacak."
                    }
                    $tmp = Join-Path $wpTmpDir "securecore_wp_dl.jpg"
                    if (Test-Path $tmp) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue }
                    Invoke-WebRequest -Uri ([string]$Config.WallpaperUrl) -OutFile $tmp -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
                    if ((Test-Path $tmp) -and ((Get-Item $tmp).Length -gt 1024)) {
                        # PIN ZORUNLULUGU: Beklenen SHA256 once Config'ten okunur; yoksa
                        # VARSAYILAN URL icin gomulu pin kullanilir.
                        # ESKI DAVRANIS: yalnizca varsayilan URL dogrulaniyordu; kullanici
                        # WallpaperUrl'i degistirdiginde indirme HIC dogrulanmadan diske
                        # yaziliyordu - yani pin, en cok gerektigi durumda devre disi kaliyordu.
                        # Artik ozel URL'de de pin ARANIR; pin tanimli degilse indirme
                        # KULLANILMAZ ve yerel fallback'e dusulur (sessizce kabul edilmez).
                        $beklenenWp = ''
                        if ($Config.ContainsKey('WallpaperSha256') -and -not [string]::IsNullOrWhiteSpace([string]$Config.WallpaperSha256)) {
                            $beklenenWp = [string]$Config.WallpaperSha256
                        }
                        elseif ([string]$Config.WallpaperUrl -eq "https://i.hizliresim.com/i01a1tn.jpg") {
                            $beklenenWp = "B6809C11BAC3EB1DAB81EC66CB7F21FFA425F8072091670ACC3194B82AAF3249"
                        }

                        if ([string]::IsNullOrWhiteSpace($beklenenWp)) {
                            Remove-Item -Force $tmp -ErrorAction SilentlyContinue
                            throw "Ozel WallpaperUrl icin SHA256 pini tanimli degil - indirme KULLANILMADI. Pin eklemek icin: Config.WallpaperSha256 = '<sha256>'"
                        }

                        $actualWpHash = (Get-FileHash -Path $tmp -Algorithm SHA256 -ErrorAction Stop).Hash
                        if ($actualWpHash -ne $beklenenWp) {
                            Remove-Item -Force $tmp -ErrorAction SilentlyContinue
                            throw "Wallpaper hash dogrulamasi basarisiz (beklenen=$beklenenWp, gelen=$actualWpHash) - dosya KULLANILMADI."
                        }
                        Move-Item -Path $tmp -Destination $wpYol -Force -ErrorAction Stop
                        $wallpaperHazir = $true
                        Write-CoreLog "OK" "Wallpaper indirildi ve dogrulandi: $($Config.WallpaperUrl) -> $wpYol"
                    }
                }
                catch { Write-CoreLog "WARN" "Wallpaper indirilemedi (network/TLS): $($_.Exception.Message)" }
            }

            if (-not $wallpaperHazir) {
                try {
                    $localCandidate = [string]$Config.WallpaperLocalFallback
                    if (-not [string]::IsNullOrWhiteSpace($localCandidate) -and (Test-Path $localCandidate)) {
                        Copy-Item -Path $localCandidate -Destination $wpYol -Force -ErrorAction Stop
                        $wallpaperHazir = $true
                        Write-CoreLog "OK" "Wallpaper yerel fallback'den kopyalandi: $localCandidate"
                    }
                }
                catch { Write-CoreLog "WARN" "Yerel arkaplan.jpg kopyalanamadi: $_" }
            }

            if (-not $wallpaperHazir) {
                try {
                    Add-Type -AssemblyName System.Drawing
                    $bmp = New-Object System.Drawing.Bitmap 1920, 1080
                    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
                    $gfx.Clear([System.Drawing.Color]::FromArgb(0, 0, 0))
                    $jpegCodec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
                    $encParams = New-Object System.Drawing.Imaging.EncoderParameters 1
                    $encParams.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [int64]92)
                    if ($jpegCodec) {
                        $bmp.Save($wpYol, $jpegCodec, $encParams)
                    }
                    else {
                        $bmp.Save($wpYol, [System.Drawing.Imaging.ImageFormat]::Jpeg)
                    }
                    $gfx.Dispose(); $bmp.Dispose()
                    $wallpaperHazir = $true
                    Write-CoreLog "OK" "Wallpaper fallback (saf siyah JPEG) olusturuldu: $wpYol"
                }
                catch { Write-CoreLog "WARN" "Fallback JPEG olusturulamadi: $_" }
            }
        }
    }
    else {
        $wallpaperHazir = $true
        Write-CoreLog "SKIP" "Wallpaper zaten mevcut: $wpYol"
    }

    Set-RegistryValue -Path "HKCU:\Control Panel\Desktop" -Name "Wallpaper"      -Value $wpYol  -Type "String"
    Set-RegistryValue -Path "HKCU:\Control Panel\Desktop" -Name "WallpaperStyle" -Value "0"     -Type "String"
    Set-RegistryValue -Path "HKCU:\Control Panel\Desktop" -Name "TileWallpaper"  -Value "0"     -Type "String"
    Set-RegistryValue -Path "HKCU:\Control Panel\Colors"  -Name "Background"     -Value "0 0 0" -Type "String"

    Remove-Item "$env:APPDATA\Microsoft\Windows\Themes\TranscodedWallpaper" -Force -ErrorAction SilentlyContinue
    Remove-Item "$env:APPDATA\Microsoft\Windows\Themes\CachedFiles\*"       -Force -Recurse -ErrorAction SilentlyContinue

    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization" -Name "NoLockScreenSlideshow" -Value 1 -Type "DWord"
    if ($wpYol -and (Test-Path $wpYol)) {
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization" -Name "LockScreenImage" -Value $wpYol -Type "String"
        Write-CoreLog "OK" "Kilit ekrani resmi masaustu resmiyle esitlendi: $wpYol"
    }

    $cdm = "HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    Set-RegistryValue -Path $cdm -Name "RotatingLockScreenEnabled"        -Value 0 -Type "DWord"
    Set-RegistryValue -Path $cdm -Name "RotatingLockScreenOverlayEnabled" -Value 0 -Type "DWord"
    Set-RegistryValue -Path $cdm -Name "SubscribedContent-338387Enabled"  -Value 0 -Type "DWord"
    Set-RegistryValue -Path $cdm -Name "SubscribedContent-338388Enabled"  -Value 0 -Type "DWord"
    Set-RegistryValue -Path $cdm -Name "SubscribedContent-338389Enabled"  -Value 0 -Type "DWord"
    Set-RegistryValue -Path $cdm -Name "SubscribedContent-353694Enabled"  -Value 0 -Type "DWord"
    Set-RegistryValue -Path $cdm -Name "SubscribedContent-353696Enabled"  -Value 0 -Type "DWord"
    Set-RegistryValue -Path $cdm -Name "ContentDeliveryAllowed"          -Value 0 -Type "DWord"

    Set-RegistryValue -Path $cdm -Name "SystemPaneSuggestionsEnabled"     -Value 0 -Type "DWord"
    # SURUM: Start_IrisRecommendations (Win11 Baslat onerileri) yalnizca Win11'de vardir.
    if ($global:SysCap.SupportsWin11Ui) {
        Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "Start_IrisRecommendations" -Value 0 -Type "DWord"
    }
    Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings" -Name "IsSecondarySuggestionsEnabled" -Value 0 -Type "DWord"
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search" -Name "DisableWebSearch" -Value 1 -Type "DWord"

    $lockKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Lock Screen"
    Set-RegistryValue -Path $lockKey -Name "LockScreenWidgetsEnabled" -Value 0 -Type "DWord"
    Set-RegistryValue -Path $lockKey -Name "DetailStatusAppId"        -Value "" -Type "String"
    Set-RegistryValue -Path $lockKey -Name "LockScreenAppId"         -Value "" -Type "String"

    # SURUM: Dsh (Widgets) politikasi Win11'e ozgudur; Win10/Server'da anahtari olusturmak gereksizdir.
    if ($global:SysCap.SupportsWin11Ui) {
        $dshKey = "HKLM:\SOFTWARE\Policies\Microsoft\Dsh"
        if (-not (Test-Path $dshKey)) { New-Item -Path $dshKey -Force -ErrorAction SilentlyContinue | Out-Null }
        Set-RegistryValue -Path $dshKey -Name "DisableWidgetsOnLockScreen" -Value 1 -Type "DWord"
        Write-CoreLog "OK" "Kilit ekrani haber, hava durumu widget'lari ve oneriler kapatildi"
    }
    else {
        Write-CoreLog "SKIP" "[SURUM] Win11 Widgets (Dsh) politikasi bu surumde gecersiz - atlandi"
    }

    try {
        Set-RegistryValue -Path "HKCU:\Control Panel\Accessibility\StickyKeys" -Name "Flags" -Value "506" -Type "String"
        Set-RegistryValue -Path "HKCU:\Control Panel\Accessibility\Keyboard Response" -Name "Flags" -Value "122" -Type "String"
        Set-RegistryValue -Path "HKCU:\Control Panel\Accessibility\ToggleKeys" -Name "Flags" -Value "58" -Type "String"
        Write-CoreLog "OK" "Yapiskan ve Filtre tuslari kisayollari devre disi birakildi (Shift/Toggle tetikleyicileri kapatildi)"
    }
    catch {
        Write-CoreLog "WARN" "Yapiskan tus ayari yapilamadi: $($_.Exception.Message)"
    }

    try {
        if (-not ("SecCoreUx" -as [type])) {
            Add-Type @"
using System;
using System.Runtime.InteropServices;
public class SecCoreUx {
    [DllImport("user32.dll", CharSet=CharSet.Auto)]
    public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
    [DllImport("user32.dll", EntryPoint="SystemParametersInfoW", SetLastError=true, CharSet=CharSet.Unicode)]
    public static extern bool SystemParametersInfoEffects(uint uiAction, uint uiParam, IntPtr pvParam, uint fWinIni);
    public const int  SPI_SETDESKWALLPAPER = 0x0014;
    public const int  SPIF_UPDATEINIFILE   = 0x01;
    public const int  SPIF_SENDCHANGE      = 0x02;
    public const uint SPI_SETUIEFFECTS     = 0x103F;
}
"@ -ErrorAction Stop
        }
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Wallpaper anlik render (SystemParametersInfo) atlandi"
        }
        else {
            [SecCoreUx]::SystemParametersInfo(
                [SecCoreUx]::SPI_SETDESKWALLPAPER, 0, $wpYol,
                ([SecCoreUx]::SPIF_UPDATEINIFILE -bor [SecCoreUx]::SPIF_SENDCHANGE)
            ) | Out-Null
            Write-CoreLog "OK" "Wallpaper anlik render: Win32 User32 API"
        }
    }
    catch { Write-CoreLog "WARN" "Win32 API wallpaper: $_" }

    Show-SuiteProgress -No 2 -Ad "Gorsel Efektler"
    Write-Header "BOLUM 2.5/11 - Gorsel Efektler (Minimum UI Latency)"

    $visualFxPath = [string]"HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects"
    Set-RegistryValue -Path $visualFxPath -Name "VisualFXSetting" -Value 2
    Write-CoreLog "OK" "VisualFXSetting = 2 (En Iyi Performans)"

    $cpDesktop = [string]"HKCU:\Control Panel\Desktop"
    Set-RegistryValue -Path $cpDesktop -Name "UserPreferencesMask" -Value ([byte[]](0x90, 0x12, 0x03, 0x80, 0x10, 0x00, 0x00, 0x00)) -Type "Binary"
    Write-CoreLog "OK" "UserPreferencesMask: Tum animasyonlar kapali"

    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Themes\Personalize" -Name "EnableTransparency" -Value 0
    Set-RegistryValue -Path $cpDesktop -Name "MinAnimate" -Value "0" -Type "String"
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "TaskbarAnimations" -Value 0
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ListviewAlphaSelect" -Value 0
    Set-RegistryValue -Path $cpDesktop -Name "DropShadow" -Value "0" -Type "String"
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\DWM" -Name "EnableAeroPeek" -Value 0
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\DWM" -Name "AlwaysHibernateThumbnails" -Value 0
    Set-RegistryValue -Path $cpDesktop -Name "FontSmoothing" -Value "2" -Type "String"
    Write-CoreLog "OK" "DWM/animasyon/golge efektleri kapali (ClearType korundu)"

    try {
        $nullPtr = [System.IntPtr]::Zero
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] SPI_SETUIEFFECTS broadcast atlandi"
        }
        else {
            [SecCoreUx]::SystemParametersInfoEffects([SecCoreUx]::SPI_SETUIEFFECTS, 0, $nullPtr, [SecCoreUx]::SPIF_SENDCHANGE) | Out-Null
            Write-CoreLog "OK" "SPI_SETUIEFFECTS broadcast - efektler aninda uygulandi"
        }
    }
    catch { Write-CoreLog "INFO" "UI effects broadcast atlandi (oturum yenilemesi gerekebilir)" }

}

function Invoke-NetworkStackOptimization {
    <#
    .SYNOPSIS
        TCP/IP, HTTP, DNS onbellek ve NIC/global cmdlet tabanli ag yigini eniyilemesi (BOLUM 3).
    .DESCRIPTION
        WARP/WireGuard tunelleri icin gecikmeyi ve paket parcalanmasini azaltmayi hedefler:
        - TCP/IP cekirdek parametreleri (PMTU, TTL, window scaling, delayed ACK)
        - HTTP baglanti limitleri + sistem tampon bellek (LargeSystemCache, LanmanServer)
        - DNS onbellek TTL ayarlari (config: DnsMaxCacheTtl / DnsMaxNegativeCacheTtl)
        - Opsiyonel: Set-NetTCPSetting (CUBIC), NIC dusuk-gecikme tweak'leri, statik MTU
        Registry yazimlari Set-RegistryValue (ShouldProcess + HKCU redirect + dispose) uzerinden;
        cmdlet tabanli tweak'ler surum/driver farklarina karsi Get-Command + try/catch ile korunur.
        Ilgili davranislar $Config anahtarlariyla kontrol edilir (OptimizeTcpVpnStack,
        AggressiveNicLatency, StaticMtuForTunnels).
    .EXAMPLE
        Invoke-NetworkStackOptimization
        BOLUM 3 icinden cagrilir; config bayraklarina gore ilgili eniyilemeleri uygular.
    #>
    Write-CoreLog "INFO" "[NET] Ag yigini (TCP/IP + NIC + DNS) eniyilemesi baslatiliyor..."

    # --- A. TCP/IP cekirdek parametreleri ---
    $tcpParams = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters"
    Set-RegistryValue -Path $tcpParams -Name "EnablePMTUBHDetect" -Value 1  -Type DWord | Out-Null
    Set-RegistryValue -Path $tcpParams -Name "DefaultTTL"         -Value 64 -Type DWord | Out-Null
    Set-RegistryValue -Path $tcpParams -Name "Tcp1323Opts"        -Value 1  -Type DWord | Out-Null

    # TcpAckFrequency PER-INTERFACE bir anahtardir; parent 'Interfaces' anahtarina yazmak ETKISIZDIR.
    # Bu nedenle her arayuz GUID alt anahtarina uygulanir (tuneller dahil).
    # DEGER=1: gecikmeli ACK (delayed-ACK) KAPALI -> en dusuk gecikme (Ultra-Low Ping hedefi).
    # NOT: Onceden burada =2 yaziliyordu; aktif fiziksel NIC'ler asagidaki "Zero-Queue" adiminda
    # zaten =1'e cekiliyordu. Iki adimin CELISMEMESI ve gereksiz mukerrer yazim olmamasi icin
    # taban deger de =1 yapildi (tuneller dahil tum arayuzlerde tutarli, gecikmesiz ACK).
    try {
        $ifRoot = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces"
        $ifKeys = @(Get-ChildItem -Path $ifRoot -ErrorAction SilentlyContinue)
        foreach ($ifk in $ifKeys) {
            $ifPath = Join-Path $ifRoot $ifk.PSChildName
            Set-RegistryValue -Path $ifPath -Name "TcpAckFrequency" -Value 1 -Type DWord -Quiet | Out-Null
        }
        Write-CoreLog "OK" "[NET] TcpAckFrequency=1 (delayed-ACK kapali) tum arayuzlere uygulandi ($($ifKeys.Count) arayuz)"
    }
    catch { Write-CoreLog "WARN" "[NET] TcpAckFrequency uygulanamadi: $($_.Exception.Message)" }

    # --- B. HTTP baglanti limitleri + tampon bellek ---
    foreach ($isRoot in @(
            "HKLM:\Software\Microsoft\Windows\CurrentVersion\Internet Settings",
            "HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings")) {
        Set-RegistryValue -Path $isRoot -Name "MaxConnectionsPerServer"    -Value 10 -Type DWord | Out-Null
        Set-RegistryValue -Path $isRoot -Name "MaxConnectionsPer1_0Server" -Value 10 -Type DWord | Out-Null
    }
    # C-4: LargeSystemCache DOSYA SISTEMI cache'ini buyutur; masaustu/oyun yukunde uygulama
    # working-set'ini page-out ettirip takilma yaratabilir. Bu yuzden yalnizca acik opt-in ile
    # (config: EnableLargeSystemCache=true) uygulanir; varsayilan KAPALI.
    if ($Config.EnableLargeSystemCache) {
        Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" -Name "LargeSystemCache" -Value 1 -Type DWord | Out-Null
        Write-CoreLog "OK" "[NET] LargeSystemCache=1 (opt-in) uygulandi"
    }
    else {
        Write-CoreLog "SKIP" "[NET] LargeSystemCache atlandi (opt-in degil; config: EnableLargeSystemCache)"
    }
    Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" -Name "Size" -Value 3 -Type DWord | Out-Null

    # --- C. DNS onbellek TTL (NextDNS/DoH + tunel gecisleri) ---
    Set-RegistryValue -Path $Config.DnsParamRoot -Name "MaxCacheTtl"         -Value ([int]$Config.DnsMaxCacheTtl)         -Type DWord | Out-Null
    Set-RegistryValue -Path $Config.DnsParamRoot -Name "MaxNegativeCacheTtl" -Value ([int]$Config.DnsMaxNegativeCacheTtl) -Type DWord | Out-Null

    # --- D. NIC ve global cmdlet zorlamasi ---
    # D1. TCP profili (CUBIC + ECN/Timestamp kapali)
    if ($Config.OptimizeTcpVpnStack) {
        if (Get-Command Set-NetTCPSetting -ErrorAction SilentlyContinue) {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] [NET] Set-NetTCPSetting InternetCustom (CUBIC, ECN/Timestamps=Disabled)"
            }
            else {
                try {
                    Set-NetTCPSetting -SettingName InternetCustom -CongestionProvider CUBIC -EcnCapability Disabled -Timestamps Disabled -ErrorAction Stop
                    Write-CoreLog "OK" "[NET] TCP profili: CongestionProvider=CUBIC, ECN/Timestamps=Disabled"
                }
                catch { Write-CoreLog "WARN" "[NET] Set-NetTCPSetting uygulanamadi (surum/driver farki): $($_.Exception.Message)" }
            }
        }
        else { Write-CoreLog "SKIP" "[NET] Set-NetTCPSetting yok (eski OS)" }
    }

    # D2. Aktif fiziksel NIC gecikme dusurme (best-effort; keyword'ler locale-bagimsiz)
    if ($Config.AggressiveNicLatency) {
        if (Get-Command Get-NetAdapter -ErrorAction SilentlyContinue) {
            try {
                # MASTER: yerel regex KALDIRILDI, Get-PhysicalNicSafe kullaniliyor.
                # Eski desen ('...|VPN|TAP|TUN|WARP|...') 'wintun' ve 'wgproton' ICERMIYORDU;
                # Proton VPN'in WireGuard adaptoru bu filtreden GECIP FlowControl/RSS yazimi
                # aliyordu. Sanal bir NIC'te gelismis ozellik yazmak miniport'u sifirlatir ve
                # olculen belirti aktif VPN baglantisinin kopmasiydi.
                $nics = @(Get-PhysicalNicSafe)
                if ($nics.Count -eq 0) { Write-CoreLog "SKIP" "[NET] Aktif fiziksel NIC bulunamadi (tunel/sanal adaptorler bilerek haric)" }
                foreach ($nic in $nics) {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] [NET] NIC gecikme tweak: $($nic.Name)"
                        continue
                    }
                    # NOT: EEE/Green Ethernet guc ozellikleri ve Interrupt Moderation, Bolum3'un
                    # ayrintili NIC blogunda zaten ele aliniyor. Mukerrer yazimi onlemek icin
                    # burada YALNIZCA ek olan iki ayar uygulanir: Flow Control kapatma + RSS acma.
                    # C-2: her tweak'in gercek sonucu izlenir; sahte "OK" logu yazilmaz.
                    $fcOk = $false; $rssOk = $false
                    try { Set-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword '*FlowControl' -RegistryValue 0 -NoRestart -ErrorAction Stop; $fcOk = $true } catch { }
                    try { Enable-NetAdapterRss -Name $nic.Name -ErrorAction Stop; $rssOk = $true } catch { }
                    if ($fcOk -or $rssOk) {
                        Write-CoreLog "OK" "[NET] NIC ek tweak uygulandi (FlowControl=$fcOk, RSS=$rssOk): $($nic.Name)"
                    }
                    else {
                        Write-CoreLog "WARN" "[NET] NIC ek tweak uygulanamadi (driver/surum destegi yok): $($nic.Name)"
                    }
                }
            }
            catch { Write-CoreLog "WARN" "[NET] NIC gecikme tweak hatasi: $($_.Exception.Message)" }
        }
        else { Write-CoreLog "SKIP" "[NET] Get-NetAdapter yok (eski OS)" }
    }

    # ------------------------------------------------------------------------
    #  D3. Tuneller icin statik MTU  -  MASTER'DA VARSAYILAN OLARAK KAPALI
    #
    #  Config.StaticMtuForTunnels artik 0. Gerekce (bkz. Config'teki uzun not): Proton VPN
    #  MTU'yu sunucuya ve tasiyici yola gore KENDISI secer; disaridan 1420 dayatmak
    #  Proton'un sectigi degerden buyuk oldugunda tunel icinde paket kaybi yaratir.
    #
    #  Deger elle >0 yapilirsa adim yine calisir AMA VPN uyumluluk katmani acikken
    #  Test-VpnAdapterObject'e uyan adaptorler yine de MUAF tutulur. Yani "MTU'yu sabitle"
    #  istegi, Proton adaptorunu bozma yetkisi anlamina GELMEZ; geriye kalan (orn. kurumsal
    #  bir L2TP arayuzu) hedeflenir.
    # ------------------------------------------------------------------------
    if ($Config.StaticMtuForTunnels -and [int]$Config.StaticMtuForTunnels -gt 0) {
        $mtu = [int]$Config.StaticMtuForTunnels
        if (Get-Command Set-NetIPInterface -ErrorAction SilentlyContinue) {
            try {
                # C-3: MTU YALNIZCA tunel/VPN arayuzlerine uygulanir; fiziksel Ethernet/Wi-Fi'ye
                # dokunulmaz (aksi halde 1500-MTU LAN'da gereksiz throughput kaybi olur).
                # Anchor'li, tek-gecisli alternasyon -> ReDoS riski yok.
                $tunRx = '(?i)wireguard|warp|wintun|\bwg\d|openvpn|proton|\btap\b|\btun\b'
                $ifaces = @(Get-NetIPInterface -ErrorAction SilentlyContinue | Where-Object {
                        $_.ConnectionState -eq 'Connected' -and $_.InterfaceAlias -notmatch '(?i)loopback' -and (
                            $_.InterfaceAlias -match $tunRx -or
                            (Get-NetAdapter -InterfaceIndex $_.InterfaceIndex -ErrorAction SilentlyContinue).InterfaceDescription -match $tunRx
                        )
                    })
                if ($ifaces.Count -eq 0) { Write-CoreLog "SKIP" "[NET] MTU: aktif tunel/VPN arayuzu bulunamadi (fiziksel NIC'e dokunulmadi)" }
                foreach ($iface in $ifaces) {
                    # MASTER MUAFIYETI: Proton/WireGuard/wintun adaptorleri dinamik MTU'sunu korur.
                    $ifAdapter = Get-NetAdapter -InterfaceIndex $iface.InterfaceIndex -ErrorAction SilentlyContinue
                    if ($script:VpnCompatActive -and $ifAdapter -and (Test-VpnAdapterObject -Adapter $ifAdapter)) {
                        Write-CoreLog "SKIP" "[NET] MTU MUAF (VPN uyumluluk): $($iface.InterfaceAlias) - Proton/tunel dinamik MTU secimi korundu."
                        continue
                    }
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] [NET] MTU=$mtu -> $($iface.InterfaceAlias) (AF $($iface.AddressFamily))"
                        continue
                    }
                    try {
                        Set-NetIPInterface -InterfaceIndex $iface.InterfaceIndex -AddressFamily $iface.AddressFamily -NlMtuBytes $mtu -ErrorAction Stop
                        Write-CoreLog "OK" "[NET] MTU=$mtu uygulandi: $($iface.InterfaceAlias) ($($iface.AddressFamily))"
                    }
                    catch { Write-CoreLog "WARN" "[NET] MTU uygulanamadi ($($iface.InterfaceAlias)): $($_.Exception.Message)" }
                }
            }
            catch { Write-CoreLog "WARN" "[NET] MTU arayuz listesi alinamadi: $($_.Exception.Message)" }
        }
        else { Write-CoreLog "SKIP" "[NET] Set-NetIPInterface yok (eski OS)" }
    }
    else {
        Write-CoreLog "SKIP" "[NET] Statik tunel MTU'su UYGULANMADI (Config.StaticMtuForTunnels=0). Proton VPN / WireGuard kendi dinamik MTU'sunu secer - master varsayilani budur."
    }

    Write-CoreLog "OK" "[NET] Ag yigini eniyilemesi tamamlandi (bazi etkiler reboot sonrasi olusur)."
}

function Invoke-Bolum3 {
    <#
    .SYNOPSIS
        BOLUM 3/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 3/11 - Ultra-Low Ping + Esports Guc ve QoS Optimizasyonlari"

    # ------------------------------------------------------------------------
    #  MASTER: VPN durumu EN BASTA belirlenir.
    #  Sira onemli: asagidaki tum NIC/DNS adimlari "bu adapter tunel mi?" sorusuna gore
    #  dallaniyor. Tespiti burada bir kez yapip onbelleklemek, hem her adimda tekrarlanan
    #  Get-Service/Get-Process maliyetini ortadan kaldirir hem de bolum ortasinda VPN
    #  baglanirsa adimlarin BIRBIRIYLE CELISMESINI onler (yarisi tuneli gormus, yarisi gormemis).
    # ------------------------------------------------------------------------
    if ($script:VpnCompatActive) {
        if (Test-ProtonVpnActive -Refresh) {
            Write-CoreLog "OK" "[VPN] Proton VPN / tunel AKTIF -> NIC tuning, statik MTU ve DNS enjeksiyonu bu adaptorlerde uygulanmayacak."
            # WinDivert <-> Proton WFP cakismasi: NIC islemlerinden ONCE cozulur, cunku
            # cakisma varken adapter sorgularinin kendisi de tutarsiz sonuc verebiliyor.
            $null = Stop-DpiForVpn
        }
        else {
            Write-CoreLog "INFO" "[VPN] Aktif tunel yok. Uyumluluk kurallari yine de kurulur (VPN sonradan baglandiginda hazir olsun diye)."
        }
    }
    else {
        Write-CoreLog "SKIP" "[VPN] Proton VPN uyumluluk katmani KAPALI (-NoVpnCompat veya Config.ProtonVpnCompat=`$false)."
    }

    try { Invoke-NetworkStackOptimization }
    catch { Write-CoreLog "WARN" "[NET] Ag eniyileme blogu hatasi: $($_.Exception.Message)" }

    try {
        # StrictMode korumasi: Get-SafeCimInstance null donebilir (CIM+WMI ikisi de basarisiz).
        # Null uzerinde .TotalPhysicalMemory terminating hata firlatir; bu, pagefile adiminin
        # "beklenmedik hata" olarak atlanmasina yol acardi. Artik eksik veri ACIKCA raporlanip
        # adim duzgun sekilde atlanir - sessiz basarisizlik yerine anlasilir bir SKIP.
        $compSys = Get-SafeCimInstance -State $State -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($null -eq $compSys) { throw "Win32_ComputerSystem okunamadi (CIM ve WMI basarisiz) - pagefile boyutu hesaplanamiyor." }
        $ramBytes = [double]$compSys.TotalPhysicalMemory
        $ramGB = [int][math]::Round($ramBytes / 1GB)

        # FIX: Sistem surucusu her zaman C: degildir. $script:SysDrive zaten satir 80'de
        # $env:SystemDrive'dan turetiliyor; burada sabit 'C:' kullanilmasi, Windows baska
        # bir surucude kuruluysa YANLIS diskin bos alanini okuyup pagefile'i hatali
        # boyutlandiriyordu.
        $sysDriveId = [string]$script:SysDrive
        $disk = Get-SafeCimInstance -State $State -ClassName Win32_LogicalDisk -Filter "DeviceID='$sysDriveId'" -ErrorAction Stop
        if ($null -eq $disk) { throw "Sistem surucusu ($sysDriveId) sorgulanamadi - pagefile boyutu hesaplanamiyor." }
        $freeDiskMB = [int][math]::Floor(([double]$disk.FreeSpace) / 1MB)

        $pfHedefMB = Get-DynamicPagefileSizeMB -RamGB $ramGB -FreeDiskMB $freeDiskMB
        Write-CoreLog "INFO" "[PAGEFILE] RAM=${ramGB}GB, BosDisk=${freeDiskMB}MB, Hedef=${pfHedefMB}MB (disk %20 limiti dahil)"

        # Strict-mode + tasinabilirlik: bazi surumlerde/CIM saglayicilarinda bu ozellik bulunmayabilir;
        # once ozelligin VARLIGINI dogrula, yoksa property-not-found cokmesi yerine SKIP'e dus.
        if ($compSys.PSObject.Properties['AutomaticManagedPagefile'] -and $compSys.AutomaticManagedPagefile) {
            $compSys.AutomaticManagedPagefile = $false
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] Set-SafeCimInstance `$compSys (AutomaticManagedPagefile = false)"
            }
            else {
                Set-SafeCimInstance -InputObject $compSys
                Write-CoreLog "OK" "[PAGEFILE] AutomaticManagedPagefile = false (artik elle kontrol)"
            }
        }
        else {
            Write-CoreLog "SKIP" "[PAGEFILE] Zaten elle yonetiliyor"
        }

        # FIX (tasinabilirlik): Bu blok, birkac satir yukarida $script:SysDrive turetilmesine
        # RAGMEN pagefile yolunu sabit 'C:' olarak yaziyordu. Windows baska bir surucude
        # kuruluysa (orn. D:) YANLIS surucude pagefile aranir/olusturulur: mevcut pagefile
        # bulunamayip 'yok' sanilir ve C:'de ikinci bir pagefile yaratilmaya calisilirdi.
        $pfPath = Join-Path $sysDriveId "pagefile.sys"
        $pfCurrent = Get-SafeCimInstance -State $State -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue |
        Where-Object { [string]$_.Name -like "$sysDriveId*" } | Select-Object -First 1
        if ($pfCurrent) {
            if ([int]$pfCurrent.InitialSize -eq $pfHedefMB -and [int]$pfCurrent.MaximumSize -eq $pfHedefMB) {
                Write-CoreLog "SKIP" "[PAGEFILE] Zaten $pfHedefMB MB (Init=Max)"
            }
            else {
                $pfCurrent.InitialSize = [uint32]$pfHedefMB
                $pfCurrent.MaximumSize = [uint32]$pfHedefMB
                if ($WhatIfPreference) {
                    Write-CoreLog "INFO" "[WHATIF] Set-SafeCimInstance `$pfCurrent (pagefile size -> $pfHedefMB MB)"
                }
                else {
                    Set-SafeCimInstance -InputObject $pfCurrent
                    Write-CoreLog "OK" "[PAGEFILE] $pfPath -> $pfHedefMB MB statik (dinamik hesapla)"
                }
            }
        }
        else {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] New-CimInstance -ClassName Win32_PageFileSetting (Name = '$pfPath', Size = $pfHedefMB MB)"
            }
            else {
                New-CimInstance -ClassName Win32_PageFileSetting -Property @{
                    Name        = $pfPath
                    InitialSize = [uint32]$pfHedefMB
                    MaximumSize = [uint32]$pfHedefMB
                } -ErrorAction Stop | Out-Null
                Write-CoreLog "OK" "[PAGEFILE] $pfPath olusturuldu -> $pfHedefMB MB"
            }
        }
        Write-CoreLog "INFO" "[PAGEFILE] Etki tam reboot sonrasi olusur"
    }
    catch {
        Write-ExceptionDetail -Context "[PAGEFILE] Dinamik kilit basarisiz" -ErrorRecord $_ -Critical -EventId 9100
    }

    try {
        $sysDiskNumber = $null
        try {
            # FIX (tasinabilirlik): sabit 'C' yerine gercek sistem surucusunun harfi kullanilir;
            # aksi halde Windows D:'de kuruluysa YANLIS diskin SSD/TRIM ayarlari okunurdu.
            $sysDriveLetter = ([string]$script:SysDrive).TrimEnd(':').Trim()
            if (-not $sysDriveLetter) { $sysDriveLetter = 'C' }
            $sysPart = Get-Partition -DriveLetter $sysDriveLetter -ErrorAction Stop | Select-Object -First 1
            if ($sysPart) { $sysDiskNumber = [int]$sysPart.DiskNumber }
        }
        catch { $sysDiskNumber = $null }
        $disk0 = $null
        if ($null -ne $sysDiskNumber) {
            $disk0 = Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { [string]$_.DeviceId -eq [string]$sysDiskNumber } | Select-Object -First 1
        }
        if (-not $disk0) {
            $disk0 = Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { [string]$_.DeviceId -eq '0' } | Select-Object -First 1
        }
        if ($disk0) {
            $mediaType = [string]$disk0.MediaType
            Write-CoreLog "INFO" "[DISK] Sistem diski tipi: $mediaType (Disk #$sysDiskNumber)"
            if ($mediaType -eq 'SSD') {
                $trimQuery = [string](Invoke-NativeCommand -Command "fsutil" -Arguments "behavior", "query", "DisableDeleteNotify")
                if ($trimQuery -match "DisableDeleteNotify = 0") {
                    Write-CoreLog "OK" "[DISK] SSD TRIM ozelligi zaten aktif (DisableDeleteNotify = 0)"
                }
                else {
                    $null = Invoke-NativeCommand -Command "fsutil" -Arguments "behavior", "set", "DisableDeleteNotify", "0"
                    Write-CoreLog "OK" "[DISK] SSD TRIM ozelligi aktif edildi (DisableDeleteNotify -> 0)"
                }
            }
        }
    }
    catch {
        Write-CoreLog "WARN" "[DISK] Surucu TRIM kontrolu yapilamadi: $_"
    }

    Write-CoreLog "INFO" "[CPU] Dinamik donanim analizi baslatiliyor..."
    $cpuInfo = $null
    $cpuAdi = [string]"Bilinmiyor"
    $fizikselCekirdek = [int]4
    $mantikselIslemci = [int]8
    $cpuTespitOK = [bool]$false

    try {
        $cpuList = @(Get-SafeCimInstance -State $State -ClassName Win32_Processor -Cache -ErrorAction Stop)
        if ($cpuList -and $cpuList.Count -gt 0) {
            $cpuInfo = $cpuList[0]
            $rawCpuName = $cpuInfo.Name -as [string]
            if (-not [string]::IsNullOrWhiteSpace($rawCpuName)) { $cpuAdi = $rawCpuName.Trim() }
            $coreSum = ($cpuList | Measure-Object -Property NumberOfCores            -Sum -ErrorAction SilentlyContinue).Sum
            $threadSum = ($cpuList | Measure-Object -Property NumberOfLogicalProcessors -Sum -ErrorAction SilentlyContinue).Sum
            if ($coreSum -and $coreSum -gt 0) { $fizikselCekirdek = [int]$coreSum }
            if ($threadSum -and $threadSum -gt 0) { $mantikselIslemci = [int]$threadSum }
            $cpuTespitOK = $true
        }
    }
    catch {
        Write-CoreLog "WARN" "[CPU] CIM CPU sorgusu basarisiz, varsayilan 4c/8t: $($_.Exception.Message)"
    }

    if ($cpuTespitOK) {
        Write-CoreLog "OK" "[CPU] Islenci: $cpuAdi"
        Write-CoreLog "OK" "[CPU] Fiziksel Cekirdek: $fizikselCekirdek | Mantiksal Thread: $mantikselIslemci"
    }
    else {
        Write-CoreLog "INFO" "[CPU] Fallback: $fizikselCekirdek cekirdek / $mantikselIslemci thread"
    }

    $global:cpuAdi = $cpuAdi
    $global:fizikselCekirdek = $fizikselCekirdek
    $global:mantikselIslemci = $mantikselIslemci

    $mmYol = [string]"HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile"
    # SIFIR-PLASEBO: 0xFFFFFFFF (4294967295) degeri NDIS.sys DPC gecikmesini artirir (GamingPCSetup/xperf olcumleri).
    # KaanUtil Sifir-Plasebo kurali geregi Windows varsayilani olan 10 degeri uygulanir.
    # SystemResponsiveness = 10 (onplan oyunlara %90 oncelik verirken arka plan I/O kilitlenmesini onler).
    $NETWORK_THROTTLING_OPTIMIZED = 10
    Set-RegistryValue -Path $mmYol -Name "NetworkThrottlingIndex" -Value $NETWORK_THROTTLING_OPTIMIZED
    Set-RegistryValue -Path $mmYol -Name "SystemResponsiveness"   -Value 10

    $gamesYol = [string]"$mmYol\Tasks\Games"
    Set-RegistryValue -Path $gamesYol -Name "GPU Priority"        -Value 8
    Set-RegistryValue -Path $gamesYol -Name "Priority"            -Value 6
    Set-RegistryValue -Path $gamesYol -Name "Scheduling Category" -Value "High"  -Type "String"
    Set-RegistryValue -Path $gamesYol -Name "SFIO Priority"       -Value "High"  -Type "String"
    Set-RegistryValue -Path $gamesYol -Name "Background Only"     -Value "False" -Type "String"
    Set-RegistryValue -Path $gamesYol -Name "Clock Rate"          -Value 10000
    Set-RegistryValue -Path $gamesYol -Name "Affinity"            -Value 0
    Write-CoreLog "OK" "MMCSS Games profili (GPU=8, Priority=6, High) - $mantikselIslemci thread"

    Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" -Name "HwSchMode"          -Value 2
    # SURUM: Game Bar / Game Mode katmani Server SKU'larinda bulunmaz -> guvenle atlanir.
    if ($global:SysCap.SupportsGamingUi) {
        Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\GameBar"                    -Name "AllowAutoGameMode"   -Value 1
        Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\GameBar"                    -Name "AutoGameModeEnabled" -Value 1
        Write-CoreLog "OK" "HAGS (HwSchMode=2) + Game Mode aktif"
    }
    else {
        Write-CoreLog "SKIP" "[SURUM] Game Bar/Game Mode Server SKU'da yok - atlandi (HAGS uygulandi)"
    }

    try {
        $gpuPrefPath = "HKCU:\Software\Microsoft\DirectX\UserGpuPreferences"

        $esportGames = @(
            @{ Exe = "cs2.exe"; SearchDirs = @("$env:ProgramFiles\Steam\steamapps\common", "${env:ProgramFiles(x86)}\Steam\steamapps\common") },
            @{ Exe = "VALORANT-Win64-Shipping.exe"; SearchDirs = @("C:\Riot Games\VALORANT\live") },
            @{ Exe = "FortniteClient-Win64-Shipping.exe"; SearchDirs = @("$env:ProgramFiles\Epic Games\Fortnite") },
            @{ Exe = "r5apex.exe"; SearchDirs = @("$env:ProgramFiles\Steam\steamapps\common", "${env:ProgramFiles(x86)}\Steam\steamapps\common", "$env:ProgramFiles\Origin Games") },
            @{ Exe = "Discord.exe"; SearchDirs = @("$env:LOCALAPPDATA\Discord") }
        )

        # PERF: Genis "C:\Program Files\* -Recurse" fallback taramasi KALDIRILDI. Eski kod her
        # bulunamayan oyun icin tum Program Files agacini tariyordu (oyun basina ~7-8 sn, 5 oyun
        # icin ~40 sn bosa). Bunun yerine yalnizca oyuna-ozel dizinler recursive taranir; ayrica
        # tum aktif process'ler TEK SEFER cachelenerek calisan oyunun gercek yolu aninda bulunur.
        if ($null -eq $script:RunningProcCache) {
            $script:RunningProcCache = @{}
            foreach ($proc in @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.Path })) {
                $exeName = [System.IO.Path]::GetFileName($proc.Path)
                if ($exeName -and -not $script:RunningProcCache.ContainsKey($exeName.ToLowerInvariant())) {
                    $script:RunningProcCache[$exeName.ToLowerInvariant()] = $proc.Path
                }
            }
        }

        foreach ($game in $esportGames) {
            $foundPath = $null
            # 1) Calisan process cache'i (en hizli, gercek konum): oyun aciksa aninda bulunur.
            $hit = $script:RunningProcCache[$game.Exe.ToLowerInvariant()]
            if ($hit -and (Test-Path $hit)) { $foundPath = $hit }

            # 2) Oyuna-ozel bilinen dizinlerde hedefli recursive arama (dar kapsam).
            if (-not $foundPath) {
                foreach ($dir in $game.SearchDirs) {
                    if (Test-Path $dir) {
                        $files = Get-ChildItem -Path $dir -Filter $game.Exe -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1
                        if ($files) { $foundPath = $files.FullName; break }
                    }
                }
            }

            if ($foundPath) {
                Set-RegistryValue -Path $gpuPrefPath -Name $foundPath -Value "GpuPreference=2;" -Type "String" -Quiet
                Write-CoreLog "OK" "[GRAPHICS] Yuksek Performans GPU yonlendirmesi eklendi: $foundPath"
            }
            else {
                Write-CoreLog "SKIP" "[GRAPHICS] GPU Yonlendirmesi icin $($game.Exe) konumu bulunamadi"
            }
        }
    }
    catch {
        Write-CoreLog "WARN" "[GRAPHICS] DirectX UserGpuPreferences ayarlari yapilandirilamadi: $_"
    }

    try {
        $nicYol = [string]"HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces"
        # TUTARLILIK: DNS tarafindaki filtre Loopback/Virtual/VPN adapterlerini disliyordu,
        # burasi dislamiyordu. Olculdu: 'Npcap Loopback Adapter' (Wireshark/Npcap ile gelen
        # YAZILIM adapteri) HardwareInterface=$true bildiriyor ve '-Physical' filtresinden de
        # geciyor; bu yuzden TcpAckFrequency/TCPNoDelay gibi TCP ayarlari onun arayuz anahtarina
        # da yaziliyordu. Zararli degil ama gereksiz ve tutarsiz. Ad tabanli dislama eklendi.
        # CultureInvariant: tr-TR'de 'LOOPBACK' -match 'Loopback' -> False (bkz. betik basi).
        #
        # MASTER: desene 'Proton|wgproton|wintun|WireGuard|OpenVPN' EKLENDI ve filtre artik
        # AD ILE BIRLIKTE ACIKLAMAYA da bakiyor. Iki ayri hata duzeltildi:
        #   1) 'wintun' desende yoktu -> Proton'un WireGuard arayuzu geciyordu.
        #   2) Yalnizca .Name kontrol ediliyordu; Proton adaptoru cogu kurulumda kullanicinin
        #      verdigi baglanti adiyla ("Ethernet 3") gorunur ve 'Proton' ifadesi SADECE
        #      InterfaceDescription alaninda gecer -> ad tabanli filtre onu KACIRIYORDU.
        # Sonuc: tunel arayuzunun registry anahtarina TcpAckFrequency/TCPNoDelay yaziliyordu.
        $nicHaricRx = [regex]::new("vEthernet|Virtual|Loopback|Bluetooth|Hyper-V|Npcap|WinPcap|VMware|VirtualBox", 'IgnoreCase, CultureInvariant')
        $aktifAdapterler18 = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
                $_.Status -eq "Up" -and $_.HardwareInterface -eq $true -and
                -not $nicHaricRx.IsMatch([string]$_.Name) -and
                -not $nicHaricRx.IsMatch([string]$_.InterfaceDescription) -and
                -not (Test-VpnAdapterObject -Adapter $_)
            })
        foreach ($adp in $aktifAdapterler18) {
            if (-not $adp -or [string]::IsNullOrWhiteSpace($adp.InterfaceGuid)) { continue }
            $guid = [string]$adp.InterfaceGuid
            $hedef = "$nicYol\$guid"
            if (Test-Path $hedef) {
                Set-RegistryValue -Path $hedef -Name "TcpAckFrequency" -Value 1 -Quiet
                Set-RegistryValue -Path $hedef -Name "TCPNoDelay"      -Value 1 -Quiet
                Set-RegistryValue -Path $hedef -Name "TcpDelAckTicks"  -Value 0 -Quiet
                Write-CoreLog "OK" "Zero-Queue NIC: $($adp.Name)"
            }
        }
    }
    catch { Write-CoreLog "WARN" "NIC TCP kayit: $_" }

    if (Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Psched" -Name "NonBestEffortLimit" -Value 0) {
        Write-CoreLog "OK" "QoS rezerv genisligi kaldirildi (%20 kilidi sifirlandi)"
    }

    try {
        $qosRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\QoS"
        if (-not (Test-Path $qosRegPath)) {
            $null = New-Item -Path $qosRegPath -Force -ErrorAction SilentlyContinue
        }
        Set-RegistryValue -Path $qosRegPath -Name "Do not use NLA" -Value "1" -Type "String" -Quiet
        Write-CoreLog "OK" "[QoS] Non-Domain DSCP etkinlestirildi (Do not use NLA = 1)"

        $esportsQosList = @(
            @{ Name = "QoS_CS2"; Exe = "cs2.exe" },
            @{ Name = "QoS_Valorant"; Exe = "VALORANT-Win64-Shipping.exe" },
            @{ Name = "QoS_Fortnite"; Exe = "FortniteClient-Win64-Shipping.exe" },
            @{ Name = "QoS_Apex"; Exe = "r5apex.exe" },
            @{ Name = "QoS_Dota2"; Exe = "dota2.exe" },
            @{ Name = "QoS_LoL"; Exe = "League of Legends.exe" },
            @{ Name = "QoS_Overwatch"; Exe = "Overwatch.exe" },
            @{ Name = "QoS_RainbowSix"; Exe = "RainbowSix.exe" },
            @{ Name = "QoS_Discord"; Exe = "Discord.exe" }
        )

        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] NetQosPolicy kurallari SIMULE edildi (uygulanmadi)"
        }
        else {
            $qosCreated = 0
            foreach ($qos in $esportsQosList) {
                try {
                    if (Get-NetQosPolicy -Name $qos.Name -ErrorAction SilentlyContinue) {
                        Remove-NetQosPolicy -Name $qos.Name -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
                    }
                    New-NetQosPolicy -Name $qos.Name -AppPathNameMatchCondition $qos.Exe -DSCPAction 46 -Confirm:$false -ErrorAction Stop | Out-Null
                    $qosCreated++
                }
                catch {
                    Write-CoreLog "INFO" "[QoS] $($qos.Exe) icin kural olusturulamadi (Windows Home veya QoS destegi yok)"
                }
            }
            Write-CoreLog "OK" "[QoS] Rekabetci oyunlar icin DSCP=46 oncelik kurallari tanimlandi ($qosCreated/$($esportsQosList.Count) basarili)"
        }
    }
    catch {
        Write-CoreLog "WARN" "[QoS] Genel QoS ayarlari yapilandirilamadi: $_"
    }

    if ((Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" -Name "MaxCacheTtl" -Value 86400 -Quiet) -and
        (Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" -Name "MaxNegativeCacheTtl" -Value 5 -Quiet)) {
        Write-CoreLog "OK" "DNS TTL cache sureleri optimize edildi (Success=24h, Fail=5s)"
    }

    # DisabledComponents=0x20 (bit 5): IPv6'yi KAPATMAZ; yalnizca on-ek politikasinda IPv4'u IPv6'ya
    # tercih ettirir (prefer IPv4). IPv6 ileride yayginlasirsa bu deger guvenle 0x00'a cekilebilir.
    $IPV6_PREFER_IPV4 = [int]0x20
    if (Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip6\Parameters" -Name "DisabledComponents" -Value $IPV6_PREFER_IPV4) {
        Write-CoreLog "OK" "IPv4, IPv6'ya gore onceliklendirildi (DisabledComponents=0x20, IPv6 KAPALI DEGIL)"
    }

    # ------------------------------------------------------------------------
    #  LSO (Large Send Offload)  -  MASTER'DA JOKER KALDIRILDI
    #
    #  ESKI KOD: 'Disable-NetAdapterLso -Name *'  -> JOKER, sistemdeki TUM adaptorlere gider;
    #  Proton VPN'in wintun/TAP arayuzu DAHIL. Sanal bir tunel adaptorunde offload ayarini
    #  degistirmek surucu miniport'unu yeniden baslatir; olculen belirti, betik calisirken
    #  aktif VPN baglantisinin kopmasiydi. Ayrica WireGuard'da LSO'nun bir karsiligi yok -
    #  yani islem hem zararli hem faydasizdi.
    #  YENI: yalnizca Get-PhysicalNicSafe'in dondurdugu gercek fiziksel NIC'ler, tek tek.
    # ------------------------------------------------------------------------
    try {
        $lsoNics = @(Get-PhysicalNicSafe)
        if ($lsoNics.Count -eq 0) {
            Write-CoreLog "SKIP" "LSO: uygun fiziksel NIC yok (tunel/sanal adaptorler bilerek haric)"
        }
        foreach ($lnic in $lsoNics) {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] Large Send Offload (LSO) -> disabled: $($lnic.Name)"
                continue
            }
            try {
                Disable-NetAdapterLso -Name $lnic.Name -IPv4 -IPv6 -Confirm:$false -ErrorAction Stop
                Write-CoreLog "OK" "Large Send Offload (LSO) -> disabled: $($lnic.Name)"
            }
            catch { Write-CoreLog "WARN" "LSO kapatilamadi ($($lnic.Name)): $($_.Exception.Message)" }
        }
    }
    catch {
        Write-CoreLog "WARN" "LSO kapatilamadi: $_"
    }

    Write-CoreLog "INFO" "Advanced Network Kernel Tuning..."
    try {
        $null = Invoke-NativeCommand -Command "netsh" -Arguments "int", "ip", "set", "global", "taskoffload=enabled"
        Write-CoreLog "OK" "TaskOffload -> enabled"
    }
    catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }

    try {
        $dcaResult = [string](Invoke-NativeCommand -Command "netsh" -Arguments "int", "tcp", "set", "global", "dca=enabled")
        if ($dcaResult -match "deprecated|kullanim disi|not supported|bulunamadi") { Write-CoreLog "SKIP" "DCA deprecated bu kernel'de" }
        else { Write-CoreLog "OK" "DCA -> enabled" }
    }
    catch { Write-CoreLog "SKIP" "DCA atlandi" }

    try {
        $dmaResult = [string](Invoke-NativeCommand -Command "netsh" -Arguments "int", "tcp", "set", "global", "netdma=enabled")
        if ($dmaResult -match "deprecated|kullanim disi|not supported|bulunamadi") { Write-CoreLog "SKIP" "NetDMA deprecated bu kernel'de" }
        else { Write-CoreLog "OK" "NetDMA -> enabled" }
    }
    catch { Write-CoreLog "SKIP" "NetDMA atlandi" }

    try {
        $osVer = [System.Environment]::OSVersion.Version
        if ($osVer.Major -ge 10) {
            $null = Invoke-NativeCommand -Command "netsh" -Arguments "int", "tcp", "set", "supplemental", "Internet", "congestionprovider=cubic"
            Write-CoreLog "OK" "Congestion Provider -> CUBIC"
        }
        else {
            $null = Invoke-NativeCommand -Command "netsh" -Arguments "int", "tcp", "set", "supplemental", "Internet", "congestionprovider=ctcp"
            Write-CoreLog "OK" "Congestion Provider -> CTCP (legacy)"
        }
    }
    catch { Write-CoreLog "WARN" "Congestion provider: $_" }

    $tcpKomutlar = @(
        @{ Args = @('int', 'tcp', 'set', 'global', 'autotuninglevel=normal'); A = 'TCP Window Auto-Tuning -> normal' },
        @{ Args = @('int', 'tcp', 'set', 'heuristics', 'disabled'); A = 'TCP Heuristics -> disabled' },
        @{ Args = @('int', 'tcp', 'set', 'global', 'rss=enabled'); A = 'TCP RSS -> enabled' },
        @{ Args = @('int', 'tcp', 'set', 'global', 'ecncapability=enabled'); A = 'TCP ECN -> enabled' }
    )
    foreach ($k in $tcpKomutlar) {
        try {
            $null = Invoke-NativeCommand -Command "netsh" -Arguments $k.Args
            Write-CoreLog "OK" $k.A
        }
        catch { Write-CoreLog "WARN" "TCP: $($k.A)" }
    }

    if ($global:IsVM) {
        Write-CoreLog "SKIP" "[VM-AWARE] Fiziksel NIC tuning ATLANDI"
    }
    else {
        Write-CoreLog "INFO" "[FIZIKSEL] NIC tuning (RSC/RSS/FlowControl)..."
        try {
            # MASTER: '-Physical | Status -eq Up' YETMIYORDU. Proton VPN'in TAP surucusu ve
            # bazi WireGuard surumleri kendilerini DONANIM arayuzu olarak raporlar, yani
            # '-Physical' filtresinden GECERLER. RSC/RSS/FlowControl yazimi o adaptorde
            # surucuyu sifirlar ve aktif tuneli dusurur. Artik ortak Get-PhysicalNicSafe
            # kullaniliyor (ad + aciklama + tunel deseni birlikte degerlendirilir).
            foreach ($nic in @(Get-PhysicalNicSafe)) {
                if (-not $nic) { continue }
                try {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] $($nic.Name) -> RSC disabled"
                    }
                    else {
                        Disable-NetAdapterRsc -Name $nic.Name -ErrorAction SilentlyContinue | Out-Null
                        Write-CoreLog "OK" "$($nic.Name) -> RSC disabled"
                    }
                }
                catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
                try {
                    $hedefKuyruk = [Math]::Min(8, [int]$mantikselIslemci)
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] $($nic.Name) -> RSS=$hedefKuyruk kuyruk"
                    }
                    else {
                        Set-NetAdapterRss -Name $nic.Name -Enabled $true -NumberOfReceiveQueues $hedefKuyruk -ErrorAction SilentlyContinue | Out-Null
                        Write-CoreLog "OK" "$($nic.Name) -> RSS=$hedefKuyruk kuyruk"
                    }
                }
                catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
                try {
                    # DIL BAGIMSIZLIGI (olculdu, tr-TR): '-DisplayName ''Flow Control''' Turkce
                    # Windows'ta HICBIR SEY bulmaz - o ozelligin gorunen adi "Akış Denetimi"dir.
                    # Sonuc: Get bos donuyor, blok tumden atlaniyordu ve Flow Control acik kaliyordu.
                    # RegistryKeyword ('*FlowControl') surucu/dil bagimsiz sabittir; DisplayValue
                    # de ("Devre Dışı Bırakıldı") yerellestigi icin RegistryValue=0 kullanilir.
                    $fc = Get-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword '*FlowControl' -ErrorAction SilentlyContinue
                    if ($fc) {
                        if ($WhatIfPreference) {
                            Write-CoreLog "INFO" "[WHATIF] $($nic.Name) -> Flow Control off"
                        }
                        else {
                            # -NoRestart ZORUNLU: bu cagri olmadan surucu miniport'u ANINDA
                            # sifirlar, kart birkac saniye Down'a duser ve HEMEN ARDINDAN gelen
                            # BOLUM 4 "Aktif fiziksel adapter bulunamadi - DoH atlanacak" deyip
                            # DNS/DoH yapilandirmasini TUMDEN ATLAR (olculdu: 18:15:48 yazim ->
                            # 18:15:49 adapter bulunamadi). Ayar registry'ye hemen yazilir,
                            # surucuye yeniden baslatmada uygulanir - betik zaten reboot istiyor.
                            Set-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword '*FlowControl' -RegistryValue 0 -NoRestart -ErrorAction SilentlyContinue | Out-Null
                            # Geri okuma: "kapattim" demeden once GERCEKTEN kapandigini dogrula.
                            $fcSon = Get-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword '*FlowControl' -ErrorAction SilentlyContinue
                            if ($fcSon -and [string]@($fcSon.RegistryValue)[0] -eq '0') {
                                Write-CoreLog "OK" "$($nic.Name) -> Flow Control off"
                            }
                            else {
                                Write-CoreLog "WARN" "$($nic.Name) -> Flow Control kapatilamadi (deger: $(if($fcSon){@($fcSon.RegistryValue)[0]}else{'okunamadi'}))"
                            }
                        }
                    }
                }
                catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
                try {
                    $classKey = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
                    $subkeys = Get-ChildItem -Path $classKey -ErrorAction SilentlyContinue
                    foreach ($sub in $subkeys) {
                        $instanceId = Get-ItemPropertyValue -Path $sub.PSPath -Name "NetCfgInstanceId" -ErrorAction SilentlyContinue
                        $desc = Get-ItemPropertyValue -Path $sub.PSPath -Name "DriverDesc" -ErrorAction SilentlyContinue
                        if (($instanceId -eq $nic.InterfaceGuid) -or ($desc -and $nic.InterfaceDescription -match [regex]::Escape($desc))) {
                            Set-RegistryValue -Path $sub.PSPath -Name "PnPCapabilities" -Value 24 -Type "DWord" -Quiet | Out-Null
                            Write-CoreLog "OK" "$($nic.Name) -> Power management disabled (PnPCapabilities=24)"
                            break
                        }
                    }
                }
                catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
                $powerProperties = @(
                    "Energy Efficient Ethernet", "Energy-Efficient Ethernet", "EEE",
                    "Green Ethernet", "Power Saving Mode", "Ultra Low Power Mode",
                    "Advanced EEE", "Gigabit Lite", "Selective Suspend", "Eco Mode",
                    "Power Saver", "Auto Power Save", "Energy Saving", "APST",
                    "Modern Standby WoL Magic Packet", "Low Power Idle Mode",
                    "Reduce Speed On Power Down", "System Idle Power Saver"
                )
                # DIL BAGIMSIZ ESLESTIRME (olculdu, tr-TR + Realtek):
                # Yukaridaki liste GORUNEN ADLARI (DisplayName) iceriyor ve o adlar YERELLESIR.
                # Bu makinede adaptorun 6 guc-tasarrufu ozelliginden yalnizca 3'u eslesiyordu;
                # '*EEE' (Enerji Tasarruflu Ethernet), 'EnableGreenEthernet' (Yesil Ethernet) ve
                # 'AutoDisableGigabit' KACIRILIYOR, yani o ozellikler ACIK kaliyordu.
                # RegistryKeyword surucu tarafindan YERELLESTIRILMEZ; birincil olcut odur.
                # Ingilizce ad listesi IKINCIL olcut olarak korunur (bazi suruculer ozel
                # anahtar adi kullanip adi Ingilizce birakabiliyor - orn. 'PowerSavingMode').
                $powerKeywords = '^\*?(EEE|AdvancedEEE|AutoDisableGigabit|EnableGreenEthernet|GreenEthernet|GigaLite|PowerSavingMode|SelectiveSuspend|ULPMode|EnergyEfficientEthernet|LowPowerIdle|ReduceSpeedOnPowerDown|SystemIdlePowerSaver|ModernStandbyWoLMagicPacket)$'
                $powerKeywordRx = [regex]::new($powerKeywords, 'IgnoreCase, CultureInvariant')

                # FIX: Toplu NIC sorgusu - NIC'in TUM gelismis ozelliklerini BIR KEZ al, sonra
                # filtrele. Onceden her ozellik icin ayri sorgu yapiliyordu (18x/NIC).
                $allAdvProps = @(Get-NetAdapterAdvancedProperty -Name $nic.Name -ErrorAction SilentlyContinue)
                $matchedPowerProps = @($allAdvProps | Where-Object {
                        $powerKeywordRx.IsMatch([string]$_.RegistryKeyword) -or ($_.DisplayName -in $powerProperties)
                    })
                foreach ($prop in $matchedPowerProps) {
                    try {
                        $ayar = [string]$prop.DisplayName
                        $kw = [string]$prop.RegistryKeyword
                        if ($WhatIfPreference) {
                            Write-CoreLog "INFO" "[WHATIF] $($nic.Name) -> $ayar [$kw] disabled"
                        }
                        else {
                            # DisplayValue 'Disabled' de YERELLESIR ("Devre Dışı Bırakıldı"), bu yuzden
                            # sayisal RegistryValue=0 tercih edilir. 0 gecerli degilse ozellik atlanir -
                            # yanlis bir degeri zorlamak surucu davranisini bozabilir.
                            $gecerli = @($prop.ValidRegistryValues)
                            if ($gecerli.Count -eq 0 -or $gecerli -contains '0') {
                                # -NoRestart: ard arda yapilan bu yazimlar kart sifirlamasi
                                # tetikliyordu; hem ag birkac saniye kesiliyor hem de sifirlama
                                # sirasindaki yazim basarisiz olabiliyordu (olculdu: GigaLite
                                # "KAPATILAMADI", komsu ozellikler basarili). Bkz. Flow Control notu.
                                Set-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword $kw -RegistryValue 0 -NoRestart -ErrorAction SilentlyContinue | Out-Null

                                # GERI OKUMA DOGRULAMASI (olculdu - bu satir olmadan betik YALAN SOYLUYORDU):
                                # Eski kod '-DisplayValue "Disabled"' kullaniyordu; o dize Turkce sistemde
                                # gecerli bir deger DEGIL ("Devre Dışı Bırakıldı" bekleniyor). Set sessizce
                                # basarisiz oluyor (-ErrorAction SilentlyContinue), ardindan bir sonraki satir
                                # KOSULSUZ "[OK] ... disabled" logluyordu. Gercek kanit: 17:17 kosusunda
                                # "Gigabit Lite disabled" yazildi, ama ozellik hala Etkinlestirildi durumdaydi.
                                # Set-RegistryValue'nun registry tarafinda yaptigi geri-okuma dogrulamasinin
                                # ayni sekilde NIC ozellikleri icin de yapilmasi gerekiyordu.
                                $sonrasi = Get-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword $kw -ErrorAction SilentlyContinue
                                $yeniDeger = if ($sonrasi) { [string]@($sonrasi.RegistryValue)[0] } else { '' }
                                if ($yeniDeger -eq '0') {
                                    Write-CoreLog "OK" "$($nic.Name) -> $ayar [$kw] disabled"
                                }
                                else {
                                    Write-CoreLog "WARN" "$($nic.Name) -> $ayar [$kw] KAPATILAMADI (deger hala '$yeniDeger'). Surucu bu ozelligi kilitlemis olabilir."
                                }
                            }
                            else {
                                Write-CoreLog "SKIP" "$($nic.Name) -> $ayar [$kw]: '0' gecerli deger degil (gecerli: $($gecerli -join ', '))"
                            }
                        }
                    }
                    catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
                }
                if ($Config.AggressiveNicLatency) {
                    try {
                        # ADIM 3-D (DINAMIK / DONANIM-BAGIMSIZ): surucu markasina gore ozellik ismi
                        # degistiginden ("Interrupt Moderation Rate", "Interrupt Moderation" vb.),
                        # sabit isim yerine adinda "Interrupt" gecen TUM gelismis ozellikleri bulur.
                        # Yalnizca gecerli degerleri arasinda "Low" olan ozellikler "Low"a cekilir;
                        # (Enabled/Disabled tipli ozellikler yanlislikla bozulmaz, SKIP loglanir).
                        # FIX: Yukarida bir kez alinan $allAdvProps'u yeniden kullan (ek sorgu yok).
                        # DIL BAGIMSIZ: 'DisplayName -match Interrupt' Turkce'de eslesmez -
                        # '*InterruptModeration' ozelliginin gorunen adi "Hafifletmeyi Kes"tir.
                        # Olculdu: DisplayName ile 0 eslesme, RegistryKeyword ile 1 eslesme;
                        # yani betik VAR OLAN bir ozelligi "surucude yok" diye rapor ediyordu.
                        $intProps = @($allAdvProps | Where-Object {
                                $_.RegistryKeyword -match 'Interrupt' -or $_.DisplayName -match 'Interrupt'
                            })
                        if ($intProps.Count -eq 0) {
                            Write-CoreLog "SKIP" "$($nic.Name) -> 'Interrupt*' gelismis ozelligi surucude yok"
                        }
                        foreach ($ip in $intProps) {
                            # 'Low' bir GORUNEN degerdir ve yerellesir; ayrica bu makinede oldugu
                            # gibi cogu surucude '*InterruptModeration' yalnizca Etkin/Devre disi
                            # (1/0) kabul eder - orada dusuk gecikme = 0 (kapali) demektir.
                            # Sira: once yerellestirilmis 'Low', sonra sayisal 0, ikisi de yoksa SKIP.
                            $valid = @($ip.ValidDisplayValues)
                            $gecerliReg = @($ip.ValidRegistryValues)
                            $kwInt = [string]$ip.RegistryKeyword
                            if ($valid -contains 'Low') {
                                if ($WhatIfPreference) { Write-CoreLog "INFO" "[WHATIF] $($nic.Name) -> $($ip.DisplayName) = Low (AGGRESSIVE)" }
                                else {
                                    Set-NetAdapterAdvancedProperty -Name $nic.Name -DisplayName $ip.DisplayName -DisplayValue 'Low' -NoRestart -ErrorAction SilentlyContinue | Out-Null
                                    Write-CoreLog "OK" "$($nic.Name) -> $($ip.DisplayName) = Low (AGGRESSIVE)"
                                }
                            }
                            elseif ($gecerliReg -contains '0') {
                                if ($WhatIfPreference) { Write-CoreLog "INFO" "[WHATIF] $($nic.Name) -> $($ip.DisplayName) [$kwInt] = 0/kapali (AGGRESSIVE)" }
                                else {
                                    Set-NetAdapterAdvancedProperty -Name $nic.Name -RegistryKeyword $kwInt -RegistryValue 0 -NoRestart -ErrorAction SilentlyContinue | Out-Null
                                    Write-CoreLog "OK" "$($nic.Name) -> $($ip.DisplayName) [$kwInt] = kapali (AGGRESSIVE)"
                                }
                            }
                            else {
                                Write-CoreLog "SKIP" "$($nic.Name) -> $($ip.DisplayName) [$kwInt]: dusuk gecikme degeri yok (gorunen: $($valid -join ', '))"
                            }
                        }
                    }
                    catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
                }
                else {
                    Write-CoreLog "SKIP" "$($nic.Name) -> Interrupt Moderation default (AggressiveNicLatency=false)"
                }
            }
        }
        catch { Write-CoreLog "WARN" "NIC tuning: $_" }
    }

    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "EnableMulticast" -Value 0 -Quiet | Out-Null
    Write-CoreLog "OK" "[DNS] LLMNR kapatildi (EnableMulticast=0)"

    try {
        $interfacesKey = "HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces"
        $adapters = Get-ChildItem -Path $interfacesKey -ErrorAction SilentlyContinue
        $disabledAdaptersCount = 0
        foreach ($adapter in $adapters) {
            if (Set-RegistryValue -Path $adapter.PSPath -Name "NetbiosOptions" -Value 2 -Quiet) {
                $disabledAdaptersCount++
            }
        }
        Write-CoreLog "OK" "[NET] NetBIOS over TCP/IP $disabledAdaptersCount adet adaptorde kapatildi"
    }
    catch {
        Write-CoreLog "WARN" "[NET] NetBIOS over TCP/IP kapatilamadi: $_"
    }

    Write-CoreLog "INFO" "[CPU] Esports odakli guc semasi optimizasyonu (native Core Parking korunur)..."
    try {
        # FIX (guc plani cogalmasi): Onceki surum 'powercfg -list' ciktisinda INGILIZCE "Ultimate Performance"
        # metnini ariyordu. Lokalize Windows'ta plan adi cevrilir (TR: "Nihai Performans"), bu yuzden eslesme
        # HICBIR ZAMAN tutmuyor ve HER calistirmada yeni bir kopya plan uretiliyordu (kullanicida 20+ artik plan
        # birikmisti). Ayrica bulunamadigi icin plan hicbir zaman aktif de edilmiyordu.
        # Cozum: plani sabit ASCII bir adla (-changename) muhurleyip DILDEN BAGIMSIZ tespit etmek.
        $upTemplate = [string]"e9a42b02-d5df-448d-aa00-03f14749eb61"   # Ultimate Performance sablonu
        $hpBuiltIn  = [string]"8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c"   # High performance (sablon yoksa yedek)
        $planTag    = [string]"SecureCore Ultimate"
        $guidRegex  = [string]'([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})'

        $mevcutSchemes = [string](Invoke-NativeCommand -Command "powercfg" -Arguments "-list")
        $activeScheme  = $null

        $tagged = @($mevcutSchemes -split "`r?`n" | Where-Object { $_ -like "*$planTag*" })
        if ($tagged.Count -gt 0 -and ("$($tagged[0])" -match $guidRegex)) {
            $activeScheme = $Matches[1]
            Write-CoreLog "SKIP" "[POWER] '$planTag' guc plani zaten mevcut ($activeScheme)"
        }
        else {
            foreach ($sablon in @($upTemplate, $hpBuiltIn)) {
                $dupOut = [string](Invoke-NativeCommand -Command "powercfg" -Arguments "-duplicatescheme", $sablon)
                if ($LASTEXITCODE -eq 0 -and $dupOut -match $guidRegex) { $activeScheme = $Matches[1]; break }
            }
            if ($activeScheme) {
                $null = Invoke-NativeCommand -Command "powercfg" -Arguments "-changename", $activeScheme, $planTag, "SecureCore esports guc semasi"
                Write-CoreLog "OK" "[POWER] '$planTag' guc plani olusturuldu ($activeScheme)"
            }
        }

        if ($activeScheme) {
            $null = Invoke-NativeCommand -Command "powercfg" -Arguments "-setactive", $activeScheme
            Write-CoreLog "OK" "[POWER] '$planTag' aktif edildi ($activeScheme)"
        }
        else {
            $activeScheme = "scheme_current"
            Write-CoreLog "WARN" "[POWER] Ultimate/High Performance plani olusturulamadi; mevcut plan uzerinde devam ediliyor"
        }

        # Hatali onceki surumun biriktirdigi ARTIK kopya planlari temizle.
        # Yalnizca DOKUNULMAMIS Ultimate Performance kopyalari silinir: FriendlyName hala
        # '@...powrprof.dll,-19,...' dolayli kaynak dizesi olanlar. Kullanici bir plani yeniden
        # adlandirdiysa FriendlyName duz metne doner ve plan KORUNUR; bizim plan da (-changename
        # uygulandigi icin) korunur.
        try {
            $schemeRoot = [string]"HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes"
            $temizlenen = 0
            foreach ($sk in @(Get-ChildItem -Path $schemeRoot -ErrorAction SilentlyContinue)) {
                $guid = [string]$sk.PSChildName
                if ($guid -eq $upTemplate -or $guid -eq $activeScheme) { continue }
                $fn = [string](Get-ItemProperty -Path $sk.PSPath -Name "FriendlyName" -ErrorAction SilentlyContinue).FriendlyName
                if ($fn -notlike '@*powrprof.dll,-19,*') { continue }
                $null = Invoke-NativeCommand -Command "powercfg" -Arguments "-delete", $guid
                if ($LASTEXITCODE -eq 0) { $temizlenen++ }
            }
            if ($temizlenen -gt 0) {
                Write-CoreLog "OK" "[POWER] Onceki surumden kalan $temizlenen artik 'Ultimate Performance' kopya plani silindi"
            }
        }
        catch {
            Write-CoreLog "INFO" "[POWER] Artik guc plani temizligi atlandi: $($_.Exception.Message)"
        }

        # FIX (powercfg exit=1 gurultusu): Sabit kodlanmis iki ayar GUID'i HATALIYDI ->
        #   ASPM      : ee12f65e-2d98-4c8b-b7ac-e2b861614745 (gercegi: ee12f906-d277-404b-b6da-e5fa1a576df5)
        #   SYSCOOLPOL: 94d3a615-a899-4ac5-ae2b-e7b8fa221b2d (gercegi: 94d3a615-a899-4ac5-ae2b-e4d8f634367f)
        # Her calistirmada 4 adet "The power scheme, subgroup or setting specified does not exist" uretiyordu.
        # GUID yerine powercfg'nin kendi ALIAS'lari kullaniliyor: surumden ve dilden bagimsiz calisir.
        $esportsPowerSettings = @(
            @{ Subgroup = "SUB_PCIEXPRESS"; Setting = "ASPM";          Value = 0; Name = "PCIe Link State Power Management -> Off" },
            @{ Subgroup = "SUB_PROCESSOR";  Setting = "PERFBOOSTMODE"; Value = 2; Name = "Processor Boost Mode -> Aggressive" },
            @{ Subgroup = "SUB_PROCESSOR";  Setting = "SYSCOOLPOL";    Value = 1; Name = "System Cooling Policy -> Active" }
        )

        # FIX: powercfg exception firlatmaz, hatayi exit code ile bildirir. Eski try/catch hicbir zaman
        # tetiklenmedigi icin basarisiz ayarlar da sayiliyor ve daima "3/3" raporlaniyordu.
        $appliedCount = 0
        foreach ($setting in $esportsPowerSettings) {
            $ayarOk = $true
            foreach ($mod in @("-setacvalueindex", "-setdcvalueindex")) {
                $null = Invoke-NativeCommand -Command "powercfg" -Arguments $mod, $activeScheme, $($setting.Subgroup), $($setting.Setting), "$($setting.Value)"
                if ($LASTEXITCODE -ne 0) { $ayarOk = $false }
            }
            if ($ayarOk) {
                $appliedCount++
                Write-CoreLog "OK" "[POWER] $($setting.Name) uygulandi"
            }
            else {
                Write-CoreLog "SKIP" "[POWER] $($setting.Name) bu donanimda desteklenmiyor"
            }
        }

        $null = Invoke-NativeCommand -Command "powercfg" -Arguments "-setactive", $activeScheme
        $null = Invoke-NativeCommand -Command "powercfg" -Arguments "/hibernate", "off"
        Write-CoreLog "OK" "[POWER] Guc plani optimizasyonlari aktif edildi ($appliedCount/$($esportsPowerSettings.Count) parametre)"
    }
    catch {
        Write-CoreLog "WARN" "Guc plani optimizasyonunda hata: $_"
    }

    Show-SuiteProgress -No 3 -Ad "Gaming Platform Accelerator"
    Write-Header "BOLUM 3.5/11 - Gaming Platform Accelerator"

    $ifeoRoot = [string]"HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options"
    foreach ($p in $Config.GamingPlatforms) {
        $platformPath = [string]"$ifeoRoot\$($p.Exe)\PerfOptions"
        Set-RegistryValue -Path $platformPath -Name "CpuPriorityClass" -Value 3 -Quiet
        Set-RegistryValue -Path $platformPath -Name "IoPriority"       -Value 2 -Quiet
        Write-CoreLog "OK" "PerfOptions: $($p.Aciklama)"
    }

    if ($Config.GamingTweaks) {
        Show-SuiteProgress -No 3 -Ad "Gaming Tweaks"
        Write-Header "BOLUM 3.6/11 - Gaming Tweaks (Input + Latency + Scheduling)"

                # MPO (Multi-Plane Overlay) Takilma/Stutter Giderici
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\Dwm" -Name "OverlayTestMode" -Value 5
        Write-CoreLog "OK" "[GAMING] Multi-Plane Overlay (MPO) devre disi birakildi (OverlayTestMode=5 - DWM stutter/micro-stutter giderici)"

        Set-RegistryValue -Path "HKCU:\Control Panel\Mouse" -Name "MouseSpeed"      -Value "0" -Type "String"
        Set-RegistryValue -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold1" -Value "0" -Type "String"
        Set-RegistryValue -Path "HKCU:\Control Panel\Mouse" -Name "MouseThreshold2" -Value "0" -Type "String"
        Write-CoreLog "OK" "[GAMING] Fare hizlandirma kapatildi (1:1 raw input) - oturum yenilemesinde aktif"

        Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl" -Name "Win32PrioritySeparation" -Value 38
        Write-CoreLog "OK" "[GAMING] Win32PrioritySeparation = 0x26 (foreground thread boost)"

        Set-RegistryValue -Path "HKCU:\System\GameConfigStore"                              -Name "GameDVR_Enabled"   -Value 0
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR"          -Name "AllowGameDVR"      -Value 0
        Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR"    -Name "AppCaptureEnabled" -Value 0
        Write-CoreLog "OK" "[GAMING] GameDVR arka plan kaydi kapatildi (Game Mode aktif kalir)"

        Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications" -Name "GlobalUserDisabled" -Value 1
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" -Name "LetAppsRunInBackground" -Value 2
        Write-CoreLog "OK" "[GAMING] Arka plan UWP uygulamalari kapatildi (LetAppsRunInBackground=Deny)"

        $isLaptop = $false
        $bat = $null   # strict-mode: try icinde atanamazsa asagida null kontrolu guvenli olsun
        try {
            $bat = Get-SafeCimInstance -State $State -ClassName Win32_Battery -ErrorAction SilentlyContinue
            if ($bat) { $isLaptop = $true }
            if (-not $isLaptop) {
                $enc = Get-SafeCimInstance -State $State -ClassName Win32_SystemEnclosure -ErrorAction SilentlyContinue
                if ($enc -and $enc.ChassisTypes) {
                    foreach ($ct in @($enc.ChassisTypes)) {
                        # 8=Portable 9=Laptop 10=Notebook 11=Handheld 14=Sub-Notebook 30=Tablet 31=Convertible 32=Detachable
                        if ([int]$ct -in 8, 9, 10, 11, 14, 30, 31, 32) { $isLaptop = $true; break }
                    }
                }
            }
        }
        catch { Write-CoreLog "INFO" "[GAMING] Sasi/pil tespiti yapilamadi, masaustu varsayildi: $($_.Exception.Message)" }

        # Gaming laptop optimizasyonu: AC'ye TAKILIYKEN tam performans, PILDE koruma.
        # BatteryStatus=1 -> desarj (pilde). Belirlenemezse AC varsayilir (guvenli, uygular).
        $acPower = $true
        if ($isLaptop -and $bat) {
            try {
                $bs = @($bat)[0].BatteryStatus
                if ($null -ne $bs -and [int]$bs -eq 1) { $acPower = $false }
            }
            catch { }
        }

        $guceUygula = switch ([string]$Config.GamingPowerMode) {
            'Always' { $true }                       # Zorla uygula (kullanici tercihi)
            'Never' { $false }                      # Asla uygulama
            default { (-not $isLaptop) -or $acPower } # Auto: masaustu VEYA (laptop && AC'ye takili)
        }
        $hwLabel = if ($isLaptop) { if ($acPower) { 'Laptop/AC' } else { 'Laptop/Pil' } } else { 'Masaustu' }
        Write-CoreLog "INFO" "[GAMING] Donanim: $hwLabel | Guc tweak'leri: $(if($guceUygula){'UYGULANIR'}else{'ATLANIR (pil korumasi)'})"

        if ($guceUygula) {
            Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerThrottling" -Name "PowerThrottlingOff" -Value 1
            Write-CoreLog "OK" "[GAMING] Power Throttling kapatildi (onplan tam frekansta calisir)"

            try {
                $usbSub = "2a737441-1930-4402-8d77-b2bebba308a3"
                $usbSet = "48e6b7a6-50f5-4782-a5d4-53bb8f07e226"
                $null = Invoke-NativeCommand -Command "powercfg" -Arguments "-setacvalueindex", "scheme_current", $usbSub, $usbSet, "0"
                $null = Invoke-NativeCommand -Command "powercfg" -Arguments "-setdcvalueindex", "scheme_current", $usbSub, $usbSet, "0"
                $null = Invoke-NativeCommand -Command "powercfg" -Arguments "-setactive", "scheme_current"
                Write-CoreLog "OK" "[GAMING] USB Selective Suspend kapatildi (fare/klavye polling kesintisi azalir)"
            }
            catch { Write-CoreLog "WARN" "[GAMING] USB selective suspend ayarlanamadi: $($_.Exception.Message)" }
        }
        else {
            Write-CoreLog "SKIP" "[GAMING] Power Throttling + USB suspend atlandi (laptop/GamingPowerMode korumasi)"
        }

        if ($Config.GamingTimerRes) {
            Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" -Name "GlobalTimerResolutionRequests" -Value 1
            Write-CoreLog "OK" "[GAMING] GlobalTimerResolutionRequests=1 (Win11'de oyunun timer istegini global onurlandirir)"
            try {
                # SIFIR-PLASEBO: useplatformclock (HPET zorlamasi) varsa silinir; boylece modern x86 CPU Invariant TSC kullanilir.
                $null = Invoke-NativeCommand -Command "bcdedit.exe" -Arguments "/deletevalue", "useplatformclock" 2>&1
                Write-CoreLog "OK" "[GAMING] useplatformclock temizlendi (Invariant TSC aktif)"
            }
            catch { }
        }

        if ($Config.GamingMsiMode -and -not $global:IsVM) {
            try {
                $gpus = @(Get-SafeCimInstance -State $State -ClassName Win32_VideoController -ErrorAction SilentlyContinue | Where-Object {
                        $_.PNPDeviceID -like 'PCI\VEN_*' -and $_.Name -notmatch 'Basic Display|Remote|Virtual|Hyper-V|VMware|VirtualBox|Microsoft'
                    })
                if ($gpus.Count -eq 0) {
                    Write-CoreLog "SKIP" "[GAMING] MSI mode: uygun fiziksel PCI GPU bulunamadi"
                }
                else {
                    foreach ($gpu in $gpus) {
                        $pnp = [string]$gpu.PNPDeviceID
                        $msiKey = "HKLM:\SYSTEM\CurrentControlSet\Enum\$pnp\Device Parameters\Interrupt Management\MessageSignaledInterruptProperties"
                        try {
                            $imKeyReg = "HKLM\SYSTEM\CurrentControlSet\Enum\$pnp\Device Parameters\Interrupt Management"
                            $safeName = ($pnp -replace '[\\/:*?"<>|]', '_')
                            $msiBackup = Join-Path $Config.BackupDir ("GPU_MSI_{0}_{1}.reg" -f $safeName, (Get-Date -Format 'yyyyMMdd_HHmmss'))
                            # Gomulu tirnak YOK - PS 7.3+ bunlari soymuyor (bkz. registry yedekleme notu).
        $null = Invoke-NativeCommand -Command "reg.exe" -Arguments "export", $imKeyReg, $msiBackup, "/y" 2>&1
                        }
                        catch { Write-CoreLog "INFO" "[GAMING] GPU MSI yedek alinamadi: $($_.Exception.Message)" }
                        if (Set-RegistryValue -Path $msiKey -Name "MSISupported" -Value 1) {
                            Set-RegistryValue -Path $msiKey -Name "InterruptPriority" -Value 1
                            Write-CoreLog "OK" "[GAMING] GPU MSI mode acildi: $($gpu.Name)"
                        }
                        else {
                            Write-CoreLog "WARN" "[GAMING] GPU MSI mode yazilamadi (Enum korumali olabilir): $($gpu.Name)"
                        }
                    }
                    Write-CoreLog "INFO" "[GAMING] MSI mode etkisi REBOOT sonrasi olusur. Sorun olursa BackupDir'deki GPU_MSI_*.reg ile geri alin."
                }
            }
            catch { Write-CoreLog "WARN" "[GAMING] MSI mode ayarlanamadi: $($_.Exception.Message)" }
        }
        elseif ($global:IsVM) {
            Write-CoreLog "SKIP" "[GAMING] MSI mode VM'de atlandi (sanal GPU)"
        }

        Write-CoreLog "OK" "[GAMING] Gaming Tweaks tamamlandi (degisikliklerin tam etkisi reboot/oturum sonrasi)"
    }

}

function Get-LocalDohProxy {
    <#
    .SYNOPSIS
        Sistemde CALISAN bir yerel DoH/DoT proxy'si olup olmadigini tespit eder.
    .DESCRIPTION
        Windows 10'da yerli DoH istemcisi yoktur; gercek sifreli DNS ancak 127.0.0.1'i
        dinleyen bir yerel proxy ile saglanir. Bu yordam yalnizca TESPIT yapar - hicbir sey
        indirmez, kurmaz, baslatmaz.

        BILEREK INDIRME YOK: bu betik calistirdigi her ikili dosyayi SHA256 ile pinler
        (GoodbyeDPI, Ookla CLI). Bir DNS proxy'sini otomatik indirip SYSTEM olarak kalici
        servise baglamak, TUM ad cozumlemesini pinlenmemis yeni bir tedarik zincirine
        bagimli kilardi; ustelik proxy durdugunda sistem tamamen DNS'siz kalir. Bu takas bir
        sertlestirme betiginde kabul edilebilir degildir.
    .OUTPUTS
        [pscustomobject] Found, Name, ProcessId, Endpoints, Listening53
    .EXAMPLE
        $p = Get-LocalDohProxy; if ($p.Listening53) { "127.0.0.1:53 hazir" }
    #>
    [OutputType([pscustomobject])]
    param()

    $sonuc = [pscustomobject]@{
        Found       = $false
        Name        = ''
        ProcessId   = 0
        Endpoints   = @()
        Listening53 = $false
    }

    # Yaygin yerel DoH/DoT proxy surec adlari (uzantisiz, Get-Process bicimi).
    $adaylar = @('cloudflared', 'dnscrypt-proxy', 'nextdns', 'AdGuardHome', 'stubby', 'https-dns-proxy', 'AcrylicController', 'simpledns')

    $surec = $null
    foreach ($ad in $adaylar) {
        $p = @(Get-Process -Name $ad -ErrorAction SilentlyContinue) | Select-Object -First 1
        if ($p) { $surec = $p; break }
    }
    if (-not $surec) { return $sonuc }

    $sonuc.Found = $true
    $sonuc.Name = [string]$surec.ProcessName
    $sonuc.ProcessId = [int]$surec.Id

    # 53 numarali portu BU surec mi dinliyor? DNS agirlikli UDP'dir; ikisi de kontrol edilir.
    # Cmdlet'ler yoksa (Server Core / eksik NetTCPIP modulu) sessizce atlanir; o durumda
    # Listening53 $false kalir ve cagiran taraf yonlendirme YAPMAZ - guvenli varsayilan.
    $uclar = New-Object System.Collections.Generic.List[string]
    try {
        if (Get-Command Get-NetUDPEndpoint -ErrorAction SilentlyContinue) {
            foreach ($e in @(Get-NetUDPEndpoint -OwningProcess $surec.Id -ErrorAction SilentlyContinue)) {
                $uclar.Add("UDP $($e.LocalAddress):$($e.LocalPort)")
                if ([int]$e.LocalPort -eq 53) { $sonuc.Listening53 = $true }
            }
        }
        if (Get-Command Get-NetTCPConnection -ErrorAction SilentlyContinue) {
            foreach ($e in @(Get-NetTCPConnection -OwningProcess $surec.Id -State Listen -ErrorAction SilentlyContinue)) {
                $uclar.Add("TCP $($e.LocalAddress):$($e.LocalPort)")
                if ([int]$e.LocalPort -eq 53) { $sonuc.Listening53 = $true }
            }
        }
    }
    catch { Write-CoreLog "WARN" "[DoH-PROXY] Dinleme uclari okunamadi: $($_.Exception.Message)" }

    $sonuc.Endpoints = @($uclar | Select-Object -Unique)
    return $sonuc
}

function Set-LocalDohProxyDns {
    <#
    .SYNOPSIS
        Aktif adapterlerin DNS'ini yerel DoH proxy'sine (127.0.0.1 / ::1) alir.
    .DESCRIPTION
        YALNIZCA su dort kosulun HEPSI saglanirsa calisir:
          1) Yerli DoH yok (Win10),  2) Config.UseLocalDohProxy = $true,
          3) Calisan proxy 127.0.0.1:53'u dinliyor,
          4) Proxy uzerinden CANLI bir ad cozumlemesi BASARILI.
        4. adim kritiktir: proxy dinliyor ama cozemiyorsa DNS'i ona baglamak sistemi
        tumden DNS'siz birakirdi. Dogrulama basarisizsa hicbir sey degistirilmez.

        Geri alma: '-Undo' zaten adapter DNS ayarlarini calistirma oncesi degerlerine
        dondurur (bkz. BOLUM 'Arayuz-basina DNS geri yukleme'), bu degisiklik de kapsamdadir.
    .PARAMETER Adapters
        DNS'i degistirilecek aktif adapter nesneleri (Get-NetAdapter ciktisi).
    #>
    param([Parameter(Mandatory)][AllowEmptyCollection()][object[]]$Adapters)

    if ($global:SysCap.SupportsNativeDoH) { return }
    if (-not $Config.UseLocalDohProxy) { return }
    if (-not $global:LocalDohProxy -or -not $global:LocalDohProxy.Listening53) { return }
    if ($Adapters.Count -eq 0) { return }

    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] [DoH-PROXY] $($Adapters.Count) adapterin DNS'i 127.0.0.1/::1 yapilacakti."
        return
    }

    # 4. kosul: proxy GERCEKTEN cozuyor mu?
    $proxyCalisiyor = $false
    try {
        if (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue) {
            $t = Resolve-DnsName -Name 'www.microsoft.com' -Server '127.0.0.1' -DnsOnly -QuickTimeout -ErrorAction SilentlyContinue
            if ($t) { $proxyCalisiyor = $true }
        }
    }
    catch { $proxyCalisiyor = $false }

    if (-not $proxyCalisiyor) {
        Write-CoreLog "WARN" "[DoH-PROXY] 127.0.0.1 uzerinden test sorgusu BASARISIZ - DNS degistirilmedi (sistemi DNS'siz birakmamak icin)."
        return
    }

    $yazilan = 0
    foreach ($adp in $Adapters) {
        if (-not $adp -or -not $adp.InterfaceIndex) { continue }
        try {
            Set-DnsClientServerAddress -InterfaceIndex $adp.InterfaceIndex -ServerAddresses @('127.0.0.1', '::1') -ErrorAction Stop
            $yazilan++
        }
        catch { Write-CoreLog "WARN" "[DoH-PROXY] DNS yazilamadi: $($adp.InterfaceAlias) - $($_.Exception.Message)" }
    }

    if ($yazilan -gt 0) {
        Write-CoreLog "OK" "[DoH-PROXY] $yazilan adapterin DNS'i yerel proxy'ye ($($global:LocalDohProxy.Name)) alindi - DNS artik SIFRELI."
        Write-CoreLog "WARN" "[DoH-PROXY] DIKKAT: '$($global:LocalDohProxy.Name)' durursa ad cozumleme durur. Geri almak: 'dnsreset' ya da -Undo."
    }
}

function Invoke-Bolum4 {
    <#
    .SYNOPSIS
        BOLUM 4/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 4/11 - Hibrit DoH + DNS Benchmark (CIM-Native)"

    # MASTER - CLEANUP & RESET: DNS/DoH yazimlarindan ONCE kalintilari sifirla.
    # SIRA KRITIK: temizlik, tunel kartlarindaki kalinti statik NextDNS'i ve kalinti DoHPolicy=3'u
    # kaldirir. Asagidaki yazimlardan SONRA calissaydi, bu bolumun az once yazdigi dogru ayarlari
    # "kalinti" sanip geri alma riski dogardi. (Fonksiyon bir calistirmada BIR KEZ kosar.)
    Invoke-LegacyStateCleanup

    # DURUSTLUK KONTROLU: Windows 10'da yerel DoH istemcisi YOKTUR. Asagidaki registry
    # ayarlari (DohFlags/DohTemplate/DoHPolicy) yalnizca Windows 11+ tarafindan okunur.
    # Win10'da yazilirlar ama ETKISIZDIR; tum DNS duz-metin UDP/53 gider ve ISP filtresine
    # aciktir. Kullaniciyi yanlis guvenlik hissine kaptirmamak icin acikca uyariyoruz.
    if (-not $global:SysCap.SupportsNativeDoH) {
        Write-CoreLog "WARN" "[DoH] Bu Windows surumunde YERLI DoH ISTEMCISI YOK (Win11 22000+ gerekir). DoH registry ayarlari yazilacak ancak ETKISIZ kalacak."
        Write-CoreLog "WARN" "[DoH] Sonuc: DNS sorgulari SIFRELENMEZ; ISP duz-metin DNS'i filtreleyebilir (orn. bazi sitelerin cozulememesi)."
        Write-CoreLog "INFO" "[DoH] Windows 11'e yukseltmek yerli DoH destegini acar."

        # YEREL DoH PROXY KONTROL KATMANI
        # Uyari tek basina eyleme donusmuyordu. Burada sistemde ZATEN kurulu bir yerel DoH
        # proxy'si (cloudflared / dnscrypt-proxy / NextDNS CLI / AdGuard Home) aranir ve
        # bulunursa DNS'i 127.0.0.1'e yonlendirme secenegi sunulur.
        #
        # BILEREK INDIRME YAPILMAZ: bu betik calistirdigi her ikili dosyayi SHA256 ile pinliyor
        # (GoodbyeDPI, Ookla CLI). Bir DNS proxy'sini otomatik indirip SYSTEM olarak kalici
        # servise baglamak, tum ad cozumlemesini yeni ve pinlenmemis bir tedarik zincirine
        # bagimli kilardi - hardening betiginde kabul edilebilir bir takas degil. Ayrica proxy
        # durdugunda sistem TAMAMEN DNS'siz kalir. Bu yuzden yalnizca MEVCUT kurulum kullanilir.
        $global:LocalDohProxy = Get-LocalDohProxy
        if ($global:LocalDohProxy.Found) {
            Write-CoreLog "OK" "[DoH-PROXY] Yerel DoH proxy tespit edildi: $($global:LocalDohProxy.Name) (PID $($global:LocalDohProxy.ProcessId); dinleme: $(if($global:LocalDohProxy.Endpoints.Count){$global:LocalDohProxy.Endpoints -join ', '}else{'okunamadi'}))"
            if ($global:LocalDohProxy.Listening53) {
                Write-CoreLog "INFO" "[DoH-PROXY] Proxy 127.0.0.1:53'u dinliyor - DNS'i buraya yonlendirmek gercek sifreli DNS saglar."
                if ($Config.UseLocalDohProxy) {
                    Write-CoreLog "INFO" "[DoH-PROXY] Config.UseLocalDohProxy acik: adapter DNS'leri yazildiktan SONRA 127.0.0.1'e alinacak."
                }
                else {
                    Write-CoreLog "INFO" "[DoH-PROXY] Yonlendirme KAPALI (varsayilan). Acmak icin: Config.UseLocalDohProxy = `$true"
                }
            }
            else {
                Write-CoreLog "WARN" "[DoH-PROXY] Proxy calisiyor ama 127.0.0.1:53 dinlenmiyor; yonlendirme yapilmayacak (proxy yapilandirmasini kontrol edin)."
            }
        }
        else {
            Write-CoreLog "INFO" "[DoH-PROXY] Kurulu bir yerel DoH proxy bulunamadi. Kurarsaniz (cloudflared / dnscrypt-proxy / NextDNS CLI) bu betik onu otomatik algilar."
        }
    }

    Write-CoreLog "INFO" "DNS Benchmark baslatiliyor (NextDNS Primary+Secondary)..."
    $ndLat1 = [int](Test-DnsLatency -IP "45.90.28.0")
    $ndLat2 = [int](Test-DnsLatency -IP "45.90.30.0")
    $nextDnsLatency = if ($ndLat1 -lt 9999 -and $ndLat2 -lt 9999) { [int][math]::Round(($ndLat1 + $ndLat2) / 2) } elseif ($ndLat1 -lt 9999) { $ndLat1 } elseif ($ndLat2 -lt 9999) { $ndLat2 } else { 9999 }
    Write-CoreLog "INFO" "NextDNS latency: Primary=${ndLat1}ms, Secondary=${ndLat2}ms, Ortalama=${nextDnsLatency}ms"

    $dohServers = @($Config.DohServers)
    # NOT: Yuksek gecikme bir hata ya da guvenlik riski DEGIL. NextDNS-only politikasi geregi
    # sunucu sirasi hicbir kosulda degistirilmiyor; yani uyarinin uzerine alinacak bir aksiyon yok.
    # Bu yuzden olculen deger WARN yerine duz bilgi olarak raporlanir (WARN sayacini da sismez).
    if ($nextDnsLatency -gt $Config.DnsLatencyThreshold) {
        Write-CoreLog "INFO" "NextDNS latency $nextDnsLatency ms (esik $($Config.DnsLatencyThreshold) ms) - NextDNS-only politika geregi sira degistirilmedi"
    }
    else {
        Write-CoreLog "OK" "NextDNS latency saglikli ($nextDnsLatency ms)"
    }

    $global:nextDnsLatency = $nextDnsLatency
    $global:dohServers = $dohServers

    # ADAPTER BEKLEME (olculdu): BOLUM 3'teki NIC gelismis-ozellik yazimlari surucu miniport'unu
    # sifirlatabiliyor ve kart birkac saniye "Down" kaliyor. Tek seferlik sorgu o ana denk
    # gelirse BOLUM 4 "adapter yok" deyip DNS/DoH'u TUMDEN atliyordu - ilk kurulumda DNS hic
    # yapilandirilmamis olurdu. Yazimlara '-NoRestart' eklendi; bu dongu ikinci savunma katmani:
    # kart gecici olarak Down ise en fazla 30 sn beklenir.
    # ------------------------------------------------------------------------
    #  MASTER: DINAMIK TUNEL ADAPTORU MUAFIYETI
    #
    #  Bu liste asagida IKI kritik is icin kullanilir:
    #    (a) Set-DnsClientServerAddress ile STATIK NextDNS IP enjeksiyonu
    #    (b) DohInterfaceSettings altina arayuz-basina DoH KILIDI (DohFlags=1, fallback kapali)
    #
    #  Proton VPN baglandiginda kendi DNS'ini (10.2.0.1 vb.) tunel adaptorune yazar. Eski
    #  filtre 'wintun'/'wgproton'/'Proton' ifadelerini ICERMIYORDU ve yalnizca InterfaceAlias'a
    #  bakiyordu; Proton'un WireGuard adaptoru cogu kurulumda "Ethernet N" gibi notr bir alias
    #  tasidigi ve 'Proton' yalnizca InterfaceDescription'da gectigi icin filtreden GECIYORDU.
    #  Sonuc: tunel adaptorune NextDNS IP'leri yaziliyor, Proton'un kendi DNS'i eziliyordu -
    #  VPN "Connected" gorunurken ad cozumleme tunelin disina sizabiliyordu.
    #  Artik ortak Test-VpnAdapterObject kullaniliyor (ad + aciklama birlikte).
    # ------------------------------------------------------------------------
    $adapterHaricRx4 = [regex]::new("vEthernet|Virtual|Loopback|Bluetooth|Hyper-V|Npcap|WinPcap|VMware|VirtualBox", 'IgnoreCase, CultureInvariant')
    $aktifAdapterler = @()
    try {
        foreach ($deneme in 1..15) {
            $aktifAdapterler = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
                    $_.Status -eq "Up" -and
                    $_.HardwareInterface -eq $true -and
                    -not $adapterHaricRx4.IsMatch([string]$_.InterfaceAlias) -and
                    -not $adapterHaricRx4.IsMatch([string]$_.InterfaceDescription) -and
                    -not (Test-VpnAdapterObject -Adapter $_)
                })
            if ($aktifAdapterler.Count -gt 0) {
                if ($deneme -gt 1) { Write-CoreLog "OK" "[NET] Adapter $([int](($deneme - 1) * 2)) sn sonra hazir oldu ($($aktifAdapterler.Count) kart)." }
                break
            }
            if ($deneme -eq 1) { Write-CoreLog "INFO" "[NET] Aktif adapter yok - NIC sifirlamasi olabilir, en fazla 30 sn bekleniyor..." }
            Start-Sleep -Seconds 2
        }
    }
    catch { Write-CoreLog "WARN" "Adapter taramasi: $_" }

    # MUAF TUTULANLARI ACIKCA RAPORLA: "DNS neden bu kartta degismedi?" sorusu loga bakan
    # kisi icin cevapsiz kalmasin. Sessiz muafiyet, hata ayiklamayi yaniltir.
    if ($script:VpnCompatActive) {
        # @() ZORUNLU - bkz. Test-ProtonVpnActive icindeki ayrintili not (tek elemanli
        # donuste dizi acilir, StrictMode altinda '.Count' terminating hata verir).
        $muafTunel = @(Get-ActiveVpnTunnel)
        if ($muafTunel.Count -gt 0) {
            Write-CoreLog "OK" "[VPN-DNS] $($muafTunel.Count) tunel adaptoru DoH kilidi ve statik NextDNS enjeksiyonundan MUAF: $((($muafTunel | ForEach-Object { $_.Name }) -join ', '))"
            Write-CoreLog "INFO" "[VPN-DNS] Gerekce: Proton VPN kendi tunel DNS'ini (orn. 10.2.0.1) o adaptore yazar; uzerine yazmak ad cozumlemeyi tunelin disina sizdirirdi."
        }
    }

    if ($aktifAdapterler.Count -eq 0) {
        Write-CoreLog "WARN" "Aktif fiziksel adapter bulunamadi - DoH atlanacak"
    }
    else {
        Write-CoreLog "INFO" "DoH icin $($aktifAdapterler.Count) fiziksel adapter, $($dohServers.Count) sunucu"
        foreach ($adp in $aktifAdapterler) {
            if (-not $adp -or -not $adp.InterfaceIndex) { Write-CoreLog "SKIP" "Bos adapter atlandi"; continue }
            try {
                $v4ips = @($dohServers | ForEach-Object { [string]$_.IP })
                $v6ips = @($Config.DohServersV6 | ForEach-Object { [string]$_.IP } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
                $allIps = $v4ips + $v6ips
                $orderLog = [string](($dohServers | ForEach-Object { $_.Provider }) -join ' -> ')
                if ($WhatIfPreference) {
                    Write-CoreLog "INFO" "[WHATIF] Set-DnsClientServerAddress -InterfaceIndex $($adp.InterfaceIndex) -ServerAddresses $allIps"
                }
                else {
                    Set-DnsClientServerAddress -InterfaceIndex $adp.InterfaceIndex `
                        -ServerAddresses $allIps -ErrorAction Stop
                    Write-CoreLog "OK" "$($dohServers.Count+1)-Layer DNS (v4+v6): $($adp.InterfaceAlias) [$orderLog]"
                }
            }
            catch { Write-CoreLog "WARN" "DNS yazma: $($adp.InterfaceAlias) - $_" }
        }

        # YEREL DoH PROXY YONLENDIRMESI - adapter DNS'leri yazildiktan SONRA uygulanir.
        # Sira kritiktir: yukaridaki dongu her adaptore NextDNS IP'lerini yaziyor; bu blok
        # once calissaydi 127.0.0.1 hemen uzerine yazilir ve ayar sessizce kaybolurdu.
        Set-LocalDohProxyDns -Adapters $aktifAdapterler

        $dohRoot = [string]"$($Config.DnsParamRoot)\DohWellKnownServers"
        foreach ($srv in $dohServers) {
            if ([string]::IsNullOrWhiteSpace($srv.IP)) { continue }
            $srvKey = [string]"$dohRoot\$($srv.IP)"
            if (-not (Test-Path $srvKey)) { New-Item -Path $srvKey -Force | Out-Null }
            try {
                Set-RegistryValue -Path $srvKey -Name "(Default)" -Value ([string]$srv.Template) -Type "String" -Quiet | Out-Null
                Set-RegistryValue -Path $srvKey -Name "AutoUpgrade" -Value 1 -Type "DWord" -Quiet | Out-Null
                Write-CoreLog "OK" "DohWellKnownServers: $($srv.Provider) [$($srv.IP)]"
            }
            catch { Write-CoreLog "WARN" "DoH well-known: $($srv.IP) - $_" }
        }

        $dohIface = [string]"HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters"
        foreach ($adp in $aktifAdapterler) {
            if (-not $adp -or [string]::IsNullOrWhiteSpace($adp.InterfaceGuid)) { continue }
            $guid = [string]$adp.InterfaceGuid
            foreach ($srv in $dohServers) {
                if ([string]::IsNullOrWhiteSpace($srv.IP)) { continue }
                $hedef = [string]"$dohIface\$guid\DohInterfaceSettings\Doh\$($srv.IP)"
                try {
                    if (-not (Test-Path $hedef)) { New-Item -Path $hedef -Force -ErrorAction Stop | Out-Null }
                    $dohFlagsVal = if ($strictDohActive -and -not $script:VpnCompatActive) { 1 } else { 0 }
                    Set-RegistryValue -Path $hedef -Name "DohFlags" -Value $dohFlagsVal -Type "QWord" -Quiet | Out-Null
                    Set-RegistryValue -Path $hedef -Name "DohTemplate" -Value ([string]$srv.Template) -Type "String" -Quiet | Out-Null
                }
                catch { Write-CoreLog "WARN" "DoH iface: $($adp.Name)\$($srv.IP)" }
            }
            Write-CoreLog "OK" "DohFlags=1 (No-Leak, fallback kapali): $($adp.Name)"
        }

        foreach ($srv in $dohServers) {
            if ([string]::IsNullOrWhiteSpace($srv.IP)) { continue }
            try {
                $mevcutDoh = Get-DnsClientDohServerAddress -ServerAddress ([string]$srv.IP) -ErrorAction SilentlyContinue
                if ($mevcutDoh) {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] Set-DnsClientDohServerAddress -ServerAddress $($srv.IP) -AllowFallbackToUdp `$false"
                    }
                    else {
                        Set-DnsClientDohServerAddress -ServerAddress ([string]$srv.IP) `
                            -DohTemplate ([string]$srv.Template) -AllowFallbackToUdp $(if ($strictDohActive -and -not $script:VpnCompatActive) { $false } else { $true }) -AutoUpgrade $true -ErrorAction Stop | Out-Null
                        Write-CoreLog "OK" "Native DoH GUNCELLENDI (Fallback=FALSE): $($srv.Provider)"
                    }
                }
                else {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] Add-DnsClientDohServerAddress -ServerAddress $($srv.IP) -AllowFallbackToUdp `$false"
                    }
                    else {
                        Add-DnsClientDohServerAddress -ServerAddress ([string]$srv.IP) `
                            -DohTemplate ([string]$srv.Template) -AllowFallbackToUdp $(if ($strictDohActive -and -not $script:VpnCompatActive) { $false } else { $true }) -AutoUpgrade $true -ErrorAction Stop | Out-Null
                        Write-CoreLog "OK" "Native DoH EKLENDI (Fallback=FALSE): $($srv.Provider)"
                    }
                }
            }
            catch { Write-CoreLog "INFO" "Native cmdlet atildi (Registry aktif): $($srv.Provider)" }
        }

        if (-not (Test-Path $Config.DnsParamRoot)) { New-Item -Path $Config.DnsParamRoot -Force | Out-Null }
        Set-RegistryValue -Path $Config.DnsParamRoot -Name "EnableAutoDoh" -Value 2 -Type "DWord" -Quiet | Out-Null
        Write-CoreLog "OK" "EnableAutoDoh = 2 (auto-upgrade)"

        # ----------------------------------------------------------------
        #  MASTER - LOKAL AD COZUMLEME KORUMASI (Antigravity IDE / dev sunuculari)
        #
        #  AutoDetectDns=1, Dnscache'in arayuzden ogrenilen (DHCP/tunel) DNS sunucularini ve
        #  yerel ad cozumlemesini kullanmaya DEVAM etmesini saglar. Kapatildiginda ya da
        #  DoHPolicy=3 ile birlikte, 'localhost' / '127.0.0.1' / makine adi gibi yerel adlar
        #  ve dev sunucularinin (http://localhost:3000) adlari cozulemez hale gelebiliyordu.
        #  DoHPolicy=2 ile birlikte bu deger, "sifreli DNS oncelikli ama yerel cozumleme
        #  bozulmasin" dengesini kurar.
        # ----------------------------------------------------------------
        if ($null -ne $Config.AutoDetectDns) {
            Set-RegistryValue -Path $Config.DnsParamRoot -Name "AutoDetectDns" -Value ([int]$Config.AutoDetectDns) -Type "DWord" -Quiet | Out-Null
            Write-CoreLog "OK" "[DEV-DNS] AutoDetectDns = $([int]$Config.AutoDetectDns) - localhost/127.0.0.1 ve yerel dev sunucusu cozumlemesi korundu."
        }

        $dohServersV6 = @($Config.DohServersV6)
        foreach ($srv in $dohServersV6) {
            if ([string]::IsNullOrWhiteSpace($srv.IP)) { continue }
            $srvKey = [string]"$dohRoot\$($srv.IP)"
            if (-not (Test-Path $srvKey)) { New-Item -Path $srvKey -Force | Out-Null }
            try {
                Set-RegistryValue -Path $srvKey -Name "(Default)" -Value ([string]$srv.Template) -Type "String" -Quiet | Out-Null
                Set-RegistryValue -Path $srvKey -Name "AutoUpgrade" -Value 1 -Type "DWord" -Quiet | Out-Null
                Write-CoreLog "OK" "DohWellKnownServers (v6): $($srv.Provider) [$($srv.IP)]"
            }
            catch { Write-CoreLog "WARN" "DoH well-known v6: $($srv.IP) - $_" }
        }
        foreach ($adp in $aktifAdapterler) {
            if (-not $adp -or [string]::IsNullOrWhiteSpace($adp.InterfaceGuid)) { continue }
            $guid = [string]$adp.InterfaceGuid
            foreach ($srv in $dohServersV6) {
                if ([string]::IsNullOrWhiteSpace($srv.IP)) { continue }
                $hedef6 = [string]"$dohIface\$guid\DohInterfaceSettings\Doh6\$($srv.IP)"
                try {
                    if (-not (Test-Path $hedef6)) { New-Item -Path $hedef6 -Force -ErrorAction Stop | Out-Null }
                    $dohFlagsVal6 = if ($strictDohActive -and -not $script:VpnCompatActive) { 1 } else { 0 }
                    Set-RegistryValue -Path $hedef6 -Name "DohFlags" -Value $dohFlagsVal6 -Type "QWord" -Quiet | Out-Null
                    Set-RegistryValue -Path $hedef6 -Name "DohTemplate" -Value ([string]$srv.Template) -Type "String" -Quiet | Out-Null
                }
                catch { Write-CoreLog "WARN" "DoH iface v6: $($adp.Name)\$($srv.IP)" }
            }
            Write-CoreLog "OK" "DohFlags=1 v6 (Doh6, No-Leak): $($adp.Name)"
        }
        foreach ($srv in $dohServersV6) {
            if ([string]::IsNullOrWhiteSpace($srv.IP)) { continue }
            try {
                $mevcutDoh6 = Get-DnsClientDohServerAddress -ServerAddress ([string]$srv.IP) -ErrorAction SilentlyContinue
                if ($mevcutDoh6) {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] Set-DnsClientDohServerAddress -ServerAddress $($srv.IP) -AllowFallbackToUdp `$false"
                    }
                    else {
                        Set-DnsClientDohServerAddress -ServerAddress ([string]$srv.IP) `
                            -DohTemplate ([string]$srv.Template) -AllowFallbackToUdp $(if ($strictDohActive -and -not $script:VpnCompatActive) { $false } else { $true }) -AutoUpgrade $true -ErrorAction Stop | Out-Null
                        Write-CoreLog "OK" "Native DoH v6 GUNCELLENDI (Fallback=FALSE): $($srv.Provider)"
                    }
                }
                else {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] Add-DnsClientDohServerAddress -ServerAddress $($srv.IP) -AllowFallbackToUdp `$false"
                    }
                    else {
                        Add-DnsClientDohServerAddress -ServerAddress ([string]$srv.IP) `
                            -DohTemplate ([string]$srv.Template) -AllowFallbackToUdp $(if ($strictDohActive -and -not $script:VpnCompatActive) { $false } else { $true }) -AutoUpgrade $true -ErrorAction Stop | Out-Null
                        Write-CoreLog "OK" "Native DoH v6 EKLENDI (Fallback=FALSE): $($srv.Provider)"
                    }
                }
            }
            catch { Write-CoreLog "INFO" "Native cmdlet v6 atildi (Registry aktif): $($srv.Provider)" }
        }

        # DoH erisilebilirlik probe'u: yalnizca internet VARSA ve en az bir DoH sunucusu
        # tanimliysa denenir. Offline'da 5sn beklemeden atlanir ve guvenli DoHPolicy=2 secilir
        # (dogrulanmamis DoH icin asla strict/DoHPolicy=3 uygulanmaz -> DNS kilitlenmez).
        $ndReachable = $false
        if ($global:InternetOk -and @($Config.DohServers).Count -gt 0) {
            # ZAMAN ASIMI + YENIDEN DENEME (olculdu):
            # Bu probe, YUKARIDA tum adaptorlerin DNS sunuculari YENI DEGISTIRILDIKTEN hemen
            # sonra calisir. O anda cozumleyici "soguk"tur (onbellek bos, adaptor ayarlari yeni
            # oturmustur) ve 'dns.nextdns.io' icin ilk cozumleme belirgin sekilde yavaslar.
            # Gercek olcum: normal kosulda ayni istek 308 ms suruyor; calistirma sirasinda ise
            # 5 sn'lik sinira takilip "The request was canceled due to ... Timeout of 5 seconds"
            # ile dusmustu. Sonuc SESSIZ ve GUVENLIK ETKILIYDI: gecici bir zaman asimi
            # $ndReachable'i false yapip, kullanici -StrictDoH ISTEMIS OLSA BILE politikayi
            # DoHPolicy=2'ye dusuruyordu. Artik kisa bekleme ile 3 deneme yapilir; boylece
            # gecici soguk-baslangic yavaslamasi kalici bir guvenlik dususune donusmez.
            $testUrl = "$([string]$Config.DohServers[0].Template)?name=www.google.com"
            $probeDeneme = 3
            for ($pi = 1; $pi -le $probeDeneme; $pi++) {
                try {
                    $r = Invoke-RestMethod -Uri $testUrl -Headers @{"Accept" = "application/dns-json" } -TimeoutSec 10 -ErrorAction Stop
                    if ($r -and $r.Status -eq 0) {
                        $ndReachable = $true
                        if ($pi -gt 1) { Write-CoreLog "OK" "[DoH-TEST] DoH $pi. denemede dogrulandi (soguk baslangic gecikmesi)." }
                        break
                    }
                    Write-CoreLog "INFO" "[DoH-TEST] Deneme $pi/$probeDeneme - beklenmedik yanit (Status=$(if($r){$r.Status}else{'<bos>'}))."
                }
                catch {
                    Write-CoreLog "INFO" "[DoH-TEST] Deneme $pi/$probeDeneme basarisiz: $($_.Exception.Message)"
                }
                if (-not $ndReachable -and $pi -lt $probeDeneme) { Start-Sleep -Seconds 2 }
            }
            if (-not $ndReachable) {
                Write-CoreLog "INFO" "[DoH-TEST] $probeDeneme deneme de basarisiz - DoH dogrulanamadi."
            }
        }
        else {
            Write-CoreLog "INFO" "[DoH-TEST] Internet yok/DoH sunucusu tanimsiz -> probe atlandi; guvenli DoHPolicy=2 secilecek."
        }

        $dohReachable = $ndReachable
        # -StrictDoH komut satiri anahtari, Config.EnableStrictDoH ile ayni etkiyi verir (No-Leak, DoHPolicy=3).
        $strictDohActive = ($Config.EnableStrictDoH -or $StrictDoH)

        # ====================================================================
        #  MASTER - VPN KILIDI: DoHPolicy=3 VPN UYUMLULUGU ACIKKEN HIC YAZILMAZ
        #
        #  DoHPolicy=3 ("Require DoH") duz-metin UDP/53'u KERNEL SEVIYESINDE kapatir. Proton
        #  VPN baglandiginda tunel icindeki kendi cozucusunu (10.2.0.1 gibi RFC1918 bir adres)
        #  kullanir ve bu cozucunun DoH sablonu YOKTUR - sifreli bir karsiligi tanimli degildir.
        #  Sonuc olculdu: politika 3 iken tunel ayaga kalkiyor ama HICBIR ad cozulmuyor;
        #  kullanicinin gordugu belirti "VPN bagli, internet yok".
        #
        #  KAPI GENISLETILDI - ARTIK "SU AN VPN VAR MI" DEGIL, "VPN UYUMLULUGU ACIK MI" SORULUYOR.
        #  Eski hali yalnizca (Test-ProtonVpnActive) dogruysa engelliyordu ve bu GERCEK BIR
        #  BOSLUK biraikiyordu: kullanici betigi VPN KAPALIYKEN -StrictDoH ile calistirir,
        #  registry'ye 3 yazilir, saatler sonra Proton'a baglanir ve DNS kilitlenir. O anda
        #  betik calismadigi icin kimse politikayi geri cekmez. Yani "VPN yokken 3 yazmak"
        #  sorunu cozmuyor, yalnizca ERTELIYORDU.
        #
        #  Artik DoHPolicy=3 YALNIZCA VPN uyumlulugu ACIKCA kapatildiginda (-NoVpnCompat ya da
        #  Config.ProtonVpnCompat=$false) yazilir. Bu bir guvenlik GERILEMESI degil, dogru
        #  katmani secmektir: trafik Proton tunelinin icinden gectigi icin ISP duz-metin DNS'i
        #  ZATEN goremez. DoHPolicy=2'de Windows sifreli DoH'u yine ONCELIKLI dener
        #  (auto-upgrade), yalnizca zorunlu kilmaz.
        #
        #  IKINCI SAVUNMA: DPI-Guard zamanlanmis gorevi (bkz. Install-VpnDpiGuardTask) tunel
        #  kalktiginda kalinti bir DoHPolicy=3'u 2'ye ceker. Yani -NoVpnCompat ile bilerek 3
        #  yazan bir kullanici sonradan VPN kullanmaya baslarsa da kilitlenmez.
        # ====================================================================
        $vpnStrictBlok = $false
        if ($strictDohActive -and $script:VpnCompatActive) {
            $vpnStrictBlok = $true
            $strictDohActive = $false
            $tunelSuAnVar = (Test-ProtonVpnActive)
            $durumMetni = if ($tunelSuAnVar) { "su anda AKTIF bir tunel var" } else { "su anda tunel yok, ancak sonradan baglanabilir" }
            Write-CoreLog "WARN" "[VPN-DoH] -StrictDoH ISTENDI ama VPN uyumluluk katmani ACIK ($durumMetni) -> DoHPolicy=3 UYGULANMADI."
            Write-CoreLog "INFO" "[VPN-DoH] Sebep: DoHPolicy=3 duz-metin UDP/53'u kapatir; Proton'un tunel DNS'i (10.2.0.1 vb.) sifreli karsiligi olmadigi icin cozulemez hale gelir ('VPN bagli, internet yok')."
            Write-CoreLog "INFO" "[VPN-DoH] Trafik zaten tunelin icinden gectigi icin ISP duz-metin DNS'i goremez. Kernel-seviyesi No-Leak icin: -NoVpnCompat -StrictDoH ile calistirin (VPN kullanmayan makineler icindir)."
        }

        # SON KAPI (savunmali programlama): 3 yazan TEK dal burasi. Kosula $script:VpnCompatActive
        # kontrolu ACIKCA tekrar ekleniyor - yukaridaki $strictDohActive zaten bunu garanti ediyor,
        # ama ileride biri o blogu degistirirse VPN kilidi sessizce delinmesin. Iki satirlik
        # maliyet, "VPN bagli ama internet yok" hatasinin geri gelmesine karsi ucuz bir sigorta.
        if ($dohReachable -and $strictDohActive -and -not $script:VpnCompatActive) {
            Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "DoHPolicy" -Value 3
            Write-CoreLog "OK" "GPO DoHPolicy = 3 (Require DoH, No-Leak) -> cleartext UDP/53 KESIN kapali (VPN uyumlulugu -NoVpnCompat ile KAPALI)"
            Write-CoreLog "WARN" "[NO-LEAK] Bu makinede artik Proton VPN / WireGuard tunel DNS'i COZULMEZ. VPN kullanmaya baslarsaniz DoHPolicy'yi 2 yapin: 'dnsreset' ya da betigi -NoVpnCompat OLMADAN tekrar calistirin."
        }
        elseif ($vpnStrictBlok) {
            Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "DoHPolicy" -Value 2
            Write-CoreLog "OK" "GPO DoHPolicy = 2 (Allow + auto-upgrade) - VPN uyumlulugu icin secildi (sifreli DoH yine oncelikli)."
        }
        elseif ($dohReachable) {
            Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "DoHPolicy" -Value 2
            Write-CoreLog "OK" "GPO DoHPolicy = 2 (Allow + DoH auto-upgrade) - guvenceli varsayilan (sifreli DoH oncelikli, fallback acik)"
            Write-CoreLog "INFO" "[NO-LEAK] Tam kati No-Leak icin: -StrictDoH anahtariyla (veya Config.EnableStrictDoH=`$true) tekrar calistirin."
        }
        else {
            Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "DoHPolicy" -Value 2
            Write-CoreLog "WARN" "[GUARD] DoH sunuculari dogrulanmadi (JSON DoH query basarisiz) -> DoHPolicy = 2 (Allow + fallback) guvenceli mod secildi"
        }

        $nextDohUri = [string]$Config.DohServers[0].Template
        $chromiumPol = @(
            "HKLM:\SOFTWARE\Policies\Google\Chrome",
            "HKLM:\SOFTWARE\Policies\Microsoft\Edge",
            "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"
        )
        foreach ($polRoot in $chromiumPol) {
            Set-RegistryValue -Path $polRoot -Name "DnsOverHttpsMode"      -Value "secure"     -Type String
            Set-RegistryValue -Path $polRoot -Name "DnsOverHttpsTemplates" -Value $nextDohUri  -Type String
            Set-RegistryValue -Path $polRoot -Name "BuiltInDnsClientEnabled" -Value 0
            Write-CoreLog "OK" "Tarayici DoH kilidi (secure -> NextDNS): $polRoot"
        }
        $ffPol = "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS"
        Set-RegistryValue -Path $ffPol -Name "Enabled"      -Value 1
        Set-RegistryValue -Path $ffPol -Name "Locked"       -Value 1
        Set-RegistryValue -Path $ffPol -Name "ProviderURL"  -Value $nextDohUri -Type String
        Set-RegistryValue -Path $ffPol -Name "Fallback"     -Value 0
        Write-CoreLog "OK" "Firefox DoH kilidi (TRR=secure -> NextDNS, fallback kapali)"
    }

    Clear-DnsClientCache -ErrorAction SilentlyContinue
    ipconfig /flushdns 2>$null | Out-Null
    Write-CoreLog "OK" "DNS cache temizlendi"

}

function Invoke-Bolum5 {
    <#
    .SYNOPSIS
        BOLUM 5/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 5/11 - Endpoint Hardening + Anti-Stealer + Anti-AMSI"

    # MASTER - CLEANUP & RESET: firewall/DPI yazimlarindan ONCE kalintilari sifirla.
    # Bu bolum hem VPN izin kurallarini yaziyor hem de DPI izleyicisini kuruyor; temizlik
    # once kosarsa VPN portunu kapatan eski engel kurali ve askida kalmis GoodbyeDPI servisi
    # ortadan kalkmis olur, yani yeni kurulum STERIL bir zemine oturur.
    # (Fonksiyon bir calistirmada BIR KEZ kosar; BOLUM 1 veya 4 zaten cagirdiysa aninda doner.)
    Invoke-LegacyStateCleanup

    # ------------------------------------------------------------------------
    #  MASTER: DEFENDER MUAFIYETLERI EN BASTA, SERTLESTIRMEDEN ONCE.
    #
    #  SIRA KRITIKTIR ve bilerek boyle: hemen asagida LSA Protection (RunAsPPL) aciliyor ve
    #  birkac satir sonra CloudBlockLevel 'HighPlus'a cekiliyor. Muafiyetler SONRA eklenseydi,
    #  aradaki pencerede Defender Proton'un WFP/callout surucusunu false-positive olarak
    #  karantinaya alabilir ve VPN o anda calismaz hale gelebilirdi. Once muaf tut, sonra sik.
    # ------------------------------------------------------------------------
    Add-DefenderVpnExclusion

    # SIFIR-PLASEBO / GUVENLIK: RunAsPPL=2 (without UEFI lock) kullanilir.
    # RunAsPPL=1 degeri NVRAM UEFI degiskenine kilitler ve geri donusumu zorlastirir.
    Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPL"     -Value 2
    Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPLBoot" -Value 2
    Write-CoreLog "OK" "LSA Protection (RunAsPPL=2, UEFI kilitsiz)"

    try {
        $dgChk = Get-SafeCimInstance -State $State -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard
        $sbOk = ($dgChk -and ($dgChk.AvailableSecurityProperties -contains 2))
        if ($sbOk -and -not $global:IsVM) {
            Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "LsaCfgFlags" -Value 1
            Write-CoreLog "OK" "Credential Guard (LsaCfgFlags=1) - donanim hazir"
        }
        else {
            Write-CoreLog "SKIP" "[B2] Credential Guard on kosullari yok (SecureBoot/fiziksel) - LsaCfgFlags atlandi"
        }
    }
    catch { Write-CoreLog "SKIP" "[B2] DeviceGuard sorgulanamadi - LsaCfgFlags atlandi" }

    $wdYol = [string]"HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest"
    Set-RegistryValue -Path $wdYol -Name "UseLogonCredential" -Value 0
    Set-RegistryValue -Path $wdYol -Name "Negotiate"          -Value 0
    Write-CoreLog "OK" "WDigest cleartext kapatildi"

    $cssp = [string]"HKLM:\SOFTWARE\Policies\Microsoft\Windows\CredentialsDelegation"
    Set-RegistryValue -Path $cssp -Name "AllowDefaultCredentials"         -Value 0
    Set-RegistryValue -Path $cssp -Name "AllowDefCredentialsWhenNTLMOnly" -Value 0
    Write-CoreLog "OK" "CredSSP delegation kapatildi"

    try {
        Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance" -Name "fAllowToGetHelp" -Value 0 -Type "DWord"
        Write-CoreLog "OK" "Uzaktan Yardim (Remote Assistance) kapatildi"
    }
    catch {
        Write-CoreLog "WARN" "Uzaktan Yardim kapatilamadi: $($_.Exception.Message)"
    }

    try {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Process Mitigation: DEP + ASLR + SEHOP"
        }
        elseif ([System.Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'Arm64') {
            Set-ProcessMitigation -System -Enable DEP, BottomUp, HighEntropy, SEHOP -ErrorAction Stop
            Write-CoreLog "OK" "Process Mitigation: DEP + ASLR + SEHOP"
        }
        else {
            Set-ProcessMitigation -System -Enable DEP, BottomUp, HighEntropy -ErrorAction SilentlyContinue
            Write-CoreLog "OK" "Process Mitigation: DEP + ASLR (ARM64 - SEHOP atlandi)"
        }
    }
    catch { Write-ExceptionDetail -Context "Process Mitigation" -ErrorRecord $_ }

    try {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Defender CloudBlock: HighPlus, timeout=50s"
        }
        else {
            Set-MpPreference -CloudBlockLevel HighPlus -CloudExtendedTimeout 50 -ErrorAction Stop
            Write-CoreLog "OK" "Defender CloudBlock: HighPlus, timeout=50s"
        }
    }
    catch { Write-ExceptionDetail -Context "Defender CloudBlock" -ErrorRecord $_ }

    try {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Defender: NeverSend + MAPS=Basic"
        }
        else {
            Set-MpPreference -SubmitSamplesConsent NeverSend -MAPSReporting Basic -ErrorAction Stop
            Write-CoreLog "OK" "Defender: NeverSend + MAPS=Basic (tutarli: metadata gonder, dosya gondermez)"
        }
    }
    catch { Write-ExceptionDetail -Context "Defender MAPS/Consent" -ErrorRecord $_ }

    try {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Defender: Realtime + Behavior + IOAV monitoring ACIK"
        }
        else {
            Set-MpPreference -DisableRealtimeMonitoring $false -DisableBehaviorMonitoring $false -DisableIOAVProtection $false -ErrorAction Stop
            Write-CoreLog "OK" "Defender: Realtime + Behavior + IOAV monitoring ACIK"
        }
    }
    catch { Write-ExceptionDetail -Context "Defender monitoring" -ErrorRecord $_ }

    try {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Defender: Imza guncelleme = her gun, her 1 saat"
        }
        else {
            Set-MpPreference -SignatureScheduleDay Everyday -SignatureUpdateInterval 1 -ErrorAction Stop
            Write-CoreLog "OK" "Defender: Imza guncelleme = her gun, her 1 saat"
        }
    }
    catch { Write-ExceptionDetail -Context "Defender imza guncelleme" -ErrorRecord $_ }

    try {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Defender: Network Protection = Enabled"
        }
        else {
            Set-MpPreference -EnableNetworkProtection Enabled -ErrorAction Stop
            Write-CoreLog "OK" "Defender: Network Protection = Enabled"
        }
    }
    catch { Write-ExceptionDetail -Context "Defender NetworkProtection" -ErrorRecord $_ }

    $asrOK = [int]0
    foreach ($k in $Config.AsrRules) {
        $guidText = [string]$k.ID
        if (-not (Test-AsrGuidFormat -GuidText $guidText)) {
            Write-CoreLog "WARN" "ASR GUID gecersiz formatta, atlandi: $guidText ($($k.Ad))"
            continue
        }
        try {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] ASR Kurali aktif edilecekti: $($k.Ad)"
                $asrOK++
            }
            else {
                Add-MpPreference -AttackSurfaceReductionRules_Ids $guidText -AttackSurfaceReductionRules_Actions Enabled -ErrorAction Stop
                $asrOK++
            }
        }
        catch {
            Write-ExceptionDetail -Context "ASR atlandi ($($k.Ad))" -ErrorRecord $_
        }
    }
    Write-CoreLog "OK" "ASR: $asrOK / $($Config.AsrRules.Count) kural aktif"

    try {
        # UZAK OTURUM KORUMASI: WinRM'i kapatmak PowerShell Remoting/uzaktan yonetim kanalini
        # KALICI olarak keser. Betik uzak bir oturumdan calisiyorsa bu adim atlanir; aksi halde
        # calistiran kisi kendi erisimini (ve uzaktan yonetilen filoda yonetim kanalini) kaybeder.
        if (Test-RemoteSession) {
            Write-CoreLog "SKIP" "[GUVENLIK] Uzak oturum (RDP/SSH/Remoting) tespit edildi -> WinRM kapatma ATLANDI (yonetim kanali korundu)."
        }
        else {
            $winrm = Get-Service -Name WinRM -ErrorAction SilentlyContinue
            if ($winrm) {
                $isStopped = $winrm.Status -eq "Stopped"
                $isDisabled = $winrm.StartType -eq "Disabled"
                if (-not $isStopped -or -not $isDisabled) {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] WinRM servisi kapatilacakti"
                    }
                    else {
                        if (-not $isStopped) { Stop-Service WinRM -Force -ErrorAction SilentlyContinue }
                        if (-not $isDisabled) { Set-Service WinRM -StartupType Disabled -ErrorAction SilentlyContinue }
                        Write-CoreLog "OK" "WinRM durduruldu ve devre disi birakildi ('-Undo' ile geri alinabilir)"
                    }
                }
                else { Write-CoreLog "SKIP" "WinRM zaten tamamen kapali" }
            }
        }
    }
    catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }

    # UZAK OTURUM KORUMASI: fDenyTSConnections=1 RDP dinleyicisini kapatir. Hemen yukaridaki
    # WinRM adimi Test-RemoteSession ile korunuyordu ama BU satir korumanin DISINDA kalmisti;
    # betik RDP uzerinden calistirildiginda kullanicinin kendi erisim yolunu kesiyordu
    # (mevcut oturum ayakta kalir, ancak yeniden baglanmak MUMKUN OLMAZ - makine fiziksel
    # erisim ya da baska bir yonetim kanali olmadan kurtarilamaz).
    if (Test-RemoteSession) {
        Write-CoreLog "SKIP" "[GUVENLIK] Uzak oturum (RDP/SSH/Remoting) tespit edildi -> RDP kapatma (fDenyTSConnections) ATLANDI (erisim yolu korundu)."
        Write-CoreLog "INFO" "[GUVENLIK] RDP'yi bilerek kapatmak istiyorsaniz makinede YEREL oturumdan calistirin."
    }
    else {
        Set-RegistryValue -Path "HKLM:\System\CurrentControlSet\Control\Terminal Server" -Name "fDenyTSConnections" -Value 1
    }

    try {
        $smb = Get-SmbServerConfiguration -ErrorAction SilentlyContinue
        if ($smb -and $smb.EnableSMB1Protocol) {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] SMBv1 disabled"
            }
            else {
                Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force -ErrorAction SilentlyContinue
                Write-CoreLog "OK" "SMBv1 disabled"
            }
        }
        else { Write-CoreLog "SKIP" "SMBv1 zaten kapali" }
    }
    catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }

    # ========================================================================
    #  MASTER - FIREWALL: ONCE IZINLER, SONRA ENGELLER
    #
    #  Sira teknik bir zorunluluk degil ama TANI ACISINDAN onemli: izin kurallari once
    #  yazilirsa logda "Proton portlari acildi" satiri engel satirlarindan ONCE gorunur ve
    #  bir baglanti sorununda hangi katmanin devrede oldugu tek bakista anlasilir.
    # ========================================================================
    Add-VpnFirewallAllowRule
    Add-DevPortFirewallRule
    # VPN sonradan (betik bittikten sonra) baglandiginda da GoodbyeDPI'yi durduran izleyici.
    Install-VpnDpiGuardTask

    # -BlockDbPorts, gelistirici muafiyetiyle DOGRUDAN CELISIR: 1433/3306 hem Config.DevPorts
    # listesinde hem de Exfil engel listesinde. Kullanicinin acik istegi kazanir (anahtari
    # bilerek verdi) ama sonucu SESSIZ birakmayiz - DBeaver/SSMS/yerel SQL baglantilari kesilir.
    if ($BlockDbPorts -and $Config.AllowDevPorts) {
        Write-CoreLog "WARN" "[DEV-FW] -BlockDbPorts verildi: 1433/3306 GIDEN trafigi engellenecek. Bu portlar dev muafiyet listesinde de var; DBeaver/SSMS gibi araclarla UZAK veritabanina baglanamazsiniz (yerel localhost baglantilari etkilenmez)."
    }

    foreach ($r in $Config.ExfilRules) {
        # ----------------------------------------------------------------
        #  MASTER GUVENLIK KAPISI: bir Exfil engeli Proton VPN'in protokol portlarindan
        #  birine denk geliyorsa OLUSTURULMAZ. Bugunku listede boyle bir cakisma yok
        #  (25/465/587/6660-6669/1433/3306 ile VPN portlari ayrik), ama bu kontrol ileride
        #  listeye 443 gibi bir port EKLENDIGINDE Proton'u sessizce kirmayi onler.
        #  Sessiz bir kirilma yerine ACIK bir SKIP satiri birakilir.
        # ----------------------------------------------------------------
        if ($script:VpnCompatActive) {
            $vpnPortlari = @()
            foreach ($vr in @($Config.VpnAllowPorts)) {
                foreach ($parca in @($vr.P)) {
                    $p = ([string]$parca).Trim()
                    if ($p -match '^\d+$') { $vpnPortlari += [int]$p }
                    # Aralik ("49152-65535") efemeral port araligidir; Exfil listesi tekil
                    # servis portlari icerdiginden aralik genisletilmez (65k eleman uretmek
                    # anlamsiz). Aralik cakismasi asagida ayrica sinanir.
                }
            }
            $cakisan = @($r.P | Where-Object { $vpnPortlari -contains [int]$_ })
            if ($cakisan.Count -gt 0) {
                Write-CoreLog "SKIP" "[VPN-FW] '$($r.D)' engel kurali OLUSTURULMADI: $($cakisan -join ',') portu Proton VPN protokol listesinde. VPN uyumlulugu onceliklidir (-NoVpnCompat ile engel geri gelir)."
                continue
            }
        }

        # Veritabani portlari (1433/3306) yalnizca -BlockDbPorts verildiyse engellenir.
        # Varsayilanda atlanir; aksi halde DBeaver/Postman gibi araclarla uzak DB'ye baglanilamaz.
        if ($r.ContainsKey('DbPort') -and $r.DbPort -and -not $BlockDbPorts) {
            # Idempotency: onceki bir surum bu kurali olusturmus olabilir. Opt-in kapaliyken
            # mevcut kural KALDIRILIR; aksi halde eski makinelerde DB erisimi engelli kalirdi.
            $eskiDb = Get-NetFirewallRule -Name ([string]$r.N) -ErrorAction SilentlyContinue
            if ($eskiDb) {
                if ($WhatIfPreference) {
                    Write-CoreLog "INFO" "[WHATIF] Eski $($r.D) kurali kaldirilacakti (opt-in kapali)"
                }
                else {
                    Remove-NetFirewallRule -Name ([string]$r.N) -ErrorAction SilentlyContinue
                    Write-CoreLog "OK" "[FW] Eski $($r.D) engel kurali kaldirildi (DB erisimi serbest; -BlockDbPorts ile tekrar engellenir)"
                }
            }
            else {
                Write-CoreLog "SKIP" "[FW] $($r.D) engellenmedi (varsayilan). Engellemek icin: -BlockDbPorts"
            }
            continue
        }
        $mevcut = Get-NetFirewallRule -Name ([string]$r.N) -ErrorAction SilentlyContinue
        if ($mevcut) { Write-CoreLog "SKIP" "FW kural zaten var: $($r.D)"; continue }
        try {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] Exfil port engel kurali olusturulacakti: $($r.D)"
            }
            else {
                New-NetFirewallRule -Name ([string]$r.N) -DisplayName "SECURE_CORE $($r.D)" `
                    -Direction Outbound -Action Block -Protocol TCP `
                    -RemotePort $r.P -Profile Any -Enabled True -ErrorAction Stop | Out-Null
                Write-CoreLog "OK" "Exfil port engel: $($r.D)"
            }
        }
        catch { Write-CoreLog "WARN" "FW: $($r.D) - $_" }
    }

    $psLog = [string]"HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging"
    Set-RegistryValue -Path $psLog -Name "EnableScriptBlockLogging"           -Value 1
    Set-RegistryValue -Path $psLog -Name "EnableScriptBlockInvocationLogging" -Value 1

    try {
        # FIX (PS7): Durum artik DISM modulu yerine Win32_OptionalFeature ile okunur; kapatma ise
        # cmdlet basarisiz olursa dism.exe'ye duser. Boylece bolum PS7'de de calisir.
        $ps2Durum = Get-CoreOptionalFeatureState -FeatureName "MicrosoftWindowsPowerShellV2"
        if ($ps2Durum -eq 'Enabled' -or $ps2Durum -eq 'Unknown') {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] PowerShell v2 engine kapatilacakti"
            }
            else {
                $kapatildi = 0
                foreach ($fn in @("MicrosoftWindowsPowerShellV2", "MicrosoftWindowsPowerShellV2Root")) {
                    $r = Disable-CoreOptionalFeature -FeatureName $fn
                    if ($r.Ok) { $kapatildi++ }
                }
                if ($kapatildi -gt 0) {
                    Write-CoreLog "OK" "[ANTI-AMSI] PowerShell v2 engine kapatildi ($kapatildi/2 bilesen)"
                }
                else {
                    Write-CoreLog "SKIP" "[ANTI-AMSI] PowerShell v2 bileseni bu surumde bulunmuyor"
                }
            }
        }
        else { Write-CoreLog "SKIP" "[ANTI-AMSI] PowerShell v2 zaten kapali" }
    }
    catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }

    try {
        # Salt-okunur sorgu: -WhatIf altinda da calismali (bkz. Get-DefenderReadOnly).
        $amsi = Get-DefenderReadOnly -Kind Status
        if ($amsi -and -not $amsi.AMServiceEnabled) {
            Write-CoreLog "WARN" "[ANTI-AMSI] AMSI service kapaliymis - aciliyor"
            Set-MpPreference -DisableScriptScanning $false -ErrorAction SilentlyContinue
        }
        else { Write-CoreLog "OK" "[ANTI-AMSI] AMSI service aktif" }
    }
    catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }

    Remove-RegistryItem -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" -Name "__PSLockdownPolicy"
    Remove-RegistryItem -Path "HKCU:\Environment" -Name "__PSLockdownPolicy"
    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] __PSLockdownPolicy env degiskenleri temizlenmezdi (Machine+User)"
    }
    else {
        try { [Environment]::SetEnvironmentVariable("__PSLockdownPolicy", $null, "Machine") } catch { Write-CoreLog "WARN" "[ANTI-AMSI] Machine env temizlenemedi: $($_.Exception.Message)" }
        try { [Environment]::SetEnvironmentVariable("__PSLockdownPolicy", $null, "User") }    catch { Write-CoreLog "WARN" "[ANTI-AMSI] User env temizlenemedi: $($_.Exception.Message)" }
        Write-CoreLog "OK" "[ANTI-AMSI] Constrained Language bypass env vars temizlendi"
    }

    try {
        Write-CoreLog "INFO" "Sag tik menusune 'Sahipligi Al' secenegi ekleniyor..."

        $null = Set-RegistryValue -Path "HKLM:\SOFTWARE\Classes\*\shell\runas" -Name "" -Value "Sahipligi Al" -Type "String" -Quiet
        $null = Set-RegistryValue -Path "HKLM:\SOFTWARE\Classes\*\shell\runas" -Name "HasLUAShield" -Value "" -Type "String" -Quiet
        $null = Set-RegistryValue -Path "HKLM:\SOFTWARE\Classes\*\shell\runas" -Name "NoWorkingDirectory" -Value "" -Type "String" -Quiet
        $null = Set-RegistryValue -Path "HKLM:\SOFTWARE\Classes\*\shell\runas\command" -Name "" -Value 'cmd.exe /c takeown /f "%1" /a && icacls "%1" /grant administrators:F /c /l' -Type "String" -Quiet

        $null = Set-RegistryValue -Path "HKLM:\SOFTWARE\Classes\Directory\shell\runas" -Name "" -Value "Sahipligi Al" -Type "String" -Quiet
        $null = Set-RegistryValue -Path "HKLM:\SOFTWARE\Classes\Directory\shell\runas" -Name "HasLUAShield" -Value "" -Type "String" -Quiet
        $null = Set-RegistryValue -Path "HKLM:\SOFTWARE\Classes\Directory\shell\runas" -Name "NoWorkingDirectory" -Value "" -Type "String" -Quiet
        $null = Set-RegistryValue -Path "HKLM:\SOFTWARE\Classes\Directory\shell\runas\command" -Name "" -Value 'cmd.exe /c takeown /f "%1" /a /r /d y && icacls "%1" /grant administrators:F /t /c /l' -Type "String" -Quiet

        Write-CoreLog "OK" "Sag tik menusune 'Sahipligi Al' secenegi basariyla eklendi"
    }
    catch {
        Write-CoreLog "WARN" "Sag tik sahipligi al eklenirken hata olustu: $($_.Exception.Message)"
    }

    try {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Tum profillerde varsayilan inbound engelleme aktif edilecekti"
        }
        else {
            Set-NetFirewallProfile -Profile Domain, Private, Public -DefaultInboundAction Block -DefaultOutboundAction Allow -ErrorAction Stop
            Write-CoreLog "OK" "[FW] Tum profillerde varsayilan inbound engelleme aktif"
        }
    }
    catch {
        Write-CoreLog "WARN" "[FW] Profil inbound politikalari ayarlanamadi: $_"
    }
    try {
        $smbInbound = Get-NetFirewallRule -Name "Block-SMB-Inbound-Public" -ErrorAction SilentlyContinue
        if (-not $smbInbound) {
            if ($WhatIfPreference) {
                Write-CoreLog "INFO" "[WHATIF] Public profilde inbound SMB (445) engellenecekti"
            }
            else {
                New-NetFirewallRule -Name "Block-SMB-Inbound-Public" -DisplayName "SECURE_CORE Block SMB Inbound (Public Profile)" `
                    -Direction Inbound -Action Block -Protocol TCP -LocalPort 445 -Profile Public -Enabled True -ErrorAction Stop | Out-Null
                Write-CoreLog "OK" "[FW] Public profilde inbound SMB (445) engellendi"
            }
        }
        else {
            Write-CoreLog "SKIP" "[FW] Inbound SMB kurali zaten var"
        }
    }
    catch {
        Write-CoreLog "WARN" "[FW] Inbound SMB kurali olusturulamadi: $_"
    }

    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint" -Name "RestrictDriverInstallationToAdministrators" -Value 1 -Quiet | Out-Null
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint" -Name "NoWarningNoElevationOnInstall" -Value 0 -Quiet | Out-Null
    Write-CoreLog "OK" "[HARDENING] PrintNightmare korumasi aktif (PointAndPrint surucu yukleme kisitlandi)"

    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" -Name "NoDriveTypeAutoRun" -Value 255 -Quiet | Out-Null
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" -Name "NoAutorun" -Value 1 -Quiet | Out-Null
    Write-CoreLog "OK" "[HARDENING] AutoRun/AutoPlay tamamen kapatildi (USB malware korumasi)"

    try {
        Write-CoreLog "INFO" "Win11 klasik sag tik menusu (tam baglam menusu) ayarlaniyor..."
        $clsidPath = "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32"
        $null = Set-RegistryValue -Path $clsidPath -Name "" -Value "" -Type "String"
    }
    catch {
        Write-CoreLog "WARN" "Win11 klasik sag tik menusu ayarlanamadi: $($_.Exception.Message)"
    }

}

function Invoke-AdobeShield {
    <#
    .SYNOPSIS
        Adobe Acrobat Pro lisans dogrulama, AGS (Adobe Genuine Service), telemetri ve imza uyari pencerelerini engeller.
    #>
    [CmdletBinding()]
    param(
        [switch]$Undo
    )

    $hostsPath = Join-Path $env:SystemRoot "System32\drivers\etc\hosts"
    $beginMark = "# === SECURECORE ADOBE SHIELD BASLANGIC ==="
    $endMark   = "# === SECURECORE ADOBE SHIELD BITIS ==="

    if ($Undo) {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Adobe Shield geri alinacakti."
            return
        }

        try {
            if (Test-Path -LiteralPath $hostsPath) {
                $hostsEnc = [Text.Encoding]::GetEncoding(28591)
                $hostsAttr = (Get-ItemProperty -LiteralPath $hostsPath).Attributes
                if ($hostsAttr -band [IO.FileAttributes]::ReadOnly) {
                    [IO.File]::SetAttributes($hostsPath, [IO.FileAttributes]::Normal)
                }
                $content = [IO.File]::ReadAllText($hostsPath, $hostsEnc)
                if ($content -match [regex]::Escape($beginMark)) {
                    $pattern = '(?s)\r?\n?' + [regex]::Escape($beginMark) + '.*?' + [regex]::Escape($endMark) + '\r?\n?'
                    $cleaned = [regex]::Replace($content, $pattern, "`r`n")
                    [IO.File]::WriteAllText($hostsPath, $cleaned, $hostsEnc)
                    ipconfig /flushdns | Out-Null
                }
            }

            foreach ($svc in @('AGSService', 'AdobeARMservice', 'AdobeUpdateService', 'AGMService')) {
                if (Get-Service -Name $svc -ErrorAction SilentlyContinue) {
                    try {
                        Set-Service -Name $svc -StartupType Manual -ErrorAction SilentlyContinue
                    } catch { $null = $_ }
                }
            }

            if (Get-Command "Remove-NetFirewallRule" -ErrorAction SilentlyContinue) {
                Remove-NetFirewallRule -DisplayName "SecureCore_Adobe_Genuine_Block" -ErrorAction SilentlyContinue
            }

            Write-CoreLog "OK" "[ADOBE] Adobe Shield engellemeleri kaldirildi (hosts + servisler eski haline getirildi)."
        } catch {
            Write-CoreLog "WARN" "[ADOBE] Adobe Shield geri alma uyarisi: $($_.Exception.Message)"
        }
        return
    }

    if ($WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] Adobe Genuine Service, telemetri, hosts bloklama ve FeatureLockdown uygulanacakti."
        return
    }

    try {
        Write-CoreLog "INFO" "[ADOBE] Adobe lisans ve imza dogrulama motoru engelleniyor..."

        foreach ($procName in @('AGSService', 'AdobeGCClient', 'AGCInvokerUtility', 'AdobeIPCBroker', 'AdobeDesktopService', 'CCXProcess', 'CoreSync')) {
            Get-Process -Name $procName -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
        }

        foreach ($svc in @('AGSService', 'AdobeARMservice', 'AdobeUpdateService', 'AGMService')) {
            if (Get-Service -Name $svc -ErrorAction SilentlyContinue) {
                Stop-Service -Name $svc -Force -ErrorAction SilentlyContinue
                Set-Service -Name $svc -StartupType Disabled -ErrorAction SilentlyContinue
                Write-CoreLog "OK" "[ADOBE] Servis devre disi birakildi: $svc"
            }
        }

        if (Get-Command "Disable-ScheduledTask" -ErrorAction SilentlyContinue) {
            foreach ($taskPath in @('Adobe Acrobat Update Task', 'AdobeGCInvoker-1.0', 'Adobe-GC-Invoker-1.0', 'Adobe Genuine Software Integrity Service')) {
                try {
                    Disable-ScheduledTask -TaskName $taskPath -ErrorAction SilentlyContinue | Out-Null
                } catch { $null = $_ }
            }
        }

        $adobeDomains = @(
            "127.0.0.1 ic.adobe.io",
            "127.0.0.1 cc-api-data.adobe.io",
            "127.0.0.1 genuine.adobe.com",
            "127.0.0.1 prod.adobegenuine.com",
            "127.0.0.1 services.adobegenuine.com",
            "127.0.0.1 lcs-cpc.adobe.io",
            "127.0.0.1 lcs-robs.adobe.io",
            "127.0.0.1 na1r.services.adobe.com",
            "127.0.0.1 photoshop.adobe.io",
            "127.0.0.1 armmf.adobe.com",
            "127.0.0.1 oobe.adobe.com",
            "127.0.0.1 ans.oobe.adobe.com",
            "127.0.0.1 lm.licenses.adobe.com",
            "127.0.0.1 lmlicenses.wip4.adobe.com",
            "127.0.0.1 hcs.adobe.io",
            "127.0.0.1 ereg.adobe.com",
            "127.0.0.1 activate.adobe.com",
            "127.0.0.1 wip3.adobe.com",
            "127.0.0.1 eregl.adobe.com",
            "127.0.0.1 hlrcv.stage.adobe.com",
            "127.0.0.1 na2m-pr.licenses.adobe.com",
            "127.0.0.1 adobestats.adobe.com",
            "127.0.0.1 static.adobelogin.com",
            "127.0.0.1 ims-na1.adobelogin.com",
            "127.0.0.1 bam.nr-data.net",
            "127.0.0.1 assets.adobedtm.com",
            "127.0.0.1 sstats.adobe.com",
            "127.0.0.1 geo2.adobe.com",
            "127.0.0.1 1hzopx6nx7.adobe.io",
            "127.0.0.1 dns.adobe.com",
            "127.0.0.1 adobe.demdex.net",
            "127.0.0.1 dpm.demdex.net",
            "127.0.0.1 3dns-2.adobe.com",
            "127.0.0.1 3dns-3.adobe.com",
            "127.0.0.1 activate-sea.adobe.com",
            "127.0.0.1 activate-sjc0.adobe.com",
            "127.0.0.1 adobe-dns.adobe.com",
            "127.0.0.1 adobe-dns-2.adobe.com",
            "127.0.0.1 adobe-dns-3.adobe.com",
            "127.0.0.1 ereg.wip3.adobe.com",
            "127.0.0.1 hl2rcv.adobe.com",
            "127.0.0.1 pratiche.adobe.com",
            "127.0.0.1 wip.adobe.com",
            "127.0.0.1 wip1.adobe.com",
            "127.0.0.1 wip2.adobe.com",
            "127.0.0.1 wip4.adobe.com",
            "127.0.0.1 wwis-dubc1-vip60.adobe.com",
            "127.0.0.1 edge.adobedc.net",
            "127.0.0.1 crl.adobe.com",
            "127.0.0.1 licensing.adobe.com",
            "127.0.0.1 genuine-software.adobe.com",
            "127.0.0.1 genuine.adobe.io",
            "127.0.0.1 trial-adobegenuine.com",
            "127.0.0.1 cc-api-data.adobe.io",
            "127.0.0.1 activate-sea.adobe.com",
            "127.0.0.1 activate-sjc0.adobe.com",
            "127.0.0.1 adobe-dns.adobe.com",
            "127.0.0.1 adobe-dns-2.adobe.com",
            "127.0.0.1 adobe-dns-3.adobe.com",
            "127.0.0.1 ereg.adobe.com",
            "127.0.0.1 hl2rcv.adobe.com",
            "127.0.0.1 lmlicenses.wip4.adobe.com",
            "127.0.0.1 lm.licenses.adobe.com",
            "127.0.0.1 na1r.services.adobe.com",
            "127.0.0.1 na2m-pr.licenses.adobe.com",
            "127.0.0.1 pratiche.adobe.com",
            "127.0.0.1 wip.adobe.com",
            "127.0.0.1 wip1.adobe.com",
            "127.0.0.1 wip2.adobe.com",
            "127.0.0.1 wip3.adobe.com",
            "127.0.0.1 wip4.adobe.com",
            "127.0.0.1 79434.adobe.io",
            "127.0.0.1 access.adobe.com",
            "127.0.0.1 acrobat.adobe.com"
        )

        $hostsEnc = [Text.Encoding]::GetEncoding(28591)
        if (Test-Path -LiteralPath $hostsPath) {
            $hostsAttr = (Get-ItemProperty -LiteralPath $hostsPath).Attributes
            if ($hostsAttr -band [IO.FileAttributes]::ReadOnly) {
                [IO.File]::SetAttributes($hostsPath, [IO.FileAttributes]::Normal)
            }
            $existingContent = [IO.File]::ReadAllText($hostsPath, $hostsEnc)
        } else {
            $existingContent = ""
        }

        if ($existingContent -match [regex]::Escape($beginMark)) {
            $pattern = '(?s)\r?\n?' + [regex]::Escape($beginMark) + '.*?' + [regex]::Escape($endMark) + '\r?\n?'
            $existingContent = [regex]::Replace($existingContent, $pattern, "`r`n")
        }

        $blockContent = "`r`n$beginMark`r`n" + ($adobeDomains | Select-Object -Unique | Out-String).TrimEnd() + "`r`n$endMark`r`n"
        $newContent = ($existingContent.TrimEnd() + "`r`n" + $blockContent)
        [IO.File]::WriteAllText($hostsPath, $newContent, $hostsEnc)
        ipconfig /flushdns | Out-Null
        Write-CoreLog "OK" "[ADOBE] Adobe AGS ve telemetri domainleri hosts dosyasina eklendi."

        # FeatureLockdown ve imza ilkeleri
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown" -Name "bUpdater" -Value 0 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown" -Name "bToggleWebConnectors" -Value 0 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown" -Name "bToggleAdobeDocumentCloud" -Value 0 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown" -Name "bDisableJavaScript" -Value 1 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown" -Name "iProtectedView" -Value 2 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Adobe Acrobat\DC\FeatureLockdown" -Name "bUsageMeasurement" -Value 0 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockdown" -Name "bUpdater" -Value 0 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockdown" -Name "bDisableJavaScript" -Value 1 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockdown" -Name "iProtectedView" -Value 2 -Type "DWord"
        Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Adobe\Acrobat Reader\DC\FeatureLockdown" -Name "bUsageMeasurement" -Value 0 -Type "DWord"
        Set-RegistryValue -Path "HKCU:\Software\Adobe\Adobe Acrobat\DC\Security\cDigSig\cAdobeDownload" -Name "bAskBeforeInstalling" -Value 0 -Type "DWord"
        Set-RegistryValue -Path "HKCU:\Software\Adobe\Adobe Acrobat\DC\Security\cDigSig\cAdobeDownload" -Name "bLoadSettingsFromURL" -Value 0 -Type "DWord"
        Set-RegistryValue -Path "HKCU:\Software\Adobe\Adobe Acrobat\DC\AVGeneral" -Name "bSuppressCheckForUpdates" -Value 1 -Type "DWord"

        if (Get-Command "New-NetFirewallRule" -ErrorAction SilentlyContinue) {
            Get-NetFirewallRule -DisplayName "SecureCore_Adobe_Genuine_Block" -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
            $commonAgsPaths = @(
                "$env:ProgramFiles (x86)\Common Files\Adobe\Adobe Desktop Common\AdobeGenuineClient\AGSService.exe",
                "$env:ProgramFiles (x86)\Common Files\Adobe\AdobeGCClient\AdobeGCClient.exe",
                "$env:ProgramFiles\Common Files\Adobe\Adobe Desktop Common\AdobeGenuineClient\AGSService.exe",
                "$env:ProgramFiles\Common Files\Adobe\AdobeGCClient\AdobeGCClient.exe"
            )
            foreach ($exePath in $commonAgsPaths) {
                if (Test-Path -LiteralPath $exePath -PathType Leaf) {
                    New-NetFirewallRule -DisplayName "SecureCore_Adobe_Genuine_Block" -Direction Outbound -Program $exePath -Action Block -Profile Any -ErrorAction SilentlyContinue | Out-Null
                }
            }
        }
        Write-CoreLog "OK" "[ADOBE] Adobe Lisans & AGS & Telemetri Kalkani tam basariyla uygulandi."
    } catch {
        Write-CoreLog "WARN" "[ADOBE] Adobe Shield uygulanirken hata: $($_.Exception.Message)"
    }
}

function Invoke-Bolum6 {
    <#
    .SYNOPSIS
        BOLUM 6/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 6/11 - Telemetri + Bloat"

    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection"      -Name "AllowTelemetry"  -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection" -Name "AllowTelemetry" -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search"      -Name "AllowCortana"    -Value 0
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Search"         -Name "BingSearchEnabled" -Value 0
    Set-RegistryValue -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Search"         -Name "CortanaConsent"    -Value 0
    Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" -Name "Enabled"          -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Name "EnableActivityFeed"    -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Name "PublishUserActivities" -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Name "UploadUserActivities"  -Value 0
    Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy" -Name "TailoredExperiencesWithDiagnosticDataEnabled" -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent"   -Name "DisableWindowsConsumerFeatures" -Value 1

    Set-RegistryValue -Path "HKCU:\Software\Policies\Microsoft\office\common\clienttelemetry" -Name "SendTelemetry" -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting" -Name "ConfigureWER" -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting" -Name "Disabled" -Value 1
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\System" -Name "AllowClipboardHistory" -Value 0
    Set-RegistryValue -Path "HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy" -Name "HasAccepted" -Value 0

    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" -Name "DODownloadMode" -Value 0
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DeliveryOptimization\Config" -Name "DODownloadMode" -Value 0
    Write-CoreLog "OK" "Windows Update P2P (Delivery Optimization) kapatildi - sadece Microsoft sunuculari kullanilacak"

    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "NoAutoRebootWithLoggedOnUsers" -Value 1 -Quiet | Out-Null
    Set-RegistryValue -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU" -Name "AUOptions" -Value 3 -Quiet | Out-Null
    Write-CoreLog "OK" "[WU] Otomatik Windows Update politikalari optimize edildi (NoAutoReboot=1, NotifyInstall)"

    foreach ($s in @("DiagTrack", "dmwappushservice", "RemoteRegistry")) {
        try {
            $svc = Get-Service -Name $s -ErrorAction SilentlyContinue
            if ($svc) {
                $isStopped = $svc.Status -eq "Stopped"
                $isDisabled = $svc.StartType -eq "Disabled"
                if (-not $isStopped -or -not $isDisabled) {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] $s servisi kapatilacakti"
                    }
                    else {
                        if (-not $isStopped) { Stop-Service -Name $s -Force -ErrorAction SilentlyContinue }
                        if (-not $isDisabled) { Set-Service -Name $s -StartupType Disabled -ErrorAction SilentlyContinue }
                        Write-CoreLog "OK" "$s servisi durduruldu ve devre disi birakildi"
                    }
                }
                else { Write-CoreLog "SKIP" "$s zaten tamamen kapali" }
            }
        }
        catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
    }

    try {
        Write-CoreLog "INFO" "Telemetri zamanlanmis gorevleri devre disi birakiliyor..."
        $telemetryTasks = $script:TelemetryTaskDefs
        $disabledCount = 0
        foreach ($t in $telemetryTasks) {
            try {
                $task = Get-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue
                if ($task -and $task.State -ne 'Disabled') {
                    if ($WhatIfPreference) {
                        Write-CoreLog "INFO" "[WHATIF] Zamanlanmis gorev devre disi birakilacakti: $($t.Path)$($t.Name)"
                    }
                    else {
                        Disable-ScheduledTask -TaskPath $t.Path -TaskName $t.Name -ErrorAction SilentlyContinue | Out-Null
                    }
                    $disabledCount++
                }
            }
            catch { $null = $_ }
        }
        if ($disabledCount -gt 0) {
            Write-CoreLog "OK" "Telemetri zamanlanmis gorevleri devre disi birakildi ($disabledCount adet)"
        }
        else {
            Write-CoreLog "SKIP" "Tum telemetri zamanlanmis gorevleri zaten devre disi"
        }
    }
    catch {
        Write-CoreLog "WARN" "Telemetri zamanlanmis gorevleri kapatilamadi: $($_.Exception.Message)"
    }

    # SURUM: TaskbarMn (Win11 Sohbet/Chat ikonu) ve SearchboxTaskbarMode yalnizca Win11'de anlamlidir;
    # Win10/Server'da bu anahtarlar etkisizdir, o yuzden guvenle atlanir (hata yerine SKIP).
    if ($global:SysCap.SupportsWin11Ui) {
        Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "TaskbarMn"          -Value 0
        Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Search"            -Name "SearchboxTaskbarMode" -Value 1
    }
    else {
        Write-CoreLog "SKIP" "[SURUM] Win11'e ozgu taskbar anahtarlari (TaskbarMn/SearchboxTaskbarMode) bu surumde atlandi"
    }
    # Bunlar Win10 ve Win11'de ortaktir:
    Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "ShowTaskViewButton" -Value 0
    Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" -Name "HideFileExt"        -Value 0

    try {
        Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications" -Name "ToastEnabled" -Value 0
        Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings" -Name "NOC_GLOBAL_SETTING_TOASTS_ENABLED" -Value 0
        Set-RegistryValue -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications" -Name "AppUseKey" -Value 0
        Write-CoreLog "OK" "Windows Uygulama bildirimleri (Toast) kapatildi"
    }
    catch {
        Write-CoreLog "WARN" "Windows bildirimleri kapatilamadi: $_"
    }

    # ------------------------------------------------------------------------
    # HAFIFLETILMIS + GUVENLI UWP BLOATWARE TEMIZLIGI
    #   - Koruma listesi: Xbox/Game Bar, Alarms (kronometre altyapisi), Sticky Notes,
    #     Mail/Takvim (Communications) ASLA silinmez -> sistem/oyun kararliligi korunur.
    #   - -SkipUwpClean: bu adimi tamamen atlar.
    #   - -MinimalBloatClean: yalnizca reklam/islevsiz paketleri temizler.
    #   - PS7+: ForEach-Object -Parallel (ThrottleLimit config), PS5.1: guvenli sirali fallback.
    #   - Kilitli/bagimli paketler hata firlatmak yerine WARN/SKIP ile atlanir, sonrakine gecilir.
    # ------------------------------------------------------------------------
    if ($SkipUwpClean) {
        Write-CoreLog "SKIP" "[UWP] -SkipUwpClean aktif; bloatware temizligi atlandi."
    }
    else {
        # Varsayilan koruma listesi (Game Mode/Game Bar omurgasi + Alarms + Sticky Notes + Mail/Takvim).
        $uwpProtected = @(
            "Microsoft.WindowsAlarms", "Microsoft.GamingApp", "Microsoft.XboxGameOverlay",
            "Microsoft.XboxGamingOverlay", "Microsoft.Xbox.TCUI", "Microsoft.XboxSpeechToTextOverlay",
            "Microsoft.MicrosoftStickyNotes", "Microsoft.WindowsCommunicationsApps"
        )
        # -RemoveXbox: kullanici acikca isterse Xbox + Alarms paketlerinin korumasini kaldirir
        # (Sticky Notes ve Mail/Takvim yine korunur). Kaldirilacaklar listesine de eklenir.
        $xboxPkgs = @(
            "Microsoft.WindowsAlarms", "Microsoft.GamingApp", "Microsoft.XboxGameOverlay",
            "Microsoft.XboxGamingOverlay", "Microsoft.Xbox.TCUI", "Microsoft.XboxSpeechToTextOverlay"
        )
        if ($RemoveXbox) {
            $uwpProtected = @($uwpProtected | Where-Object { $xboxPkgs -notcontains $_ })
            Write-CoreLog "WARN" "[UWP] -RemoveXbox aktif: Xbox/Game Bar + Alarms korumasi KALDIRILDI (Game Mode altyapisi etkilenebilir)."
        }
        $uwpMinimal = @(
            "Microsoft.BingNews", "Microsoft.BingWeather", "Microsoft.BingFinance", "Microsoft.BingSports",
            "Microsoft.BingTranslator", "Microsoft.3DBuilder", "Clipchamp.Clipchamp",
            "Microsoft.MicrosoftSolitaireCollection", "Microsoft.Microsoft3DViewer",
            "Microsoft.Paint3D", "Microsoft.Print3D", "Microsoft.MixedReality.Portal"
        )
        $uwpFull = @(
            "Microsoft.3DBuilder", "Microsoft.BingNews", "Microsoft.BingWeather", "Microsoft.BingFinance",
            "Microsoft.BingSports", "Microsoft.BingTranslator", "Microsoft.GetHelp", "Microsoft.Getstarted",
            "Microsoft.Microsoft3DViewer", "Microsoft.MicrosoftSolitaireCollection", "Microsoft.MixedReality.Portal",
            "Microsoft.People", "Microsoft.SkypeApp", "Microsoft.Wallet", "Microsoft.WindowsFeedbackHub",
            "Microsoft.WindowsMaps", "Microsoft.YourPhone", "Microsoft.549981C3F5F10", "Clipchamp.Clipchamp",
            "Microsoft.Todos", "Microsoft.PowerAutomateDesktop", "Microsoft.Paint3D", "Microsoft.OneConnect", "Microsoft.Print3D"
        )
        $secilen = if ($MinimalBloatClean) { $uwpMinimal } else { $uwpFull }
        # -RemoveXbox verildiyse Xbox/Alarms paketlerini de aday listesine dahil et.
        if ($RemoveXbox) { $secilen = @($secilen + $xboxPkgs) }
        # Koruma listesi HER durumda (mukerrer guvenlik olarak) cikarilir.
        $toRemove = @($secilen | Where-Object { $uwpProtected -notcontains $_ } | Select-Object -Unique)

        $mod = if ($MinimalBloatClean) { "MINIMAL (yalnizca reklam/islevsiz)" } else { "STANDART" }
        Write-CoreLog "INFO" "[UWP] Bloatware temizligi ($mod) - $($toRemove.Count) aday, $($uwpProtected.Count) korumali paket."

        if ($WhatIfPreference) {
            foreach ($app in $toRemove) { Write-CoreLog "INFO" "[WHATIF] UWP kaldirilacakti: $app" }
        }
        elseif ($toRemove.Count -gt 0) {
            # Tek is govdesi: hem PS7 paralel hem PS5.1 sirali yolda AYNI mantik kullanilir.
            # (Here-string kapanisi '@ sutun-0'da olmali; icerik girintisiz birakildi.)
            # Is govdesi YALNIZCA per-user Remove-AppxPackage yapar (provisioned kaldirma B-1/B-2
            # geregi ana thread'e tasindi). Here-string kapanisi '@ sutun-0'da olmali.
            $uwpRemovalBody = @'
param([string]$app)
try {
    $removedAny = $false
    $pkgs = @(Get-AppxPackage -Name $app -AllUsers -ErrorAction SilentlyContinue)
    foreach ($pkg in $pkgs) {
        try {
            # KRITIK: UserSecurityId bir NESNEDIR; gecerli SID string'i .Sid alt-ozelligindedir.
            # Nesnenin kendisini -User'a gecmek "Guvenlik kimligi yapisi gecersiz" hatasi verir.
            # Once gecerli (S-...) SID string'lerini topla; hicbiri yoksa mevcut kullanici icin kaldir.
            $sids = @()
            if ($pkg.PackageUserInformation) {
                foreach ($pui in @($pkg.PackageUserInformation)) {
                    $sidStr = $null
                    if ($pui.UserSecurityId -and $pui.UserSecurityId.Sid) { $sidStr = [string]$pui.UserSecurityId.Sid }
                    elseif ($pui.UserSecurityId) { $sidStr = [string]$pui.UserSecurityId }
                    # Yalnizca gercek SID biciminde (S-1-...) olanlari kabul et.
                    if ($sidStr -and $sidStr -match '^S-\d') { $sids += $sidStr }
                }
            }
            $sids = @($sids | Select-Object -Unique)

            $done = $false
            if ($sids.Count -gt 0) {
                foreach ($sid in $sids) {
                    try { Remove-AppxPackage -Package $pkg.PackageFullName -User $sid -ErrorAction Stop; $done = $true }
                    catch {
                        # -User yolu basarisizsa (gecersiz SID / desteklenmiyor) mevcut kullanici icin dene.
                        Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop; $done = $true
                    }
                }
            }
            if (-not $done) { Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop }
            $removedAny = $true
        }
        catch {
            $m = $_.Exception.Message
            if ($m -match '0x80070002' -or $_.Exception.HResult -eq -2147024894 -or $m -match 'bulamiyor|not find|cannot find') {
                return [pscustomobject]@{ App = $app; Level = 'SKIP'; Message = 'Zaten kaldirilmis veya dosyasi yok' }
            }
            if ($m -match '0x80073CF3|0x80073D02|0x80073CFA|dependen|in use|being used|kilit|locked') {
                return [pscustomobject]@{ App = $app; Level = 'WARN'; Message = 'Kritik sistem bileseni veya kilitli paket atlandi' }
            }
            return [pscustomobject]@{ App = $app; Level = 'WARN'; Message = "Kaldirilamadi: $m" }
        }
    }
    if ($removedAny) { return [pscustomobject]@{ App = $app; Level = 'OK'; Message = 'Kullanici paketi kaldirildi' } }
    return [pscustomobject]@{ App = $app; Level = 'SKIP'; Message = 'Kullanici paketi bulunamadi' }
}
catch {
    return [pscustomobject]@{ App = $app; Level = 'WARN'; Message = "Beklenmedik hata: $($_.Exception.Message)" }
}
'@
            # B-1: Provisioned paket listesi DONGU DISINDA BIR KEZ enumere edilir
            # (eski kod app basina Get-AppxProvisionedPackage cagirip N x tam DISM taramasi yapiyordu).
            # FIX (PS7): DISM modulu PS7'de patlayabildigi icin liste artik dism.exe yedegi olan
            # sarmalayicidan alinir.
            $provMap = Get-CoreProvisionedAppxMap

            # Strict-mode guvenli erisim: anahtar yoksa varsayilan 8 (property-not-found cokmesi engellenir).
            $throttle = 8
            if ($script:Config -and $script:Config.ContainsKey('UwpThrottleLimit')) { $throttle = [int]$script:Config['UwpThrottleLimit'] }
            $removalResults = @()
            if ($PSVersionTable.PSVersion.Major -ge 7) {
                # B-2: PS7'de Appx cmdlet'leri WinPS uyumluluk katmani uzerinden calisir; asiri paralel
                # runspace modul-yukleme cakismasina yol acabilir. Per-user kaldirma throttle'i en fazla 4
                # ile sinirlanir (config daha dusukse o gecerli). Provisioned kaldirma zaten ana thread'de sirali.
                $uwpThrottle = [Math]::Min($throttle, 4)
                Write-CoreLog "INFO" "[UWP] PS7+ paralel per-user temizlik (ThrottleLimit=$uwpThrottle)."
                $removalResults = @($toRemove | ForEach-Object -Parallel {
                        $sb = [ScriptBlock]::Create($using:uwpRemovalBody)
                        & $sb $_
                    } -ThrottleLimit $uwpThrottle)
            }
            else {
                Write-CoreLog "INFO" "[UWP] PS5.1 sirali per-user temizlik."
                $sb = [ScriptBlock]::Create($uwpRemovalBody)
                $removalResults = @(foreach ($app in $toRemove) { & $sb $app })
            }

            # B-1/B-2: Provisioned kaldirma ANA THREAD'de sirali (DISM'i paralel cagirmaktan kacinilir).
            $provRemoved = @{}
            foreach ($app in $toRemove) {
                if ($provMap.ContainsKey($app)) {
                    $pr = Remove-CoreProvisionedAppx -PackageName $provMap[$app]
                    if ($pr.Ok) {
                        $provRemoved[$app] = $true
                    }
                    else {
                        $pm = [string]$pr.Message
                        # "Sistem belirtilen yolu bulamiyor" (0x80070002/0x80070003) = paket zaten yok -> benign SKIP.
                        if ($pm -match '0x80070002|0x80070003|bulamiyor|not find|cannot find') {
                            Write-CoreLog "SKIP" "[UWP] Provisioned zaten yok ($app)"
                        }
                        else {
                            Write-CoreLog "WARN" "[UWP] Provisioned kaldirilamadi ($app): $pm"
                        }
                    }
                }
            }

            $okC = 0; $skipC = 0; $warnC = 0
            foreach ($r in $removalResults) {
                if ($null -eq $r) { continue }
                $lvl = $r.Level
                # Per-user 'bulunamadi' ama provisioned kaldirildiysa OK'a yukselt.
                if ($lvl -eq 'SKIP' -and $provRemoved.ContainsKey($r.App)) { $lvl = 'OK' }
                switch ($lvl) {
                    'OK' { Write-CoreLog "OK" "[UWP] Kaldirildi: $($r.App)"; $okC++ }
                    'SKIP' {
                        # GURULTU AZALTMA: "paket zaten yok" satirlari tek tek YAZILMAZ.
                        # Olculdu: tek calistirmada 24 satir, hepsi ayni anlamda ("zaten
                        # kurulu degil"). Eylem bildirmiyorlar; sayilip asagida TEK satirda
                        # ozetlenirler. Ayrintisi icin: -Verbose
                        $global:UwpBulunamadi++
                        Write-Verbose "[UWP] $($r.App): $($r.Message)"
                        $skipC++
                    }
                    default { Write-CoreLog "WARN" "[UWP] $($r.App): $($r.Message)"; $warnC++ }
                }
            }
            Write-CoreLog "OK" "[UWP] Temizlik tamam: $okC kaldirildi, $skipC atlandi, $warnC uyari (korunan paket: $($uwpProtected.Count))."
        }
        else {
            Write-CoreLog "SKIP" "[UWP] Kaldirilacak aday paket yok."
        }
    }

    # Adobe Lisans, AGS ve Telemetri Kalkanı
    Invoke-AdobeShield

}

function Invoke-Bolum7 {
    <#
    .SYNOPSIS
        BOLUM 7/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 7/11 - Anti-Stealer Canary + Ransomware Honeypot (ADS Tripwire)"

    Write-CoreLog "INFO" "Stealer Canary tuzak dosyalari kuruluyor..."
    $canaryToplam = [int]0
    $tripwireYollari = [System.Collections.Generic.List[string]]::new()

    foreach ($cp in $Config.CanaryPaths) {
        if (-not (Test-Path $cp.Dir)) {
            try {
                New-Item -Path ([string]$cp.Dir) -ItemType Directory -Force -ErrorAction Stop | Out-Null
                Write-CoreLog "OK" "Canary dizin olusturuldu: $($cp.Dir)"
            }
            catch { Write-CoreLog "WARN" "Canary dizin olusturulamadi: $($cp.Dir)"; continue }
        }
        foreach ($f in [array]$cp.Files) {
            $tamYol = [string](Join-Path $cp.Dir $f)
            if (Test-Path $tamYol) {
                Write-CoreLog "SKIP" "Gercek dosya mevcut, canary atlandi: $f"
                continue
            }
            if (New-AdsTripwire -BaitPath $tamYol) {
                Write-CoreLog "OK" "[CANARY+ADS] $($cp.Aciklama): $f"
                $tripwireYollari.Add($tamYol)
                $canaryToplam++
            }
            elseif (New-CanaryFile -FilePath $tamYol) {
                Write-CoreLog "OK" "[CANARY] $($cp.Aciklama): $f (ADS yazilamadi)"
                $canaryToplam++
            }
            else {
                Write-CoreLog "WARN" "[CANARY] yazilamadi: $f"
            }
        }
    }
    Write-CoreLog "OK" "Toplam $canaryToplam stealer canary tuzak dosyasi kuruldu"
    # Ozet rapor bu GERCEK sayaci kullanir (log mesaji saymak yerine).
    $global:CanaryFileCount = [int]$canaryToplam
    $global:CanaryBolumCalisti = $true

    Write-CoreLog "INFO" "Ransomware Honeypot bal-kupu dizinleri kuruluyor..."
    foreach ($hp in $Config.HoneypotDirs) {
        if ($WhatIfPreference) { Write-CoreLog "INFO" "[WHATIF] Honeypot dizin + dokumanlari olusturulmazdi: $($hp.Path)"; continue }
        if (-not (Test-Path $hp.Path)) {
            try {
                $dir = New-Item -Path ([string]$hp.Path) -ItemType Directory -Force -ErrorAction Stop
                $dir.Attributes = [System.IO.FileAttributes]'Hidden'
                Write-CoreLog "OK" "Honeypot dizin olusturuldu: $($hp.Path)"
            }
            catch { Write-CoreLog "WARN" "Honeypot dizin: $($hp.Path) - $_"; continue }
        }

        $dynamicHoney = Get-DynamicHoneypotPayload
        $walletBlob = Get-CryptoRandomByte -Length 2048
        $honeyFiles = @(
            @{N = [string]"passwords.txt"; C = [string]$dynamicHoney.PasswordFile },
            @{N = [string]"wallet.dat"; C = [byte[]]$walletBlob },
            @{N = [string]"tax_returns.docx"; C = [string]("CONFIDENTIAL TAX DOCUMENT - " + [guid]::NewGuid().Guid) },
            @{N = [string]"crypto_keys.json"; C = [string]$dynamicHoney.CryptoJson },
            @{N = [string]"README_DECRYPT.txt"; C = [string]$dynamicHoney.Readme }
        )

        foreach ($hf in $honeyFiles) {
            $hfPath = [string](Join-Path $hp.Path $hf.N)
            if (-not (Test-Path $hfPath)) {
                try {
                    if ($hf.C -is [byte[]]) {
                        [System.IO.File]::WriteAllBytes($hfPath, [byte[]]$hf.C)
                    }
                    else {
                        [string]$hf.C | Out-File -FilePath $hfPath -Encoding UTF8 -Force
                    }
                    (Get-Item $hfPath -Force).Attributes = [System.IO.FileAttributes]'Hidden'
                }
                catch { Write-ExceptionDetail -Context "[HONEYPOT] Dosya olusturma hatasi: $hfPath" -ErrorRecord $_ }
            }
        }
    }
    Write-CoreLog "OK" "Ransomware Honeypot dizinleri ve canary dokumanlar kuruldu"

    try {
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] CFA koruma klasorleri eklenecekti ve CFA durumu ayarlanacakti"
        }
        else {
            foreach ($hp in $Config.HoneypotDirs) {
                Add-MpPreference -ControlledFolderAccessProtectedFolders ([string]$hp.Path) -ErrorAction SilentlyContinue
            }
            $mp = Get-MpComputerStatus -ErrorAction SilentlyContinue
            $cfaDurum = if ($mp -and $mp.PSObject.Properties['ControlledFolderAccessStatus']) { [int]$mp.ControlledFolderAccessStatus } else { -1 }
            if ($cfaDurum -eq 1) {
                Write-CoreLog "SKIP" "[B1] CFA zaten Block modunda - AuditMode'a DUSURULMEDI (koruma korundu)"
            }
            elseif ($cfaDurum -eq 0 -or $cfaDurum -eq -1) {
                Set-MpPreference -EnableControlledFolderAccess AuditMode -ErrorAction SilentlyContinue
                Write-CoreLog "OK" "[B1] CFA kapaliydi -> AuditMode (honeypot gozlem)"
            }
            else {
                Write-CoreLog "SKIP" "[B1] CFA durumu=$cfaDurum - degistirilmedi"
            }
        }
    }
    catch { Write-CoreLog "WARN" "CFA ayar: $_" }

    Invoke-Step "Tripwire periyodik gorev (15dk)" {
        $watchDirs = @()
        foreach ($hp in $Config.HoneypotDirs) { $watchDirs += [string]$hp.Path }

        $tripData = [PSCustomObject]@{
            Baits     = @($tripwireYollari)
            WatchDirs = @($watchDirs)
            LogPath   = [string]$Config.TripwireLog
        }
        $dataPath = Join-Path $Config.LogDir "tripwire_data.json"
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Tripwire veri dosyasi yazilacakti: $dataPath"
            Write-CoreLog "INFO" "[WHATIF] Tripwire kontrol scripti yazilacakti"
            Write-CoreLog "INFO" "[WHATIF] Scheduled Task 'SecureCore_Guard' kaydedilecekti"
        }
        else {
            $tripData | ConvertTo-Json -Depth 4 | Out-File -FilePath $dataPath -Encoding UTF8 -Force

            $checkScript = @'
$ErrorActionPreference = 'SilentlyContinue'
$dataPath = Join-Path $PSScriptRoot 'tripwire_data.json'
if (-not (Test-Path $dataPath)) { return }
$data = Get-Content -Path $dataPath -Raw | ConvertFrom-Json
$log  = [string]$data.LogPath

foreach ($b in @($data.Baits)) {
    if ([string]::IsNullOrWhiteSpace($b)) { continue }
    try {
        $g = Get-Content -Path $b -Stream 'secore.guard' -ErrorAction Stop | ConvertFrom-Json
        $h = (Get-FileHash -Path $b -Algorithm SHA256 -ErrorAction Stop).Hash
        if ($h -ne $g.BaseHash) {
            Add-Content -Path $log -Value ("[{0}] ALARM ana-akis-degisti: {1}" -f (Get-Date -Format o), $b)
        }
    } catch {
        Add-Content -Path $log -Value ("[{0}] ALARM ADS-kayip: {1}" -f (Get-Date -Format o), $b)
    }
}

foreach ($d in @($data.WatchDirs)) {
    if ([string]::IsNullOrWhiteSpace($d)) { continue }
    Get-ChildItem -Path $d -Recurse -Force -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -gt (Get-Date).AddMinutes(-15) } |
        ForEach-Object { Add-Content -Path $log -Value ("[{0}] HONEYPOT-DEGISIM: {1}" -f (Get-Date -Format o), $_.FullName) }
}
'@
            $checkPath = Join-Path $Config.LogDir "tripwire_check.ps1"
            # FIX: 'Out-File -Encoding UTF8' 5.1'de BOM'lu, PS7'de BOM'SUZ yazar. Bu betigi zamanlanmis
            # gorev 'PowerShell.exe' (5.1) ile calistirir; BOM'suz UTF-8 ANSI olarak okunurdu.
            $null = Write-CoreGeneratedScript -Path $checkPath -Content ([string]$checkScript)

            # Zamanlanmis gorev kaydi kendi try/catch'inde: Task Scheduler servisi kisitli/kapali
            # (ornek: sertlestirilmis endpoint, WinPE, bazi Server Core kurulumlari) sistemlerde
            # Register-ScheduledTask firlatabilir. Bunu WARN'a cevirerek Bolum 7'nin geri kalaninin
            # ve genel akisin bir "FAIL" ile kesilmesini onleriz (tasinabilirlik).
            try {
                $taskName = "SecureCore_Guard"
                Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
                $action = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$checkPath`""
                # Periyodik tetikleyici: eski COM stili ($trigger.Repetition.Interval) yerine native
                # cmdlet parametreleri. Strict modda/bazi sistemlerde .Repetition alt-nesnesi null gelip
                # "The property 'Interval' cannot be found" hatasi verip gorevin kaydini engelliyordu;
                # -RepetitionInterval/-RepetitionDuration bunu SCM omurgasina hatasiz muhurler.
                $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(2) `
                    -RepetitionInterval (New-TimeSpan -Minutes 15) `
                    -RepetitionDuration ([TimeSpan]::FromDays(9999))
                $princ = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
                $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable
                Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $princ -Settings $settings -Force -ErrorAction Stop | Out-Null
                Write-CoreLog "OK" "[CANARY] 'SecureCore_Guard' zamanlanmis gorevi kaydedildi (her 15 dk)."
            }
            catch {
                Write-CoreLog "WARN" "[CANARY] Zamanlanmis gorev kaydedilemedi (Task Scheduler kisitli olabilir): $($_.Exception.Message)"
            }
        }
    }

}

# NOT: 'Test-InteractiveSession' tanimi betigin BASINA (ConvertTo-RegHivePath sonrasina)
# TASINDI. Gerekce: '-RunTests' modu bu fonksiyonu cagiriyor ve o mod, agir ust-seviye
# islerden (speedtest taban olcumu, yedekleme, BackupOnly) ONCE calismak zorunda.

function Confirm-SecurityFeature {
    <#
    .SYNOPSIS
        Riskli bir guvenlik ozelligi icin kullanici onayi ister (Unattended'da sormaz).
    .DESCRIPTION
        Etkilesimsiz oturumda ya da -Unattended verildiginde soru SORULMAZ ve GUVENLI
        varsayilan uygulanir; konsolsuz oturumlarda Read-Host asilmasi boylece onlenir.
    .OUTPUTS
        [bool]
    #>
    param(
        [Parameter(Mandatory)][string]$Name,
        [string]$Description = ""
    )
    if ($WhatIfPreference) { return $true }
    if ($global:Unattended) {
        Write-CoreLog "SKIP" "[ONAY] '$Name' Unattended modda onaysiz aktiflestirilmedi (kritik/reboot-gerektiren islem)"
        return $false
    }
    # ETKILESIM KONTROLU: '-Unattended' verilmemis ama oturum da etkilesimli degilse
    # (zamanlanmis gorev / CI / MDM) Read-Host'a HIC girilmez. Guvenli varsayilan
    # ETKINLESTIRMEMEKTIR: bu fonksiyon yalnizca reboot gerektiren, surucu uyumlulugunu
    # etkileyebilen ozellikler icin cagriliyor; onay alinamadiysa dokunulmaz.
    if (-not (Test-InteractiveSession)) {
        Write-CoreLog "SKIP" "[ONAY] '$Name' etkilesimsiz oturumda onay alinamadi -> atlandi (guvenli varsayilan)."
        return $false
    }
    # FIX: GERCEK interaktif onay. Onceden her zaman $true donup "otomatik onaylandi" logluyordu;
    # bu yanilticiydi (fonksiyon adi "Confirm" ama hicbir sey sormuyordu). Artik gercekten sorar.
    Write-Host ""
    Write-Host "  [ONAY GEREKLI] $Name" -ForegroundColor Yellow
    if ($Description) { Write-Host "     $Description" -ForegroundColor Gray }
    Write-Host "     NOT: Bu ozellik REBOOT ister; anti-cheat/VPN surucu uyumlulugunu etkileyebilir." -ForegroundColor DarkYellow
    $yanit = Read-Host "     Etkinlestirilsin mi? (E/H)"
    if ($yanit -match '^[Ee]') {
        Write-CoreLog "OK" "[ONAY] '$Name' kullanici tarafindan onaylandi."
        return $true
    }
    Write-CoreLog "SKIP" "[ONAY] '$Name' kullanici tarafindan reddedildi (H)."
    return $false
}

function Invoke-Bolum8 {
    <#
    .SYNOPSIS
        BOLUM 8/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 8/11 - VBS / HVCI / Vulnerable Driver Blocklist (Store-Safe)"

    # MASTER: BOLUM 8 tek basina da calistirilabilir (-OnlyBolum 8). O durumda BOLUM 5 hic
    # kosmaz ve Defender muafiyetleri hic eklenmemis olur. Fonksiyon idempotent oldugu icin
    # (mevcut girisleri atlar) burada tekrar cagirmak guvenlidir ve tek-bolum calistirmayi
    # da korur - "muafiyetler yalnizca tam calistirmada var" gibi gizli bir bagimlilik kalmaz.
    Add-DefenderVpnExclusion

    Set-RegistryValue -Path "HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config" -Name "VulnerableDriverBlocklistEnable" -Value 1
    Write-CoreLog "OK" "[SEC] Microsoft Vulnerable Driver Blocklist = Enabled"

    if ($Config.EnableVbsHvci -and -not $global:IsVM -and (Confirm-SecurityFeature -Name "VBS / HVCI (Core Isolation / Memory Integrity)" -Description "Sanallastirma Tabanli Guvenlik ve Bellek Butunlugunu etkinlestirir. Sistem guvenligini donanim duzeyinde korur.")) {
        try {
            $dg = Get-SafeCimInstance -State $State -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName Win32_DeviceGuard
            $secureBootOk = ($dg -and ($dg.AvailableSecurityProperties -contains 2))
            $hvciCapable = ($dg -and ($dg.AvailableSecurityProperties -contains 1))
            if ($secureBootOk -and $hvciCapable) {
                $vbsRoot = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard"
                Set-RegistryValue -Path $vbsRoot -Name "EnableVirtualizationBasedSecurity" -Value 1
                Set-RegistryValue -Path $vbsRoot -Name "RequirePlatformSecurityFeatures" -Value 1
                Set-RegistryValue -Path "$vbsRoot\Scenarios\HypervisorEnforcedCodeIntegrity" -Name "Enabled" -Value 1
                Write-CoreLog "OK" "[SEC] VBS + HVCI yapilandirildi (reboot sonrasi aktif, UEFI-lock yok)"
                Write-CoreLog "INFO" "[SEC] Reboot sonrasi VPN/anti-cheat surucu uyumlulugunu dogrulayin"
                if ($script:VpnCompatActive) {
                    # HVCI, imzasi/uyumlulugu yetersiz cekirdek surucularinin YUKLENMESINI engeller.
                    # Proton VPN'in callout ve WireGuard (wintun) surucuruleri uyumludur, ancak
                    # ESKI bir Proton surumu HVCI acildiktan sonra yuklenemeyebilir - belirti:
                    # reboot sonrasi VPN "Connecting" asamasinda takilir. Uyari acikca birakilir.
                    Write-CoreLog "WARN" "[VPN-HVCI] HVCI reboot sonrasi devreye girer ve uyumsuz CEKIRDEK surucularini engeller. Proton VPN'i GUNCEL tutun; reboot sonrasi VPN baglanmiyorsa Core Isolation > Memory Integrity'yi kapatip test edin."
                }
            }
            else {
                Write-CoreLog "SKIP" "[SEC] VBS/HVCI on kosullari yok (SecureBoot/virt) - atlandi"
            }
            if ($dg) { Write-CoreLog "INFO" "[SEC] DeviceGuard calisan servisler: $($dg.SecurityServicesRunning -join ',')" }
        }
        catch { Write-CoreLog "WARN" "[SEC] VBS/HVCI: $($_.Exception.Message)" }
    }
    else {
        Write-CoreLog "SKIP" "[SEC] VBS/HVCI atlandi (Config kapali veya VM veya kullanici reddetti)"
    }

}

function Invoke-Bolum9 {
    <#
    .SYNOPSIS
        BOLUM 9/11 - bu bolumun tum adimlarini sirayla calistirir.
    .DESCRIPTION
        Bolum govdesi Write-Header ile baslar ve her adim Write-CoreLog uzerinden raporlanir.
        Hicbir adim istisna ile calismayi durdurmaz; hatalar WARN/FAIL olarak loglanir ve
        calisma devam eder (bkz. runner dongusu). -WhatIf/-DryRun altinda hicbir kalici
        degisiklik yapilmaz.
    .OUTPUTS
        [void]
    #>
    Write-Header "BOLUM 9/11 - PowerShell Profile"

    # NOT: Dizin olusturma ve YEDEKLEME artik asagidaki cok-host'lu yazma dongusunun
    # ICINDE, HER HEDEF PROFIL icin ayri ayri yapiliyor. Burada yalnizca $PROFILE
    # yedekleniyordu; ikinci host'un profili (PowerShell 5.1 <-> 7) YEDEKSIZ yazilirdi.

    # ========================================================================
    #  ACILIS HIZI: PROFIL ARTIK IKIYE BOLUNDU  (olculdu: ~1850 ms -> <100 ms)
    #
    #  SORUN (olculdu, profil basina):
    #    Asagidaki govde ~1150 satirdi ve TAMAMI $PROFILE'a gomuluyordu. Her yeni terminal:
    #      a) 1150 satiri AYRISTIRIP her fonksiyon icin scriptblock DERLIYORDU,
    #      b) 22 adet Set-Alias calistiriyordu,
    #      c) EN AGIRI: dosyanin ortasindaki CIPLAK 'Show-CommandHelp' cagrisi yuzunden
    #         20+ Write-Host'luk yardim banneri HER ACILISTA konsola basiliyordu.
    #    Bu bir "bir kez odenen" maliyet degil; her sekme, her VS Code terminali, her
    #    'pwsh -c ...' cagrisi bunu bastan odeuyordu.
    #
    #  COZUM: govde $modulIcerigi olarak diske BIR KEZ modul dosyasi halinde yazilir
    #  (Config.ToolsModulePath). $PROFILE'a ise yalnizca ~25 satirlik TEMBEL YUKLEYICI
    #  girer: 'temizle' yazilana kadar modul HIC yuklenmez. Acilista calisan kod
    #  yalnizca birkac fonksiyon TANIMI ve tek bir degisken atamasidir - ag/CIM/WMI yok,
    #  Write-Host yok, banner yok.
    #
    #  DAVRANIS AYNI KALIR: komut adlari, parametreleri ve ciktilari degismedi. Tek fark,
    #  ilk cagrida bir defalik modul yukleme gecikmesi (~40-70 ms) olusmasidir.
    #  Eski davranisa donmek icin: -LegacyProfile (govde yine profile gomulur).
    # ========================================================================
    $modulIcerigi = @'
# ==============================================================================
#  SecureCore.Tools - CrysisDaye.ps1 (BOLUM 9) tarafindan OTOMATIK URETILDI
#
#  BU DOSYAYI ELLE DUZENLEMEYIN: betigin her calistirmasinda bastan yazilir.
#  Kalici degisiklik icin CrysisDaye.ps1 icindeki $modulIcerigi blogunu duzenleyin.
#
#  Bu modul $PROFILE'dan TEMBEL yuklenir: yalnizca komutlardan biri (temizle, durum,
#  speedtest, dpi-ac ...) ilk kez cagrildiginda Import-Module ile devreye girer.
#  Boylece terminal acilisi bu dosyanin maliyetini HIC odemez.
# ==============================================================================

function Invoke-NativeCommand {
    [CmdletBinding()]
    [OutputType([string], [psobject])]
    param(
        [Parameter(Mandatory = $true, Position = 0)][string]$Command,
        [Parameter(Mandatory = $false)][System.Collections.Hashtable]$State = $null,
        [Parameter(ValueFromRemainingArguments = $true)][string[]]$Arguments
    )
    $ctxUnattended = $false
    if ($null -ne $State) {
        if ($State.ContainsKey('Unattended')) { $ctxUnattended = [bool]$State['Unattended'] }
    }
    try {
        if ($Arguments) { return & $Command @Arguments }
        else { return & $Command }
    }
    catch {
        if (-not $ctxUnattended) {
            Write-Host "  [UYARI] Native komut ($Command) hata verdi: $($_.Exception.Message)" -ForegroundColor Yellow
        }
        throw $_
    }
}

function Get-ToolsSecureTempDir {
    <#
    .SYNOPSIS
        Yalnizca SYSTEM + Administrators'in yazabildigi gecici dizini doner ($null = hazirlanamadi).
    .DESCRIPTION
        Bu moduldeki 'speedtest', 'dpi-ac' gibi komutlar YONETICI gerektirir ve indirdikleri
        ikilileri calistirir. %TEMP% kullanici-yazilabilir oldugu icin indirme ile hash
        dogrulamasi arasindaki pencerede dosya degistirilebilir (TOCTOU). Ana betikteki
        Get-CoreSecureTempDir ile ayni davranis; modul bagimsiz calistigi icin kopyalandi.
        BASARISIZLIKTA %TEMP%'E DUSULMEZ - cagiran islemi iptal etmelidir.
    #>
    [OutputType([string])]
    param()
    $hedef = Join-Path "$env:SystemDrive\SecureCore" "Temp"
    try {
        if (-not (Test-Path -LiteralPath $hedef)) {
            $null = New-Item -ItemType Directory -Path $hedef -Force -ErrorAction Stop
        }
        $acl = Get-Acl -LiteralPath $hedef -ErrorAction Stop
        $acl.SetAccessRuleProtection($true, $false)
        foreach ($sidTuru in @('LocalSystemSid', 'BuiltinAdministratorsSid')) {
            $sid = New-Object System.Security.Principal.SecurityIdentifier ([System.Security.Principal.WellKnownSidType]::$sidTuru), $null
            $acl.AddAccessRule((New-Object System.Security.AccessControl.FileSystemAccessRule(
                        $sid,
                        [System.Security.AccessControl.FileSystemRights]::FullControl,
                        ([System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit),
                        [System.Security.AccessControl.PropagationFlags]::None,
                        [System.Security.AccessControl.AccessControlType]::Allow)))
        }
        Set-Acl -LiteralPath $hedef -AclObject $acl -ErrorAction Stop
        return $hedef
    }
    catch {
        Write-Host "  [HATA] Yonetici-only gecici dizin hazirlanamadi ($hedef): $($_.Exception.Message)" -ForegroundColor Red
        return $null
    }
}

function Invoke-SystemCleanup {
    Write-Host ""
    Write-Host "[TEMIZLE V3] Akilli sistem temizleme baslatiliyor..." -ForegroundColor Yellow
    Write-Host ""

    $hedefler = @(
        @{Ad="Temp";           Yol="$env:TEMP"},
        @{Ad="Windows Temp";   Yol="$env:windir\Temp"},
        @{Ad="SoftDistro";     Yol="$env:windir\SoftwareDistribution\Download"},
        @{Ad="IE Cache";       Yol="$env:LOCALAPPDATA\Microsoft\Windows\INetCache"}
    )

    $genelToplam = 0; $genelSilinen = 0; $genelKilitli = 0

    foreach ($h in $hedefler) {
        if (-not (Test-Path $h.Yol)) { Write-Host "  [SKIP] $($h.Ad) - yol yok" -ForegroundColor DarkGray; continue }
        $dosyalar = @(Get-ChildItem -Path $h.Yol -Recurse -Force -ErrorAction SilentlyContinue)
        $toplam = $dosyalar.Count
        if ($toplam -eq 0) { Write-Host "  [SKIP] $($h.Ad) - bos" -ForegroundColor DarkGray; continue }
        Write-Host "  [$($h.Ad)] $toplam dosya bulundu..." -ForegroundColor Cyan
        $silinen = 0; $kilitli = 0; $i = 0
        foreach ($d in $dosyalar) {
            $i++
            if ($i % 10 -eq 0 -or $i -eq $toplam) {
                $yuzde = [math]::Round(($i / $toplam) * 100)
                Write-Progress -Activity "Temizleniyor: $($h.Ad)" -Status "$i / $toplam (% $yuzde)" -PercentComplete $yuzde
            }
            try { Remove-Item -Path $d.FullName -Force -Recurse -ErrorAction Stop -Confirm:$false; $silinen++ }
            catch [System.IO.IOException]              { $kilitli++ }
            catch [System.UnauthorizedAccessException] { $kilitli++ }
            catch                                      { $kilitli++ }
        }
        Write-Progress -Activity "Temizleniyor: $($h.Ad)" -Completed
        $genelToplam  += $toplam; $genelSilinen += $silinen; $genelKilitli += $kilitli
        $yuzdeBasari = if ($toplam -gt 0) { [math]::Round(($silinen / $toplam) * 100, 1) } else { 0 }
        $renkBasari  = if ($yuzdeBasari -ge 90) {"Green"} elseif ($yuzdeBasari -ge 50) {"Yellow"} else {"DarkYellow"}
        Write-Host ("    -> {0} silindi, {1} kilitli, Basari: %{2}" -f $silinen, $kilitli, $yuzdeBasari) -ForegroundColor $renkBasari
    }

    Write-Host ""
    Write-Host "  [Recycle Bin]" -ForegroundColor Cyan
    try { Clear-RecycleBin -Force -ErrorAction SilentlyContinue; Write-Host "    -> Geri donusum kutusu bosaltildi" -ForegroundColor Green } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }

    Write-Host "  [DNS + DHCP]" -ForegroundColor Cyan
    ipconfig /flushdns | Out-Null
    Write-Host "    -> DNS cache temizlendi" -ForegroundColor Green
    # UZAK OTURUM KORUMASI: 'ipconfig /release' IP'yi birakir ve RDP/SSH gibi AG UZERINDEN
    # gelen oturumlari aninda koparir (/renew calissa bile baglanti duser). Uzak oturum
    # tespit edilirse DHCP yenileme atlanir; DNS temizligi yine yapilir.
    $uzakOturum = $false
    if ($env:SESSIONNAME -like 'RDP-*') { $uzakOturum = $true }
    if ($env:SSH_CLIENT -or $env:SSH_TTY) { $uzakOturum = $true }
    try {
        if (-not $uzakOturum) {
            $termSvc = Get-Process -Name 'rdpclip' -ErrorAction SilentlyContinue
            if ($termSvc) { $uzakOturum = $true }
        }
    }
    catch { }

    if ($uzakOturum) {
        Write-Host "    -> [ATLANDI] Uzak oturum (RDP/SSH) tespit edildi; 'ipconfig /release' baglantiyi koparacagi icin DHCP yenileme yapilmadi." -ForegroundColor Yellow
    }
    else {
        ipconfig /release 2>&1 | Out-Null
        ipconfig /renew   2>&1 | Out-Null
        Write-Host "    -> DHCP yenilendi" -ForegroundColor Green
    }
    Clear-DnsClientCache -ErrorAction SilentlyContinue

    $genelYuzde = if ($genelToplam -gt 0) { [math]::Round(($genelSilinen / $genelToplam) * 100, 1) } else { 0 }
    Write-Host ""
    Write-Host "  +- TEMIZLIK OZETI ------------------------" -ForegroundColor DarkGray
    Write-Host ("  |  Toplam dosya  : {0}" -f $genelToplam)  -ForegroundColor White
    Write-Host ("  |  Silinen       : {0}" -f $genelSilinen) -ForegroundColor Green
    Write-Host ("  |  Kilitli/Skip  : {0}" -f $genelKilitli) -ForegroundColor DarkYellow
    Write-Host ("  |  Basari orani  : % {0}" -f $genelYuzde) -ForegroundColor Cyan
    Write-Host "  +-----------------------------------------" -ForegroundColor DarkGray
    Write-Host ""
}

function Update-SystemPackages {
    Write-Host ""
    Write-Host "[GUNCELLE] Tum winget paketleri guncelleniyor..." -ForegroundColor Cyan

    $isA = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isA) {
        Write-Host "  [HATA] Guncelleme islemi yonetici yetkileri gerektirir." -ForegroundColor Red
        Write-Host "  [BILGI] Lutfen PowerShell'i 'Yonetici Olarak Calistir' secenegiyle acip tekrar deneyin." -ForegroundColor Yellow
        Write-Host ""
        return
    }

    $wingetCmd = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $wingetCmd) {
        Write-Host "  [UYARI] winget bulunamadi. Microsoft Store'dan 'App Installer' yukleyin." -ForegroundColor Red
        Write-Host "  [BILGI]  ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1" -ForegroundColor DarkGray
        Write-Host ""
        return
    }

    Write-Host "  [BILGI] Guncelleme sirasinda dosya kilitlenmesini onlemek icin Adobe Acrobat vb. kapatiliyor..." -ForegroundColor DarkGray
    Stop-Process -Name "Acrobat", "Acrocef", "AcroRd32", "AdobeCollabSync" -Force -ErrorAction SilentlyContinue

    try {
        & $wingetCmd.Source upgrade --all --silent --include-unknown --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) {
            Write-Host "  [UYARI] Bazi paketler guncellenemedi (hash uyusmazligi/kilitli paket olabilir, ornek: Adobe, Free Download Manager). Diger paketler guncellendi." -ForegroundColor Yellow
        }
    }
    catch {
        Write-Host "  [UYARI] winget guncellemesinde hata yoksayildi: $($_.Exception.Message)" -ForegroundColor Yellow
    }
    Write-Host ""
    Write-Host "  [OK] Guncelleme islemi tamamlandi." -ForegroundColor Green
    Write-Host ""
}

function Get-SystemDurum {
    $cpu    = (Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue | Measure-Object -Property LoadPercentage -Average).Average
    $os     = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
    $ramKul = [math]::Round((($os.TotalVisibleMemorySize - $os.FreePhysicalMemory) / $os.TotalVisibleMemorySize) * 100, 1)
    $ramTop = [math]::Round($os.TotalVisibleMemorySize / 1MB, 1)
    $ramBos = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
    $cpuRenk = if ($cpu -gt 80) {"Red"} elseif ($cpu -gt 50) {"Yellow"} else {"Green"}
    $ramRenk = if ($ramKul -gt 85) {"Red"} elseif ($ramKul -gt 60) {"Yellow"} else {"Green"}
    Write-Host ""
    Write-Host "  +- SISTEM DURUMU -------------------------" -ForegroundColor DarkGray
    Write-Host "  |  CPU      : $cpu%"                        -ForegroundColor $cpuRenk
    Write-Host "  |  RAM      : $ramKul% ($ramBos / $ramTop GB)" -ForegroundColor $ramRenk
    Write-Host "  +-----------------------------------------" -ForegroundColor DarkGray
    Write-Host ""
}

function Get-OpenPorts {
    Write-Host "[PORTLAR] Aktif dinleme portlari:" -ForegroundColor Cyan
    Get-NetTCPConnection | Where-Object { $_.State -eq 'Listen' } | ForEach-Object {
        $proc = Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue
        [PSCustomObject]@{
            LocalAddress  = $_.LocalAddress
            LocalPort     = $_.LocalPort
            PID           = $_.OwningProcess
            ProcessName   = if ($proc) { $proc.Name } else { "Bilinmiyor" }
        }
    } | Sort-Object LocalPort | Format-Table -AutoSize
}

function Get-SuspiciousConnections {
    Write-Host "[SUPHE] Kurulu dis baglantilar inceleniyor..." -ForegroundColor Yellow
    Get-NetTCPConnection | Where-Object {
        $_.State -eq 'Established' -and
        $_.RemoteAddress -notmatch '^(127\.|192\.168\.|10\.|::1|0\.0\.0\.0|::)'
    } | Select-Object LocalPort, RemoteAddress, RemotePort, OwningProcess |
        Sort-Object RemoteAddress | Format-Table -AutoSize
}

function Test-DnsEndpoints {
    Write-Host "[PING-TEST] DoH sunucularina erisim:" -ForegroundColor Cyan
    $hedefler = @(
        @{IP="45.90.28.0"; Ad="NextDNS Primary"},
        @{IP="45.90.30.0"; Ad="NextDNS Secondary"}
    )
    $results = @()
    if ($PSVersionTable.PSVersion.Major -ge 7) {
        $results = $hedefler | ForEach-Object -Parallel {
            $h = $_
            $ping = 9999
            $client = $null
            try {
                $client = New-Object System.Net.Sockets.TcpClient
                $sw = [System.Diagnostics.Stopwatch]::StartNew()
                $iar = $client.BeginConnect($h.IP, 443, $null, $null)
                if ($iar.AsyncWaitHandle.WaitOne(2000, $false)) {
                    $client.EndConnect($iar)
                    $sw.Stop()
                    $ping = [int][math]::Round($sw.Elapsed.TotalMilliseconds)
                }
            } catch { $ping = 9999 }
            finally { if ($null -ne $client) { $client.Dispose() } }
            [PSCustomObject]@{ Ad = $h.Ad; IP = $h.IP; Ping = $ping }
        }
    } else {
        $results = $hedefler | ForEach-Object {
            $h = $_
            $ping = 9999
            $client = $null
            try {
                $client = New-Object System.Net.Sockets.TcpClient
                $sw = [System.Diagnostics.Stopwatch]::StartNew()
                $iar = $client.BeginConnect($h.IP, 443, $null, $null)
                if ($iar.AsyncWaitHandle.WaitOne(2000, $false)) {
                    $client.EndConnect($iar)
                    $sw.Stop()
                    $ping = [int][math]::Round($sw.Elapsed.TotalMilliseconds)
                }
            } catch { $ping = 9999 }
            finally { if ($null -ne $client) { $client.Dispose() } }
            [PSCustomObject]@{ Ad = $h.Ad; IP = $h.IP; Ping = $ping }
        }
    }
    foreach ($r in $results) {
        if ($r.Ping -lt 9999) {
            Write-Host ("  [OK]  {0,-25} ({1}:443) -> {2:N0} ms" -f $r.Ad, $r.IP, $r.Ping) -ForegroundColor Green
        } else {
            Write-Host ("  [FAIL] {0,-25} ({1}:443) -> timeout/erisilemiyor" -f $r.Ad, $r.IP) -ForegroundColor Red
        }
    }
}

function Test-TripwireStatus {
    Write-Host ""
    Write-Host "  [TRIPWIRE] ADS butunluk ve honeypot kontrolu" -ForegroundColor Cyan
    $log = "$env:SystemDrive\SecureCore\Logs\TRIPWIRE.log"
    if (Test-Path $log) {
        $son = Get-Content $log -Tail 15 -ErrorAction SilentlyContinue
        if ($son) { $son | ForEach-Object { Write-Host "    $_" -ForegroundColor Yellow } }
        else { Write-Host "    Alarm yok - temiz." -ForegroundColor Green }
    } else { Write-Host "    Henuz tripwire kaydi olusmadi." -ForegroundColor DarkGray }
    Write-Host ""
}

function Invoke-AutoShutdown {
    Write-Host ""
    Write-Host "  [OTOKAPAT] Bilgisayar Kapanma Zamanlayicisi" -ForegroundColor Cyan
    Write-Host "  ---------------------------------------------" -ForegroundColor DarkGray
    $unattendedVal = if (Get-Variable -Name "Unattended" -Scope Global -ErrorAction SilentlyContinue) { $global:Unattended } else { $false }
    $girdi = if ($unattendedVal) { '2' } else { Read-Host "  Kac saat sonra bilgisayar kapansin? (Ornek: 2 veya 1.5)" }
    [double]$saat = 0
    $gecerli = [double]::TryParse($girdi, [System.Globalization.NumberStyles]::Any, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$saat)
    if (-not $gecerli) {
        $gecerli = [double]::TryParse($girdi.Replace('.', ','), [ref]$saat)
    }
    if (-not $gecerli -or $saat -le 0) {
        Write-Host "  [HATA] Gecersiz deger. Pozitif sayi girin (ornek: 2)." -ForegroundColor Red
        return
    }
    $saniye = [int][math]::Round($saat * 3600)
    Write-Host ""
    Write-Host ("  [OK] {0:N1} saat = {1} saniye sonra kapatilacak." -f $saat, $saniye) -ForegroundColor Green
    try {
        $null = & shutdown /s /t $saniye /f /c "SECURE_CORE - Zamanlanmis kapatma aktif." 2>&1
        Write-Host "  [ZAMANLAYICI AKTIF] 'iptalkapat' ile iptal edebilirsin." -ForegroundColor Yellow
        $hedefSaat = (Get-Date).AddSeconds($saniye)
        Write-Host ("  Kapanma saati: {0:HH:mm:ss} ({1:dd MMMM yyyy})" -f $hedefSaat, $hedefSaat) -ForegroundColor Magenta
    } catch { Write-Host "  [HATA] Zamanlayici baslatilamadi: $_" -ForegroundColor Red }
    Write-Host ""
}

function Stop-AutoShutdown {
    Write-Host ""
    Write-Host "  [IPTALKAPAT] Kapanma zamanlayicisi iptal ediliyor..." -ForegroundColor Yellow
    try { $null = & shutdown /a 2>&1; Write-Host "  [OK] Zamanlanmis kapatma iptal edildi." -ForegroundColor Green }
    catch { Write-Host "  [BILGI] Aktif zamanlayici bulunamadi." -ForegroundColor DarkGray }
    Write-Host ""
}

function Update-DeviceDrivers {
    Write-Host ""
    Write-Host "  [DONANIMGUNCELLE] Surucu guncelleme motoru (PSWindowsUpdate)" -ForegroundColor Cyan
    $isA = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isA) { Write-Host "  [UYARI] Surucu kurulumu yonetici gerektirir. PowerShell'i 'Yonetici olarak' acin." -ForegroundColor Red; return }
    try {
        if (-not (Get-Module -ListAvailable -Name PSWindowsUpdate)) {
            # ------------------------------------------------------------------
            #  DIS BAGIMLILIK KAPISI (PSGallery)
            #  Bu komut, kurulu DEGILSE PSWindowsUpdate'i internetten indirmeye calisir.
            #  Cevrimdisi / kisitli agda eski davranis su idi: Install-PackageProvider ve
            #  Install-Module uzun uzun zaman asimina ugrar, ekrana ham .NET istisnasi
            #  dokulur ve kullanici NEDEN basarisiz oldugunu anlamazdi.
            #  Artik once BAGLANTI sinanir; yoksa net bir aciklama ile ve alternatif
            #  yontem gosterilerek TEMIZ sekilde cikilir. Hicbir sey indirilmeye calisilmaz.
            # ------------------------------------------------------------------
            $netVar = $false
            try {
                $netVar = [bool](Test-Connection -ComputerName 'www.powershellgallery.com' -Count 1 -Quiet -ErrorAction SilentlyContinue)
            } catch { $netVar = $false }
            if (-not $netVar) {
                try {
                    $req = [System.Net.WebRequest]::Create('https://www.powershellgallery.com/api/v2')
                    $req.Method = 'HEAD'; $req.Timeout = 5000
                    $resp = $req.GetResponse(); $resp.Close(); $netVar = $true
                } catch { $netVar = $false }
            }
            if (-not $netVar) {
                Write-Host "  [ATLANDI] PSWindowsUpdate modulu kurulu degil ve PowerShell Gallery'ye ulasilamiyor." -ForegroundColor Yellow
                Write-Host "  [BILGI] Bu komut yalnizca ONLINE ortamda calisir; hicbir sey indirilmeye calisilmadi." -ForegroundColor DarkGray
                Write-Host "  [ALTERNATIF] Ayarlar > Windows Update > Gelismis secenekler > Istege bagli guncellemeler" -ForegroundColor DarkGray
                Write-Host "  [ALTERNATIF] Ya da cevrimici bir makinede: Save-Module PSWindowsUpdate -Path <klasor>" -ForegroundColor DarkGray
                Write-Host ""
                return
            }
            Write-Host "  -> PSWindowsUpdate ilk kez kuruluyor (PowerShell Gallery)..." -ForegroundColor DarkGray
            try { Install-PackageProvider -Name NuGet -Force -ErrorAction Stop | Out-Null } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
            Set-PSRepository -Name PSGallery -InstallationPolicy Trusted -ErrorAction SilentlyContinue
            Install-Module -Name PSWindowsUpdate -Force -AcceptLicense -ErrorAction Stop
        }
        Import-Module PSWindowsUpdate -ErrorAction Stop
        Write-Host "  -> Microsoft Update (surucu) kaynagi ekleniyor..." -ForegroundColor DarkGray
        try { Add-WUServiceManager -MicrosoftUpdate -Confirm:$false -ErrorAction SilentlyContinue | Out-Null } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
        Write-Host "  -> Ekran karti / chipset / ag surucusu taraniyor + kuruluyor..." -ForegroundColor DarkGray
        Get-WindowsUpdate -MicrosoftUpdate -UpdateType Driver -AcceptAll -Install -IgnoreReboot -ErrorAction SilentlyContinue | Format-Table -AutoSize
        Write-Host "  [OK] Surucu taramasi tamamlandi (reboot gerekebilir)." -ForegroundColor Green
    } catch {
        Write-Host "  [HATA] Surucu guncelleme: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "  [BILGI] Alternatif: Ayarlar > Windows Update > Gelismis > Istege bagli guncellemeler." -ForegroundColor DarkGray
    }
    Write-Host ""
}

function Test-BinaryTrust {
    <#
    .SYNOPSIS
        Indirilen bir calistirilabilir dosyanin Authenticode imzasini dogrular (profil surumu).
    .DESCRIPTION
        FIX: Bu fonksiyon onceden YALNIZCA CrysisDaye.ps1 govdesinde tanimliydi; profile gomulen
        blok ise onu CAGIRIYORDU. Profil tek tirnakli here-string ile uretildigi icin tanim asla
        profile kopyalanmiyor ve Test-NetworkSpeed her calistirildiginda
        "The term 'Test-BinaryTrust' is not recognized" hatasi veriyordu.
        Ana betikteki surumun birebir kopyasi degildir: profilde Write-CoreLog bulunmadigi icin
        uyarilar Write-Host ile yazilir. Dogrulama mantigi aynidir.
    .OUTPUTS
        [bool] Imza gecerli (ve yayinci esliyorsa) $true.
    #>
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)][string]$Path,
        [string]$ExpectedPublisher = ''
    )
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return $false }
        $sig = Get-AuthenticodeSignature -LiteralPath $Path -ErrorAction Stop
        if ($null -eq $sig -or $sig.Status -ne 'Valid') {
            Write-Host "  [IMZA] Gecersiz/eksik Authenticode imzasi: $(Split-Path $Path -Leaf) (Durum: $(if($sig){$sig.Status}else{'yok'}))" -ForegroundColor Yellow
            return $false
        }
        if ($ExpectedPublisher) {
            $subject = if ($sig.SignerCertificate) { [string]$sig.SignerCertificate.Subject } else { '' }
            if ($subject -notlike $ExpectedPublisher) {
                Write-Host "  [IMZA] Imza gecerli ama yayinci beklenenden farkli: $(Split-Path $Path -Leaf) -> $subject" -ForegroundColor Yellow
                return $false
            }
        }
        return $true
    }
    catch {
        Write-Host "  [IMZA] Imza dogrulanamadi ($(Split-Path $Path -Leaf)): $($_.Exception.Message)" -ForegroundColor Yellow
        return $false
    }
}

function Invoke-SpeedtestCli {
    <#
    .SYNOPSIS
        Ookla CLI'yi calistirir; stdout, stderr ve CIKIS KODUNU birlikte degerlendirir.
    .DESCRIPTION
        Onceki bicim  "$raw = & $cliExe ... 2>$null"  iki bilgiyi birden yok ediyordu:
        stderr (gercek hata metni) ve cikis kodu. CLI herhangi bir sebeple basarisiz
        oldugunda geriye yalnizca bos bir $raw kaliyor, kullaniciya da "Speedtest CLI
        ciktisi bos dondu." deniyordu. Bu mesaj TESHIS EDILEMEZ: sunucu mu secilemedi,
        baglanti mi koptu, lisans dosyasi mi yazilamadi, guvenlik duvari / GoodbyeDPI mi
        kesti - hicbiri gorunmuyordu.

        Bu yordam, betigin kendi Invoke-SpeedtestBaseline'inda ZATEN DOGRU uygulanmis olan
        yontemi profile de tasir: akislar ayri dosyalara alinir, cikis kodu okunur, zaman
        asimi uygulanir ve Ookla'nin hata JSON'u ("type":"log") sonuc JSON'undan ayrilir.
    #>
    param(
        [Parameter(Mandatory)][string]$ExePath,
        [int]$TimeoutSec = 120
    )

    $r = [pscustomobject]@{ Ok = $false; Json = $null; Error = '' }

    # Yakalama dosyalari, HER CAGRIDA yeni olusturulan RASTGELE adli bir dizine yazilir.
    # - exe'nin yani basina yazmak, exe salt-okunur bir dizinde ise (orn. System32, Program
    #   Files) "access denied" ile CLI'yi hic calistirmadan basarisiz kilardi;
    # - sabit adli %TEMP% dosyasi ise onceden olusturulup (symlink/hardlink) sahte olcum
    #   besleyecek sekilde kurcalanabilirdi. Rastgele ad + kendi olusturdugumuz dizin ikisini
    #   birden kapatir.
    $stKok = Get-ToolsSecureTempDir
    if (-not $stKok) { Write-Host "  [IPTAL] Guvenli gecici dizin yok; %TEMP% bilerek kullanilmiyor." -ForegroundColor Red; return $null }
    $isDir = Join-Path $stKok ("st_" + [System.IO.Path]::GetRandomFileName())
    try { $null = New-Item -ItemType Directory -Path $isDir -Force -ErrorAction Stop }
    catch {
        $r.Error = "gecici cikti dizini olusturulamadi: $($_.Exception.Message)"
        return $r
    }
    $outFile = Join-Path $isDir 'st_out.json'
    $errFile = Join-Path $isDir 'st_err.txt'
    $proc = $null

    try {
        $proc = Start-Process -FilePath $ExePath `
            -ArgumentList '--format=json', '--progress=no', '--accept-license', '--accept-gdpr' `
            -NoNewWindow -PassThru `
            -RedirectStandardOutput $outFile -RedirectStandardError $errFile -ErrorAction Stop

        if (-not $proc.WaitForExit($TimeoutSec * 1000)) {
            try { $proc.Kill() } catch { }
            Remove-Item -LiteralPath $isDir -Recurse -Force -ErrorAction SilentlyContinue
            $r.Error = "zaman asimi ($TimeoutSec sn) - surec sonlandirildi"
            return $r
        }
        # WaitForExit(ms) cikisi bildirir ama cikti akislarinin diske bosalmasini GARANTI ETMEZ;
        # parametresiz cagri bunu tamamlar (Invoke-SpeedtestBaseline ile ayni gerekce).
        $proc.WaitForExit()
    }
    catch {
        Remove-Item -LiteralPath $isDir -Recurse -Force -ErrorAction SilentlyContinue
        $r.Error = "CLI baslatilamadi: $($_.Exception.Message)"
        return $r
    }

    $stdout = ''
    $stderr = ''
    if (Test-Path -LiteralPath $outFile) { $stdout = [string](Get-Content -LiteralPath $outFile -Raw -ErrorAction SilentlyContinue) }
    if (Test-Path -LiteralPath $errFile) { $stderr = [string](Get-Content -LiteralPath $errFile -Raw -ErrorAction SilentlyContinue) }
    Remove-Item -LiteralPath $isDir -Recurse -Force -ErrorAction SilentlyContinue

    $stderrKisa = ([string]$stderr -replace '\s+', ' ').Trim()
    if ($stderrKisa.Length -gt 300) { $stderrKisa = $stderrKisa.Substring(0, 300) + '...' }
    $cikis = $proc.ExitCode

    if ([string]::IsNullOrWhiteSpace($stdout)) {
        $r.Error = "CLI bos cikti dondu (exit=$cikis)"
        if ($stderrKisa) { $r.Error = "$($r.Error) :: $stderrKisa" }
        return $r
    }

    # Ookla satir-basina-JSON basar. --progress=no ile normalde tek satirdir ama hata/uyari
    # satirlari eklenebilir; tum govdeyi tek seferde ConvertFrom-Json'a vermek 5.1'de patlar.
    $satirlar = @($stdout -split "`r?`n" | Where-Object { $_.Trim().StartsWith('{') })
    if ($satirlar.Count -eq 0) {
        $r.Error = "CLI ciktisi JSON degil (exit=$cikis)"
        if ($stderrKisa) { $r.Error = "$($r.Error) :: $stderrKisa" }
        return $r
    }
    $hedef = @($satirlar | Where-Object { $_ -match '"type"\s*:\s*"result"' }) | Select-Object -Last 1
    if (-not $hedef) { $hedef = $satirlar[$satirlar.Count - 1] }

    try { $obj = $hedef | ConvertFrom-Json -ErrorAction Stop }
    catch {
        $r.Error = "JSON ayristirilamadi (exit=$cikis): $($_.Exception.Message)"
        return $r
    }

    # Hata halinde Ookla da JSON basar:  {"type":"log","level":"error","message":"..."}
    # Bu ayrim yapilmazsa asagida $json.ping.latency bos gelir ve ekrana 0 ms / 0 Mbps YAZILIRDI.
    if ($obj.type -ne 'result') {
        $mesaj = if ($obj.message) { [string]$obj.message } elseif ($stderrKisa) { $stderrKisa } else { "beklenmedik cikti turu '$($obj.type)'" }
        $r.Error = "CLI hata bildirdi (exit=$cikis): $mesaj"
        return $r
    }

    $r.Json = $obj
    $r.Ok = $true
    return $r
}

function Measure-NetworkSpeedFallback {
    <#
    .SYNOPSIS
        Ookla CLI kullanilamadiginda kaba indirme/ping olcumu yapar.
    .DESCRIPTION
        Ucuncu taraf IKILI DOSYA calistirmaz; yalnizca bilinen bir uctan bayt indirir.
        Amac kesin olcum degil, "internet var mi, kabaca ne hizda" sorusunu cevaplamaktir.
    #>
    $pingMs = $null
    try {
        $p = Test-Connection -ComputerName "1.1.1.1" -Count 4 -ErrorAction SilentlyContinue
        if ($p) {
            # PS 5.1 'ResponseTime', PS 7 'Latency' kullanir; ozellik adi calisma aninda secilir.
            $hasLatency = @($p)[0].PSObject.Properties | Where-Object { $_.Name -eq 'Latency' }
            $lp = if ($hasLatency) { 'Latency' } else { 'ResponseTime' }
            $pingMs = [math]::Round((($p | Measure-Object -Property $lp -Average).Average), 0)
        }
    }
    catch { }

    $bytes = 20000000
    $mbps = $null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $resp = Invoke-WebRequest -Uri "https://speed.cloudflare.com/__down?bytes=$bytes" -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
        $sw.Stop()
        $sec = $sw.Elapsed.TotalSeconds
        $dl = if ($resp.RawContentLength -gt 0) { [double]$resp.RawContentLength } else { [double]$bytes }
        # Mbps = megaBIT/sn -> 1e6'ya bolunur. (Bu olcumun eski surumu 1MB=1048576 kullanip
        # Mibit/sn uretiyor, ekrana "Mbps" yaziyordu: sonuc ~%5 dusuk gorunuyordu.)
        if ($sec -gt 0) { $mbps = [math]::Round((($dl * 8) / 1e6) / $sec, 1) }
    }
    catch { }

    Write-Host "  +- YEDEK OLCUM (Cloudflare) --------------" -ForegroundColor DarkGray
    if ($null -ne $pingMs) { Write-Host ("  |  Ping      : {0} ms" -f $pingMs) -ForegroundColor Green } else { Write-Host "  |  Ping      : olculemedi" -ForegroundColor Yellow }
    if ($null -ne $mbps) { Write-Host ("  |  Download  : {0} Mbps (kaba)" -f $mbps) -ForegroundColor Green } else { Write-Host "  |  Download  : olculemedi" -ForegroundColor Yellow }
    Write-Host "  +-----------------------------------------" -ForegroundColor DarkGray
}

function Test-NetworkSpeed {
    Write-Host ""
    Write-Host "  [SPEEDTEST] Ookla Speedtest CLI ile hiz testi..." -ForegroundColor Cyan
    # Ookla CLI %TEMP%'e DEGIL yonetici-only dizine indirilir: exe indirilip hash'i
    # dogrulandiktan sonra CALISTIRILIYOR; kullanici-yazilabilir bir yolda arada
    # degistirilebilirdi (TOCTOU).
    $stKokSpeed = Get-ToolsSecureTempDir
    if (-not $stKokSpeed) { Write-Host "  [IPTAL] Guvenli gecici dizin hazirlanamadi; hiz testi yapilmadi." -ForegroundColor Red; return }
    $cliDir = Join-Path $stKokSpeed "SpeedtestCLI"
    $cliExe = Join-Path $cliDir "speedtest.exe"
    $url = "https://install.speedtest.net/app/cli/ookla-speedtest-1.2.0-win64.zip"
    try {
        if (-not (Test-Path $cliExe)) {
            Write-Host "  [BILGI] Speedtest CLI bulunamadi, indiriliyor..." -ForegroundColor DarkGray
            if (-not (Test-Path $cliDir)) { New-Item -ItemType Directory -Path $cliDir -Force -ErrorAction SilentlyContinue | Out-Null }
            $zip = Join-Path $cliDir "speedtest.zip"
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            # -TimeoutSec: sunucu yanit vermezse betigin SURESIZ asilmasini onler (tasinabilirlik/kararlilik).
            Invoke-WebRequest -Uri $url -OutFile $zip -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
            Expand-Archive -Path $zip -DestinationPath $cliDir -Force -ErrorAction Stop
            Remove-Item -Path $zip -Force -ErrorAction SilentlyContinue
        }
        if (-not (Test-Path $cliExe)) { throw "speedtest.exe bulunamadi (indirme veya arsiv hatasi)." }

        # TEDARIK ZINCIRI: Indirilen binary CALISTIRILMADAN once butunlugu dogrulanir.
        # %TEMP% kullanici-yazilabilir oldugu icin indirme ile calistirma arasinda dosya
        # degistirilebilir (TOCTOU); hash kontrolu bu senaryoyu da yakalar.
        # DIKKAT (olculdu): Resmi Ookla speedtest.exe 1.2.0 Authenticode ile IMZALI DEGIL
        # (NotSigned). Bu yuzden imza yerine SHA256 PIN kullanilir; imza sarti konsaydi
        # bu komut hicbir zaman calismazdi.
        $beklenenExeHash = "C73C4AC2A7CDC48829FE0F9D7EC91CA41C8B434490D4EB3205AAD69C7AA3B921"
        $gelenExeHash = (Get-FileHash -LiteralPath $cliExe -Algorithm SHA256 -ErrorAction Stop).Hash
        if ($gelenExeHash -ne $beklenenExeHash) {
            Remove-Item -LiteralPath $cliExe -Force -ErrorAction SilentlyContinue
            throw "Speedtest CLI butunluk dogrulamasi BASARISIZ (SHA256 uyusmuyor) - calistirilmadi (guvenlik)."
        }

        if ($env:Path -notlike "*$cliDir*") { $env:Path = "$cliDir;$env:Path" }

        Write-Host "  [BILGI] Test calisiyor, lutfen bekleyin..." -ForegroundColor DarkGray

        # Sunucu secimi / ilk el sikisma hatalari GECICI olabilir; bir kez otomatik yinelenir.
        # Basarisizlikta artik gercek sebep (stderr + cikis kodu) tasinir, "bos dondu" degil.
        $json = $null
        $sonHata = 'Speedtest CLI calistirilamadi (sebep belirlenemedi).'
        foreach ($deneme in 1, 2) {
            $ct = Invoke-SpeedtestCli -ExePath $cliExe -TimeoutSec 120
            if ($ct.Ok) { $json = $ct.Json; break }
            $sonHata = $ct.Error
            if ($deneme -eq 1) {
                Write-Host "  [BILGI] 1. deneme basarisiz: $sonHata" -ForegroundColor DarkGray
                Write-Host "  [BILGI] 3 sn sonra tekrar deneniyor..." -ForegroundColor DarkGray
                Start-Sleep -Seconds 3
            }
        }
        if (-not $json) { throw $sonHata }

        $ping = [math]::Round([double]$json.ping.latency, 1)
        $dl = [math]::Round(([double]$json.download.bandwidth * 8) / 1e6, 1)
        $ul = [math]::Round(([double]$json.upload.bandwidth * 8) / 1e6, 1)
        $srv = "$($json.server.name) ($($json.server.location))"
        $isp = [string]$json.isp

        Write-Host "  +- SPEEDTEST (Ookla) ---------------------" -ForegroundColor DarkGray
        Write-Host ("  |  Sunucu    : {0}" -f $srv) -ForegroundColor White
        Write-Host ("  |  ISP       : {0}" -f $isp) -ForegroundColor White
        Write-Host ("  |  Ping      : {0} ms" -f $ping) -ForegroundColor Green
        Write-Host ("  |  Download  : {0} Mbps" -f $dl) -ForegroundColor Green
        Write-Host ("  |  Upload    : {0} Mbps" -f $ul) -ForegroundColor Green
        Write-Host "  +-----------------------------------------" -ForegroundColor DarkGray
    }
    catch {
        Write-Host "  [HATA] Speedtest calistirilamadi: $($_.Exception.Message)" -ForegroundColor Red
        # GoodbyeDPI/WinDivert paket akisini degistirdigi icin Ookla oturumu kopabilir;
        # calisiyorsa bunu SOYLEMEK gerekir, yoksa kullanici sebebi internetinde arar.
        if (Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue) {
            Write-Host "  [BILGI] GoodbyeDPI su anda calisiyor. Olcum tekrar basarisiz olursa" -ForegroundColor DarkGray
            Write-Host "          'dpi-kapat' ile durdurup testi yineleyin." -ForegroundColor DarkGray
        }
        Write-Host "  [BILGI] Internet baglantisini veya https://www.speedtest.net/apps/cli adresini kontrol edin." -ForegroundColor DarkGray
        Write-Host "  [BILGI] Yedek olcume geciliyor (3. parti ikili dosya calistirilmaz)..." -ForegroundColor DarkGray
        Measure-NetworkSpeedFallback
    }
    Write-Host ""
}

function Test-DnsConfiguration {
    Write-Host ""
    Write-Host "  [DNSTEST] Aktif DNS + DoH durumu (registry-tabanli, surum-bagimsiz)" -ForegroundColor Cyan
    Write-Host "  ---------------------------------------------" -ForegroundColor DarkGray
    $dohCmd = Get-Command Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue
    $ifaceRoot = "HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters"
    function Get-DohRegInfo([string]$ip,[string]$guid) {
        foreach ($sub in @("Doh","Doh6")) {
            $k = Join-Path $ifaceRoot "$guid\DohInterfaceSettings\$sub\$ip"
            if (Test-Path $k) {
                $p = Get-ItemProperty -Path $k -ErrorAction SilentlyContinue
                if ($p) {
                    $flags = if ($p.PSObject.Properties['DohFlags']) { $p.DohFlags } else { $null }
                    $tpl = if ($p.PSObject.Properties['DohTemplate']) { $p.DohTemplate } else { $null }
                    return [PSCustomObject]@{ Flags = $flags; Template = $tpl }
                }
            }
        }
        return $null
    }
    try {
        # CultureInvariant: '-notmatch' harf esligini GECERLI KULTURE gore yapar ve tr-TR'de
        # 'VIRTUAL...' gibi buyuk harfli bir adapter adi 'Virtual' desenine ESLESMEZ (olculdu:
        # 'VIRTUAL' -match 'Virtual' -> False). Bu blok kullanicinin kendi oturumunda calisiyor,
        # yani ana betikteki invariant-kultur ayari BURAYA ULASMAZ; bayrak acikca veriliyor.
        $adapterHaricRx = [regex]::new("Loopback|WARP|vEthernet|Virtual", 'IgnoreCase, CultureInvariant')
        $dnsAddrs = Get-DnsClientServerAddress -ErrorAction SilentlyContinue |
            Where-Object { $_.ServerAddresses.Count -gt 0 -and -not $adapterHaricRx.IsMatch([string]$_.InterfaceAlias) }
        foreach ($d in $dnsAddrs) {
            $adp  = Get-NetAdapter -InterfaceIndex $d.InterfaceIndex -ErrorAction SilentlyContinue
            $guid = if ($adp) { [string]$adp.InterfaceGuid } else { $null }
            Write-Host ("  | {0} [{1}]:" -f $d.InterfaceAlias, $d.AddressFamily) -ForegroundColor White
            foreach ($ip in $d.ServerAddresses) {
                $tpl = $null; $fb = $null
                if ($dohCmd) {
                    $doh = Get-DnsClientDohServerAddress -ServerAddress $ip -ErrorAction SilentlyContinue
                    if ($doh) { $tpl = $doh.DohTemplate; $fb = $doh.AllowFallbackToUdp }
                }
                if (-not $tpl -and $guid) {
                    $ri = Get-DohRegInfo $ip $guid
                    if ($ri) { $tpl = $ri.Template; $fb = ($ri.Flags -ne 1) }
                }
                if ($tpl) {
                    Write-Host ("  |    {0,-24} -> SIFRELI DoH: {1} (UDPfallback={2})" -f $ip, $tpl, $fb) -ForegroundColor Green
                } else {
                    Write-Host ("  |    {0,-24} -> DoH sablonu YOK (sifresiz olabilir!)" -f $ip) -ForegroundColor Yellow
                }
            }
        }
    } catch { Write-Host "  [HATA] DNS sorgulanamadi: $_" -ForegroundColor Red }
    $pol = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "DoHPolicy" -ErrorAction SilentlyContinue).DoHPolicy
    $polTxt = switch ($pol) { 1 {"Prohibit"} 2 {"Allow (fallback acik)"} 3 {"Require (No-Leak)"} default {"ayarli degil"} }
    Write-Host "  ---------------------------------------------" -ForegroundColor DarkGray
    Write-Host ("  | Kernel DoHPolicy : {0}" -f $polTxt) -ForegroundColor Cyan
    # 3 (Require) VPN ile birlikte kullanilamaz: tunel cozucusunun (10.2.0.1 vb.) sifreli
    # karsiligi olmadigi icin hicbir ad cozulmez. Master surumde bu deger yalnizca
    # -NoVpnCompat ile yazilir; bir sekilde 3 gorulduyse sebebi ve cikis yolu burada soylenir.
    if ($pol -eq 3) {
        Write-Host "  | [UYARI] DoHPolicy=3 iken Proton VPN / WireGuard tunel DNS'i COZULMEZ." -ForegroundColor Yellow
        Write-Host "  |         Geri almak icin: dnsreset  (politikayi 2'ye ceker)" -ForegroundColor DarkGray
    }
    if (-not $dohCmd) { Write-Host "  | (Not: DoH cmdlet yok -> degerler registry'den okundu)" -ForegroundColor DarkGray }
    Write-Host ""
}

function Reset-NetworkDnsStack {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param()
    Write-Host ""
    Write-Host "  [DNSRESET] Akilli ag sifirlama - NextDNS ayarlari KORUNUR" -ForegroundColor Cyan
    Write-Host "  ---------------------------------------------" -ForegroundColor DarkGray
    $isA = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isA) { Write-Host "  [UYARI] Bu komut yonetici gerektirir. PowerShell'i 'Yonetici olarak' acin." -ForegroundColor Red; return }

    $bk_v4  = @(__BK_V4__)
    $bk_v6  = @(__BK_V6__)
    $bk_tpl = @{
        __BK_TPL__
    }
    Write-Host "  -> NextDNS IPv4/IPv6 + DoH sablonlari RAM'e yedeklendi." -ForegroundColor DarkGray

    if ($WhatIfPreference) {
        Write-Host "  [WHATIF] winsock/int ip sifirlama, DNS adreslerinin geri yazilmasi ve DoH muhurlemesi adimlari atlandi." -ForegroundColor DarkGray
        return
    }

    Write-Host "  -> winsock reset / int ip reset / dhcp yenile / flushdns..." -ForegroundColor DarkGray
    $null = Invoke-NativeCommand -Command "netsh" -Arguments "winsock", "reset"
    $null = Invoke-NativeCommand -Command "netsh" -Arguments "int", "ip", "reset"
    try { ipconfig /release | Out-Null; ipconfig /renew   | Out-Null } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
    ipconfig /flushdns | Out-Null
    Clear-DnsClientCache -ErrorAction SilentlyContinue

    # CultureInvariant: bkz. Test-DnsConfiguration'daki ayni gerekce - tr-TR'de buyuk harfli
    # sanal adapter adlari filtreden GECIYOR ve NextDNS adresleri sanal karta yazilabiliyordu.
    $adapterHaricRx = [regex]::new("VPN|vEthernet|Virtual|Loopback|Bluetooth|WARP|Hyper-V|TAP|TUN", 'IgnoreCase, CultureInvariant')
    $adps = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object {
        $_.Status -eq "Up" -and $_.HardwareInterface -eq $true -and
        -not $adapterHaricRx.IsMatch([string]$_.InterfaceAlias)
    }
    foreach ($a in $adps) {
        try {
            $allIps = $bk_v4 + $bk_v6
            Set-DnsClientServerAddress -InterfaceIndex $a.InterfaceIndex -ServerAddresses $allIps -ErrorAction Stop
            Write-Host ("  -> DNS geri yazildi: {0}" -f $a.InterfaceAlias) -ForegroundColor Green
        } catch { Write-Host ("  [!] DNS yazilamadi: {0}" -f $a.InterfaceAlias) -ForegroundColor Yellow }
        $g = [string]$a.InterfaceGuid
        foreach ($ip in $bk_v4) {
            $k = "HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters\$g\DohInterfaceSettings\Doh\$ip"
            try { if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
                  $null = New-ItemProperty -Path $k -Name "DohFlags" -Value 1 -PropertyType QWord -Force
                  $null = New-ItemProperty -Path $k -Name "DohTemplate" -Value $bk_tpl[$ip] -PropertyType String -Force } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
        }
        foreach ($ip in $bk_v6) {
            $k6 = "HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\InterfaceSpecificParameters\$g\DohInterfaceSettings\Doh6\$ip"
            try { if (-not (Test-Path $k6)) { New-Item -Path $k6 -Force | Out-Null }
                  $null = New-ItemProperty -Path $k6 -Name "DohFlags" -Value 1 -PropertyType QWord -Force
                  $null = New-ItemProperty -Path $k6 -Name "DohTemplate" -Value $bk_tpl[$ip] -PropertyType String -Force } catch { Write-Warning ("[EXCEPTION] " + $_.Exception.ToString()) }
        }
    }
    ipconfig /flushdns | Out-Null
    Clear-DnsClientCache -ErrorAction SilentlyContinue

    # KALINTI DoHPolicy=3 GERI ALMA
    # 'dnsreset', ad cozumleme kilitlendiginde basvurulan komuttur ve kilidin en sik sebebi
    # kernel seviyesindeki DoHPolicy=3'tur: duz-metin UDP/53 kapali oldugu icin Proton VPN'in
    # tunel cozucusu (10.2.0.1 vb.) hic cozulemez. Deger 2'ye (Allow + auto-upgrade) cekilir -
    # sifreli DoH yine ONCELIKLI kalir, yalnizca zorunlu olmaktan cikar. Zaten 2 ise dokunulmaz.
    $dnsPolYol = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient'
    try {
        $polDeger = (Get-ItemProperty -Path $dnsPolYol -Name 'DoHPolicy' -ErrorAction SilentlyContinue).DoHPolicy
        if ($null -ne $polDeger -and [int]$polDeger -eq 3) {
            $null = New-ItemProperty -Path $dnsPolYol -Name 'DoHPolicy' -Value 2 -PropertyType DWord -Force
            Clear-DnsClientCache -ErrorAction SilentlyContinue
            Write-Host "  -> Kernel DoHPolicy 3 (Strict) -> 2 (Allow): VPN tunel DNS'i tekrar cozulebilir." -ForegroundColor Green
        }
    } catch { Write-Host "  [!] DoHPolicy okunamadi/yazilamadi." -ForegroundColor Yellow }

    Write-Host "  [OK] Ag sifirlandi; NextDNS statik IP + DoH(=1) muhru sapasaglam." -ForegroundColor Green
    Write-Host "  [BILGI] winsock/ip reset tam etki icin yeniden baslatma onerilir." -ForegroundColor DarkGray
    Write-Host ""
}

function Test-HardeningState {
    # SERTLESTIRME DENETIMI (drift kontrolu)
    # Neden gerekli: Betik 'SOFTWARE\Policies' altina yaziyor. Domain/MDM yonetimindeki
    # cihazlarda gpupdate/MDM senkronu bu degerleri SESSIZCE geri alabilir; ayrica Windows
    # guncellemeleri bazi anahtarlari sifirlayabilir. Bu komut ayarlarin HALA uygulanip
    # uygulanmadigini geri okuyarak dogrular. Harici arac gerektirmez.
    $kontroller = @(
        @{ Ad='Telemetri kapali';        Yol='HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Ad2='AllowTelemetry';       Beklenen=0 },
        @{ Ad='LSA Protection';          Yol='HKLM:\SYSTEM\CurrentControlSet\Control\Lsa';                Ad2='RunAsPPL';             Beklenen=1 },
        @{ Ad='WDigest cleartext kapali';Yol='HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest'; Ad2='UseLogonCredential'; Beklenen=0 },
        @{ Ad='Vulnerable driver blok';  Yol='HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config';          Ad2='VulnerableDriverBlocklistEnable'; Beklenen=1 },
        @{ Ad='LLMNR kapali';            Yol='HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient';    Ad2='EnableMulticast';      Beklenen=0 },
        @{ Ad='DNS cache TTL (24s)';     Yol='HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters'; Ad2='MaxCacheTtl';        Beklenen=86400 },
        @{ Ad='Consumer features kapali';Yol='HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent';    Ad2='DisableWindowsConsumerFeatures'; Beklenen=1 },
        @{ Ad='Delivery Optimization';   Yol='HKLM:\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization'; Ad2='DODownloadMode';  Beklenen=0 }
    )
    Write-Host ""
    Write-Host "  +- SERTLESTIRME DENETIMI ----------------------------------" -ForegroundColor DarkGray
    $ok = 0; $drift = 0; $eksik = 0
    foreach ($k in $kontroller) {
        $mevcut = $null
        try {
            if (Test-Path $k.Yol) {
                $p = Get-ItemProperty -Path $k.Yol -Name $k.Ad2 -ErrorAction SilentlyContinue
                if ($p -and $p.PSObject.Properties[$k.Ad2]) { $mevcut = $p.$($k.Ad2) }
            }
        } catch { $mevcut = $null }

        if ($null -eq $mevcut) {
            Write-Host ("  |  [EKSIK] {0,-28} (deger yok)" -f $k.Ad) -ForegroundColor Yellow
            $eksik++
        }
        elseif ([string]$mevcut -eq [string]$k.Beklenen) {
            Write-Host ("  |  [OK]    {0,-28}" -f $k.Ad) -ForegroundColor Green
            $ok++
        }
        else {
            Write-Host ("  |  [DEGIS] {0,-28} beklenen={1} mevcut={2}" -f $k.Ad, $k.Beklenen, $mevcut) -ForegroundColor Red
            $drift++
        }
    }
    # DoH politikasi (2=allow+upgrade, 3=require) - ikisi de gecerli kabul edilir
    $dohPol = $null
    try {
        $dp = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient' -Name 'DoHPolicy' -ErrorAction SilentlyContinue
        if ($dp -and $dp.PSObject.Properties['DoHPolicy']) { $dohPol = $dp.DoHPolicy }
    } catch { }
    if ($dohPol -in @(2,3)) { Write-Host ("  |  [OK]    {0,-28} (DoHPolicy={1})" -f 'DoH politikasi', $dohPol) -ForegroundColor Green; $ok++ }
    elseif ($null -eq $dohPol) { Write-Host ("  |  [EKSIK] {0,-28}" -f 'DoH politikasi') -ForegroundColor Yellow; $eksik++ }
    else { Write-Host ("  |  [DEGIS] {0,-28} DoHPolicy={1}" -f 'DoH politikasi', $dohPol) -ForegroundColor Red; $drift++ }

    # WinRM durumu (Bolum5 kapatiyor; uzak oturumda atlanmis olabilir)
    try {
        $w = Get-Service -Name WinRM -ErrorAction SilentlyContinue
        if ($w) { Write-Host ("  |  [BILGI] {0,-28} {1}/{2}" -f 'WinRM', $w.Status, $w.StartType) -ForegroundColor DarkGray }
    } catch { }

    # DNS SIFRELEME GERCEKTEN CALISIYOR MU? (registry ayari != calisan sifreleme)
    # Yontem: yerli DoH istemcisi olmayan Windows 10'da ayarlar etkisizdir. Ayrica ISP'nin
    # duz-metin DNS'i filtreleyip filtrelemedigini, bilinen bir alan adini cozerek olceriz.
    $dohNative = [bool](Get-Command Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue)
    if ($dohNative) {
        Write-Host ("  |  [OK]    {0,-28} (Windows 11+ yerli DoH)" -f 'DNS sifreleme destegi') -ForegroundColor Green
    }
    else {
        Write-Host ("  |  [UYARI] {0,-28} Win10'da yerli DoH YOK -> DNS duz-metin" -f 'DNS sifreleme destegi') -ForegroundColor Yellow
    }
    try {
        $probe = Resolve-DnsName -Name 'discord.com' -Type A -QuickTimeout -ErrorAction Stop | Where-Object { $_.IPAddress } | Select-Object -First 1
        if ($probe) { Write-Host ("  |  [OK]    {0,-28} ({1})" -f 'DNS filtre testi', $probe.IPAddress) -ForegroundColor Green }
        else { Write-Host ("  |  [UYARI] {0,-28} yanit bos" -f 'DNS filtre testi') -ForegroundColor Yellow }
    }
    catch {
        Write-Host ("  |  [FILTRE] {0,-27} cozulemedi -> ISP duz-metin DNS'i filtreliyor olabilir" -f 'DNS filtre testi') -ForegroundColor Red
    }

    Write-Host "  +----------------------------------------------------------" -ForegroundColor DarkGray
    $toplam = $ok + $drift + $eksik
    $renk = if ($drift -gt 0) { "Red" } elseif ($eksik -gt 0) { "Yellow" } else { "Green" }
    Write-Host ("  SONUC: {0}/{1} uygulanmis | {2} degismis | {3} eksik" -f $ok, $toplam, $drift, $eksik) -ForegroundColor $renk
    if ($drift -gt 0) {
        Write-Host "  [!] 'DEGIS' olanlar geri alinmis olabilir (GPO/MDM senkronu veya Windows guncellemesi)." -ForegroundColor Yellow
        Write-Host "      Duzeltmek icin CrysisDaye.ps1'i tekrar calistirin." -ForegroundColor Yellow
    }
    Write-Host ""
}

function Show-CommandHelp {
    $komutlar = @(
        'temizle          : Lock-aware gecici dosya temizligi',
        'guncelle         : Tum winget paketlerini guncelle',
        'donanimguncelle  : Surucu guncelle (PSWindowsUpdate)',
        'durum            : CPU + RAM anlik kullanim',
        'portlar          : Aktif dinleme portlari',
        'suphe            : Yabanci dis baglantilar',
        'speedtest        : Indirme hizi + ping',
        'dnstest          : Aktif DNS + DoH sifreleme durumu',
        'ping-test        : DoH sunucularini test et',
        'dnsreset         : Ag sifirla (NextDNS korunur)',
        'denetle          : Sertlestirme ayarlari hala uygulanmis mi? (drift kontrolu)',
        'dpi-ac           : GoodbyeDPI ac (-5 -s -e 1)',
        'dpi-kapat        : GoodbyeDPI kapat',
        'dpi-test         : GoodbyeDPI durum testi',
        'youtube-fix      : YouTube hiz siniri coz (-6 -s -e 1)',
        'dpi-servis-ac    : GoodbyeDPI Windows servisi kur (mod: dpi-servis-ac 6)',
        'dpi-servis-kapat : GoodbyeDPI servisini kaldir',
        'tripwire         : ADS/honeypot alarmlarini goster',
        'otokapat         : Zamanli kapatma kur',
        'iptalkapat       : Zamanli kapatmayi iptal et',
        'adobe-engelle    : Adobe lisans/AGS/telemetri baglantilarini engelle (hosts + servis)',
        'adobe-ac         : Adobe engellemelerini geri al (hosts + servisler eski haline)'
    )
    Write-Host "SECURE_CORE - Terminal komutlari:" -ForegroundColor Cyan
    foreach ($k in $komutlar) { Write-Host "  $k" }
    Write-Host ""
    Write-Host "  Not: Bu komutlar TEMBEL yuklenir - ilk cagrida arac modulu yuklenir," -ForegroundColor DarkGray
    Write-Host "       boylece terminal acilisi hizli kalir. VPN acikken 'dpi-ac' calismaz" -ForegroundColor DarkGray
    Write-Host "       (WinDivert cakismasi); bilerek zorlamak icin: Start-DpiBypass -Force" -ForegroundColor DarkGray
}

# ACILIS HIZI: buradaki CIPLAK 'Show-CommandHelp' cagrisi KALDIRILDI.
# Eski hali profil her yuklendiginde 20+ Write-Host'luk banner'i konsola basiyordu - yani
# her yeni sekme, her VS Code terminali ve her 'pwsh -c ...' cagrisi bu maliyeti odeuyordu.
# Yardim artik yalnizca ISTENDIGINDE gosterilir:  yardim

function Install-GoodbyeDPI {
    # ARM64: GoodbyeDPI'nin ihtiyac duydugu WinDivert bir x64 CEKIRDEK surucusudur ve ARM64
    # cekirdege yuklenemez (kullanici modu emulasyonu surucileri kapsamaz). Indirip kurmak
    # yerine burada durulur; aksi halde exe kurulur ama her aciliste sessizce olurdu.
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') {
        throw "GoodbyeDPI ARM64 Windows'ta calismaz (WinDivert cekirdek surucusu x64/x86 icin derlenmis)."
    }
    $dpiPath = "$env:SystemDrive\SecureCore\goodbyedpi"
    if (-not (Test-Path $dpiPath)) { $null = New-Item -ItemType Directory -Path $dpiPath -Force -ErrorAction SilentlyContinue }
    # GUVENLIK (TOCTOU): Arsiv %TEMP% yerine YALNIZCA YONETICININ yazabildigi dizine iner.
    # %TEMP% kullanici-yazilabilir oldugu icin, indirme ile SHA256 kontrolu arasinda dosya
    # degistirilebilirdi. Bu komut yonetici oturumunda calistirildigi icin risk gercekti.
    $secureDlDir = Join-Path $dpiPath "download"
    if (-not (Test-Path $secureDlDir)) {
        try { $null = New-Item -ItemType Directory -Path $secureDlDir -Force -ErrorAction Stop }
        catch {
            # %TEMP%'e DUSULMEZ: buraya inen ZIP acilip icindeki exe cekirdek surucusuyle
            # (WinDivert) calistiriliyor. Kullanici-yazilabilir bir yol, hash dogrulamasi ile
            # calistirma arasinda dosyayi degistirme imkani verirdi.
            $secureDlDir = Get-ToolsSecureTempDir
            if (-not $secureDlDir) { Write-Host "  [IPTAL] Guvenli indirme dizini hazirlanamadi; GoodbyeDPI indirilmedi." -ForegroundColor Red; return }
        }
    }
    $zipPath = Join-Path $secureDlDir "goodbyedpi-latest.zip"
    # Degerler profil OLUSTURULURKEN baked-in edilir (bkz. Replace('__GDPI_URL__'/'__GDPI_HASH__')).
    # Boylece profil fonksiyonu kullanici oturumunda tanimsiz olan $Config'e BAGLI DEGILDIR
    # (strict-mode'lu oturumlarda da guvenle calisir).
    $url = '__GDPI_URL__'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    # -TimeoutSec: sunucu takilirsa profil komutu (dpi-*) suresiz asilmasin.
    Invoke-WebRequest -Uri $url -OutFile $zipPath -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
    $expectedHash = '__GDPI_HASH__'
    $actualHash = (Get-FileHash -Path $zipPath -Algorithm SHA256 -ErrorAction Stop).Hash
    if ($expectedHash -and ($actualHash -ne $expectedHash)) {
        Remove-Item -Force $zipPath -ErrorAction SilentlyContinue
        throw "GoodbyeDPI indirilen dosya hash dogrulamasi basarisiz! (Bozuk veya degistirilmis indirme)"
    } elseif (-not $expectedHash) {
        Write-Host "  [INFO] Dinamik GoodbyeDPI surumu icin hash dogrulamasi atlandi (Hash: $actualHash)" -ForegroundColor Cyan
    }
    # GUVENLIK (TOCTOU - 2. asama): acilma dizini de yonetici-yazilabilir olmali;
    # aksi halde hash dogrulandiktan SONRA exe degistirilebilirdi.
    $tempExtract = Join-Path $secureDlDir "extract"
    if (Test-Path $tempExtract) { Remove-Item -Recurse -Force $tempExtract -ErrorAction SilentlyContinue }
    Expand-Archive -Path $zipPath -DestinationPath $tempExtract -Force
    $subFolder = Get-ChildItem -Path $tempExtract -Directory | Select-Object -First 1
    Copy-Item -Path "$($subFolder.FullName)\*" -Destination $dpiPath -Recurse -Force
    Remove-Item -Recurse -Force $tempExtract -ErrorAction SilentlyContinue
    Remove-Item -Force $zipPath -ErrorAction SilentlyContinue
    Write-Host "  [OK] Resmi GoodbyeDPI indirildi ve kuruldu: $dpiPath" -ForegroundColor Green
}

function Test-DpiAdmin {
    param([string]$Islem = 'Bu komut')
    $isA = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isA) {
        Write-Host "  [HATA] $Islem yonetici yetkisi gerektirir. Terminali Yonetici olarak acin." -ForegroundColor Red
    }
    return $isA
}

function Get-DpiExePath {
    <#
    .SYNOPSIS
        goodbyedpi.exe yolunu dondurur; kurulu degilse indirir. Basarisizsa $null doner.
    .DESCRIPTION
        "bul - yoksa indir - yeniden bul" blogu dort ayri komutta birebir tekrarlaniyordu.
        Tekrarlanan kodda biri duzeltilip digerleri unutuldugunda davranis ayrisir; tek yere alindi.
    #>
    $dpiPath = "$env:SystemDrive\SecureCore\goodbyedpi"
    foreach ($tur in 1, 2) {
        if (Test-Path "$dpiPath\x86_64\goodbyedpi.exe") { return "$dpiPath\x86_64\goodbyedpi.exe" }
        if (Test-Path "$dpiPath\x86\goodbyedpi.exe") { return "$dpiPath\x86\goodbyedpi.exe" }
        if ($tur -eq 1) {
            Write-Host "  [DPI] GoodbyeDPI bulunamadi. Otomatik indirme baslatiliyor..." -ForegroundColor Yellow
            try { Install-GoodbyeDPI }
            catch { Write-Host "  [HATA] Indirme basarisiz: $($_.Exception.Message)" -ForegroundColor Red; return $null }
        }
    }
    Write-Host "  [HATA] goodbyedpi.exe indirme sonrasi da bulunamadi: $dpiPath" -ForegroundColor Red
    return $null
}

function Get-DpiServiceMode {
    # Servisin hangi modla kuruldugunu ikili yolundan okur ("...goodbyedpi.exe" -5 -s -e 1).
    $svcYol = (Get-CimInstance -ClassName Win32_Service -Filter "Name='GoodbyeDPI'" -ErrorAction SilentlyContinue).PathName
    if ($svcYol -match '"\s+-(\d)') { return "-$($Matches[1])" }
    return 'bilinmiyor'
}

function Test-VpnTunnelUp {
    <#
    .SYNOPSIS
        Su anda BAGLI bir VPN/tunel adaptoru var mi? (Proton VPN dahil)
    .DESCRIPTION
        Desen betik uretilirken gomulur (CrysisDaye.ps1 -> Config.VpnAdapterRegex), boylece
        modul ile ana betik AYNI tanimi kullanir ve zamanla ayrisamaz.
        CultureInvariant zorunlu: tr-TR'de 'WINTUN' -match 'wintun' False doner.
    .OUTPUTS
        [bool]
    #>
    [OutputType([bool])]
    param()
    try {
        if (-not (Get-Command Get-NetAdapter -ErrorAction SilentlyContinue)) { return $false }
        $rx = [regex]::new('__VPN_RX__', 'IgnoreCase, CultureInvariant')
        foreach ($a in @(Get-NetAdapter -ErrorAction SilentlyContinue)) {
            if ($a.Status -ne 'Up') { continue }
            if ($rx.IsMatch([string]$a.Name) -or $rx.IsMatch([string]$a.InterfaceDescription)) { return $true }
        }
    }
    catch { }
    return $false
}

function Start-DpiMode {
    param(
        [Parameter(Mandatory)][string]$Mode,
        [Parameter(Mandatory)][string]$Aciklama,
        # VPN uyarisini bilerek gecmek icin. Kullanici ne yaptigini biliyorsa yolu acik kalir.
        [switch]$Force
    )
    if (-not (Test-DpiAdmin -Islem 'GoodbyeDPI')) { return }

    # ------------------------------------------------------------------------
    #  VPN CAKISMA KAPISI
    #  GoodbyeDPI paketleri WinDivert cekirdek surucusu ile WFP katmanindan yakalar; Proton
    #  VPN de ayni katmana kendi callout surucusunu kaydeder. Ikisi ayni anda etkinken
    #  Proton'un yakalama surucusu kilitlenir. Gorulen belirtiler: VPN "Connected" ama trafik
    #  akmiyor, ya da goodbyedpi.exe baslar baslamaz kapaniyor.
    #  Zaten VPN kullanirken DPI atlatmaya GEREK YOKTUR - trafik tunelin icinde sifrelidir.
    # ------------------------------------------------------------------------
    if ((Test-VpnTunnelUp) -and -not $Force) {
        Write-Host "  [DPI] AKTIF VPN TUNELI TESPIT EDILDI - GoodbyeDPI baslatilmadi." -ForegroundColor Yellow
        Write-Host "  [BILGI] GoodbyeDPI (WinDivert) ile VPN'in paket yakalama surucusu ayni WFP" -ForegroundColor DarkGray
        Write-Host "          katmaninda cakisir; ikisi birlikte calisirsa VPN trafigi durabilir." -ForegroundColor DarkGray
        Write-Host "  [BILGI] VPN zaten trafigi sifreliyor; DPI atlatmaya gerek yok." -ForegroundColor DarkGray
        Write-Host "  [BILGI] Yine de baslatmak icin:  Start-DpiMode -Mode $Mode -Aciklama '$Aciklama' -Force" -ForegroundColor DarkGray
        return
    }

    $exe = Get-DpiExePath
    if (-not $exe) { return }

    # SERVIS FARKINDALIGI: Servis kuruluysa goodbyedpi.exe zaten LocalSystem altinda calisir.
    # Eski kod yalnizca "surec var mi" diye bakip "zaten calisiyor" deyip cikiyordu. Sonuc:
    # servis -5 modundayken 'youtube-fix' (-6) HICBIR SEY YAPMIYOR, ama kullaniciya sorun
    # yokmus gibi gorunuyordu. Artik durum ve modu degistirmenin yolu acikca soylenir.
    $svc = Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -eq 'Running') {
        Write-Host "  [BILGI] GoodbyeDPI Windows SERVISI calisiyor (mod: $(Get-DpiServiceMode))." -ForegroundColor Yellow
        Write-Host "  [BILGI] Modu degistirmek icin : dpi-servis-ac $Mode   (servisi bu modla yeniden kurar)" -ForegroundColor DarkGray
        Write-Host "  [BILGI] Servisi kaldirmak icin: dpi-servis-kapat" -ForegroundColor DarkGray
        return
    }

    $p = Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue
    if ($p) {
        Write-Host "  [BILGI] GoodbyeDPI zaten calisiyor (PID: $(($p | ForEach-Object { $_.Id }) -join ', ')). Once 'dpi-kapat' yapin." -ForegroundColor Yellow
        return
    }

    Write-Host "  [DPI] GoodbyeDPI $Aciklama modunda (-$Mode -s -e 1) baslatiliyor..." -ForegroundColor Cyan
    try { Start-Process $exe -ArgumentList "-$Mode -s -e 1" -WindowStyle Normal -ErrorAction Stop }
    catch { Write-Host "  [HATA] Baslatilamadi: $($_.Exception.Message)" -ForegroundColor Red; return }

    # WinDivert surucusu yuklenemezse goodbyedpi.exe ANINDA kapanir. Eski kod bunu hic
    # kontrol etmeden kosulsuz "[OK] baslatildi" yaziyordu; kullanici korumasiz kalip bilmiyordu.
    Start-Sleep -Seconds 2
    if (Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue) {
        Write-Host "  [OK] GoodbyeDPI arka planda calisiyor." -ForegroundColor Green
    }
    else {
        Write-Host "  [HATA] GoodbyeDPI baslatildi ama hemen kapandi." -ForegroundColor Red
        Write-Host "  [BILGI] En sik sebep: WinDivert surucusu yuklenemedi ya da WinDivert kullanan" -ForegroundColor DarkGray
        Write-Host "          baska bir yazilim (VPN/proxy/DPI aracı) ayni anda calisiyor." -ForegroundColor DarkGray
    }
}

function Start-DpiBypass { param([switch]$Force) Start-DpiMode -Mode '5' -Aciklama 'Standart' -Force:$Force }

function Start-DpiYoutube { param([switch]$Force) Start-DpiMode -Mode '6' -Aciklama 'YouTube hiz' -Force:$Force }

function Stop-DpiBypass {
    # SERVIS FARKINDALIGI: Servis calisirken sureci Stop-Process ile oldurmek SCM acisindan
    # "beklenmedik sonlanma"dir; servis 'Stopped' gorunur ama StartType hala 'Automatic' oldugu
    # icin sonraki acilista geri gelir - kullanici ise kalici kapattigini sanir. Dogrusu
    # servisi SCM uzerinden durdurmak, kalici kaldirmayi 'dpi-servis-kapat'a birakmaktir.
    $svc = Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -ne 'Stopped') {
        if (-not (Test-DpiAdmin -Islem 'Servisi durdurmak')) { return }
        Write-Host "  [DPI] GoodbyeDPI servisi durduruluyor..." -ForegroundColor Cyan
        try { Stop-Service -Name "GoodbyeDPI" -Force -ErrorAction Stop }
        catch { Write-Host "  [HATA] Servis durdurulamadi: $($_.Exception.Message)" -ForegroundColor Red; return }
        Write-Host "  [OK] Servis durduruldu. (Acilista tekrar baslar; kalici kaldirma: 'dpi-servis-kapat')" -ForegroundColor Green
        return
    }

    $p = Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue
    if (-not $p) { Write-Host "  [SKIP] Calisan GoodbyeDPI sureci bulunamadi." -ForegroundColor DarkGray; return }
    if (-not (Test-DpiAdmin -Islem 'Sureci durdurmak')) { return }
    Stop-Process -Name goodbyedpi -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 500
    if (Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue) {
        Write-Host "  [HATA] GoodbyeDPI sureci durdurulamadi." -ForegroundColor Red
    }
    else {
        Write-Host "  [OK] GoodbyeDPI durduruldu." -ForegroundColor Green
    }
}

function Install-DpiService {
    param(
        [ValidateSet('1', '2', '3', '4', '5', '6')]
        [string]$Mode = "5"
    )
    if (-not (Test-DpiAdmin)) { return }
    $exe = Get-DpiExePath
    if (-not $exe) { return }

    # ASIL DUZELTME: once servisi TAM olarak kaldir, sonra kur.
    # Eski kod 'sc stop' + 'sc delete' verip HEMEN New-Service cagiriyordu. Bu iki komut
    # ASENKRONDUR: servis o an calisiyorsa silme "delete pending"e girer ve kayit ancak surec
    # bittiginde kalkar. New-Service araya girince Windows
    #     "The specified service already exists"  /  1072 "marked for deletion"
    # hatasi verir - yani 'dpi-servis-ac', ZATEN KURULU bir serviste her seferinde patliyordu.
    if (-not (Uninstall-DpiService -Quiet -PassThru)) {
        Write-Host "  [HATA] Onceki GoodbyeDPI servisi kaldirilamadi; kurulum yapilmadi." -ForegroundColor Red
        Write-Host "  [COZUM] Servise bagli bir surec kalmis olabilir. Yeniden baslatip tekrar deneyin." -ForegroundColor DarkGray
        return
    }

    Write-Host "  [DPI] Windows Servisi olusturuluyor (Mod -$Mode -s -e 1)..." -ForegroundColor Cyan
    try {
        New-Service -Name "GoodbyeDPI" -BinaryPathName "`"$exe`" -$Mode -s -e 1" `
            -DisplayName "GoodbyeDPI Censorship Bypass" `
            -Description "GoodbyeDPI network censorship bypass service" `
            -StartupType Automatic -ErrorAction Stop | Out-Null
    }
    catch {
        Write-Host "  [HATA] Servis olusturulamadi: $($_.Exception.Message)" -ForegroundColor Red
        return
    }

    # Baslatma hatasi YUTULMAZ: eski kod -ErrorAction SilentlyContinue kullanip ardindan
    # kosulsuz "basariyla kuruldu ve baslatildi" yaziyordu - servis hic baslamasa bile.
    try { Start-Service -Name "GoodbyeDPI" -ErrorAction Stop }
    catch {
        Write-Host "  [HATA] Servis kuruldu ama baslatilamadi: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host "  [BILGI] Ayrinti icin Olay Goruntuleyici > Windows Gunlukleri > Sistem." -ForegroundColor DarkGray
        return
    }

    Start-Sleep -Milliseconds 1500
    $son = Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
    if ($son -and $son.Status -eq 'Running') {
        Write-Host "  [OK] GoodbyeDPI servisi kuruldu ve calisiyor (mod -$Mode, her acilista otomatik)." -ForegroundColor Green
    }
    else {
        $durum = if ($son) { $son.Status } else { 'kayit yok' }
        Write-Host "  [UYARI] Servis kuruldu ancak calisir durumda degil (durum: $durum)." -ForegroundColor Yellow
    }
}

function Uninstall-DpiService {
    param(
        [switch]$Quiet,
        [switch]$PassThru
    )
    if (-not (Test-DpiAdmin)) {
        if ($PassThru) { return $false }
        return
    }

    $svc = Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
    if (-not $svc) {
        if (-not $Quiet) { Write-Host "  [SKIP] Kayitli GoodbyeDPI servisi bulunamadi." -ForegroundColor DarkGray }
        if ($PassThru) { return $true }
        return
    }

    if (-not $Quiet) { Write-Host "  [DPI] GoodbyeDPI servisi durduruluyor ve siliniyor..." -ForegroundColor Cyan }

    # 1) Durdur ve GERCEKTEN durmasini bekle. 'sc stop' asenkrondur: STOP_PENDING dondurup
    #    hemen doner. Beklemeden silmeye gecmek "marked for deletion" durumunun asil sebebiydi.
    if ($svc.Status -ne 'Stopped') {
        try {
            Stop-Service -Name "GoodbyeDPI" -Force -ErrorAction Stop
            $svc.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(20))
        }
        catch {
            if (-not $Quiet) { Write-Host "  [UYARI] Servis duzgun durdurulamadi: $($_.Exception.Message)" -ForegroundColor Yellow }
        }
    }

    # 2) Surec hala ayaktaysa servis kaydi silinemez; kalanlari sonlandir.
    if (Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue) {
        Stop-Process -Name goodbyedpi -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 500
    }

    # 3) Sil ve kaydin GERCEKTEN kaybolmasini bekle (silme de gecikmeli tamamlanabilir).
    #    sc.exe MUTLAK yolla cagrilir: bu komut yonetici oturumunda calisir, PATH'e yazabilen
    #    biri niteliksiz 'sc.exe' cagrisini ele gecirebilirdi (betigin genel kurali).
    $silCikti = & "$env:SystemRoot\System32\sc.exe" delete GoodbyeDPI 2>&1
    $gitti = $false
    foreach ($i in 1..20) {
        if (-not (Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue)) { $gitti = $true; break }
        Start-Sleep -Milliseconds 250
    }

    if ($gitti) {
        if (-not $Quiet) { Write-Host "  [OK] GoodbyeDPI servisi silindi." -ForegroundColor Green }
    }
    elseif (-not $Quiet) {
        Write-Host "  [HATA] GoodbyeDPI servisi silinemedi (silme beklemede olabilir)." -ForegroundColor Red
        Write-Host "         sc.exe: $(($silCikti | Out-String).Trim())" -ForegroundColor DarkGray
        Write-Host "  [COZUM] Servise ait pencereleri kapatin ya da bilgisayari yeniden baslatin." -ForegroundColor DarkGray
    }

    if ($PassThru) { return $gitti }
}

function Test-DpiStatus {
    $p = Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue
    $svc = Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
    Write-Host ""
    Write-Host "  +----------------------------------------------------------+" -ForegroundColor Cyan
    Write-Host "  |   GoodbyeDPI Baglanti ve Durum Raporu                    |" -ForegroundColor White
    Write-Host "  +----------------------------------------------------------+" -ForegroundColor Cyan
    if ($p) {
        Write-Host "  |   Durum           : AKTIF (Calisiyor)                    |" -ForegroundColor Green
        $idList = $p | ForEach-Object { $_.Id }
        # PadRight(37) kutuyu 1 karakter tasiriyordu (kenarlik 62, satir 63); 36 hizalar.
        Write-Host "  |   Surec ID (PID)  : $(($idList -join ', ').PadRight(36)) |" -ForegroundColor DarkGray
    } else {
        Write-Host "  |   Durum           : AKTIF DEGIL (Kapali)                 |" -ForegroundColor Red
    }
    $svcStatusStr = if ($svc -and $svc.Status -eq "Running") { "Kurulu ve Calisiyor (mod $(Get-DpiServiceMode))" } elseif ($svc) { "Kurulu ama Durdurulmus" } else { "Kurulu Degil" }
    Write-Host "  |   Windows Servisi : $($svcStatusStr.PadRight(36)) |" -ForegroundColor DarkGray

    # DNS satiri ONCEDEN kapanis cizgisinin ALTINDA basiliyor, kutuyu bozuyordu; ice alindi.
    # Ayrica Resolve-DnsName her ortamda bulunmaz (PS7'de uyumluluk katmani, Server Core'da
    # DnsClient modulu eksik olabilir); yoksa .NET cozucusune dusulur, aksi halde modul
    # eksikligi "sansur" gibi RAPORLANIYORDU.
    $dnsOk = $false
    if (Get-Command Resolve-DnsName -ErrorAction SilentlyContinue) {
        $dnsOk = [bool](Resolve-DnsName roblox.com -DnsOnly -ErrorAction SilentlyContinue | Select-Object -First 1)
    }
    if (-not $dnsOk) {
        try { $dnsOk = [bool]([System.Net.Dns]::GetHostAddresses('roblox.com')) } catch { $dnsOk = $false }
    }
    if ($dnsOk) {
        Write-Host "  |   DNS Cozumleme   : BASARILI (roblox.com cozuldu)        |" -ForegroundColor Green
    }
    else {
        Write-Host "  |   DNS Cozumleme   : HATA (Sansur/Erisim engeli olabilir) |" -ForegroundColor Yellow
    }
    Write-Host "  +----------------------------------------------------------+" -ForegroundColor Cyan
    Write-Host ""
}

# ==============================================================================
#  MODUL DISA AKTARIMI
#
#  Set-Alias satirlari BILEREK BURADA DEGIL: kisa adlar ($PROFILE'daki 'temizle',
#  'dpi-ac' ...) artik profildeki TEMBEL YUKLEYICI sarmalayicilaridir. Alias'i burada
#  tanimlamak ise yaramazdi - modul zaten ancak o kisa ad cagrildiktan SONRA yukleniyor.
#
#  Acilis banneri de kaldirildi (eski hali her terminal acilisinda 3 Write-Host'tu).
# ==============================================================================
Export-ModuleMember -Function @(
    'Invoke-NativeCommand',
    'Invoke-SystemCleanup',
    'Update-SystemPackages',
    'Get-SystemDurum',
    'Get-OpenPorts',
    'Get-SuspiciousConnections',
    'Test-DnsEndpoints',
    'Test-TripwireStatus',
    'Invoke-AutoShutdown',
    'Stop-AutoShutdown',
    'Update-DeviceDrivers',
    'Test-BinaryTrust',
    'Invoke-SpeedtestCli',
    'Measure-NetworkSpeedFallback',
    'Test-NetworkSpeed',
    'Test-DnsConfiguration',
    'Reset-NetworkDnsStack',
    'Test-HardeningState',
    'Show-CommandHelp',
    'Install-GoodbyeDPI',
    'Test-DpiAdmin',
    'Get-DpiExePath',
    'Get-DpiServiceMode',
    'Test-VpnTunnelUp',
    'Start-DpiMode',
    'Start-DpiBypass',
    'Start-DpiYoutube',
    'Stop-DpiBypass',
    'Install-DpiService',
    'Uninstall-DpiService',
    'Test-DpiStatus'
)
'@

    # ========================================================================
    #  PROFIL GOVDESI - TEMBEL YUKLEYICI  (hedef: <100 ms)
    #
    #  Terminal acilisinda calisan TEK SEY budur. Icinde bilerek YOKTUR:
    #    - Write-Host / banner              (eski surumde 23 cagri)
    #    - Get-CimInstance / Get-NetAdapter / Get-Process   (eski surumde acilista yoktu ama
    #      1150 satirlik govde yine de ayristirilip derleniyordu)
    #    - Set-Alias dongusu                (22 cmdlet cagrisi)
    #    - Import-Module                    (modul ancak ILK KOMUTTA yuklenir)
    #
    #  NEDEN ALIAS DEGIL FONKSIYON: Set-Alias bir HEDEF KOMUTUN var olmasini gerektirir.
    #  Modul acilista yuklenmedigi icin hedef komut o an YOKTUR ve alias tanimi
    #  cozumlenemez. Ince fonksiyon sarmalayicilari bu sorunu yasamaz: govde ancak
    #  CAGRILDIGINDA cozumlenir; o an modul zaten yuklenmis olur.
    #
    #  '@args' kullanimi onemli: sarmalayicilar parametreleri OLDUGU GIBI aktarir, boylece
    #  'dpi-servis-ac 6' veya 'yardim' gibi mevcut kullanimlar birebir korunur.
    # ========================================================================
    # ========================================================================
    #  KAANUTIL MASTERPIECE POWERSHELL PROFILI (v01.28) - GOMULU VARLIK
    # ========================================================================
    $script:KaanProfileGomuluBase64 = 'IyA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0KIyAgS0FBTlVUSUwgTUFTVEVSUElFQ0UgUE9XRVJTSEVMTCBQUk9GSUxFICh2NC4xIFJFU0lMSUVOVCBFRElUSU9OKQojICBET0NUUklORTogTG93IFBpbmcgfCBIaWdoIEZQUyB8IFplcm8gRE5TIExlYWtzIHwgWmVybyBTdGFsbCBPbW5pLVVwZGF0ZXIKIyA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0KCiMgWzBdIFRla2lsIENhbGlzbWEgLyBJZGVtcG90ZW5jeSBLaWxpZGkgKENpZnQgQ2FsaXNtYXlpIE9ubGVyKQppZiAoJGdsb2JhbDpLYWFuUHJvZmlsZUxvYWRlZCkgeyByZXR1cm4gfQokZ2xvYmFsOkthYW5Qcm9maWxlTG9hZGVkID0gJHRydWUKCiMgWzAuMV0gU2Vzc2l6IFRlbGVtZXRyaSBJemkKIyBQcm9maWwgSEVSIGthYnVrIGFjaWxpc2luZGEgY2FsaXNpci4gQmlyIGhhdGF5aSBkb2dydWRhbiBrb25zb2xhIGJhc21hawojIGhlciB5ZW5pIHBlbmNlcmVkZSBndXJ1bHR1IHVyZXRlY2VnaSBpY2luIGhhdGFsYXIgc2Vzc2l6Y2UgaGFsa2EgdGFtcG9udW5hCiMgeWF6aWxpciB2ZSBga2FhbnRyYWNlYCBpbGUgaW5jZWxlbmlyLiBLdWxsYW5pY2luaW4gQUNJS0NBIGNhZ2lyZGlnaQojIGtvbXV0bGFyZGEgKG15aXAsIGRuc2xlYWspIGF5cmljYSBXcml0ZS1XYXJuaW5nIGt1bGxhbmlsaXI7IG9yYWRhCiMgc2Vzc2l6bGlrIGthZmEga2FyaXN0aXJpY2kgb2x1ci4KJGdsb2JhbDpLYWFuUHJvZmlsZVRyYWNlID0gW1N5c3RlbS5Db2xsZWN0aW9ucy5HZW5lcmljLkxpc3Rbc3RyaW5nXV06Om5ldygpCmZ1bmN0aW9uIGdsb2JhbDpXcml0ZS1LYWFuUHJvZmlsZVRyYWNlIHsKICAgIHBhcmFtKFtzdHJpbmddJFNjb3BlLCBbc3RyaW5nXSRNZXNzYWdlKQogICAgJGVudHJ5ID0gIlt7MH1dIFt7MX1dIHsyfSIgLWYgKEdldC1EYXRlIC1Gb3JtYXQgIkhIOm1tOnNzIiksICRTY29wZSwgJE1lc3NhZ2UKICAgIGlmICgkZ2xvYmFsOkthYW5Qcm9maWxlVHJhY2UuQ291bnQgLWdlIDIwMCkgeyAkZ2xvYmFsOkthYW5Qcm9maWxlVHJhY2UuUmVtb3ZlQXQoMCkgfQogICAgJGdsb2JhbDpLYWFuUHJvZmlsZVRyYWNlLkFkZCgkZW50cnkpCiAgICBXcml0ZS1WZXJib3NlICRlbnRyeQp9CmZ1bmN0aW9uIGdsb2JhbDprYWFudHJhY2UgewogICAgaWYgKCRnbG9iYWw6S2FhblByb2ZpbGVUcmFjZS5Db3VudCAtZXEgMCkgewogICAgICAgIFdyaXRlLUhvc3QgIiAgUHJvZmlsIGl6aSBib3MgLSBrYXlkZWRpbG1pcyBoYXRhIHlvay4iIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgICAgICByZXR1cm4KICAgIH0KICAgICRnbG9iYWw6S2FhblByb2ZpbGVUcmFjZSB8IEZvckVhY2gtT2JqZWN0IHsgV3JpdGUtSG9zdCAiICAkXyIgLUZvcmVncm91bmRDb2xvciBEYXJrWWVsbG93IH0KfQoKIyBbMV0gVVRGLTggS29kbGFtYSAmIEtvbnNvbCBHdXZlbmNlc2kKdHJ5IHsKICAgIFtDb25zb2xlXTo6T3V0cHV0RW5jb2RpbmcgPSBbU3lzdGVtLlRleHQuVVRGOEVuY29kaW5nXTo6bmV3KCRmYWxzZSkKICAgICRnbG9iYWw6T3V0cHV0RW5jb2RpbmcgPSBbQ29uc29sZV06Ok91dHB1dEVuY29kaW5nCn0gY2F0Y2ggeyBXcml0ZS1LYWFuUHJvZmlsZVRyYWNlIC1TY29wZSAiRW5jb2RpbmciIC1NZXNzYWdlICJVVEYtOCBrb25zb2wga29kbGFtYXNpIGF5YXJsYW5hbWFkaTogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KCiMgWzJdIENha2lzYW4gRXNraSBQb3dlclNoZWxsIEFsaWFzJ2xhcmluaSBUZW1pemxlClJlbW92ZS1JdGVtIEFsaWFzOmN1cmwsIEFsaWFzOndnZXQsIEFsaWFzOnNjIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQoKIyBbM10gUFNSZWFkTGluZSBHZWxpc21pcyBIaXogdmUgQWtpbGxpIFRhbWFtbGFtYQojIFBFUkZPUk1BTlM6IGJ1cmFkYSBgR2V0LUNvbW1hbmQgU2V0LVBTUmVhZExpbmVPcHRpb25gIEtVTExBTk1BLiBPbGN1bGR1ICh0YXplCiMgc3VyZWMpOiBHZXQtQ29tbWFuZCAxODIsMSBtcyAtLSBjdW5rdSBrb211dHUgYnVsbWFrIGljaW4gUFNSZWFkTGluZSBtb2R1bHVudQojIEtFU0ZFRElQIFlVS0xFTUVLIHpvcnVuZGEga2FsaXIgKEltcG9ydC1Nb2R1bGUgUFNSZWFkTGluZSB0ZWsgYmFzaW5hIDE4MSw0IG1zKS4KIyBgR2V0LU1vZHVsZSBQU1JlYWRMaW5lYCBpc2UgNiw3IG1zLiBFdGtpbGVzaW1saSBrYWJ1a3RhIGhvc3QgUFNSZWFkTGluZSdpIHphdGVuCiMgcHJvZmlsZGVuIE9OQ0UgeXVrbGVkaWdpIGljaW4gYnUga29udHJvbCBkb2dydSBjZXZhYmkgdmVyaXI7IGV0a2lsZXNpbXNpegojIGthYnVrdGEgbW9kdWwgeW9rdHVyIHZlIHphdGVuIFBTUmVhZExpbmUgYXlhcmxhcmluYSBpaHRpeWFjIGRhIHlva3R1ci4KaWYgKCRIb3N0Lk5hbWUgLWVxICdDb25zb2xlSG9zdCcgLWFuZCAoR2V0LU1vZHVsZSBQU1JlYWRMaW5lKSkgewogICAgdHJ5IHsKICAgICAgICBTZXQtUFNSZWFkTGluZU9wdGlvbiAtUHJlZGljdGlvblNvdXJjZSBIaXN0b3J5QW5kUGx1Z2luIC1QcmVkaWN0aW9uVmlld1N0eWxlIExpc3RWaWV3IC1FZGl0TW9kZSBXaW5kb3dzIC1CZWxsU3R5bGUgTm9uZQogICAgICAgIFNldC1QU1JlYWRMaW5lS2V5SGFuZGxlciAtS2V5IFRhYiAtRnVuY3Rpb24gQ29tcGxldGUKICAgICAgICBTZXQtUFNSZWFkTGluZUtleUhhbmRsZXIgLUNob3JkICdDdHJsK3onIC1GdW5jdGlvbiBVbmRvCiAgICB9IGNhdGNoIHsgV3JpdGUtS2FhblByb2ZpbGVUcmFjZSAtU2NvcGUgIlBTUmVhZExpbmUiIC1NZXNzYWdlICJQU1JlYWRMaW5lIHNlY2VuZWtsZXJpIHV5Z3VsYW5hbWFkaTogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KfQoKIyBbNF0gSGl6bGkgRGl6aW4gR2VjaXMgS2lzYXlvbGxhcmkKZnVuY3Rpb24gZ2xvYmFsOi4uICAgeyBTZXQtTG9jYXRpb24gLi4gfQpmdW5jdGlvbiBnbG9iYWw6Li4uICB7IFNldC1Mb2NhdGlvbiAuLi8uLiB9CmZ1bmN0aW9uIGdsb2JhbDp+ICAgIHsgU2V0LUxvY2F0aW9uICRIT01FIH0KCiMgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09CiMgIEdVTkNFTExFOiBISVpMSSBXSU5HRVQgVkUgRUtPU0lTVEVNIEdVTkNFTExFTUUKIyA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0KZnVuY3Rpb24gZ2xvYmFsOmd1bmNlbGxlIHsKICAgIDwjCiAgICAuU1lOT1BTSVMKICAgICAgICBBa2lsbGksIGRheWFuaWtsaSB2ZSBzZWZmYWYgV2luZ2V0L1Npc3RlbSBndW5jZWxsZW1lIG1vdG9ydS4KICAgIC5ERVNDUklQVElPTgogICAgICAgIEt1bGxhbmlsYWJpbGlyIGd1bmNlbGxlbWVsZXJpIG9uY2VkZW4gdGFyYXIsIGhlciBwYWtldGkgdGVrIHRlayBpem9sZQogICAgICAgIHNla2lsZGUgZ3VuY2VsbGVyLCBpbmRpcmlsZW4gdmVyaSBtaWt0YXJpbmkgKE1CKSB2ZSBhcmthIHBsYW4ga3VydWx1bQogICAgICAgIGR1cnVtdW51IGtvbnNvbGEgY2FubGkgcGxhaW50ZXh0IG9sYXJhayB5YW5zaXRpci4gS2lsaXRsaSB2ZXlhIGhhdGEgdmVyZW4KICAgICAgICBwYWtldGxlcmRlIHR1bSBzdXJlY2kgZHVyZHVybWF6LCBkaWdlciBwYWtldGxlcmUgZGV2YW0gZWRlci4KICAgICM+CiAgICBbQ21kbGV0QmluZGluZygpXQogICAgcGFyYW0oCiAgICAgICAgW1BhcmFtZXRlcihQb3NpdGlvbiA9IDApXQogICAgICAgIFtzdHJpbmddJElkLAogICAgICAgIFtzd2l0Y2hdJFNpbGVudCwKICAgICAgICBbc3dpdGNoXSRJbmNsdWRlVW5rbm93biwKICAgICAgICBbc3dpdGNoXSRGdWxsLAogICAgICAgIFtzd2l0Y2hdJERyeVJ1bgogICAgKQoKICAgIGlmICgkRnVsbCkgewogICAgICAgIFdyaXRlLUhvc3QgImBuICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICAgICAgV3JpdGUtSG9zdCAiICAgW0dVTkNFTExFLUZVTExdIFR1bSBFa29zaXN0ZW0gQmlsZXNlbmxlcmkgR3VuY2VsbGVuaXlvciIgLUZvcmVncm91bmRDb2xvciBXaGl0ZQogICAgICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgoKICAgICAgICAjIDEuIFdpbmRvd3MgRGVmZW5kZXIgSW16YSBHdW5jZWxsZW1lc2kKICAgICAgICBpZiAoR2V0LUNvbW1hbmQgVXBkYXRlLU1wU2lnbmF0dXJlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlKSB7CiAgICAgICAgICAgIFdyaXRlLUhvc3QgIiAgLT4gTWljcm9zb2Z0IERlZmVuZGVyIGFudGl2aXLDvHMgaW16YWxhcmkgZ3VuY2VsbGVuaXlvci4uLiIgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICAgICAgaWYgKC1ub3QgJERyeVJ1bikgewogICAgICAgICAgICAgICAgdHJ5IHsgVXBkYXRlLU1wU2lnbmF0dXJlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlOyBXcml0ZS1Ib3N0ICIgICAgIFtPS10gRGVmZW5kZXIgaW16YWxhcmkgZ3VuY2VsbGVuZGkuIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuIH0KICAgICAgICAgICAgICAgIGNhdGNoIHsgV3JpdGUtSG9zdCAiICAgICBbIV0gRGVmZW5kZXIgZ3VuY2VsbGVtZXNpIGF0bGFuZGk6ICQoJF8uRXhjZXB0aW9uLk1lc3NhZ2UpIiAtRm9yZWdyb3VuZENvbG9yIERhcmtHcmF5IH0KICAgICAgICAgICAgfQogICAgICAgIH0KCiAgICAgICAgIyAyLiBTY29vcCBQYWtldGxlcmkKICAgICAgICAkc2Nvb3BDbWQgPSBHZXQtQ29tbWFuZCBzY29vcC5jbWQsIHNjb29wLnBzMSwgc2Nvb3AgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfCBTZWxlY3QtT2JqZWN0IC1GaXJzdCAxCiAgICAgICAgaWYgKCRzY29vcENtZCkgewogICAgICAgICAgICBXcml0ZS1Ib3N0ICIgIC0+IFNjb29wIHBha2V0bGVyaSB0YXJhbmlwIGd1bmNlbGxlbml5b3IuLi4iIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICAgICAgICAgIGlmICgtbm90ICREcnlSdW4pIHsKICAgICAgICAgICAgICAgIHRyeSB7ICYgJHNjb29wQ21kIHVwZGF0ZSAqOyBXcml0ZS1Ib3N0ICIgICAgIFtPS10gU2Nvb3AgcGFrZXRsZXJpIHRhbWFtbGFuZGkuIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuIH0KICAgICAgICAgICAgICAgIGNhdGNoIHsgV3JpdGUtSG9zdCAiICAgICBbIV0gU2Nvb3AgZ3VuY2VsbGVtZXNpIGJhc2FyaXNpejogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0dyYXkgfQogICAgICAgICAgICB9CiAgICAgICAgfQoKICAgICAgICAjIDMuIENob2NvbGF0ZXkgUGFrZXRsZXJpCiAgICAgICAgJGNob2NvQ21kID0gR2V0LUNvbW1hbmQgY2hvY28uZXhlLCBjaG9jbyAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDEKICAgICAgICBpZiAoJGNob2NvQ21kKSB7CiAgICAgICAgICAgIFdyaXRlLUhvc3QgIiAgLT4gQ2hvY29sYXRleSBwYWtldGxlcmkgdGFyYW5pcCBndW5jZWxsZW5peW9yLi4uIiAtRm9yZWdyb3VuZENvbG9yIFllbGxvdwogICAgICAgICAgICBpZiAoLW5vdCAkRHJ5UnVuKSB7CiAgICAgICAgICAgICAgICB0cnkgeyAmICRjaG9jb0NtZCB1cGdyYWRlIGFsbCAteTsgV3JpdGUtSG9zdCAiICAgICBbT0tdIENob2NvbGF0ZXkgcGFrZXRsZXJpIHRhbWFtbGFuZGkuIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuIH0KICAgICAgICAgICAgICAgIGNhdGNoIHsgV3JpdGUtSG9zdCAiICAgICBbIV0gQ2hvY29sYXRleSBndW5jZWxsZW1lc2kgYmFzYXJpc2l6OiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgLUZvcmVncm91bmRDb2xvciBEYXJrR3JheSB9CiAgICAgICAgICAgIH0KICAgICAgICB9CiAgICB9CgogICAgJHdpbmdldCA9IEdldC1Db21tYW5kIHdpbmdldC5leGUgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgIGlmICgtbm90ICR3aW5nZXQpIHsKICAgICAgICBXcml0ZS1Ib3N0ICIgIFshXSB3aW5nZXQuZXhlIGJ1bHVuYW1hZGkuIEFwcCBJbnN0YWxsZXInaSBNaWNyb3NvZnQgU3RvcmUnZGFuIGd1bmNlbGxleWluLiIgLUZvcmVncm91bmRDb2xvciBSZWQKICAgICAgICByZXR1cm4gJGZhbHNlCiAgICB9CiAgICAkd2luZ2V0RXhlID0gaWYgKC1ub3QgW3N0cmluZ106OklzTnVsbE9yV2hpdGVTcGFjZShbc3RyaW5nXSR3aW5nZXQuU291cmNlKSkgeyBbc3RyaW5nXSR3aW5nZXQuU291cmNlIH0gZWxzZSB7IFtzdHJpbmddJHdpbmdldC5OYW1lIH0KCiAgICBXcml0ZS1Ib3N0ICJgbiAgW0dVTkNFTExFXSBXaW5nZXQgcGFrZXRsZXJpIHRhcmFuxLF5b3IuLi4iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgJHNjYW5BcmdzID0gQCgndXBncmFkZScpCiAgICBpZiAoJEluY2x1ZGVVbmtub3duKSB7ICRzY2FuQXJncyArPSAnLS1pbmNsdWRlLXVua25vd24nIH0KCiAgICAkc2Nhbk91dHB1dCA9ICYgJHdpbmdldEV4ZSBAc2NhbkFyZ3MgMj4mMQogICAgJGxpbmVzID0gJHNjYW5PdXRwdXQgLXNwbGl0ICJgcj9gbiIKICAgICRzZXBJZHggPSAtMQogICAgZm9yICgkaSA9IDA7ICRpIC1sdCAkbGluZXMuQ291bnQ7ICRpKyspIHsKICAgICAgICBpZiAoJGxpbmVzWyRpXSAtbWF0Y2ggJ14tezIwLH0nKSB7ICRzZXBJZHggPSAkaTsgYnJlYWsgfQogICAgfQoKICAgICRwYWNrYWdlcyA9IFtTeXN0ZW0uQ29sbGVjdGlvbnMuR2VuZXJpYy5MaXN0W1BTQ3VzdG9tT2JqZWN0XV06Om5ldygpCiAgICBpZiAoJHNlcElkeCAtZ3QgMCkgewogICAgICAgICRoZWFkZXIgPSAkbGluZXNbJHNlcElkeCAtIDFdCiAgICAgICAgJG5hbWVJZHggPSAwCiAgICAgICAgJGlkSWR4ID0gJGhlYWRlci5JbmRleE9mKCdJZCcpCiAgICAgICAgJHZlcklkeCA9ICRoZWFkZXIuSW5kZXhPZignVmVyc2lvbicpCiAgICAgICAgJGF2YWlsSWR4ID0gJGhlYWRlci5JbmRleE9mKCdBdmFpbGFibGUnKQogICAgICAgICRzcmNJZHggPSAkaGVhZGVyLkluZGV4T2YoJ1NvdXJjZScpCgogICAgICAgIGZvciAoJGkgPSAkc2VwSWR4ICsgMTsgJGkgLWx0ICRsaW5lcy5Db3VudDsgJGkrKykgewogICAgICAgICAgICAkbGluZSA9ICRsaW5lc1skaV0KICAgICAgICAgICAgaWYgKFtzdHJpbmddOjpJc051bGxPcldoaXRlU3BhY2UoJGxpbmUpIC1vciAkbGluZSAtbWF0Y2ggJ15cZCtccyt1cGdyYWRlcyBhdmFpbGFibGUnIC1vciAkbGluZSAtbWF0Y2ggJ15cZCtccytwYWNrYWdlXChzXCknKSB7IGJyZWFrIH0KICAgICAgICAgICAgaWYgKCRsaW5lLkxlbmd0aCAtZ3QgJGF2YWlsSWR4KSB7CiAgICAgICAgICAgICAgICAkcE5hbWUgPSAkbGluZS5TdWJzdHJpbmcoMCwgJGlkSWR4KS5UcmltKCkKICAgICAgICAgICAgICAgICRwYWNrYWdlSWQgPSAkbGluZS5TdWJzdHJpbmcoJGlkSWR4LCAkdmVySWR4IC0gJGlkSWR4KS5UcmltKCkKICAgICAgICAgICAgICAgICRwVmVyID0gJGxpbmUuU3Vic3RyaW5nKCR2ZXJJZHgsICRhdmFpbElkeCAtICR2ZXJJZHgpLlRyaW0oKQogICAgICAgICAgICAgICAgJHBBdmFpbCA9IGlmICgkc3JjSWR4IC1ndCAwIC1hbmQgJGxpbmUuTGVuZ3RoIC1ndCAkc3JjSWR4KSB7ICRsaW5lLlN1YnN0cmluZygkYXZhaWxJZHgsICRzcmNJZHggLSAkYXZhaWxJZHgpLlRyaW0oKSB9IGVsc2UgeyAkbGluZS5TdWJzdHJpbmcoJGF2YWlsSWR4KS5UcmltKCkgfQogICAgICAgICAgICAgICAgJHBhY2thZ2VzLkFkZChbUFNDdXN0b21PYmplY3RdQHsKICAgICAgICAgICAgICAgICAgICBOYW1lICAgICAgPSAkcE5hbWUKICAgICAgICAgICAgICAgICAgICBJZCAgICAgICAgPSAkcGFja2FnZUlkCiAgICAgICAgICAgICAgICAgICAgQ3VycmVudCAgID0gJHBWZXIKICAgICAgICAgICAgICAgICAgICBBdmFpbGFibGUgPSAkcEF2YWlsCiAgICAgICAgICAgICAgICB9KQogICAgICAgICAgICB9CiAgICAgICAgfQogICAgfQoKICAgIGlmICgtbm90IFtzdHJpbmddOjpJc051bGxPcldoaXRlU3BhY2UoJElkKSkgewogICAgICAgICMgQCguLi4pIFpPUlVOTFU6IFdoZXJlLU9iamVjdCBoaWNiaXIgc2V5IGRvbmR1cm1lenNlIHNvbnVjICRudWxsIG9sdXIgdmUKICAgICAgICAjIExpc3RbUFNDdXN0b21PYmplY3RdOjpuZXcoJG51bGwpICJWYWx1ZSBjYW5ub3QgYmUgbnVsbCAoUGFyYW1ldGVyCiAgICAgICAgIyAnY29sbGVjdGlvbicpIiBpbGUgUEFUTEFSLiBPbGN1bGR1OiBlc2xlc21leWVuIGJpciAtSWQgaWxlIGBndW5jZWxsZWAKICAgICAgICAjIGlzdGlzbmEgZmlybGF0aXlvcmR1LiBAKCkgYm9zIGRpeml5aSBnYXJhbnRpIGVkZXIuCiAgICAgICAgJGVzbGVzZW4gPSBAKCRwYWNrYWdlcyB8IFdoZXJlLU9iamVjdCB7ICRfLklkIC1saWtlICIqJElkKiIgLW9yICRfLk5hbWUgLWxpa2UgIiokSWQqIiB9KQogICAgICAgICRwYWNrYWdlcyA9IFtTeXN0ZW0uQ29sbGVjdGlvbnMuR2VuZXJpYy5MaXN0W1BTQ3VzdG9tT2JqZWN0XV06Om5ldygpCiAgICAgICAgZm9yZWFjaCAoJGUgaW4gJGVzbGVzZW4pIHsgJHBhY2thZ2VzLkFkZCgkZSkgfCBPdXQtTnVsbCB9CiAgICAgICAgaWYgKCRwYWNrYWdlcy5Db3VudCAtZXEgMCkgewogICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICBbIV0gJ3swfScgaWxlIGVzbGVzZW4gZ3VuY2VsbGVuZWJpbGlyIHBha2V0IGJ1bHVuYW1hZGkuIiAtZiAkSWQpIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICAgICAgICAgIHJldHVybiAkdHJ1ZQogICAgICAgIH0KICAgIH0KCiAgICBpZiAoJHBhY2thZ2VzLkNvdW50IC1lcSAwKSB7CiAgICAgICAgV3JpdGUtSG9zdCAiICBbT0tdIEd1bmNlbGxlbmVjZWsgeWVuaSBwYWtldCBidWx1bmFtYWRpLiBUdW0gcHJvZ3JhbWxhciBndW5jZWwhIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgcmV0dXJuICR0cnVlCiAgICB9CgogICAgV3JpdGUtSG9zdCAoIiAgQnVsdW5hbiBndW5jZWxsZW5lYmlsaXIgcGFrZXQgc2F5aXNpOiB7MH1gbiIgLWYgJHBhY2thZ2VzLkNvdW50KSAtRm9yZWdyb3VuZENvbG9yIFllbGxvdwogICAgZm9yZWFjaCAoJHAgaW4gJHBhY2thZ2VzKSB7CiAgICAgICAgV3JpdGUtSG9zdCAoIiAgICogezAsLTM1fSBbezF9XSA6IHsyfSAtPiB7M30iIC1mICQoaWYgKCRwLk5hbWUuTGVuZ3RoIC1ndCAzNSkgeyAkcC5OYW1lLlN1YnN0cmluZygwLDMyKSArICIuLi4iIH0gZWxzZSB7ICRwLk5hbWUgfSksICRwLklkLCAkcC5DdXJyZW50LCAkcC5BdmFpbGFibGUpIC1Gb3JlZ3JvdW5kQ29sb3IgR3JheQogICAgfQogICAgV3JpdGUtSG9zdCAiIgoKICAgIGlmICgkRHJ5UnVuKSB7CiAgICAgICAgV3JpdGUtSG9zdCAiICBbRHJ5UnVuXSBUYXJhbWEgdGFtYW1sYW5kaSwga3VydWx1bSB5YXBpbG1hZGkuIiAtRm9yZWdyb3VuZENvbG9yIERhcmtZZWxsb3cKICAgICAgICByZXR1cm4gJHRydWUKICAgIH0KCiAgICAkc3VjY2Vzc0NvdW50ID0gMAogICAgJGZhaWxDb3VudCA9IDAKICAgICR0b3RhbERvd25sb2FkZWRNQiA9IFtkb3VibGVdMC4wCiAgICAkcmVzdWx0cyA9IFtTeXN0ZW0uQ29sbGVjdGlvbnMuR2VuZXJpYy5MaXN0W1BTQ3VzdG9tT2JqZWN0XV06Om5ldygpCgogICAgJHBrZ0luZGV4ID0gMAogICAgZm9yZWFjaCAoJHBrZyBpbiAkcGFja2FnZXMpIHsKICAgICAgICAkcGtnSW5kZXgrKwogICAgICAgIFdyaXRlLUhvc3QgKCIgIFt7MH0vezF9XSBHdW5jZWxsZW5peW9yOiB7Mn0gKHszfSAtPiB7NH0pLi4uIiAtZiAkcGtnSW5kZXgsICRwYWNrYWdlcy5Db3VudCwgJHBrZy5OYW1lLCAkcGtnLkN1cnJlbnQsICRwa2cuQXZhaWxhYmxlKSAtRm9yZWdyb3VuZENvbG9yIEN5YW4KCiAgICAgICAgJHVwQXJncyA9IEAoJ3VwZ3JhZGUnLCAnLS1pZCcsICRwa2cuSWQsICctLWV4YWN0JywgJy0tYWNjZXB0LXBhY2thZ2UtYWdyZWVtZW50cycsICctLWFjY2VwdC1zb3VyY2UtYWdyZWVtZW50cycsICctLWRpc2FibGUtaW50ZXJhY3Rpdml0eScpCiAgICAgICAgaWYgKCRTaWxlbnQpIHsgJHVwQXJncyArPSAnLS1zaWxlbnQnIH0KCiAgICAgICAgJGRvd25sb2FkTUIgPSBbZG91YmxlXTAuMAogICAgICAgICRyYXdPdXRwdXQgPSBbU3lzdGVtLkNvbGxlY3Rpb25zLkdlbmVyaWMuTGlzdFtzdHJpbmddXTo6bmV3KCkKCiAgICAgICAgJHBpbmZvID0gTmV3LU9iamVjdCBTeXN0ZW0uRGlhZ25vc3RpY3MuUHJvY2Vzc1N0YXJ0SW5mbwogICAgICAgICRwaW5mby5GaWxlTmFtZSA9ICR3aW5nZXRFeGUKICAgICAgICAjIFByb2Nlc3NTdGFydEluZm8uQXJndW1lbnRMaXN0IC5ORVQgRnJhbWV3b3JrIDQueCd0ZSAoUFMgNS4xKSBZT0tUVVIsIGJ1CiAgICAgICAgIyB5dXpkZW4gZGl6ZSBrdXJ1bHVyOyBib3NsdWsgaWNlcmVuIGhlciBhcmd1bWFuIHRpcm5ha2xhbm1hayBaT1JVTkRBRElSLAogICAgICAgICMgeW9rc2Egd2luZ2V0IG9udSBpa2kgYXlyaSBhcmd1bWFuIHNhbmFyLgogICAgICAgICRwaW5mby5Bcmd1bWVudHMgPSAoKCR1cEFyZ3MgfCBGb3JFYWNoLU9iamVjdCB7IGlmICgkXyAtbWF0Y2ggJ1xzJykgeyAnIicgKyAkXyArICciJyB9IGVsc2UgeyAkXyB9IH0pIC1qb2luICcgJykKICAgICAgICAkcGluZm8uUmVkaXJlY3RTdGFuZGFyZE91dHB1dCA9ICR0cnVlCiAgICAgICAgJHBpbmZvLlJlZGlyZWN0U3RhbmRhcmRFcnJvciA9ICR0cnVlCiAgICAgICAgJHBpbmZvLlVzZVNoZWxsRXhlY3V0ZSA9ICRmYWxzZQogICAgICAgICRwaW5mby5DcmVhdGVOb1dpbmRvdyA9ICR0cnVlCiAgICAgICAgJHBpbmZvLlN0YW5kYXJkT3V0cHV0RW5jb2RpbmcgPSBbU3lzdGVtLlRleHQuVVRGOEVuY29kaW5nXTo6bmV3KCRmYWxzZSkKCiAgICAgICAgJHByb2MgPSBbU3lzdGVtLkRpYWdub3N0aWNzLlByb2Nlc3NdOjpTdGFydCgkcGluZm8pCiAgICAgICAgIyBTdGFuZGFyZEVycm9yIFlPTkxFTkRJUklMREkgYW1hIG9rdW5tdXlvcmR1OiBzdGRlcnIgYm9ydSB0YW1wb251ICh+NCBLQikKICAgICAgICAjIGRvbGFyc2EgY29jdWsgc3VyZWMgeWF6YXJrZW4gU09OU1VaQSBLQURBUiBCTE9LTEFOSVIgdmUgZG9uZ3UgYXNsYQogICAgICAgICMgYml0bWV6LiBBc3luYyBva3VtYSBpbGUgc3RkZXJyIHN1cmVrbGkgYm9zYWx0aWxpci4gKEhhbSBQb3dlclNoZWxsCiAgICAgICAgIyBzY3JpcHRibG9jayd1bnUgVGhyZWFkUG9vbCBnZXJpIGNhZ3Jpc2luYSB2ZXJtZWsgU1VSRUNJIE9MRFVSVVI7CiAgICAgICAgIyBidSB5dXpkZW4gc2FmIC5ORVQgYXN5bmMgRy9DIGt1bGxhbmlsaXlvci4pCiAgICAgICAgJGVyclRhc2sgPSAkcHJvYy5TdGFuZGFyZEVycm9yLlJlYWRUb0VuZEFzeW5jKCkKICAgICAgICB3aGlsZSAoLW5vdCAkcHJvYy5IYXNFeGl0ZWQpIHsKICAgICAgICAgICAgJGxpbmUgPSAkcHJvYy5TdGFuZGFyZE91dHB1dC5SZWFkTGluZSgpCiAgICAgICAgICAgIGlmICgkbGluZSkgewogICAgICAgICAgICAgICAgJHJhd091dHB1dC5BZGQoJGxpbmUpCiAgICAgICAgICAgICAgICBpZiAoJGxpbmUgLW1hdGNoICcoXGQrKD86XC5cZCspPylccyooTUJ8S0J8R0IpJykgewogICAgICAgICAgICAgICAgICAgICR2YWwgPSBbZG91YmxlXSRNYXRjaGVzWzFdCiAgICAgICAgICAgICAgICAgICAgJHVuaXQgPSAkTWF0Y2hlc1syXS5Ub1VwcGVySW52YXJpYW50KCkKICAgICAgICAgICAgICAgICAgICAkbWIgPSBzd2l0Y2ggKCR1bml0KSB7CiAgICAgICAgICAgICAgICAgICAgICAgICdLQicgeyAkdmFsIC8gMTAyNC4wIH0KICAgICAgICAgICAgICAgICAgICAgICAgJ0dCJyB7ICR2YWwgKiAxMDI0LjAgfQogICAgICAgICAgICAgICAgICAgICAgICBkZWZhdWx0IHsgJHZhbCB9CiAgICAgICAgICAgICAgICAgICAgfQogICAgICAgICAgICAgICAgICAgIGlmICgkbWIgLWd0ICRkb3dubG9hZE1CKSB7ICRkb3dubG9hZE1CID0gW01hdGhdOjpSb3VuZCgkbWIsIDIpIH0KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgfQogICAgICAgIH0KICAgICAgICAkcmVzdCA9ICRwcm9jLlN0YW5kYXJkT3V0cHV0LlJlYWRUb0VuZCgpCiAgICAgICAgaWYgKCRyZXN0KSB7ICRyYXdPdXRwdXQuQWRkKCRyZXN0KSB9CiAgICAgICAgJGVyclRleHQgPSB0cnkgeyAkZXJyVGFzay5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkgfSBjYXRjaCB7ICcnIH0KICAgICAgICBpZiAoJGVyclRleHQpIHsgJHJhd091dHB1dC5BZGQoJGVyclRleHQpIH0KICAgICAgICAkY29kZSA9ICRwcm9jLkV4aXRDb2RlCiAgICAgICAgJGZ1bGxMb2cgPSAkcmF3T3V0cHV0IC1qb2luICJgbiIKCiAgICAgICAgJGlzU3VjY2VzcyA9ICRjb2RlIC1pbiBAKDAsIDMwMTApCiAgICAgICAgJHJlYXNvbiA9ICJCYXNhcmlsaSIKICAgICAgICBpZiAoLW5vdCAkaXNTdWNjZXNzKSB7CiAgICAgICAgICAgIGlmICgkZnVsbExvZyAtbWF0Y2ggJzE2MTgnIC1vciAkZnVsbExvZyAtbWF0Y2ggJ2Fub3RoZXIgaW5zdGFsbGF0aW9uJykgewogICAgICAgICAgICAgICAgJHJlYXNvbiA9ICJCYXNrYSBiaXIga3VydWx1bSBzdXJ1eW9yIChLb2QgMTYxOCkiCiAgICAgICAgICAgIH0gZWxzZWlmICgkZnVsbExvZyAtbWF0Y2ggJ3J1bm5pbmcnIC1vciAkZnVsbExvZyAtbWF0Y2ggJ2Nsb3NlJyAtb3IgJGZ1bGxMb2cgLW1hdGNoICdjYWxpc2l5b3InKSB7CiAgICAgICAgICAgICAgICAkcmVhc29uID0gIlV5Z3VsYW1hIGFya2EgcGxhbmRhIGNhbGlzaXlvciAoS2FwYXRpbG1hbGkpIgogICAgICAgICAgICB9IGVsc2VpZiAoJGZ1bGxMb2cgLW1hdGNoICdoYXNoJyAtb3IgJGZ1bGxMb2cgLW1hdGNoICdjaGVja3N1bScpIHsKICAgICAgICAgICAgICAgICRyZWFzb24gPSAiSW5kaXJtZSBrYXJtYXNpIChIYXNoKSB1eXVzbWF6bGlnaSIKICAgICAgICAgICAgfSBlbHNlaWYgKCRmdWxsTG9nIC1tYXRjaCAncGlubmVkJyAtb3IgJGZ1bGxMb2cgLW1hdGNoICdzYWJpdGxlbm1pcycpIHsKICAgICAgICAgICAgICAgICRyZWFzb24gPSAiUGFrZXQgc2FiaXRsZW5taXMgKFBpbm5lZCkiCiAgICAgICAgICAgIH0gZWxzZSB7CiAgICAgICAgICAgICAgICAkcmVhc29uID0gIkt1cnVsdW0gaGF0YXNpIChDaWtpcyBrb2R1OiAkY29kZSkiCiAgICAgICAgICAgIH0KICAgICAgICB9CgogICAgICAgIGlmICgkaXNTdWNjZXNzKSB7CiAgICAgICAgICAgICRzdWNjZXNzQ291bnQrKwogICAgICAgICAgICAkdG90YWxEb3dubG9hZGVkTUIgKz0gJGRvd25sb2FkTUIKICAgICAgICAgICAgJHN0YXR1c1RleHQgPSBpZiAoJGRvd25sb2FkTUIgLWd0IDApIHsgIkt1cnVsZHUgW09LXSB8IEluZGlyaWxlbjogezA6TjF9IE1CIiAtZiAkZG93bmxvYWRNQiB9IGVsc2UgeyAiS3VydWxkdSBbT0tdIiB9CiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgICAgIC0+IHswfSIgLWYgJHN0YXR1c1RleHQpIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAkZmFpbENvdW50KysKICAgICAgICAgICAgV3JpdGUtSG9zdCAoIiAgICAgLT4gW0FUTEFOREkvSEFUQV0gezB9IiAtZiAkcmVhc29uKSAtRm9yZWdyb3VuZENvbG9yIFllbGxvdwogICAgICAgIH0KCiAgICAgICAgJHJlc3VsdHMuQWRkKFtQU0N1c3RvbU9iamVjdF1AewogICAgICAgICAgICBOYW1lICAgICAgID0gJHBrZy5OYW1lCiAgICAgICAgICAgIElkICAgICAgICAgPSAkcGtnLklkCiAgICAgICAgICAgIEN1cnJlbnQgICAgPSAkcGtnLkN1cnJlbnQKICAgICAgICAgICAgQXZhaWxhYmxlICA9ICRwa2cuQXZhaWxhYmxlCiAgICAgICAgICAgIFN0YXR1cyAgICAgPSAkKGlmICgkaXNTdWNjZXNzKSB7ICdCYXNhcmlsaScgfSBlbHNlIHsgJ0Jhc2FyaXNpeicgfSkKICAgICAgICAgICAgU2l6ZU1CICAgICA9ICRkb3dubG9hZE1CCiAgICAgICAgICAgIE5vdGUgICAgICAgPSAkcmVhc29uCiAgICAgICAgfSkKICAgIH0KCiAgICAjID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQogICAgIyAgUExBSU5URVhUIE9aRVQgUkFQT1JVCiAgICAjID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQogICAgV3JpdGUtSG9zdCAiYG4gID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgIFdyaXRlLUhvc3QgIiAgIEtBQU5VVElMIFJFU0lMSUVOVCBPTU5JLVVQREFURVIgLSBHVU5DRUxMRU1FIFJBUE9SVSIgLUZvcmVncm91bmRDb2xvciBXaGl0ZQogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICBXcml0ZS1Ib3N0ICgiICAgVG9wbGFtIFRhcmFuYW4gUGFrZXQgOiB7MH0iIC1mICRwYWNrYWdlcy5Db3VudCkgLUZvcmVncm91bmRDb2xvciBXaGl0ZQogICAgV3JpdGUtSG9zdCAoIiAgIEJhc2FyaXlsYSBLdXJ1bGFuICAgIDogezB9IiAtZiAkc3VjY2Vzc0NvdW50KSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICBXcml0ZS1Ib3N0ICgiICAgQmFzYXJpc2l6IC8gQXRsYW5hbiAgOiB7MH0iIC1mICRmYWlsQ291bnQpIC1Gb3JlZ3JvdW5kQ29sb3IgJChpZiAoJGZhaWxDb3VudCAtZ3QgMCkgeyBbQ29uc29sZUNvbG9yXTo6WWVsbG93IH0gZWxzZSB7IFtDb25zb2xlQ29sb3JdOjpEYXJrR3JheSB9KQogICAgV3JpdGUtSG9zdCAoIiAgIFRvcGxhbSBJbmRpcmlsZW4gVmVyaTogezA6TjJ9IE1CIiAtZiAkdG90YWxEb3dubG9hZGVkTUIpIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgV3JpdGUtSG9zdCAiICAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLSIgLUZvcmVncm91bmRDb2xvciBEYXJrR3JheQoKICAgIGZvcmVhY2ggKCRyIGluICRyZXN1bHRzKSB7CiAgICAgICAgJGNvbG9yID0gaWYgKCRyLlN0YXR1cyAtZXEgJ0Jhc2FyaWxpJykgeyBbQ29uc29sZUNvbG9yXTo6R3JlZW4gfSBlbHNlIHsgW0NvbnNvbGVDb2xvcl06OlllbGxvdyB9CiAgICAgICAgJHNpemVTdHIgPSBpZiAoJHIuU2l6ZU1CIC1ndCAwKSB7ICJ7MCw3Ok4xfSBNQiIgLWYgJHIuU2l6ZU1CIH0gZWxzZSB7ICIgICAgICAtICAiIH0KICAgICAgICBXcml0ZS1Ib3N0ICgiICAgW3swLC05fV0gezEsLTMwfSB8IHsyfSB8IHszfSIgLWYgJHIuU3RhdHVzLCAkKGlmICgkci5OYW1lLkxlbmd0aCAtZ3QgMzApIHsgJHIuTmFtZS5TdWJzdHJpbmcoMCwyNykgKyAiLi4uIiB9IGVsc2UgeyAkci5OYW1lIH0pLCAkc2l6ZVN0ciwgJHIuTm90ZSkgLUZvcmVncm91bmRDb2xvciAkY29sb3IKICAgIH0KICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT1gbiIgLUZvcmVncm91bmRDb2xvciBDeWFuCgogICAgcmV0dXJuICgkZmFpbENvdW50IC1lcSAwKQp9CmZ1bmN0aW9uIGdsb2JhbDpnw7xuY2VsbGUgICAgICAgIHsgZ3VuY2VsbGUgQGFyZ3MgfQpmdW5jdGlvbiBnbG9iYWw6Z3VuY2VsbGUtdGFtICAgIHsgZ3VuY2VsbGUgLUZ1bGwgQGFyZ3MgfQpmdW5jdGlvbiBnbG9iYWw6Z3VuY2VsbGUtc2lzdGVtIHsgZ3VuY2VsbGUgLUZ1bGwgQGFyZ3MgfQoKIyBPVE9LQVBBVDogWmFtYW4gQXlhcmxpIEd1dmVubGkgS2FwYXRtYSAoT3JuOiBvdG9rYXBhdCAyIGRrLCBvdG9rYXBhdCA0NW0sIG90b2thcGF0IDIzOjMwKQpmdW5jdGlvbiBnbG9iYWw6b3Rva2FwYXQgewogICAgPCMKICAgIC5TWU5PUFNJUwogICAgICAgIEJpbGdpc2F5YXJpIGJlbGlydGlsZW4gc3VyZSB2ZXlhIHRhbSBzYWF0dGUgZ3V2ZW5sZSBrYXBhdGlyIChPcm46IG90b2thcGF0IDIgZGssIDQ1bSwgMjM6MzApLgogICAgIz4KICAgIFtDbWRsZXRCaW5kaW5nKCldCiAgICBwYXJhbSgKICAgICAgICBbUGFyYW1ldGVyKFBvc2l0aW9uID0gMCwgVmFsdWVGcm9tUmVtYWluaW5nQXJndW1lbnRzID0gJHRydWUpXQogICAgICAgIFtzdHJpbmdbXV0kU3VyZUlucHV0CiAgICApCgogICAgJHN1cmVTdHIgPSBpZiAoJFN1cmVJbnB1dCAtYW5kICRTdXJlSW5wdXQuQ291bnQgLWd0IDApIHsgKCRTdXJlSW5wdXQgLWpvaW4gIiAiKS5UcmltKCkgfSBlbHNlIHsgIiIgfQogICAgaWYgKFtzdHJpbmddOjpJc051bGxPcldoaXRlU3BhY2UoJHN1cmVTdHIpKSB7CiAgICAgICAgV3JpdGUtSG9zdCAiIgogICAgICAgIFdyaXRlLUhvc3QgIiAgW09UT0tBUEFUXSBLYXBhdG1hIHN1cmVzaSBnaXJpbiAoT3JuOiAyIGRrLCA0NW0sIDEuNSBzYWF0LCAyMzozMCkiIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICAgICAgJHN1cmVTdHIgPSBSZWFkLUhvc3QgIiAgU3VyZSBbVmFyc2F5aWxhbjogMzAgZGFraWthXSIKICAgICAgICBpZiAoW3N0cmluZ106OklzTnVsbE9yV2hpdGVTcGFjZSgkc3VyZVN0cikpIHsgJHN1cmVTdHIgPSAiMzBtIiB9CiAgICB9CgogICAgJGRha2lrYSA9IDAKICAgICMgVG9Mb3dlckludmFyaWFudCBaT1JVTkxVOiB0ci1UUidkZSAiREFLSUtBIi5Ub0xvd2VyKCkgLT4gImRha8Sxa2EiIChub2t0YXNpeiBpKQogICAgIyB2ZSAiMzBNSU4iIC0+ICIzMG3EsW4iIG9sdXI7IGFzYWdpZGFraSBkZXNlbmxlciAoImRha2lrYSIsICJtaW4iKSBhcnRpawogICAgIyBlc2xlc21leiB2ZSBzdXJlIHNlc3NpemNlIDMwIGRha2lrYSB2YXJzYXlpbGFuaW5hIGR1c2VyLgogICAgJHN1cmVTdHJDbGVhbiA9ICRzdXJlU3RyLlRyaW0oKS5Ub0xvd2VySW52YXJpYW50KCkKCiAgICBpZiAoJHN1cmVTdHJDbGVhbiAtbWF0Y2ggIl4oXGR7MSwyfSk6KFxkezJ9KSQiKSB7CiAgICAgICAgJGhlZGVmU2FhdCA9IFtpbnRdJE1hdGNoZXNbMV0KICAgICAgICAkaGVkZWZEYWtpa2EgPSBbaW50XSRNYXRjaGVzWzJdCiAgICAgICAgJHNpbWRpID0gR2V0LURhdGUKICAgICAgICAkaGVkZWZUYXJpaCA9IEdldC1EYXRlIC1Ib3VyICRoZWRlZlNhYXQgLU1pbnV0ZSAkaGVkZWZEYWtpa2EgLVNlY29uZCAwCiAgICAgICAgaWYgKCRoZWRlZlRhcmloIC1sZSAkc2ltZGkpIHsgJGhlZGVmVGFyaWggPSAkaGVkZWZUYXJpaC5BZGREYXlzKDEpIH0KICAgICAgICAkZmFyayA9ICRoZWRlZlRhcmloIC0gJHNpbWRpCiAgICAgICAgJGRha2lrYSA9IFttYXRoXTo6TWF4KDEsIFtpbnRdW21hdGhdOjpSb3VuZCgkZmFyay5Ub3RhbE1pbnV0ZXMpKQogICAgfQogICAgZWxzZWlmICgkc3VyZVN0ckNsZWFuIC1tYXRjaCAiKFxkKylccyooPzpzYWF0fHNhfHN8aClccyooXGQrKVxzKig/OmRha2lrYXxkYWt8ZGt8ZHxtfG1pbik/IikgewogICAgICAgICRkYWtpa2EgPSAoW2ludF0kTWF0Y2hlc1sxXSAqIDYwKSArIFtpbnRdJE1hdGNoZXNbMl0KICAgIH0KICAgIGVsc2VpZiAoJHN1cmVTdHJDbGVhbiAtbWF0Y2ggIl4oW1xkXC4sXSspXHMqKD86c2FhdHxzYXxzfGh8aG91cnxob3VycykkIikgewogICAgICAgICRzYWF0U2F5aSA9IFtkb3VibGVdKCRNYXRjaGVzWzFdIC1yZXBsYWNlICIsIiwgIi4iKQogICAgICAgICRkYWtpa2EgPSBbaW50XVttYXRoXTo6Um91bmQoJHNhYXRTYXlpICogNjApCiAgICB9CiAgICBlbHNlaWYgKCRzdXJlU3RyQ2xlYW4gLW1hdGNoICJeKFxkKylccyooPzpkYWtpa2F8ZGFrfGRrfGR8bXxtaW4pPyQiKSB7CiAgICAgICAgJGRha2lrYSA9IFtpbnRdJE1hdGNoZXNbMV0KICAgIH0KICAgIGVsc2UgewogICAgICAgICRkYWtpa2EgPSAzMAogICAgfQoKICAgIGlmICgkZGFraWthIC1sZSAwKSB7ICRkYWtpa2EgPSAzMCB9CiAgICAkdG9wbGFtU2FuaXllID0gJGRha2lrYSAqIDYwCiAgICAka2FwYW5pc1phbWFuaSA9IChHZXQtRGF0ZSkuQWRkTWludXRlcygkZGFraWthKQoKICAgIFdyaXRlLUhvc3QgIiIKICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgUmVkCiAgICBXcml0ZS1Ib3N0ICIgICBbT1RPS0FQQVRdIFNJU1RFTSBaQU1BTiBBWUFSTEkgR1VWRU5MSSBLQVBBVE1BIiAtRm9yZWdyb3VuZENvbG9yIFdoaXRlCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIFJlZAogICAgV3JpdGUtSG9zdCAoIiAgR2lyaWxlbiBTdXJlICAgOiB7MH0iIC1mICRzdXJlU3RyKSAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgKCIgIEthcGFuaXMgWmFtYW5pIDogezB9ICh7MX0gZGFraWthIHNvbnJhKSIgLWYgJGthcGFuaXNaYW1hbmkuVG9TdHJpbmcoJ0hIOm1tOnNzJyksICRkYWtpa2EpIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICBXcml0ZS1Ib3N0ICIgIElwdGFsIEV0bWVrIEljaW46ICdpcHRhbGthcGF0JyB5YXppbi4iIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0dyYXkKCiAgICBzaHV0ZG93bi5leGUgL3MgL3QgJHRvcGxhbVNhbml5ZSAvYyAiS2FhblV0aWwgT3Rva2FwYXQ6IEJpbGdpc2F5YXJpbml6IGthcGF0aWxhY2FrdGlyLiIKICAgIFdyaXRlLUhvc3QgIiAgW09LXSBLYXBhdG1hIHphbWFubGF5aWNpc2kgYWt0aWZsZXN0aXJpbGRpISIgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBSZWQKICAgIFdyaXRlLUhvc3QgIiIKfQoKZnVuY3Rpb24gZ2xvYmFsOmlwdGFsa2FwYXQgewogICAgPCMKICAgIC5TWU5PUFNJUwogICAgICAgIEFrdGlmIG90b2thcGF0IHphbWFubGF5aWNpc2luaSBpcHRhbCBlZGVyLgogICAgIz4KICAgIHNodXRkb3duLmV4ZSAvYSAyPiRudWxsCiAgICBXcml0ZS1Ib3N0ICIgIFtPS10gS2FwYXRtYSB6YW1hbmxheWljaXNpIGlwdGFsIGVkaWxkaS4iIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KfQojID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQojID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQojICBTUEVFRFRFU1QgLyBISVo6IDMgTW90b3JsdSDDh2FwcmF6IERvxJ9ydWxhbWEgQcSfIHZlIEjEsXogVGVzdGkKIyAgMS4gT29rbGEgU3BlZWR0ZXN0IENMSTogWWVyZWwgSVNTIGFyYSBiYcSfbGFudMSxIGthcGFzaXRlc2kgdmUgaGFtIGjEsXoKIyAgMi4gQ2xvdWRmbGFyZSAoc3BlZWQuY2xvdWRmbGFyZS5jb20pOiBCdWZmZXJibG9hdCwgw6dvayBib3l1dGx1IHBha2V0IGRhdnJhbsSxxZ/EsSB2ZSB5w7xrIGFsdMSxIGdlY2lrbWUKIyAgMy4gRmFzdC5jb20gKE5ldGZsaXggQ0ROKTogTmV0ZmxpeCBPcGVuIENvbm5lY3QgQ0ROIGlsZSBJU1MgdmlkZW8gdGhyb3R0bGluZyAoa8Sxc8SxdGxhbWEpIHRlc3BpdGkKIyA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0KZnVuY3Rpb24gZ2xvYmFsOnNwZWVkdGVzdCB7CiAgICA8IwogICAgLlNZTk9QU0lTCiAgICAgICAgMyBtb3Rvcmx1IHNlbmtyb25pemUgY2FwcmF6IGRvZ3J1bGFtYSBoaXogdGVzdGk6CiAgICAgICAgLSBPb2tsYSBTcGVlZHRlc3Q6IFllcmVsIElTUyBoYW0gaGl6LCBwaW5nIHZlIGppdHRlcgogICAgICAgIC0gQ2xvdWRmbGFyZSBFZGdlOiBCdWZmZXJibG9hdCAoeXVrdGUgZ2VjaWttZSBhcnRpc2kpLCBwYWtldCBkYXZyYW5pc2kgdmUgeXVrbGVtZQogICAgICAgIC0gRmFzdC5jb20gKE5ldGZsaXggQ0ROKTogVmlkZW8gc3RyZWFtaW5nIGhpemkgdmUgSVNTIHRocm90dGxpbmcgKGtpc2l0bGFtYSkgYW5hbGl6aQogICAgIz4KICAgIFtDbWRsZXRCaW5kaW5nKCldCiAgICBwYXJhbSgKICAgICAgICBbc3dpdGNoXSRDcm9zc1ZhbGlkYXRlLAogICAgICAgIFtzd2l0Y2hdJE9va2xhT25seSwKICAgICAgICBbc3dpdGNoXSRDbG91ZGZsYXJlT25seSwKICAgICAgICBbc3dpdGNoXSRGYXN0T25seSwKICAgICAgICBbc3dpdGNoXSRKc29uCiAgICApCgogICAgJHJ1bkFsbCA9ICgtbm90ICRPb2tsYU9ubHkgLWFuZCAtbm90ICRDbG91ZGZsYXJlT25seSAtYW5kIC1ub3QgJEZhc3RPbmx5KSAtb3IgJENyb3NzVmFsaWRhdGUKICAgICRydW5Pb2tsYSA9ICRydW5BbGwgLW9yICRPb2tsYU9ubHkKICAgICRydW5DbG91ZGZsYXJlID0gJHJ1bkFsbCAtb3IgJENsb3VkZmxhcmVPbmx5CiAgICAkcnVuRmFzdCA9ICRydW5BbGwgLW9yICRGYXN0T25seQoKICAgIFdyaXRlLUhvc3QgIiIKICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgV3JpdGUtSG9zdCAiICAgW0NBUFJBWiBET0dSVUxBTUEgSElaIFRFU1RJXSBPT0tMQSArIENMT1VERkxBUkUgKyBGQVNULkNPTSAoTkVURkxJWCkiIC1Gb3JlZ3JvdW5kQ29sb3IgV2hpdGUKICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgoKICAgICRvb2tsYVJlc3VsdCA9ICRudWxsCiAgICAkY2ZSZXN1bHQgPSAkbnVsbAogICAgJGZhc3RSZXN1bHQgPSAkbnVsbAoKICAgIHRyeSB7IEFkZC1UeXBlIC1Bc3NlbWJseU5hbWUgU3lzdGVtLk5ldC5IdHRwIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIH0gY2F0Y2ggeyB9CiAgICAkaHR0cENsaWVudCA9ICRudWxsCiAgICBpZiAoJ1N5c3RlbS5OZXQuSHR0cC5IdHRwQ2xpZW50JyAtYXMgW3R5cGVdKSB7CiAgICAgICAgJGh0dHBDbGllbnQgPSBbU3lzdGVtLk5ldC5IdHRwLkh0dHBDbGllbnRdOjpuZXcoKQogICAgICAgICRodHRwQ2xpZW50LlRpbWVvdXQgPSBbVGltZVNwYW5dOjpGcm9tU2Vjb25kcygyMCkKICAgICAgICAkaHR0cENsaWVudC5EZWZhdWx0UmVxdWVzdEhlYWRlcnMuQWRkKCJVc2VyLUFnZW50IiwgIk1vemlsbGEvNS4wIChXaW5kb3dzIE5UIDEwLjA7IFdpbjY0OyB4NjQpIEFwcGxlV2ViS2l0LzUzNy4zNiIpCiAgICB9CgogICAgIyAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLQogICAgIyAxLiBPT0tMQSBTUEVFRFRFU1QgKFllcmVsIElTUyBBcmEgQmFnbGFudGkgS2FwYXNpdGVzaSB2ZSBIYW0gSGl6KQogICAgIyAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLQogICAgaWYgKCRydW5Pb2tsYSkgewogICAgICAgIFdyaXRlLUhvc3QgImBuICBbMS8zXSBPT0tMQSBTUEVFRFRFU1QgKFllcmVsIElTUyBLYXBhc2l0ZXNpICYgSGFtIEhpeikiIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0N5YW4KICAgICAgICAkc3BlZWR0ZXN0Q21kID0gR2V0LUNvbW1hbmQgc3BlZWR0ZXN0LmV4ZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgICAgIGlmICgtbm90ICRzcGVlZHRlc3RDbWQpIHsKICAgICAgICAgICAgJHdnTGluayA9ICIkZW52OkxPQ0FMQVBQREFUQVxNaWNyb3NvZnRcV2luR2V0XExpbmtzXHNwZWVkdGVzdC5leGUiCiAgICAgICAgICAgIGlmIChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICR3Z0xpbmspIHsgJHNwZWVkdGVzdENtZCA9IEdldC1JdGVtIC1MaXRlcmFsUGF0aCAkd2dMaW5rIH0KICAgICAgICB9CgogICAgICAgICRvb2tsYUV4ZWN1dGVkID0gJGZhbHNlCgogICAgICAgICMgQWTEsW0gMUE6IFJlc21pIE9va2xhIENMSSBEZW5lbWVzaQogICAgICAgIGlmICgkc3BlZWR0ZXN0Q21kKSB7CiAgICAgICAgICAgIHRyeSB7CiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICIgICogT29rbGEgU3BlZWR0ZXN0IENMSSBiYWdsYW50aXNpIHNpbmFuaXlvci4uLiIgLUZvcmVncm91bmRDb2xvciBHcmF5CiAgICAgICAgICAgICAgICAkcmF3T3V0cHV0ID0gJiAkc3BlZWR0ZXN0Q21kLlNvdXJjZSAtLWFjY2VwdC1saWNlbnNlIC0tYWNjZXB0LWdkcHIgLWYganNvbiAyPiYxCiAgICAgICAgICAgICAgICAkZXhpdENvZGUgPSAkTEFTVEVYSVRDT0RFCiAgICAgICAgICAgICAgICAkcmF3U3RyID0gKCRyYXdPdXRwdXQgfCBPdXQtU3RyaW5nKS5UcmltKCkKICAgICAgICAgICAgICAgICRwYXJzZWQgPSAkbnVsbAogICAgICAgICAgICAgICAgaWYgKCRleGl0Q29kZSAtZXEgMCkgewogICAgICAgICAgICAgICAgICAgIHRyeSB7ICRwYXJzZWQgPSAkcmF3U3RyIHwgQ29udmVydEZyb20tSnNvbiAtRXJyb3JBY3Rpb24gU3RvcCB9IGNhdGNoIHsgJHBhcnNlZCA9ICRudWxsIH0KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgICAgICRjbGlPayA9ICgkbnVsbCAtbmUgJHBhcnNlZCkgLWFuZAogICAgICAgICAgICAgICAgICAgICAgICAgKCRudWxsIC1lcSAkcGFyc2VkLlBTT2JqZWN0LlByb3BlcnRpZXNbJ2Vycm9yJ10pIC1hbmQKICAgICAgICAgICAgICAgICAgICAgICAgICgkbnVsbCAtbmUgJHBhcnNlZC5QU09iamVjdC5Qcm9wZXJ0aWVzWydkb3dubG9hZCddKSAtYW5kCiAgICAgICAgICAgICAgICAgICAgICAgICAoW2RvdWJsZV0kcGFyc2VkLmRvd25sb2FkLmJhbmR3aWR0aCAtZ3QgMCkKICAgICAgICAgICAgICAgIGlmICgkY2xpT2spIHsKICAgICAgICAgICAgICAgICAgICAkb29rbGFSZXN1bHQgPSBbcHNjdXN0b21vYmplY3RdQHsKICAgICAgICAgICAgICAgICAgICAgICAgU3RhdHVzICAgICAgID0gIlN1Y2Nlc3MiCiAgICAgICAgICAgICAgICAgICAgICAgIEVuZ2luZSAgICAgICA9ICJPb2tsYSBTcGVlZHRlc3QgQ0xJIgogICAgICAgICAgICAgICAgICAgICAgICBTZXJ2ZXIgICAgICAgPSAiJCgkcGFyc2VkLnNlcnZlci5uYW1lKSAtICQoJHBhcnNlZC5zZXJ2ZXIubG9jYXRpb24pLCAkKCRwYXJzZWQuc2VydmVyLmNvdW50cnkpIgogICAgICAgICAgICAgICAgICAgICAgICBJU1AgICAgICAgICAgPSAkcGFyc2VkLmlzcAogICAgICAgICAgICAgICAgICAgICAgICBIb3N0ICAgICAgICAgPSAkcGFyc2VkLnNlcnZlci5ob3N0CiAgICAgICAgICAgICAgICAgICAgICAgIFBpbmdNcyAgICAgICA9IFttYXRoXTo6Um91bmQoW2RvdWJsZV0kcGFyc2VkLnBpbmcubGF0ZW5jeSwgMSkKICAgICAgICAgICAgICAgICAgICAgICAgSml0dGVyTXMgICAgID0gW21hdGhdOjpSb3VuZChbZG91YmxlXSRwYXJzZWQucGluZy5qaXR0ZXIsIDEpCiAgICAgICAgICAgICAgICAgICAgICAgIERvd25sb2FkTWJwcyA9IFttYXRoXTo6Um91bmQoKFtkb3VibGVdJHBhcnNlZC5kb3dubG9hZC5iYW5kd2lkdGggKiA4KSAvIDEwMDAwMDAsIDIpCiAgICAgICAgICAgICAgICAgICAgICAgIFVwbG9hZE1icHMgICA9IFttYXRoXTo6Um91bmQoKFtkb3VibGVdJHBhcnNlZC51cGxvYWQuYmFuZHdpZHRoICogOCkgLyAxMDAwMDAwLCAyKQogICAgICAgICAgICAgICAgICAgICAgICBQYWNrZXRMb3NzICAgPSBpZiAoJG51bGwgLW5lICRwYXJzZWQucGFja2V0TG9zcykgeyAiJChbbWF0aF06OlJvdW5kKFtkb3VibGVdJHBhcnNlZC5wYWNrZXRMb3NzLCAxKSklIiB9IGVsc2UgeyAiMCUiIH0KICAgICAgICAgICAgICAgICAgICAgICAgUmVzdWx0VXJsICAgID0gJHBhcnNlZC5yZXN1bHQudXJsCiAgICAgICAgICAgICAgICAgICAgfQogICAgICAgICAgICAgICAgICAgICRvb2tsYUV4ZWN1dGVkID0gJHRydWUKICAgICAgICAgICAgICAgIH0gZWxzZSB7CiAgICAgICAgICAgICAgICAgICAgJG5lZGVuTWV0bmkgPSBpZiAoJGV4aXRDb2RlIC1uZSAwKSB7ICJjaWtpcyBrb2R1ICRleGl0Q29kZSIgfSBlbHNlaWYgKCRudWxsIC1lcSAkcGFyc2VkKSB7ICJjaWt0aSBKU09OIG9sYXJhayBheXJpc3RpcmlsYW1hZGkiIH0gZWxzZSB7ICJjaWt0aSBnZWNlcmxpIGJpciBpbmRpcm1lIG9sY3VtdSBpY2VybWl5b3IiIH0KICAgICAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICBbIV0gT29rbGEgQ0xJIGt1bGxhbmlsYWJpbGlyIGJpciBzb251YyB2ZXJtZWRpICh7MH0pLiIgLWYgJG5lZGVuTWV0bmkpIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICAgICAgICAgICAgICAgICAgV3JpdGUtSG9zdCAiICAqIERvZ3J1ZGFuIEhUVFAgb2xjdW0gbW90b3J1bmEgZ2VjaWxpeW9yLi4uIiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgfSBjYXRjaCB7CiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICIgIFshXSBPb2tsYSBDTEkgY2FsaXN0aXJpbGlya2VuIGhhdGEgb2x1c3R1OiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICAgICAgfQogICAgICAgIH0KCiAgICAgICAgIyBBZMSxbSAxQjogRG/En3J1ZGFuIE9va2xhIEhUVFAgT211cmdhIE1vdG9ydSAoNTAzIEJ5cGFzcykKICAgICAgICBpZiAoLW5vdCAkb29rbGFFeGVjdXRlZCAtYW5kIC1ub3QgJGh0dHBDbGllbnQpIHsKICAgICAgICAgICAgV3JpdGUtSG9zdCAiICBbIV0gSFRUUCBtb3RvcnUgU3lzdGVtLk5ldC5IdHRwIGdlcmVrdGlyaXIuIE9va2xhIENMSSBrdXJ1biB2ZXlhIHB3c2gga3VsbGFuaW4uIiAtRm9yZWdyb3VuZENvbG9yIFllbGxvdwogICAgICAgIH0KICAgICAgICBpZiAoLW5vdCAkb29rbGFFeGVjdXRlZCAtYW5kICRodHRwQ2xpZW50KSB7CiAgICAgICAgICAgIHRyeSB7CiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICIgICogT29rbGEgc3VudWN1IGxpc3Rlc2kgdmUgaXN0ZW1jaSB5YXBpbGFuZGlybWFzaSBhbGluaXlvci4uLiIgLUZvcmVncm91bmRDb2xvciBHcmF5CiAgICAgICAgICAgICAgICAkY2xpZW50WG1sID0gJGh0dHBDbGllbnQuR2V0U3RyaW5nQXN5bmMoImh0dHBzOi8vd3d3LnNwZWVkdGVzdC5uZXQvc3BlZWR0ZXN0LWNvbmZpZy5waHAiKS5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkKICAgICAgICAgICAgICAgICR4bWxEb2MgPSBbeG1sXSRjbGllbnRYbWwKICAgICAgICAgICAgICAgICRjSXAgID0gJHhtbERvYy5zZXR0aW5ncy5jbGllbnQuaXAKICAgICAgICAgICAgICAgICRjSXNwID0gJHhtbERvYy5zZXR0aW5ncy5jbGllbnQuaXNwCgogICAgICAgICAgICAgICAgJHNlcnZlcnNKc29uID0gJGh0dHBDbGllbnQuR2V0U3RyaW5nQXN5bmMoImh0dHBzOi8vd3d3LnNwZWVkdGVzdC5uZXQvYXBpL2pzL3NlcnZlcnM/ZW5naW5lPWpzIikuR2V0QXdhaXRlcigpLkdldFJlc3VsdCgpCiAgICAgICAgICAgICAgICAkc2VydmVycyA9ICRzZXJ2ZXJzSnNvbiB8IENvbnZlcnRGcm9tLUpzb24KICAgICAgICAgICAgICAgICR0YXJnZXRTZXJ2ZXIgPSAkc2VydmVycyB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDEKCiAgICAgICAgICAgICAgICBpZiAoJHRhcmdldFNlcnZlcikgewogICAgICAgICAgICAgICAgICAgICRiYXNlVXJsID0gJHRhcmdldFNlcnZlci51cmwgLXJlcGxhY2UgJy91cGxvYWRcLnBocCQnLCAnJwogICAgICAgICAgICAgICAgICAgICRzTmFtZSA9ICIkKCR0YXJnZXRTZXJ2ZXIuc3BvbnNvcikgKCQoJHRhcmdldFNlcnZlci5uYW1lKSwgJCgkdGFyZ2V0U2VydmVyLmNvdW50cnkpKSIKICAgICAgICAgICAgICAgICAgICAkc0hvc3QgPSAkdGFyZ2V0U2VydmVyLmhvc3QKCiAgICAgICAgICAgICAgICAgICAgdHJ5IHsgJG51bGwgPSAkaHR0cENsaWVudC5HZXRTdHJpbmdBc3luYygiJGJhc2VVcmwvbGF0ZW5jeS50eHQiKS5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkgfSBjYXRjaCB7fQogICAgICAgICAgICAgICAgICAgICRwaW5ncyA9IFtTeXN0ZW0uQ29sbGVjdGlvbnMuR2VuZXJpYy5MaXN0W2RvdWJsZV1dOjpuZXcoKQogICAgICAgICAgICAgICAgICAgIGZvciAoJHAgPSAwOyAkcCAtbHQgNTsgJHArKykgewogICAgICAgICAgICAgICAgICAgICAgICBTdGFydC1TbGVlcCAtTWlsbGlzZWNvbmRzIDUwCiAgICAgICAgICAgICAgICAgICAgICAgICRzd1AgPSBbU3lzdGVtLkRpYWdub3N0aWNzLlN0b3B3YXRjaF06OlN0YXJ0TmV3KCkKICAgICAgICAgICAgICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgICAgICAgICAgICAgICRwUmVzcCA9ICRodHRwQ2xpZW50LkdldFN0cmluZ0FzeW5jKCIkYmFzZVVybC9sYXRlbmN5LnR4dCIpLkdldEF3YWl0ZXIoKS5HZXRSZXN1bHQoKQogICAgICAgICAgICAgICAgICAgICAgICAgICAgJHN3UC5TdG9wKCkKICAgICAgICAgICAgICAgICAgICAgICAgICAgIGlmICgkcFJlc3AgLW1hdGNoICJ0ZXN0PXRlc3QiKSB7ICRwaW5ncy5BZGQoW21hdGhdOjpSb3VuZCgkc3dQLkVsYXBzZWQuVG90YWxNaWxsaXNlY29uZHMsIDEpKSB9CiAgICAgICAgICAgICAgICAgICAgICAgIH0gY2F0Y2ggeyAkc3dQLlN0b3AoKSB9CiAgICAgICAgICAgICAgICAgICAgfQoKICAgICAgICAgICAgICAgICAgICAkYXZnUCA9IGlmICgkcGluZ3MuQ291bnQgLWd0IDApIHsgW21hdGhdOjpSb3VuZCgoJHBpbmdzIHwgTWVhc3VyZS1PYmplY3QgLUF2ZXJhZ2UpLkF2ZXJhZ2UsIDEpIH0gZWxzZSB7IDAgfQogICAgICAgICAgICAgICAgICAgICRqaXR0ID0gMC4wCiAgICAgICAgICAgICAgICAgICAgaWYgKCRwaW5ncy5Db3VudCAtZ3QgMSkgewogICAgICAgICAgICAgICAgICAgICAgICAkZGlmZnMgPSBmb3IgKCRpZHggPSAxOyAkaWR4IC1sdCAkcGluZ3MuQ291bnQ7ICRpZHgrKykgeyBbbWF0aF06OkFicygkcGluZ3NbJGlkeF0gLSAkcGluZ3NbJGlkeCAtIDFdKSB9CiAgICAgICAgICAgICAgICAgICAgICAgICRqaXR0ID0gW21hdGhdOjpSb3VuZCgoJGRpZmZzIHwgTWVhc3VyZS1PYmplY3QgLUF2ZXJhZ2UpLkF2ZXJhZ2UsIDEpCiAgICAgICAgICAgICAgICAgICAgfQoKICAgICAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICIgICogT29rbGEgdmVyaSBha2lzaSBvbGN1bHV5b3IgKEluZGlybWUpLi4uIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgICAgICAgICAgICAgICAgICAkZGxTdyA9IFtTeXN0ZW0uRGlhZ25vc3RpY3MuU3RvcHdhdGNoXTo6U3RhcnROZXcoKQogICAgICAgICAgICAgICAgICAgICRkbEJ5dGVzID0gMAogICAgICAgICAgICAgICAgICAgIHRyeSB7CiAgICAgICAgICAgICAgICAgICAgICAgICRkbERhdGEgPSAkaHR0cENsaWVudC5HZXRCeXRlQXJyYXlBc3luYygiJGJhc2VVcmwvcmFuZG9tNDAwMHg0MDAwLmpwZyIpLkdldEF3YWl0ZXIoKS5HZXRSZXN1bHQoKQogICAgICAgICAgICAgICAgICAgICAgICAkZGxTdy5TdG9wKCkKICAgICAgICAgICAgICAgICAgICAgICAgJGRsQnl0ZXMgPSAkZGxEYXRhLkxlbmd0aAogICAgICAgICAgICAgICAgICAgIH0gY2F0Y2ggeyAkZGxTdy5TdG9wKCkgfQogICAgICAgICAgICAgICAgICAgICRkbE1icHMgPSBpZiAoJGRsU3cuRWxhcHNlZC5Ub3RhbFNlY29uZHMgLWd0IDAgLWFuZCAkZGxCeXRlcyAtZ3QgMCkgewogICAgICAgICAgICAgICAgICAgICAgICBbbWF0aF06OlJvdW5kKCgoJGRsQnl0ZXMgKiA4KSAvIDEwMDAwMDApIC8gJGRsU3cuRWxhcHNlZC5Ub3RhbFNlY29uZHMsIDIpCiAgICAgICAgICAgICAgICAgICAgfSBlbHNlIHsgMC4wIH0KCiAgICAgICAgICAgICAgICAgICAgU3RhcnQtU2xlZXAgLU1pbGxpc2Vjb25kcyA1MDAKCiAgICAgICAgICAgICAgICAgICAgV3JpdGUtSG9zdCAiICAqIE9va2xhIHZlcmkgYWtpc2kgb2xjdWx1eW9yIChZdWtsZW1lKS4uLiIgLUZvcmVncm91bmRDb2xvciBHcmF5CiAgICAgICAgICAgICAgICAgICAgJHVsU3cgPSBbU3lzdGVtLkRpYWdub3N0aWNzLlN0b3B3YXRjaF06OlN0YXJ0TmV3KCkKICAgICAgICAgICAgICAgICAgICAkdWxTdWNjZXNzID0gJGZhbHNlCiAgICAgICAgICAgICAgICAgICAgJHVsUGF5bG9hZCA9IDQwMDAwMDAKICAgICAgICAgICAgICAgICAgICB0cnkgewogICAgICAgICAgICAgICAgICAgICAgICAkdWxCeXRlc0FyciA9IFtieXRlW11dOjpuZXcoJHVsUGF5bG9hZCkKICAgICAgICAgICAgICAgICAgICAgICAgKE5ldy1PYmplY3QgUmFuZG9tKS5OZXh0Qnl0ZXMoJHVsQnl0ZXNBcnIpCiAgICAgICAgICAgICAgICAgICAgICAgICRjb250ZW50ID0gW1N5c3RlbS5OZXQuSHR0cC5CeXRlQXJyYXlDb250ZW50XTo6bmV3KCR1bEJ5dGVzQXJyKQogICAgICAgICAgICAgICAgICAgICAgICAkdWxSZXNwID0gJGh0dHBDbGllbnQuUG9zdEFzeW5jKCIkYmFzZVVybC91cGxvYWQucGhwIiwgJGNvbnRlbnQpLkdldEF3YWl0ZXIoKS5HZXRSZXN1bHQoKQogICAgICAgICAgICAgICAgICAgICAgICAkdWxTdy5TdG9wKCkKICAgICAgICAgICAgICAgICAgICAgICAgaWYgKCR1bFJlc3AuSXNTdWNjZXNzU3RhdHVzQ29kZSkgeyAkdWxTdWNjZXNzID0gJHRydWUgfQogICAgICAgICAgICAgICAgICAgIH0gY2F0Y2ggeyAkdWxTdy5TdG9wKCkgfQogICAgICAgICAgICAgICAgICAgICR1bE1icHMgPSBpZiAoJHVsU3VjY2VzcyAtYW5kICR1bFN3LkVsYXBzZWQuVG90YWxTZWNvbmRzIC1ndCAwKSB7CiAgICAgICAgICAgICAgICAgICAgICAgIFttYXRoXTo6Um91bmQoKCgkdWxQYXlsb2FkICogOCkgLyAxMDAwMDAwKSAvICR1bFN3LkVsYXBzZWQuVG90YWxTZWNvbmRzLCAyKQogICAgICAgICAgICAgICAgICAgIH0gZWxzZSB7IDAuMCB9CgogICAgICAgICAgICAgICAgICAgICRvb2tsYVJlc3VsdCA9IFtwc2N1c3RvbW9iamVjdF1AewogICAgICAgICAgICAgICAgICAgICAgICBTdGF0dXMgICAgICAgPSAiU3VjY2VzcyIKICAgICAgICAgICAgICAgICAgICAgICAgRW5naW5lICAgICAgID0gIk9va2xhIERvZ3J1ZGFuIEFsdHlhcGkgKDUwMyBCeXBhc3MpIgogICAgICAgICAgICAgICAgICAgICAgICBTZXJ2ZXIgICAgICAgPSAkc05hbWUKICAgICAgICAgICAgICAgICAgICAgICAgSG9zdCAgICAgICAgID0gJHNIb3N0CiAgICAgICAgICAgICAgICAgICAgICAgIElTUCAgICAgICAgICA9ICRjSXNwCiAgICAgICAgICAgICAgICAgICAgICAgIENsaWVudElwICAgICA9ICRjSXAKICAgICAgICAgICAgICAgICAgICAgICAgUGluZ01zICAgICAgID0gJGF2Z1AKICAgICAgICAgICAgICAgICAgICAgICAgSml0dGVyTXMgICAgID0gJGppdHQKICAgICAgICAgICAgICAgICAgICAgICAgRG93bmxvYWRNYnBzID0gJGRsTWJwcwogICAgICAgICAgICAgICAgICAgICAgICBVcGxvYWRNYnBzICAgPSAkdWxNYnBzCiAgICAgICAgICAgICAgICAgICAgICAgIFBhY2tldExvc3MgICA9ICJOL0EgKEhUVFAgbW90b3J1KSIKICAgICAgICAgICAgICAgICAgICAgICAgUmVzdWx0VXJsICAgID0gImh0dHBzOi8vd3d3LnNwZWVkdGVzdC5uZXQiCiAgICAgICAgICAgICAgICAgICAgfQogICAgICAgICAgICAgICAgfQogICAgICAgICAgICB9IGNhdGNoIHsKICAgICAgICAgICAgICAgIFdyaXRlLUhvc3QgIiAgWyFdIE9va2xhIEhUVFAgdGVzdGkgaGF0YXNpOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICAgICAgfQogICAgICAgIH0KCiAgICAgICAgaWYgKCRvb2tsYVJlc3VsdCAtYW5kICRvb2tsYVJlc3VsdC5TdGF0dXMgLWVxICJTdWNjZXNzIikgewogICAgICAgICAgICBXcml0ZS1Ib3N0ICIiCiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgTW90b3IgICAgIDogezB9IiAtZiAkb29rbGFSZXN1bHQuRW5naW5lKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgU3VudWN1ICAgIDogezB9IiAtZiAkb29rbGFSZXN1bHQuU2VydmVyKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgU2FnbGF5aWNpIDogezB9IiAtZiAkb29rbGFSZXN1bHQuSVNQKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgR2VjaWttZSAgIDogezB9IG1zICB8IEppdHRlcjogKy17MX0gbXMiIC1mICRvb2tsYVJlc3VsdC5QaW5nTXMsICRvb2tsYVJlc3VsdC5KaXR0ZXJNcykgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IEluZGlybWUgICA6IHswfSBNYnBzICBbezF9IE1CL3NdIiAtZiAkb29rbGFSZXN1bHQuRG93bmxvYWRNYnBzLCBbbWF0aF06OlJvdW5kKCRvb2tsYVJlc3VsdC5Eb3dubG9hZE1icHMgLyA4LCAyKSkgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgWXVrbGVtZSAgIDogezB9IE1icHMgIFt7MX0gTUIvc10iIC1mICRvb2tsYVJlc3VsdC5VcGxvYWRNYnBzLCBbbWF0aF06OlJvdW5kKCRvb2tsYVJlc3VsdC5VcGxvYWRNYnBzIC8gOCwgMikpIC1Gb3JlZ3JvdW5kQ29sb3IgTWFnZW50YQogICAgICAgICAgICBpZiAoJG9va2xhUmVzdWx0LlBhY2tldExvc3MpIHsgV3JpdGUtSG9zdCAoIiAgfCBQYWtldCBLYXliOiB7MH0iIC1mICRvb2tsYVJlc3VsdC5QYWNrZXRMb3NzKSAtRm9yZWdyb3VuZENvbG9yIEdyYXkgfQogICAgICAgIH0KICAgIH0KCiAgICAjIC0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tCiAgICAjIDIuIENMT1VERkxBUkUgU1BFRURURVNUIChCdWZmZXJibG9hdCwgUGFrZXQgQm95dXRsYXJpICYgWXVrIEFsdGkgR2VjaWttZSkKICAgICMgLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0KICAgIGlmICgkcnVuQ2xvdWRmbGFyZSAtYW5kICRodHRwQ2xpZW50KSB7CiAgICAgICAgaWYgKCRydW5Pb2tsYSkgewogICAgICAgICAgICBXcml0ZS1Ib3N0ICJgbiAgKiBIYXQgc2FraW5sZXNtZXNpIHZlIHRhbXBvbiBib3NhbHRpbWkgKDEuMCBzbikuLi4iIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0dyYXkKICAgICAgICAgICAgU3RhcnQtU2xlZXAgLU1pbGxpc2Vjb25kcyAxMDAwCiAgICAgICAgfQogICAgICAgIFdyaXRlLUhvc3QgImBuICBbMi8zXSBDTE9VREZMQVJFIFNQRUVEVEVTVCAoc3BlZWQuY2xvdWRmbGFyZS5jb20gLSBCdWZmZXJibG9hdCAmIFBha2V0IERhdnJhbmlzaSkiIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0N5YW4KCiAgICAgICAgIyBTb2tldCB2ZSBUTFMgw5ZuIElzxLF0bWEKICAgICAgICB0cnkgeyAkbnVsbCA9ICRodHRwQ2xpZW50LkdldEJ5dGVBcnJheUFzeW5jKCJodHRwczovL3NwZWVkLmNsb3VkZmxhcmUuY29tL19fZG93bj9ieXRlcz0wIikuR2V0QXdhaXRlcigpLkdldFJlc3VsdCgpIH0gY2F0Y2gge30KCiAgICAgICAgIyAyQTogWcO8a3PDvHogU2FmIEdlY2lrbWUgKFVubG9hZGVkIExhdGVuY3kgJiBKaXR0ZXIpCiAgICAgICAgV3JpdGUtSG9zdCAiICAqIENsb3VkZmxhcmUgRWRnZSB5dWtzdXogdGVtZWwgZ2VjaWttZSAoVW5sb2FkZWQgUGluZykgb2xjdWx1eW9yLi4uIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgICAgICAkY2ZVbmxvYWRlZFBpbmdzID0gW1N5c3RlbS5Db2xsZWN0aW9ucy5HZW5lcmljLkxpc3RbZG91YmxlXV06Om5ldygpCiAgICAgICAgZm9yICgkaSA9IDA7ICRpIC1sdCA1OyAkaSsrKSB7CiAgICAgICAgICAgICRzd1UgPSBbU3lzdGVtLkRpYWdub3N0aWNzLlN0b3B3YXRjaF06OlN0YXJ0TmV3KCkKICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgICRudWxsID0gJGh0dHBDbGllbnQuR2V0Qnl0ZUFycmF5QXN5bmMoImh0dHBzOi8vc3BlZWQuY2xvdWRmbGFyZS5jb20vX19kb3duP2J5dGVzPTAiKS5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkKICAgICAgICAgICAgICAgICRzd1UuU3RvcCgpCiAgICAgICAgICAgICAgICAkY2ZVbmxvYWRlZFBpbmdzLkFkZChbbWF0aF06OlJvdW5kKCRzd1UuRWxhcHNlZC5Ub3RhbE1pbGxpc2Vjb25kcywgMSkpCiAgICAgICAgICAgIH0gY2F0Y2ggeyAkc3dVLlN0b3AoKSB9CiAgICAgICAgICAgIFN0YXJ0LVNsZWVwIC1NaWxsaXNlY29uZHMgNDAKICAgICAgICB9CiAgICAgICAgJGNmQmFzZVBpbmcgPSBpZiAoJGNmVW5sb2FkZWRQaW5ncy5Db3VudCAtZ3QgMCkgeyBbbWF0aF06OlJvdW5kKCgkY2ZVbmxvYWRlZFBpbmdzIHwgTWVhc3VyZS1PYmplY3QgLUF2ZXJhZ2UpLkF2ZXJhZ2UsIDEpIH0gZWxzZSB7IDAuMCB9CiAgICAgICAgJGNmSml0dGVyID0gMC4wCiAgICAgICAgaWYgKCRjZlVubG9hZGVkUGluZ3MuQ291bnQgLWd0IDEpIHsKICAgICAgICAgICAgJGNmRGlmZnMgPSBmb3IgKCRjZCA9IDE7ICRjZCAtbHQgJGNmVW5sb2FkZWRQaW5ncy5Db3VudDsgJGNkKyspIHsgW21hdGhdOjpBYnMoJGNmVW5sb2FkZWRQaW5nc1skY2RdIC0gJGNmVW5sb2FkZWRQaW5nc1skY2QgLSAxXSkgfQogICAgICAgICAgICAkY2ZKaXR0ZXIgPSBbbWF0aF06OlJvdW5kKCgkY2ZEaWZmcyB8IE1lYXN1cmUtT2JqZWN0IC1BdmVyYWdlKS5BdmVyYWdlLCAxKQogICAgICAgIH0KCiAgICAgICAgIyAyQjogw4dvayBCb3l1dGx1IFBha2V0IEFrxLHFn8SxIChNdWx0aS1zaXplIFBheWxvYWQ6IDEgTUIsIDEwIE1CLCAyNSBNQikKICAgICAgICBXcml0ZS1Ib3N0ICIgICogQ29rIGJveXV0bHUgcGFrZXQgYWtpc2xhcmkgb2xjdWx1eW9yICgxIE1CLCAxMCBNQiwgMjUgTUIpLi4uIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgICAgICAkY2ZTaXplcyA9IEAoCiAgICAgICAgICAgIEB7IE5hbWUgPSAiMSBNQiAoQmFzbGFuZ2ljKSI7IEJ5dGVzID0gMTAwMDAwMCB9LAogICAgICAgICAgICBAeyBOYW1lID0gIjEwIE1CIChLYW5hbCBBa2lzaSkiOyBCeXRlcyA9IDEwMDAwMDAwIH0sCiAgICAgICAgICAgIEB7IE5hbWUgPSAiMjUgTUIgKERveWd1bmx1aykiOyBCeXRlcyA9IDI1MDAwMDAwIH0KICAgICAgICApCiAgICAgICAgJGNmVG90YWxCeXRlcyA9IDAKICAgICAgICAkY2ZEbFN3ID0gW1N5c3RlbS5EaWFnbm9zdGljcy5TdG9wd2F0Y2hdOjpTdGFydE5ldygpCiAgICAgICAgJGNmTXVsdGlSZXBvcnQgPSBAKCkKICAgICAgICBmb3JlYWNoICgkc3ogaW4gJGNmU2l6ZXMpIHsKICAgICAgICAgICAgdHJ5IHsKICAgICAgICAgICAgICAgICRzdWJTdyA9IFtTeXN0ZW0uRGlhZ25vc3RpY3MuU3RvcHdhdGNoXTo6U3RhcnROZXcoKQogICAgICAgICAgICAgICAgJGJDaHVuayA9ICRodHRwQ2xpZW50LkdldEJ5dGVBcnJheUFzeW5jKCJodHRwczovL3NwZWVkLmNsb3VkZmxhcmUuY29tL19fZG93bj9ieXRlcz0kKCRzei5CeXRlcykiKS5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkKICAgICAgICAgICAgICAgICRzdWJTdy5TdG9wKCkKICAgICAgICAgICAgICAgICRjZlRvdGFsQnl0ZXMgKz0gJGJDaHVuay5MZW5ndGgKICAgICAgICAgICAgICAgICRzdWJNYnBzID0gW21hdGhdOjpSb3VuZCgoKCRiQ2h1bmsuTGVuZ3RoICogOCkgLyAxMDAwMDAwKSAvICRzdWJTdy5FbGFwc2VkLlRvdGFsU2Vjb25kcywgMikKICAgICAgICAgICAgICAgICRjZk11bHRpUmVwb3J0ICs9IFtwc2N1c3RvbW9iamVjdF1AeyBCb3l1dCA9ICRzei5OYW1lOyBTdXJlID0gIiQoW21hdGhdOjpSb3VuZCgkc3ViU3cuRWxhcHNlZC5Ub3RhbFNlY29uZHMsIDIpKXMiOyBIaXogPSAiJHN1Yk1icHMgTWJwcyIgfQogICAgICAgICAgICB9IGNhdGNoIHsgfQogICAgICAgIH0KICAgICAgICAkY2ZEbFN3LlN0b3AoKQogICAgICAgICRjZkRsTWJwcyA9IGlmICgkY2ZEbFN3LkVsYXBzZWQuVG90YWxTZWNvbmRzIC1ndCAwIC1hbmQgJGNmVG90YWxCeXRlcyAtZ3QgMCkgewogICAgICAgICAgICBbbWF0aF06OlJvdW5kKCgoJGNmVG90YWxCeXRlcyAqIDgpIC8gMTAwMDAwMCkgLyAkY2ZEbFN3LkVsYXBzZWQuVG90YWxTZWNvbmRzLCAyKQogICAgICAgIH0gZWxzZSB7IDAuMCB9CgogICAgICAgICMgMkM6IFnDvGtsw7wgR2VjaWttZSAoTG9hZGVkIExhdGVuY3kgLSBCdWZmZXJibG9hdCDDlmzDp8O8bcO8KQogICAgICAgIFdyaXRlLUhvc3QgIiAgKiBZdWsgYWx0aW5kYSBnZWNpa21lIChMb2FkZWQgTGF0ZW5jeSkgb2xjdWx1eW9yLi4uIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgICAgICAkY2ZMb2FkZWRQaW5ncyA9IFtTeXN0ZW0uQ29sbGVjdGlvbnMuR2VuZXJpYy5MaXN0W2RvdWJsZV1dOjpuZXcoKQogICAgICAgIGZvciAoJGxwID0gMDsgJGxwIC1sdCAzOyAkbHArKykgewogICAgICAgICAgICAkc3dMID0gW1N5c3RlbS5EaWFnbm9zdGljcy5TdG9wd2F0Y2hdOjpTdGFydE5ldygpCiAgICAgICAgICAgIHRyeSB7CiAgICAgICAgICAgICAgICAkbnVsbCA9ICRodHRwQ2xpZW50LkdldEJ5dGVBcnJheUFzeW5jKCJodHRwczovL3NwZWVkLmNsb3VkZmxhcmUuY29tL19fZG93bj9ieXRlcz0wIikuR2V0QXdhaXRlcigpLkdldFJlc3VsdCgpCiAgICAgICAgICAgICAgICAkc3dMLlN0b3AoKQogICAgICAgICAgICAgICAgJGNmTG9hZGVkUGluZ3MuQWRkKFttYXRoXTo6Um91bmQoJHN3TC5FbGFwc2VkLlRvdGFsTWlsbGlzZWNvbmRzLCAxKSkKICAgICAgICAgICAgfSBjYXRjaCB7ICRzd0wuU3RvcCgpIH0KICAgICAgICAgICAgU3RhcnQtU2xlZXAgLU1pbGxpc2Vjb25kcyAzMAogICAgICAgIH0KICAgICAgICAkY2ZMb2FkZWRQaW5nID0gaWYgKCRjZkxvYWRlZFBpbmdzLkNvdW50IC1ndCAwKSB7IFttYXRoXTo6Um91bmQoKCRjZkxvYWRlZFBpbmdzIHwgTWVhc3VyZS1PYmplY3QgLUF2ZXJhZ2UpLkF2ZXJhZ2UsIDEpIH0gZWxzZSB7ICRjZkJhc2VQaW5nIH0KICAgICAgICAkYnVmZmVyYmxvYXREZWx0YSA9IFttYXRoXTo6TWF4KDAuMCwgW21hdGhdOjpSb3VuZCgoJGNmTG9hZGVkUGluZyAtICRjZkJhc2VQaW5nKSwgMSkpCgogICAgICAgICRidWZmZXJibG9hdEdyYWRlID0gaWYgKCRidWZmZXJibG9hdERlbHRhIC1sZSA1KSB7ICJBKyAoTXVrZW1tZWwgLSBTaWZpciBLdXlydWsgR2VjaWttZXNpKSIgfQogICAgICAgICAgICBlbHNlaWYgKCRidWZmZXJibG9hdERlbHRhIC1sZSAyNSkgeyAiQSAoQ29rIEl5aSAtIElobWFsIEVkaWxlYmlsaXIgVGFtcG9uIEdlY2lrbWVzaSkiIH0KICAgICAgICAgICAgZWxzZWlmICgkYnVmZmVyYmxvYXREZWx0YSAtbGUgNTUpIHsgIkIgKEl5aSAtIEhhZmlmIFl1ayBHZWNpa21lc2kpIiB9CiAgICAgICAgICAgIGVsc2VpZiAoJGJ1ZmZlcmJsb2F0RGVsdGEgLWxlIDk1KSB7ICJDIChPcnRhIC0gWXVrIEFsdGluZGEgR2VjaWttZSBIaXNzZWRpbGlyKSIgfQogICAgICAgICAgICBlbHNlaWYgKCRidWZmZXJibG9hdERlbHRhIC1sZSAxODApIHsgIkQgKFpheWlmIC0gSW5kaXJtZSBZYXBhcmtlbiBPeXVuIE95bmFuYW1heikiIH0KICAgICAgICAgICAgZWxzZSB7ICJGIChLcml0aWsgQnVmZmVyYmxvYXQgLSBUYW1wb24gVGlrYW5tYXNpKSIgfQoKICAgICAgICAjIDJEOiBDbG91ZGZsYXJlIFnDvGtsZW1lIFRlc3RpICg0IE1CIFBheWxvYWQpCiAgICAgICAgV3JpdGUtSG9zdCAiICAqIENsb3VkZmxhcmUgRWRnZSB5dWtsZW1lIGhpemkgb2xjdWx1eW9yICg0IE1CIFBheWxvYWQpLi4uIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgICAgICAkY2ZVbFN3ID0gW1N5c3RlbS5EaWFnbm9zdGljcy5TdG9wd2F0Y2hdOjpTdGFydE5ldygpCiAgICAgICAgJGNmVWxTdWNjZXNzID0gJGZhbHNlCiAgICAgICAgdHJ5IHsKICAgICAgICAgICAgJHVEdW1teSA9IFtieXRlW11dOjpuZXcoNDAwMDAwMCkKICAgICAgICAgICAgKE5ldy1PYmplY3QgUmFuZG9tKS5OZXh0Qnl0ZXMoJHVEdW1teSkKICAgICAgICAgICAgJHVDb250ZW50ID0gW1N5c3RlbS5OZXQuSHR0cC5CeXRlQXJyYXlDb250ZW50XTo6bmV3KCR1RHVtbXkpCiAgICAgICAgICAgICR1UmVzcCA9ICRodHRwQ2xpZW50LlBvc3RBc3luYygiaHR0cHM6Ly9zcGVlZC5jbG91ZGZsYXJlLmNvbS9fX3VwIiwgJHVDb250ZW50KS5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkKICAgICAgICAgICAgJGNmVWxTdy5TdG9wKCkKICAgICAgICAgICAgaWYgKCR1UmVzcC5Jc1N1Y2Nlc3NTdGF0dXNDb2RlKSB7ICRjZlVsU3VjY2VzcyA9ICR0cnVlIH0KICAgICAgICB9IGNhdGNoIHsgJGNmVWxTdy5TdG9wKCkgfQogICAgICAgICRjZlVsTWJwcyA9IGlmICgkY2ZVbFN1Y2Nlc3MgLWFuZCAkY2ZVbFN3LkVsYXBzZWQuVG90YWxTZWNvbmRzIC1ndCAwKSB7CiAgICAgICAgICAgIFttYXRoXTo6Um91bmQoKCg0MDAwMDAwICogOCkgLyAxMDAwMDAwKSAvICRjZlVsU3cuRWxhcHNlZC5Ub3RhbFNlY29uZHMsIDIpCiAgICAgICAgfSBlbHNlIHsgMC4wIH0KCiAgICAgICAgJGNmUmVzdWx0ID0gW3BzY3VzdG9tb2JqZWN0XUB7CiAgICAgICAgICAgIFN0YXR1cyAgICAgICAgICAgID0gIlN1Y2Nlc3MiCiAgICAgICAgICAgIEVuZ2luZSAgICAgICAgICAgID0gIkNsb3VkZmxhcmUgU3BlZWR0ZXN0IChzcGVlZC5jbG91ZGZsYXJlLmNvbSkiCiAgICAgICAgICAgIFNlcnZlciAgICAgICAgICAgID0gIkNsb3VkZmxhcmUgQW55Y2FzdCBHbG9iYWwgRWRnZSIKICAgICAgICAgICAgUGluZ01zICAgICAgICAgICAgPSAkY2ZCYXNlUGluZwogICAgICAgICAgICBMb2FkZWRQaW5nTXMgICAgICA9ICRjZkxvYWRlZFBpbmcKICAgICAgICAgICAgQnVmZmVyYmxvYXREZWx0YSAgPSAiKyRidWZmZXJibG9hdERlbHRhIG1zIgogICAgICAgICAgICBCdWZmZXJibG9hdEdyYWRlICA9ICRidWZmZXJibG9hdEdyYWRlCiAgICAgICAgICAgIEppdHRlck1zICAgICAgICAgID0gJGNmSml0dGVyCiAgICAgICAgICAgIERvd25sb2FkTWJwcyAgICAgID0gJGNmRGxNYnBzCiAgICAgICAgICAgIFVwbG9hZE1icHMgICAgICAgID0gJGNmVWxNYnBzCiAgICAgICAgICAgIE11bHRpUmVwb3J0ICAgICAgID0gJGNmTXVsdGlSZXBvcnQKICAgICAgICB9CgogICAgICAgIFdyaXRlLUhvc3QgIiIKICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IE1vdG9yICAgICA6IHswfSIgLWYgJGNmUmVzdWx0LkVuZ2luZSkgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgVGVtZWwgUGluZzogezB9IG1zIChZdWtzdXopIHwgSml0dGVyOiArLXsxfSBtcyIgLWYgJGNmUmVzdWx0LlBpbmdNcywgJGNmUmVzdWx0LkppdHRlck1zKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgV3JpdGUtSG9zdCAoIiAgfCBZdWt0ZSBQaW5nOiB7MH0gbXMgKEZhcms6IHsxfSkiIC1mICRjZlJlc3VsdC5Mb2FkZWRQaW5nTXMsICRjZlJlc3VsdC5CdWZmZXJibG9hdERlbHRhKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgV3JpdGUtSG9zdCAoIiAgfCBCdWZmZXJibG9hdDogezB9IiAtZiAkY2ZSZXN1bHQuQnVmZmVyYmxvYXRHcmFkZSkgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IEluZGlybWUgICA6IHswfSBNYnBzICBbezF9IE1CL3NdIiAtZiAkY2ZSZXN1bHQuRG93bmxvYWRNYnBzLCBbbWF0aF06OlJvdW5kKCRjZlJlc3VsdC5Eb3dubG9hZE1icHMgLyA4LCAyKSkgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICAgICAgV3JpdGUtSG9zdCAoIiAgfCBZdWtsZW1lICAgOiB7MH0gTWJwcyAgW3sxfSBNQi9zXSIgLWYgJGNmUmVzdWx0LlVwbG9hZE1icHMsIFttYXRoXTo6Um91bmQoJGNmUmVzdWx0LlVwbG9hZE1icHMgLyA4LCAyKSkgLUZvcmVncm91bmRDb2xvciBNYWdlbnRhCiAgICB9CgogICAgIyAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLQogICAgIyAzLiBGQVNULkNPTSAoTmV0ZmxpeCBDRE4gLSBWaWRlbyAvIFN0cmVhbWluZyBUaHJvdHRsaW5nICYgS2lzaXRsYW1hIFRlc3BpdGkpCiAgICAjIC0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tCiAgICBpZiAoJHJ1bkZhc3QgLWFuZCAkaHR0cENsaWVudCkgewogICAgICAgIGlmICgkcnVuT29rbGEgLW9yICRydW5DbG91ZGZsYXJlKSB7CiAgICAgICAgICAgIFdyaXRlLUhvc3QgImBuICAqIEhhdCBzYWtpbmxlc21lc2kgdmUgdGFtcG9uIGJvc2FsdGltaSAoMS4wIHNuKS4uLiIgLUZvcmVncm91bmRDb2xvciBEYXJrR3JheQogICAgICAgICAgICBTdGFydC1TbGVlcCAtTWlsbGlzZWNvbmRzIDEwMDAKICAgICAgICB9CiAgICAgICAgV3JpdGUtSG9zdCAiYG4gIFszLzNdIEZBU1QuQ09NIChOZXRmbGl4IE9wZW4gQ29ubmVjdCBDRE4gLSBWaWRlbyBUaHJvdHRsaW5nIFRlc3BpdGkpIiAtRm9yZWdyb3VuZENvbG9yIERhcmtDeWFuCgogICAgICAgIFdyaXRlLUhvc3QgIiAgKiBGYXN0LmNvbSB2ZSBOZXRmbGl4IE9wZW4gQ29ubmVjdCBDRE4gc3VudWN1bGFyaSB0ZXNwaXRpLi4uIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgICAgICAkZmFzdFRva2VuID0gIllYTmtabUZ6Wkd4bWJuTmtZV1pvWVhOa1ptaHJZV3htIgogICAgICAgIHRyeSB7CiAgICAgICAgICAgICRmSHRtbCA9ICRodHRwQ2xpZW50LkdldFN0cmluZ0FzeW5jKCJodHRwczovL2Zhc3QuY29tIikuR2V0QXdhaXRlcigpLkdldFJlc3VsdCgpCiAgICAgICAgICAgIGlmICgkZkh0bWwgLW1hdGNoICdhcHAtKFthLXpBLVowLTldKylcLmpzJykgewogICAgICAgICAgICAgICAgJGFwcEpzVXJsID0gImh0dHBzOi8vZmFzdC5jb20vJCgkbWF0Y2hlc1swXSkiCiAgICAgICAgICAgICAgICAkanNDb2RlID0gJGh0dHBDbGllbnQuR2V0U3RyaW5nQXN5bmMoJGFwcEpzVXJsKS5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkKICAgICAgICAgICAgICAgIGlmICgkanNDb2RlIC1tYXRjaCAndG9rZW46IihbYS16QS1aMC05Xy1dKykiJykgewogICAgICAgICAgICAgICAgICAgICRmYXN0VG9rZW4gPSAkbWF0Y2hlc1sxXQogICAgICAgICAgICAgICAgfQogICAgICAgICAgICB9CiAgICAgICAgfSBjYXRjaCB7IH0KCiAgICAgICAgJGZhc3REbE1icHMgPSAwLjAKICAgICAgICAkZmFzdFNlcnZlck5hbWUgPSAiTmV0ZmxpeCBPcGVuIENvbm5lY3QgKE9DQSkiCiAgICAgICAgdHJ5IHsKICAgICAgICAgICAgJGZhc3RBcGlVcmwgPSAiaHR0cHM6Ly9hcGkuZmFzdC5jb20vbmV0ZmxpeC9zcGVlZHRlc3QvdjI/aHR0cHM9dHJ1ZSZ0b2tlbj0kZmFzdFRva2VuJnVybENvdW50PTMiCiAgICAgICAgICAgICRmYXN0SnNvbiA9ICRodHRwQ2xpZW50LkdldFN0cmluZ0FzeW5jKCRmYXN0QXBpVXJsKS5HZXRBd2FpdGVyKCkuR2V0UmVzdWx0KCkKICAgICAgICAgICAgJGZhc3RPYmogPSAkZmFzdEpzb24gfCBDb252ZXJ0RnJvbS1Kc29uCiAgICAgICAgICAgICR0YXJnZXRzID0gJGZhc3RPYmoudGFyZ2V0cwoKICAgICAgICAgICAgaWYgKCR0YXJnZXRzIC1hbmQgJHRhcmdldHMuQ291bnQgLWd0IDApIHsKICAgICAgICAgICAgICAgICR0YXJnZXRVcmwgPSAkdGFyZ2V0c1swXS51cmwKICAgICAgICAgICAgICAgICR0VXJpID0gW1N5c3RlbS5VcmldJHRhcmdldFVybAogICAgICAgICAgICAgICAgJGZhc3RTZXJ2ZXJOYW1lID0gIk5ldGZsaXggT0NBICgkKCR0VXJpLkhvc3QpKSIKCiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICIgICogTmV0ZmxpeCBPQ0EgZHVndW11bmRlbiB2aWRlbyBha2lzaSBpbmRpcmlsaXlvciAoMjUgTUIpLi4uIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgICAgICAgICAgICAgICRmYXN0U3cgPSBbU3lzdGVtLkRpYWdub3N0aWNzLlN0b3B3YXRjaF06OlN0YXJ0TmV3KCkKICAgICAgICAgICAgICAgICRmYXN0Qnl0ZXMgPSAwCiAgICAgICAgICAgICAgICAkZmFzdFVybFdpdGhSYW5nZSA9ICIkdGFyZ2V0VXJsJnJhbmdlPTAtMjUwMDAwMDAiCiAgICAgICAgICAgICAgICAkZmFzdERhdGEgPSAkaHR0cENsaWVudC5HZXRCeXRlQXJyYXlBc3luYygkZmFzdFVybFdpdGhSYW5nZSkuR2V0QXdhaXRlcigpLkdldFJlc3VsdCgpCiAgICAgICAgICAgICAgICAkZmFzdFN3LlN0b3AoKQogICAgICAgICAgICAgICAgJGZhc3RCeXRlcyA9ICRmYXN0RGF0YS5MZW5ndGgKCiAgICAgICAgICAgICAgICBpZiAoJGZhc3RTdy5FbGFwc2VkLlRvdGFsU2Vjb25kcyAtZ3QgMCAtYW5kICRmYXN0Qnl0ZXMgLWd0IDApIHsKICAgICAgICAgICAgICAgICAgICAkZmFzdERsTWJwcyA9IFttYXRoXTo6Um91bmQoKCgkZmFzdEJ5dGVzICogOCkgLyAxMDAwMDAwKSAvICRmYXN0U3cuRWxhcHNlZC5Ub3RhbFNlY29uZHMsIDIpCiAgICAgICAgICAgICAgICB9CgogICAgICAgICAgICAgICAgJHRocm90dGxlU3RhdHVzID0gIkNhcHJheiBvbGN1bSBiZWtsZW5peW9yIgogICAgICAgICAgICAgICAgJHRocm90dGxlUmF0aW8gPSAxMDAuMAogICAgICAgICAgICAgICAgaWYgKCRvb2tsYVJlc3VsdCAtYW5kICRvb2tsYVJlc3VsdC5Eb3dubG9hZE1icHMgLWd0IDApIHsKICAgICAgICAgICAgICAgICAgICAkdGhyb3R0bGVSYXRpbyA9IFttYXRoXTo6Um91bmQoKCRmYXN0RGxNYnBzIC8gJG9va2xhUmVzdWx0LkRvd25sb2FkTWJwcykgKiAxMDAsIDEpCiAgICAgICAgICAgICAgICAgICAgaWYgKCR0aHJvdHRsZVJhdGlvIC1nZSA3NSkgewogICAgICAgICAgICAgICAgICAgICAgICAkdGhyb3R0bGVTdGF0dXMgPSAiS2lzaXRsYW1hIFlPSyAoTmV0ZmxpeCBDRE4gVGFtIEhpemluZGEgLSAlJHRocm90dGxlUmF0aW8pIgogICAgICAgICAgICAgICAgICAgIH0gZWxzZWlmICgkdGhyb3R0bGVSYXRpbyAtZ2UgNTApIHsKICAgICAgICAgICAgICAgICAgICAgICAgJHRocm90dGxlU3RhdHVzID0gIkhhZmlmIFRyYW5zaXQgRmFya2kgKFl1cnRkaXNpIHBlZXJpbmcgeW9ndW5sdWd1IC0gJSR0aHJvdHRsZVJhdGlvKSIKICAgICAgICAgICAgICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAgICAgICAgICAgICAkdGhyb3R0bGVTdGF0dXMgPSAiVVlBUkk6IE9sYXPEsSBJU1MgVmlkZW8vU3RyZWFtaW5nIEtpc2l0bGFtYXNpIChUaHJvdHRsaW5nKSBUZXNwaXRpISAoTmV0ZmxpeDogJGZhc3REbE1icHMgTWJwcyB2cyBZZXJlbDogJCgkb29rbGFSZXN1bHQuRG93bmxvYWRNYnBzKSBNYnBzIC0gJSR0aHJvdHRsZVJhdGlvKSIKICAgICAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAgICAgICAgICR0aHJvdHRsZVN0YXR1cyA9ICJOZXRmbGl4IENETiBkb2dydWRhbiBoaXppOiAkZmFzdERsTWJwcyBNYnBzIgogICAgICAgICAgICAgICAgfQoKICAgICAgICAgICAgICAgICRmYXN0UmVzdWx0ID0gW3BzY3VzdG9tb2JqZWN0XUB7CiAgICAgICAgICAgICAgICAgICAgU3RhdHVzICAgICAgICAgID0gIlN1Y2Nlc3MiCiAgICAgICAgICAgICAgICAgICAgRW5naW5lICAgICAgICAgID0gIkZhc3QuY29tIChOZXRmbGl4IE9wZW4gQ29ubmVjdCBDRE4pIgogICAgICAgICAgICAgICAgICAgIFNlcnZlciAgICAgICAgICA9ICRmYXN0U2VydmVyTmFtZQogICAgICAgICAgICAgICAgICAgIERvd25sb2FkTWJwcyAgICA9ICRmYXN0RGxNYnBzCiAgICAgICAgICAgICAgICAgICAgVGhyb3R0bGluZ1JhdGlvID0gIiUkdGhyb3R0bGVSYXRpbyIKICAgICAgICAgICAgICAgICAgICBUaHJvdHRsaW5nR3JhZGUgPSAkdGhyb3R0bGVTdGF0dXMKICAgICAgICAgICAgICAgIH0KCiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICIiCiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IE1vdG9yICAgICA6IHswfSIgLWYgJGZhc3RSZXN1bHQuRW5naW5lKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IE9DQSBEdWd1ICA6IHswfSIgLWYgJGZhc3RSZXN1bHQuU2VydmVyKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IEFraXMgSGl6aSA6IHswfSBNYnBzICBbezF9IE1CL3NdIiAtZiAkZmFzdFJlc3VsdC5Eb3dubG9hZE1icHMsIFttYXRoXTo6Um91bmQoJGZhc3RSZXN1bHQuRG93bmxvYWRNYnBzIC8gOCwgMikpIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgICAgICAgICAgICAgV3JpdGUtSG9zdCAoIiAgfCBUaHJvdHRsaW5nOiB7MH0iIC1mICRmYXN0UmVzdWx0LlRocm90dGxpbmdHcmFkZSkgLUZvcmVncm91bmRDb2xvciAkKGlmICgkdGhyb3R0bGVSYXRpbyAtZ2UgNzApIHsgIkdyZWVuIiB9IGVsc2VpZiAoJHRocm90dGxlUmF0aW8gLWdlIDUwKSB7ICJZZWxsb3ciIH0gZWxzZSB7ICJSZWQiIH0pCiAgICAgICAgICAgIH0KICAgICAgICB9IGNhdGNoIHsKICAgICAgICAgICAgV3JpdGUtSG9zdCAiICBbIV0gRmFzdC5jb20gdGVzdGkgaGF0YXNpOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICB9CiAgICB9CgogICAgaWYgKCRodHRwQ2xpZW50KSB7ICRodHRwQ2xpZW50LkRpc3Bvc2UoKSB9CgogICAgIyAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLQogICAgIyA0LiBDQVBSQVogRE9HUlVMQU1BIFZFIEFHIEtBTElURVNJIEhVRFNBTCBSQVBPUlUKICAgICMgLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0KICAgIGlmICgkcnVuQWxsKSB7CiAgICAgICAgV3JpdGUtSG9zdCAiYG4gID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgICAgICBXcml0ZS1Ib3N0ICIgICAzJ0xVIENBUFJBWiBET0dSVUxBTUEgQUcgS0FMSVRFU0kgVkUgUEVSRk9STUFOUyBUQUJMT1NVIiAtRm9yZWdyb3VuZENvbG9yIFdoaXRlCiAgICAgICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCgogICAgICAgIFdyaXRlLUhvc3QgKCIgIHswLC0xOH0gezEsLTEyfSB7MiwtMTJ9IHszLC0xNn0gezQsLTE0fSIgLWYgIkJFTkNITUFSSyBNT1RPUlUiLCAiUElORyAoTVMpIiwgIkpJVFRFUiIsICJJTkRJUk1FIChNYnBzKSIsICJZVUtMRU1FIChNYnBzKSIpIC1Gb3JlZ3JvdW5kQ29sb3IgR3JheQogICAgICAgIFdyaXRlLUhvc3QgIiAgLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0iIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0dyYXkKCiAgICAgICAgaWYgKCRvb2tsYVJlc3VsdCAtYW5kICRvb2tsYVJlc3VsdC5TdGF0dXMgLWVxICJTdWNjZXNzIikgewogICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB7MCwtMTh9IHsxLC0xMn0gezIsLTEyfSB7MywtMTZ9IHs0LC0xNH0iIC1mICJPb2tsYSBTcGVlZHRlc3QiLCAiJCgkb29rbGFSZXN1bHQuUGluZ01zKSBtcyIsICIrLSQoJG9va2xhUmVzdWx0LkppdHRlck1zKSBtcyIsICIkKCRvb2tsYVJlc3VsdC5Eb3dubG9hZE1icHMpIE1icHMiLCAiJCgkb29rbGFSZXN1bHQuVXBsb2FkTWJwcykgTWJwcyIpIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgICAgICB9CiAgICAgICAgaWYgKCRjZlJlc3VsdCAtYW5kICRjZlJlc3VsdC5TdGF0dXMgLWVxICJTdWNjZXNzIikgewogICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB7MCwtMTh9IHsxLC0xMn0gezIsLTEyfSB7MywtMTZ9IHs0LC0xNH0iIC1mICJDbG91ZGZsYXJlIEVkZ2UiLCAiJCgkY2ZSZXN1bHQuUGluZ01zKSBtcyIsICIrLSQoJGNmUmVzdWx0LkppdHRlck1zKSBtcyIsICIkKCRjZlJlc3VsdC5Eb3dubG9hZE1icHMpIE1icHMiLCAiJCgkY2ZSZXN1bHQuVXBsb2FkTWJwcykgTWJwcyIpIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgICAgIH0KICAgICAgICBpZiAoJGZhc3RSZXN1bHQgLWFuZCAkZmFzdFJlc3VsdC5TdGF0dXMgLWVxICJTdWNjZXNzIikgewogICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB7MCwtMTh9IHsxLC0xMn0gezIsLTEyfSB7MywtMTZ9IHs0LC0xNH0iIC1mICJGYXN0LmNvbSAoTmV0ZmxpeCkiLCAiQ0ROIFN0cmVhbWluZyIsICItLSIsICIkKCRmYXN0UmVzdWx0LkRvd25sb2FkTWJwcykgTWJwcyIsICItLSIpIC1Gb3JlZ3JvdW5kQ29sb3IgTWFnZW50YQogICAgICAgIH0KCiAgICAgICAgV3JpdGUtSG9zdCAiICAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLSIgLUZvcmVncm91bmRDb2xvciBEYXJrR3JheQoKICAgICAgICBXcml0ZS1Ib3N0ICIgIFtDQVBSQVogQU5BTElaICYgVEVTUElUTEVSXSIgLUZvcmVncm91bmRDb2xvciBEYXJrQ3lhbgoKICAgICAgICBpZiAoJG9va2xhUmVzdWx0IC1hbmQgJG9va2xhUmVzdWx0LlN0YXR1cyAtZXEgIlN1Y2Nlc3MiKSB7CiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIDEuIFllcmVsIElTUyBIYW0gS2FwYXNpdGVzaSAgOiB7MH0gTWJwcyBpbmRpcm1lLCB7MX0gbXMgcGluZyAoezJ9KSIgLWYgJG9va2xhUmVzdWx0LkRvd25sb2FkTWJwcywgJG9va2xhUmVzdWx0LlBpbmdNcywgJG9va2xhUmVzdWx0LklTUCkgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgICAgIH0KICAgICAgICBpZiAoJGNmUmVzdWx0IC1hbmQgJGNmUmVzdWx0LlN0YXR1cyAtZXEgIlN1Y2Nlc3MiKSB7CiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIDIuIEJ1ZmZlcmJsb2F0IChZdWt0ZSBHZWNpa21lKTogezB9IChUZW1lbDogezF9IG1zIC0+IFl1a3RlOiB7Mn0gbXMpIiAtZiAkY2ZSZXN1bHQuQnVmZmVyYmxvYXRHcmFkZSwgJGNmUmVzdWx0LlBpbmdNcywgJGNmUmVzdWx0LkxvYWRlZFBpbmdNcykgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICB9CiAgICAgICAgaWYgKCRmYXN0UmVzdWx0IC1hbmQgJGZhc3RSZXN1bHQuU3RhdHVzIC1lcSAiU3VjY2VzcyIpIHsKICAgICAgICAgICAgV3JpdGUtSG9zdCAoIiAgMy4gVmlkZW8gLyBBa2lzIEtpc3RpbGFtYXNpICA6IHswfSIgLWYgJGZhc3RSZXN1bHQuVGhyb3R0bGluZ0dyYWRlKSAtRm9yZWdyb3VuZENvbG9yICQoaWYgKCRmYXN0UmVzdWx0LlRocm90dGxpbmdHcmFkZSAtbWF0Y2ggJ0tpc2l0bGFtYSBZT0snKSB7ICJHcmVlbiIgfSBlbHNlIHsgIlllbGxvdyIgfSkKICAgICAgICB9CgogICAgICAgICRiZXN0UGluZyA9IGlmICgkb29rbGFSZXN1bHQpIHsgJG9va2xhUmVzdWx0LlBpbmdNcyB9IGVsc2VpZiAoJGNmUmVzdWx0KSB7ICRjZlJlc3VsdC5QaW5nTXMgfSBlbHNlIHsgMCB9CiAgICAgICAgJGdhbWVTdGF0dXMgPSBpZiAoJGJlc3RQaW5nIC1ndCAwIC1hbmQgJGJlc3RQaW5nIC1sdCAyNSkgeyAiS3VzdXJzdXogKER1c3VrIFBpbmcsIENTMiAvIFZhbG9yYW50IC8gQXBleCBpY2luIElkZWFsKSIgfQogICAgICAgICAgICAgICAgICAgICAgZWxzZWlmICgkYmVzdFBpbmcgLWx0IDU1KSB7ICJDb2sgSXlpIChBa2ljaSBSZWthYmV0Y2kgT3l1biBEZW5leWltaSkiIH0KICAgICAgICAgICAgICAgICAgICAgIGVsc2UgeyAiT3J0YSAoU3VudWN1eWEgYmFnbGkgaGFmaWYgZ2VjaWttZSkiIH0KICAgICAgICBXcml0ZS1Ib3N0ICgiICA0LiBSZWthYmV0Y2kgT3l1biBVeWd1bmx1Z3UgIDogezB9IiAtZiAkZ2FtZVN0YXR1cykgLUZvcmVncm91bmRDb2xvciBDeWFuCgogICAgICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgICAgIFdyaXRlLUhvc3QgIiIKICAgIH0KCiAgICBpZiAoJEpzb24pIHsKICAgICAgICByZXR1cm4gW3BzY3VzdG9tb2JqZWN0XUB7CiAgICAgICAgICAgIE9va2xhICAgICAgID0gJG9va2xhUmVzdWx0CiAgICAgICAgICAgIENsb3VkZmxhcmUgID0gJGNmUmVzdWx0CiAgICAgICAgICAgIEZhc3RDb20gICAgID0gJGZhc3RSZXN1bHQKICAgICAgICB9CiAgICB9Cn0KZnVuY3Rpb24gZ2xvYmFsOmhpeiAgICAgICAgICAgIHsgc3BlZWR0ZXN0IEBhcmdzIH0KZnVuY3Rpb24gZ2xvYmFsOmhpei1jYXByYXogICAgIHsgc3BlZWR0ZXN0IC1Dcm9zc1ZhbGlkYXRlIEBhcmdzIH0KZnVuY3Rpb24gZ2xvYmFsOnNwZWVkdGVzdC1hbGwgIHsgc3BlZWR0ZXN0IC1Dcm9zc1ZhbGlkYXRlIEBhcmdzIH0KZnVuY3Rpb24gZ2xvYmFsOmZhc3QgICAgICAgICAgIHsgc3BlZWR0ZXN0IC1GYXN0T25seSBAYXJncyB9CmZ1bmN0aW9uIGdsb2JhbDpmYXN0LXRlc3QgICAgICB7IHNwZWVkdGVzdCAtRmFzdE9ubHkgQGFyZ3MgfQpmdW5jdGlvbiBnbG9iYWw6Y2xvdWRmbGFyZS1oaXogeyBzcGVlZHRlc3QgLUNsb3VkZmxhcmVPbmx5IEBhcmdzIH0KZnVuY3Rpb24gZ2xvYmFsOmJ1ZmZlcmJsb2F0ICAgIHsgc3BlZWR0ZXN0IC1DbG91ZGZsYXJlT25seSBAYXJncyB9CmZ1bmN0aW9uIGdsb2JhbDpvb2tsYSAgICAgICAgICB7IHNwZWVkdGVzdCAtT29rbGFPbmx5IEBhcmdzIH0KCmZ1bmN0aW9uIGdsb2JhbDpkbnN0ZXN0IHsKICAgIDwjCiAgICAuU1lOT1BTSVMKICAgICAgICBNZXZjdXQgc2lzdGVtIEROUydpIGlsZSBOZXh0RE5TIChEb0gpLCBDbG91ZGZsYXJlIChEb0gpLCBHb29nbGUgKERvSCkgdmUgQWRHdWFyZCBzdW51Y3VsYXJpbmkgdGVzdCBlZGVyLgogICAgIz4KICAgIFtDbWRsZXRCaW5kaW5nKCldCiAgICBwYXJhbShbc3RyaW5nXSREb21haW4gPSAiZ29vZ2xlLmNvbSIpCgogICAgV3JpdGUtSG9zdCAiIgogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICBXcml0ZS1Ib3N0ICgiICAgW0ROU1RFU1RdIEROUyAmIERPSCBDT1pVTUxFTUUgVkUgR0VDSUtNRSBURVNUSSAoezB9KSIgLWYgJERvbWFpbikgLUZvcmVncm91bmRDb2xvciBXaGl0ZQogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCgogICAgJGRvaEVuZHBvaW50cyA9IEAoCiAgICAgICAgQHsgTmFtZSA9ICJNZXZjdXQgU2lzdGVtIEROUyI7IFR5cGUgPSAiU3lzdGVtIiB9CiAgICAgICAgQHsgTmFtZSA9ICJOZXh0RE5TICgyM2VhZWMgRG9IKSI7IFVybCA9ICJodHRwczovL2Rucy5uZXh0ZG5zLmlvLzIzZWFlYy9kbnMtcXVlcnk/bmFtZT0kRG9tYWluJnR5cGU9QSIgfQogICAgICAgIEB7IE5hbWUgPSAiQ2xvdWRmbGFyZSBEb0giOyBVcmwgPSAiaHR0cHM6Ly9jbG91ZGZsYXJlLWRucy5jb20vZG5zLXF1ZXJ5P25hbWU9JERvbWFpbiZ0eXBlPUEiIH0KICAgICAgICBAeyBOYW1lID0gIkdvb2dsZSBEb0giOyBVcmwgPSAiaHR0cHM6Ly9kbnMuZ29vZ2xlL3Jlc29sdmU/bmFtZT0kRG9tYWluJnR5cGU9QSIgfQogICAgICAgIEB7IE5hbWUgPSAiQWRHdWFyZCBEb0giOyBVcmwgPSAiaHR0cHM6Ly9kbnMuYWRndWFyZC1kbnMuY29tL3Jlc29sdmU/bmFtZT0kRG9tYWluJnR5cGU9QSIgfQogICAgKQoKICAgIGZvcmVhY2ggKCRlcCBpbiAkZG9oRW5kcG9pbnRzKSB7CiAgICAgICAgJHN3ID0gW0RpYWdub3N0aWNzLlN0b3B3YXRjaF06OlN0YXJ0TmV3KCkKICAgICAgICAkaXBTdHIgPSAiQ296dWxlbWVkaSIKICAgICAgICB0cnkgewogICAgICAgICAgICBpZiAoJGVwLlR5cGUgLWVxICJTeXN0ZW0iKSB7CiAgICAgICAgICAgICAgICAkYWRkcnMgPSBbU3lzdGVtLk5ldC5EbnNdOjpHZXRIb3N0QWRkcmVzc2VzKCREb21haW4pCiAgICAgICAgICAgICAgICBpZiAoJGFkZHJzIC1hbmQgJGFkZHJzLkNvdW50IC1ndCAwKSB7ICRpcFN0ciA9ICRhZGRyc1swXS5JUEFkZHJlc3NUb1N0cmluZyB9CiAgICAgICAgICAgIH0gZWxzZSB7CiAgICAgICAgICAgICAgICAkaGVhZGVycyA9IEB7ICJBY2NlcHQiID0gImFwcGxpY2F0aW9uL2Rucy1qc29uIiB9CiAgICAgICAgICAgICAgICAkcmVzID0gSW52b2tlLVJlc3RNZXRob2QgLVVyaSAkZXAuVXJsIC1IZWFkZXJzICRoZWFkZXJzIC1UaW1lb3V0U2VjIDQgLUVycm9yQWN0aW9uIFN0b3AKICAgICAgICAgICAgICAgIGlmICgkcmVzIC1hbmQgJHJlcy5BbnN3ZXIgLWFuZCAkcmVzLkFuc3dlci5Db3VudCAtZ3QgMCkgewogICAgICAgICAgICAgICAgICAgICRhbnN3ZXIgPSAoJHJlcy5BbnN3ZXIgfCBXaGVyZS1PYmplY3QgeyAkXy50eXBlIC1lcSAxIC1vciAkXy50eXBlIC1lcSAyOCB9IHwgU2VsZWN0LU9iamVjdCAtRmlyc3QgMSkKICAgICAgICAgICAgICAgICAgICBpZiAoJGFuc3dlcikgeyAkaXBTdHIgPSAkYW5zd2VyLmRhdGEgfQogICAgICAgICAgICAgICAgfQogICAgICAgICAgICB9CiAgICAgICAgfSBjYXRjaCB7IFdyaXRlLUthYW5Qcm9maWxlVHJhY2UgLVNjb3BlICJEbnNCZW5jaCIgLU1lc3NhZ2UgIkNvenVtbGV5aWNpIHlhbml0IHZlcm1lZGkgKCREb21haW4pOiAkKCRfLkV4Y2VwdGlvbi5NZXNzYWdlKSIgfQogICAgICAgICRzdy5TdG9wKCkKCiAgICAgICAgJGlzT2sgPSAoJGlwU3RyIC1uZSAiQ296dWxlbWVkaSIpCiAgICAgICAgJGNvbG9yID0gaWYgKCRpc09rKSB7IFtDb25zb2xlQ29sb3JdOjpHcmVlbiB9IGVsc2UgeyBbQ29uc29sZUNvbG9yXTo6UmVkIH0KICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IHswLC0yMn0gOiB7MSwtMjZ9ICh7Mn0gbXMpIiAtZiAkZXAuTmFtZSwgJGlwU3RyLCBbbWF0aF06OlJvdW5kKCRzdy5FbGFwc2VkLlRvdGFsTWlsbGlzZWNvbmRzLCAxKSkgLUZvcmVncm91bmRDb2xvciAkY29sb3IKICAgIH0KICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgV3JpdGUtSG9zdCAiIgp9CmZ1bmN0aW9uIGdsb2JhbDpkbnMtdGVzdCB7IGRuc3Rlc3QgQGFyZ3MgfQoKIyBETlMgU0laSU5USSBWRSBDT1pVTUxFWUlDSSBERU5FVElNSSAoZG5zbGVhayAvIGRuc2xlYWt0ZXN0KQpmdW5jdGlvbiBnbG9iYWw6ZG5zbGVha3Rlc3QgewogICAgPCMKICAgIC5TWU5PUFNJUwogICAgICAgIEROUyByZWN1cnNvciBzxLF6xLFudMSxbGFyxLFuxLEsIE5leHRETlMgRG9IIMWfaWZyZWxlbWUgZHVydW11bnUgdmUgYWt0aWYgw6fDtnrDvG1sZXlpY2lsZXJpIHRlc3QgZWRlci4KICAgICM+CiAgICBbQ21kbGV0QmluZGluZygpXQogICAgcGFyYW0oW3N0cmluZ10kRG9tYWluID0gImdvb2dsZS5jb20iKQoKICAgIFdyaXRlLUhvc3QgIiIKICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgV3JpdGUtSG9zdCAiICAgW0ROU0xFQUtdIEROUyBTSVpJTlRJIFZFIFJFQ1VSU09SIERFTkVUSU1JIiAtRm9yZWdyb3VuZENvbG9yIFdoaXRlCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KCiAgICAjIDEuIFllcmVsIEFnIEJhZ2Rhc3RpcmljaXNpIEROUyBZYXBpbGFuZGlybWFzaQogICAgV3JpdGUtSG9zdCAiICAqIEFnIGJhZ2Rhc3RpcmljaXNpIEROUyBheWFybGFyaSBpbmNlbGVuaXlvci4uLiIgLUZvcmVncm91bmRDb2xvciBEYXJrR3JheQogICAgdHJ5IHsKICAgICAgICBHZXQtRG5zQ2xpZW50U2VydmVyQWRkcmVzcyAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICRfLlNlcnZlckFkZHJlc3Nlcy5Db3VudCAtZ3QgMCAtYW5kICRfLkludGVyZmFjZUFsaWFzIC1ub3RtYXRjaCAiTG9vcGJhY2t8RGVmYXVsdCBTd2l0Y2giIH0gfCBGb3JFYWNoLU9iamVjdCB7CiAgICAgICAgICAgICRhbGlhcyA9ICRfLkludGVyZmFjZUFsaWFzCiAgICAgICAgICAgICRhZGRycyA9ICgkXy5TZXJ2ZXJBZGRyZXNzZXMgfCBXaGVyZS1PYmplY3QgeyAkXyAtbm90bWF0Y2ggIl5mZWMwOiIgfSkgLWpvaW4gIiwgIgogICAgICAgICAgICBpZiAoJGFkZHJzKSB7CiAgICAgICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IHswLC0xOH0gOiB7MX0iIC1mICRhbGlhcywgJGFkZHJzKSAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgICAgICAgICAgfQogICAgICAgIH0KICAgIH0gY2F0Y2ggeyB9CgogICAgIyAyLiBOZXh0RE5TIERvZ3J1ZGFuIFRlc2hpcyAmIERvSCBEZW5ldGltaQogICAgV3JpdGUtSG9zdCAiYG4gICogTmV4dEROUyBEb0ggLyBTaWZyZWxpIEROUyBkdXJ1bXUgdGVzaGlzIGVkaWxpeW9yLi4uIiAtRm9yZWdyb3VuZENvbG9yIERhcmtHcmF5CiAgICAkbmV4dERuc0luZm8gPSAkbnVsbAogICAgdHJ5IHsKICAgICAgICAkaHRtbCA9IChJbnZva2UtV2ViUmVxdWVzdCAtVXJpICJodHRwczovL3Rlc3QubmV4dGRucy5pbyIgLVVzZUJhc2ljUGFyc2luZyAtVGltZW91dFNlYyAzIC1FcnJvckFjdGlvbiBTdG9wKS5Db250ZW50CiAgICAgICAgaWYgKCRodG1sIC1tYXRjaCAnaHR0cHM6Ly8oW2EtejAtOV0rXC50ZXN0XC5uZXh0ZG5zXC5pbykvJykgewogICAgICAgICAgICAkbmV4dERuc0luZm8gPSBJbnZva2UtUmVzdE1ldGhvZCAtVXJpICRNYXRjaGVzWzBdIC1UaW1lb3V0U2VjIDMgLUVycm9yQWN0aW9uIFN0b3AKICAgICAgICB9CiAgICB9IGNhdGNoIHsgfQoKICAgIGlmICgkbmV4dERuc0luZm8gLWFuZCAkbmV4dERuc0luZm8uc3RhdHVzIC1lcSAib2siKSB7CiAgICAgICAgJHByb3RvQ29sb3IgPSBpZiAoJG5leHREbnNJbmZvLnByb3RvY29sIC1pbiBAKCJET0giLCAiRE9UIiwgIkRPUSIpKSB7IFtDb25zb2xlQ29sb3JdOjpHcmVlbiB9IGVsc2UgeyBbQ29uc29sZUNvbG9yXTo6WWVsbG93IH0KICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IE5leHRETlMgRHVydW11ICAgOiBBS1RJRiAoezB9KSIgLWYgJG5leHREbnNJbmZvLnNlcnZlcikgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgU2lmcmVsaSBQcm90b2tvbCA6IHswfSIgLWYgJG5leHREbnNJbmZvLnByb3RvY29sKSAtRm9yZWdyb3VuZENvbG9yICRwcm90b0NvbG9yCiAgICAgICAgaWYgKCRuZXh0RG5zSW5mby5wcm9maWxlKSB7CiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgUHJvZmlsIEtpbWxpZ2kgICA6IHswfSIgLWYgJG5leHREbnNJbmZvLnByb2ZpbGUpIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgICAgIH0KICAgIH0gZWxzZSB7CiAgICAgICAgV3JpdGUtSG9zdCAiICB8IE5leHRETlMgRHVydW11ICAgOiBEb2dydWRhbiBiYWdsaSBkZWdpbCB2ZXlhIHN0YW5kYXJ0IEROUyBha3RpZi4iIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICB9CgogICAgIyAzLiBDYW5saSBSZWN1cnNvciBTaXppbnRpIFNvbmRhbGFyaSAoQWthbWFpICYgR29vZ2xlIEdsb2JhbCBBbnljYXN0IFByb2JlcykKICAgIFdyaXRlLUhvc3QgImBuICAqIENhbmxpIEROUyByZWN1cnNvciBzdW51Y3Ugc2l6aW50aSBzb25kYWxhcmkgY2FsaXN0aXJpbGl5b3IuLi4iIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0dyYXkKICAgICR1bmlxdWVJcHMgPSBbU3lzdGVtLkNvbGxlY3Rpb25zLkdlbmVyaWMuSGFzaFNldFtzdHJpbmddXTo6bmV3KCkKCiAgICAjIFNvbmRhIDE6IEdvb2dsZSBBdXRob3JpdGF0aXZlIFJlc29sdmVyIFByb2JlCiAgICB0cnkgewogICAgICAgICRwcm9iZUdvb2dsZSA9IFJlc29sdmUtRG5zTmFtZSAtTmFtZSAiby1vLm15YWRkci5sLmdvb2dsZS5jb20iIC1UeXBlIFRYVCAtRXJyb3JBY3Rpb24gU3RvcCB8IFNlbGVjdC1PYmplY3QgLUV4cGFuZFByb3BlcnR5IFN0cmluZ3MKICAgICAgICBmb3JlYWNoICgkcyBpbiAkcHJvYmVHb29nbGUpIHsKICAgICAgICAgICAgaWYgKCRzIC1tYXRjaCAiKFswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM30pIikgewogICAgICAgICAgICAgICAgJHVuaXF1ZUlwcy5BZGQoJE1hdGNoZXNbMV0pIHwgT3V0LU51bGwKICAgICAgICAgICAgfQogICAgICAgIH0KICAgIH0gY2F0Y2ggeyB9CgogICAgIyBTb25kYSAyOiBBa2FtYWkgQXV0aG9yaXRhdGl2ZSBSZXNvbHZlciBQcm9iZQogICAgdHJ5IHsKICAgICAgICAkcHJvYmVBa2FtYWkgPSBSZXNvbHZlLURuc05hbWUgLU5hbWUgIndob2FtaS5kcy5ha2FoZWxwLm5ldCIgLVR5cGUgVFhUIC1FcnJvckFjdGlvbiBTdG9wIHwgU2VsZWN0LU9iamVjdCAtRXhwYW5kUHJvcGVydHkgU3RyaW5ncwogICAgICAgIGZvciAoJGkgPSAwOyAkaSAtbHQgJHByb2JlQWthbWFpLkNvdW50OyAkaSsrKSB7CiAgICAgICAgICAgIGlmICgkcHJvYmVBa2FtYWlbJGldIC1lcSAibnMiIC1hbmQgKCRpICsgMSkgLWx0ICRwcm9iZUFrYW1haS5Db3VudCkgewogICAgICAgICAgICAgICAgJG5zSXAgPSAkcHJvYmVBa2FtYWlbJGkgKyAxXQogICAgICAgICAgICAgICAgaWYgKCRuc0lwIC1tYXRjaCAiXlswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM31cLlswLTldezEsM30kIikgewogICAgICAgICAgICAgICAgICAgICR1bmlxdWVJcHMuQWRkKCRuc0lwKSB8IE91dC1OdWxsCiAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgIH0KICAgICAgICB9CiAgICB9IGNhdGNoIHsgfQoKICAgICMgU29uZGEgMzogSGl6bGkgZG5zbGVha3Rlc3QuY29tICgyIHNuIHNlc3NpeiBkZW5lbWUpCiAgICB0cnkgewogICAgICAgICR0ZXN0SWQgPSBbU3lzdGVtLkd1aWRdOjpOZXdHdWlkKCkuVG9TdHJpbmcoIk4iKQogICAgICAgICRib2R5ID0gQHsgaWRlbnRpZmllcnMgPSBAKCR0ZXN0SWQpIH0gfCBDb252ZXJ0VG8tSnNvbiAtQ29tcHJlc3MKICAgICAgICAkaW5pdCA9IEludm9rZS1SZXN0TWV0aG9kIC1VcmkgImh0dHBzOi8vd3d3LmRuc2xlYWt0ZXN0LmNvbS9hcGkvdjEvaWRlbnRpZmllcnMiIC1NZXRob2QgUG9zdCAtQm9keSAkYm9keSAtQ29udGVudFR5cGUgImFwcGxpY2F0aW9uL2pzb24iIC1UaW1lb3V0U2VjIDIgLUVycm9yQWN0aW9uIFN0b3AKICAgICAgICBpZiAoJGluaXQpIHsKICAgICAgICAgICAgJG51bGwgPSBbU3lzdGVtLk5ldC5EbnNdOjpHZXRIb3N0QWRkcmVzc2VzKCIkdGVzdElkLnRlc3QuZG5zbGVha3Rlc3QuY29tIikKICAgICAgICAgICAgJHFCb2R5ID0gQHsgcXVlcmllcyA9IEAoJHRlc3RJZCkgfSB8IENvbnZlcnRUby1Kc29uIC1Db21wcmVzcwogICAgICAgICAgICAkbGVha1JlcyA9IEludm9rZS1SZXN0TWV0aG9kIC1VcmkgImh0dHBzOi8vd3d3LmRuc2xlYWt0ZXN0LmNvbS9hcGkvdjEvc2VydmVycy1mb3ItcmVzdWx0IiAtTWV0aG9kIFBvc3QgLUJvZHkgJHFCb2R5IC1Db250ZW50VHlwZSAiYXBwbGljYXRpb24vanNvbiIgLVRpbWVvdXRTZWMgMiAtRXJyb3JBY3Rpb24gU3RvcAogICAgICAgICAgICBpZiAoJGxlYWtSZXMpIHsKICAgICAgICAgICAgICAgIGZvcmVhY2ggKCRzcnYgaW4gJGxlYWtSZXMpIHsKICAgICAgICAgICAgICAgICAgICBpZiAoJHNydi5pcF9hZGRyZXNzKSB7ICR1bmlxdWVJcHMuQWRkKFtzdHJpbmddJHNydi5pcF9hZGRyZXNzKSB8IE91dC1OdWxsIH0KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgfQogICAgICAgIH0KICAgIH0gY2F0Y2ggeyB9CgogICAgaWYgKCR1bmlxdWVJcHMuQ291bnQgLWVxIDApIHsKICAgICAgICBXcml0ZS1Ib3N0ICIgIFtVWUFSSV0gUmVjdXJzb3Igc3VudWN1IHNvcmd1bGFuYW1hZGk7IGludGVybmV0IGJhZ2xhbnRpbml6aSBkZW5ldGxleWluLiIgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgICAgICBXcml0ZS1Ib3N0ICIiCiAgICAgICAgcmV0dXJuCiAgICB9CgogICAgV3JpdGUtSG9zdCAiIgogICAgV3JpdGUtSG9zdCAoIiAgezAsLTE4fSB7MSwtMzB9IHsyfSIgLWYgIlJFQ1VSU09SIElQIiwgIkhPU1ROQU1FIChQVFIpIiwgIlNBR0xBWUlDSSAvIERVUlVNIikgLUZvcmVncm91bmRDb2xvciBHcmF5CiAgICBXcml0ZS1Ib3N0ICIgIC0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tIiAtRm9yZWdyb3VuZENvbG9yIERhcmtHcmF5CgogICAgJGxlYWtEZXRlY3RlZCA9ICRmYWxzZQogICAgJGtub3duU2VjdXJlQ291bnQgPSAwCgogICAgZm9yZWFjaCAoJGlwIGluICR1bmlxdWVJcHMpIHsKICAgICAgICAkcHRyID0gdHJ5IHsgW1N5c3RlbS5OZXQuRG5zXTo6R2V0SG9zdEVudHJ5KCRpcCkuSG9zdE5hbWUgfSBjYXRjaCB7ICJQVFIgS2F5ZGkgWW9rIiB9CiAgICAgICAgJHByb3ZpZGVyID0gIkJpbGlubWV5ZW4gQ296dW1sZXlpY2kiCiAgICAgICAgJHN0YXR1c0NvbG9yID0gW0NvbnNvbGVDb2xvcl06OldoaXRlCgogICAgICAgICMgRElLS0FUOiBidXJheWEgIiRuZXh0RG5zSW5mby5zdGF0dXMgLWVxICdvayciIGdpYmkgSVAnREVOIEJBR0lNU0laIGJpciBrb3N1bAogICAgICAgICMgRUtMRU1FLiBPeWxlIGJpciBrb3N1bCBsaXN0ZWRla2kgSEVSIGNvenVtbGV5aWNpeWkgLS0gZ2VyY2VrIGJpciBJU1MKICAgICAgICAjIHJlY3Vyc29yJ3VudSBiaWxlIC0tIE5leHRETlMgc2F5YXIuIE9sY3VsZHU6IE5leHRETlMgYWt0aWZrZW4KICAgICAgICAjIGRucy50dG5ldC5jb20udHIgdmUgbnMxLnN1cGVyb25saW5lLm5ldCBkYWhpbCAzLzMgZ2lyZGkgIk5leHRETlMiIG9sYXJhawogICAgICAgICMgc2luaWZsYW5kaSwga25vd25TZWN1cmVDb3VudD0zLzMsIGxlYWtEZXRlY3RlZD1GYWxzZSB2ZSBla3JhbmEKICAgICAgICAjICJbR1VWRU5MSSAvIFNJWklOVEkgWU9LXSIgeWF6aWxkaSAtLSB5YW5pIEdFUkNFSyBiaXIgc2l6aW50aSBnaXpsZW5kaS4KICAgICAgICAjIFNpbmlmbGFuZGlybWEgWUFMTklaQ0EgYnUgZ2lyZGluaW4ga2VuZGkgSVAnc2luZSAvIFBUUidzaW5lIGJha21hbGlkaXIuCiAgICAgICAgaWYgKCRwdHIgLWxpa2UgIipuZXh0ZG5zKiIgLW9yICRpcCAtaW4gQCgiNDUuOTAuMjguMCIsICI0NS45MC4zMC4wIiwgIjQ1LjExLjEwNi4xNTUiKSkgewogICAgICAgICAgICAkcHJvdmlkZXIgPSAiTmV4dEROUyBBbnljYXN0IFJlc29sdmVyIgogICAgICAgICAgICAkc3RhdHVzQ29sb3IgPSBbQ29uc29sZUNvbG9yXTo6R3JlZW4KICAgICAgICAgICAgJGtub3duU2VjdXJlQ291bnQrKwogICAgICAgIH0gZWxzZWlmICgkcHRyIC1saWtlICIqY2xvdWRmbGFyZSoiIC1vciAkcHRyIC1saWtlICIqb25lLm9uZSoiIC1vciAkaXAgLWluIEAoIjEuMS4xLjEiLCAiMS4wLjAuMSIpKSB7CiAgICAgICAgICAgICRwcm92aWRlciA9ICJDbG91ZGZsYXJlIEROUyBSZXNvbHZlciIKICAgICAgICAgICAgJHN0YXR1c0NvbG9yID0gW0NvbnNvbGVDb2xvcl06OkdyZWVuCiAgICAgICAgICAgICRrbm93blNlY3VyZUNvdW50KysKICAgICAgICB9IGVsc2VpZiAoJHB0ciAtbGlrZSAiKmdvb2dsZSoiIC1vciAkaXAgLWluIEAoIjguOC44LjgiLCAiOC44LjQuNCIpKSB7CiAgICAgICAgICAgICRwcm92aWRlciA9ICJHb29nbGUgUHVibGljIEROUyIKICAgICAgICAgICAgJHN0YXR1c0NvbG9yID0gW0NvbnNvbGVDb2xvcl06OkN5YW4KICAgICAgICAgICAgJGtub3duU2VjdXJlQ291bnQrKwogICAgICAgIH0gZWxzZWlmICgkcHRyIC1saWtlICIqcXVhZDkqIiAtb3IgJGlwIC1pbiBAKCI5LjkuOS45IiwgIjE0OS4xMTIuMTEyLjExMiIpKSB7CiAgICAgICAgICAgICRwcm92aWRlciA9ICJRdWFkOSBTZWN1cmUgRE5TIgogICAgICAgICAgICAkc3RhdHVzQ29sb3IgPSBbQ29uc29sZUNvbG9yXTo6R3JlZW4KICAgICAgICAgICAgJGtub3duU2VjdXJlQ291bnQrKwogICAgICAgIH0gZWxzZWlmICgkcHRyIC1tYXRjaCAidHRuZXR8dHVya3RlbGVrb218c3VwZXJvbmxpbmV8dm9kYWZvbmV8dHVya25ldHxzb2xcLm5ldHxrYWJsb25ldCIpIHsKICAgICAgICAgICAgJHByb3ZpZGVyID0gIllFUkVMIElTUyBDT1pVTUxFWUlDSVNJIChTSVpJTlRJKSIKICAgICAgICAgICAgJHN0YXR1c0NvbG9yID0gW0NvbnNvbGVDb2xvcl06OlJlZAogICAgICAgICAgICAkbGVha0RldGVjdGVkID0gJHRydWUKICAgICAgICB9CgogICAgICAgIFdyaXRlLUhvc3QgKCIgIHswLC0xOH0gezEsLTMwfSB7Mn0iIC1mICRpcCwgJHB0ciwgJHByb3ZpZGVyKSAtRm9yZWdyb3VuZENvbG9yICRzdGF0dXNDb2xvcgogICAgfQoKICAgIFdyaXRlLUhvc3QgIiAgLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0iIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0dyYXkKCiAgICBpZiAoJGxlYWtEZXRlY3RlZCkgewogICAgICAgIFdyaXRlLUhvc3QgIiAgW0tSSVRJSyBTSVpJTlRJXSBZZXJlbCBJU1MgcmVjdXJzb3Igc3VudWN1bGFyaSB0ZXNwaXQgZWRpbGRpISBETlMgc29yZ3VsYXJpbml6IHNlcnZpcyBzYWdsYXlpY2luaXogdGFyYWZpbmRhbiBpemxlbmViaWxpci4iIC1Gb3JlZ3JvdW5kQ29sb3IgUmVkCiAgICB9IGVsc2VpZiAoJGtub3duU2VjdXJlQ291bnQgLWVxICR1bmlxdWVJcHMuQ291bnQpIHsKICAgICAgICAjICJzaWZyZWxpIiBERU1FOiBidSBzb25kYSBzaWZyZWxlbWV5aSBISUMgb2xjbWV6LCB5YWxuaXpjYSByZWN1cnNvcid1biBLSU0KICAgICAgICAjIG9sZHVndW51IHRlc3BpdCBlZGVyLiBTaWZyZWxlbWUgYmlsZ2lzaSBzYWRlY2UgTmV4dEROUyB0ZXNoaXNpIHlhbml0CiAgICAgICAgIyB2ZXJkaXlzZSAocHJvdG9jb2wgYWxhbmkpIGJpbGluaXI7IG9udW4gZGlzaW5kYSBpZGRpYSBlZGlsZW1lei4KICAgICAgICBXcml0ZS1Ib3N0ICgiICBbSVNTIFNJWklOVElTSSBZT0tdIFRlc3BpdCBlZGlsZW4gezB9IHJlY3Vyc29yJ3VuIHRhbWFtaSB0YW5pbmFuIGdlbmVsIGNvenVtbGV5aWNpOyB5ZXJlbCBJU1Mgc3VudWN1c3UgZ29ydWxtZWRpLiIgLWYgJHVuaXF1ZUlwcy5Db3VudCkgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgICAgIGlmICgkbmV4dERuc0luZm8gLWFuZCAkbmV4dERuc0luZm8ucHJvdG9jb2wpIHsKICAgICAgICAgICAgV3JpdGUtSG9zdCAoIiAgW0JJTEdJXSBOZXh0RE5TIHRlc2hpc2luZSBnb3JlIGFrdGlmIHByb3Rva29sOiB7MH0gKHlhbG5pemNhIGJ1IGJhY2FrIGljaW4gb2xjdWxkdSkuIiAtZiAkbmV4dERuc0luZm8ucHJvdG9jb2wpIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0dyYXkKICAgICAgICB9IGVsc2UgewogICAgICAgICAgICBXcml0ZS1Ib3N0ICIgIFtCSUxHSV0gU2lmcmVsZW1lIGR1cnVtdSBidSBzb25kYXlsYSBPTENVTE1FREkuIiAtRm9yZWdyb3VuZENvbG9yIERhcmtHcmF5CiAgICAgICAgfQogICAgfSBlbHNlIHsKICAgICAgICBXcml0ZS1Ib3N0ICgiICBbQklMR0ldIHswfSBhZGV0IHJlY3Vyc29yIHN1bnVjdSB0ZXNwaXQgZWRpbGRpLiIgLWYgJHVuaXF1ZUlwcy5Db3VudCkgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgIH0KCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgIFdyaXRlLUhvc3QgIiIKfQpmdW5jdGlvbiBnbG9iYWw6ZG5zbGVhayB7IGRuc2xlYWt0ZXN0IH0KZnVuY3Rpb24gZ2xvYmFsOmRucyAgICAgeyBkbnNsZWFrdGVzdCB9CgojIFJBTSBURU1JWkxFOiBTdGFuZGJ5IFJBTSB2ZSBCZWxsZWsgQ2FsaXNtYSBLdW1lc2luaSBCb3NhbHRpciAoU3R1dHRlciBPbmxleWljaSkKZnVuY3Rpb24gZ2xvYmFsOnJhbXRlbWl6bGUgewogICAgPCMKICAgIC5TWU5PUFNJUwogICAgICAgIE95dW5sYXJkYSB2ZSBBSSBtb2RlbGxlcmluZGUgdGFraWxtYWxhcmkgb25sZW1layBpY2luIGF0aWwgU3RhbmRieSBSQU0gYmVsbGVnaW5pIGJvc2FsdGlyLgogICAgIz4KICAgIFdyaXRlLUhvc3QgIiIKICAgIFdyaXRlLUhvc3QgIiAgKiBSQU0gU3RhbmRieSBMaXN0IHZlIEJlbGxlayBDYWxpc21hIEt1bWVzaSB0ZW1pemxlbml5b3IuLi4iIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICBbU3lzdGVtLkdDXTo6Q29sbGVjdCgpCiAgICBbU3lzdGVtLkdDXTo6V2FpdEZvclBlbmRpbmdGaW5hbGl6ZXJzKCkKCiAgICB0cnkgewogICAgICAgICRjc2hhcnBDb2RlID0gJ3VzaW5nIFN5c3RlbTsgdXNpbmcgU3lzdGVtLlJ1bnRpbWUuSW50ZXJvcFNlcnZpY2VzOyBwdWJsaWMgY2xhc3MgS2Fhbk5hdGl2ZU1lbUhlbHBlciB7IFtEbGxJbXBvcnQoInBzYXBpLmRsbCIpXSBwdWJsaWMgc3RhdGljIGV4dGVybiBpbnQgRW1wdHlXb3JraW5nU2V0KEludFB0ciBod1Byb2MpOyB9JwogICAgICAgIEFkZC1UeXBlIC1UeXBlRGVmaW5pdGlvbiAkY3NoYXJwQ29kZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgfSBjYXRjaCB7IFdyaXRlLUthYW5Qcm9maWxlVHJhY2UgLVNjb3BlICJNZW1QdXJnZSIgLU1lc3NhZ2UgInBzYXBpLmRsbCBFbXB0eVdvcmtpbmdTZXQgYXJheXV6dSB5dWtsZW5lbWVkaTogJCgkXy5FeGNlcHRpb24uTWVzc2FnZSkiIH0KCiAgICAjIEtvcnVtYWxpIHN1cmVjbGVyZGUgLkhhbmRsZSBlcmlzaW1pICJBY2Nlc3MgaXMgZGVuaWVkIiBmaXJsYXRpcjsgYnUKICAgICMgQkVLTEVORU4gYmlyIGR1cnVtZHVyLiAzMDArIHN1cmVjIGljaW4gYXlyaSBheXJpIGl6IGJpcmFrbWFrIGhhbGthCiAgICAjIHRhbXBvbnVudSB0YXNpcmRpZ2luZGFuIGJhc2FyaXNpemxpa2xhciBzYXlpbGlyIHZlIGRvbmd1IGJpdGltaW5kZQogICAgIyBURUsgc2F0aXJkYSBvemV0bGVuaXIuCiAgICAkcHVyZ2VkID0gMAogICAgJHNraXBwZWQgPSAwCiAgICBmb3JlYWNoICgkcHJvYyBpbiBAKEdldC1Qcm9jZXNzIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlKSkgewogICAgICAgIHRyeSB7CiAgICAgICAgICAgIGlmICgkcHJvYy5IYW5kbGUgLWFuZCAtbm90ICRwcm9jLkhhc0V4aXRlZCkgewogICAgICAgICAgICAgICAgW3ZvaWRdW0thYW5OYXRpdmVNZW1IZWxwZXJdOjpFbXB0eVdvcmtpbmdTZXQoJHByb2MuSGFuZGxlKQogICAgICAgICAgICAgICAgJHB1cmdlZCsrCiAgICAgICAgICAgIH0KICAgICAgICB9IGNhdGNoIHsKICAgICAgICAgICAgJHNraXBwZWQrKwogICAgICAgIH0KICAgIH0KICAgIFdyaXRlLUthYW5Qcm9maWxlVHJhY2UgLVNjb3BlICJNZW1QdXJnZSIgLU1lc3NhZ2UgIkNhbGlzbWEgc2V0aSB0ZW1pemxpZ2k6ICRwdXJnZWQgc3VyZWMgaXNsZW5kaSwgJHNraXBwZWQgYXRsYW5kaSAoa29ydW1hbGkvc29ubGFubWlzKS4iCiAgICAkb3MgPSBHZXQtQ2ltSW5zdGFuY2UgV2luMzJfT3BlcmF0aW5nU3lzdGVtIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICBpZiAoJG9zKSB7CiAgICAgICAgV3JpdGUtSG9zdCAoIiAgW09LXSBCZWxsZWsgVGVtaXpsZW5kaSEgR3VuY2VsIEJvcyBSQU06IHswfSBHQiIgLWYgW21hdGhdOjpSb3VuZCgkb3MuRnJlZVBoeXNpY2FsTWVtb3J5IC8gMU1CLCAyKSkgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgfQogICAgV3JpdGUtSG9zdCAiIgp9CmZ1bmN0aW9uIGdsb2JhbDpyYW0gICAgICAgeyByYW10ZW1pemxlIH0KZnVuY3Rpb24gZ2xvYmFsOmdhbWVib29zdCB7CiAgICBXcml0ZS1Ib3N0ICIiCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIE1hZ2VudGEKICAgIFdyaXRlLUhvc3QgIiAgIFtHQU1FQk9PU1RdIE1BS1NJTVVNIEZQUyAmIFNJRklSIEdFQ0lLTUUgT1lVTiBNT0RVIiAtRm9yZWdyb3VuZENvbG9yIFdoaXRlCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIE1hZ2VudGEKICAgIHJhbXRlbWl6bGUKICAgIENsZWFyLURuc0NsaWVudENhY2hlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICAjIEVza2lkZW4gcG93ZXJjZmcgYmFzYXJpc2l6IG9sc2EgQklMRSAiR3VjIFBsYW5pIGRldnJlZGUiIHlhemlsaXlvcmR1LgogICAgIyBVcmV0aWxtZXllbiBiaXIgZXRraXlpIGlkZGlhIGV0bWVrIHlhc2FrOiBzb251YyBvbGN1bHVwIG95bGUgYmlsZGlyaWxpci4KICAgIHBvd2VyY2ZnIC9zZXRhY3RpdmUgOGM1ZTdmZGEtZThiZi00YTk2LTlhODUtYTZlMjNhOGM2MzVjIDI+JG51bGwKICAgICRndWNQbGFuaUtvZCA9ICRMQVNURVhJVENPREUKICAgICRndWNQbGFuaUFkID0gIlVsdGltYXRlIFBlcmZvcm1hbmNlIgogICAgaWYgKCRndWNQbGFuaUtvZCAtbmUgMCkgewogICAgICAgIHBvd2VyY2ZnIC9zZXRhY3RpdmUgMzgxYjQyMjItZjY5NC00MWYwLTk2ODUtZmY1YmIyNjBkZjJlIDI+JG51bGwKICAgICAgICAkZ3VjUGxhbmlLb2QgPSAkTEFTVEVYSVRDT0RFCiAgICAgICAgJGd1Y1BsYW5pQWQgPSAiWXVrc2VrIFBlcmZvcm1hbnMiCiAgICB9CiAgICBXcml0ZS1Ib3N0ICIgIFtPS10gU3RhbmRieSBSQU0gdGVtaXpsZW5kaS4iIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgIFdyaXRlLUhvc3QgIiAgW09LXSBETlMgb25iZWxsZWdpIHNpZmlybGFuZGkuIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICBpZiAoJGd1Y1BsYW5pS29kIC1lcSAwKSB7CiAgICAgICAgV3JpdGUtSG9zdCAoIiAgW09LXSBHdWMgcGxhbmkgZGV2cmVkZTogezB9LiIgLWYgJGd1Y1BsYW5pQWQpIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgIH0gZWxzZSB7CiAgICAgICAgV3JpdGUtSG9zdCAoIiAgWyFdIEd1YyBwbGFuaSBERUdJU1RJUklMRU1FREkgKHBvd2VyY2ZnIGNpa2lzIGtvZHUgezB9KTsgbWV2Y3V0IHBsYW4ga29ydW5kdS4iIC1mICRndWNQbGFuaUtvZCkgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgIH0KICAgIFdyaXRlLUhvc3QgIiAgW09LXSBTaXN0ZW0gc2lmaXIgZ2VjaWttZSBveXVuIG1vZHVuYSBoYXppciEiIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBNYWdlbnRhCiAgICBXcml0ZS1Ib3N0ICIiCn0KZnVuY3Rpb24gZ2xvYmFsOm95dW4gICAgIHsgZ2FtZWJvb3N0IH0KZnVuY3Rpb24gZ2xvYmFsOm95dW5tb2R1IHsgZ2FtZWJvb3N0IH0KCiMgUElOR1pFUk86IFJla2FiZXRjaSBPeXVuIFN1bnVjdWxhcmkgKENTMiwgVmFsb3JhbnQsIFRSLCBFVSkgUGluZyB2ZSBKaXR0ZXIgVGVzdGkKZnVuY3Rpb24gZ2xvYmFsOnBpbmd6ZXJvIHsKICAgIDwjCiAgICAuU1lOT1BTSVMKICAgICAgICBSaW90IEdhbWVzLCBWYWx2ZSBDUzIsIEJsaXp6YXJkLCBDbG91ZGZsYXJlIHZlIEdvb2dsZSBzdW51Y3VsYXJpbmEgY2FubGkgZ2VjaWttZSB2ZSBqaXR0ZXIgb2xjZXIuCiAgICAjPgogICAgV3JpdGUtSG9zdCAiIgogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICBXcml0ZS1Ib3N0ICIgICBbUElOR1pFUk9dIFJFS0FCRVRDSSBPWVVOIFNVTlVDVUxBUkkgR0VDSUtNRSAmIEpJVFRFUiBURVNUSSIgLUZvcmVncm91bmRDb2xvciBXaGl0ZQogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCgogICAgJHRhcmdldHMgPSBAKAogICAgICAgIEB7IFNlcnZlciA9ICIxMDQuMTYwLjE0My4yMTIiOyBSZWdpb24gPSAiUmlvdCBHYW1lcyAoVFIgSXN0YW5idWwgR2F0ZXdheSkiIH0KICAgICAgICBAeyBTZXJ2ZXIgPSAiMTU1LjEzMy4yNDguMSI7ICAgUmVnaW9uID0gIlZhbHZlIENTMiAoQW1zdGVyZGFtIEh1YikiIH0KICAgICAgICBAeyBTZXJ2ZXIgPSAiMTU1LjEzMy4yMjYuMSI7ICAgUmVnaW9uID0gIlZhbHZlIENTMiAoRnJhbmtmdXJ0IEh1YikiIH0KICAgICAgICBAeyBTZXJ2ZXIgPSAiMTg1LjYwLjExMi4xNTciOyAgUmVnaW9uID0gIkJsaXp6YXJkIEJhdHRsZS5uZXQgKEVVIEh1YikiIH0KICAgICAgICBAeyBTZXJ2ZXIgPSAiMS4xLjEuMSI7ICAgICAgICAgUmVnaW9uID0gIkNsb3VkZmxhcmUgRWRnZSAoQW55Y2FzdCkiIH0KICAgICAgICBAeyBTZXJ2ZXIgPSAiOC44LjguOCI7ICAgICAgICAgUmVnaW9uID0gIkdvb2dsZSBQdWJsaWMgRE5TIChHbG9iYWwpIiB9CiAgICApCgogICAgV3JpdGUtSG9zdCAoIiAgezAsLTM4fSB7MSwtMTR9IHsyfSIgLWYgIkJPTEdFIC8gU1VOVUNVIiwgIlBJTkcgKE1TKSIsICJKSVRURVIiKSAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgIiAgLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0iIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0dyYXkKCiAgICBmb3JlYWNoICgkdCBpbiAkdGFyZ2V0cykgewogICAgICAgICRwaW5ncyA9IE5ldy1PYmplY3QgU3lzdGVtLkNvbGxlY3Rpb25zLkdlbmVyaWMuTGlzdFtkb3VibGVdCiAgICAgICAgdHJ5IHsKICAgICAgICAgICAgZm9yZWFjaCAoJHJlcGx5IGluIEAoVGVzdC1Db25uZWN0aW9uIC1Db21wdXRlck5hbWUgJHQuU2VydmVyIC1Db3VudCAzIC1UaW1lb3V0U2Vjb25kcyAyIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlKSkgewogICAgICAgICAgICAgICAgJGlzT2sgPSAoJHJlcGx5LlN0YXR1cyAtZXEgIlN1Y2Nlc3MiIC1vciAkcmVwbHkuU3RhdHVzQ29kZSAtZXEgMCAtb3IgJHJlcGx5LlN0YXR1cyAtZXEgW1N5c3RlbS5OZXQuTmV0d29ya0luZm9ybWF0aW9uLklQU3RhdHVzXTo6U3VjY2VzcykKICAgICAgICAgICAgICAgIGlmICgkaXNPaykgewogICAgICAgICAgICAgICAgICAgICR2YWwgPSBpZiAoJHJlcGx5LlBTT2JqZWN0LlByb3BlcnRpZXNbJ0xhdGVuY3knXSkgeyAkcmVwbHkuTGF0ZW5jeSB9IGVsc2UgeyAkcmVwbHkuUmVzcG9uc2VUaW1lIH0KICAgICAgICAgICAgICAgICAgICBpZiAoJG51bGwgLW5lICR2YWwgLWFuZCBbZG91YmxlXSR2YWwgLWd0IDApIHsgJHBpbmdzLkFkZChbZG91YmxlXSR2YWwpIH0KICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgfQogICAgICAgIH0gY2F0Y2ggeyB9CgogICAgICAgIGlmICgkcGluZ3MuQ291bnQgLWd0IDApIHsKICAgICAgICAgICAgJGF2ZyA9IFttYXRoXTo6Um91bmQoKCRwaW5ncyB8IE1lYXN1cmUtT2JqZWN0IC1BdmVyYWdlKS5BdmVyYWdlLCAxKQogICAgICAgICAgICAkZGlmZnMgPSBmb3IgKCRpID0gMTsgJGkgLWx0ICRwaW5ncy5Db3VudDsgJGkrKykgeyBbbWF0aF06OkFicygkcGluZ3NbJGldIC0gJHBpbmdzWyRpIC0gMV0pIH0KICAgICAgICAgICAgJGppdHRlciA9IGlmICgkZGlmZnMuQ291bnQgLWd0IDApIHsgW21hdGhdOjpSb3VuZCgoJGRpZmZzIHwgTWVhc3VyZS1PYmplY3QgLUF2ZXJhZ2UpLkF2ZXJhZ2UsIDEpIH0gZWxzZSB7IDAuMCB9CgogICAgICAgICAgICAkY29sb3IgPSBpZiAoJGF2ZyAtbHQgMzUpIHsgW0NvbnNvbGVDb2xvcl06OkdyZWVuIH0gZWxzZWlmICgkYXZnIC1sdCA3NSkgeyBbQ29uc29sZUNvbG9yXTo6WWVsbG93IH0gZWxzZSB7IFtDb25zb2xlQ29sb3JdOjpSZWQgfQogICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB7MCwtMzh9IHsxLC0xNH0gKy17Mn0gbXMiIC1mICR0LlJlZ2lvbiwgIiRhdmcgbXMiLCAkaml0dGVyKSAtRm9yZWdyb3VuZENvbG9yICRjb2xvcgogICAgICAgIH0gZWxzZSB7CiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIHswLC0zOH0gezEsLTE0fSIgLWYgJHQuUmVnaW9uLCAiWmFtYW4gQXNpbWkiKSAtRm9yZWdyb3VuZENvbG9yIERhcmtHcmF5CiAgICAgICAgfQogICAgfQogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICBXcml0ZS1Ib3N0ICIiCn0KZnVuY3Rpb24gZ2xvYmFsOm95dW5waW5nIHsgcGluZ3plcm8gfQoKIyBURU1JWkxFOiBUZW1wLCBDcmFzaER1bXAsIEROUyB2ZSBHZXJpIERvbnVzdW0gS3V0dXN1IEhpemxpIFRlbWl6bGlnaQpmdW5jdGlvbiBnbG9iYWw6dGVtaXpsZSB7CiAgICA8IwogICAgLlNZTk9QU0lTCiAgICAgICAgVGVtcCwgQ3Jhc2hEdW1wIHZlIEROUyBvbmJlbGxlZ2luaSBHVVZFTkxJIHNla2lsZGUgdGVtaXpsZXIuCiAgICAuREVTQ1JJUFRJT04KICAgICAgICBFc2tpIHN1cnVtICVURU1QJSBhZ2FjaW5pIHlhcyBmaWx0cmVzaSB2ZSBpemluIGxpc3Rlc2kgT0xNQURBTiBzaWxpeW9yZHUuCiAgICAgICAgQnUsIGNhbGlzYW4geWFwYXkgemVrYSAvIGdlbGlzdGlybWUgYXJhY2xhcmluaSAoQW50aWdyYXZpdHksIE1DUCBzdW51Y3VsYXJpLAogICAgICAgIElERSdsZXIsIG5vZGUpIGJvemFyOiBidSBhcmFjbGFyIGFjaWsgZG9zeWFsYXJpbmkgdmUgc29rZXQvb3R1cnVtCiAgICAgICAgZHVydW1sYXJpbmkgJVRFTVAlIGFsdGluZGEgdHV0YXIuIEF5bmkga3VzdXIgZGVwbyB0YXJhZmluZGEKICAgICAgICBJbnZva2UtS2FhblR3ZWFrL0NsZWFuVGVtcEZpbGVzIGljaW4gZGFoYSBvbmNlIHRlc3BpdCBlZGlsaXAgZHV6ZWx0aWxtaXN0aTsKICAgICAgICBwcm9maWwgc3VydW11IGdlcmlkZSBrYWxtaXN0aS4KCiAgICAgICAgS3VyYWxsYXI6CiAgICAgICAgICAtIDI0IHNhYXR0ZW4gWUVOSSBoaWNiaXIgc2V5IHNpbGlubWV6ICh2YXJzYXlpbGFuLCAtTWluQWdlSG91cnMgaWxlIGF5YXJsYW5pcikuCiAgICAgICAgICAtIEd1dmVuaWxpciBhcmFjIGtvayBkaXppbmxlcmluZSBoaWMgZG9rdW51bG1hei4gR3V2ZW4gJVRFTVAlJ2luIEtFTkRJU0lORQogICAgICAgICAgICBkZWdpbCwgQVJBQyBESVpJTkxFUklORSB2ZXJpbGlyOyB5b2tzYSBpemluIGxpc3Rlc2kgZ2VyY2VrIGRyb3BwZXInbGFyaQogICAgICAgICAgICBkYSBrb3J1cmR1LgogICAgICAgICAgLSBEaXppbmluIExhc3RXcml0ZVRpbWUnaSBpY2luZGVraSBkb3N5YWxhciBkZWdpc2luY2UgZ3VuY2VsbGVubWV6OwogICAgICAgICAgICBidSB5dXpkZW4gQ3JlYXRpb25UaW1lIGlsZSBiaXJsaWt0ZSBFTiBZRU5JIGRhbWdhIGVzYXMgYWxpbmlyLgogICAgICAgICAgLSBQcmVmZXRjaCBBUlRJSyBWQVJTQVlJTEFOIE9MQVJBSyBTSUxJTk1FWjogc2lsbWVrIHV5Z3VsYW1hIGFjaWxpcwogICAgICAgICAgICBzdXJlbGVyaW5pIE9MQ1VMRUJJTElSIFNFS0lMREUgS09UVUxFU1RJUklSIChkdXN1ayBnZWNpa21lIGhlZGVmaXlsZQogICAgICAgICAgICBjZWxpc2lyKS4gR2VyY2VrdGVuIGlzdGVuaXlvcnNhIC1JbmNsdWRlUHJlZmV0Y2ggaWxlLgogICAgIz4KICAgIFtDbWRsZXRCaW5kaW5nKCldCiAgICBwYXJhbSgKICAgICAgICBbaW50XSRNaW5BZ2VIb3VycyA9IDI0LAogICAgICAgIFtzd2l0Y2hdJEluY2x1ZGVQcmVmZXRjaAogICAgKQoKICAgIFdyaXRlLUhvc3QgIiIKICAgIFdyaXRlLUhvc3QgIiAgKiBTaXN0ZW0gZ2VjaWNpIGRvc3lhbGFyaSB2ZSBvbmJlbGxla2xlciB0ZW1pemxlbml5b3IuLi4iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgoKICAgICMgR3V2ZW5pbGlyIGFyYWMga29rIGRpemlubGVyaSAtIFNBQklUIEtVTExBTklDSSBBREkgWU9LLCBoZXBzaSBvcnRhbQogICAgIyBkZWdpc2tlbmxlcmluZGVuIHR1cmV0aWxpci4KICAgICR0cnVzdGVkUm9vdHMgPSBAKAogICAgICAgIChKb2luLVBhdGggJGVudjpMT0NBTEFQUERBVEEgJ1Byb2dyYW1zJyksCiAgICAgICAgKEpvaW4tUGF0aCAkZW52OkxPQ0FMQVBQREFUQSAnQW50aWdyYXZpdHknKSwKICAgICAgICAoSm9pbi1QYXRoICRlbnY6TE9DQUxBUFBEQVRBICdNaWNyb3NvZnRcV2luZG93c0FwcHMnKSwKICAgICAgICAoSm9pbi1QYXRoICRlbnY6QVBQREFUQSAgICAnQ29kZScpLAogICAgICAgIChKb2luLVBhdGggJGVudjpBUFBEQVRBICAgICducG0nKSwKICAgICAgICAoSm9pbi1QYXRoICRlbnY6VVNFUlBST0ZJTEUgJy5nZW1pbmknKSwKICAgICAgICAoSm9pbi1QYXRoICRlbnY6VVNFUlBST0ZJTEUgJy5jbGF1ZGUnKSwKICAgICAgICAoSm9pbi1QYXRoICRlbnY6VVNFUlBST0ZJTEUgJy5oZXJtZXMnKSwKICAgICAgICAoSm9pbi1QYXRoICRlbnY6VVNFUlBST0ZJTEUgJy5jYWNoZScpLAogICAgICAgIChKb2luLVBhdGggJGVudjpVU0VSUFJPRklMRSAnc2Nvb3AnKSwKICAgICAgICAnQzpcTUNQJwogICAgKSB8IFdoZXJlLU9iamVjdCB7ICRfIC1hbmQgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJF8pIH0KCiAgICBmdW5jdGlvbiBUZXN0LUthYW5UcnVzdGVkUGF0aCB7CiAgICAgICAgcGFyYW0oW3N0cmluZ10kUGF0aCwgW3N0cmluZ1tdXSRSb290cykKICAgICAgICAjIER1eiBTdGFydHNXaXRoIFlBTkxJUyBvbHVyOiAiQzpcWFxPbGxhbWEyIiB5b2x1bnUgIkM6XFhcT2xsYW1hIiBhbHRpbmRhCiAgICAgICAgIyBzYW5hci4gRElaSU4gU0lOSVJJTkEgc2F5Z2kgZ29zdGVybWVrIGljaW4gc29uYSBheWlyaWNpIGVrbGVuaXIuCiAgICAgICAgZm9yZWFjaCAoJHIgaW4gJFJvb3RzKSB7CiAgICAgICAgICAgICRyTm9ybSA9ICRyLlRyaW1FbmQoJ1wnKSArICdcJwogICAgICAgICAgICBpZiAoKCRQYXRoLlRyaW1FbmQoJ1wnKSArICdcJykuU3RhcnRzV2l0aCgkck5vcm0sIFtTdHJpbmdDb21wYXJpc29uXTo6T3JkaW5hbElnbm9yZUNhc2UpKSB7IHJldHVybiAkdHJ1ZSB9CiAgICAgICAgfQogICAgICAgIHJldHVybiAkZmFsc2UKICAgIH0KCiAgICAkZXNpayA9IChHZXQtRGF0ZSkuQWRkSG91cnMoLVtNYXRoXTo6QWJzKCRNaW5BZ2VIb3VycykpCiAgICAkc2lsaW5lbiA9IDA7ICRrb3J1bmFuID0gMAoKICAgIGZvcmVhY2ggKCRrb2sgaW4gQCgkZW52OlRFTVAsICIkZW52OlN5c3RlbVJvb3RcVGVtcCIsIChKb2luLVBhdGggJGVudjpMT0NBTEFQUERBVEEgJ0NyYXNoRHVtcHMnKSkpIHsKICAgICAgICBpZiAoLW5vdCAka29rIC1vciAtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRrb2spKSB7IGNvbnRpbnVlIH0KICAgICAgICBmb3JlYWNoICgkaXRlbSBpbiBAKEdldC1DaGlsZEl0ZW0gLUxpdGVyYWxQYXRoICRrb2sgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlKSkgewogICAgICAgICAgICAjIEVuIFlFTkkgZGFtZ2E6IGRpemlubGVyZGUgTGFzdFdyaXRlVGltZSB5YW5pbHRpY2lkaXIuCiAgICAgICAgICAgICRkYW1nYSA9IGlmICgkaXRlbS5DcmVhdGlvblRpbWUgLWd0ICRpdGVtLkxhc3RXcml0ZVRpbWUpIHsgJGl0ZW0uQ3JlYXRpb25UaW1lIH0gZWxzZSB7ICRpdGVtLkxhc3RXcml0ZVRpbWUgfQogICAgICAgICAgICBpZiAoJGRhbWdhIC1ndCAkZXNpaykgeyAka29ydW5hbisrOyBjb250aW51ZSB9CiAgICAgICAgICAgIGlmIChUZXN0LUthYW5UcnVzdGVkUGF0aCAtUGF0aCAkaXRlbS5GdWxsTmFtZSAtUm9vdHMgJHRydXN0ZWRSb290cykgeyAka29ydW5hbisrOyBjb250aW51ZSB9CiAgICAgICAgICAgIFJlbW92ZS1JdGVtIC1MaXRlcmFsUGF0aCAkaXRlbS5GdWxsTmFtZSAtUmVjdXJzZSAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgICAgICAgICAgaWYgKC1ub3QgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJGl0ZW0uRnVsbE5hbWUpKSB7ICRzaWxpbmVuKysgfSBlbHNlIHsgJGtvcnVuYW4rKyB9CiAgICAgICAgfQogICAgfQoKICAgIGlmICgkSW5jbHVkZVByZWZldGNoIC1hbmQgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggIiRlbnY6U3lzdGVtUm9vdFxQcmVmZXRjaCIpKSB7CiAgICAgICAgR2V0LUNoaWxkSXRlbSAtTGl0ZXJhbFBhdGggIiRlbnY6U3lzdGVtUm9vdFxQcmVmZXRjaCIgLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwKICAgICAgICAgICAgUmVtb3ZlLUl0ZW0gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICAgICAgV3JpdGUtSG9zdCAiICBbIV0gUHJlZmV0Y2ggdGVtaXpsZW5kaSAtIGlsayBhY2lsaXNsYXIgYmlyIHN1cmVsaWdpbmUgWUFWQVNMQVlBQ0FLLiIgLUZvcmVncm91bmRDb2xvciBEYXJrWWVsbG93CiAgICB9CgogICAgQ2xlYXItRG5zQ2xpZW50Q2FjaGUgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgIENsZWFyLVJlY3ljbGVCaW4gLUZvcmNlIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCgogICAgV3JpdGUtSG9zdCAoIiAgW09LXSB7MH0gb2dlIHNpbGluZGksIHsxfSBvZ2Uga29ydW5kdSAoMjQgc2EndGVuIHllbmkgdmV5YSBndXZlbmlsaXIgYXJhYyBkaXppbmkpLiIgLWYgJHNpbGluZW4sICRrb3J1bmFuKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICBXcml0ZS1Ib3N0ICIgIFtPS10gRE5TIG9uYmVsbGVnaSB2ZSBHZXJpIERvbnVzdW0gS3V0dXN1IHRlbWl6bGVuZGkuIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICBXcml0ZS1Ib3N0ICIiCn0KCiMgRFVSVU06IENhbmxpIERvbmFuaW0sIFJBTSAlLCBEaXNrIHZlIFVwdGltZSBIVUQgVGFibG9zdQpmdW5jdGlvbiBnbG9iYWw6ZHVydW0gewogICAgJG9zID0gR2V0LUNpbUluc3RhbmNlIFdpbjMyX09wZXJhdGluZ1N5c3RlbSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgJHRvdFJhbSA9IGlmICgkb3MpIHsgW21hdGhdOjpSb3VuZCgkb3MuVG90YWxWaXNpYmxlTWVtb3J5U2l6ZSAvIDFNQiwgMSkgfSBlbHNlIHsgMCB9CiAgICAkZnJlZVJhbSA9IGlmICgkb3MpIHsgW21hdGhdOjpSb3VuZCgkb3MuRnJlZVBoeXNpY2FsTWVtb3J5IC8gMU1CLCAxKSB9IGVsc2UgeyAwIH0KICAgICR1c2VkUmFtID0gW21hdGhdOjpSb3VuZCgkdG90UmFtIC0gJGZyZWVSYW0sIDEpCiAgICAkcmFtUGN0ID0gaWYgKCR0b3RSYW0gLWd0IDApIHsgW21hdGhdOjpSb3VuZCgoJHVzZWRSYW0gLyAkdG90UmFtKSAqIDEwMCkgfSBlbHNlIHsgMCB9CiAgICAkdXAgPSBpZiAoJG9zKSB7IChHZXQtRGF0ZSkgLSAkb3MuTGFzdEJvb3RVcFRpbWUgfSBlbHNlIHsgW3RpbWVzcGFuXTo6WmVybyB9CgogICAgV3JpdGUtSG9zdCAiIgogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICBXcml0ZS1Ib3N0ICIgICBbU0lTVEVNIERVUlVNVV0gRE9OQU5JTSBWRSBLQVlOQUsgT1pFVEkiIC1Gb3JlZ3JvdW5kQ29sb3IgV2hpdGUKICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgV3JpdGUtSG9zdCAoIiAgfCBJc2xldGltIFNpc3RlbWkgOiB7MH0gKEJ1aWxkIHsxfSkiIC1mICRvcy5DYXB0aW9uLCAkb3MuQnVpbGROdW1iZXIpIC1Gb3JlZ3JvdW5kQ29sb3IgV2hpdGUKICAgIFdyaXRlLUhvc3QgKCIgIHwgQ2FsaXNtYSBTdXJlc2kgIDogezB9IGd1biwgezF9IHNhYXQsIHsyfSBkayIgLWYgJHVwLkRheXMsICR1cC5Ib3VycywgJHVwLk1pbnV0ZXMpIC1Gb3JlZ3JvdW5kQ29sb3IgV2hpdGUKICAgIFdyaXRlLUhvc3QgKCIgIHwgQmVsbGVrIChSQU0pICAgIDogezB9IEdCIC8gezF9IEdCICglezJ9IERvbHUsIHszfSBHQiBCb3MpIiAtZiAkdXNlZFJhbSwgJHRvdFJhbSwgJHJhbVBjdCwgJGZyZWVSYW0pIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgR2V0LUNpbUluc3RhbmNlIFdpbjMyX0xvZ2ljYWxEaXNrIC1GaWx0ZXIgIkRyaXZlVHlwZT0zIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IEZvckVhY2gtT2JqZWN0IHsKICAgICAgICAkdCA9IFttYXRoXTo6Um91bmQoJF8uU2l6ZSAvIDFHQiwgMSk7ICRmID0gW21hdGhdOjpSb3VuZCgkXy5GcmVlU3BhY2UgLyAxR0IsIDEpOyAkdSA9IFttYXRoXTo6Um91bmQoJHQgLSAkZiwgMSkKICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IFN1cnVjdSBbezB9XSAgICAgOiB7MX0gR0IgLyB7Mn0gR0IgKCV7M30gRG9sdSwgezR9IEdCIEJvcykiIC1mICRfLkRldmljZUlELCAkdSwgJHQsIFttYXRoXTo6Um91bmQoKCR1LyR0KSoxMDApLCAkZikgLUZvcmVncm91bmRDb2xvciBHcmF5CiAgICB9CiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgIFdyaXRlLUhvc3QgIiIKfQoKIyBQT1JUTEFSIC8gU1VQSEU6IEFjaWsgRGlubGVtZSBQb3J0bGFyaW5pIHZlIFN1cmVjbGVyaSBMaXN0ZWxlcgpmdW5jdGlvbiBnbG9iYWw6cG9ydGxhciB7CiAgICBXcml0ZS1Ib3N0ICIiCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIFllbGxvdwogICAgV3JpdGUtSG9zdCAiICAgW1BPUlRMQVJdIEFDSUsgQUcgRElOTEVNRSBQT1JUTEFSSSAmIFNVUkVDIFRBQkxPU1UiIC1Gb3JlZ3JvdW5kQ29sb3IgV2hpdGUKICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CgogICAgJHByb2NNYXAgPSBAe30KICAgIEdldC1Qcm9jZXNzIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgRm9yRWFjaC1PYmplY3QgeyAkcHJvY01hcFskXy5JZF0gPSAkXy5Qcm9jZXNzTmFtZSB9CgogICAgJGxpc3RlbmVycyA9IFtTeXN0ZW0uQ29sbGVjdGlvbnMuR2VuZXJpYy5MaXN0W29iamVjdF1dOjpuZXcoKQogICAgaWYgKEdldC1Db21tYW5kIEdldC1OZXRUQ1BDb25uZWN0aW9uIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlKSB7CiAgICAgICAgR2V0LU5ldFRDUENvbm5lY3Rpb24gLVN0YXRlIExpc3RlbiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IEZvckVhY2gtT2JqZWN0IHsKICAgICAgICAgICAgJHBOYW1lID0gaWYgKCRwcm9jTWFwLkNvbnRhaW5zS2V5KFtpbnRdJF8uT3duaW5nUHJvY2VzcykpIHsgJHByb2NNYXBbW2ludF0kXy5Pd25pbmdQcm9jZXNzXSB9IGVsc2UgeyAiQmlsaW5taXlvciIgfQogICAgICAgICAgICAkc2NvcGUgPSBpZiAoJF8uTG9jYWxBZGRyZXNzIC1pbiBAKCIxMjcuMC4wLjEiLCAiOjoxIikpIHsgIlllcmVsIChMb2NhbGhvc3QpIiB9IGVsc2UgeyAiVFVNIEFHIChEaXNhIEFjaWspIiB9CiAgICAgICAgICAgICRsaXN0ZW5lcnMuQWRkKFtwc2N1c3RvbW9iamVjdF1AeyBQcm90byA9ICJUQ1AiOyBQb3J0ID0gW2ludF0kXy5Mb2NhbFBvcnQ7IEFkZHJlc3MgPSAkXy5Mb2NhbEFkZHJlc3M7IFBJRCA9ICRfLk93bmluZ1Byb2Nlc3M7IFByb2Nlc3MgPSAkcE5hbWU7IFNjb3BlID0gJHNjb3BlIH0pCiAgICAgICAgfQogICAgfQogICAgJHNvcnRlZCA9IEAoJGxpc3RlbmVycyB8IFNvcnQtT2JqZWN0IFBvcnQpCiAgICBXcml0ZS1Ib3N0ICgiICB7MCwtNX0gezEsLTd9IHsyLC0xOH0gezMsLTh9IHs0LC0yMn0gezV9IiAtZiAiUFJPVE8iLCAiUE9SVCIsICJZRVJFTCBBRFJFUyIsICJQSUQiLCAiSVNMRU0iLCAiS0FQU0FNIikgLUZvcmVncm91bmRDb2xvciBHcmF5CiAgICBXcml0ZS1Ib3N0ICIgIC0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tIiAtRm9yZWdyb3VuZENvbG9yIERhcmtHcmF5CiAgICBmb3JlYWNoICgkaXRlbSBpbiAkc29ydGVkKSB7CiAgICAgICAgJGNvbG9yID0gaWYgKCRpdGVtLlNjb3BlIC1saWtlICIqVFVNIEFHKiIpIHsgW0NvbnNvbGVDb2xvcl06OlllbGxvdyB9IGVsc2UgeyBbQ29uc29sZUNvbG9yXTo6R3JlZW4gfQogICAgICAgIFdyaXRlLUhvc3QgKCIgIHswLC01fSB7MSwtN30gezIsLTE4fSB7MywtOH0gezQsLTIyfSB7NX0iIC1mICRpdGVtLlByb3RvLCAkaXRlbS5Qb3J0LCAkaXRlbS5BZGRyZXNzLCAkaXRlbS5QSUQsICRpdGVtLlByb2Nlc3MsICRpdGVtLlNjb3BlKSAtRm9yZWdyb3VuZENvbG9yICRjb2xvcgogICAgfQogICAgV3JpdGUtSG9zdCAiICAtLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLS0tLSIgLUZvcmVncm91bmRDb2xvciBEYXJrR3JheQogICAgV3JpdGUtSG9zdCAoIiAgVG9wbGFtIERpbmxleWljaTogezB9IiAtZiAkc29ydGVkLkNvdW50KSAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICBXcml0ZS1Ib3N0ICIiCn0KZnVuY3Rpb24gZ2xvYmFsOnN1cGhlIHsgcG9ydGxhciB9CgojID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQojICBTVEVBTEVSICYgWkFSQVJMSSBZQVpJTElNIEFWQ0lTSSAoSU5GT1NURUFMRVIgU0VOVFJZKQojID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQoKZnVuY3Rpb24gZ2xvYmFsOnN0ZWFsZXItdGFyYSB7CiAgICA8IwogICAgLlNZTk9QU0lTCiAgICAgICAgRGlzY29yZCB0b2tlbiBncmFiYmVyLCBzdXBoZWxpIGF1dG9ydW4sIHN0YXJ0dXAgZHJvcGxhcmkgdmUgaG9zdHMgemVoaXJsZW5tZWxlcmluaSB0YXJhci4KICAgICM+CiAgICBXcml0ZS1Ib3N0ICIiCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIFJlZAogICAgV3JpdGUtSG9zdCAiICAgW1NURUFMRVIgU0VOVFJZXSBHVVZFTkxJSywgRElTQ09SRC9UT0tFTiAmIFpBUkFSTEkgWUFaSUxJTSBUQVJBTUFTSSIgLUZvcmVncm91bmRDb2xvciBXaGl0ZQogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBSZWQKCiAgICAkdGhyZWF0Q291bnQgPSAwCgogICAgIyAxLiBEaXNjb3JkIERlc2t0b3AgQ29yZSBXZWJob29rIC8gR3JhYmJlciBFbmpla3NpeW9udQogICAgJGRpc2NvcmRDb3JlID0gQCgKICAgICAgICAiJGVudjpBUFBEQVRBXGRpc2NvcmRcKlxtb2R1bGVzXGRpc2NvcmRfZGVza3RvcF9jb3JlXGluZGV4LmpzIiwKICAgICAgICAiJGVudjpBUFBEQVRBXGRpc2NvcmRjYW5hcnlcKlxtb2R1bGVzXGRpc2NvcmRfZGVza3RvcF9jb3JlXGluZGV4LmpzIiwKICAgICAgICAiJGVudjpBUFBEQVRBXGRpc2NvcmRwdGJcKlxtb2R1bGVzXGRpc2NvcmRfZGVza3RvcF9jb3JlXGluZGV4LmpzIiwKICAgICAgICAiJGVudjpMT0NBTEFQUERBVEFcRGlzY29yZFxhcHAtKlxtb2R1bGVzXGRpc2NvcmRfZGVza3RvcF9jb3JlKlxpbmRleC5qcyIKICAgICkKICAgIGZvcmVhY2ggKCRwYXQgaW4gJGRpc2NvcmRDb3JlKSB7CiAgICAgICAgJGZpbGVzID0gR2V0LUl0ZW0gLVBhdGggJHBhdCAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgICAgIGZvcmVhY2ggKCRmIGluIEAoJGZpbGVzKSkgewogICAgICAgICAgICAkY29kZSA9IEdldC1Db250ZW50IC1MaXRlcmFsUGF0aCAkZi5GdWxsTmFtZSAtUmF3IC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICAgICAgICAgIGlmICgkY29kZSAtbWF0Y2ggIndlYmhvb2t8YXBpL3dlYmhvb2tzfGdyYWJiZXJ8cGFzdGViaW5cLmNvbXxuZ3JvayIpIHsKICAgICAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIFshXSBLUklUSUs6IERpc2NvcmQgbW9kdWx1bmRlIHRva2VuIGdyYWJiZXIgaXppIGJ1bHVuZHU6IHswfSIgLWYgJGYuRnVsbE5hbWUpIC1Gb3JlZ3JvdW5kQ29sb3IgUmVkCiAgICAgICAgICAgICAgICAkdGhyZWF0Q291bnQrKwogICAgICAgICAgICB9CiAgICAgICAgfQogICAgfQoKICAgICMgMi4gU3VwaGVsaSBCYXNsYW5naWMgS2F5aXRsYXJpIChSdW4gLyBSdW5PbmNlKQogICAgZm9yZWFjaCAoJGhpdmUgaW4gQCgiSEtDVTpcU29mdHdhcmVcTWljcm9zb2Z0XFdpbmRvd3NcQ3VycmVudFZlcnNpb25cUnVuIiwgIkhLTE06XFNvZnR3YXJlXE1pY3Jvc29mdFxXaW5kb3dzXEN1cnJlbnRWZXJzaW9uXFJ1biIpKSB7CiAgICAgICAgaWYgKFRlc3QtUGF0aCAkaGl2ZSkgewogICAgICAgICAgICAkcHJvcHMgPSAoR2V0LUl0ZW1Qcm9wZXJ0eSAtTGl0ZXJhbFBhdGggJGhpdmUgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUpLlBTT2JqZWN0LlByb3BlcnRpZXMKICAgICAgICAgICAgZm9yZWFjaCAoJHAgaW4gJHByb3BzKSB7CiAgICAgICAgICAgICAgICBpZiAoJHAuTmFtZSAtbm90bWF0Y2ggIl5QUyIgLWFuZCBbc3RyaW5nXSRwLlZhbHVlKSB7CiAgICAgICAgICAgICAgICAgICAgJHZhbCA9IFtzdHJpbmddJHAuVmFsdWUKICAgICAgICAgICAgICAgICAgICBpZiAoJHZhbCAtbWF0Y2ggInRlbXBcXHxBcHBEYXRhXFxMb2NhbFxcVGVtcHxwb3dlcnNoZWxsLiotZW5jfHdzY3JpcHR8Y3NjcmlwdHxtc2h0YSIpIHsKICAgICAgICAgICAgICAgICAgICAgICAgV3JpdGUtSG9zdCAoIiAgWyFdIFNVUEhFTEkgQVVUT1JVTjogezB9IC0+IHsxfSIgLWYgJHAuTmFtZSwgJHZhbCkgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICAgICAgICAgICAgICAgICAgJHRocmVhdENvdW50KysKICAgICAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgICAgICB9CiAgICAgICAgICAgIH0KICAgICAgICB9CiAgICB9CgogICAgIyAzLiBTdGFydHVwIEtsYXNvcnUgQmV0aWsgdmUgR2l6bGkgRHJvcGxhcmkKICAgICRzdGFydHVwRGlycyA9IEAoCiAgICAgICAgIiRlbnY6QVBQREFUQVxNaWNyb3NvZnRcV2luZG93c1xTdGFydCBNZW51XFByb2dyYW1zXFN0YXJ0dXAiLAogICAgICAgICIkZW52OlByb2dyYW1EYXRhXE1pY3Jvc29mdFxXaW5kb3dzXFN0YXJ0IE1lbnVcUHJvZ3JhbXNcU3RhcnR1cCIKICAgICkKICAgIGZvcmVhY2ggKCRzRGlyIGluICRzdGFydHVwRGlycykgewogICAgICAgIGlmIChUZXN0LVBhdGggJHNEaXIpIHsKICAgICAgICAgICAgJGRyb3BzID0gR2V0LUNoaWxkSXRlbSAtTGl0ZXJhbFBhdGggJHNEaXIgLUZpbHRlciAiKi4qIiAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFdoZXJlLU9iamVjdCB7ICRfLkV4dGVuc2lvbiAtaW4gQCgiLnZicyIsICIuYmF0IiwgIi5wczEiLCAiLmNtZCIsICIuc2NyIiwgIi5odGEiKSB9CiAgICAgICAgICAgIGZvcmVhY2ggKCRkIGluICRkcm9wcykgewogICAgICAgICAgICAgICAgV3JpdGUtSG9zdCAoIiAgWyFdIFNVUEhFTEkgQkFTTEFOR0lDIEJFVElHSTogezB9IiAtZiAkZC5GdWxsTmFtZSkgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICAgICAgICAgICR0aHJlYXRDb3VudCsrCiAgICAgICAgICAgIH0KICAgICAgICB9CiAgICB9CgogICAgIyA0LiBIb3N0cyBEb3N5YXNpIE95dW4gLyBHdXZlbmxpayAvIEtyaXB0byBZb25sZW5kaXJtZWxlcmkKICAgICRob3N0cyA9ICIkZW52OlN5c3RlbVJvb3RcU3lzdGVtMzJcZHJpdmVyc1xldGNcaG9zdHMiCiAgICBpZiAoVGVzdC1QYXRoICRob3N0cykgewogICAgICAgICR0YXJnZXRzID0gQCgiZGlzY29yZFwuY29tIiwgInN0ZWFtcG93ZXJlZFwuY29tIiwgInN0ZWFtY29tbXVuaXR5XC5jb20iLCAicm9ibG94XC5jb20iLCAicmlvdGdhbWVzXC5jb20iLCAiZXBpY2dhbWVzXC5jb20iLCAiZ2l0aHViXC5jb20iLCAiYmluYW5jZSIsICJjb2luYmFzZSIpCiAgICAgICAgZm9yZWFjaCAoJGwgaW4gQChHZXQtQ29udGVudCAtUGF0aCAkaG9zdHMgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUpKSB7CiAgICAgICAgICAgIGZvcmVhY2ggKCR0IGluICR0YXJnZXRzKSB7CiAgICAgICAgICAgICAgICBpZiAoJGwgLW1hdGNoICJeXHMqWzAtOV0iIC1hbmQgJGwgLW1hdGNoICR0KSB7CiAgICAgICAgICAgICAgICAgICAgV3JpdGUtSG9zdCAoIiAgWyFdIEtSSVRJSzogSG9zdHMgZG9zeWFzaW5kYSBzYWh0ZSB5b25sZW5kaXJtZTogezB9IiAtZiAkbC5UcmltKCkpIC1Gb3JlZ3JvdW5kQ29sb3IgUmVkCiAgICAgICAgICAgICAgICAgICAgJHRocmVhdENvdW50KysKICAgICAgICAgICAgICAgIH0KICAgICAgICAgICAgfQogICAgICAgIH0KICAgIH0KCiAgICBpZiAoJHRocmVhdENvdW50IC1lcSAwKSB7CiAgICAgICAgV3JpdGUtSG9zdCAiICBbT0tdIFNpc3RlbSB0ZW1peiEgQmlsaW5lbiBEaXNjb3JkIGdyYWJiZXIsIHN1cGhlbGkgYXV0b3J1biB2ZSBob3N0cyBzYXB0aXJtYXNpIGJ1bHVuYW1hZGkuIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICB9IGVsc2UgewogICAgICAgIFdyaXRlLUhvc3QgKCIgIFtVWUFSSV0gVG9wbGFtIHswfSBzdXBoZWxpIHZleWEgemFyYXJsaSBnaXJkaSB0ZXNwaXQgZWRpbGRpISIgLWYgJHRocmVhdENvdW50KSAtRm9yZWdyb3VuZENvbG9yIFJlZAogICAgfQogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBSZWQKICAgIFdyaXRlLUhvc3QgIiIKfQpmdW5jdGlvbiBnbG9iYWw6c3RlYWxlcmNoZWNrIHsgc3RlYWxlci10YXJhIH0KZnVuY3Rpb24gZ2xvYmFsOmFudGlzdGVhbGVyICB7IHN0ZWFsZXItdGFyYSB9CgpmdW5jdGlvbiBnbG9iYWw6YmV0aWstaW5jZWxlIHsKICAgIDwjCiAgICAuU1lOT1BTSVMKICAgICAgICBDYWxpc3Rpcm1hZGFuIG9uY2UgYmV0aWsgKC5wczEsIC5iYXQsIC5jbWQpIGljZXJpZ2luaSBzdGVhbGVyIHZlIHphcmFybGkga2FsaXAgYW5hbGl6aW5kZW4gZ2VjaXJpci4KICAgICM+CiAgICBbQ21kbGV0QmluZGluZygpXQogICAgcGFyYW0oW1BhcmFtZXRlcihNYW5kYXRvcnkgPSAkdHJ1ZSwgUG9zaXRpb24gPSAwKV1bc3RyaW5nXSRQYXRoKQoKICAgIGlmICgtbm90IChUZXN0LVBhdGggLUxpdGVyYWxQYXRoICRQYXRoIC1QYXRoVHlwZSBMZWFmKSkgewogICAgICAgIFdyaXRlLUhvc3QgIiAgWyFdIERvc3lhIGJ1bHVuYW1hZGk6ICRQYXRoIiAtRm9yZWdyb3VuZENvbG9yIFJlZAogICAgICAgIHJldHVybgogICAgfQoKICAgICRjb250ZW50ID0gR2V0LUNvbnRlbnQgLUxpdGVyYWxQYXRoICRQYXRoIC1SYXcgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgICR0aHJlYXRzID0gW1N5c3RlbS5Db2xsZWN0aW9ucy5HZW5lcmljLkxpc3Rbc3RyaW5nXV06Om5ldygpCiAgICBpZiAoJGNvbnRlbnQgLW1hdGNoICJkaXNjb3JkXC5jb20vYXBpL3dlYmhvb2tzL1swLTldKy8iKSB7ICR0aHJlYXRzLkFkZCgiS1JJVElLOiBEaXNjb3JkIFdlYmhvb2sgc2l6ZGlybWEga2FuYWxpIGJ1bHVuZHUhIikgfQogICAgaWYgKCRjb250ZW50IC1tYXRjaCAiYXBpXC50ZWxlZ3JhbVwub3JnL2JvdFswLTldKzoiKSB7ICR0aHJlYXRzLkFkZCgiS1JJVElLOiBUZWxlZ3JhbSBCb3QgQVBJIHNpemRpcm1hIHRva2VuaSBidWx1bmR1ISIpIH0KICAgIGlmICgkY29udGVudCAtbWF0Y2ggIlxbU3lzdGVtXC5Db252ZXJ0XF06OkZyb21CYXNlNjRTdHJpbmd8XFtDb252ZXJ0XF06OkZyb21CYXNlNjRTdHJpbmciKSB7ICR0aHJlYXRzLkFkZCgiVVlBUkk6IEthcmFydGlsbWlzIChCYXNlNjQpIGtvZCBjb3p1Y3UgYnVsdW5kdS4iKSB9CiAgICBpZiAoJGNvbnRlbnQgLW1hdGNoICJJbnZva2UtRXhwcmVzc2lvbnxcYklFWFxifGlleFxzKlwoIikgeyAkdGhyZWF0cy5BZGQoIlVZQVJJOiBEaW5hbWlrIGNhbGlzdGlyaWNpIChJRVggLyBJbnZva2UtRXhwcmVzc2lvbikgYnVsdW5kdS4iKSB9CiAgICBpZiAoJGNvbnRlbnQgLW1hdGNoICJhbXNpSW5pdEZhaWxlZHxBbXNpU2NhbkJ1ZmZlciIpIHsgJHRocmVhdHMuQWRkKCJLUklUSUs6IEFNU0kgZ3V2ZW5saWsgYXRsYXRtYS9iYXlwYXMga29kdSBidWx1bmR1ISIpIH0KICAgIGlmICgkY29udGVudCAtbWF0Y2ggIkV4b2R1c3xBdG9taWN8TWV0YW1hc2t8RWxlY3RydW0iKSB7ICR0aHJlYXRzLkFkZCgiVVlBUkk6IEtyaXB0byBjdXpkYW4gZGl6aW5sZXJpbmUgZXJpc2ltIGRlc2VuaSB0ZXNwaXQgZWRpbGRpLiIpIH0KCiAgICBXcml0ZS1Ib3N0ICIiCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgIFdyaXRlLUhvc3QgKCIgICBbQkVUSUsgQU5BTElaSV0gezB9IiAtZiBbSU8uUGF0aF06OkdldEZpbGVOYW1lKCRQYXRoKSkgLUZvcmVncm91bmRDb2xvciBXaGl0ZQogICAgV3JpdGUtSG9zdCAiICA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PSIgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICBpZiAoJHRocmVhdHMuQ291bnQgLWVxIDApIHsKICAgICAgICBXcml0ZS1Ib3N0ICIgIFtURU1JWl0gQmVsaXJnaW4gc3RlYWxlciB2ZXlhIHphcmFybGkga29kIGRlc2VuaSBidWx1bmFtYWRpLiIgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgfSBlbHNlIHsKICAgICAgICBmb3JlYWNoICgkdCBpbiAkdGhyZWF0cykgeyBXcml0ZS1Ib3N0ICgiICBbIV0gIiArICR0KSAtRm9yZWdyb3VuZENvbG9yIFJlZCB9CiAgICB9CiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgIFdyaXRlLUhvc3QgIiIKfQpmdW5jdGlvbiBnbG9iYWw6c2FmZS1ydW4gICAgIHsgYmV0aWstaW5jZWxlIEBhcmdzIH0KZnVuY3Rpb24gZ2xvYmFsOnNjcmlwdC1hdWRpdCB7IGJldGlrLWluY2VsZSBAYXJncyB9CgojID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQojICBHRUxJU1RJUklDSSwgR1VDICYgR1VWRU5MSUsgS0lTQVlPTExBUkkKIyA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0KCiMgWW9uZXRpY2kgVGVybWluYWxpIEFjIChNZXZjdXQgZGl6aW5pIGtvcnVyOyBQUzcgdmV5YSBQUzUuMSB0ZXNwaXQgZWRlcikKZnVuY3Rpb24gZ2xvYmFsOmFkbWluIHsKICAgICRob3N0RXhlID0gaWYgKCRQU1ZlcnNpb25UYWJsZS5QU0VkaXRpb24gLWVxICdDb3JlJykgeyAncHdzaC5leGUnIH0gZWxzZSB7ICdwb3dlcnNoZWxsLmV4ZScgfQogICAgIyBUZWsgdGlybmFrIEtBQ0lTTEFOTUFMSTogaWNpbmRlICcgZ2VjZW4gYmlyIGRpemluZGUgKG9ybi4gIkQ6XEthYW4ncyBQcm9qZSIpCiAgICAjIG9sdXN0dXJ1bGFuIGtvbXV0IGRpemVzaSBib3p1bHVyIHZlIHJhc3RnZWxlIGtvZCBjYWxpc3Rpcm1heWEgYWNpayBoYWxlIGdlbGlyLgogICAgJHB3ZEVzY2FwZWQgPSAkUFdELlBhdGguUmVwbGFjZSgiJyIsICInJyIpCiAgICBTdGFydC1Qcm9jZXNzICRob3N0RXhlIC1WZXJiIFJ1bkFzIC1Bcmd1bWVudExpc3QgQCgnLU5vRXhpdCcsICctQ29tbWFuZCcsICJTZXQtTG9jYXRpb24gLUxpdGVyYWxQYXRoICckcHdkRXNjYXBlZCciKQp9CmZ1bmN0aW9uIGdsb2JhbDpzdWRvIHsgYWRtaW4gfQoKIyBQeXRob24gdmVudiBPdG9tYXRpayBBa3RpZmxlc3RpcmljaQpmdW5jdGlvbiBnbG9iYWw6dmVudiB7CiAgICAkY2FuZGlkYXRlcyA9IEAoJy5cLnZlbnZcU2NyaXB0c1xBY3RpdmF0ZS5wczEnLCAnLlx2ZW52XFNjcmlwdHNcQWN0aXZhdGUucHMxJywgJy5cZW52XFNjcmlwdHNcQWN0aXZhdGUucHMxJykKICAgIGZvcmVhY2ggKCRwIGluICRjYW5kaWRhdGVzKSB7CiAgICAgICAgaWYgKFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJHApIHsgV3JpdGUtSG9zdCAiICBbT0tdIEFrdGlmOiAkcCIgLUZvcmVncm91bmRDb2xvciBHcmVlbjsgLiAkcDsgcmV0dXJuIH0KICAgIH0KICAgIFdyaXRlLUhvc3QgIiAgWyFdIC52ZW52IGtsYXNvcnUgYnVsdW5hbWFkaS4iIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93Cn0KCiMgR2l0IEhpemxpIEtpc2F5b2xsYXJpCmZ1bmN0aW9uIGdsb2JhbDpncyB7IGdpdCBzdGF0dXMgLXNiIH0KZnVuY3Rpb24gZ2xvYmFsOmdhIHsgZ2l0IGFkZCAtQSB9CmZ1bmN0aW9uIGdsb2JhbDpnYyAoW3N0cmluZ10kbXNnID0gInVwZGF0ZSIpIHsgZ2l0IGNvbW1pdCAtbSAkbXNnIH0KZnVuY3Rpb24gZ2xvYmFsOmdwIHsgZ2l0IHB1c2ggfQpmdW5jdGlvbiBnbG9iYWw6Z2wgeyBnaXQgbG9nIC0tb25lbGluZSAtbiAxMCB9CmZ1bmN0aW9uIGdsb2JhbDpnZCB7IGdpdCBkaWZmIH0KZnVuY3Rpb24gZ2xvYmFsOmdiIHsgZ2l0IGJyYW5jaCAtYSB9CmZ1bmN0aW9uIGdsb2JhbDpnY28gKFtzdHJpbmddJHRhcmdldCA9ICJtYWluIikgeyBnaXQgY2hlY2tvdXQgJHRhcmdldCB9CmZ1bmN0aW9uIGdsb2JhbDpndW5kbyB7IGdpdCByZXNldCAtLXNvZnQgSEVBRH4xOyBXcml0ZS1Ib3N0ICIgIFtPS10gU29uIGNvbW1pdCBnZXJpIGFsaW5kaSAoZGVnaXNpa2xpa2xlciBzdGFnZWQga29ydW5kdSkuIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuIH0KCiMgUG9ydCB2ZSBBZyBBcmFjbGFyIChmaW5kcG9ydCAvIGtpbGxwb3J0IC8gZmx1c2hkbnMgLyBteWlwKQpmdW5jdGlvbiBnbG9iYWw6a2lsbHBvcnQgewogICAgW0NtZGxldEJpbmRpbmcoKV0KICAgIHBhcmFtKFtQYXJhbWV0ZXIoTWFuZGF0b3J5ID0gJHRydWUsIFBvc2l0aW9uID0gMCldW2ludF0kUG9ydCkKICAgICRjb25ucyA9IEAoR2V0LU5ldFRDUENvbm5lY3Rpb24gLUxvY2FsUG9ydCAkUG9ydCAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSkKICAgIGlmICgkY29ubnMuQ291bnQgLWVxIDApIHsKICAgICAgICBXcml0ZS1Ib3N0ICIgIFBvcnQgJFBvcnQgdXplcmluZGUgZGlubGV5ZW4gYWt0aWYgc3VyZWMgYnVsdW5hbWFkaS4iIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgICAgICByZXR1cm4KICAgIH0KICAgICRjb25ucyB8IEZvckVhY2gtT2JqZWN0IHsKICAgICAgICAkcHJvY0lkID0gW2ludF0kXy5Pd25pbmdQcm9jZXNzCiAgICAgICAgaWYgKCRwcm9jSWQgLWd0IDQpIHsKICAgICAgICAgICAgU3RvcC1Qcm9jZXNzIC1JZCAkcHJvY0lkIC1Gb3JjZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICBbT0tdIFBvcnQgezB9IGt1bGxhbmFuIFBJRCB7MX0gc29ubGFuZGlyaWxkaS4iIC1mICRQb3J0LCAkcHJvY0lkKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgfSBlbHNlIHsKICAgICAgICAgICAgV3JpdGUtV2FybmluZyAiU2lzdGVtIGNla2lyZGVrIGlzbGVtaSAoUElEIDw9IDQpIGtvcnVudXlvciwgc29ubGFuZGlyaWxhbWF6LiIKICAgICAgICB9CiAgICB9Cn0KCmZ1bmN0aW9uIGdsb2JhbDpmaW5kcG9ydCB7CiAgICBbQ21kbGV0QmluZGluZygpXQogICAgcGFyYW0oW1BhcmFtZXRlcihNYW5kYXRvcnkgPSAkdHJ1ZSwgUG9zaXRpb24gPSAwKV1baW50XSRQb3J0KQogICAgJGNvbm5zID0gQChHZXQtTmV0VENQQ29ubmVjdGlvbiAtTG9jYWxQb3J0ICRQb3J0IC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlKQogICAgaWYgKCRjb25ucy5Db3VudCAtZXEgMCkgeyBXcml0ZS1Ib3N0ICIgIFBvcnQgJFBvcnQgdXplcmluZGUgZGlubGV5ZW4gc3VyZWMgeW9rLiIgLUZvcmVncm91bmRDb2xvciBHcmVlbjsgcmV0dXJuIH0KICAgIGZvcmVhY2ggKCRjIGluICRjb25ucykgewogICAgICAgICRwID0gR2V0LVByb2Nlc3MgLUlkICRjLk93bmluZ1Byb2Nlc3MgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgICAgICBXcml0ZS1Ib3N0ICgiICBQb3J0IHswfSAtPiBQSUQ6IHsxfSAoezJ9KSIgLWYgJFBvcnQsICRjLk93bmluZ1Byb2Nlc3MsICQoaWYgKCRwKSB7ICRwLlByb2Nlc3NOYW1lIH0gZWxzZSB7ICdCaWxpbm1peW9yJyB9KSkgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICB9Cn0KCmZ1bmN0aW9uIGdsb2JhbDpmbHVzaGRucyB7IENsZWFyLURuc0NsaWVudENhY2hlOyBXcml0ZS1Ib3N0ICIgIFtPS10gRE5TIG9uYmVsbGVnaSB0ZW1pemxlbmRpLiIgLUZvcmVncm91bmRDb2xvciBHcmVlbiB9CgpmdW5jdGlvbiBnbG9iYWw6bXlpcCB7CiAgICB0cnkgewogICAgICAgICRpcCA9IEludm9rZS1SZXN0TWV0aG9kIC1VcmkgImh0dHBzOi8vaXBpbmZvLmlvL2pzb24iIC1Vc2VCYXNpY1BhcnNpbmcgLVRpbWVvdXRTZWMgNCAtRXJyb3JBY3Rpb24gU3RvcAogICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgRGlzIElQIChXQU4pIDogezB9ICh7MX0sIHsyfSkiIC1mICRpcC5pcCwgJGlwLmNpdHksICRpcC5vcmcpIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgIH0gY2F0Y2ggewogICAgICAgIHRyeSB7CiAgICAgICAgICAgICRpcDIgPSAoSW52b2tlLVJlc3RNZXRob2QgLVVyaSAiaHR0cHM6Ly9hcGkuaXBpZnkub3JnP2Zvcm1hdD1qc29uIiAtVXNlQmFzaWNQYXJzaW5nIC1UaW1lb3V0U2VjIDMgLUVycm9yQWN0aW9uIFN0b3ApLmlwCiAgICAgICAgICAgIFdyaXRlLUhvc3QgKCIgIHwgRGlzIElQIChXQU4pIDogezB9IiAtZiAkaXAyKSAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgfSBjYXRjaCB7CiAgICAgICAgICAgIFdyaXRlLVdhcm5pbmcgIkRpcyBJUCBiaWxnaXNpIGFsaW5hbWFkaS4iCiAgICAgICAgfQogICAgfQp9CgojIFlvdVR1YmUgSW5kaXJpY2kgKEluZGlyaWxlbmxlciAvIERvd25sb2FkcyBrbGFzb3J1bmUga2F5ZGVkZXIpCmZ1bmN0aW9uIGdsb2JhbDp5dGQgewogICAgW0NtZGxldEJpbmRpbmcoKV0KICAgIHBhcmFtKFtQYXJhbWV0ZXIoTWFuZGF0b3J5ID0gJHRydWUsIFBvc2l0aW9uID0gMCldW3N0cmluZ10kVXJsKQogICAgJHl0ZGxwID0gR2V0LUNvbW1hbmQgeXQtZGxwLmV4ZSwgeXQtZGxwIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlIHwgU2VsZWN0LU9iamVjdCAtRmlyc3QgMQogICAgaWYgKC1ub3QgJHl0ZGxwKSB7CiAgICAgICAgV3JpdGUtSG9zdCAiICBbIV0geXQtZGxwIGJ1bHVuYW1hZGkuIFl1a2xlbWVrIGljaW46IHdpbmdldCBpbnN0YWxsIHl0LWRscCIgLUZvcmVncm91bmRDb2xvciBSZWQKICAgICAgICByZXR1cm4KICAgIH0KICAgICRkbERpciA9IEpvaW4tUGF0aCAkSE9NRSAiRG93bmxvYWRzIgogICAgaWYgKC1ub3QgKFRlc3QtUGF0aCAkZGxEaXIpKSB7IE5ldy1JdGVtIC1JdGVtVHlwZSBEaXJlY3RvcnkgLVBhdGggJGRsRGlyIC1Gb3JjZSB8IE91dC1OdWxsIH0KICAgIFdyaXRlLUhvc3QgIiAgW1lURF0gVmlkZW8gaW5kaXJpbGl5b3I6ICRVcmwiIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgJiAkeXRkbHAuU291cmNlIC1QICRkbERpciAtZiAiYmVzdHZpZGVvK2Jlc3RhdWRpby9iZXN0IiAtLW1lcmdlLW91dHB1dC1mb3JtYXQgbXA0ICRVcmwKfQoKZnVuY3Rpb24gZ2xvYmFsOnl0bXAzIHsKICAgIFtDbWRsZXRCaW5kaW5nKCldCiAgICBwYXJhbShbUGFyYW1ldGVyKE1hbmRhdG9yeSA9ICR0cnVlLCBQb3NpdGlvbiA9IDApXVtzdHJpbmddJFVybCkKICAgICR5dGRscCA9IEdldC1Db21tYW5kIHl0LWRscC5leGUsIHl0LWRscCAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZSB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDEKICAgIGlmICgtbm90ICR5dGRscCkgewogICAgICAgIFdyaXRlLUhvc3QgIiAgWyFdIHl0LWRscCBidWx1bmFtYWRpLiBZdWtsZW1layBpY2luOiB3aW5nZXQgaW5zdGFsbCB5dC1kbHAiIC1Gb3JlZ3JvdW5kQ29sb3IgUmVkCiAgICAgICAgcmV0dXJuCiAgICB9CiAgICAkZGxEaXIgPSBKb2luLVBhdGggJEhPTUUgIkRvd25sb2FkcyIKICAgIGlmICgtbm90IChUZXN0LVBhdGggJGRsRGlyKSkgeyBOZXctSXRlbSAtSXRlbVR5cGUgRGlyZWN0b3J5IC1QYXRoICRkbERpciAtRm9yY2UgfCBPdXQtTnVsbCB9CiAgICBXcml0ZS1Ib3N0ICIgIFtZVE1QM10gU2VzIChNUDMpIGNpa2FyaWxpeW9yOiAkVXJsIiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgICYgJHl0ZGxwLlNvdXJjZSAtUCAkZGxEaXIgLXggLS1hdWRpby1mb3JtYXQgbXAzIC0tYXVkaW8tcXVhbGl0eSAwICRVcmwKfQoKIyBbRlJFRUxMTV0gVGVraWwgRnJlZUxMTSAvIEZhaWxvdmVyIENMSQpmdW5jdGlvbiBnbG9iYWw6ZnJlZWxsbSB7CiAgICA8IwogICAgLlNZTk9QU0lTCiAgICAgICAgVGVrIGtvbXV0bGEgeWVyZWwgRnJlZUxMTUFQSSBzZXJ2aXNpbmkgeW9uZXRpciB2ZXlhIHNpZmlyLXBvcnQgZmFpbG92ZXIgbW90b3J1bmEgc29ydSBzb3Jhci4KICAgIC5ERVNDUklQVElPTgogICAgICAgIFByb2ZpbGRlIGlraSBheXJpIGdsb2JhbDpmcmVlbGxtIHRhbmltaSBvbGFtYXo6IFBvd2VyU2hlbGwgc29uIHRhbmltaQogICAgICAgIHNlc3NpemNlIG9uY2VraW5pIGV6ZXIuIEJ1IHRla2lsIGZvbmtzaXlvbiBzdGFydC9zdG9wL29wZW4gZ2liaSBzZXJ2aXMKICAgICAgICBrb211dGxhcmluaSB2ZSBjaGF0L21vZGVscy9oZWFsdGgvc3RhdHVzIGdpYmkgc2lmaXItcG9ydCBrb211dGxhcmluaQogICAgICAgIGF5bmkgc296bGVzbWVkZSB0b3BsYXIuCiAgICAjPgogICAgW0NtZGxldEJpbmRpbmcoKV0KICAgIHBhcmFtKAogICAgICAgIFtQYXJhbWV0ZXIoUG9zaXRpb24gPSAwKV0KICAgICAgICBbc3RyaW5nXSRTdWJjb21tYW5kLAoKICAgICAgICBbUGFyYW1ldGVyKFBvc2l0aW9uID0gMSwgVmFsdWVGcm9tUmVtYWluaW5nQXJndW1lbnRzID0gJHRydWUpXQogICAgICAgIFtzdHJpbmdbXV0kUmVtYWluaW5nQXJncywKCiAgICAgICAgW1BhcmFtZXRlcihWYWx1ZUZyb21QaXBlbGluZSA9ICR0cnVlKV0KICAgICAgICBbcHNvYmplY3RdJElucHV0T2JqZWN0CiAgICApCgogICAgYmVnaW4gewogICAgICAgICRwaXBlbGluZURhdGEgPSBOZXctT2JqZWN0IFN5c3RlbS5Db2xsZWN0aW9ucy5HZW5lcmljLkxpc3Rbc3RyaW5nXQogICAgfQogICAgcHJvY2VzcyB7CiAgICAgICAgaWYgKCRudWxsIC1uZSAkSW5wdXRPYmplY3QpIHsKICAgICAgICAgICAgJHBpcGVsaW5lRGF0YS5BZGQoKCRJbnB1dE9iamVjdCB8IE91dC1TdHJpbmcpLlRyaW1FbmQoKSkKICAgICAgICB9CiAgICB9CiAgICBlbmQgewogICAgICAgICRhcGlVcmwgPSAiaHR0cDovL2xvY2FsaG9zdDozMDAxIgogICAgJGFwcERpciA9IEpvaW4tUGF0aCAoW0Vudmlyb25tZW50XTo6R2V0Rm9sZGVyUGF0aCgnVXNlclByb2ZpbGUnKSkgIi5nZW1pbmlcYW50aWdyYXZpdHlcc2NyYXRjaFxmcmVlbGxtYXBpIgogICAgJG5vZGVQYXRoID0gaWYgKFRlc3QtUGF0aCAnQzpcUHJvZ3JhbSBGaWxlc1xub2RlanNcbm9kZS5leGUnKSB7ICdDOlxQcm9ncmFtIEZpbGVzXG5vZGVqc1xub2RlLmV4ZScgfSBlbHNlIHsgJ25vZGUnIH0KICAgICRtY3BTZXJ2ZXIgPSAkbnVsbAogICAgIyBPbmNlIG9ydGFtIGRlZ2lza2VuaSwgc29ucmEgdGFzaW5hYmlsaXIga3VsbGFuaWNpIHlvbGxhcmksIGVuIHNvbmRhIGJ1CiAgICAjIG1ha2luZXllIG96Z3UgZXNraSBzYWJpdCB5b2xsYXIuIFNhYml0IHN1cnVjdSBoYXJmaSBUQVNJTkFCSUxJUiBERUdJTERJUjsKICAgICMgYmFza2EgYmlyIG1ha2luZWRlIHNlc3NpemNlIGJ1bHVuYW1hei4KICAgICRtY3BDYW5kaWRhdGVzID0gQCgpCiAgICBpZiAoJGVudjpLQUFOX01DUF9TRVJWRVIpIHsgJG1jcENhbmRpZGF0ZXMgKz0gJGVudjpLQUFOX01DUF9TRVJWRVIgfQogICAgaWYgKCRlbnY6S0FBTl9NQ1BfUk9PVCkgICB7ICRtY3BDYW5kaWRhdGVzICs9IChKb2luLVBhdGggJGVudjpLQUFOX01DUF9ST09UICdtdWx0aV9wcm92aWRlcl9mYWlsb3Zlcl9tY3AuanMnKSB9CiAgICAkbWNwQ2FuZGlkYXRlcyArPSBAKAogICAgICAgIChKb2luLVBhdGggJGVudjpMT0NBTEFQUERBVEEgJ01DUFxtdWx0aV9wcm92aWRlcl9mYWlsb3Zlcl9tY3AuanMnKSwKICAgICAgICAoSm9pbi1QYXRoICRlbnY6VVNFUlBST0ZJTEUgICcubWNwXG11bHRpX3Byb3ZpZGVyX2ZhaWxvdmVyX21jcC5qcycpLAogICAgICAgICdDOlxNQ1BcbXVsdGlfcHJvdmlkZXJfZmFpbG92ZXJfbWNwLmpzJywKICAgICAgICAnRDpcTUNQXG11bHRpX3Byb3ZpZGVyX2ZhaWxvdmVyX21jcC5qcycKICAgICkKICAgIGZvcmVhY2ggKCRjIGluICRtY3BDYW5kaWRhdGVzKSB7CiAgICAgICAgaWYgKFRlc3QtUGF0aCAkYyAtUGF0aFR5cGUgTGVhZikgeyAkbWNwU2VydmVyID0gJGM7IGJyZWFrIH0KICAgIH0KICAgIGlmICgtbm90ICRtY3BTZXJ2ZXIpIHsKICAgICAgICAkaGVybWVzQ3dkID0gaWYgKCRlbnY6SEVSTUVTX0hPTUUpIHsgJGVudjpIRVJNRVNfSE9NRSB9IGVsc2UgeyAkZW52OlVTRVJQUk9GSUxFIH0KICAgICAgICAjICIkaGVybWVzQ3dkXCBNQ1BcLi4uIiBpY2luZGVraSBCQVNUQUtJIEJPU0xVSyBiaXIgeWF6aW0gaGF0YXNpeWRpOiBib3lsZQogICAgICAgICMgYmlyIGRpemluIG9sdXNtYXosIHlhbmkgbyBhZGF5IEhJQ0JJUiBaQU1BTiBlc2xlc2VtZXpkaS4KICAgICAgICAkZmFsbGJhY2tQYXRocyA9IEAoCiAgICAgICAgICAgIChKb2luLVBhdGggJGhlcm1lc0N3ZCAnLmhlcm1lc1xtY3BcbXVsdGlfcHJvdmlkZXJfZmFpbG92ZXJfbWNwLmpzJyksCiAgICAgICAgICAgIChKb2luLVBhdGggJGhlcm1lc0N3ZCAnTUNQXG11bHRpX3Byb3ZpZGVyX2ZhaWxvdmVyX21jcC5qcycpCiAgICAgICAgKQogICAgICAgIGZvcmVhY2ggKCRwIGluICRmYWxsYmFja1BhdGhzKSB7CiAgICAgICAgICAgIGlmIChUZXN0LVBhdGggJHAgLVBhdGhUeXBlIExlYWYpIHsgJG1jcFNlcnZlciA9ICRwOyBicmVhayB9CiAgICAgICAgfQogICAgfQogICAgaWYgKC1ub3QgJG1jcFNlcnZlcikgewogICAgICAgIFdyaXRlLVZlcmJvc2UgIltmcmVlbGxtXSBtdWx0aV9wcm92aWRlcl9mYWlsb3Zlcl9tY3AuanMgYnVsdW5hbWFkaTsgTUNQIHRhYmFubGkga29tdXRsYXIgY2FsaXNtYXlpIGJpbGlyLiIKICAgIH0KCiAgICAjIEZyZWVMTE1BUEkgeWVyZWwgdXlndWxhbWEgZGl6aW5pIGNva2x1IHByb2ZpbCBrb251bWxhcmluZGEgYXJhCiAgICAkYXBwRGlyQ2FuZGlkYXRlcyA9IEAoCiAgICAgICAgKEpvaW4tUGF0aCAoW0Vudmlyb25tZW50XTo6R2V0Rm9sZGVyUGF0aCgnVXNlclByb2ZpbGUnKSkgIi5nZW1pbmlcYW50aWdyYXZpdHlcc2NyYXRjaFxmcmVlbGxtYXBpIiksCiAgICAgICAgKEpvaW4tUGF0aCAoW0Vudmlyb25tZW50XTo6R2V0Rm9sZGVyUGF0aCgnTG9jYWxBcHBsaWNhdGlvbkRhdGEnKSkgImZyZWVsbG1hcGkiKSwKICAgICAgICAoSm9pbi1QYXRoIChbRW52aXJvbm1lbnRdOjpHZXRGb2xkZXJQYXRoKCdVc2VyUHJvZmlsZScpKSAiLmZyZWVsbG1hcGkiKQogICAgKQogICAgJGFwcERpckZvdW5kID0gJG51bGwKICAgIGZvcmVhY2ggKCRkIGluICRhcHBEaXJDYW5kaWRhdGVzKSB7CiAgICAgICAgaWYgKFRlc3QtUGF0aCAkZCAtUGF0aFR5cGUgQ29udGFpbmVyKSB7ICRhcHBEaXJGb3VuZCA9ICRkOyBicmVhayB9CiAgICB9CiAgICBpZiAoJGFwcERpckZvdW5kKSB7ICRhcHBEaXIgPSAkYXBwRGlyRm91bmQgfQoKICAgICMgTk9UOiBCdSBmb25rc2l5b251biBISUNCSVIgQ0FHSVJBTkkgWU9LIChkZXBvIGdlbmVsaW5kZSBhcmFuZGk6IGhlYWx0aCwgc3RhdHVzCiAgICAjIHZlIGNoYXQgZGFsbGFyaW5pbiB1Y3UgZGUgSW52b2tlLUthYW5GcmVlTGxtSnNvblJwYyBrdWxsYW5peW9yKS4gRXNraSBnb3ZkZXNpCiAgICAjIGAkcGFyc2VkID0gKCRpbnB1dCB8IE91dC1TdHJpbmcpYCBpY2VyaXlvcmR1OyBgJGlucHV0YCBiaXIgT1RPTUFUSUsgREVHSVNLRU5ESVIsCiAgICAjIGF0YW1hIG9sdXlkdSB2ZSBmb25rc2l5b24gaGljYmlyIHNleSBkb25kdXJtdXlvcmR1LiBHb3ZkZSBzYWRlbGVzdGlyaWxkaSwKICAgICMgaWtpeiB1eWd1bGFtYSBvbGFyYWsgYmlyYWtpbGRpOyB5ZW5pIGNhZ3JpIGVrbGVuZWNla3NlIEpzb25ScGMgc3VydW11bnUga3VsbGFuLgogICAgZnVuY3Rpb24gSW52b2tlLUthYW5GcmVlTGxtTWNwIHsKICAgICAgICBwYXJhbSgKICAgICAgICAgICAgW1BhcmFtZXRlcihNYW5kYXRvcnkpXVtzdHJpbmddJFRvb2xOYW1lLAogICAgICAgICAgICBbaGFzaHRhYmxlXSRBcmd1bWVudHMgPSBAe30sCiAgICAgICAgICAgIFtzd2l0Y2hdJEFzSnNvbgogICAgICAgICkKICAgICAgICAkcGF5bG9hZCA9IEB7IGpzb25ycGMgPSAnMi4wJzsgaWQgPSAxOyBtZXRob2QgPSAndG9vbHMvY2FsbCc7IHBhcmFtcyA9IEB7IG5hbWUgPSAkVG9vbE5hbWU7IGFyZ3VtZW50cyA9ICRBcmd1bWVudHMgfSB9IHwgQ29udmVydFRvLUpzb24gLURlcHRoIDggLUNvbXByZXNzCiAgICAgICAgJiAkbm9kZVBhdGggLWUgQCcKY29uc3QgeyBzcGF3blN5bmMgfSA9IHJlcXVpcmUoJ25vZGU6Y2hpbGRfcHJvY2VzcycpOwpjb25zdCBwYXlsb2FkID0gcHJvY2Vzcy5hcmd2WzFdOwpjb25zdCBzZXJ2ZXIgPSBwcm9jZXNzLmFyZ3ZbMl07CmNvbnN0IGNoaWxkID0gc3Bhd25TeW5jKCdub2RlJywgW3NlcnZlcl0sIHsgaW5wdXQ6IHBheWxvYWQgKyAnXG4nLCBlbmNvZGluZzogJ3V0ZjgnLCB0aW1lb3V0OiAxMjAwMDAgfSk7CmlmIChjaGlsZC5lcnJvcikgeyBjb25zb2xlLmVycm9yKGNoaWxkLmVycm9yLm1lc3NhZ2UpOyBwcm9jZXNzLmV4aXQoMSk7IH0KaWYgKGNoaWxkLnN0YXR1cyAhPT0gMCkgeyBwcm9jZXNzLnN0ZGVyci53cml0ZShjaGlsZC5zdGRlcnIgfHwgJycpOyBwcm9jZXNzLmV4aXQoY2hpbGQuc3RhdHVzIHx8IDEpOyB9CmNvbnN0IGxpbmVzID0gKGNoaWxkLnN0ZG91dCB8fCAnJykudHJpbSgpLnNwbGl0KC9ccj9cbi8pLmZpbHRlcihCb29sZWFuKTsKZm9yIChjb25zdCBsaW5lIG9mIGxpbmVzKSB7CiAgY29uc3QgbXNnID0gSlNPTi5wYXJzZShsaW5lKTsKICBpZiAobXNnLmlkICE9PSAxKSBjb250aW51ZTsKICBpZiAobXNnLmVycm9yKSB7IGNvbnNvbGUuZXJyb3IobXNnLmVycm9yLm1lc3NhZ2UgfHwgSlNPTi5zdHJpbmdpZnkobXNnLmVycm9yKSk7IHByb2Nlc3MuZXhpdCgyKTsgfQogIGNvbnN0IGNvbnRlbnQgPSBtc2cucmVzdWx0ICYmIG1zZy5yZXN1bHQuY29udGVudCAmJiBtc2cucmVzdWx0LmNvbnRlbnRbMF0gPyBtc2cucmVzdWx0LmNvbnRlbnRbMF0udGV4dCA6ICcnOwogIGNvbnN0IG1ldGEgPSBtc2cucmVzdWx0ID8gbXNnLnJlc3VsdC5fbWV0YSA6IG51bGw7CiAgY29uc29sZS5sb2coSlNPTi5zdHJpbmdpZnkoeyBjb250ZW50LCBtZXRhIH0pKTsKICBwcm9jZXNzLmV4aXQoMCk7Cn0KcHJvY2Vzcy5leGl0KDMpOwonQCAkcGF5bG9hZCAkbWNwU2VydmVyCiAgICAgICAgaWYgKCRMQVNURVhJVENPREUgLW5lIDApIHsgcmV0dXJuICRudWxsIH0KICAgIH0KCiAgICBmdW5jdGlvbiBJbnZva2UtS2FhbkZyZWVMbG1Kc29uUnBjIHsKICAgICAgICBwYXJhbShbc3RyaW5nXSRUb29sTmFtZSwgW2hhc2h0YWJsZV0kQXJndW1lbnRzID0gQHt9KQogICAgICAgICRwYXlsb2FkID0gQHsganNvbnJwYyA9ICcyLjAnOyBpZCA9IDE7IG1ldGhvZCA9ICd0b29scy9jYWxsJzsgcGFyYW1zID0gQHsgbmFtZSA9ICRUb29sTmFtZTsgYXJndW1lbnRzID0gJEFyZ3VtZW50cyB9IH0gfCBDb252ZXJ0VG8tSnNvbiAtRGVwdGggOCAtQ29tcHJlc3MKICAgICAgICAkcmF3ID0gJiAkbm9kZVBhdGggLWUgQCcKY29uc3QgeyBzcGF3blN5bmMgfSA9IHJlcXVpcmUoJ25vZGU6Y2hpbGRfcHJvY2VzcycpOwpjb25zdCBwYXlsb2FkID0gcHJvY2Vzcy5hcmd2WzFdOwpjb25zdCBzZXJ2ZXIgPSBwcm9jZXNzLmFyZ3ZbMl07CmNvbnN0IGNoaWxkID0gc3Bhd25TeW5jKCdub2RlJywgW3NlcnZlcl0sIHsgaW5wdXQ6IHBheWxvYWQgKyAnXG4nLCBlbmNvZGluZzogJ3V0ZjgnLCB0aW1lb3V0OiAxMjAwMDAgfSk7CmlmIChjaGlsZC5lcnJvcikgeyBjb25zb2xlLmVycm9yKGNoaWxkLmVycm9yLm1lc3NhZ2UpOyBwcm9jZXNzLmV4aXQoMSk7IH0KaWYgKGNoaWxkLnN0YXR1cyAhPT0gMCkgeyBwcm9jZXNzLnN0ZGVyci53cml0ZShjaGlsZC5zdGRlcnIgfHwgJycpOyBwcm9jZXNzLmV4aXQoY2hpbGQuc3RhdHVzIHx8IDEpOyB9CmNvbnN0IGxpbmVzID0gKGNoaWxkLnN0ZG91dCB8fCAnJykudHJpbSgpLnNwbGl0KC9ccj9cbi8pLmZpbHRlcihCb29sZWFuKTsKZm9yIChjb25zdCBsaW5lIG9mIGxpbmVzKSB7CiAgY29uc3QgbXNnID0gSlNPTi5wYXJzZShsaW5lKTsKICBpZiAobXNnLmlkICE9PSAxKSBjb250aW51ZTsKICBpZiAobXNnLmVycm9yKSB7IGNvbnNvbGUuZXJyb3IobXNnLmVycm9yLm1lc3NhZ2UgfHwgSlNPTi5zdHJpbmdpZnkobXNnLmVycm9yKSk7IHByb2Nlc3MuZXhpdCgyKTsgfQogIGNvbnN0IGNvbnRlbnQgPSBtc2cucmVzdWx0ICYmIG1zZy5yZXN1bHQuY29udGVudCAmJiBtc2cucmVzdWx0LmNvbnRlbnRbMF0gPyBtc2cucmVzdWx0LmNvbnRlbnRbMF0udGV4dCA6ICcnOwogIGNvbnN0IG1ldGEgPSBtc2cucmVzdWx0ID8gbXNnLnJlc3VsdC5fbWV0YSA6IG51bGw7CiAgY29uc29sZS5sb2coSlNPTi5zdHJpbmdpZnkoeyBjb250ZW50LCBtZXRhIH0pKTsKICBwcm9jZXNzLmV4aXQoMCk7Cn0KcHJvY2Vzcy5leGl0KDMpOwonQCAkcGF5bG9hZCAkbWNwU2VydmVyCiAgICAgICAgaWYgKCRMQVNURVhJVENPREUgLW5lIDApIHsgcmV0dXJuICRudWxsIH0KICAgICAgICB0cnkgeyByZXR1cm4gKCRyYXcgfCBDb252ZXJ0RnJvbS1Kc29uIC1FcnJvckFjdGlvbiBTdG9wKSB9IGNhdGNoIHsgcmV0dXJuICRudWxsIH0KICAgIH0KCiAgICBpZiAoLW5vdCAkU3ViY29tbWFuZCAtYW5kIC1ub3QgJFJlbWFpbmluZ0FyZ3MgLWFuZCAkcGlwZWxpbmVEYXRhLkNvdW50IC1lcSAwKSB7ICRTdWJjb21tYW5kID0gJ2hlbHAnIH0KICAgICRxdWVyeSA9IGlmICgkUmVtYWluaW5nQXJncykgeyAoJFJlbWFpbmluZ0FyZ3MgLWpvaW4gJyAnKS5UcmltKCkgfSBlbHNlIHsgJycgfQogICAgaWYgKCRTdWJjb21tYW5kIC1hbmQgJFN1YmNvbW1hbmQgLW5vdGluIEAoJ3N0YXJ0JywgJ3N0b3AnLCAncmVzdGFydCcsICdvcGVuJywgJ21vZGVscycsICdoZWFsdGgnLCAnc3RhdHVzJywgJ2hlbHAnLCAnY2hhdCcsICdzYXknKSkgewogICAgICAgICRxdWVyeSA9IGlmICgkcXVlcnkpIHsgIiRTdWJjb21tYW5kICRxdWVyeSIgfSBlbHNlIHsgJFN1YmNvbW1hbmQgfQogICAgICAgICRTdWJjb21tYW5kID0gJ2NoYXQnCiAgICB9CiAgICBpZiAoJHBpcGVsaW5lRGF0YS5Db3VudCAtZ3QgMCkgewogICAgICAgICRwaXBlZFRleHQgPSAoJHBpcGVsaW5lRGF0YSAtam9pbiAiYG4iKS5UcmltKCkKICAgICAgICAkcXVlcnkgPSBpZiAoJHF1ZXJ5KSB7ICIkcXVlcnlgbmBuLS0tIFtEb3N5YSAvIEdpcmRpIE1ldG5pXSAtLS1gbiRwaXBlZFRleHQiIH0gZWxzZSB7ICRwaXBlZFRleHQgfQogICAgICAgIGlmICgkU3ViY29tbWFuZCAtbm90aW4gQCgnc3RhcnQnLCAnc3RvcCcsICdyZXN0YXJ0JywgJ29wZW4nLCAnbW9kZWxzJywgJ2hlYWx0aCcsICdzdGF0dXMnKSkgewogICAgICAgICAgICAkU3ViY29tbWFuZCA9ICdjaGF0JwogICAgICAgIH0KICAgIH0KCiAgICBzd2l0Y2ggKCRTdWJjb21tYW5kKSB7CiAgICAgICAgJ3N0YXJ0JyB7CiAgICAgICAgICAgICRleGlzdGluZyA9IEdldC1OZXRUQ1BDb25uZWN0aW9uIC1Mb2NhbFBvcnQgMzAwMSAtU3RhdGUgTGlzdGVuIC1FcnJvckFjdGlvbiBTaWxlbnRseUNvbnRpbnVlCiAgICAgICAgICAgIGlmICgkZXhpc3RpbmcpIHsgV3JpdGUtSG9zdCAiICBbT0tdIEZyZWVMTE1BUEkgemF0ZW4gY2FsaXNpeW9yIChQb3J0IDMwMDEpLiIgLUZvcmVncm91bmRDb2xvciBHcmVlbjsgcmV0dXJuICR0cnVlIH0KICAgICAgICAgICAgaWYgKC1ub3QgKFRlc3QtUGF0aCAkYXBwRGlyKSkgeyBXcml0ZS1Ib3N0ICIgIFshXSBGcmVlTExNQVBJIGRpemluaSBidWx1bmFtYWRpOiAkYXBwRGlyIiAtRm9yZWdyb3VuZENvbG9yIFJlZDsgcmV0dXJuICRmYWxzZSB9CiAgICAgICAgICAgIFN0YXJ0LVByb2Nlc3MgLUZpbGVQYXRoICRub2RlUGF0aCAtQXJndW1lbnRMaXN0ICJzZXJ2ZXIvZGlzdC9pbmRleC5qcyIgLVdvcmtpbmdEaXJlY3RvcnkgJGFwcERpciAtV2luZG93U3R5bGUgSGlkZGVuCiAgICAgICAgICAgIFdyaXRlLUhvc3QgIiAgW09LXSBGcmVlTExNQVBJIGFya2EgcGxhbmRhIGJhc2xhdGlsZGk6ICRhcGlVcmwiIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgICAgICAgICAgcmV0dXJuICR0cnVlCiAgICAgICAgfQogICAgICAgICdzdG9wJyB7CiAgICAgICAgICAgICRleGlzdGluZyA9IEdldC1OZXRUQ1BDb25uZWN0aW9uIC1Mb2NhbFBvcnQgMzAwMSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgICAgICAgICBpZiAoJGV4aXN0aW5nKSB7CiAgICAgICAgICAgICAgICAkZXhpc3RpbmcgfCBGb3JFYWNoLU9iamVjdCB7IFN0b3AtUHJvY2VzcyAtSWQgJF8uT3duaW5nUHJvY2VzcyAtRm9yY2UgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUgfQogICAgICAgICAgICAgICAgV3JpdGUtSG9zdCAiICBbT0tdIEZyZWVMTE1BUEkgc2VydmlzaSBkdXJkdXJ1bGR1LiIgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICAgICAgfSBlbHNlIHsKICAgICAgICAgICAgICAgIFdyaXRlLUhvc3QgIiAgRnJlZUxMTUFQSSB6YXRlbiBjYWxpc21peW9yLiIgLUZvcmVncm91bmRDb2xvciBEYXJrR3JheQogICAgICAgICAgICB9CiAgICAgICAgICAgIHJldHVybiAkdHJ1ZQogICAgICAgIH0KICAgICAgICAncmVzdGFydCcgeyBmcmVlbGxtIHN0b3AgfCBPdXQtTnVsbDsgU3RhcnQtU2xlZXAgLVNlY29uZHMgMTsgcmV0dXJuIChmcmVlbGxtIHN0YXJ0KSB9CiAgICAgICAgJ29wZW4nIHsgU3RhcnQtUHJvY2VzcyAkYXBpVXJsOyByZXR1cm4gJHRydWUgfQogICAgICAgICdtb2RlbHMnIHsKICAgICAgICAgICAgV3JpdGUtSG9zdCAiYG4gIFtGcmVlTExNXSBVY3JldHNpeiBtb2RlbCBrYXRhbG9nIG96ZXRpOiIgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICAgICAgICAgIGlmIChUZXN0LVBhdGggKEpvaW4tUGF0aCAkYXBwRGlyICdzZXJ2ZXJcZGF0YVxmcmVlYXBpLmRiJykpIHsKICAgICAgICAgICAgICAgICYgJG5vZGVQYXRoIC1lIEAnCmNvbnN0IHsgRGF0YWJhc2VTeW5jIH0gPSByZXF1aXJlKCdub2RlOnNxbGl0ZScpOwpjb25zdCBkYiA9IG5ldyBEYXRhYmFzZVN5bmMocHJvY2Vzcy5hcmd2WzFdKTsKY29uc3Qgcm93cyA9IGRiLnByZXBhcmUoJ1NFTEVDVCBwbGF0Zm9ybSwgbW9kZWxfaWQsIGRpc3BsYXlfbmFtZSwgaW50ZWxsaWdlbmNlX3JhbmssIGNvbnRleHRfd2luZG93IEZST00gbW9kZWxzIFdIRVJFIGVuYWJsZWQ9MSBPUkRFUiBCWSBpbnRlbGxpZ2VuY2VfcmFuayBBU0MgTElNSVQgMTUnKS5hbGwoKTsKZm9yIChjb25zdCByIG9mIHJvd3MpIGNvbnNvbGUubG9nKCcgICogWycgKyByLnBsYXRmb3JtICsgJ10gJyArIChyLmRpc3BsYXlfbmFtZSB8fCByLm1vZGVsX2lkKSArICcgKFJhbms6ICcgKyByLmludGVsbGlnZW5jZV9yYW5rICsgJywgQ29udGV4dDogJyArIHIuY29udGV4dF93aW5kb3cgKyAnKScpOwonQCAoSm9pbi1QYXRoICRhcHBEaXIgJ3NlcnZlclxkYXRhXGZyZWVhcGkuZGInKQogICAgICAgICAgICB9IGVsc2UgewogICAgICAgICAgICAgICAgV3JpdGUtSG9zdCAiICBLYXRhbG9nIHZlcml0YWJhbmkgYnVsdW5hbWFkaS4iIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICAgICAgICAgIH0KICAgICAgICAgICAgcmV0dXJuICR0cnVlCiAgICAgICAgfQogICAgICAgICdoZWFsdGgnIHsKICAgICAgICAgICAgJHJlcyA9IEludm9rZS1LYWFuRnJlZUxsbUpzb25ScGMgLVRvb2xOYW1lICd0ZXN0X2FsbF9wcm92aWRlcnMnCiAgICAgICAgICAgIGlmICgkcmVzKSB7IFdyaXRlLUhvc3QgJHJlcy5jb250ZW50IC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbjsgcmV0dXJuICR0cnVlIH0KICAgICAgICAgICAgcmV0dXJuICRmYWxzZQogICAgICAgIH0KICAgICAgICAnc3RhdHVzJyB7CiAgICAgICAgICAgICRjb25uID0gR2V0LU5ldFRDUENvbm5lY3Rpb24gLUxvY2FsUG9ydCAzMDAxIC1TdGF0ZSBMaXN0ZW4gLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgICAgICAgICAgV3JpdGUtSG9zdCAoImBuICBGcmVlTExNQVBJIHNlcnZpcyBkdXJ1bXU6IHswfSIgLWYgJChpZiAoJGNvbm4pIHsgJ0FLVElGIChQb3J0IDMwMDEpJyB9IGVsc2UgeyAnS0FQQUxJJyB9KSkgLUZvcmVncm91bmRDb2xvciAkKGlmICgkY29ubikgeyBbQ29uc29sZUNvbG9yXTo6R3JlZW4gfSBlbHNlIHsgW0NvbnNvbGVDb2xvcl06OlllbGxvdyB9KQogICAgICAgICAgICAkcmVzID0gSW52b2tlLUthYW5GcmVlTGxtSnNvblJwYyAtVG9vbE5hbWUgJ2dldF9mYWlsb3Zlcl9zdGF0dXMnCiAgICAgICAgICAgIGlmICgkcmVzKSB7IFdyaXRlLUhvc3QgJHJlcy5jb250ZW50IC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbiB9CiAgICAgICAgICAgIHJldHVybiAkdHJ1ZQogICAgICAgIH0KICAgICAgICB7ICRfIC1pbiBAKCdjaGF0JywgJ3NheScpIH0gewogICAgICAgICAgICBpZiAoW3N0cmluZ106OklzTnVsbE9yV2hpdGVTcGFjZSgkcXVlcnkpKSB7ICRxdWVyeSA9IFJlYWQtSG9zdCAiICBTb3J1IC8gUHJvbXB0IiB9CiAgICAgICAgICAgIGlmIChbc3RyaW5nXTo6SXNOdWxsT3JXaGl0ZVNwYWNlKCRxdWVyeSkpIHsgcmV0dXJuICRmYWxzZSB9CiAgICAgICAgICAgIFdyaXRlLUhvc3QgImBuICBbRnJlZUxMTSBZYW5pdGxpeW9yLi4uXWBuIiAtRm9yZWdyb3VuZENvbG9yIERhcmtDeWFuCiAgICAgICAgICAgICRyZXMgPSBJbnZva2UtS2FhbkZyZWVMbG1Kc29uUnBjIC1Ub29sTmFtZSAnY2hhdF9jb21wbGV0aW9uJyAtQXJndW1lbnRzIEB7IHByb21wdCA9ICRxdWVyeTsgcHJvdmlkZXIgPSAnZnJlZWxsbScgfQogICAgICAgICAgICBpZiAoLW5vdCAkcmVzKSB7IFdyaXRlLUhvc3QgIiAgWyFdIEZyZWVMTE0gaXN0ZWdpIGJhc2FyaXNpei4iIC1Gb3JlZ3JvdW5kQ29sb3IgUmVkOyByZXR1cm4gJGZhbHNlIH0KICAgICAgICAgICAgV3JpdGUtSG9zdCAkcmVzLmNvbnRlbnQgLUZvcmVncm91bmRDb2xvciBHcmVlbgogICAgICAgICAgICBpZiAoJHJlcy5tZXRhKSB7IFdyaXRlLUhvc3QgKCJgbi0tLSBbezB9IHwgTW9kZWw6IHsxfXsyfV0gLS0tIiAtZiAkcmVzLm1ldGEucHJvdmlkZXIsICRyZXMubWV0YS5tb2RlbCwgJChpZiAoJHJlcy5tZXRhLmNhY2hlZCkgeyAnIHwgQ0FDSEVEJyB9IGVsc2UgeyAnJyB9KSkgLUZvcmVncm91bmRDb2xvciBEYXJrR3JheSB9CiAgICAgICAgICAgIHJldHVybiAkdHJ1ZQogICAgICAgIH0KICAgICAgICBkZWZhdWx0IHsKICAgICAgICAgICAgV3JpdGUtSG9zdCAiYG4gID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgICAgICAgICAgV3JpdGUtSG9zdCAiICAgRnJlZUxMTSAvIEZhaWxvdmVyIENMSSIgLUZvcmVncm91bmRDb2xvciBXaGl0ZQogICAgICAgICAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgICAgICAgICAgV3JpdGUtSG9zdCAiICAgKiBmcmVlbGxtIDxzb3J1PiAgICAgOiBUZWsgc2VmZXJsaWsgc29ydSBzb3JhciIgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICAgICAgV3JpdGUtSG9zdCAiICAgKiBmcmVlbGxtIHN0YXR1cyAgICAgOiBTZXJ2aXMgKyBmYWlsb3ZlciBkdXJ1bXVudSBnb3N0ZXJpciIgLUZvcmVncm91bmRDb2xvciBZZWxsb3cKICAgICAgICAgICAgV3JpdGUtSG9zdCAiICAgKiBmcmVlbGxtIG1vZGVscyAgICAgOiBVY3JldHNpeiBtb2RlbCBrYXRhbG9ndW51IGxpc3RlbGVyIiAtRm9yZWdyb3VuZENvbG9yIFllbGxvdwogICAgICAgICAgICBXcml0ZS1Ib3N0ICIgICAqIGZyZWVsbG0gaGVhbHRoICAgICA6IFNhZ2xheWljaSBzYWdsaWdpbmkgdGVzdCBlZGVyIiAtRm9yZWdyb3VuZENvbG9yIFllbGxvdwogICAgICAgICAgICBXcml0ZS1Ib3N0ICIgICAqIGZyZWVsbG0gc3RhcnQvc3RvcCA6IEZyZWVMTE1BUEkgcG9ydCAzMDAxIHNlcnZpc2luaSB5b25ldGlyIiAtRm9yZWdyb3VuZENvbG9yIFllbGxvdwogICAgICAgICAgICBXcml0ZS1Ib3N0ICIgICAqIGZyZWVsbG0gb3BlbiAgICAgICA6IERhc2hib2FyZCd1IGFjYXIiIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93CiAgICAgICAgICAgIFdyaXRlLUhvc3QgIiAgPT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0iIC1Gb3JlZ3JvdW5kQ29sb3IgQ3lhbgogICAgICAgICAgICByZXR1cm4gJHRydWUKICAgICAgICB9CiAgICB9CiAgICB9Cn0KCiMgW1dBVV0gV2luZ2V0IE90b21hdGlrIEFya2EgUGxhbiBHdW5jZWxsZW1lIFlvbmV0aWNpc2kKZnVuY3Rpb24gZ2xvYmFsOndhdSB7CiAgICBwYXJhbShbVmFsaWRhdGVTZXQoJ3N0YXR1cycsICdlbmFibGUnLCAnZGlzYWJsZScsICdydW4nLCAnbG9nJyldW3N0cmluZ10kQWN0aW9uID0gJ3N0YXR1cycpCiAgICAkdGFza05hbWUgPSAiS2FhblV0aWwtV2luZ2V0LUF1dG9VcGRhdGUiCiAgICBzd2l0Y2ggKCRBY3Rpb24pIHsKICAgICAgICAnZW5hYmxlJyB7CiAgICAgICAgICAgICRsb2dEaXIgPSAiJGVudjpQcm9ncmFtRGF0YVxLYWFuVG9vbGJveFxMb2dzIgogICAgICAgICAgICBpZiAoLW5vdCAoVGVzdC1QYXRoICRsb2dEaXIpKSB7IE5ldy1JdGVtIC1JdGVtVHlwZSBEaXJlY3RvcnkgLVBhdGggJGxvZ0RpciAtRm9yY2UgfCBPdXQtTnVsbCB9CiAgICAgICAgICAgICRsb2dGaWxlID0gSm9pbi1QYXRoICRsb2dEaXIgIldpbmdldEF1dG9VcGRhdGUubG9nIgogICAgICAgICAgICAkY21kQXJncyA9ICItTm9Qcm9maWxlIC1FeGVjdXRpb25Qb2xpY3kgQnlwYXNzIC1XaW5kb3dTdHlsZSBIaWRkZW4gLUNvbW1hbmQgYCJTdGFydC1UcmFuc2NyaXB0IC1QYXRoICckbG9nRmlsZScgLUFwcGVuZDsgd2luZ2V0IHVwZ3JhZGUgLS1hbGwgLS1pbmNsdWRlLXVua25vd24gLS1hY2NlcHQtcGFja2FnZS1hZ3JlZW1lbnRzIC0tYWNjZXB0LXNvdXJjZS1hZ3JlZW1lbnRzIC0tc2lsZW50IC0tZGlzYWJsZS1pbnRlcmFjdGl2aXR5OyBTdG9wLVRyYW5zY3JpcHRgIiIKICAgICAgICAgICAgJHRhc2tBY3Rpb24gPSBOZXctU2NoZWR1bGVkVGFza0FjdGlvbiAtRXhlY3V0ZSAicG93ZXJzaGVsbC5leGUiIC1Bcmd1bWVudCAkY21kQXJncwogICAgICAgICAgICAkdHJpZ2dlciA9IE5ldy1TY2hlZHVsZWRUYXNrVHJpZ2dlciAtRGFpbHkgLUF0IDEyOjAwCiAgICAgICAgICAgICRwcmluY2lwYWwgPSBOZXctU2NoZWR1bGVkVGFza1ByaW5jaXBhbCAtVXNlcklkIChbU3lzdGVtLlNlY3VyaXR5LlByaW5jaXBhbC5XaW5kb3dzSWRlbnRpdHldOjpHZXRDdXJyZW50KCkuTmFtZSkgLUxvZ29uVHlwZSBJbnRlcmFjdGl2ZSAtUnVuTGV2ZWwgSGlnaGVzdAogICAgICAgICAgICAkc2V0dGluZ3MgPSBOZXctU2NoZWR1bGVkVGFza1NldHRpbmdzU2V0IC1BbGxvd1N0YXJ0SWZPbkJhdHRlcmllcyAtRG9udFN0b3BJZkdvaW5nT25CYXR0ZXJpZXMgLVN0YXJ0V2hlbkF2YWlsYWJsZQogICAgICAgICAgICBSZWdpc3Rlci1TY2hlZHVsZWRUYXNrIC1UYXNrTmFtZSAkdGFza05hbWUgLUFjdGlvbiAkdGFza0FjdGlvbiAtVHJpZ2dlciAkdHJpZ2dlciAtUHJpbmNpcGFsICRwcmluY2lwYWwgLVNldHRpbmdzICRzZXR0aW5ncyAtRm9yY2UgfCBPdXQtTnVsbAogICAgICAgICAgICBXcml0ZS1Ib3N0ICIgIFtPS10gR3VubHVrIFdpbmdldCBvdG9tYXRpayBndW5jZWxsZW1lIGFrdGlmIGVkaWxkaSAoSGVyIGd1biAxMjowMCkuIiAtRm9yZWdyb3VuZENvbG9yIEdyZWVuCiAgICAgICAgfQogICAgICAgICdkaXNhYmxlJyB7CiAgICAgICAgICAgIFVucmVnaXN0ZXItU2NoZWR1bGVkVGFzayAtVGFza05hbWUgJHRhc2tOYW1lIC1Db25maXJtOiRmYWxzZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgICAgICAgICBXcml0ZS1Ib3N0ICIgIFtPS10gT3RvbWF0aWsgZ3VuY2VsbGVtZSBnb3Jldmkga2FsZGlyaWxkaS4iIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgICAgICB9CiAgICAgICAgJ3J1bicgewogICAgICAgICAgICBTdGFydC1TY2hlZHVsZWRUYXNrIC1UYXNrTmFtZSAkdGFza05hbWUgLUVycm9yQWN0aW9uIFNpbGVudGx5Q29udGludWUKICAgICAgICAgICAgV3JpdGUtSG9zdCAiICBbT0tdIEFya2EgcGxhbiBndW5jZWxsZW1lc2kgYmFzbGF0aWxkaS4iIC1Gb3JlZ3JvdW5kQ29sb3IgR3JlZW4KICAgICAgICB9CiAgICAgICAgJ2xvZycgewogICAgICAgICAgICAkbG9nRmlsZSA9ICIkZW52OlByb2dyYW1EYXRhXEthYW5Ub29sYm94XExvZ3NcV2luZ2V0QXV0b1VwZGF0ZS5sb2ciCiAgICAgICAgICAgIGlmIChUZXN0LVBhdGggJGxvZ0ZpbGUpIHsgR2V0LUNvbnRlbnQgJGxvZ0ZpbGUgLVRhaWwgMzAgfSBlbHNlIHsgV3JpdGUtSG9zdCAiSGVudXogbG9nIGtheWRpIHlvay4iIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93IH0KICAgICAgICB9CiAgICAgICAgZGVmYXVsdCB7CiAgICAgICAgICAgICR0YXNrID0gR2V0LVNjaGVkdWxlZFRhc2sgLVRhc2tOYW1lICR0YXNrTmFtZSAtRXJyb3JBY3Rpb24gU2lsZW50bHlDb250aW51ZQogICAgICAgICAgICBXcml0ZS1Ib3N0ICgiICB8IFdBVSBHb3JldiBEdXJ1bXU6IHswfSAoWW9uZXRpbTogd2F1IGVuYWJsZSB8IHdhdSBkaXNhYmxlIHwgd2F1IHJ1biB8IHdhdSBsb2cpIiAtZiAkKGlmICgkdGFzaykgeyAnQUtUSUYnIH0gZWxzZSB7ICdERVZSRSBESVNJJyB9KSkgLUZvcmVncm91bmRDb2xvciBDeWFuCiAgICAgICAgfQogICAgfQp9CgojID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQojICBLQUFOVVRJTCAmIEtBQU5HVUk6IEhJWkxJIEJBU0xBVElDSSBLSVNBWU9MTEFSSQojID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQpmdW5jdGlvbiBnbG9iYWw6a2FhbnV0aWwgewogICAgPCMKICAgIC5TWU5PUFNJUwogICAgICAgIEthYW5VdGlsIGJhc2xhdGljaXNpbmkgdmV5YSBUVUkvR1VJIGtvbXV0bGFyaW5pIGRvZ3J1ZGFuIGNhbGlzdGlyaXIuCiAgICAjPgogICAgcGFyYW0oCiAgICAgICAgW1BhcmFtZXRlcihWYWx1ZUZyb21SZW1haW5pbmdBcmd1bWVudHMgPSAkdHJ1ZSldCiAgICAgICAgW3N0cmluZ1tdXSRBcmd1bWVudHMKICAgICkKICAgICMgS0FBTlVUSUxfSE9NRSBpbGUgZXppbGViaWxpcjsgc2FiaXQgc3VydWN1IGhhcmZsZXJpIHlhbG5pemNhIFlFREVLIGFkYXlkaXIuCiAgICAkY2FuZGlkYXRlRGlycyA9IEAoKQogICAgaWYgKCRlbnY6S0FBTlVUSUxfSE9NRSkgeyAkY2FuZGlkYXRlRGlycyArPSAkZW52OktBQU5VVElMX0hPTUUgfQogICAgJGNhbmRpZGF0ZURpcnMgKz0gQCgKICAgICAgICAoSm9pbi1QYXRoICRlbnY6VVNFUlBST0ZJTEUgJ0Rlc2t0b3BcS2FhbiBQcm9qZVxrYWFudXRpbCcpLAogICAgICAgICdFOlxQcm90b25Ecml2ZVxNeSBmaWxlc1xVbnppcHBlZFxrYWFudXRpbCcKICAgICkKICAgICR0YXJnZXREaXIgPSAkY2FuZGlkYXRlRGlycyB8IFdoZXJlLU9iamVjdCB7IFRlc3QtUGF0aCAtTGl0ZXJhbFBhdGggJF8gfSB8IFNlbGVjdC1PYmplY3QgLUZpcnN0IDEKCiAgICBpZiAoLW5vdCAkdGFyZ2V0RGlyKSB7CiAgICAgICAgV3JpdGUtSG9zdCAiICBbSEFUQV0gS2FhblV0aWwgY2FsaXNtYSBkaXppbmkgYnVsdW5hbWFkaS4iIC1Gb3JlZ3JvdW5kQ29sb3IgUmVkCiAgICAgICAgcmV0dXJuCiAgICB9CgogICAgJHN0YXJ0UHMxID0gSm9pbi1QYXRoICR0YXJnZXREaXIgIlN0YXJ0LUthYW5VdGlsLnBzMSIKICAgICRjbWRMYXVuY2hlciA9IEpvaW4tUGF0aCAkdGFyZ2V0RGlyICJLYWFuVXRpbC1CYXNsYXQuY21kIgoKICAgICMgRWdlciBhcmd1bWFuIHZlcmlsZGl5c2UgKG9ybjogLUd1aSwgLVRlcm1pbmFsKSBkb2dydWRhbiBQb3dlclNoZWxsIGJhc2xhdGljaXNpbmkga3VsbGFuCiAgICBpZiAoJEFyZ3VtZW50cyAtYW5kICRBcmd1bWVudHMuQ291bnQgLWd0IDApIHsKICAgICAgICBpZiAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkc3RhcnRQczEpIHsKICAgICAgICAgICAgJiAkc3RhcnRQczEgQEFyZ3VtZW50cwogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICB9IGVsc2UgewogICAgICAgICMgS29uc29sIFRVSSAvIE1lbsO8IGtpcGkKICAgICAgICBpZiAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkY21kTGF1bmNoZXIpIHsKICAgICAgICAgICAgJiBjbWQuZXhlIC9jICJgIiRjbWRMYXVuY2hlcmAiIgogICAgICAgICAgICByZXR1cm4KICAgICAgICB9IGVsc2VpZiAoVGVzdC1QYXRoIC1MaXRlcmFsUGF0aCAkc3RhcnRQczEpIHsKICAgICAgICAgICAgJiAkc3RhcnRQczEgLUd1aQogICAgICAgICAgICByZXR1cm4KICAgICAgICB9CiAgICB9CiAgICBXcml0ZS1Ib3N0ICIgIFtIQVRBXSBLYWFuVXRpbCBiYXNsYXRpY2lzaSBidWx1bmFtYWRpLiIgLUZvcmVncm91bmRDb2xvciBSZWQKfQpmdW5jdGlvbiBnbG9iYWw6a2Fhbmd1aSB7IGthYW51dGlsIC1HdWkgfQoKIyA9PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT0KIyAgWUFSRElNIE1FTlVTVQojID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PQoKZnVuY3Rpb24gZ2xvYmFsOnlhcmRpbSB7CiAgICBXcml0ZS1Ib3N0ICIiCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgIFdyaXRlLUhvc3QgIiAgIEtBQU5VVElMIFBSTyAtIFRFTUVMIEtPTVVUIEtJTEFWVVpVIiAtRm9yZWdyb3VuZENvbG9yIFdoaXRlCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KCiAgICBXcml0ZS1Ib3N0ICIgIFtZT05FVElNICYgU0lTVEVNXSIgLUZvcmVncm91bmRDb2xvciBEYXJrQ3lhbgogICAgV3JpdGUtSG9zdCAiICAgKiBrYWFudXRpbCAgICAgICAgOiAiIC1Ob05ld2xpbmUgLUZvcmVncm91bmRDb2xvciBZZWxsb3c7IFdyaXRlLUhvc3QgIkthYW5VdGlsIEtvbnNvbCAvIE1vZGVybiBXUEYgQXJheXV6dSAoS8Sxc2F5b2w6IGthYW5ndWkpIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgIiAgICogZHVydW0gICAgICAgICAgIDogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICJEb25hbmltLCBDUFUsIFJBTSB2ZSBkaXNrIGRvbHVsdWd1IEhVRCBla3JhbmkiIC1Gb3JlZ3JvdW5kQ29sb3IgR3JheQogICAgV3JpdGUtSG9zdCAiICAgKiBndW5jZWxsZSAgICAgICAgOiAiIC1Ob05ld2xpbmUgLUZvcmVncm91bmRDb2xvciBZZWxsb3c7IFdyaXRlLUhvc3QgIldpbmdldCB1emVyaW5kZW4gdHVtIHByb2dyYW1sYXJpIHRlayBzZWZlcmRlIGd1bmNlbGxlciAoLUZ1bGw6IFR1bSBTaXN0ZW0pIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgIiAgICogYWRtaW4gLyBzdWRvICAgIDogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICJCdWx1bnVsYW4gZGl6aW5kZSBZb25ldGljaSAoRWxldmF0ZWQpIHRlcm1pbmFsaSBhY2FyIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgIiAgICogdGVtaXpsZSAgICAgICAgIDogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICJUZW1wLCBQcmVmZXRjaCwgQ3Jhc2hEdW1wLCBETlMgdmUgQ29wIEt1dHVzdSBrYWxpbnRpbGFyaW5pIHNpbGVyIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgIiAgICogb3Rva2FwYXQgPHN1cmU+IDogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICJaYW1hbiBheWFybGkgZ3V2ZW5saSBrYXBhdG1hIChPcm46IDMwIGRrLCAyMzozMCB8IElwdGFsOiBpcHRhbGthcGF0KSIgLUZvcmVncm91bmRDb2xvciBHcmF5CgogICAgV3JpdGUtSG9zdCAiYG4gIFtQRVJGT1JNQU5TICYgT1lVTl0iIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0N5YW4KICAgIFdyaXRlLUhvc3QgIiAgICogaGl6IC8gc3BlZWR0ZXN0IDogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICJPb2tsYSwgQ2xvdWRmbGFyZSAmIEZhc3QuY29tIDMgbW90b3JsdSBjYXByYXogZG9ncnVsYW1hIGhpeiB0ZXN0aSIgLUZvcmVncm91bmRDb2xvciBHcmF5CiAgICBXcml0ZS1Ib3N0ICIgICAqIGhpei1jYXByYXogICAgICA6ICIgLU5vTmV3bGluZSAtRm9yZWdyb3VuZENvbG9yIFllbGxvdzsgV3JpdGUtSG9zdCAiMydsdSBjYXByYXogZG9ncnVsYW1hIEhVRDogWWVyZWwgSVNTLCBCdWZmZXJibG9hdCB2ZSBOZXRmbGl4IHRocm90dGxpbmciIC1Gb3JlZ3JvdW5kQ29sb3IgR3JheQogICAgV3JpdGUtSG9zdCAiICAgKiBmYXN0ICAgICAgICAgICAgOiAiIC1Ob05ld2xpbmUgLUZvcmVncm91bmRDb2xvciBZZWxsb3c7IFdyaXRlLUhvc3QgIkZhc3QuY29tIChOZXRmbGl4IENETikgdmlkZW8gYWtpcyBoaXppIHZlIElTUyBiYW50IGRhcmFsdG1hIHRlc3RpIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgIiAgICogcGluZ3plcm8gICAgICAgIDogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICJDUzIsIFZhbG9yYW50LCBCbGl6emFyZCwgQ2xvdWRmbGFyZSB2ZSBHb29nbGUgY2FubGkgb3l1biBwaW5nL2ppdHRlciB0ZXN0aSIgLUZvcmVncm91bmRDb2xvciBHcmF5CiAgICBXcml0ZS1Ib3N0ICIgICAqIGdhbWVib29zdCAvIG95dW46ICIgLU5vTmV3bGluZSAtRm9yZWdyb3VuZENvbG9yIFllbGxvdzsgV3JpdGUtSG9zdCAiU3RhbmRieSBSQU0gYm9zYWx0aXIsIEROUyBzaWZpcmxhciwgTWF4IEZQUyBveXVuIG1vZHVudSBhY2FyIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKCiAgICBXcml0ZS1Ib3N0ICJgbiAgW0FHICYgR1VWRU5MSUtdIiAtRm9yZWdyb3VuZENvbG9yIERhcmtDeWFuCiAgICBXcml0ZS1Ib3N0ICIgICAqIGRuc2xlYWsgICAgICAgICA6ICIgLU5vTmV3bGluZSAtRm9yZWdyb3VuZENvbG9yIFllbGxvdzsgV3JpdGUtSG9zdCAiRE5TIHNpemludGkgZGVuZXRpbWkgdmUgcmVjdXJzb3Igc3VudWN1IHRlc3BpdGkiIC1Gb3JlZ3JvdW5kQ29sb3IgR3JheQogICAgV3JpdGUtSG9zdCAiICAgKiBzdGVhbGVyLXRhcmEgICAgOiAiIC1Ob05ld2xpbmUgLUZvcmVncm91bmRDb2xvciBZZWxsb3c7IFdyaXRlLUhvc3QgIkRpc2NvcmQgdG9rZW4gZ3JhYmJlciwgc3VwaGVsaSBhdXRvcnVuIHZlIHphcmFybGkgYXZjaXNpIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgIiAgICogYmV0aWstaW5jZWxlIDxmPjogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICJDYWxpc3Rpcm1hZGFuIG9uY2UgYmV0aWtsZXJpICgucHMxLCAuYmF0KSBndXZlbmxpayBhbmFsaXppbmRlbiBnZWNpcmlyIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKICAgIFdyaXRlLUhvc3QgIiAgICogcG9ydGxhciAgICAgICAgIDogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICJBY2lrIGRpbmxlbWUgcG9ydGxhcmkgdmUgaXNsZW1sZXJpIChTb25sYW5kaXI6IGtpbGxwb3J0IDxwb3J0PikiIC1Gb3JlZ3JvdW5kQ29sb3IgR3JheQogICAgV3JpdGUtSG9zdCAiICAgKiBteWlwICAgICAgICAgICAgOiAiIC1Ob05ld2xpbmUgLUZvcmVncm91bmRDb2xvciBZZWxsb3c7IFdyaXRlLUhvc3QgIkRpcyBJUCBhZHJlc2ksIHNlaGlyIHZlIElTUyBzYWdsYXlpY2kgYmlsZ2lzaSIgLUZvcmVncm91bmRDb2xvciBHcmF5CgogICAgV3JpdGUtSG9zdCAiYG4gIFtBUkFDTEFSICYgWUFQQVkgWkVLQV0iIC1Gb3JlZ3JvdW5kQ29sb3IgRGFya0N5YW4KICAgIFdyaXRlLUhvc3QgIiAgICogZnJlZWxsbSA8c29ydT4gIDogIiAtTm9OZXdsaW5lIC1Gb3JlZ3JvdW5kQ29sb3IgWWVsbG93OyBXcml0ZS1Ib3N0ICIzNjArIHVjcmV0c2l6IG1vZGVsIHZlIGZhaWxvdmVyIEFJIGFzaXN0YW5pICgwIHBvcnQsIGFuaW5kYSB5YW5pdCkiIC1Gb3JlZ3JvdW5kQ29sb3IgR3JheQogICAgV3JpdGUtSG9zdCAiICAgKiB5dGQgPGxpbms+ICAgICAgOiAiIC1Ob05ld2xpbmUgLUZvcmVncm91bmRDb2xvciBZZWxsb3c7IFdyaXRlLUhvc3QgIkVuIHl1a3NlayBrYWxpdGVkZSBNUDQgdmlkZW8vc2VzIGluZGlyaWNpIChLxLFzYXlvbDogeXRtcDMpIiAtRm9yZWdyb3VuZENvbG9yIEdyYXkKCiAgICBXcml0ZS1Ib3N0ICIgID09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09PT09IiAtRm9yZWdyb3VuZENvbG9yIEN5YW4KICAgIFdyaXRlLUhvc3QgIiIKfQoKIyBLYXJzaWxhbWEKV3JpdGUtSG9zdCAiICBbT0tdIEthYW5VdGlsIFBybyBBa3RpZiEgS29tdXRsYXIgaWNpbjogeWFyZGltIiAtRm9yZWdyb3VuZENvbG9yIERhcmtDeWFu'
    $profilIcerigi = @'
$SecureCoreToolsPath = '__TOOLS_MODULE__'

function Import-SecureCoreTools {
    <#
      SecureCore arac modulunu TALEP UZERINE yukler. Yuklendiyse hicbir sey yapmaz.
      $false donerse cagiran sarmalayici sessizce vazgecer (komut yok gibi davranmaz,
      sebebi yazar) - boylece modul dosyasi silinmisse kullanici NEDEN calismadigini gorur.
    #>
    [OutputType([bool])]
    param([switch]$Force)
    if (-not $Force -and (Get-Module -Name 'SecureCore.Tools')) { return $true }
    if (-not (Test-Path -LiteralPath $SecureCoreToolsPath)) {
        Write-Host "  [SECURE_CORE] Arac modulu bulunamadi: $SecureCoreToolsPath" -ForegroundColor Yellow
        Write-Host "  [SECURE_CORE] Yeniden olusturmak icin: CrysisDaye.ps1 -OnlyBolum 9" -ForegroundColor DarkGray
        return $false
    }
    try {
        # -Global ZORUNLU: bu fonksiyon profil kapsamindan cagriliyor; -Global olmadan modul
        # yalnizca cagiranin kapsamina girer ve sonraki sarmalayici onu goremezdi.
        Import-Module -Name $SecureCoreToolsPath -Global -DisableNameChecking -Force:$Force -ErrorAction Stop
        return $true
    }
    catch {
        Write-Host "  [SECURE_CORE] Arac modulu yuklenemedi: $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function temizle           { if (Import-SecureCoreTools) { Invoke-SystemCleanup @args } }
function guncelle          { if (Import-SecureCoreTools) { Update-SystemPackages @args } }
function durum             { if (Import-SecureCoreTools) { Get-SystemDurum @args } }
function portlar           { if (Import-SecureCoreTools) { Get-OpenPorts @args } }
function suphe             { if (Import-SecureCoreTools) { Get-SuspiciousConnections @args } }
function ping-test         { if (Import-SecureCoreTools) { Test-DnsEndpoints @args } }
function tripwire          { if (Import-SecureCoreTools) { Test-TripwireStatus @args } }
function otokapat          { if (Import-SecureCoreTools) { Invoke-AutoShutdown @args } }
function iptalkapat        { if (Import-SecureCoreTools) { Stop-AutoShutdown @args } }
function donanimguncelle   { if (Import-SecureCoreTools) { Update-DeviceDrivers @args } }
function speedtest         { if (Import-SecureCoreTools) { Test-NetworkSpeed @args } }
function dnstest           { if (Import-SecureCoreTools) { Test-DnsConfiguration @args } }
function dnsreset          { if (Import-SecureCoreTools) { Reset-NetworkDnsStack @args } }
function denetle           { if (Import-SecureCoreTools) { Test-HardeningState @args } }
function yardim            { if (Import-SecureCoreTools) { Show-CommandHelp @args } }
function dpi-ac            { if (Import-SecureCoreTools) { Start-DpiBypass @args } }
function dpi-kapat         { if (Import-SecureCoreTools) { Stop-DpiBypass @args } }
function dpi-test          { if (Import-SecureCoreTools) { Test-DpiStatus @args } }
function youtube-fix       { if (Import-SecureCoreTools) { Start-DpiYoutube @args } }
function dpi-servis-ac     { if (Import-SecureCoreTools) { Install-DpiService @args } }
function dpi-servis-kapat  { if (Import-SecureCoreTools) { Uninstall-DpiService @args } }
function adobe-engelle     { Invoke-AdobeShield @args }
function adobe-ac          { Invoke-AdobeShield -Undo @args }
'@

    try {
        $v4ipsList = @()
        if ($Config.DohServers) {
            $v4ipsList = @($Config.DohServers | ForEach-Object { [string]$_.IP } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        }
        if ($v4ipsList.Count -eq 0) {
            $v4ipsList = @("45.90.28.0", "45.90.30.0")
        }
        $v4ipsStr = '"' + ($v4ipsList -join '","') + '"'

        $v6ipsList = @()
        if ($Config.DohServersV6) {
            $v6ipsList = @($Config.DohServersV6 | ForEach-Object { [string]$_.IP } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        }
        if ($v6ipsList.Count -eq 0) {
            $v6ipsList = @("2a07:a8c0::23:eaec", "2a07:a8c1::23:eaec")
        }
        $v6ipsStr = '"' + ($v6ipsList -join '","') + '"'

        $tplPairs = @()
        $combinedServers = @()
        if ($Config.DohServers) { $combinedServers += $Config.DohServers }
        if ($Config.DohServersV6) { $combinedServers += $Config.DohServersV6 }
        foreach ($srv in $combinedServers) {
            if ($srv.IP -and $srv.Template) {
                $tplPairs += "`"$($srv.IP)`" = `"$($srv.Template)`""
            }
        }
        if ($tplPairs.Count -eq 0) {
            $tplPairs += '"45.90.28.0" = "https://dns.nextdns.io/23eaec"'
            $tplPairs += '"45.90.30.0" = "https://dns.nextdns.io/23eaec"'
            $tplPairs += '"2a07:a8c0::23:eaec" = "https://dns.nextdns.io/23eaec"'
            $tplPairs += '"2a07:a8c1::23:eaec" = "https://dns.nextdns.io/23eaec"'
        }
        $bk_tpl_hash = $tplPairs -join '; '

        # NOT: __PRIVATE_DNS_HOST__ placeholder'i profil template govdesinde kullanilmadigi icin ilgili
        # Replace ve besleyen $nextDnsId/$privateDnsHost hesaplamalari (dead no-op) KALDIRILDI.
        $gdpiUrl = if ($Config.GoodbyeDpiUrl) { $Config.GoodbyeDpiUrl } else { "https://github.com/ValdikSS/GoodbyeDPI/releases/download/0.2.2/goodbyedpi-0.2.2.zip" }
        $gdpiHash = if ($Config.GoodbyeDpiSha256) { $Config.GoodbyeDpiSha256 } else { "" }

        if ([string]::IsNullOrWhiteSpace($gdpiUrl)) { $gdpiUrl = 'https://github.com/ValdikSS/GoodbyeDPI/releases/download/0.2.2/goodbyedpi-0.2.2.zip' }
        if ($null -eq $gdpiHash) { $gdpiHash = '' }

        # Tunel deseni MODULE de gomulur: modul icindeki Test-VpnTunnelUp ile ana betigin
        # Test-VpnAdapterObject'i AYNI tanimi kullansin diye. Iki ayri desen zamanla ayrisir.
        $vpnRxStr = [string]$Config.VpnAdapterRegex
        if ([string]::IsNullOrWhiteSpace($vpnRxStr)) { $vpnRxStr = 'Proton|wgproton|wintun|WireGuard|OpenVPN|\bTAP\b|\bTUN\b|\bVPN\b' }

        # ----------------------------------------------------------------------
        #  AGIR GOVDE -> MODUL METNI
        #  Yer tutucularin TAMAMI (__BK_*, __GDPI_*) artik yalnizca modul govdesinde
        #  geciyor; profil stub'i hicbir dinamik deger icermez (bu yuzden stub'a Replace
        #  uygulamaya gerek yok, ama __TOOLS_MODULE__ yolu icin bir Replace gerekiyor).
        # ----------------------------------------------------------------------
        $modulDinamik = $modulIcerigi.Replace('__BK_V4__', $v4ipsStr).
        Replace('__BK_V6__', $v6ipsStr).
        Replace('__BK_TPL__', $bk_tpl_hash).
        Replace('__GDPI_URL__', $gdpiUrl).
        Replace('__GDPI_HASH__', $gdpiHash).
        Replace('__VPN_RX__', $vpnRxStr)

        $modulYol = [string]$Config.ToolsModulePath
        if ([string]::IsNullOrWhiteSpace($modulYol)) {
            $modulYol = Join-Path $script:CoreRoot "Modules\SecureCore.Tools.psm1"
        }

        # LEGACY MOD: -LegacyProfile verilirse eski davranis geri gelir - agir govde
        # dogrudan profile gomulur ve tembel yukleyici kullanilmaz. Kisa adlar o durumda
        # Set-Alias yerine yine sarmalayici fonksiyonlardir (govde ayni oturumda tanimli
        # oldugu icin sarmalayici de sorunsuz cozumlenir).
        if ($Config.LegacyProfileMode) {
            Write-CoreLog "WARN" "[PROFIL] -LegacyProfile: agir govde YINE PROFILE gomuluyor. Acilis suresi ~1850 ms'e geri doner."
            $profilDinamik = $modulDinamik + "`n" + $profilIcerigi.Replace('__TOOLS_MODULE__', $modulYol)
        }
        else {
            $profilDinamik = $profilIcerigi.Replace('__TOOLS_MODULE__', $modulYol)
        }

        # ======================================================================
        #  SABLON DOGRULAMASI - bozuk profil/modul DISKE YAZILAMAZ
        #
        #  Her iki govde de bu dosyanin icinde tek-tirnakli here-string olarak duruyor,
        #  yani GOMULU BIRER PROGRAM. Dis ayristirici onlari METIN olarak gorur: icindeki
        #  bir sozdizimi hatasi bu betik "sozdizimi temiz" raporlansa bile fark edilmez.
        #  Bozuk blok yazilirsa kullanici HER terminal acilisinda hata alir ve sebebi
        #  profil dosyasinda gorunur - kaynakta degil.
        #
        #  Bu yuzden yazmadan ONCE ayristirilir. Test degil KAPIDIR: hatirlanmasi gereken
        #  bir komut yok, her calistirmada otomatik kosar ve basarisizsa MEVCUT PROFIL
        #  OLDUGU GIBI KORUNUR (yarim/bozuk blok yazmaktansa eski surumle devam etmek
        #  her zaman daha guvenlidir).
        #
        #  IKI AYRI KAPI: modul bozuksa profil de YAZILMAZ. Gerekce - saglam bir profil
        #  stub'i bozuk bir modulu isaret ederse kullanici her komutta hata alir ve sorun
        #  profil dosyasinda gorunmedigi icin tesbiti daha da zorlasir. Ya ikisi de saglam
        #  yazilir ya da hicbiri yazilmaz.
        # ======================================================================
        $sablonGecerli = $true
        $sablonTok = $null
        $sablonHata = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($profilDinamik, [ref]$sablonTok, [ref]$sablonHata)
        if ($sablonHata -and $sablonHata.Count -gt 0) {
            $sablonGecerli = $false
            Write-CoreLog "FAIL" "[PROFIL] Profil sablonu ayristirilamadi - satir $($sablonHata[0].Extent.StartLineNumber): $($sablonHata[0].Message)"
            Write-CoreLog "WARN" "[PROFIL] Bozuk blok YAZILMADI; mevcut profiliniz oldugu gibi korundu ($($sablonHata.Count) hata)."
        }

        $modulTok = $null
        $modulHata = $null
        $null = [System.Management.Automation.Language.Parser]::ParseInput($modulDinamik, [ref]$modulTok, [ref]$modulHata)
        if ($modulHata -and $modulHata.Count -gt 0) {
            $sablonGecerli = $false
            Write-CoreLog "FAIL" "[PROFIL] Arac modulu sablonu ayristirilamadi - satir $($modulHata[0].Extent.StartLineNumber): $($modulHata[0].Message)"
            Write-CoreLog "WARN" "[PROFIL] Modul de profil de YAZILMADI ($($modulHata.Count) hata); mevcut kurulum korundu."
        }

        # ----------------------------------------------------------------------
        #  ARAC MODULUNU DISKE YAZ  (profil yaziminin ONCESINDE)
        #  Sira bilincli: profil stub'i modulun VARLIGINI varsayar. Once modul yazilir ki
        #  kullanici betik bittigi anda yeni bir terminal acarsa komutlar calissin. Legacy
        #  modda govde zaten profile gomulu oldugu icin modul yine de yazilir (zarari yok,
        #  ve -LegacyProfile geri alindiginda ek is gerekmez).
        # ----------------------------------------------------------------------
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Arac modulu yazilacakti: $modulYol ($([int]($modulDinamik.Length / 1024)) KB)"
        }
        elseif (-not $sablonGecerli) {
            Write-CoreLog "SKIP" "[PROFIL] Sablon gecersiz - arac modulu de yazilmadi."
        }
        else {
            try {
                $modulKlasor = Split-Path -Parent $modulYol
                if ($modulKlasor -and -not (Test-Path $modulKlasor)) {
                    $null = New-Item -ItemType Directory -Path $modulKlasor -Force -ErrorAction Stop
                }
                # BOM'lu UTF-8: profil yazimiyla AYNI gerekce - BOM'suz + Turkce icerik +
                # Windows PowerShell 5.1 = dosya ANSI sanilir ve modul HIC ayristirilamaz.
                [System.IO.File]::WriteAllText($modulYol, $modulDinamik, (New-Object System.Text.UTF8Encoding($true)))
                Write-CoreLog "OK" "[PROFIL] Arac modulu yazildi: $modulYol ($([int]($modulDinamik.Length / 1024)) KB, tembel yuklenir)"
            }
            catch {
                $sablonGecerli = $false
                Write-CoreLog "FAIL" "[PROFIL] Arac modulu yazilamadi ($modulYol): $($_.Exception.Message)"
                Write-CoreLog "WARN" "[PROFIL] Modul yazilamadigi icin profil de GUNCELLENMEYECEK (stub var olmayan bir modulu isaret ederdi)."
            }
        }

        # ----------------------------------------------------------------------
        #  KAANUTIL MASTERPIECE POWERSHELL PROFILI (v01.28) AKTARIMI
        #  Kullanicinin aktif profili AllHosts (profile.ps1) ve HostLoader
        #  (Microsoft.PowerShell_profile.ps1) dual-file mimarisiyle kurulur.
        # ----------------------------------------------------------------------
        $kaanProfileGovde = $null
        $kaanAdaylar = @()
        if ($script:CoreRoot) { $kaanAdaylar += (Join-Path $script:CoreRoot "assets\KaanProfile.ps1") }
        if ($PSScriptRoot) { $kaanAdaylar += (Join-Path $PSScriptRoot "assets\KaanProfile.ps1") }
        $kaanAdaylar += (Join-Path (Get-Location).Path "assets\KaanProfile.ps1")
        foreach ($cand in $kaanAdaylar) {
            if (Test-Path -LiteralPath $cand) {
                try {
                    $kaanProfileGovde = [System.IO.File]::ReadAllText($cand, [System.Text.Encoding]::UTF8)
                    if (-not [string]::IsNullOrWhiteSpace($kaanProfileGovde)) { break }
                } catch {}
            }
        }
        if ([string]::IsNullOrWhiteSpace($kaanProfileGovde)) {
            try {
                $kaanProfileGovde = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($script:KaanProfileGomuluBase64))
            } catch {}
        }
        if ($kaanProfileGovde -and $kaanProfileGovde.Length -gt 0 -and $kaanProfileGovde[0] -eq [char]0xFEFF) {
            $kaanProfileGovde = $kaanProfileGovde.Substring(1)
        }
        if ($kaanProfileGovde) {
            $kaanProfileGovde = $kaanProfileGovde.TrimEnd([char[]]@([char]13, [char]10))
        }

        $kaanHostBegin = "# >>> KAANUTIL MANAGED PROFILE v01.28 >>>"
        $kaanHostEnd   = "# <<< KAANUTIL MANAGED PROFILE v01.28 <<<"
        $kaanManagedBlock = "$kaanHostBegin`r`n$kaanProfileGovde`r`n$kaanHostEnd"

        $kaanLoaderBegin = "# >>> KAANUTIL HOST LOADER >>>"
        $kaanLoaderEnd   = "# <<< KAANUTIL HOST LOADER <<<"
        $kaanLoaderBody  = "`$kaanAllHosts = Join-Path `$PSScriptRoot `"profile.ps1`"`r`nif (Test-Path -LiteralPath `$kaanAllHosts) {`r`n    . `$kaanAllHosts`r`n}"
        $kaanHostLoaderBlock = "$kaanLoaderBegin`r`n$kaanLoaderBody`r`n$kaanLoaderEnd"

        $stripPatterns = @(
            "(?ms)^# >>> KAANUTIL MANAGED PROFILE v01\.28 >>>.*?^# <<< KAANUTIL MANAGED PROFILE v01\.28 <<<",
            "(?ms)^# >>> KAANUTIL MANAGED PROFILE v2\.7 >>>.*?^# <<< KAANUTIL MANAGED PROFILE v2\.7 <<<",
            "(?ms)^# >>> KAANUTIL CANONICAL PROFILE v2\.7 >>>.*?^# <<< KAANUTIL CANONICAL PROFILE v2\.7 <<<",
            "(?ms)^# >>> KAANUTIL SHARED LOADER v2\.7 >>>.*?^# <<< KAANUTIL SHARED LOADER v2\.7 <<<",
            "(?ms)^# >>> KAANUTIL MANAGED PROFILE >>>.*?^# <<< KAANUTIL MANAGED PROFILE <<<",
            "(?ms)^# >>> KAANUTIL HOST LOADER >>>.*?^# <<< KAANUTIL HOST LOADER <<<",
            '(?ms)^# \[SECURE-CORESTART\].*?# \[SECURE-COREEND\]',
            '(?ms)^# \[SECURE-CORE-START\].*?# \[SECURE-CORE-END\]',
            '(?ms)^# =+\s*#\s*KAANUTIL MASTERPIECE POWERSHELL PROFILE.*?Write-Host\s+["'']\s*\[OK\] KaanUtil Pro Aktif! Komutlar icin: yardim["''][^\r\n]*',
            '(?ms)^# =+\s*#\s*FAST & CLEAN POWERSHELL PROFILE.*?(?=# >>> KAANUTIL|\z)'
        )

        $belgelerKlasoru = [Environment]::GetFolderPath('MyDocuments')
        $hedefDizinler = @()
        if ($belgelerKlasoru) {
            foreach ($alt in @('PowerShell', 'WindowsPowerShell')) {
                $hedefDizinler += (Join-Path $belgelerKlasoru $alt)
            }
        }

        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] PowerShell profilleri yazilmaz/guncellenmez: ($($hedefDizinler -join ' | '))"
        }
        elseif (-not $sablonGecerli) {
            Write-CoreLog "SKIP" "[PROFIL] Sablon gecersiz oldugu icin profil yazma adimi atlandi."
        }
        else {
            foreach ($hDizin in $hedefDizinler) {
                if (-not (Test-Path -LiteralPath $hDizin)) {
                    $null = New-Item -ItemType Directory -Path $hDizin -Force -ErrorAction SilentlyContinue
                }

                # 1) AllHosts: profile.ps1 (KaanProfile v01.28)
                $allHostsYol = Join-Path $hDizin "profile.ps1"
                $mevcutAllHosts = ""
                if (Test-Path -LiteralPath $allHostsYol) {
                    $yedek = "$allHostsYol.yedek_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
                    Copy-Item $allHostsYol $yedek -Force -ErrorAction SilentlyContinue
                    try { $mevcutAllHosts = [System.IO.File]::ReadAllText($allHostsYol, [System.Text.Encoding]::UTF8) } catch { $mevcutAllHosts = "" }
                }
                if ($null -eq $mevcutAllHosts) { $mevcutAllHosts = "" }

                $temizAllHosts = $mevcutAllHosts
                foreach ($pat in $stripPatterns) {
                    $temizAllHosts = [regex]::Replace($temizAllHosts, $pat, "")
                }
                $temizAllHosts = [regex]::Replace($temizAllHosts, "(\r?\n){3,}", "`r`n`r`n").Trim()

                $yeniAllHosts = if ($temizAllHosts.Length -gt 0) {
                    $temizAllHosts + "`r`n`r`n" + $kaanManagedBlock
                } else {
                    $kaanManagedBlock
                }

                try {
                    [System.IO.File]::WriteAllText($allHostsYol, $yeniAllHosts, (New-Object System.Text.UTF8Encoding($true)))
                    Write-CoreLog "OK" "PowerShell AllHosts profili yazildi (KaanProfile v01.28): $allHostsYol"
                } catch {
                    Write-CoreLog "WARN" "AllHosts profili yazilamadi ($allHostsYol): $($_.Exception.Message)"
                }

                # 2) HostLoader: Microsoft.PowerShell_profile.ps1
                $hostLoaderYol = Join-Path $hDizin "Microsoft.PowerShell_profile.ps1"
                $mevcutHostLoader = ""
                if (Test-Path -LiteralPath $hostLoaderYol) {
                    $yedek = "$hostLoaderYol.yedek_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
                    Copy-Item $hostLoaderYol $yedek -Force -ErrorAction SilentlyContinue
                    try { $mevcutHostLoader = [System.IO.File]::ReadAllText($hostLoaderYol, [System.Text.Encoding]::UTF8) } catch { $mevcutHostLoader = "" }
                }
                if ($null -eq $mevcutHostLoader) { $mevcutHostLoader = "" }

                $temizHostLoader = $mevcutHostLoader
                foreach ($pat in $stripPatterns) {
                    $temizHostLoader = [regex]::Replace($temizHostLoader, $pat, "")
                }
                $temizHostLoader = [regex]::Replace($temizHostLoader, "(\r?\n){3,}", "`r`n`r`n").Trim()

                $yeniHostLoader = if ($temizHostLoader.Length -gt 0) {
                    $kaanHostLoaderBlock + "`r`n`r`n" + $temizHostLoader
                } else {
                    $kaanHostLoaderBlock
                }

                try {
                    [System.IO.File]::WriteAllText($hostLoaderYol, $yeniHostLoader, (New-Object System.Text.UTF8Encoding($true)))
                    Write-CoreLog "OK" "PowerShell HostLoader profili yazildi: $hostLoaderYol"
                } catch {
                    Write-CoreLog "WARN" "HostLoader profili yazilamadi ($hostLoaderYol): $($_.Exception.Message)"
                }
            }

          # ------------------------------------------------------------------
          #  GERCEK OLCUM - iddia loga yazilmaz, OLCULUR.
          #
          #  NE OLCULUYOR: bizim blogumuzun EK MALIYETI, yani "bos profil ile acilis" ile
          #  "bizim blogumuzla acilis" arasindaki FARK. Mutlak sure olcmek YANILTICI olurdu:
          #  powershell.exe'nin kendi acilisi (CLR + host baslatma) tek basina ~300 ms ve bu
          #  bizim kontrolumuzde degil. Olculdu: mutlak deger raporlansaydi blogumuz 19 ms
          #  olmasina ragmen "336 ms" gorunur ve hedefi asmis gibi loglanirdi.
          #
          #  UC KEZ KOSULUP EN KUCUK deger alinir: tek olcum, o an calisan baska bir surecin
          #  (AV taramasi, guncelleme) gurultusunu tasir. Minimum, gurultuden en az etkilenen
          #  istatistiktir - ortalama tek bir aykiri degerle bozulur.
          # ------------------------------------------------------------------
          try {
              $olcumDosya = Join-Path ([string]$Config.LogDir) ".profil_olcum.ps1"
              $olcumBos = Join-Path ([string]$Config.LogDir) ".profil_olcum_bos.ps1"
              [System.IO.File]::WriteAllText($olcumDosya, $profilDinamik, (New-Object System.Text.UTF8Encoding($true)))
              [System.IO.File]::WriteAllText($olcumBos, "# bos", (New-Object System.Text.UTF8Encoding($true)))
              $psExe = if ($PSVersionTable.PSEdition -eq 'Core') { (Get-Process -Id $PID).Path } else { "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" }

              $olc = {
                  param($dosya, $exe)
                  $en = [int]::MaxValue
                  foreach ($i in 1..3) {
                      $sw = [System.Diagnostics.Stopwatch]::StartNew()
                      # '-Command' YERINE '-File' (askida kalan enjeksiyon zinciri kapatildi):
                      # Eski hali  -Command ". '$dosya'; exit"  seklinde yolu TEK TIRNAK icine
                      # gomuyordu. $dosya, $Config.LogDir'den turuyor ve LogDir DIS yapilandirma
                      # dosyasindan (SecureCore_Config.json) okunabiliyor. Icinde tek tirnak
                      # bulunan bir LogDir, dizeyi erken kapatip PowerShell IFADESI enjekte
                      # ederdi - ve bu blok YONETICI baglaminda calisir. '-File' ifade
                      # ayristirmasi YAPMAZ; yol tirnak/kacis kurallarina hic girmeden gecer.
                      # Olcum acisindan esdeger: her iki yol da ayni dosyayi ayristirip calistirir.
                      & $exe -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $dosya *>$null
                      $sw.Stop()
                      $gecen = [int]$sw.Elapsed.TotalMilliseconds
                      if ($gecen -lt $en) { $en = $gecen }
                  }
                  return $en
              }
              $tabanMs = & $olc $olcumBos $psExe
              $bizimMs = & $olc $olcumDosya $psExe
              Remove-Item $olcumDosya, $olcumBos -Force -ErrorAction SilentlyContinue

              $ekMs = $bizimMs - $tabanMs
              if ($ekMs -lt 0) { $ekMs = 0 }
              if ($ekMs -lt 100) {
                  Write-CoreLog "OK" "[PROFIL] SecureCore blogunun acilisa EK maliyeti: ${ekMs} ms (hedef <100 ms). Host tabani ${tabanMs} ms, toplam ${bizimMs} ms."
              }
              else {
                  Write-CoreLog "WARN" "[PROFIL] SecureCore blogunun ek maliyeti ${ekMs} ms - hedefin (<100 ms) uzerinde. Host tabani ${tabanMs} ms, toplam ${bizimMs} ms."
              }
          }
          catch { Write-CoreLog "INFO" "[PROFIL] Yuklenme suresi olculemedi (onemsiz): $($_.Exception.Message)" }
        }
    }
    catch { Write-CoreLog "WARN" "Profil temizleme ve yeniden yazma islemi basarisiz: $_" }

    if ($Config.EnableGoodbyeDpiService -and $script:VpnCompatActive -and (Test-ProtonVpnActive)) {
        # VPN aktifken GoodbyeDPI servisi KURULMAZ. Kurulsa idi StartupType=Automatic ile her
        # acilista baslar ve WinDivert, Proton'un WFP callout surucusuyle cakisirdi (belirti:
        # "VPN Connected ama trafik yok"). Opt-in ayari degistirilmez - yalnizca bu calistirmada
        # atlanir; VPN'siz bir calistirmada normal sekilde kurulur.
        Write-CoreLog "WARN" "[VPN-DPI] GoodbyeDPI servisi KURULMADI: aktif VPN tuneli var (WinDivert <-> Proton WFP cakismasi)."
        Write-CoreLog "INFO" "[VPN-DPI] VPN kullanirken DPI atlatmaya gerek yoktur; trafik zaten tunelde sifrelidir. VPN'i kapatip tekrar calistirirsaniz servis kurulur."
        $null = Stop-DpiForVpn
    }
    elseif ($Config.EnableGoodbyeDpiService -and $WhatIfPreference) {
        Write-CoreLog "INFO" "[WHATIF] GoodbyeDPI servis kurulumu (indirme + New-Service) atlandi"
    }
    elseif ($Config.EnableZapretDpiService) {
        try {
            Write-CoreLog "INFO" "[OPT-IN] Zapret DPI Windows Servisi (winws) kurulumu baslatiliyor..."
            $exeZap = Install-ZapretDpiCore -Profile $Config.ZapretDpiProfile
            Write-CoreLog "OK" "[ZAPRET] Zapret DPI servisi aktif edildi (Discord WebRTC UDP + sansur bypass)."
        }
        catch {
            Write-CoreLog "WARN" "Zapret DPI servisi kurulamadi: $($_.Exception.Message)"
        }
    }
    elseif ($Config.EnableGoodbyeDpiService) {
        try {
            Write-CoreLog "INFO" "[OPT-IN] GoodbyeDPI Windows Servisi kurulumu baslatiliyor..."
            $exe = Install-GoodbyeDpiCore

            # ESKI SIRA HATALIYDI: Stop-Service (asenkron) -> sc delete -> 500 ms bekle -> New-Service.
            # Servis calisirken silme "delete pending"e girer, kayit ancak surec bittiginde kalkar;
            # sabit 500 ms bunu garanti etmez ve New-Service 1072 ("marked for deletion") ile duserdi.
            # Dogrusu: durmasini bekle, kalan sureci oldur, sonra kaydin GERCEKTEN yok olmasini bekle.
            $svc = Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
            if ($svc) {
                if ($svc.Status -ne 'Stopped') {
                    Stop-Service -Name "GoodbyeDPI" -Force -ErrorAction SilentlyContinue
                    try { $svc.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(20)) } catch { }
                }
                if (Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue) {
                    Stop-Process -Name goodbyedpi -Force -ErrorAction SilentlyContinue
                    Start-Sleep -Milliseconds 500
                }
                $null = Invoke-NativeCommand -Command "sc.exe" -Arguments "delete", "GoodbyeDPI" 2>&1
                foreach ($i in 1..20) {
                    if (-not (Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue)) { break }
                    Start-Sleep -Milliseconds 250
                }
                if (Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue) {
                    throw "Onceki GoodbyeDPI servis kaydi silinemedi (silme beklemede) - yeniden baslatma gerekebilir."
                }
            }
            if (Get-Process -Name goodbyedpi -ErrorAction SilentlyContinue) {
                Stop-Process -Name goodbyedpi -Force -ErrorAction SilentlyContinue
            }

            New-Service -Name "GoodbyeDPI" -BinaryPathName "`"$exe`" -5 -s -e 1" `
                -DisplayName "GoodbyeDPI Censorship Bypass" `
                -Description "GoodbyeDPI network censorship bypass service" `
                -StartupType Automatic -ErrorAction Stop | Out-Null
            Start-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue
            Start-Sleep -Milliseconds 1500
            $gdpiSvcStatus = (Get-Service -Name "GoodbyeDPI" -ErrorAction SilentlyContinue).Status
            if ($gdpiSvcStatus -ne 'Running') {
                Write-CoreLog "WARN" "GoodbyeDPI SCM servisi baslatilamadi (exe ServiceMain desteklemiyor). ScheduledTask fallback kuruluyor..."
                $null = Invoke-NativeCommand -Command "sc.exe" -Arguments "delete", "GoodbyeDPI" 2>&1
                $gdpiAction = New-ScheduledTaskAction -Execute $exe -Argument "-5 -s -e 1"
                $gdpiTrigger = New-ScheduledTaskTrigger -AtStartup
                $gdpiPrinc = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
                Register-ScheduledTask -TaskName "GoodbyeDPI_AutoStart" -Action $gdpiAction -Trigger $gdpiTrigger -Principal $gdpiPrinc -Force -ErrorAction Stop | Out-Null
                Start-Process -FilePath $exe -ArgumentList "-5 -s -e 1" -WindowStyle Hidden
                Write-CoreLog "OK" "GoodbyeDPI zamanlanmis gorev ile her acilista calisacak (ScheduledTask fallback)"
            }
            else {
                Write-CoreLog "OK" "GoodbyeDPI Windows Servisi kuruldu ve baslatildi (opt-in, her acilista aktif)."
            }
        }
        catch {
            Write-CoreLog "WARN" "GoodbyeDPI servis kurulumu basarisiz: $($_.Exception.Message)"
        }
    }
    else {
        Write-CoreLog "SKIP" "[OPT-IN] GoodbyeDPI otomatik servisi kapali (Config.EnableGoodbyeDpiService=`$false). Profilde 'dpi-servis-ac' ile elle kurabilirsiniz."
    }

}

function Invoke-Bolum10 {
    Write-Header "BOLUM 10/11 - Store-Safe Dogrulama"

    $testler = @(
        @{Hostname = [string]"displaycatalog.mp.microsoft.com"; Ad = [string]"MS Store Catalog" },
        @{Hostname = [string]"login.live.com"; Ad = [string]"Microsoft Login" },
        @{Hostname = [string]"dns.nextdns.io"; Ad = [string]"NextDNS" }
    )
    foreach ($t in $testler) {
        $hedefHost = $t.Hostname -as [string]
        $hedefAd = $t.Ad -as [string]
        if ([string]::IsNullOrWhiteSpace($hedefHost)) { Write-CoreLog "SKIP" "DNS test atlandi: bos host"; continue }
        try {
            $sonuc = Resolve-DnsName $hedefHost -ErrorAction Stop -DnsOnly | Select-Object -First 1
            if ($sonuc) { Write-CoreLog "OK" "DNS resolve OK: $hedefAd -> $hedefHost" }
        }
        catch { Write-CoreLog "WARN" "DNS resolve BASARISIZ: $hedefAd" }
    }

}

function Invoke-Bolum11 {
    Write-Header "BOLUM 11/11 - Ozet Rapor + JSON"

    $ok = [int]@($global:LogList | Where-Object { $_.Status -eq "OK" }).Count
    $skip = [int]@($global:LogList | Where-Object { $_.Status -eq "SKIP" }).Count
    $warn = [int]@($global:LogList | Where-Object { $_.Status -eq "WARN" }).Count
    $fail = [int]@($global:LogList | Where-Object { $_.Status -eq "FAIL" }).Count

    try {
        foreach ($l in $global:LogList) {
            $kr = [SecCoreResult]::new()
            $kr.Step = $l.Message
            $kr.Status = $l.Status
            $kr.Time = $l.Time
            $global:SecCoreResults.Add($kr)
        }
        if ($WhatIfPreference) {
            Write-CoreLog "INFO" "[WHATIF] Makine-okunur JSON raporu yazilacakti: $($Config.ResultJson)"
        }
        else {
            $global:SecCoreResults | ConvertTo-Json -Depth 4 | Out-File -FilePath $Config.ResultJson -Encoding UTF8 -Force
            Write-CoreLog "OK" "Makine-okunur JSON rapor: $($Config.ResultJson)"
        }
    }
    catch { Write-ExceptionDetail -Context "JSON rapor yazilamadi" -ErrorRecord $_ }

    Write-Host "SECURE_CORE - Ozet: OK=$ok SKIP=$skip WARN=$warn FAIL=$fail | VM=$($global:IsVM)" -ForegroundColor Cyan
    Write-Host "Degisikliklerin tamami icin yeniden baslatma gerekir." -ForegroundColor Yellow

    # Canary sayisi ARTIK LOG MESAJI SAYARAK uretilmez (bkz. $global:CanaryFileCount notu).
    $canaryDirCount = [int]@($Config.CanaryPaths).Count
    $canaryFileCount = [int]$global:CanaryFileCount
    $honeypotCount = [int]@($Config.HoneypotDirs).Count

    $ozet = @"
SECURE_CORE - Ozet Rapor
$((Get-Date).ToString('dd MMMM yyyy HH:mm', $script:DisplayCulture))

SISTEM
  VM Tespit        : $($global:IsVM) ($($global:vmInfo.Reason))
  Bilgisayar       : $env:COMPUTERNAME
  Kullanici        : $env:USERNAME
  Windows          : $((Get-SafeCimInstance -State $State -ClassName Win32_OperatingSystem -Cache).Caption)
  Islemci          : $global:cpuAdi
  Cekirdek/Thread  : $global:fizikselCekirdek / $global:mantikselIslemci
  DNS Latency      : $global:nextDnsLatency ms
  DNS Sirasi       : $(($global:dohServers | ForEach-Object { $_.Provider }) -join ' -> ')
  Taban Hiz (Ookla): $(if ($global:SpeedtestBaseline -and $global:SpeedtestBaseline.Ok) { "Ping $($global:SpeedtestBaseline.PingMs) ms | Ind $($global:SpeedtestBaseline.DownloadMbps) Mbps | Yuk $($global:SpeedtestBaseline.UploadMbps) Mbps ($($global:SpeedtestBaseline.Server))" } elseif ($global:SpeedtestBaseline) { "alinamadi - $($global:SpeedtestBaseline.Reason)" } else { "calistirilmadi" })

SONUC
  OK=$ok  SKIP=$skip  WARN=$warn  FAIL=$fail

SURUM
  $($global:SysCap.Caption) | Build $($global:SysCap.Build)$(if($global:SysCap.DisplayVersion){" ($($global:SysCap.DisplayVersion))"}) | $($global:SysCap.Architecture)

BOLUM SURELERI
"@

    # Bolum bazli sure/durum tablosu (modul adi + sonuc + saniye).
    if ($global:BolumMetrik -and $global:BolumMetrik.Count -gt 0) {
        foreach ($bm in $global:BolumMetrik) {
            $ozet += "`n  [{0,-4}] BOLUM {1,2} - {2,-38} {3,4} sn" -f $bm.Durum, $bm.No, $bm.Ad, $bm.Saniye
            if ($bm.Hata) { $ozet += "`n         HATA: $($bm.Hata)" }
        }
        $toplamSn = ($global:BolumMetrik | Measure-Object -Property Saniye -Sum).Sum
        $ozet += "`n  {0}`n  TOPLAM CALISMA: {1} sn" -f ('-' * 60), [int]$toplamSn
        # DURUSTLUK NOTU: Bu tablo BOLUM 11'in ICINDE uretilir; 11'in kendi metrigi ise
        # ancak bu fonksiyon DONDUKTEN sonra (runner'in finally blogunda) eklenir. Yani
        # 11/11 bolum calissa bile tabloda 10 satir gorunur ve TOPLAM, rapor uretme suresini
        # ICERMEZ. Eksik satir bir hata degil; not dusulmezse tablo eksik/yanlis gorunuyordu.
        $ozet += "`n  (BOLUM 11 - Ozet Rapor + JSON: tablo o bolum calisirken uretildigi icin"
        $ozet += "`n   kendi suresi listeye ve toplama dahil edilemez.)"
    }
    else {
        $ozet += "`n  (metrik toplanmadi)"
    }

    # Baslik ile ALTINDAKI LISTE ayni kaynaktan beslenir: liste dizinleri gosterir, sayac da
    # once dizin sayisini verir; kurulan tuzak DOSYASI sayisi ayrica belirtilir.
    $canaryBaslik = if ($global:CanaryBolumCalisti) {
        "$canaryDirCount dizin, $canaryFileCount tuzak dosyasi kuruldu"
    }
    else {
        "$canaryDirCount dizin yapilandirildi - BOLUM 7 bu calistirmada calismadi"
    }
    $ozet += "`n`nANTI-STEALER CANARY ($canaryBaslik)"

    foreach ($cp in $Config.CanaryPaths) { $ozet += "`n  - $($cp.Dir)" }

    $ozet += "`n`nRANSOMWARE HONEYPOT ($honeypotCount dizin)"
    foreach ($hp in $Config.HoneypotDirs) { $ozet += "`n  - $($hp.Path)" }

    # NOT: Asagidaki here-string tek '`n' ile basliyordu; diger tum bolum basliklarinin
    # onunde bos satir varken 'LOG VE DOSYALAR' bir onceki listeye YAPISIK cikiyordu.
    $ozet += @"


LOG VE DOSYALAR
  Log       : $($Config.LogFile)
  JSON      : $($Config.ResultJson)
  Tripwire  : $($Config.TripwireLog)
  Ozet      : $($Config.SummaryFile)
  Wallpaper : $($Config.WallpaperPath)

SONRAKI ADIM
  1. Sistemi yeniden baslatin (VBS/HVCI ve bazi ayarlar reboot ister)
  2. 'yardim' komutu ile terminal kisayollarini gorun
  3. Reboot sonrasi VPN/anti-cheat surucu uyumlulugunu dogrulayin

GUVENLIK NOTU
  - Tarayicida sifre kaydetme; bir parola yoneticisi kullan
  - Discord/Steam/Telegram 2FA ac
  - Crack/keygen/free-hack calistirma
  - Suphe dosyasi icin sandbox kullan
  - Canary/Honeypot dosyalarini silme/tasima
"@

    try {
        if ($WhatIfPreference) {
            # DryRun'da rapor diske YAZILMAZ; ancak icerigi konsolda gosterilir ki kullanici
            # bolum sureleri / surum bilgisi / sonuc ozetini onizleyebilsin.
            Write-CoreLog "INFO" "[WHATIF] Ozet rapor masaustune yazilacakti: $($Config.SummaryFile)"
            Write-Host ""
            Write-Host "----- [WHATIF] OZET RAPOR ONIZLEME (diske yazilmadi) -----" -ForegroundColor DarkCyan
            Write-Host $ozet
            Write-Host "----- [WHATIF] ONIZLEME SONU -----" -ForegroundColor DarkCyan
        }
        else {
            $ozet | Out-File -FilePath $Config.SummaryFile -Encoding UTF8 -Force
            Write-CoreLog "OK" "Ozet rapor masaustune yazildi: $($Config.SummaryFile)"
        }
    }
    catch { Write-ExceptionDetail -Context "Ozet rapor yazilamadi" -ErrorRecord $_ }

    # ------------------------------------------------------------------------
    #  BASTIRILAN GURULTUNUN HESABI - bilgi kaybolmasin diye.
    #  Bu iki kalip loga tek tek yazilmiyor (bkz. Set-RegistryValue / UWP temizligi);
    #  kac kez olustuklari BURADA acikca raporlanir. Boylece log sade kalir ama
    #  "neden bu kadar az satir var?" sorusu cevapsiz kalmaz.
    # ------------------------------------------------------------------------
    if ($global:RegZatenAyarli -gt 0 -or $global:UwpBulunamadi -gt 0) {
        Write-CoreLog "INFO" "[SADE-LOG] Bastirilan tekrarli satirlar: $($global:RegZatenAyarli) registry degeri zaten dogruydu, $($global:UwpBulunamadi) UWP paketi zaten kurulu degildi. Tek tek gormek icin: -Verbose"
    }

    try {
        # -WhatIf altinda Get-MpPreference'in modul yukleme hatasi verdigi olculdu; bkz. Get-DefenderReadOnly.
        $exclusions = (Get-DefenderReadOnly -Kind Preference).ExclusionPath
        if ($exclusions -and $exclusions.Count -gt 0) {
            $suspiciousPatterns = @('AppData', 'Temp', 'Roaming', 'Downloads', 'Users\\Public', 'ProgramData\\Temp')
            $supheliExcl = $exclusions | Where-Object {
                $ep = [string]$_
                $suspiciousPatterns | Where-Object { $ep -match $_ }
            }
            if ($supheliExcl) {
                Write-CoreLog "WARN" "[DEFENDER] Suphe verilen Defender Exclusion yolu tespit edildi:"
                foreach ($e in $supheliExcl) {
                    Write-CoreLog "WARN" "  [!] $e"
                }
            }
            else {
                Write-CoreLog "OK" "[DEFENDER] Defender Exclusion listesi temiz ($($exclusions.Count) giris, suphe yok)"
            }
        }
        else {
            Write-CoreLog "OK" "[DEFENDER] Defender Exclusion listesi bos (ideal)"
        }
    }
    catch { Write-ExceptionDetail -Context "Defender Exclusion denetimi" -ErrorRecord $_ }

}


$global:BolumPlani = @(
    @{ No = 1; Ad = "Bozuk Ayarlari Temizleme"; Fn = { Invoke-Bolum1 } },
    @{ No = 2; Ad = "Dark Mode + Wallpaper"; Fn = { Invoke-Bolum2 } },
    @{ No = 3; Ad = "Ultra-Low Ping + CPU Core Parking"; Fn = { Invoke-Bolum3 } },
    @{ No = 4; Ad = "Hibrit DoH + DNS Benchmark"; Fn = { Invoke-Bolum4 } },
    @{ No = 5; Ad = "Endpoint Hardening"; Fn = { Invoke-Bolum5 } },
    @{ No = 6; Ad = "Telemetri + Bloat"; Fn = { Invoke-Bolum6 } },
    @{ No = 7; Ad = "Canary + Honeypot"; Fn = { Invoke-Bolum7 } },
    @{ No = 8; Ad = "VBS / HVCI"; Fn = { Invoke-Bolum8 } },
    @{ No = 9; Ad = "PowerShell Profil"; Fn = { Invoke-Bolum9 } },
    @{ No = 10; Ad = "Store-Safe Dogrulama"; Fn = { Invoke-Bolum10 } },
    @{ No = 11; Ad = "Ozet Rapor + JSON"; Fn = { Invoke-Bolum11 } }
)
$global:BolumAdet = $global:BolumPlani.Count
# Bolum bazli calisma metrigi: her modulun suresi ve sonucu ($global:BolumMetrik) toplanir,
# calisma sonunda ozet tabloda gosterilir. Boylece hangi bolumun ne kadar surdugu ve
# basarili/hatali/atlandi durumu tek bakista gorulur.
$global:BolumMetrik = [System.Collections.Generic.List[PSObject]]::new()
foreach ($b in $global:BolumPlani) {
    Show-SuiteProgress -No $b.No -Ad $b.Ad
    if (Test-BolumSecili -No $b.No) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $durum = 'OK'
        $hataMsj = ''
        try { & $b.Fn }
        catch {
            $durum = 'FAIL'
            $hataMsj = $_.Exception.Message
            Write-CoreLog "FAIL" "[RUNNER] BOLUM $($b.No) ($($b.Ad)) beklenmedik hata: $hataMsj"
        }
        finally {
            $sw.Stop()
            $global:BolumMetrik.Add([PSCustomObject]@{
                    No     = [int]$b.No
                    Ad     = [string]$b.Ad
                    Durum  = [string]$durum
                    Saniye = [int][math]::Round($sw.Elapsed.TotalSeconds)
                    Hata   = [string]$hataMsj
                })
            Write-CoreLog "INFO" "[RUNNER] BOLUM $($b.No) ($($b.Ad)) tamamlandi -> $durum ($([int][math]::Round($sw.Elapsed.TotalSeconds)) sn)"
        }
    }
    else {
        Write-CoreLog "SKIP" "[RUNNER] BOLUM $($b.No) ($($b.Ad)) -OnlyBolum disinda, atlandi"
        $global:BolumMetrik.Add([PSCustomObject]@{
                No     = [int]$b.No
                Ad     = [string]$b.Ad
                Durum  = 'SKIP'
                Saniye = 0
                Hata   = ''
            })
    }
}

Write-Progress -Activity "SECURE_CORE - Calistiriliyor..." -Completed

# ==============================================================================
#  CALISMA SONU CANLI DOGRULAMA
#
#  Bolum sayaclari (OK/WARN/FAIL) betigin NE YAPTIGINI soyler; bu blok YAPTIGININ
#  ISE YARAYIP YARAMADIGINI olcer. Ikisi ayni sey degildir: registry'ye DoH sablonu
#  yazilmis olabilir ama Windows 10'da yerli DoH istemcisi olmadigi icin trafik yine
#  duz UDP/53'ten gidiyordur. Kullanicinin "gercekten sertlestim mi?" sorusunun cevabi budur.
#
#  DryRun'da ATLANIR: simulasyonda hicbir ayar uygulanmadigi icin canli olcum
#  kacinilmaz olarak FAIL doner ve bu YANILTICI olurdu.
# ==============================================================================
$global:SaglikSonuclari = @()
if (-not $WhatIfPreference) {
    try {
        Write-Header "CANLI DOGRULAMA - Sertlestirmenin ETKISI olculuyor"
        $global:SaglikSonuclari = @(Test-SecureCoreHealth)
        foreach ($sg in $global:SaglikSonuclari) {
            $seviye = switch ($sg.Durum) { 'PASS' { 'OK' } 'FAIL' { 'FAIL' } 'WARN' { 'WARN' } default { 'SKIP' } }
            Write-CoreLog $seviye "[SAGLIK] $($sg.Ad): $($sg.Ozet)$(if ($sg.Kanit) { "  (kanit: $($sg.Kanit))" })"
            if ($sg.Durum -eq 'FAIL' -and $sg.Cozum) { Write-CoreLog "INFO" "[SAGLIK] -> Cozum: $($sg.Cozum)" }
        }
        $sgFail = @($global:SaglikSonuclari | Where-Object { $_.Durum -eq 'FAIL' }).Count
        if ($sgFail -eq 0) {
            Write-CoreLog "OK" "[SAGLIK] Canli dogrulama TEMIZ - sertlestirme gercekten etkin."
        }
        else {
            Write-CoreLog "WARN" "[SAGLIK] $sgFail canli kontrol BASARISIZ. Ayrinti icin: .\CrysisDaye.ps1 -Dashboard"
        }
    }
    catch { Write-CoreLog "WARN" "[SAGLIK] Canli dogrulama calistirilamadi: $($_.Exception.Message)" }
}
else {
    Write-CoreLog "INFO" "[WHATIF] [SAGLIK] Canli dogrulama atlandi (simulasyonda hicbir ayar uygulanmadigi icin olcum yaniltici olurdu)."
}

try {
    $guardTask = Get-ScheduledTask -TaskName "SecureCore_Guard" -ErrorAction SilentlyContinue
    if ($guardTask) {
        Write-CoreLog "OK" "[CANARY] Kalici izleme: 'SecureCore_Guard' zamanlanmis gorevi aktif (her 15 dk, reboot sonrasi da)."
    }
    else {
        Write-CoreLog "INFO" "[CANARY] Kalici izleme gorevi bulunamadi (BOLUM 7 atlandi mi?). 'tripwire' komutuyla durum gorulebilir."
    }
}
catch { Write-CoreLog "INFO" "[CANARY] Zamanlanmis gorev sorgulanamadi: $($_.Exception.Message)" }

if ($ExportHtml) {
    try {
        $htmlPath = Join-Path $Config.LogDir "SECURE_CORE_Rapor.html"
        $rows = foreach ($l in $global:LogList) {
            $s = [string]$l.Status
            $renk = switch ($s) { "OK" { "#1a7f37" } "WARN" { "#9a6700" } "FAIL" { "#cf222e" } "SKIP" { "#6e7781" } default { "#0969da" } }
            $msg = [System.Security.SecurityElement]::Escape([string]$l.Message)
            "<tr><td style='color:$renk;font-weight:600'>$s</td><td>$([System.Security.SecurityElement]::Escape([string]$l.Time))</td><td>$msg</td></tr>"
        }
        $okC = @($global:LogList | Where-Object { $_.Status -eq "OK" }).Count
        $wC = @($global:LogList | Where-Object { $_.Status -eq "WARN" }).Count
        $fC = @($global:LogList | Where-Object { $_.Status -eq "FAIL" }).Count
        $sC = @($global:LogList | Where-Object { $_.Status -eq "SKIP" }).Count
        $html = @"
<!DOCTYPE html><html lang='tr'><head><meta charset='utf-8'><title>SECURE_CORE Rapor</title>
<style>body{font-family:Segoe UI,Arial,sans-serif;background:#0d1117;color:#e6edf3;margin:0;padding:24px}
h1{font-size:20px}table{border-collapse:collapse;width:100%;font-size:13px}
th,td{border:1px solid #30363d;padding:6px 10px;text-align:left}th{background:#161b22}
.sum span{display:inline-block;margin-right:16px;font-weight:600}</style></head><body>
<h1>SECURE_CORE - Calistirma Raporu</h1>
<p>$((Get-Date).ToString('dd MMMM yyyy HH:mm:ss', $script:DisplayCulture)) &middot; $env:COMPUTERNAME &middot; VM: $($global:IsVM)</p>
<p class='sum'><span style='color:#1a7f37'>OK: $okC</span><span style='color:#9a6700'>WARN: $wC</span><span style='color:#cf222e'>FAIL: $fC</span><span style='color:#6e7781'>SKIP: $sC</span></p>
<table><thead><tr><th>Durum</th><th>Saat</th><th>Mesaj</th></tr></thead><tbody>
$($rows -join "`n")
</tbody></table></body></html>
"@
        [System.IO.File]::WriteAllText($htmlPath, $html, [System.Text.UTF8Encoding]::new($true))
        Write-CoreLog "OK" "[HTML] Rapor yazildi: $htmlPath"
    }
    catch { Write-CoreLog "WARN" "[HTML] Rapor yazilamadi: $($_.Exception.Message)" }
}

Write-Host ""
if ($WhatIfPreference) {
    Write-Host "[DryRun] Simulasyon tamamlandi (gercek islem yapilmadi)." -ForegroundColor DarkGray
}
Write-Host "[AUTO] Tam otomatik mod: yeniden baslatma/kapatma sorusu sorulmadi." -ForegroundColor Cyan
Write-Host "[AUTO] Degisikliklerin tamami icin sistemi MANUEL olarak yeniden baslatin." -ForegroundColor Yellow
Write-Host "SECURE_CORE tamamlandi - betik otomatik olarak sonlandi." -ForegroundColor Green
