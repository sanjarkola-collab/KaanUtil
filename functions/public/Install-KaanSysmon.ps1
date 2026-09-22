function Install-KaanSysmon {
    <#
    .SYNOPSIS
        SwiftOnSecurity kurallarıyla Sysmon (System Monitor) telemetry izleme servisini kurar veya yapılandırır.
    .DESCRIPTION
        Sistemdeki süreç oluşturma, ağ bağlantıları, sürücü yüklemeleri ve LSASS erişimlerini Event Log (Microsoft-Windows-Sysmon/Operational) altına kaydeder.
    #>
    [CmdletBinding()]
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

    # 1. Config dosyası bul / kopyala
    if ([string]::IsNullOrWhiteSpace($targetConfigPath)) {
        # Sabit "C:\Users\<ad>\..." yolu tasinabilir degildi ve KLASOR ADINA
        # guveniyordu. Hub artik git origin uzerinden cozulur.
        $ruleSetRepo = if ($RuleSet -eq "Modular") { "olafhartong/sysmon-modular" } else { "SwiftOnSecurity/sysmon-config" }
        $ruleSetFile = if ($RuleSet -eq "Modular") { "sysmonconfig.xml" } else { "sysmonconfig-export.xml" }

        $candidateConfig = Get-KaanRepoHubPath -Repo $ruleSetRepo -RelativePath $ruleSetFile
        if (-not [string]::IsNullOrWhiteSpace($candidateConfig) -and (Test-Path -LiteralPath $candidateConfig)) {
            $targetConfigPath = $candidateConfig
        } else {
            # Modular kural seti yerel hub'da yoksa dengeli SwiftOnSecurity setine
            # sessizce DUSMEYIZ; kullanici hangi setin kuruldugunu bilmelidir.
            if ($RuleSet -eq "Modular") {
                Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "sysmon-modular kural seti yerel depo hub'inda bulunamadi; SwiftOnSecurity dengeli seti kullanilacak."
            }
            $localConfig = Join-Path $toolsDir "sysmonconfig-export.xml"
            $targetConfigPath = $localConfig
        }
    }
    Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Kural seti: $RuleSet"

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "[DryRun] Sysmon64.exe ve SwiftOnSecurity yapılandırması uygulanacak: $targetConfigPath"
        return $true
    }

    # 2. Sysmon64.exe temin et
    if (-not (Test-Path -LiteralPath $sysmonExePath)) {
        $existingSysmon = Get-Command "Sysmon64.exe", "Sysmon.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($existingSysmon) {
            $sysmonExePath = $existingSysmon.Source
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
    if (-not (Test-KaanDownloadIntegrity -Path $sysmonExePath -RequireSignature -ExpectedSigner 'Microsoft' -MinimumBytes 200KB -Component "Sysmon")) {
        Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message "Sysmon64.exe butunluk/imza dogrulamasindan GECEMEDI; kurulum iptal edildi. Yol: $sysmonExePath"
        return $false
    }

    # 3. Sysmon Kur / Güncelle
    try {
        if (Test-Path -LiteralPath $targetConfigPath) {
            $p = Start-Process -FilePath $sysmonExePath -ArgumentList "-accepteula -i `"$targetConfigPath`"" -Wait -NoNewWindow -PassThru
            if ($p.ExitCode -eq 0) {
                Write-KaanUiLog -Level "SUCCESS" -Component "Sysmon" -Message "Sysmon SwiftOnSecurity kurallarıyla başarıyla kuruldu/güncellendi!"
                return $true
            } else {
                Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "Sysmon çıkış kodu: $($p.ExitCode)"
                return $false
            }
        } else {
            $p = Start-Process -FilePath $sysmonExePath -ArgumentList "-accepteula -i" -Wait -NoNewWindow -PassThru
            if ($p.ExitCode -eq 0) {
                Write-KaanUiLog -Level "SUCCESS" -Component "Sysmon" -Message "Sysmon varsayılan yapılandırmayla başarıyla kuruldu."
                return $true
            }
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message "Sysmon kurulum hatası: $($_.Exception.Message)"
        return $false
    }
    return $false
}
