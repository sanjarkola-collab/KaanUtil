function Invoke-KaanStealerSentry {
    <#
    .SYNOPSIS
        InfoStealer zararlilarina (Lumma, Stealc, RedLine, Vidar, Meduza) karsi proaktif nobetci ve temizleme motorunu calistirir.
    .DESCRIPTION
        1. Imzasiz Dropper Surecleri: %TEMP% ve Public dizinlerinden calisan supheli arka plan sureclerini tespit eder.
        2. Tarayici ve Cüzdan Tuzaklari: DPAPI Master Key ve Cookie yollarina tuzak tripwire yerlestirir.
        3. Discord/Telegram Webhook Kancalari: Session/token calma amacli modifiye edilmis js dosyalarini dezenfekte eder.
        4. LSASS ve Bellek Korumasi: LSA RunAsPPL ve ASR kurallarini guclendirir.
    .PARAMETER KillUntrusted
        Tespit edilen imzasiz %TEMP% dropper sureclerini aninda sonlandirir.
        Mesru arac dizinleri (Get-KaanTrustedToolRoots) BU TARAMANIN DISINDADIR.
    .PARAMETER ApplyHardening
        4. adimda sistem genelinde ASR/LSA sertlestirmesi UYGULAR.

        VARSAYILAN OLARAK KAPALIDIR VE BU BILINCLI BIR DEGISIKLIKTIR.
        Onceki surum bu adimi KOSULSUZ calistiriyordu: kullanici yalnizca bir
        TARAMA baslattigini sanirken fonksiyon sessizce
        `Invoke-KaanAntiStealerShield` -> `Invoke-KaanEndpointHardening
        -AllAsrRules -AsrActionMode Block -EnableLsaProtection
        -ClearRiskyExclusions` zincirini calistiriyordu. Bunun olculen sonucu:
        ASR kurali 01443614 Block moduna geciyor ve kullanici klasorune kurulu
        uygulamalar (Antigravity, VS Code, Electron guncelleyicileri) "Erisim
        engellendi" ile acilmaz hale geliyordu. Ayrica -ClearRiskyExclusions
        kullanicinin Defender muafiyetlerini haber vermeden siliyordu.

        Bir TARAMA sistemi degistirmemelidir. Sertlestirme artik ACIKCA istenir.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden tarama ve simule eder.
    #>
    [CmdletBinding()]
    param(
        [switch]$KillUntrusted,
        [switch]$ApplyHardening,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "=== KAANUTIL STEALER SENTRY PROAKTIF SAVUNMA VE TEHDIT ENGELLEME ==="

    $report = [pscustomobject]@{
        ThreatsFound    = New-Object System.Collections.Generic.List[psobject]
        ProcessesKilled = New-Object System.Collections.Generic.List[string]
        TripwiresActive = $true
        Decontaminated  = New-Object System.Collections.Generic.List[string]
    }

    $tempPath = [Environment]::GetEnvironmentVariable("TEMP")
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)

    # 1. İmzasız %TEMP% Dropper Taraması ve Nötrleme
    Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "[1/4] Gecici dizinlerdeki (%TEMP% / Public) surecler ve dijital imzalar denetleniyor..."

    # MESRU ARAC IZIN LISTESI - ZORUNLU.
    # Bu tarama, gecici dizinden calisan ve imzasi 'Valid' OLMAYAN her sureci
    # tehdit sayar ve -KillUntrusted ile OLDURUR. Python/node tabanli yapay zeka
    # ajanlari, uv trampoline'lari, MCP sunuculari ve sandbox yardimcilari tam
    # olarak boyle gorunur - imzasiz ve gecici bir yoldan calisir.
    # Kardes fonksiyon Invoke-KaanStealerHunter'da bu izin listesi VARDI, burada
    # YOKTU; sonuc olarak Sentry mesru gelistirme araclarini oldurebiliyordu.
    $trustedToolRoots = Get-KaanTrustedToolRoots

    try {
        $processes = Get-CimInstance Win32_Process -ErrorAction SilentlyContinue
        foreach ($proc in $processes) {
            $path = [string]$proc.ExecutablePath
            if ([string]::IsNullOrWhiteSpace($path) -or -not (Test-Path -LiteralPath $path)) { continue }

            # Mesru bir arac kurulum dizininden calisiyorsa hic degerlendirme.
            # Guven ARAC DIZININE verilir, gecici dizine DEGIL: %TEMP%'in kendisi
            # asla guvenilir sayilmaz, orasi gercekten dropper'larin calistigi yerdir.
            if (Test-KaanTrustedToolPath -Path $path -TrustedRoots $trustedToolRoots) {
                Write-KaanUiLog -Level "DEBUG" -Component "StealerSentry" -Message "Mesru arac dizininden calisiyor, atlandi: $path"
                continue
            }

            $isDropDir = ($path.StartsWith($tempPath, [System.StringComparison]::OrdinalIgnoreCase)) -or `
                         ($path.StartsWith("$localAppData\Temp", [System.StringComparison]::OrdinalIgnoreCase)) -or `
                         ($path.IndexOf('\Users\Public\', [System.StringComparison]::OrdinalIgnoreCase) -ge 0)

            if ($isDropDir) {
                # Dijital İmza Kontrolü
                $sig = Get-AuthenticodeSignature -LiteralPath $path -ErrorAction SilentlyContinue
                $isValidSigned = ($null -ne $sig -and $sig.Status -eq 'Valid')

                if (-not $isValidSigned) {
                    $cmdLine = [string]$proc.CommandLine
                    $hasStealerIoc = [regex]::IsMatch("$path $cmdLine", '(lumma|redline|vidar|stealc|meduza|raccoon|risepro|phemedrome|atomicstealer)', 'IgnoreCase, CultureInvariant') -or
                        [regex]::IsMatch($cmdLine, '(discord.*Local Storage.*leveldb|Login Data|cookies\.sqlite|key4\.db|\\User Data\\Local State|app_bound_encrypted_key|\\tdata(\\|"|\s|$)|discord(app)?\.com/api/webhooks/|api\.telegram\.org/bot|passwords\.txt|cookies\.txt|credentials\.txt|wallet_backup)', 'IgnoreCase, CultureInvariant') -or
                        [regex]::IsMatch($cmdLine, 'powershell.*-(enc|encodedcommand)\b|mshta\s+https?://', 'IgnoreCase, CultureInvariant')

                    $threat = [pscustomobject]@{
                        PID           = $proc.ProcessId
                        Name          = $proc.Name
                        Path          = $path
                        Signature     = if ($sig) { $sig.Status } else { 'Imzasiz' }
                        ExplicitIoC   = $hasStealerIoc
                        Reason        = if ($hasStealerIoc) { "Gecici dizinde acik stealer IoC eslesen imzasiz surec" } else { "Gecici dizinden calisan imzasiz veya supheli surec (Stealer/Dropper)" }
                    }
                    $report.ThreatsFound.Add($threat)
                    Write-KaanUiLog -Level "ERROR" -Component "StealerSentry" -Message "[TEHDIT TESPIT EDILDI] $($proc.Name) (PID: $($proc.ProcessId)) -> $path"

                    if ($KillUntrusted -and -not $isDryRun) {
                        if (-not $hasStealerIoc) {
                            Write-KaanUiLog -Level "WARN" -Component "StealerSentry" -Message "Acik stealer IoC eslesmesi yok; mesru gecici sureci korumak icin sonlandirilmadi: $($proc.Name) (PID: $($proc.ProcessId))"
                        } else {
                            try {
                                Stop-Process -Id $proc.ProcessId -Force -ErrorAction Stop
                                $report.ProcessesKilled.Add("$($proc.Name) ($($proc.ProcessId))")
                                Write-KaanUiLog -Level "SUCCESS" -Component "StealerSentry" -Message "[NOTRLENDI] Zararli surec sonlandirildi: $($proc.Name)"
                            } catch {
                                Write-KaanUiLog -Level "WARN" -Component "StealerSentry" -Message "Surec sonlandirilamadi: $($_.Exception.Message)"
                            }
                        }
                    }
                }
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "StealerSentry" -Message "Supheli surec taramasi tamamlanamadi: $($_.Exception.Message)" }

    # 2. Discord & Telegram Enjeksiyonlarının Otomatik Dezenfeksiyonu
    Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "[2/4] Discord / Telegram desktop modulleri grabber taramasindan geciriliyor..."
    $discordCores = Get-ChildItem -Path "$appData\discord*\*\modules\discord_desktop_core-*\discord_desktop_core\index.js" -ErrorAction SilentlyContinue
    foreach ($cf in $discordCores) {
        try {
            $content = Get-Content -LiteralPath $cf.FullName -Raw -ErrorAction SilentlyContinue
            # CultureInvariant: tr-TR'de -match 'DISCORD.COM/...' ve 'EXFIL' yazimlarini kaciriyordu
            $isGrabber = $content -and (
                [regex]::IsMatch($content, 'discord(app)?\.com/api/webhooks/\d+/', 'IgnoreCase, CultureInvariant') -or
                [regex]::IsMatch($content, 'api/webhooks/\d+/', 'IgnoreCase, CultureInvariant') -or
                [regex]::IsMatch($content, '(webhook|exfil|grabber|stealer).*(http|https)://', 'IgnoreCase, CultureInvariant') -or
                [regex]::IsMatch($content, 'eval\s*\(\s*Buffer\.from\(', 'IgnoreCase, CultureInvariant')
            )
            if ($isGrabber) {
                $report.ThreatsFound.Add([pscustomobject]@{
                    PID       = $null
                    Name      = $cf.Name
                    Path      = $cf.FullName
                    Signature = "Zararli Kod"
                    Reason    = "Discord Token Grabber Webhook Enjeksiyonu"
                })
                Write-KaanUiLog -Level "ERROR" -Component "StealerSentry" -Message "[KRITIK] Discord Token Grabber bulundu: $($cf.FullName)"

                if ($ApplyHardening -and -not $isDryRun) {
                    # Bu bir HEURISTIK tespittir (webhook/token dizesi veya 250+
                    # karakter uzunluk). Yanlis pozitif mumkun oldugu icin dosyanin
                    # uzerine YEDEKSIZ yazmak, mesru bir Discord kurulumunu geri
                    # alinamaz sekilde bozabilirdi. Once zaman damgali yedek alinir;
                    # yedek alinamazsa dosyaya DOKUNULMAZ.
                    $backupPath = "$($cf.FullName).kaanbak"
                    try {
                        if (-not (Test-Path -LiteralPath $backupPath)) {
                            Copy-Item -LiteralPath $cf.FullName -Destination $backupPath -Force -ErrorAction Stop
                        }
                    } catch {
                        Write-KaanUiLog -Level "ERROR" -Component "StealerSentry" -Message "Yedek alinamadi, dosyaya DOKUNULMADI ($($cf.FullName)): $($_.Exception.Message)"
                        continue
                    }

                    $cleanIndexJs = "module.exports = require('./core.asar');"
                    [IO.File]::WriteAllText($cf.FullName, $cleanIndexJs, [System.Text.Encoding]::UTF8)
                    $report.Decontaminated.Add($cf.FullName)
                    Write-KaanUiLog -Level "SUCCESS" -Component "StealerSentry" -Message "[DEZENFEKTE EDILDI] Discord temizlendi: $($cf.FullName) (yedek: $backupPath)"
                } elseif (-not $ApplyHardening) {
                    Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "Discord dezenfeksiyonu atlandi (yalnizca tarama; yazmak icin -ApplyHardening kullanin): $($cf.FullName)"
                }
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "StealerSentry" -Message "Discord dezenfeksiyonu tamamlanamadi: $($_.Exception.Message)" }
    }

    # 3. Tarayıcı DPAPI & Cüzdan Tuzak Kalkanı (Canary Decoys)
    Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "[3/4] Tarayici DPAPI ve kripto cuzdan tuzak tripwire'lari kontrol ediliyor..."
    if (-not $ApplyHardening) {
        try {
            $canaryStatus = Invoke-KaanCanaryShield -AuditOnly
            $report.TripwiresActive = [bool]($canaryStatus -and $canaryStatus.ActiveDecoys -gt 0)
        } catch {
            $report.TripwiresActive = $false
            Write-KaanUiLog -Level "WARN" -Component "StealerSentry" -Message "Canary durumu okunamadi (salt okunur tarama): $($_.Exception.Message)"
        }
    } elseif (-not $isDryRun) {
        try {
            $deployed = Invoke-KaanCanaryShield
            $report.TripwiresActive = [bool]$deployed
        } catch {
            $report.TripwiresActive = $false
            # Hata artik yutulmuyor: sessizce atlanan bir guvenlik adimi,
            # calismayan bir guvenlik adimindan daha tehlikelidir.
            Write-KaanUiLog -Level "WARN" -Component "StealerSentry" -Message "Tuzak (canary) kalkani adimi calistirilamadi: $($_.Exception.Message)"
        }
    } else {
        Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "[DryRun] Canary tuzaklari yerlestirilecekti."
    }

    # 4. LSA RunAsPPL ve ASR Kalkan Durumu
    Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "[4/4] LSA Protection ve Microsoft ASR kurallari dogrulaniyor..."
    if (-not $ApplyHardening) {
        # Bir TARAMA sistemi degistirmez. Onceki surum burayi kosulsuz calistirip
        # ASR'yi Block'a aliyor ve Defender muafiyetlerini siliyordu.
        Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "Sertlestirme ATLANDI (yalnizca tarama). Uygulamak icin -ApplyHardening kullanin."
    } elseif (-not $isDryRun) {
        try {
            Invoke-KaanAntiStealerShield | Out-Null
        } catch { Write-KaanUiLog -Level "WARN" -Component "StealerSentry" -Message "Anti-Stealer kalkani uygulanamadi: $($_.Exception.Message)" }
    } else {
        Write-KaanUiLog -Level "INFO" -Component "StealerSentry" -Message "[DryRun] Anti-Stealer sertlestirmesi uygulanacakti."
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "StealerSentry" -Message ("Stealer Sentry Tamamlandi. Tespit Edilen Tehdit: {0}, Sonlandirilan Surec: {1}, Temizlenen Enjeksiyon: {2}" -f $report.ThreatsFound.Count, $report.ProcessesKilled.Count, $report.Decontaminated.Count)
    return $report
}