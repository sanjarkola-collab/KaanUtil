function Get-KaanRepoHubToolCatalog {
    <#
    .SYNOPSIS
        KaanUtil'in guvenlik ve teshis araclarinin katalogunu dondurur.
    .DESCRIPTION
        Yerel depoya (diske) dosya indirmeden dogrudan RAM (bellek ici) uzerinden calistirilabilen
        resmi acik kaynak guvenlik modullerini ve yapilandirmalarini tanimlar.
    .OUTPUTS
        [pscustomobject[]] Key, Repo, RelativePath, Kind, Purpose, RawUrl, ZipUrl, BundleAsset, BundleEntry
        BundleAsset / BundleEntry: assets\offline altindaki, manifestte SHA-256'si sabitlenmis arsiv
        ve modulun arsiv icindeki yolu. Bir modul (Kind = Module) YALNIZ buradan yuklenir; paket yoksa
        ya da ozeti tutmuyorsa yerel klon, onbellek ve GitHub kopyasi calistirilmaz, yerlesik motor kullanilir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param()

    return @(
        [pscustomobject]@{
            Key          = 'PersistenceSniper'
            Repo         = 'last-byte/PersistenceSniper'
            RelativePath = 'PersistenceSniper\PersistenceSniper.psd1'
            Kind         = 'Module'
            RawUrl       = 'https://raw.githubusercontent.com/last-byte/PersistenceSniper/master/PersistenceSniper/PersistenceSniper.psm1'
            ZipUrl       = 'https://github.com/last-byte/PersistenceSniper/archive/refs/heads/master.zip'
            Purpose      = 'Windows kalicilik tekniklerini (60+ vektor) RAM uzerinden salt okunur tarar.'
            # Lisansi yeniden dagitima izin vermez: yalniz yerel kopyada bulunur (.gitignore)
            BundleAsset  = 'PersistenceSniper.zip'
            BundleEntry  = 'PersistenceSniper-main/PersistenceSniper/PersistenceSniper.psm1'
        },
        [pscustomobject]@{
            Key          = 'HardeningKitty'
            Repo         = 'scipag/HardeningKitty'
            RelativePath = 'HardeningKitty.psm1'
            Kind         = 'Module'
            RawUrl       = 'https://raw.githubusercontent.com/scipag/HardeningKitty/master/HardeningKitty.psm1'
            ZipUrl       = 'https://github.com/scipag/HardeningKitty/archive/refs/heads/master.zip'
            Purpose      = 'Sistemi CIS / 0x6d69636b temellerine gore bellek uzerinden SALT OKUNUR denetler.'
            BundleAsset  = 'HardeningKitty.zip'
            BundleEntry  = 'HardeningKitty-master/HardeningKitty.psm1'
        },
        [pscustomobject]@{
            Key          = 'SysmonModular'
            Repo         = 'olafhartong/sysmon-modular'
            RelativePath = 'sysmonconfig.xml'
            Kind         = 'Config'
            RawUrl       = 'https://raw.githubusercontent.com/olafhartong/sysmon-modular/master/sysmonconfig.xml'
            ZipUrl       = $null
            Purpose      = 'MITRE ATT&CK etiketli gelismis Sysmon kural seti.'
        },
        [pscustomobject]@{
            Key          = 'SysmonConfig'
            Repo         = 'SwiftOnSecurity/sysmon-config'
            RelativePath = 'sysmonconfig-export.xml'
            Kind         = 'Config'
            RawUrl       = 'https://raw.githubusercontent.com/SwiftOnSecurity/sysmon-config/master/sysmonconfig-export.xml'
            ZipUrl       = $null
            Purpose      = 'Dengeli varsayilan Sysmon kural seti.'
        },
        [pscustomobject]@{
            Key          = 'StevenBlackHosts'
            Repo         = 'StevenBlack/hosts'
            RelativePath = 'hosts'
            Kind         = 'Data'
            RawUrl       = 'https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts'
            ZipUrl       = $null
            Purpose      = 'Reklam, telemetri ve zararli alan adi engelleme verisi.'
        }
    )
}

function Import-KaanInMemoryModule {
    <#
    .SYNOPSIS
        Bir PowerShell modulunu diske hicbir dosya kaydetmeden dogrudan bellek (RAM) uzerinden yukler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory)][string]$RawUrl,
        [Parameter(Mandatory)][string]$ModuleName,

        # Indirilen kodun SHA-256 ozeti bununla ESLESMEZSE modul CALISTIRILMAZ. Bos birakilirsa
        # hicbir sey indirilmez: dogrulanmamis uzak kod yonetici haklariyla calistirilmaz.
        [AllowEmptyString()]
        [string]$ExpectedSha256 = ""
    )

    if ([string]::IsNullOrWhiteSpace($ExpectedSha256)) {
        Write-KaanUiLog -Level "ERROR" -Component "MemoryLoader" -Message "$ModuleName icin SHA-256 sabitlenmemis; dogrulanamayan uzak kod yonetici haklariyla calistirilmaz, modul YUKLENMEDI: $RawUrl"
        return $false
    }

    Write-KaanUiLog -Level "INFO" -Component "MemoryLoader" -Message "[Sifir-Disk] $ModuleName modulu dogrudan RAM bellegine akitiliyor: $RawUrl"

    # KATMAN 1: adres denetimi. Bu fonksiyon indirdigi kodu YONETICI haklariyla
    # calistirir (irm|iex esdegeri). Onceki surumde hicbir kontrol yoktu:
    # yapilandirmaya sizan ya da MITM ile degistirilen herhangi bir adres
    # dogrudan kod calistirabiliyordu. Depoda zaten var olan HTTPS + GitHub
    # alan adi beyaz listesi burada da uygulanir.
    if (Get-Command Test-KaanUpstreamUrl -ErrorAction SilentlyContinue) {
        if (-not (Test-KaanUpstreamUrl -Url $RawUrl)) {
            Write-KaanUiLog -Level "ERROR" -Component "MemoryLoader" -Message "Adres denetimden gecemedi; modul YUKLENMEDI: $RawUrl"
            return $false
        }
    } else {
        Write-KaanUiLog -Level "ERROR" -Component "MemoryLoader" -Message "Adres denetleyicisi (Test-KaanUpstreamUrl) bulunamadi; dogrulanmamis uzak kod calistirilmaz."
        return $false
    }

    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor 3072
        $webClient = New-Object System.Net.WebClient
        $webClient.Encoding = [System.Text.Encoding]::UTF8
        $rawCode = $webClient.DownloadString($RawUrl)

        if ([string]::IsNullOrWhiteSpace($rawCode)) {
            Write-KaanUiLog -Level "WARN" -Component "MemoryLoader" -Message "Bos modul betigi alindi: $RawUrl"
            return $false
        }

        # KATMAN 2: icerik ozeti. Cagiran bir SHA-256 sabitledi ise uyusmayan kod
        # CALISTIRILMAZ. Sabitlenmediyse en azindan hesaplanan ozet gunluge yazilir
        # (denetim izi); boylece calistirilan kodun ne oldugu sonradan kanitlanabilir.
        $codeBytes = [System.Text.Encoding]::UTF8.GetBytes($rawCode)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { $actualHash = ([BitConverter]::ToString($sha.ComputeHash($codeBytes)) -replace '-', '').ToUpperInvariant() }
        finally { $sha.Dispose() }

        if ($actualHash -ne $ExpectedSha256.ToUpperInvariant()) {
            Write-KaanUiLog -Level "ERROR" -Component "MemoryLoader" -Message "Uzak modul SHA-256 dogrulamasindan GECEMEDI; CALISTIRILMADI. Beklenen: $($ExpectedSha256.ToUpperInvariant()), bulunan: $actualHash"
            return $false
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "MemoryLoader" -Message "$ModuleName icerik ozeti dogrulandi."

        # Modülü bellekte oluştur ve içe aktar
        $mod = New-Module -Name $ModuleName -ScriptBlock ([scriptblock]::Create($rawCode))
        Import-Module -ModuleInfo $mod -Global -Force
        Write-KaanUiLog -Level "SUCCESS" -Component "MemoryLoader" -Message "[Sifir-Disk] $ModuleName modulu RAM'e basariyla yuklendi (0 byte disk alani)."
        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "MemoryLoader" -Message "Bellek ici modul yukleme basarisiz: $($_.Exception.Message)"
        return $false
    }
}

function Read-KaanBundledEntry {
    <#
    .SYNOPSIS
        Paketle gelen bir arsivin tek dosyasini metin olarak dondurur veya -OutFile'a cikarir.
    .DESCRIPTION
        Arsivin kendisi cagiran tarafindan Get-KaanAssetPath -Verify ile dogrulanir. Dosya yoksa
        hata firlatir; bos bir modul ya da liste sessizce kullanilmaz.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory)][string]$ArchivePath,
        [Parameter(Mandatory)][string]$EntryPath,
        [string]$OutFile
    )

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [IO.Compression.ZipFile]::OpenRead($ArchivePath)
    try {
        $zipEntry = $archive.GetEntry($EntryPath)
        if ($null -eq $zipEntry) { throw "Arsivde bulunamadi: $EntryPath ($ArchivePath)" }
        if (-not [string]::IsNullOrWhiteSpace($OutFile)) {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($zipEntry, $OutFile, $true)
            return $OutFile
        }
        $reader = New-Object IO.StreamReader -ArgumentList $zipEntry.Open(), ([Text.Encoding]::UTF8)
        try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
    } finally {
        $archive.Dispose()
    }
}

function Import-KaanBundledModule {
    <#
    .SYNOPSIS
        Paketle gelen, SHA-256'si sabitlenmis arsivdeki bir modulu diske cikarmadan bellege yukler.
    .DESCRIPTION
        GitHub'daki surekli degisen dal yerine KaanUtil ile gelen ve manifestte ozeti sabitlenmis
        kod calisir. Diske cikarilmadigi icin yazilabilir bir dizine birakilan dosya yuklenemez.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory)][string]$ArchivePath,
        [Parameter(Mandatory)][string]$EntryPath,
        [Parameter(Mandatory)][string]$ModuleName
    )

    try {
        $code = Read-KaanBundledEntry -ArchivePath $ArchivePath -EntryPath $EntryPath
        $mod = New-Module -Name $ModuleName -ScriptBlock ([scriptblock]::Create($code))
        Import-Module -ModuleInfo $mod -Global -Force
        Write-KaanUiLog -Level "SUCCESS" -Component "RepoHub" -Message "$ModuleName paketle gelen dogrulanmis arsivden bellege yuklendi: $ArchivePath"
        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "RepoHub" -Message "$ModuleName paketle gelen arsivden yuklenemedi: $($_.Exception.Message)"
        return $false
    }
}

function Get-KaanRepoHubToolPath {
    <#
    .SYNOPSIS
        Katalogdaki bir aracin yolunu cozer veya bellek ici calisma durumunu kontrol eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory)][string]$Tool,
        [switch]$SkipOnlineDownload
    )

    $entry = @(Get-KaanRepoHubToolCatalog | Where-Object { $_.Key -eq $Tool }) | Select-Object -First 1
    if ($null -eq $entry) {
        Write-KaanUiLog -Level "ERROR" -Component "RepoHub" -Message "Katalogda boyle bir arac yok: $Tool"
        return $null
    }

    # 0. KaanUtil ile gelen, manifestte SHA-256'si sabitlenmis arsiv. Asagidaki yollar dogrulanmamis
    #    koddur (kullanici klonu, onbellek, GitHub'daki guncel dal); dogrulanmis kopya varken
    #    onlara inilmez. Donus 'BUNDLE:<arsiv>|<arsiv ici yol>'.
    if ($entry.PSObject.Properties['BundleAsset'] -and -not [string]::IsNullOrWhiteSpace([string]$entry.BundleAsset)) {
        $bundle = Get-KaanAssetPath -RelativePath ("assets\offline\" + $entry.BundleAsset) -Verify
        if ($bundle) { return "BUNDLE:$bundle|$($entry.BundleEntry)" }
    }

    # Bir modul yonetici haklariyla calisan koddur: yalniz ozeti dogrulanmis paketten yuklenir.
    # Kullanici klonu (Masaustu\kaanrepobesle, winutil\repos), winutil\upstream onbellegi ve
    # GitHub'daki guncel dal standart kullanicinin degistirebildigi ya da dogrulanmamis koddur.
    if ($entry.Kind -eq 'Module') {
        Write-KaanUiLog -Level "WARN" -Component "RepoHub" -Message "$Tool icin ozeti dogrulanmis paket (assets\offline\$($entry.BundleAsset)) yok ya da ozeti tutmuyor; yerel klon, onbellek ve GitHub kopyasi dogrulanamadigi icin yonetici haklariyla calistirilmadi. KaanUtil yerlesik motoru kullanilacak."
        return $null
    }

    # 1. Yerel Depo (kaanrepobesle veya yerel gelistirici klonu)
    $path = Get-KaanRepoHubPath -Repo $entry.Repo -RelativePath $entry.RelativePath
    if (-not [string]::IsNullOrWhiteSpace($path) -and (Test-Path -LiteralPath $path)) {
        return $path
    }

    if ($SkipOnlineDownload -or $env:KAAN_SKIP_ONLINE_DOWNLOAD -eq '1') {
        Write-KaanUiLog -Level "WARN" -Component "RepoHub" -Message "$Tool yerel depo hub'inda bulunamadi ($($entry.Repo)). 'git clone https://github.com/$($entry.Repo)' ile ekleyebilirsiniz."
        return $null
    }

    # 2. Yerel Onbellek (Varsa)
    $cacheBase = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "upstream" } else { "$env:ProgramData\KaanToolbox\upstream" }
    $toolCacheDir = Join-Path $cacheBase $entry.Key
    $cachedTarget = Join-Path $toolCacheDir $entry.RelativePath

    if (Test-Path -LiteralPath $cachedTarget) {
        return $cachedTarget
    }

    if (Test-Path -LiteralPath $toolCacheDir) {
        $leaf = Split-Path -Leaf $entry.RelativePath
        $altTarget = Get-ChildItem -Path $toolCacheDir -Filter $leaf -Recurse -File -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($altTarget) { return $altTarget.FullName }
    }

    # 3. Bellek Ici Canli Calistirma (Zero-Disk Memory Streaming). Cevrimdisi kipte ($sync.Offline)
    #    denenmez: onceden -Offline ile bile GitHub'a baglanilmaya calisiliyordu. Yerel kopyalar
    #    (yukaridaki 0-2) cevrimdisi da kullanilir.
    if ($entry.RawUrl) {
        if ($null -ne $sync -and $sync.Offline -eq $true) {
            Write-KaanUiLog -Level "WARN" -Component "RepoHub" -Message "Cevrimdisi kip: $Tool icin yerel kopya yok; cevrimici akis denenmedi."
            return $null
        }
        return "MEMORY:$($entry.RawUrl)"
    }

    return $null
}

function Show-KaanRepoHubInventory {
    <#
    .SYNOPSIS
        Guvenlik ve teshis depolarinin bellek ici ve cevrimici calisma durumunu raporlar.
    #>
    [CmdletBinding()]
    param()

    $rows = New-Object System.Collections.Generic.List[object]

    foreach ($entry in @(Get-KaanRepoHubToolCatalog)) {
        $localPath = Get-KaanRepoHubPath -Repo $entry.Repo -RelativePath $entry.RelativePath
        $isLocal = (-not [string]::IsNullOrWhiteSpace($localPath)) -and (Test-Path -LiteralPath $localPath)

        $status = if ($isLocal) { "Yerel Depo [Disk]" } else { "RAM Bellek Ici [Sifir-Disk]" }
        $source = if ($isLocal) { $localPath } else { "RAM Streaming ($($entry.RawUrl))" }
        # Moduller yalniz ozeti dogrulanmis paketten calisir; yoksa yerlesik motor kullanilir
        if ($entry.Kind -eq 'Module') {
            $bundle = if ($entry.PSObject.Properties['BundleAsset'] -and $entry.BundleAsset) { Get-KaanAssetPath -RelativePath ("assets\offline\" + $entry.BundleAsset) -Verify } else { $null }
            $status = if ($bundle) { "Dogrulanmis Paket [SHA-256]" } else { "Yerlesik Motor (dogrulanmis paket yok)" }
            $source = if ($bundle) { $bundle } else { "KaanUtil yerlesik motoru" }
        }

        $rows.Add([pscustomobject]@{
            Key       = $entry.Key
            Repo      = $entry.Repo
            Kind      = $entry.Kind
            Available = $true
            Status    = $status
            Source    = $source
            Purpose   = $entry.Purpose
        })
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "RepoHub" -Message "Guvenlik depolari durumu: $($rows.Count)/$($rows.Count) arac hazir (moduller yalniz dogrulanmis paketten, yoksa yerlesik motorla)."
    foreach ($row in $rows) {
        Write-KaanUiLog -Level "INFO" -Component "RepoHub" -Message ("[{0}] {1,-26} -> {2}" -f $row.Status, $row.Key, $row.Purpose)
    }

    return $rows.ToArray()
}

function Invoke-KaanPersistenceSniper {
    <#
    .SYNOPSIS
        PersistenceSniper ile salt okunur kalicilik taramasini RAM bellek uzerinden (diske indirmeden) calistirir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string]$ReportPath,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "RepoHub" -Message "[DryRun] PersistenceSniper ile salt okunur kalicilik taramasi calistirilacak."
        return $true
    }

    if ([string]::IsNullOrWhiteSpace($ReportPath)) {
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $ReportPath = Join-Path ([Environment]::GetFolderPath('Desktop')) "KaanUtil-PersistenceSniper-$stamp.csv"
    }

    $moduleLoaded = $false
    $modulePath = Get-KaanRepoHubToolPath -Tool 'PersistenceSniper'

    # Only the hash-verified bundle runs in this elevated process (Get-KaanRepoHubToolPath logs why not)
    if ($null -eq $modulePath -or -not $modulePath.StartsWith("BUNDLE:")) {
        Write-KaanUiLog -Level "INFO" -Component "RepoHub" -Message "KaanUtil yerlesik kalicilik motoru devreye aliniyor..."
        return (Invoke-KaanPersistenceScan)
    }

    try {
        $bundleArchive, $bundleEntry = $modulePath.Substring("BUNDLE:".Length) -split '\|', 2
        $moduleLoaded = Import-KaanBundledModule -ArchivePath $bundleArchive -EntryPath $bundleEntry -ModuleName "PersistenceSniper"

        if (-not $moduleLoaded -or -not (Get-Command Find-AllPersistence -ErrorAction SilentlyContinue)) {
            Write-KaanUiLog -Level "WARN" -Component "RepoHub" -Message "PersistenceSniper RAM'e yuklenemedi; KaanUtil yerlesik derin tarama motoruna geciliyor..."
            return (Invoke-KaanPersistenceScan)
        }

        Write-KaanUiLog -Level "INFO" -Component "RepoHub" -Message "PersistenceSniper 60+ vektor taramasi baslatildi (RAM)..."
        $findings = @(Find-AllPersistence -ErrorAction Stop)
        Write-KaanUiLog -Level "INFO" -Component "RepoHub" -Message "PersistenceSniper $($findings.Count) kalicilik kaydi buldu."

        if ($findings.Count -gt 0) {
            $findings | Export-Csv -LiteralPath $ReportPath -NoTypeInformation -Encoding UTF8 -ErrorAction Stop
            Write-KaanUiLog -Level "SUCCESS" -Component "RepoHub" -Message "Kalicilik raporu olusturuldu: $ReportPath"
        } else {
            Write-KaanUiLog -Level "SUCCESS" -Component "RepoHub" -Message "PersistenceSniper hicbir zararli kalicilik kaydi bulmadi."
        }

        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "RepoHub" -Message "PersistenceSniper hatasi: $($_.Exception.Message); KaanUtil yerlesik motoru calistiriliyor..."
        return (Invoke-KaanPersistenceScan)
    } finally {
        Remove-Module -Name "PersistenceSniper" -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-KaanHardeningAudit {
    <#
    .SYNOPSIS
        HardeningKitty ile sistemi diske dosya indirmeden RAM bellegi uzerinden SALT OKUNUR denetler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [ValidateSet("0x6d69636b", "CIS", "BSI")]
        [string]$Baseline = "0x6d69636b",

        [string]$ReportPath,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "RepoHub" -Message "[DryRun] HardeningKitty '$Baseline' temeliyle salt okunur denetim calistirilacak."
        return $true
    }

    if ([string]::IsNullOrWhiteSpace($ReportPath)) {
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $ReportPath = Join-Path ([Environment]::GetFolderPath('Desktop')) "KaanUtil-HardeningKitty-$Baseline-$stamp.csv"
    }

    $modulePath = Get-KaanRepoHubToolPath -Tool 'HardeningKitty'
    # Only the hash-verified bundle runs in this elevated process (Get-KaanRepoHubToolPath logs why not)
    if ($null -eq $modulePath -or -not $modulePath.StartsWith("BUNDLE:")) {
        Write-KaanUiLog -Level "INFO" -Component "RepoHub" -Message "KaanUtil yerlesik guvenlik ve sertlestirme paneli calistiriliyor..."
        $sec = Get-KaanSecurityDashboard
        return ($null -ne $sec)
    }

    $moduleLoaded = $false

    $tempList = $null
    try {
        $bundleArchive, $bundleEntry = $modulePath.Substring("BUNDLE:".Length) -split '\|', 2
        $moduleLoaded = Import-KaanBundledModule -ArchivePath $bundleArchive -EntryPath $bundleEntry -ModuleName "HardeningKitty"

        if (-not $moduleLoaded -or -not (Get-Command Invoke-HardeningKitty -ErrorAction SilentlyContinue)) {
            Write-KaanUiLog -Level "WARN" -Component "RepoHub" -Message "HardeningKitty RAM'e yuklenemedi; KaanUtil yerlesik guvenlik paneli gosteriliyor..."
            $sec = Get-KaanSecurityDashboard
            return ($null -ne $sec)
        }

        # Finding list'i bellekten veya yerelden calistir.
        #
        # ONCEKI HATA: -Baseline "CIS" veya "BSI" secilse bile bu adres HER ZAMAN
        # 0x6d69636b listesini indiriyordu; rapor adi ise "-CIS-" iceriyordu.
        # Yani kullaniciya CIS denetimi yapildigi soyleniyor, gercekte baska bir
        # temel uygulaniyordu. Baseline artik gercek liste adina eslenir.
        # BSI: HardeningKitty'nin BSI listeleri 'bsi_sisyphus_windows_10_*' adini tasir; 'hd' yuksek
        # koruma ihtiyacidir. Onceki ad (bsi_sys_1_2_2_..._hoher_schutzbedarf) hic var olmadigi icin
        # BSI denetimi her seferinde indirme hatasiyla dusuyordu.
        $baselineLists = @{
            '0x6d69636b' = 'finding_list_0x6d69636b_machine.csv'
            'CIS'        = 'finding_list_cis_microsoft_windows_11_enterprise_22h2_machine.csv'
            'BSI'        = 'finding_list_bsi_sisyphus_windows_10_hd_machine.csv'
        }
        $listName = $baselineLists[$Baseline]
        if ([string]::IsNullOrWhiteSpace($listName)) {
            Write-KaanUiLog -Level "ERROR" -Component "RepoHub" -Message "'$Baseline' temeli icin tanimli bir HardeningKitty listesi yok; denetim calistirilmadi."
            return $false
        }

        # Her calismada yeni ve tahmin edilemeyen bir ad: sabit bir %TEMP% dosyasi ONCEDEN varsa
        # hic dogrulanmadan kullaniliyordu; ayni kullanicida calisan bir surec denetim sonucunu
        # onceden birakacagi bir listeyle belirleyebilirdi.
        $tempList = Join-Path ([IO.Path]::GetTempPath()) ("hk_finding_{0}_{1}.csv" -f $Baseline, [guid]::NewGuid().ToString('N'))

        # Modulle ayni dogrulanmis arsivden: listeler modulun yanindaki lists\ klasorundedir.
        # Sessizce baska bir temele DUSMEYIZ: yanlis temelle denetim yapip dogru temel
        # raporlamak, denetimi hic yapmamaktan daha yanilticidir.
        $bundleRoot = $bundleEntry.Substring(0, $bundleEntry.LastIndexOf('/') + 1)
        try {
            $null = Read-KaanBundledEntry -ArchivePath $bundleArchive -EntryPath ($bundleRoot + "lists/" + $listName) -OutFile $tempList
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "RepoHub" -Message "'$Baseline' bulgu listesi paketle gelen arsivde yok ($listName); denetim calistirilmadi: $($_.Exception.Message)"
            return $false
        }

        Invoke-HardeningKitty -Mode Audit -FileFindingList $tempList -Report -ReportFile $ReportPath -SkipMachineInformation -ErrorAction Stop | Out-Null

        if (Test-Path -LiteralPath $ReportPath) {
            $rows = @(Import-Csv -LiteralPath $ReportPath -ErrorAction SilentlyContinue)
            $failed = @($rows | Where-Object { $_.Severity -in @('Medium', 'High') }).Count
            Write-KaanUiLog -Level "SUCCESS" -Component "RepoHub" -Message "HardeningKitty denetimi tamamlandi: $($rows.Count) kontrol, $failed tanesi orta/yuksek onemde. Rapor: $ReportPath"
        }

        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "RepoHub" -Message "HardeningKitty calistirilamadi: $($_.Exception.Message); KaanUtil yerlesik paneli gosteriliyor..."
        $sec = Get-KaanSecurityDashboard
        return ($null -ne $sec)
    } finally {
        if ($tempList) { Remove-Item -LiteralPath $tempList -Force -ErrorAction SilentlyContinue }
        Remove-Module -Name "HardeningKitty" -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-KaanRepoHubTool {
    <#
    .SYNOPSIS
        Guvenlik ve teshis depolarinda bulunan bir araci RAM uzerinden calistirir.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet("PersistenceSniper", "HardeningKitty", "HardeningKittyCis", "Inventory", "")]
        [string]$ToolName = "Inventory",

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    switch ($ToolName) {
        "PersistenceSniper" { return (Invoke-KaanPersistenceSniper -DryRun:$isDryRun) }
        "HardeningKitty"    { return (Invoke-KaanHardeningAudit -Baseline "0x6d69636b" -DryRun:$isDryRun) }
        "HardeningKittyCis" { return (Invoke-KaanHardeningAudit -Baseline "CIS" -DryRun:$isDryRun) }
        default             { return (Show-KaanRepoHubInventory) }
    }
}
