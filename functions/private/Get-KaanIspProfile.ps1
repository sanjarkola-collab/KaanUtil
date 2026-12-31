function Get-KaanIspProfile {
    <#
    .SYNOPSIS
        Gercek ISS'i tespit edip en uygun GoodbyeDPI profilini dondurur.
    .DESCRIPTION
        Onceki surum Auto-Select icin
        Win32_NetworkAdapterConfiguration.Description alanini okuyup icinde
        "Superonline" ariyordu. O alan AGDA KULLANILAN DONANIMIN adidir
        ("Intel(R) Ethernet Connection I219-V"), ISS'in adi degildir -
        dolayisiyla otomatik secim HICBIR ZAMAN calismiyordu.

        Dogru yontem, cikis yolundaki ilk hop'larin ters DNS adlarina bakmaktir;
        Turkiye omurgalarinda bu adlar ISS'i acikca ele verir
        (ornegin *.ttnet.com.tr, *.superonline.net, *.turk.net, *.turksat.com.tr).
    .OUTPUTS
        PSCustomObject: Isp, Profile, Method, Confidence, Hops
    #>
    # The trace goes to the public anycast resolver 1.1.1.1 to see the ISP's first hops; nothing about this machine is in it
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingComputerNameHardcoded', '', Justification = 'Fixed public trace target 1.1.1.1')]
    [CmdletBinding()]
    param(
        [int]$MaxHops = 4,
        [int]$TimeoutMs = 1200
    )

    # Hop adi deseni -> (ISS adi, profil) esleme. Sira onemli: once ozel, sonra genel.
    $signatures = @(
        @{ Pattern = 'superonline|turkcell|tellcom';       Isp = 'Turkcell Superonline'; Profile = 'SuperonlineAlt1' },
        @{ Pattern = 'millenicom';                         Isp = 'Millenicom';           Profile = 'TurkTelekom' },
        @{ Pattern = 'ttnet|turktelekom|turk-telekom|ttn'; Isp = 'Turk Telekom / TTNET'; Profile = 'TurkTelekom' },
        @{ Pattern = 'turk\.net|turknet';                  Isp = 'TurkNet';              Profile = 'TurkiyeGenel' },
        @{ Pattern = 'vodafone';                           Isp = 'Vodafone Net';         Profile = 'TurkiyeGenel' },
        @{ Pattern = 'turksat|kablonet|kablo';             Isp = 'Kablonet / Turksat';   Profile = 'TurkiyeGenel' }
    )

    $result = [pscustomobject]@{
        Isp        = 'Bilinmiyor'
        Profile    = 'TurkiyeGenel'
        Method     = 'varsayilan'
        Confidence = 'dusuk'
        Hops       = @()
    }

    # Cevrimdisi iz 30 hop'luk zaman asimlari surer ve isin mesgul bayragini tutardi; sonuc zaten
    # varsayilan profil olurdu. Baslangic yoklamasinin buldugu cevrimdisi durum once yeniden
    # denetlenir (Wi-Fi gec baglanmis olabilir): baglanti geldiyse algilama yapilir.
    $stillOffline = $null -ne $sync -and $sync.Offline -eq $true
    if ($stillOffline -and (Get-Command -Name Test-WinUtilOfflineBlocked -ErrorAction SilentlyContinue)) {
        $stillOffline = Test-WinUtilOfflineBlocked -Action "ISS algilama" -Quiet
    }
    if ($stillOffline) {
        $result.Method = 'cevrimdisi'
        return $result
    }

    $hopNames = New-Object System.Collections.Generic.List[string]

    # --- 1. Yol: ilk hop'larin ters DNS adlari ---
    try {
        # -Hops: yalniz ilk $MaxHops hop okunur; varsayilan 30 hop'u beklemek gerekmez
        $trace = Test-NetConnection -ComputerName '1.1.1.1' -TraceRoute -Hops $MaxHops -WarningAction SilentlyContinue -ErrorAction Stop
        $hops  = @($trace.TraceRoute | Select-Object -First $MaxHops)

        foreach ($hop in $hops) {
            if ([string]::IsNullOrWhiteSpace($hop)) { continue }
            try {
                $ptr = Resolve-DnsName -Name $hop -Type PTR -DnsOnly -QuickTimeout -ErrorAction Stop |
                       Select-Object -First 1 -ExpandProperty NameHost
                if ($ptr) { $hopNames.Add([string]$ptr) }
            } catch {
                # PTR kaydi olmayan hop normaldir; sessizce atla.
                Write-KaanUiLog -Level "DEBUG" -Component "IspDetect" -Message "PTR yok: $hop"
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "IspDetect" -Message "Traceroute basarisiz: $($_.Exception.Message)"
    }

    $result.Hops = $hopNames.ToArray()

    foreach ($sig in $signatures) {
        foreach ($name in $hopNames) {
            # Invariant IgnoreCase: tr-TR'de buyuk 'I' noktasiz kucuk i'ye katlandigi icin
            # buyuk harfli PTR adlari ('...SUPERONLINE.NET') 'superonline'/'millenicom'
            # gibi 'i' iceren desenlerle -match ile ESLESMIYORDU; ISS tespiti sessizce
            # 'TurkiyeGenel' varsayilanina dusuyordu.
            if ([regex]::IsMatch($name, $sig.Pattern, 'IgnoreCase, CultureInvariant')) {
                $result.Isp        = $sig.Isp
                $result.Profile    = $sig.Profile
                $result.Method     = 'traceroute-ptr'
                $result.Confidence = 'yuksek'
                return $result
            }
        }
    }

    # --- 2. Yol: kendi genel IP'mizin ters DNS'i ---
    $timeoutSec = [Math]::Max(1, [int][Math]::Ceiling($TimeoutMs / 1000.0))
    try {
        $publicIp = (Invoke-RestMethod -Uri 'https://api.ipify.org?format=json' -TimeoutSec $timeoutSec -ErrorAction Stop).ip
        if ($publicIp) {
            $ptr = Resolve-DnsName -Name $publicIp -Type PTR -DnsOnly -QuickTimeout -ErrorAction SilentlyContinue |
                   Select-Object -First 1 -ExpandProperty NameHost
            if ($ptr) {
                $hopNames.Add([string]$ptr)
                $result.Hops = $hopNames.ToArray()
                foreach ($sig in $signatures) {
                    if ([regex]::IsMatch($ptr, $sig.Pattern, 'IgnoreCase, CultureInvariant')) {
                        $result.Isp        = $sig.Isp
                        $result.Profile    = $sig.Profile
                        $result.Method     = 'public-ip-ptr'
                        $result.Confidence = 'orta'
                        return $result
                    }
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "IspDetect" -Message "Genel IP sorgusu basarisiz: $($_.Exception.Message)"
    }

    Write-KaanUiLog -Level "WARN" -Component "IspDetect" -Message "ISS tespit edilemedi; guvenli varsayilan 'TurkiyeGenel' profili kullanilacak."
    return $result
}
