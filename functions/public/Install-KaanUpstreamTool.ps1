function ConvertTo-KaanUpstreamManifest {
    <#
    .SYNOPSIS
        Bir applications.json girdisini calistirilabilir upstream bildirimine cevirir.
    .DESCRIPTION
        Ayri bir fonksiyondur cunku iki farkli giris noktasi ayni bildirimi uretmek
        zorundadir: anahtardan cozen Get-KaanUpstreamManifest (CLI/tekil kurulum) ve
        Kur sekmesinin secili paket NESNELERINI dogrudan tasiyan kurulum hatti.
    .OUTPUTS
        [pscustomobject] veya girdide upstream yoksa $null.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][AllowNull()][object]$Entry,
        [AllowNull()][string]$PackageId
    )

    if ($null -eq $Entry -or $null -eq $Entry.upstream) { return $null }

    $upstream = $Entry.upstream
    if ([string]::IsNullOrWhiteSpace([string]$upstream.url) -and [string]::IsNullOrWhiteSpace([string]$upstream.repo)) {
        Write-KaanUiLog -Level "WARN" -Component "Upstream" -Message "$PackageId icin upstream bildiriminde ne url ne repo var; yok sayildi."
        return $null
    }

    $minimumBytes = 512
    if ($null -ne $upstream.minimumBytes) { $minimumBytes = [int]$upstream.minimumBytes }

    $displayName = if ([string]::IsNullOrWhiteSpace([string]$Entry.content)) { $PackageId } else { [string]$Entry.content }

    return [pscustomobject]@{
        PackageId    = $PackageId
        DisplayName  = $displayName
        Type         = if ([string]::IsNullOrWhiteSpace([string]$upstream.type)) { 'ps-script' } else { [string]$upstream.type }
        Url          = [string]$upstream.url
        Repo         = [string]$upstream.repo
        LocalPath    = [string]$upstream.localPath
        Arguments    = [string]$upstream.arguments
        Sha256       = [string]$upstream.sha256
        MinimumBytes = $minimumBytes
    }
}

function Get-KaanUpstreamManifest {
    <#
    .SYNOPSIS
        applications.json icindeki bir paketin "upstream" bildirimini cozer.
    .DESCRIPTION
        Upstream bildirimi olan paketler SABIT bir .exe indirmez. Her kurulumda
        kaynak deponun GUNCEL dosyasi cekilir; boylece orijinal gelistirici
        GitHub'da bir duzeltme yayinladiginda KaanUtil kullanicisi bir sonraki
        kurulumda otomatik olarak o surumu alir.

        Beklenen sema:
            "upstream": {
                "type":       "ps-script" | "cmd-script",
                "url":        "https://raw.githubusercontent.com/<owner>/<repo>/<dal>/<dosya>",
                "repo":       "owner/repo",        // cevrimdisi yerel depo yedegi
                "localPath":  "Install.ps1",       // depo icindeki dosya
                "arguments":  "-Silent",           // istege bagli
                "sha256":     null,                // dinamik surum: sabitlenmez
                "minimumBytes": 512
            }

        ---------------------------------------------------------------------
        KAYITLI KARAR - SHA-256 PINLEMESI BILINCLI OLARAK YAPILMAMAKTADIR
        ---------------------------------------------------------------------
        Denetimde "upstream betikleri sabit sha256 olmadan degisken master/main
        dalindan cekilip yonetici olarak calistiriliyor" bulgusu acildi ve iki
        bagimsiz denetciden yalnizca biri bunu kusur saydi (1/2 oy).

        Proje sahibi 01.09.2026'da PINLEMEME yonunde karar verdi: amac, orijinal
        gelistirici bir guvenlik duzeltmesi yayinladiginda kullanicinin bir
        sonraki kurulumda otomatik olarak GUNCEL surumu almasidir. Hash
        sabitlemek bu ozelligin kendisini iptal eder.

        Bu kabul edilmis bir risktir, gozden kacan bir eksik DEGILDIR. Yururlukte
        kalan koruma katmanlari:
          1. Test-KaanUpstreamUrl  - yalniz HTTPS + bilinen GitHub alan adlari
             (yapilandirmaya sizan rastgele bir adres calistirilamaz).
          2. Test-KaanDownloadIntegrity - minimum boyut esigi ve hesaplanan
             SHA-256'nin GUNLUGE yazilmasi (denetim izi).
          3. Kullanici bu adimda ucuncu taraf araci kurmayi bilerek secer.

        Fikir degisirse: applications.json'daki upstream url'lerini surum
        etiketine/commit SHA'sina sabitleyip "sha256" alanini doldurmak yeterlidir;
        motor pinlenmis hash'i zaten dogrular.
    .OUTPUTS
        [pscustomobject] veya bildirim yoksa $null.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$PackageId)

    if ($null -eq $sync -or $null -eq $sync.configs) { return $null }

    $cleanId = ($PackageId -replace '^(?i)WPFInstall', '').Trim()
    $entry = $null

    $catalog = $sync.configs.applicationsHashtable
    if ($catalog -is [System.Collections.IDictionary]) {
        foreach ($candidate in @("WPFInstall$cleanId", $cleanId)) {
            if ($catalog.Contains($candidate)) { $entry = $catalog[$candidate]; break }
        }
    }
    if ($null -eq $entry -and $null -ne $sync.configs.applications) {
        foreach ($candidate in @("WPFInstall$cleanId", $cleanId)) {
            $property = $sync.configs.applications.PSObject.Properties[$candidate]
            if ($property) { $entry = $property.Value; break }
        }
    }

    return ConvertTo-KaanUpstreamManifest -Entry $entry -PackageId $cleanId
}

function Test-KaanUpstreamUrl {
    <#
    .SYNOPSIS
        Bir upstream adresinin indirilmeye uygun olup olmadigini denetler.
    .DESCRIPTION
        Uzaktan betik calistirmak KaanUtil'in en riskli islemidir. Iki katman:
          1. Yalniz HTTPS.
          2. Yalniz bilinen kaynak kodu barindirma alan adlari. Boylece bir
             yapilandirma dosyasina sizan rastgele bir adres calistirilamaz.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param([Parameter(Mandatory)][AllowEmptyString()][string]$Url)

    $allowedHosts = @(
        'raw.githubusercontent.com',
        'github.com',
        'objects.githubusercontent.com',
        'codeload.github.com',
        'gist.githubusercontent.com'
    )

    $uri = $null
    if (-not [Uri]::TryCreate($Url, [UriKind]::Absolute, [ref]$uri)) {
        Write-KaanUiLog -Level "ERROR" -Component "Upstream" -Message "Gecersiz upstream adresi: $Url"
        return $false
    }
    if ($uri.Scheme -ne 'https') {
        Write-KaanUiLog -Level "ERROR" -Component "Upstream" -Message "Upstream adresi HTTPS degil, reddedildi: $Url"
        return $false
    }
    if ($uri.Host -notin $allowedHosts) {
        Write-KaanUiLog -Level "ERROR" -Component "Upstream" -Message "Upstream alan adi izinli listede yok ($($uri.Host)); calistirilmadi."
        return $false
    }
    return $true
}

function Install-KaanUpstreamTool {
    <#
    .SYNOPSIS
        Kaynak deposundan GUNCEL kurulum betigini cekip calistirir (dinamik surum).
    .DESCRIPTION
        Statik .exe gomme yerine, orijinal gelistiricinin deposundaki betik her
        seferinde yeniden indirilir. Boylece upstream'deki duzeltmeler KaanUtil'e
        elle surum guncellemesi yapmadan ulasir.

        Cevrimdisi veya erisim engelli durumda, yerel depo hub'indaki
        (kaanrepobesle) klon yedek olarak kullanilir.

        GUVENLIK: adres HTTPS ve izinli alan adi olmak zorundadir; indirilen dosya
        boyut kontrolunden gecer ve bildirimde sha256 verilmisse dogrulanir.
        Calistirilan tam yol ve SHA-256 ozeti gunluge yazilir - denetim izi kalir.
    .OUTPUTS
        [bool] Basari durumu.
    #>
    [CmdletBinding(DefaultParameterSetName = 'ById')]
    param(
        [Parameter(Mandatory, Position = 0, ParameterSetName = 'ById')]
        [string]$PackageId,

        # Kur sekmesi secili paketleri NESNE olarak tasir (anahtar bilgisi kaybolur);
        # bu parametre ayni motoru anahtara ihtiyac duymadan calistirir.
        [Parameter(Mandatory, ParameterSetName = 'ByEntry')]
        [object]$Entry,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $manifest = if ($PSCmdlet.ParameterSetName -eq 'ByEntry') {
        ConvertTo-KaanUpstreamManifest -Entry $Entry -PackageId ([string]$Entry.content)
    } else {
        Get-KaanUpstreamManifest -PackageId $PackageId
    }

    if ($null -eq $manifest) {
        $label = if ($PSCmdlet.ParameterSetName -eq 'ByEntry') { [string]$Entry.content } else { $PackageId }
        Write-KaanUiLog -Level "ERROR" -Component "Upstream" -Message "Upstream bildirimi bulunamadi: $label"
        return $false
    }

    if ($isDryRun) {
        $source = if (-not [string]::IsNullOrWhiteSpace($manifest.Url)) { $manifest.Url } else { "yerel depo: $($manifest.Repo)" }
        Write-KaanUiLog -Level "INFO" -Component "Upstream" -Message "[DryRun] $($manifest.DisplayName) icin guncel betik cekilecek ve calistirilacak: $source"
        return $true
    }

    $extension = if ($manifest.Type -eq 'cmd-script') { '.cmd' } else { '.ps1' }
    # PackageId gorunen ad da olabilir ("Win11Debloat (Guncel)"); dosya adinda
    # gecersiz karakter birakmamak icin sadelestirilir.
    $safeId = ([string]$manifest.PackageId -creplace '[^A-Za-z0-9]', '')
    if ([string]::IsNullOrWhiteSpace($safeId)) { $safeId = 'Tool' }
    if ($safeId.Length -gt 24) { $safeId = $safeId.Substring(0, 24) }
    # Checked and then run elevated: in %TEMP% the user's non-elevated processes could replace it
    # between the integrity check and the start; only SYSTEM and Administrators write here
    $stagingDirectory = Get-KaanSecureStagingDirectory -Name 'staging' -Component "Upstream"
    if ([string]::IsNullOrWhiteSpace($stagingDirectory)) {
        Write-KaanUiLog -Level "ERROR" -Component "Upstream" -Message "$($manifest.DisplayName) indirilmedi: guvenli calisma dizini hazirlanamadi."
        return $false
    }
    $tempPath = Join-Path $stagingDirectory ("KaanUpstream_{0}_{1}{2}" -f $safeId, [Guid]::NewGuid().ToString('N').Substring(0, 8), $extension)
    $scriptPath = $null
    $usedLocalFallback = $false

    # ---- 1. Guncel surumu upstream'den cek ----
    if (-not [string]::IsNullOrWhiteSpace($manifest.Url) -and (Test-KaanUpstreamUrl -Url $manifest.Url)) {
        try {
            Write-KaanUiLog -Level "INFO" -Component "Upstream" -Message "$($manifest.DisplayName) guncel surumu indiriliyor: $($manifest.Url)"
            $response = Invoke-WebRequest -Uri $manifest.Url -UseBasicParsing -TimeoutSec 45 -ErrorAction Stop
            $finalUri = $null
            if ($null -ne $response.PSObject.Properties['BaseResponse'] -and $null -ne $response.BaseResponse) {
                if ($null -ne $response.BaseResponse.PSObject.Properties['ResponseUri'] -and $null -ne $response.BaseResponse.ResponseUri) {
                    $finalUri = [string]$response.BaseResponse.ResponseUri.AbsoluteUri
                } elseif ($null -ne $response.BaseResponse.PSObject.Properties['RequestMessage'] -and $null -ne $response.BaseResponse.RequestMessage -and $null -ne $response.BaseResponse.RequestMessage.RequestUri) {
                    $finalUri = [string]$response.BaseResponse.RequestMessage.RequestUri.AbsoluteUri
                }
            }
            if (-not [string]::IsNullOrWhiteSpace($finalUri) -and -not (Test-KaanUpstreamUrl -Url $finalUri)) {
                throw "Yonlendirilen upstream adresi izinli listede degil: $finalUri"
            }
            $content = [string]$response.Content
            if (-not [string]::IsNullOrWhiteSpace($content)) {
                $encoding = if ($manifest.Type -eq 'cmd-script') { New-Object System.Text.UTF8Encoding($false) } else { New-Object System.Text.UTF8Encoding($true) }
                [IO.File]::WriteAllText($tempPath, $content, $encoding)
                $scriptPath = $tempPath
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "Upstream" -Message "$($manifest.DisplayName) cevrimici indirilemedi, yerel depo denenecek: $($_.Exception.Message)"
        }
    }

    # ---- 2. Cevrimdisi yerel depo yedegi ----
    if ($null -eq $scriptPath -and -not [string]::IsNullOrWhiteSpace($manifest.Repo)) {
        $localCandidate = Get-KaanRepoHubPath -Repo $manifest.Repo -RelativePath $manifest.LocalPath
        if ($localCandidate -and (Test-Path -LiteralPath $localCandidate -PathType Leaf)) {
            Write-KaanUiLog -Level "INFO" -Component "Upstream" -Message "$($manifest.DisplayName) yerel depo klonundan calistirilacak: $localCandidate"
            $scriptPath = $localCandidate
            $usedLocalFallback = $true
        }
    }

    if ($null -eq $scriptPath) {
        Write-KaanUiLog -Level "ERROR" -Component "Upstream" -Message "$($manifest.DisplayName) icin ne cevrimici ne yerel kaynak bulunabildi."
        return $false
    }

    try {
        # ---- 3. Butunluk ----
        $integrityOk = Test-KaanDownloadIntegrity -Path $scriptPath -ExpectedSha256 $manifest.Sha256 -MinimumBytes $manifest.MinimumBytes -Component "Upstream"
        if (-not $integrityOk) {
            Write-KaanUiLog -Level "ERROR" -Component "Upstream" -Message "$($manifest.DisplayName) butunluk dogrulamasini gecemedi; calistirilmadi."
            return $false
        }

        # ---- 4. Calistir ----
        $proc = $null
        try {
            if ($manifest.Type -eq 'cmd-script') {
                $argumentLine = "/c `"$scriptPath`""
                if (-not [string]::IsNullOrWhiteSpace($manifest.Arguments)) {
                    $safeArgs = [string]$manifest.Arguments
                    if ($safeArgs -match '[&|<>^`$\r\n]') { throw "Guvenlik geregi cmd argumanlarinda kabuk meta karakterine izin verilmez." }
                    $argumentLine += " " + $safeArgs
                }
                $proc = Start-Process -FilePath "cmd.exe" -ArgumentList $argumentLine -Wait -PassThru -NoNewWindow
            } else {
                $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
                $argumentLine = "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`""
                if (-not [string]::IsNullOrWhiteSpace($manifest.Arguments)) {
                    $safeArgs = [string]$manifest.Arguments
                    if ($safeArgs -match '[\r\n]') { throw "Guvenlik geregi argumanlarda satir sonuna izin verilmez." }
                    $argumentLine += " " + $safeArgs
                }
                $proc = Start-Process -FilePath $psExe -ArgumentList $argumentLine -Wait -PassThru -NoNewWindow
            }
            $exitCode = if ($null -eq $proc) { -1 } else { [int]$proc.ExitCode }
        } finally {
            if ($proc -is [System.IDisposable]) { $proc.Dispose() }
        }
        if ($exitCode -eq 0 -or $exitCode -eq 3010) {
            $sourceLabel = if ($usedLocalFallback) { "yerel depo klonu" } else { "guncel upstream surumu" }
            Write-KaanUiLog -Level "SUCCESS" -Component "Upstream" -Message "$($manifest.DisplayName) tamamlandi ($sourceLabel)."
            return $true
        }

        Write-KaanUiLog -Level "ERROR" -Component "Upstream" -Message "$($manifest.DisplayName) basarisiz sonlandi (ExitCode: $exitCode)."
        return $false
    } finally {
        # Yerel depo klonu SILINMEZ; yalniz gecici indirme temizlenir.
        if (-not $usedLocalFallback -and (Test-Path -LiteralPath $tempPath -PathType Leaf)) {
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    }
}
