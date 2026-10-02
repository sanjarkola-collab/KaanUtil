function Get-KaanRansomwareShieldStatePath {
    Join-Path "$env:ProgramData\KaanToolbox\state" "ransomware-shield.json"
}

# Kalkanin degistirdigi Defender tercihleri ve hedef degerleri.
# Tamsayi karsiliklari: CFA 1=Enabled, NetworkProtection 1=Enabled,
# CloudBlockLevel 2=High, SubmitSamplesConsent 1=SendSafeSamples.
$script:KaanRansomwareShieldTargets = [ordered]@{
    EnableControlledFolderAccess = 1
    EnableNetworkProtection      = 1
    CloudBlockLevel              = 2
    CloudExtendedTimeout         = 50
    SubmitSamplesConsent         = 1
}

function Read-KaanRansomwareShieldState {
    $path = Get-KaanRansomwareShieldStatePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $null }
    try {
        return (Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "RansomShield" -Message "Fidye kalkani geri alma durumu okunamadi: $($_.Exception.Message)"
        return $null
    }
}

function Write-KaanRansomwareShieldState {
    param([Parameter(Mandatory)]$State)

    $path = Get-KaanRansomwareShieldStatePath
    $directory = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -Path $directory -ItemType Directory -Force | Out-Null
    }
    $tempPath = "$path.tmp.$([Guid]::NewGuid().ToString('N'))"
    try {
        [IO.File]::WriteAllText($tempPath, ($State | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($true)))
        Move-Item -LiteralPath $tempPath -Destination $path -Force
    } finally {
        Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
    }
}

function Invoke-KaanRansomwareShield {
    <#
    .SYNOPSIS
        Fidye yazilimlarina (Ransomware) karsi Denetimli Klasor Erisimi (CFA), Ag Korumasi ve Bulut Sandboxing uygular.
    .DESCRIPTION
        1. Controlled Folder Access (CFA): Masaustu, Belgeler, Resimler ve ozel klasorleri yetkisiz sifrelemeye karsi kilitler.
        2. Network Protection: Bilinen zararli C2 ve Phishing alan adlarina giden ag isteklerini surucu katmaninda engeller.
        3. Cloud Extended Timeout (50sn): Sifir gunluk bilinmeyen tehditler icin Microsoft Defender bulut sandbox analizini etkinlestirir.
        4. CloudBlockLevel High ve SubmitSamplesConsent SendSafeSamples.

        Degistirmeden ONCE bes Defender tercihinin ozgun degeri ve CFA izin
        listesine KaanUtil'in ekledigi yollar
        %ProgramData%\KaanToolbox\state\ransomware-shield.json dosyasina yazilir.
        Kullanicinin onceden izin verdigi uygulamalar kayda girmez, geri almada
        silinmez.

        Yazmadan sonra tercihler yeniden okunur. Kurcalama Korumasi (Tamper
        Protection), Grup Ilkesi veya ucuncu parti antivirus Set-MpPreference'i
        hata vermeden geri cevirebilir; hedef degere ulasmayan her ayar ERROR
        olarak raporlanir ve fonksiyon $false doner.

        Geri alma: Undo-KaanRansomwareShield (Guvenlik menusu [19]).
    .PARAMETER Undo
        Fidye kalkani tercihlerini kalkan uygulanmadan onceki degerlerine dondurur.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak islemleri simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        return (Undo-KaanRansomwareShield -DryRun:$isDryRun)
    }

    Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "Fidye Yazilimi (Ransomware) ve Bulut Korumasi uygulaniyor (DryRun=$isDryRun)..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "[DryRun] ControlledFolderAccess=Enabled, NetworkProtection=Enabled, CloudBlockLevel=High yapilandirilacak."
        return $true
    }

    try {
        $preference = Get-MpPreference -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "Defender tercihleri okunamadi; kalkan UYGULANMADI (Defender kapali ya da ucuncu parti antivirus etkin olabilir): $($_.Exception.Message)"
        return $false
    }

    # Ozgun deger yalnizca ILK uygulamada yakalanir: kalkan iki kez uygulanirsa
    # ikinci yakalama kalkanin kendi degerlerini "ozgun" sanardi.
    $state = Read-KaanRansomwareShieldState
    if ($null -eq $state) {
        $original = [ordered]@{}
        foreach ($name in $script:KaanRansomwareShieldTargets.Keys) {
            $original[$name] = if ($null -ne $preference.$name) { [int]$preference.$name } else { $null }
        }
        $state = [pscustomobject]@{ Version = 1; Original = [pscustomobject]$original; AddedApplications = @() }
    }
    $addedApplications = New-Object System.Collections.Generic.List[string]
    foreach ($application in @($state.AddedApplications)) { if ($application) { $addedApplications.Add([string]$application) } }
    $state.AddedApplications = $addedApplications.ToArray()
    try {
        Write-KaanRansomwareShieldState -State $state
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "Geri alma durumu kaydedilemedi; kalkan UYGULANMADI: $($_.Exception.Message)"
        return $false
    }

    # CFA IZIN LISTESI, CFA'YI ACMADAN ONCE KURULUR - SIRA ONEMLIDIR.
    #
    # Controlled Folder Access, Microsoft'un "guvenilir uygulama" listesinde
    # olmayan HER surecin Masaustu / Belgeler / Resimler / Videolar / Muzik /
    # Sik Kullanilanlar klasorlerine yazmasini reddeder. Onceki surum CFA'yi
    # HICBIR izinli uygulama tanimlamadan Enabled yapiyordu; bunun sonucu,
    # kullanicinin bu klasorlerde calisan tum yapay zeka ajanlarinin, IDE'lerinin
    # ve betiklerinin sessizce yazamaz hale gelmesiydi.
    $allowedApplications = New-Object System.Collections.Generic.List[string]
    foreach ($root in (Get-KaanTrustedToolRoots)) {
        try {
            Get-ChildItem -LiteralPath $root -Filter '*.exe' -Recurse -Depth 2 -File -ErrorAction SilentlyContinue |
                ForEach-Object { $allowedApplications.Add($_.FullName) }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "RansomShield" -Message "Izin listesi taranamadi: $root"
        }
    }

    $existingApplications = @($preference.ControlledFolderAccessAllowedApplications)
    $registered = 0
    foreach ($application in ($allowedApplications | Select-Object -Unique)) {
        $alreadyAllowed = $false
        foreach ($existing in @($existingApplications) + @($addedApplications)) {
            if ([string]::Equals([string]$existing, $application, [StringComparison]::OrdinalIgnoreCase)) { $alreadyAllowed = $true; break }
        }
        if ($alreadyAllowed) { continue }
        try {
            Add-MpPreference -ControlledFolderAccessAllowedApplications $application -ErrorAction Stop
            $addedApplications.Add($application)
            $registered++
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "RansomShield" -Message "CFA izin listesine eklenemedi: $application"
        }
    }
    $state.AddedApplications = $addedApplications.ToArray()
    try {
        Write-KaanRansomwareShieldState -State $state
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "RansomShield" -Message "Eklenen izinli uygulamalar geri alma kaydina yazilamadi: $($_.Exception.Message)"
    }
    Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "Denetimli Klasor Erisimi izin listesine $registered mesru arac eklendi (yapay zeka ajanlari, IDE'ler, gelistirme araclari)."

    foreach ($name in $script:KaanRansomwareShieldTargets.Keys) {
        $parameters = @{ $name = $script:KaanRansomwareShieldTargets[$name]; ErrorAction = 'Stop' }
        try {
            Set-MpPreference @parameters
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "RansomShield" -Message "$name yazilamadi: $($_.Exception.Message)"
        }
    }

    # Yazma hatasiz donse bile deger tutmamis olabilir; sonucu yeniden okuyarak dogrula.
    $notApplied = New-Object System.Collections.Generic.List[string]
    try {
        $after = Get-MpPreference -ErrorAction Stop
        foreach ($name in $script:KaanRansomwareShieldTargets.Keys) {
            if ($null -eq $after.$name -or [int]$after.$name -ne $script:KaanRansomwareShieldTargets[$name]) { $notApplied.Add($name) }
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "Defender tercihleri dogrulama icin okunamadi: $($_.Exception.Message)"
        return $false
    }

    if ($notApplied.Count -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "Fidye kalkani EKSIK uygulandi; hedef degere ulasmayan ayarlar: $($notApplied -join ', '). Kurcalama Korumasi, Grup Ilkesi veya ucuncu parti antivirus bu ayarlari engelliyor olabilir."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "RansomShield" -Message "Ransomware Kalkani aktif! (Denetimli Klasor Erisimi, Ag Korumasi ve 50sn Bulut Analizi DEVREDE)"
    return $true
}

function Undo-KaanRansomwareShield {
    <#
    .SYNOPSIS
        Ransomware kalkan tercihlerini kalkan uygulanmadan onceki degerlerine dondurur.
    .DESCRIPTION
        Invoke-KaanRansomwareShield'in kaydettigi ozgun degerleri geri yazar ve
        CFA izin listesine yalnizca KaanUtil'in ekledigi yollari kaldirir.
        Kalkandan once zaten acik olan Denetimli Klasor Erisimi veya Ag Korumasi
        acik kalir.

        Kayit yoksa (kalkan bu surumden once uygulandiysa ya da hic
        uygulanmadiysa) hicbir Defender ayarina dokunulmaz ve $false doner:
        ozgun durumu bilinmeyen bir guvenlik ozelligini kapatmak koruma kaybidir.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak islemleri simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "Ransomware koruma ayarlari onceki durumuna donduruluyor..."

    $state = Read-KaanRansomwareShieldState
    if ($null -eq $state) {
        Write-KaanUiLog -Level "WARN" -Component "RansomShield" -Message "Fidye kalkani icin onceki durum kaydi yok; Defender ayarlarina dokunulmadi. Kalkan eski bir surumle uygulandiysa ayarlari Windows Guvenligi > Virus ve tehdit korumasi ekranindan kapatin."
        return $false
    }

    $failed = 0
    foreach ($name in $script:KaanRansomwareShieldTargets.Keys) {
        $original = $state.Original.$name
        if ($null -eq $original) { continue }
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "[DryRun] $name onceki degerine ($original) dondurulecek."
            continue
        }
        $parameters = @{ $name = [int]$original; ErrorAction = 'Stop' }
        try {
            Set-MpPreference @parameters
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "$name geri alinamadi: $($_.Exception.Message)"
        }
    }

    foreach ($application in @($state.AddedApplications)) {
        if (-not $application) { continue }
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "[DryRun] CFA izin listesinden kaldirilacak: $application"
            continue
        }
        try {
            Remove-MpPreference -ControlledFolderAccessAllowedApplications $application -ErrorAction Stop
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "CFA izin listesinden kaldirilamadi ($application): $($_.Exception.Message)"
        }
    }

    if ($isDryRun) { return $true }

    if ($failed -gt 0) {
        # Kayit silinmez: kullanici geri almayi yeniden deneyebilir.
        Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "Fidye kalkani EKSIK geri alindi: $failed islem basarisiz. Geri alma kaydi korundu."
        return $false
    }

    Remove-Item -LiteralPath (Get-KaanRansomwareShieldStatePath) -Force -ErrorAction SilentlyContinue
    Write-KaanUiLog -Level "SUCCESS" -Component "RansomShield" -Message "Ransomware ayarlari kalkan oncesi degerlerine donduruldu."
    return $true
}
