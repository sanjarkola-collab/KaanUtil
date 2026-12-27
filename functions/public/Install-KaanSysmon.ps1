function Install-KaanSysmon {
    <#
    .SYNOPSIS
        Sysmon (System Monitor) telemetry izleme servisini secilen kural setiyle (SwiftOnSecurity veya sysmon-modular) kurar veya yapılandırır.
    .DESCRIPTION
        Sistemdeki süreç oluşturma, ağ bağlantıları, sürücü yüklemeleri ve LSASS erişimlerini Event Log (Microsoft-Windows-Sysmon/Operational) altına kaydeder.

        Sysmon64.exe ve kural seti once KaanUtil ile gelen, manifestte SHA-256'si sabitlenmis kopyadan
        (assets\offline) alinir; yoksa indirilir, cevrimdisi kipte indirme denenmez. Istenen kural seti
        bulunamazsa Sysmon kurulmaz. Sysmon64.exe her kaynakta calistirilmadan once Microsoft imzasi
        icin dogrulanir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string]$ConfigPath,
        # CrysisConfig'deki "Sysmon (sysmon-modular / MITRE ATT&CK)" ve
        # "Sysmon (SwiftOnSecurity Dengeli Kural Seti)" dugmeleri bu parametreyi
        # gecirir. Parametre yoksa CmdletBinding cagriyi ISTISNA ile reddeder.
        [ValidateSet("SwiftOnSecurity", "Modular")]
        [string]$RuleSet = "SwiftOnSecurity",
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Sysmon kurulum ve yapılandırması başlatılıyor..."

    $toolsDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "tools" } else { "$env:ProgramData\KaanToolbox\tools" }
    if (-not $isDryRun) {
        # New-Item -Force dizini ProgramData mirasiyla acardi: standart kullanici
        # buraya calistirilabilir dosya birakabilirdi. Miras kesilir.
        Set-KaanSecureDirectory -Path $toolsDir -Component "Sysmon" | Out-Null
    }

    $sysmonExePath = Join-Path $toolsDir "Sysmon64.exe"
    $targetConfigPath = $ConfigPath
    $isOffline = ($null -ne $sync -and $sync.Offline -eq $true)

    # 1. Kural seti. Sira: -ConfigPath > KaanUtil ile gelen, manifestte SHA-256'si sabitlenmis kopya >
    #    yerel depo hub'i > tools\ altindaki kopya > (cevrimiciyse) yayimlanan dosya. Istenen set
    #    bulunamazsa Sysmon KURULMAZ: onceden kural setsiz, varsayilan yapilandirmayla kurulup
    #    "SwiftOnSecurity kurallariyla basariyla kuruldu" deniyordu.
    $ruleSets = @{
        Modular         = @{ Bundled = 'sysmon-modular-sysmonconfig.xml'; Repo = 'olafhartong/sysmon-modular'; File = 'sysmonconfig.xml'
                             Url = 'https://github.com/olafhartong/sysmon-modular/releases/latest/download/sysmonconfig.xml' }
        SwiftOnSecurity = @{ Bundled = 'swiftonsecurity-sysmonconfig-export.xml'; Repo = 'SwiftOnSecurity/sysmon-config'; File = 'sysmonconfig-export.xml'
                             Url = 'https://raw.githubusercontent.com/SwiftOnSecurity/sysmon-config/master/sysmonconfig-export.xml' }
    }
    $ruleSetInfo = $ruleSets[$RuleSet]
    $downloadConfig = $false
    if ([string]::IsNullOrWhiteSpace($targetConfigPath)) {
        $targetConfigPath = Get-KaanAssetPath -RelativePath ("assets\offline\" + $ruleSetInfo.Bundled) -Verify
        if (-not $targetConfigPath) {
            # Sabit "C:\Users\<ad>\..." yolu tasinabilir degildi ve KLASOR ADINA
            # guveniyordu. Hub artik git origin uzerinden cozulur.
            $candidateConfig = Get-KaanRepoHubPath -Repo $ruleSetInfo.Repo -RelativePath $ruleSetInfo.File
            $toolsConfig = Join-Path $toolsDir $ruleSetInfo.File
            if (-not [string]::IsNullOrWhiteSpace($candidateConfig) -and (Test-Path -LiteralPath $candidateConfig -PathType Leaf)) {
                $targetConfigPath = $candidateConfig
            } elseif (Test-Path -LiteralPath $toolsConfig -PathType Leaf) {
                $targetConfigPath = $toolsConfig
            } elseif (-not $isOffline) {
                $targetConfigPath = $toolsConfig
                $downloadConfig = $true
            }
        }
    }
    if ([string]::IsNullOrWhiteSpace($targetConfigPath) -or (-not $downloadConfig -and -not (Test-Path -LiteralPath $targetConfigPath -PathType Leaf))) {
        Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message "$RuleSet kural seti bulunamadi (yerel kopya, depo hub'i ve tools\ yok$(if ($isOffline) { '; cevrimdisi kip' })); Sysmon kural setsiz kurulmadi."
        return $false
    }
    Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Kural seti: $RuleSet ($(if ($downloadConfig) { $ruleSetInfo.Url } else { $targetConfigPath }))"

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "[DryRun] Sysmon64.exe ve $RuleSet yapılandırması uygulanacak: $targetConfigPath"
        return $true
    }

    if ($downloadConfig) {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
            Invoke-WebRequest -Uri $ruleSetInfo.Url -OutFile $targetConfigPath -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
            # Bir hata sayfasi veya yarim dosya kural seti diye verilmez
            $configXml = New-Object System.Xml.XmlDocument
            $configXml.Load($targetConfigPath)
            if ($configXml.DocumentElement.Name -ne 'Sysmon') { throw "Indirilen dosya bir Sysmon yapilandirmasi degil (kok: $($configXml.DocumentElement.Name))." }
        } catch {
            Remove-Item -LiteralPath $targetConfigPath -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message "$RuleSet kural seti indirilemedi: $($_.Exception.Message); Sysmon kural setsiz kurulmadi."
            return $false
        }
    }

    # 2. Sysmon64.exe temin et: tools\ > PATH > KaanUtil ile gelen dogrulanmis Sysmon.zip > indirme
    if (-not (Test-Path -LiteralPath $sysmonExePath)) {
        $existingSysmon = Get-Command "Sysmon64.exe", "Sysmon.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        $bundledSysmon = if ($existingSysmon) { $null } else { Get-KaanAssetPath -RelativePath 'assets\offline\Sysmon.zip' -Verify }
        if ($existingSysmon) {
            $sysmonExePath = $existingSysmon.Source
        } elseif ($bundledSysmon) {
            try {
                Add-Type -AssemblyName System.IO.Compression.FileSystem
                $archive = [IO.Compression.ZipFile]::OpenRead($bundledSysmon)
                try {
                    $exeEntry = $archive.GetEntry('Sysmon64.exe')
                    if ($null -eq $exeEntry) { throw "Sysmon.zip icinde Sysmon64.exe yok." }
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($exeEntry, $sysmonExePath, $true)
                } finally {
                    $archive.Dispose()
                }
                Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Sysmon64.exe KaanUtil ile gelen dogrulanmis arsivden alindi: $bundledSysmon"
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "Sysmon64.exe yerel arsivden cikarilamadi: $($_.Exception.Message)"
                return $false
            }
        } elseif ($isOffline) {
            Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message "Cevrimdisi kip: Sysmon64.exe yerelde yok (assets\offline\Sysmon.zip); indirme denenmedi."
            return $false
        } else {
            Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Sysmon64 Microsoft Live'dan indiriliyor..."
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
                Invoke-WebRequest -Uri "https://live.sysinternals.com/Sysmon64.exe" -OutFile $sysmonExePath -TimeoutSec 30 -ErrorAction Stop
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "Sysmon64 indirilemedi: $($_.Exception.Message)"
                return $false
            }

        }
    }

    # KATMAN 7: bu ikili ROOT haklariyla calistirilip CEKIRDEK SURUCUSU kurar.
    # live.sysinternals.com surekli guncellendigi icin sabit SHA-256 pratik
    # degil; Microsoft imzasi dogrulanir. Dogrulanamazsa kurulum iptal edilir.
    #
    # KRITIK: Bu kontrol ONCEDEN indirme dalinin ICINDEYDI. Dosya zaten varsa
    # (yukaridaki Test-Path) veya PATH'ten Get-Command ile bulunduysa dogrulama
    # TAMAMEN ATLANIYOR ve ikili dogrudan calistiriliyordu. C:\ProgramData
    # mirasla "BUILTIN\Users:(CI)(WD,AD,WEA,WA)" tasidigi icin STANDART bir
    # kullanici tools\ altina kendi Sysmon64.exe'sini birakabilir; yonetici araci
    # calistirdiginda o ikili SYSTEM/cekirdek duzeyinde calisirdi.
    # Artik kontrol KOSULSUZ ve calistirmadan HEMEN ONCE yapilir.
    if (-not (Test-KaanDownloadIntegrity -Path $sysmonExePath -RequireSignature -ExpectedSigner 'Microsoft Corporation' -MinimumBytes 200KB -Component "Sysmon")) {
        Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message "Sysmon64.exe butunluk/imza dogrulamasindan GECEMEDI; kurulum iptal edildi. Yol: $sysmonExePath"
        return $false
    }

    # 3. Sysmon Kur / Güncelle. -i yalniz kurar; Sysmon zaten kuruluysa (ayni ExclusiveGroup'ta
    #    diger kural setine gecis veya yeniden uygulama) -i reddedilir ve kural seti degismezdi.
    #    Kurulu surucunun yapilandirmasini -c gunceller.
    $sysmonVerb = if ((Get-KaanSysmonStatus).Installed) { '-c' } else { '-i' }
    $sysmonConfigArg = if ($targetConfigPath -match '[\s"]') {
        '"{0}"' -f $targetConfigPath.Replace('"', '\"')
    } else {
        $targetConfigPath
    }
    try {
        $p = Start-Process -FilePath $sysmonExePath -ArgumentList @('-accepteula', $sysmonVerb, $sysmonConfigArg) -Wait -NoNewWindow -PassThru
        if ($p.ExitCode -eq 0) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Sysmon" -Message "Sysmon $RuleSet kurallarıyla başarıyla kuruldu/güncellendi!"
            return $true
        }
        Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "Sysmon çıkış kodu: $($p.ExitCode)"
        return $false
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message "Sysmon kurulum hatası: $($_.Exception.Message)"
        return $false
    }
    return $false
}
