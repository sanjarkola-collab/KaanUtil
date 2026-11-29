function Invoke-KaanStealerHunter {
    <#
    .SYNOPSIS
        Performs deep memory, persistence, and filesystem scan for infostealer malware families.
    .DESCRIPTION
        Inspects running processes, temp dropper paths, Discord/Telegram session files,
        browser profile hooks, and startup persistence mechanisms to detect active
        InfoStealer infections (Lumma, RedLine, Stealc, Vidar, Token Grabbers).
    .PARAMETER DeepScan
        Surec bulgularina imza durumu notu ekler. Gecerli (Valid) Authenticode imzali
        AppData, LocalAppData ve ProgramData surecleri bu modda da raporlanmaz.
    #>
    [CmdletBinding()]
    param(
        [switch]$DeepScan
    )

    Write-KaanUiLog -Level "INFO" -Component "StealerHunter" -Message "Stealer ve bellek tehdit avcisi baslatiliyor..."

    $findings = New-Object System.Collections.Generic.List[psobject]
    $tempPath = [Environment]::GetEnvironmentVariable("TEMP")
    $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)

    # 1. Bellek & Süreç Taraması (Geçici ve Şüpheli Yollardan Çalışan EXE'ler)
    #
    # Iki katman:
    #   - Gecici/paylasilan dizinler (TEMP, Windows\Temp, Users\Public): buradan calisan her
    #     EXE supheli; imzali olsa bile (imzali dropper'lar yaygin).
    #   - Kullanici uygulama dizinleri (AppData\Roaming, AppData\Local, ProgramData): Lumma,
    #     RedLine, Vidar gibi stealer'larin en sik yerlestigi yerler; Discord, Spotify, Teams gibi
    #     mesru uygulamalar da burada calisir. Yalnizca IMZASIZ veya imzasi GECERSIZ olanlar
    #     raporlanir; boylece kor alan kapanir, yanlis alarm dusuk kalir.
    $programData = [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonApplicationData)
    $windowsTemp = if (-not [string]::IsNullOrWhiteSpace($env:SystemRoot)) { Join-Path $env:SystemRoot 'Temp' } else { $null }
    $tempRoots = @($tempPath, (Join-Path $localAppData 'Temp'), $windowsTemp) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    $userAppRoots = @($appData, $localAppData, $programData) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    $startsWithAny = {
        param([string]$Value, [string[]]$Roots)
        foreach ($root in $Roots) {
            $prefix = $root.TrimEnd('\') + '\'
            if ($Value.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        return $false
    }
    $signatureCache = @{}
    # One finding per executable: a multi-process app (Electron, pip launchers) would otherwise
    # list the same file once per process
    $reportedPaths = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    $legitRoots = [System.Collections.Generic.List[string]]::new()
    foreach ($rootPath in @($env:SystemRoot, $env:ProgramFiles, ${env:ProgramFiles(x86)})) {
        if (-not [string]::IsNullOrWhiteSpace($rootPath)) { $legitRoots.Add($rootPath) }
    }
    if (-not [string]::IsNullOrWhiteSpace($localAppData)) {
        $legitRoots.Add((Join-Path $localAppData 'Programs\Microsoft VS Code'))
    }
    if (Get-Command Get-KaanTrustedToolRoots -ErrorAction SilentlyContinue) {
        foreach ($toolRoot in @(Get-KaanTrustedToolRoots)) {
            if (-not [string]::IsNullOrWhiteSpace($toolRoot) -and -not ($legitRoots | Where-Object { [string]::Equals($_, $toolRoot, [StringComparison]::OrdinalIgnoreCase) })) {
                $legitRoots.Add($toolRoot)
            }
        }
    }
    $processes = @()
    try {
        $processes = @(Get-CimInstance Win32_Process -ErrorAction SilentlyContinue)
        foreach ($proc in $processes) {
            $path = [string]$proc.ExecutablePath
            if ([string]::IsNullOrWhiteSpace($path)) { continue }

            $inTemp = (& $startsWithAny $path $tempRoots) -or ($path.IndexOf('\Users\Public\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
            $inUserApps = -not $inTemp -and (& $startsWithAny $path $userAppRoots)
            $signatureNote = ''
            $sigStatus = $null
            if ($inUserApps) {
                if (-not $signatureCache.ContainsKey($path)) {
                    $signatureCache[$path] = try { [string](Get-AuthenticodeSignature -LiteralPath $path -ErrorAction Stop).Status } catch { 'Unknown' }
                }
                # Valid: imzali ve zincir dogrulandi. Unknown: dosya okunamadi.
                # DeepScan da yalnizca Valid olmayanlari raporlar: eskiden her AppData/LocalAppData/
                # ProgramData sureci (Defender, OneDrive, Teams, Chrome) imzali olsa da Yuksek
                # bulgu oluyordu ve tek cagiran (WPFRunStealerHunter) hep -DeepScan veriyor.
                $sigStatus = $signatureCache[$path]
                $inUserApps = $sigStatus -ne 'Valid'
                $signatureNote = if ($DeepScan) { " (imza: $sigStatus [DeepScan denetimi])" } else { " (imza: $sigStatus)" }
            }
            $isSuspiciousPath = $inTemp -or $inUserApps

            # Bilinen meşru sistem süreçleri ve geliştirici araçları hariç tutulur.
            #
            # ATLATMA: onceki kosul TAM YOL uzerinde ALT DIZE ariyordu
            # ($path -like "*Microsoft*" ...). Yani saldirgan
            #   %TEMP%\Microsoft\stealer.exe
            # yoluna kurulunca surec "mesru" sayilip taramadan tamamen dusuyordu -
            # supheli dizin kontrolunu onemsiz bir klasor adiyla atlatmak yeterliydi.
            # Ayrica -like kultur duyarlidir; tr-TR'de buyuk harfli "WINDOWS"
            # eslesmezdi.
            #
            # Artik yol, gercek kurulum KOKLERINE gore ONEK olarak dogrulanir.
            # A temp directory is never a legitimate install root, even under %SystemRoot%
            # (C:\Windows\Temp used to pass as 'legit' because it starts with C:\Windows).
            $isLegit = $false
            if (-not $inTemp) {
                foreach ($legitRoot in $legitRoots) {
                    $prefix = $legitRoot.TrimEnd('\') + '\'
                    if ($path.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { $isLegit = $true; break }
                }
            }

            if ($isSuspiciousPath -and -not $isLegit -and $reportedPaths.Add($path)) {
                $where = if ($inTemp) {
                    "gecici veya paylasilan bir dizinden"
                } elseif ($sigStatus -eq 'NotSigned') {
                    "kullanici uygulama dizininden imzasiz olarak"
                } else {
                    "kullanici uygulama dizininden imzasi dogrulanamayan ($sigStatus) bir dosya olarak"
                }
                $findings.Add([pscustomobject]@{
                    Category    = "Supheli Bellek Sureci"
                    Target      = "$($proc.Name) (PID: $($proc.ProcessId))"
                    Path        = $path
                    Severity    = "Yuksek"
                    Description = "Surec $where calisiyor$signatureNote (Stealer/Dropper davranisi)."
                })
                Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "[TEHDIT] Supheli calisan surec: $($proc.Name) -> $path$signatureNote"
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "Calisan surec taramasi tamamlanamadi: $($_.Exception.Message)" }

    # 2. Discord / Kripto Cüzdan Enjeksiyon Taraması (Token Grabber Kancaları)
    $discordPaths = @(
        "$appData\discord",
        "$appData\discordcanary",
        "$appData\discordptb"
    )
    foreach ($dp in $discordPaths) {
        if (Test-Path -LiteralPath $dp) {
            try {
                $coreFiles = Get-ChildItem -Path "$dp\*\modules\discord_desktop_core-*\discord_desktop_core\index.js" -ErrorAction SilentlyContinue
                foreach ($cf in $coreFiles) {
                    $content = Get-Content -LiteralPath $cf.FullName -Raw -ErrorAction SilentlyContinue
                    # CultureInvariant: tr-TR'de -match 'DISCORD.COM/...' ve 'EXFIL' yazimlarini kaciriyordu
                    $isGrabber = $content -and (
                        [regex]::IsMatch($content, 'discord(app)?\.com/api/webhooks/\d+/', 'IgnoreCase, CultureInvariant') -or
                        [regex]::IsMatch($content, 'api/webhooks/\d+/', 'IgnoreCase, CultureInvariant') -or
                        [regex]::IsMatch($content, '(webhook|exfil|grabber|stealer).*(http|https)://', 'IgnoreCase, CultureInvariant') -or
                        [regex]::IsMatch($content, 'eval\s*\(\s*Buffer\.from\(', 'IgnoreCase, CultureInvariant')
                    )
                    if ($isGrabber) {
                        $findings.Add([pscustomobject]@{
                            Category    = "Discord Token Grabber"
                            Target      = $cf.Name
                            Path        = $cf.FullName
                            Severity    = "Kritik"
                            Description = "Discord desktop_core dosyasi modifiye edilmis; oturum tokeni calinma riski var."
                        })
                        Write-KaanUiLog -Level "ERROR" -Component "StealerHunter" -Message "[KRITIK] Discord Token Grabber kancasi tespit edildi: $($cf.FullName)"
                    }
                }
            } catch { Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "Discord kurulum dizini incelenemedi: $($_.Exception.Message)" }
        }
    }

    # 3. Şüpheli Başlangıç Kancaları (Run / RunOnce)
    $runKeys = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run",
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce",
        "HKLM:\Software\Microsoft\Windows\CurrentVersion\Run"
    )
    foreach ($rk in $runKeys) {
        if (Test-Path -LiteralPath $rk) {
            try {
                $props = Get-ItemProperty -LiteralPath $rk -ErrorAction SilentlyContinue
                foreach ($p in $props.PSObject.Properties) {
                    if ($p.Name -in @("PSPath", "PSParentPath", "PSChildName", "PSDrive", "PSProvider")) { continue }
                    $val = [string]$p.Value
                    $roamingUnsigned = $false
                    $isScriptOrLolbas = $false

                    # 1. Tum calistirilabilir ve betik dosyalarini ayikla (.exe, .bat, .cmd, .vbs, .js, .ps1, .dll)
                    $binMatch = [regex]::Match($val, '^\s*"?([^"]*?\.(exe|bat|cmd|vbs|js|ps1|dll))\b', 'IgnoreCase, CultureInvariant')
                    if ($binMatch.Success) {
                        $runTarget = [Environment]::ExpandEnvironmentVariables($binMatch.Groups[1].Value)
                        $isScript = [System.Text.RegularExpressions.Regex]::IsMatch($runTarget, '\.(bat|cmd|vbs|js|ps1)$', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                        if ($runTarget.IndexOf('\AppData\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -and (Test-Path -LiteralPath $runTarget -PathType Leaf)) {
                            if ($isScript) {
                                $isScriptOrLolbas = $true
                            } else {
                                if (-not $signatureCache.ContainsKey($runTarget)) {
                                    $signatureCache[$runTarget] = try { [string](Get-AuthenticodeSignature -LiteralPath $runTarget -ErrorAction Stop).Status } catch { 'Unknown' }
                                }
                                $roamingUnsigned = $signatureCache[$runTarget] -ne 'Valid'
                            }
                        }
                    }

                    # 2. LOLBAS komut zinciri tespiti (wscript, cscript, mshta, rundll32, regsvr32 ile AppData/Temp calistirma)
                    # CultureInvariant: tr-TR'de 'WSCRIPT.EXE' ve 'PUBLIC' -match kuralinda kacar (I/ı).
                    if ([System.Text.RegularExpressions.Regex]::IsMatch($val, '\b(wscript|cscript|mshta|rundll32|regsvr32)\b', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) -and
                        [System.Text.RegularExpressions.Regex]::IsMatch($val, '\\(AppData|Temp|Users\\Public|ProgramData)\\', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
                        $isScriptOrLolbas = $true
                    }

                    $hasSuspiciousPatterns = [System.Text.RegularExpressions.Regex]::IsMatch($val, 'powershell.*-enc|mshta', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
                    if ($val.IndexOf('\Temp\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0 -or $roamingUnsigned -or $isScriptOrLolbas -or $hasSuspiciousPatterns) {
                        $findings.Add([pscustomobject]@{
                            Category    = "Zararli Baslangic Kaliciligi"
                            Target      = $p.Name
                            Path        = $val
                            Severity    = "Yuksek"
                            Description = "Baslangic kaydinda gizli dropper veya karartilmis komut tespit edildi."
                        })
                        Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "[TEHDIT] Supheli baslangic kaydi: $($p.Name) -> $val"
                    }
                }
            } catch { Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "Baslangic kayit defteri anahtari okunamadi: $($_.Exception.Message)" }
        }
    }

    # 4. Hassas Kimlik Bilgisi ve Oturum Dosyalari Taramasi (Telegram tdata, SSH, Git, Bulut ve Gelistirici Staging)
    # GUVENLIK INVARIANTI: Dosya icerikleri (parola, token, anahtar) ASLA okunmaz veya loglanmaz; yalnizca yol ve meta veri raporlanir.
    $credentialStagingPaths = @(
        (Join-Path $tempPath "tdata"),
        (Join-Path $tempPath "wallets"),
        (Join-Path $tempPath "passwords.txt"),
        (Join-Path $tempPath "cookies.txt"),
        (Join-Path $tempPath "credentials.txt"),
        (Join-Path $tempPath "autofill.txt"),
        (Join-Path $tempPath "information.txt"),
        (Join-Path $tempPath "system_info.txt"),
        (Join-Path $tempPath "CreditCards.txt"),
        (Join-Path $tempPath "History.txt"),
        (Join-Path $tempPath "InstalledSoftware.txt"),
        (Join-Path $tempPath "User Data"),
        (Join-Path $tempPath "Steam"),
        (Join-Path $tempPath ".aws"),
        (Join-Path $tempPath ".netrc"),
        (Join-Path $tempPath "id_rsa"),
        (Join-Path $tempPath "id_ed25519")
    )
    foreach ($cs in $credentialStagingPaths) {
        if (Test-Path -LiteralPath $cs) {
            # A staging folder is a stealer's only once it holds something; installers leave
            # empty ones (an empty %TEMP%\steam was reported as critical)
            if ((Test-Path -LiteralPath $cs -PathType Container) -and
                $null -eq (Get-ChildItem -LiteralPath $cs -Recurse -File -Force -ErrorAction SilentlyContinue | Select-Object -First 1)) {
                continue
            }
            $findings.Add([pscustomobject]@{
                Category    = "Stealer Staging Dosyasi"
                Target      = (Split-Path $cs -Leaf)
                Path        = $cs
                Severity    = "Kritik"
                Description = "Gecici dizinde tipik InfoStealer veri toplama/paketleme dosyasi tespit edildi."
            })
            Write-KaanUiLog -Level "ERROR" -Component "StealerHunter" -Message "[KRITIK] Stealer exfil staging dosyasi bulundu: $cs"
        }
    }

    # 5. Sezgisel Bellek İçi Grabber & Oturum Sorgulayıcı Taraması
    #
    # Tek Win32_Process sorgusu; her surecin komut satiri su kurallarla denetlenir:
    #   5a  Discord leveldb / tarayici oturum veritabani (Login Data, cookies.sqlite, key4.db)
    #   5b  Chromium App-Bound Encryption (Chrome 127+): tarayici olmayan bir surecin
    #       'User Data\Local State' (app_bound_encrypted_key burada durur) okumasi
    #   5c  Telegram tdata: Telegram (ya da bir catali) olmayan bir surecin tdata'ya erismesi
    #   5d  ABE atlatma: Chromium tarayicisinin GERCEK profiliyle --remote-debugging-port/pipe
    #       acilmasi; DevTools protokolu cerezleri sifresi cozulmus verir. Gecici ya da ozel
    #       profil kullanan gelistirici araclari (Selenium, Puppeteer, VS Code) bu kurala girmez.
    # CultureInvariant: tr-TR'de 'DISCORD\LOCAL STORAGE', 'LOGIN DATA' gibi yollar kaciyordu
    try {
        $rxBrowserNames  = [regex]::new('^(chrome|brave|msedge|opera|opera_gx|vivaldi|yandex|chromium|firefox)\.exe$', 'IgnoreCase, CultureInvariant')
        $rxChromiumNames = [regex]::new('^(chrome|brave|msedge|opera|opera_gx|vivaldi|yandex|chromium|browser)\.exe$', 'IgnoreCase, CultureInvariant')
        $rxTelegramNames = [regex]::new('^(telegram|ayugram|kotatogram|64gram|unigram)\.exe$', 'IgnoreCase, CultureInvariant')
        $rxSafeDbProcesses = [regex]::new('^(chrome|brave|msedge|opera|firefox|discord)', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        $rxDiscordDb     = [regex]::new('discord.*Local Storage.*leveldb|(Login Data|cookies\.sqlite|key4\.db)', 'IgnoreCase, CultureInvariant')
        $rxLocalState    = [regex]::new('\\User Data\\Local State|\\Opera Software\\[^\\"]+\\Local State|app_bound_encrypted_key', 'IgnoreCase, CultureInvariant')
        $rxTdata         = [regex]::new('\\tdata(\\|"|\s|$)', 'IgnoreCase, CultureInvariant')
        $rxRemoteDebug   = [regex]::new('--remote-debugging-(port|pipe)', 'IgnoreCase, CultureInvariant')
        $rxUserDataDir   = [regex]::new('"(--user-data-dir=[^"]+)"|--user-data-dir="([^"]+)"|--user-data-dir=([^\s"]+)', 'IgnoreCase, CultureInvariant')
        $rxRealProfile   = [regex]::new('\\AppData\\Local\\(Google\\Chrome( Beta| Dev| SxS)?|Microsoft\\Edge( Beta| Dev| SxS)?|BraveSoftware\\Brave-Browser(-Beta|-Nightly)?|Vivaldi|Yandex\\YandexBrowser|Chromium)\\User Data$|\\AppData\\Roaming\\Opera Software\\', 'IgnoreCase, CultureInvariant')

        foreach ($p in $processes) {
            $commandLine = [string]$p.CommandLine
            if ([string]::IsNullOrWhiteSpace($commandLine)) { continue }
            $procName = [string]$p.Name
            $target = "$procName (PID: $($p.ProcessId))"

            # 5a: tarayicilar ve Discord'un kendisi haric tutulur
            if ($rxDiscordDb.IsMatch($commandLine) -and
                (-not $rxSafeDbProcesses.IsMatch($procName))) {
                $findings.Add([pscustomobject]@{
                    Category    = "Bellek-Ici Grabber / Sezgisel Tehdit"
                    Target      = $target
                    Path        = [string]$p.ExecutablePath
                    Severity    = "Kritik"
                    Description = "Yetkisiz surec Discord veya tarayici oturum veritabanina erismeye calisiyor."
                })
                Write-KaanUiLog -Level "ERROR" -Component "StealerHunter" -Message "[KRITIK] Bellek ici grabber suphesi: $procName (PID $($p.ProcessId))"
            }

            # 5b
            if (-not $rxBrowserNames.IsMatch($procName) -and $rxLocalState.IsMatch($commandLine)) {
                $findings.Add([pscustomobject]@{
                    Category    = "App-Bound Anahtar Hirsizligi"
                    Target      = $target
                    Path        = [string]$p.ExecutablePath
                    Severity    = "Kritik"
                    Description = "Tarayici olmayan bir surec Chromium 'Local State' dosyasini (App-Bound sifreleme anahtari) okuyor; Chrome 127+ cerez/parola sifresini cozme girisimi."
                })
                Write-KaanUiLog -Level "ERROR" -Component "StealerHunter" -Message "[KRITIK] App-Bound anahtar hirsizligi suphesi: $procName (PID $($p.ProcessId))"
            }

            # 5c
            if (-not $rxTelegramNames.IsMatch($procName) -and $rxTdata.IsMatch($commandLine)) {
                $findings.Add([pscustomobject]@{
                    Category    = "Telegram Oturum Erisimi"
                    Target      = $target
                    Path        = [string]$p.ExecutablePath
                    Severity    = "Kritik"
                    Description = "Telegram olmayan bir surec Telegram 'tdata' oturum dizinine erisiyor (oturum calma)."
                })
                Write-KaanUiLog -Level "ERROR" -Component "StealerHunter" -Message "[KRITIK] Telegram tdata erisimi: $procName (PID $($p.ProcessId))"
            }

            # 5d
            if ($rxChromiumNames.IsMatch($procName) -and $rxRemoteDebug.IsMatch($commandLine)) {
                # Three spellings: "--user-data-dir=C:\a b" (Python subprocess, .NET quote the whole
                # argument), --user-data-dir="C:\a b" and --user-data-dir=C:\ab
                $dataDirMatch = $rxUserDataDir.Match($commandLine)
                $dataDir = if ($dataDirMatch.Success) { $dataDirMatch.Groups[1].Value + $dataDirMatch.Groups[2].Value + $dataDirMatch.Groups[3].Value } else { $null }
                if (-not [string]::IsNullOrWhiteSpace($dataDir)) {
                    # '..', '\.' and '/' must not hide the real profile from the comparison below
                    try { $dataDir = [System.IO.Path]::GetFullPath($dataDir.Replace('/', '\')) } catch { Write-KaanUiLog -Level "DEBUG" -Component "StealerHunter" -Message "GetFullPath atlandi ($dataDir): $($_.Exception.Message)" }
                    $dataDir = $dataDir.TrimEnd('\')
                }
                # Chrome 136+ ignores remote debugging on the default profile, so newer stealers copy
                # the profile to a temporary folder first; that copy cannot be told apart from
                # developer tooling by the command line and is not flagged here.
                $onRealProfile = [string]::IsNullOrWhiteSpace($dataDir) -or $rxRealProfile.IsMatch($dataDir)
                if ($onRealProfile) {
                    $findings.Add([pscustomobject]@{
                        Category    = "Tarayici Uzaktan Hata Ayiklama (ABE Atlatma)"
                        Target      = $target
                        Path        = [string]$p.ExecutablePath
                        Severity    = "Yuksek"
                        Description = "Tarayici gercek kullanici profiliyle uzaktan hata ayiklama (--remote-debugging) acik calisiyor; DevTools uzerinden App-Bound sifrelemesi atlatilip cerezler dokulebilir."
                    })
                    Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "[YUKSEK] Gercek profilde uzaktan hata ayiklama: $procName (PID $($p.ProcessId))"
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "StealerHunter" -Message "Sezgisel surec denetimi atlandi: $($_.Exception.Message)"
    }

    # 6. Canary Bal Kupu (Honeytoken Tripwire) Butunluk ve Erisim Taramasi
    # Decoys are compared by size and write time, never opened: opening one would log our own
    # read as event 4663
    try {
        # The hardened ProgramData vault, or the profile vault of an earlier deployment
        $canaryPlan = Get-KaanCanaryDecoyPlan
        $manifestFile = if (Test-Path -LiteralPath $canaryPlan.ManifestFile) { $canaryPlan.ManifestFile } else { $canaryPlan.LegacyManifestFile }
        if (Test-Path -LiteralPath $manifestFile) {
            $manifestContent = Get-Content -LiteralPath $manifestFile -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
            if ($manifestContent) {
                # Windows PowerShell 5.1 returns a JSON array as ONE object; unroll it so each decoy is checked
                $manifestItems = @(($manifestContent | ConvertFrom-Json -ErrorAction SilentlyContinue) | ForEach-Object { $_ })
                foreach ($item in $manifestItems) {
                    $cPath = [string]$item.Path
                    $cName = [string]$item.Name
                    if ([string]::IsNullOrWhiteSpace($cPath)) { continue }

                    if (-not (Test-Path -LiteralPath $cPath)) {
                        $findings.Add([pscustomobject]@{
                            Category    = "Canary Bal Kupu Tuzagi Tetiklendi"
                            Target      = "$cName (Silinmis)"
                            Path        = $cPath
                            Severity    = "Kritik"
                            Description = "Canary bal kupu tuzak dosyasi silinmis! Aktif bir InfoStealer veya Fidye Yazilimi temizlik/calma hareketi olabilir. Programi yeni kurduysaniz once tuzaklari kaldirin."
                        })
                        Write-KaanUiLog -Level "ERROR" -Component "StealerHunter" -Message "[KRITIK] CANARY TRAP TETIKLENDI (Tuzak silinmis): $cPath"
                        continue
                    }

                    $changed = $false
                    if ($null -ne $item.PSObject.Properties['LastWriteUtc'] -and $null -ne $item.Length) {
                        $current = Get-Item -LiteralPath $cPath -Force -ErrorAction SilentlyContinue
                        $changed = $current -and (($current.Length -ne [long]$item.Length) -or ($current.LastWriteTimeUtc.ToString('o') -ne (ConvertTo-KaanRoundtripUtcText $item.LastWriteUtc)))
                    } elseif (-not [string]::IsNullOrWhiteSpace([string]$item.Hash)) {
                        # Older manifests carry a hash; those decoys have no audit rule to trip
                        $changed = (Get-FileHash -LiteralPath $cPath -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash -ne [string]$item.Hash
                    }
                    if ($changed) {
                        $findings.Add([pscustomobject]@{
                            Category    = "Canary Bal Kupu Tuzagi Tetiklendi"
                            Target      = "$cName (Degistirilmis)"
                            Path        = $cPath
                            Severity    = "Kritik"
                            Description = "Canary bal kupu tuzak dosyasi degismis! Dosyaya yetkisiz erisim veya degisiklik gerceklesti."
                        })
                        Write-KaanUiLog -Level "ERROR" -Component "StealerHunter" -Message "[KRITIK] CANARY TRAP TETIKLENDI (Tuzak modifiye edilmis): $cPath"
                    }
                }

                # Reads, from Security event 4663 (the decoys' audit rule and the 'File System'
                # audit subcategory that Invoke-KaanCanarySentry switches on)
                $audited = @($manifestItems | Where-Object { $_.Audited -eq $true -and -not [string]::IsNullOrWhiteSpace([string]$_.Path) })
                if ($audited.Count -gt 0) {
                    $since = @($audited | ForEach-Object { try { [DateTime]::Parse([string]$_.DeployedUtc, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::RoundtripKind) } catch { Write-KaanUiLog -Level "DEBUG" -Component "StealerHunter" -Message "DeployedUtc ayristirilamadi: $($_.Exception.Message)"; $null } } | Where-Object { $_ } | Sort-Object | Select-Object -First 1)
                    $objectFilter = (@($audited | ForEach-Object { "Data[@Name='ObjectName']='{0}'" -f ([string]$_.Path).Replace("'", "&apos;") }) -join ' or ')
                    $xpath = "*[System[EventID=4663]] and *[EventData[$objectFilter]]"
                    $events = @()
                    try {
                        $events = @(Get-WinEvent -LogName Security -FilterXPath $xpath -MaxEvents 200 -ErrorAction Stop)
                    } catch {
                        if (-not [regex]::IsMatch([string]$_.FullyQualifiedErrorId, '^NoMatchingEventsFound', [System.Text.RegularExpressions.RegexOptions]::CultureInvariant -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)) {
                            Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "Guvenlik gunlugu okunamadi; tuzak okumalari denetlenemedi (yonetici gerekir): $($_.Exception.Message)"
                        }
                    }
                    # Defender and Windows Search open new files to scan or index them
                    $benignRoots = @(
                        (Join-Path $env:ProgramData 'Microsoft\Windows Defender\'),
                        (Join-Path $env:ProgramFiles 'Windows Defender\')
                    )
                    $benignSystem = @('SearchProtocolHost.exe', 'SearchIndexer.exe', 'SearchFilterHost.exe')
                    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                    foreach ($evt in $events) {
                        if ($since.Count -gt 0 -and $evt.TimeCreated.ToUniversalTime() -lt $since[0]) { continue }
                        $data = @{}
                        foreach ($node in @(([xml]$evt.ToXml()).Event.EventData.Data)) { $data[[string]$node.Name] = [string]$node.'#text' }
                        $procPath = [string]$data['ProcessName']
                        $isBenign = $false
                        foreach ($root in $benignRoots) { if ($procPath.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { $isBenign = $true } }
                        if ($procPath.StartsWith((Join-Path $env:SystemRoot 'System32\'), [StringComparison]::OrdinalIgnoreCase) -and $benignSystem -contains (Split-Path -Leaf $procPath)) { $isBenign = $true }
                        if ($isBenign -or -not $seen.Add("$procPath|$($data['ObjectName'])")) { continue }

                        $findings.Add([pscustomobject]@{
                            Category    = "Canary Bal Kupu Tuzagi Tetiklendi"
                            Target      = "$(Split-Path -Leaf $procPath) (Okundu)"
                            Path        = [string]$data['ObjectName']
                            Severity    = "Kritik"
                            Description = "Tuzak dosyasi $($evt.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss')) tarihinde '$procPath' (PID $($data['ProcessId'])) tarafindan acildi. Bu programin kimlik bilgisi toplamasi icin bir sebep yoksa InfoStealer suphesi."
                        })
                        Write-KaanUiLog -Level "ERROR" -Component "StealerHunter" -Message "[KRITIK] CANARY TUZAGI OKUNDU: $procPath -> $($data['ObjectName'])"
                    }
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "StealerHunter" -Message "Canary tuzak denetimi atlandi: $($_.Exception.Message)"
    }

    if ($findings.Count -eq 0) {
        Write-KaanUiLog -Level "SUCCESS" -Component "StealerHunter" -Message "Sistem temiz! Aktif Stealer, Token Grabber veya bellek tehdidi bulunamadi."
    } else {
        Write-KaanUiLog -Level "WARN" -Component "StealerHunter" -Message "Toplam $($findings.Count) adet riskli oge tespit edildi. Ayrintilar gunlukte listelendi."
    }

    return $findings.ToArray()
}