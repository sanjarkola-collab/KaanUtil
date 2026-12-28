function Invoke-KaanStealerSentryV2 {
    <#
    .SYNOPSIS
        Gelismis InfoStealer/Persistence tespit motorunu calistirir (Stealer Sentry V2).
    .DESCRIPTION
        Mevcut Invoke-KaanStealerSentry'nin OTESINDE bes yeni tespit katmani saglar:

        1. Sahte Tarayici Eklenti Tarayicisi
           Chrome, Edge ve Brave eklentilerini tarar; asiri genis izinleri,
           dogrulanmamis kaynaklari ve hassas URL hedeflerini tespit eder.

        2. Obfuskeli Autorun Tespiti (Gelistirilmis)
           HKCU ve HKLM Run/RunOnce anahtarlarini tarar; encoded komutlar,
           LOLBIN istismari ve pipeline injection kaliplarini tespit eder.

        3. Supheli Zamanlanmis Gorev Avcisi
           Gecici dizinlerden calisan, PowerShell obfuskasyonu kullanan veya
           bilinmeyen yayincilara ait zamanlanmis gorevleri tespit eder.

        4. DLL Sideloading Kanarya Tespiti
           %TEMP% ve Downloads dizinlerinde bilinen sideloading hedefi DLL'leri,
           imzasiz DLL'leri ve son 7 gunde olusturulmus supheli DLL'leri tespit eder.

        5. WMI Olay Aboneligi Kaliciligi (T1546.003)
           root\subscription'daki filtre / tuketici / baglama uclulerini cozer; kod calistiran
           tuketiciler (CommandLine, ActiveScript) kritiktir. Windows'un kendi SCM aboneligi sayilmaz.
           Yonetici gerektirir (Get-KaanWmiPersistence).
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yalnizca tarama ve raporlama yapar.
    .EXAMPLE
        Invoke-KaanStealerSentryV2
        # Tum tespit motorlarini calistirir ve rapor dondurur.
    .EXAMPLE
        Invoke-KaanStealerSentryV2 -DryRun -Verbose
        # Degisiklik yapmadan verbose ciktiyla tarama yapar.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    # ===== ORTAK YARDIMCI FONKSIYONLAR =====

    # Risk seviyesine gore renkli cikti veren dahili yardimci
    function Write-KaanSentryFinding {
        param(
            [string]$Category,
            [string]$Message,
            [ValidateSet('Critical','Suspicious','Info','Clean')]
            [string]$Risk = 'Suspicious'
        )
        $colorMap = @{
            'Critical'   = 'Red'
            'Suspicious' = 'Yellow'
            'Info'       = 'Cyan'
            'Clean'      = 'Green'
        }
        $prefix = switch ($Risk) {
            'Critical'   { '[KRITIK]' }
            'Suspicious' { '[SUPHELI]' }
            'Info'       { '[BILGI]' }
            'Clean'      { '[TEMIZ]' }
        }
        $logLevel = switch ($Risk) {
            'Critical'   { 'ERROR' }
            'Suspicious' { 'WARN' }
            default      { 'INFO' }
        }
        Write-Host "  $prefix [$Category] $Message" -ForegroundColor $colorMap[$Risk]
        Write-KaanUiLog -Level $logLevel -Component "StealerSentryV2" -Message "$prefix [$Category] $Message"
    }

    # ===== RAPOR NESNESI =====
    $report = [PSCustomObject]@{
        ScanTime               = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
        DryRun                 = $isDryRun
        SuspiciousExtensions   = [System.Collections.Generic.List[PSObject]]::new()
        ObfuscatedAutoruns     = [System.Collections.Generic.List[PSObject]]::new()
        SuspiciousScheduledTasks = [System.Collections.Generic.List[PSObject]]::new()
        SideloadingCandidates  = [System.Collections.Generic.List[PSObject]]::new()
        WmiPersistence         = [System.Collections.Generic.List[PSObject]]::new()
        Summary                = $null
    }

    Write-KaanUiLog -Level "INFO" -Component "StealerSentryV2" -Message "=== KAANUTIL STEALER SENTRY V2 - GELISMIS TEHDIT TESPIT MOTORU ==="
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "StealerSentryV2" -Message "[DryRun] Yalnizca tarama modu aktif, sistem degisikligi yapilmayacak."
    }

    # =========================================================================
    # 1. SAHTE / SUPHELI TARAYICI EKLENTI TARAYICISI
    # =========================================================================
    Write-KaanUiLog -Level "INFO" -Component "StealerSentryV2" -Message "[1/5] Tarayici eklentileri taranıyor (Chrome, Edge, Brave)..."

    $browserUserDataPaths = [ordered]@{
        'Chrome' = Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data'
        'Edge'   = Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data'
        'Brave'  = Join-Path $env:LOCALAPPDATA 'BraveSoftware\Brave-Browser\User Data'
    }

    # Hassas URL kaliplari: bankacilik, kripto borsalari, cuzdan siteleri
    $sensitiveUrlPatterns = @(
        '*.bank.*', '*banking*', '*chase.com*', '*wellsfargo*', '*paypal.com*',
        '*binance.com*', '*coinbase.com*', '*kraken.com*', '*bybit.com*',
        '*kucoin.com*', '*gate.io*', '*okx.com*', '*crypto.com*',
        '*metamask.io*', '*phantom.app*', '*trezor.io*', '*ledger.com*',
        '*blockchain.com*', '*etherscan.io*', '*myetherwallet.com*',
        '*garanti*', '*akbank*', '*isbank*', '*yapikredi*', '*ziraat*',
        '*halkbank*', '*vakifbank*', '*enpara*', '*papara*'
    )

    foreach ($browserName in $browserUserDataPaths.Keys) {
        $userDataRoot = $browserUserDataPaths[$browserName]
        if (-not (Test-Path -LiteralPath $userDataRoot -PathType Container)) {
            Write-Verbose "$browserName kullanici veri dizini bulunamadi: $userDataRoot"
            continue
        }

        $profileDirs = @(Get-ChildItem -LiteralPath $userDataRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { [string]::Equals($_.Name, 'Default', [StringComparison]::OrdinalIgnoreCase) -or [regex]::IsMatch($_.Name, '^Profile \d+$', [Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [Text.RegularExpressions.RegexOptions]::CultureInvariant) } |
            Sort-Object Name)
        if ($profileDirs.Count -eq 0) { continue }

        foreach ($profileDir in $profileDirs) {
            $extRoot = Join-Path $profileDir.FullName 'Extensions'
            if (-not (Test-Path -LiteralPath $extRoot -PathType Container)) { continue }

            $extDirs = @(Get-ChildItem -LiteralPath $extRoot -Directory -ErrorAction SilentlyContinue)
            foreach ($extDir in $extDirs) {
                # Her eklenti ID klasoru altinda surum klasorleri var; sayisal [version] siralamasiyla en son surumu al
                $versionDirs = @(Get-ChildItem -LiteralPath $extDir.FullName -Directory -ErrorAction SilentlyContinue |
                    Sort-Object -Descending -Property @(
                        @{ Expression = {
                            $vText = ($_.Name -replace '_.*$', '').Trim()
                            $parsed = $null
                            if ([version]::TryParse($vText, [ref]$parsed)) { $parsed } else { [version]'0.0.0.0' }
                        } },
                        @{ Expression = { $_.Name } }
                    ))
                if (-not $versionDirs -or $versionDirs.Count -eq 0) { continue }

                $latestVersionDir = $versionDirs[0]
            $manifestPath = Join-Path $latestVersionDir.FullName 'manifest.json'
            if (-not (Test-Path -LiteralPath $manifestPath)) { continue }

            try {
                $manifestRaw = Get-Content -LiteralPath $manifestPath -Raw -ErrorAction Stop
                $manifest = $manifestRaw | ConvertFrom-Json -ErrorAction Stop
            } catch {
                Write-Verbose "Manifest okunamadi: $manifestPath - $($_.Exception.Message)"
                continue
            }

            $extName = if ($manifest.name) { $manifest.name } else { '<isimsiz>' }
            $extId = $extDir.Name
            $risks = [System.Collections.Generic.List[string]]::new()
            $riskLevel = 'Clean'

            # --- Izin kontrolu: all_urls veya <all_urls> ---
            $allPerms = @()
            if ($manifest.permissions) {
                $allPerms += @($manifest.permissions)
            }
            if ($manifest.optional_permissions) {
                $allPerms += @($manifest.optional_permissions)
            }
            # Manifest V3: host_permissions
            if ($manifest.host_permissions) {
                $allPerms += @($manifest.host_permissions)
            }

            $hasAllUrls = $false
            foreach ($perm in $allPerms) {
                if ($perm -is [string] -and ($perm -eq '<all_urls>' -or $perm -eq 'all_urls' -or $perm -eq '*://*/*')) {
                    $hasAllUrls = $true
                    break
                }
            }
            if ($hasAllUrls) {
                $risks.Add('Tum URL erisim izni (all_urls)')
                $riskLevel = 'Suspicious'
            }

            # --- Resmi magaza dogrulamasi ---
            $metadataPath = Join-Path $latestVersionDir.FullName '_metadata'
            $verifiedPath = Join-Path $metadataPath 'verified_contents.json'
            $isVerified = (Test-Path -LiteralPath $metadataPath) -and (Test-Path -LiteralPath $verifiedPath)
            if (-not $isVerified) {
                $risks.Add('Resmi web store dogrulamasi yok (_metadata/verified_contents.json eksik)')
                # Dogrulanmamis + all_urls -> Kritik
                if ($hasAllUrls) {
                    $riskLevel = 'Critical'
                } else {
                    if ($riskLevel -ne 'Critical') { $riskLevel = 'Suspicious' }
                }
            }

            # --- content_scripts hassas URL hedefleme kontrolu ---
            if ($manifest.content_scripts) {
                foreach ($cs in $manifest.content_scripts) {
                    if ($cs.matches) {
                        foreach ($matchPattern in $cs.matches) {
                            # Kaliplar kucuk harf; desen de degismez kulturle kucultulur. tr-TR
                            # kabukta (stealer-tara-v2) '*.ISBANK.*' -like '*isbank*' False donerdi.
                            $matchPatternLower = ([string]$matchPattern).ToLowerInvariant()
                            foreach ($sensitive in $sensitiveUrlPatterns) {
                                if ($matchPatternLower -like $sensitive) {
                                    $risks.Add("Hassas URL hedefliyor: $matchPattern")
                                    $riskLevel = 'Critical'
                                    break
                                }
                            }
                        }
                    }
                }
            }

            if ($risks.Count -gt 0) {
                $finding = [PSCustomObject]@{
                    Browser     = $browserName
                    ExtensionId = $extId
                    Name        = $extName
                    Version     = if ($manifest.version) { $manifest.version } else { 'N/A' }
                    Permissions = ($allPerms | Where-Object { $_ -is [string] }) -join ', '
                    Verified    = $isVerified
                    Risks       = ($risks -join '; ')
                    RiskLevel   = $riskLevel
                }
                $report.SuspiciousExtensions.Add($finding)
                Write-KaanSentryFinding -Category "Eklenti/$browserName/$($profileDir.Name)" -Message "$extName (ID: $extId) -> $($risks -join ' | ')" -Risk $riskLevel
            }
        }
        }
    }

    if ($report.SuspiciousExtensions.Count -eq 0) {
        Write-KaanSentryFinding -Category 'Eklenti' -Message 'Supheli tarayici eklentisi tespit edilmedi.' -Risk 'Clean'
    }

    # =========================================================================
    # 2. OBFUSKELI AUTORUN TESPITI (GELISTIRILMIS)
    # =========================================================================
    Write-KaanUiLog -Level "INFO" -Component "StealerSentryV2" -Message "[2/5] Kayit defteri autorun girdileri supheli kaliplar icin taraniyor..."

    $autorunKeys = @(
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce'
    )

    # Supheli kalip tanimlari: her kalip bir regex ve risk seviyesi icerir
    $suspiciousPatterns = @(
        @{ Pattern = '(?i)-enc\b';                          Label = 'Encoded komut (-enc)';                  Risk = 'Critical' },
        @{ Pattern = '(?i)-encodedCommand\b';               Label = 'EncodedCommand parametresi';            Risk = 'Critical' },
        @{ Pattern = '(?i)FromBase64String';                Label = 'Base64 decode islemi';                  Risk = 'Critical' },
        @{ Pattern = '(?i)\bbypass\b';                      Label = 'Execution policy bypass';               Risk = 'Suspicious' },
        @{ Pattern = '(?i)-[Ww](indow)?[Ss](tyle)?\s+[Hh]idden'; Label = 'Gizli pencere (-hidden)';        Risk = 'Suspicious' },
        @{ Pattern = '(?i)\bwscript\b';                     Label = 'WScript kullanimi';                     Risk = 'Suspicious' },
        @{ Pattern = '(?i)\bmshta\b';                       Label = 'MSHTA (LOLBIN)';                       Risk = 'Critical' },
        @{ Pattern = '(?i)\bregsvr32\b';                    Label = 'Regsvr32 (LOLBIN)';                    Risk = 'Critical' },
        @{ Pattern = '(?i)certutil\s+.*-decode';            Label = 'Certutil decode (LOLBIN)';             Risk = 'Critical' },
        @{ Pattern = '(?i)bitsadmin\s+.*/transfer';         Label = 'Bitsadmin transfer (LOLBIN)';          Risk = 'Critical' },
        @{ Pattern = '(?i)curl\s.*\|\s*iex';                Label = 'Curl pipeline injection (curl|iex)';   Risk = 'Critical' },
        @{ Pattern = '(?i)Invoke-WebRequest.*\|\s*iex';     Label = 'IWR pipeline injection (IWR|iex)';     Risk = 'Critical' },
        @{ Pattern = '(?i)Invoke-RestMethod.*\|\s*iex';     Label = 'IRM pipeline injection (IRM|iex)';     Risk = 'Critical' },
        @{ Pattern = '(?i)\biex\b.*\bNew-Object\b';        Label = 'IEX + New-Object kombini';             Risk = 'Critical' },
        @{ Pattern = '(?i)Start-Process\s.*-NoNewWindow';   Label = 'Gizli Start-Process';                  Risk = 'Suspicious' }
    )

    foreach ($regKey in $autorunKeys) {
        if (-not (Test-Path -LiteralPath $regKey)) {
            Write-Verbose "Kayit defteri anahtari bulunamadi: $regKey"
            continue
        }

        try {
            $regValues = Get-ItemProperty -LiteralPath $regKey -ErrorAction SilentlyContinue
        } catch {
            Write-Verbose "Anahtar okunamadi: $regKey - $($_.Exception.Message)"
            continue
        }

        if (-not $regValues) { continue }

        # PSChildName, PSPath vb. meta ozellikleri filtrele
        $propertyNames = $regValues.PSObject.Properties |
            Where-Object { $_.Name -notmatch '^PS(Path|ParentPath|ChildName|Provider|Drive)$' } |
            ForEach-Object { $_.Name }

        foreach ($valName in $propertyNames) {
            $valData = [string]$regValues.$valName
            if ([string]::IsNullOrWhiteSpace($valData)) { continue }

            $matchedPatterns = [System.Collections.Generic.List[string]]::new()
            $highestRisk = 'Info'

            foreach ($sp in $suspiciousPatterns) {
                # CultureInvariant: tr-TR'de 'IEX' -match '(?i)\biex\b' False doner (I/ı).
                if ([regex]::IsMatch($valData, $sp.Pattern, 'IgnoreCase, CultureInvariant')) {
                    $matchedPatterns.Add($sp.Label)
                    if ($sp.Risk -eq 'Critical') {
                        $highestRisk = 'Critical'
                    } elseif ($sp.Risk -eq 'Suspicious' -and $highestRisk -ne 'Critical') {
                        $highestRisk = 'Suspicious'
                    }
                }
            }

            if ($matchedPatterns.Count -gt 0) {
                $finding = [PSCustomObject]@{
                    RegistryKey  = $regKey
                    ValueName    = $valName
                    Command      = $valData
                    Detections   = ($matchedPatterns -join '; ')
                    RiskLevel    = $highestRisk
                }
                $report.ObfuscatedAutoruns.Add($finding)
                Write-KaanSentryFinding -Category "Autorun" -Message "$valName @ $regKey -> $($matchedPatterns -join ' | ')" -Risk $highestRisk
            }
        }
    }

    if ($report.ObfuscatedAutoruns.Count -eq 0) {
        Write-KaanSentryFinding -Category 'Autorun' -Message 'Supheli autorun girdisi tespit edilmedi.' -Risk 'Clean'
    }

    # =========================================================================
    # 3. SUPHELI ZAMANLANMIS GOREV AVCISI
    # =========================================================================
    Write-KaanUiLog -Level "INFO" -Component "StealerSentryV2" -Message "[3/5] Zamanlanmis gorevler supheli eylemler icin taraniyor..."

    # Supheli dizin kaliplari - buyuk/kucuk harf duyarsiz
    $suspiciousDirPatterns = @(
        [regex]::Escape($env:TEMP),
        [regex]::Escape($env:APPDATA),
        [regex]::Escape($env:PUBLIC),
        [regex]::Escape("$env:LOCALAPPDATA\Temp"),
        '\\Users\\Public\\',
        '\\AppData\\Local\\Temp\\',
        '\\AppData\\Roaming\\[a-zA-Z0-9]{6,}\\',   # Rastgele isimli alt dizinler
        '\\ProgramData\\[a-zA-Z0-9]{8,}\\'          # Rastgele isimli ProgramData alt dizinleri
    )
    $dirPatternCombined = ($suspiciousDirPatterns -join '|')

    try {
        $scheduledTasks = Get-ScheduledTask -ErrorAction SilentlyContinue |
            Where-Object { $_.State -ne 'Disabled' }

        foreach ($task in $scheduledTasks) {
            $taskRisks = [System.Collections.Generic.List[string]]::new()
            $taskRiskLevel = 'Clean'

            # Gorev bilgileri
            $taskName = $task.TaskName
            $taskPath = $task.TaskPath
            $author = if ($task.Principal.UserId) { $task.Principal.UserId } else { '' }

            # Author kontrolu: tanimlanmamis veya supheli yayinci
            if ([string]::IsNullOrWhiteSpace($author) -or [string]::IsNullOrWhiteSpace($task.Author)) {
                # Bazi sistem gorevleri de bos author icerdiginden yalnizca IsAR mayan gorevler icin isaretle
                $isSystemPath = $taskPath -match '^\\Microsoft\\' -or $taskPath -match '^\\Apple\\' -or $taskPath -match '^\\Google\\' -or $taskPath -match '^\\Mozilla\\'
                if (-not $isSystemPath) {
                    $taskRisks.Add('Bilinmeyen yayinci (author bilgisi yok)')
                    if ($taskRiskLevel -ne 'Critical') { $taskRiskLevel = 'Suspicious' }
                }
            }

            # Eylemleri analiz et
            $actions = $task.Actions
            foreach ($action in $actions) {
                $exePath = ''
                $arguments = ''

                if ($action.Execute) { $exePath = $action.Execute }
                if ($action.Arguments) { $arguments = $action.Arguments }
                $fullAction = "$exePath $arguments"

                # Gecici/supheli dizin kontrolu
                # CultureInvariant: tr-TR'de 'PUBLIC' 'Public' ile eslesmez; 5.1'de 'I' [a-zA-Z0-9] disinda sayilir.
                if ([regex]::IsMatch($fullAction, $dirPatternCombined, 'IgnoreCase, CultureInvariant')) {
                    $taskRisks.Add("Gecici/supheli dizinden calistirma: $exePath")
                    $taskRiskLevel = 'Critical'
                }

                # PowerShell obfuskasyonu kontrolu
                if ($exePath -match '(?i)(powershell|pwsh)') {
                    if ($arguments -match '(?i)(-enc\b|-encodedCommand\b)') {
                        $taskRisks.Add('PowerShell encoded komut kullanimi')
                        $taskRiskLevel = 'Critical'
                    }
                    if ([regex]::IsMatch($arguments, '(?i)-[Ww](indow)?[Ss](tyle)?\s+[Hh]idden', 'IgnoreCase, CultureInvariant')) {
                        $taskRisks.Add('PowerShell gizli pencere modu')
                        if ($taskRiskLevel -ne 'Critical') { $taskRiskLevel = 'Suspicious' }
                    }
                }

                # LOLBIN kullanimi kontrolu
                if ([regex]::IsMatch($exePath, '(?i)(mshta|regsvr32|certutil|bitsadmin|wscript|cscript|rundll32)', 'IgnoreCase, CultureInvariant')) {
                    $taskRisks.Add("LOLBIN kullanimi: $exePath")
                    $taskRiskLevel = 'Critical'
                }
            }

            if ($taskRisks.Count -gt 0) {
                # Son calistirma zamani
                $lastRunTime = 'N/A'
                try {
                    $taskInfo = Get-ScheduledTaskInfo -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue
                    if ($taskInfo -and $taskInfo.LastRunTime) {
                        $lastRunTime = $taskInfo.LastRunTime.ToString('yyyy-MM-dd HH:mm:ss')
                    }
                } catch {
                    Write-KaanUiLog -Level DEBUG -Component "StealerSentryV2" -Message "Suppressed error: $($_.Exception.Message)"
                }

                $actionSummary = ($actions | ForEach-Object {
                    $act = if ($_.Execute) { $_.Execute } else { '' }
                    $arg = if ($_.Arguments) { $_.Arguments } else { '' }
                    "$act $arg".Trim()
                }) -join ' ; '

                $finding = [PSCustomObject]@{
                    TaskName    = $taskName
                    TaskPath    = $taskPath
                    Action      = $actionSummary
                    Author      = if ($task.Author) { $task.Author } else { '<tanimlanmamis>' }
                    LastRunTime = $lastRunTime
                    Risks       = ($taskRisks -join '; ')
                    RiskLevel   = $taskRiskLevel
                }
                $report.SuspiciousScheduledTasks.Add($finding)
                Write-KaanSentryFinding -Category 'ZamGorev' -Message "$taskName -> $($taskRisks -join ' | ')" -Risk $taskRiskLevel
            }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "StealerSentryV2" -Message "Zamanlanmis gorev taramasi tamamlanamadi: $($_.Exception.Message)"
    }

    if ($report.SuspiciousScheduledTasks.Count -eq 0) {
        Write-KaanSentryFinding -Category 'ZamGorev' -Message 'Supheli zamanlanmis gorev tespit edilmedi.' -Risk 'Clean'
    }

    # =========================================================================
    # 4. DLL SIDELOADING KANARYA TESPITI
    # =========================================================================
    Write-KaanUiLog -Level "INFO" -Component "StealerSentryV2" -Message "[4/5] DLL sideloading kanaryalari ve imzasiz DLL'ler taraniyor..."

    # Bilinen sideloading hedefi DLL isimleri (buyuk/kucuk harf duyarsiz karsilastirilir)
    $knownSideloadTargets = @(
        'version.dll', 'winmm.dll', 'dbghelp.dll', 'dwmapi.dll',
        'uxtheme.dll', 'winhttp.dll', 'wtsapi32.dll', 'userenv.dll',
        'propsys.dll', 'ntmarta.dll', 'cryptbase.dll', 'msasn1.dll',
        'profapi.dll', 'wldp.dll', 'mswsock.dll', 'crypt32.dll',
        'dxgi.dll', 'd3d11.dll', 'd3d9.dll', 'xinput1_3.dll',
        'xinput1_4.dll', 'xinput9_1_0.dll', 'msimg32.dll',
        'iphlpapi.dll', 'netapi32.dll', 'secur32.dll',
        'amsi.dll', 'clrjit.dll', 'combase.dll', 'oleaut32.dll',
        'TextShaping.dll', 'DWrite.dll', 'dnsapi.dll',
        'rasadhlp.dll', 'WINSTA.dll', 'dpapi.dll'
    )

    $dllScanPaths = @(
        $env:TEMP,
        (Join-Path $env:LOCALAPPDATA 'Temp'),
        (Join-Path $env:USERPROFILE 'Downloads')
    )

    $sevenDaysAgo = (Get-Date).AddDays(-7)

    foreach ($scanDir in $dllScanPaths) {
        if (-not (Test-Path -LiteralPath $scanDir)) {
            Write-Verbose "DLL tarama dizini bulunamadi: $scanDir"
            continue
        }

        try {
            $dllFiles = Get-ChildItem -LiteralPath $scanDir -Filter '*.dll' -File -Recurse -Depth 2 -ErrorAction SilentlyContinue
        } catch {
            Write-Verbose "DLL dosyalari taranamadi: $scanDir - $($_.Exception.Message)"
            continue
        }

        foreach ($dll in $dllFiles) {
            $dllRisks = [System.Collections.Generic.List[string]]::new()
            $dllRiskLevel = 'Clean'

            # Bilinen sideloading hedefi mi?
            $isKnownTarget = $knownSideloadTargets | Where-Object {
                $_ -ieq $dll.Name
            }
            if ($isKnownTarget) {
                $dllRisks.Add("Bilinen sideloading hedefi: $($dll.Name)")
                $dllRiskLevel = 'Critical'
            }

            # Son 7 gunde olusturulmus mu?
            $isRecent = $dll.CreationTime -gt $sevenDaysAgo
            if ($isRecent) {
                $dllRisks.Add("Son 7 gun icerisinde olusturulmus ($($dll.CreationTime.ToString('yyyy-MM-dd HH:mm')))")
                if ($dllRiskLevel -ne 'Critical') { $dllRiskLevel = 'Suspicious' }
            }

            # Dijital imza kontrolu
            $sigStatus = 'Bilinmiyor'
            $isSigned = $false
            try {
                $sig = Get-AuthenticodeSignature -LiteralPath $dll.FullName -ErrorAction SilentlyContinue
                if ($null -ne $sig) {
                    $sigStatus = $sig.Status.ToString()
                    $isSigned = ($sig.Status -eq 'Valid')
                } else {
                    $sigStatus = 'Imzasiz'
                }
            } catch {
                $sigStatus = 'Kontrol edilemedi'
            }

            if (-not $isSigned) {
                $dllRisks.Add("Imzasiz veya gecersiz imzali ($sigStatus)")
                if ($dllRiskLevel -ne 'Critical') { $dllRiskLevel = 'Suspicious' }
            }

            # Yalnizca en az bir risk varsa raporla
            # Sadece imzasiz olması yetmez - ya bilinen hedef olmali ya da son 7 gunluk
            # Bilinen hedef + herhangi bir diger risk -> raporla
            # Imzasiz + yeni -> raporla
            $shouldReport = $false
            if ($isKnownTarget) {
                $shouldReport = $true
            } elseif (-not $isSigned -and $isRecent) {
                $shouldReport = $true
            }

            if ($shouldReport) {
                $finding = [PSCustomObject]@{
                    FilePath         = $dll.FullName
                    FileName         = $dll.Name
                    SizeBytes        = $dll.Length
                    CreationTime     = $dll.CreationTime.ToString('yyyy-MM-dd HH:mm:ss')
                    SignatureStatus  = $sigStatus
                    IsKnownTarget   = [bool]$isKnownTarget
                    Risks            = ($dllRisks -join '; ')
                    RiskLevel        = $dllRiskLevel
                }
                $report.SideloadingCandidates.Add($finding)
                Write-KaanSentryFinding -Category 'DLL-Sideload' -Message "$($dll.FullName) -> $($dllRisks -join ' | ')" -Risk $dllRiskLevel
            }
        }
    }

    if ($report.SideloadingCandidates.Count -eq 0) {
        Write-KaanSentryFinding -Category 'DLL-Sideload' -Message 'Supheli DLL sideloading adayi tespit edilmedi.' -Risk 'Clean'
    }

    # =========================================================================
    # 5. WMI OLAY ABONELIGI KALICILIGI (T1546.003)
    # =========================================================================
    # Filtre + tuketici + baglama uclusu; dosyasiz calistigi icin autorun ve gorev taramalari gormez.
    # root\subscription okunamazsa (erisim yok, WMI bozuk) bulgu cikmaz; bu durum "temiz" sayilmaz, bildirilir.
    Write-KaanUiLog -Level "INFO" -Component "StealerSentryV2" -Message "[5/5] WMI olay aboneligi kaliciligi taraniyor (T1546.003)..."
    foreach ($wmi in @(Get-KaanWmiPersistence)) {
        $report.WmiPersistence.Add($wmi)
        $target = if ($wmi.Kind -eq 'Binding') { "$($wmi.Filter) -> $($wmi.ConsumerClass):$($wmi.Consumer)" } else { "$($wmi.ConsumerClass):$($wmi.Consumer) (baglanmamis)" }
        $action = if ($wmi.Action) { " | $($wmi.Action)" } else { '' }
        Write-KaanSentryFinding -Category 'WMI-Kalicilik' -Message "$target$action" -Risk $wmi.RiskLevel
    }
    if ($report.WmiPersistence.Count -eq 0) {
        # Karar gercek bir okumayla verilir: yonetici olmayan kullanici da root\subscription'i okuyabiliyor
        # (olculdu) ve eskiden temiz bir tarama "taranamadi" diye bildiriliyordu (Sonnet incelemesinde bulundu)
        $wmiReadable = $true
        try { $null = Get-CimInstance -Namespace 'root\subscription' -ClassName '__EventFilter' -ErrorAction Stop } catch { $wmiReadable = $false }
        if ($wmiReadable) {
            Write-KaanSentryFinding -Category 'WMI-Kalicilik' -Message 'Supheli WMI olay aboneligi yok.' -Risk 'Clean'
        } else {
            Write-KaanSentryFinding -Category 'WMI-Kalicilik' -Message 'root\subscription okunamadi; WMI kaliciligi taranamadi.' -Risk 'Info'
        }
    }

    # =========================================================================
    # OZET RAPOR
    # =========================================================================
    $totalCritical = 0
    $totalSuspicious = 0

    foreach ($collection in @($report.SuspiciousExtensions, $report.ObfuscatedAutoruns, $report.SuspiciousScheduledTasks, $report.SideloadingCandidates, $report.WmiPersistence)) {
        foreach ($item in $collection) {
            if ($item.RiskLevel -eq 'Critical') { $totalCritical++ }
            elseif ($item.RiskLevel -eq 'Suspicious') { $totalSuspicious++ }
        }
    }
    $totalFindings = $report.SuspiciousExtensions.Count + $report.ObfuscatedAutoruns.Count +
                     $report.SuspiciousScheduledTasks.Count + $report.SideloadingCandidates.Count +
                     $report.WmiPersistence.Count

    $report.Summary = [PSCustomObject]@{
        TotalFindings         = $totalFindings
        CriticalCount         = $totalCritical
        SuspiciousCount       = $totalSuspicious
        ExtensionFindings     = $report.SuspiciousExtensions.Count
        AutorunFindings       = $report.ObfuscatedAutoruns.Count
        ScheduledTaskFindings = $report.SuspiciousScheduledTasks.Count
        SideloadFindings      = $report.SideloadingCandidates.Count
        WmiFindings           = $report.WmiPersistence.Count
    }

    Write-Host ""
    Write-Host "  ===== STEALER SENTRY V2 - TARAMA OZETI =====" -ForegroundColor Cyan
    Write-Host "  Toplam Bulgu          : $totalFindings" -ForegroundColor White
    if ($totalCritical -gt 0) {
        Write-Host "  Kritik Seviye         : $totalCritical" -ForegroundColor Red
    } else {
        Write-Host "  Kritik Seviye         : 0" -ForegroundColor Green
    }
    if ($totalSuspicious -gt 0) {
        Write-Host "  Supheli Seviye        : $totalSuspicious" -ForegroundColor Yellow
    } else {
        Write-Host "  Supheli Seviye        : 0" -ForegroundColor Green
    }
    Write-Host "  Eklenti Bulgulari     : $($report.SuspiciousExtensions.Count)" -ForegroundColor White
    Write-Host "  Autorun Bulgulari     : $($report.ObfuscatedAutoruns.Count)" -ForegroundColor White
    Write-Host "  Zam.Gorev Bulgulari   : $($report.SuspiciousScheduledTasks.Count)" -ForegroundColor White
    Write-Host "  DLL Sideload Bulgulari: $($report.SideloadingCandidates.Count)" -ForegroundColor White
    Write-Host "  WMI Kalicilik Bulgusu : $($report.WmiPersistence.Count)" -ForegroundColor White
    Write-Host "  =============================================" -ForegroundColor Cyan
    Write-Host ""

    $summaryMsg = "Stealer Sentry V2 Tamamlandi. Toplam: {0} bulgu (Kritik: {1}, Supheli: {2}) | Eklenti: {3}, Autorun: {4}, ZamGorev: {5}, DLL: {6}, WMI: {7}" -f `
        $totalFindings, $totalCritical, $totalSuspicious,
        $report.SuspiciousExtensions.Count, $report.ObfuscatedAutoruns.Count,
        $report.SuspiciousScheduledTasks.Count, $report.SideloadingCandidates.Count,
        $report.WmiPersistence.Count

    Write-KaanUiLog -Level "SUCCESS" -Component "StealerSentryV2" -Message $summaryMsg

    return $report
}
