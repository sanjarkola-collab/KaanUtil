function Invoke-KaanBrowserSessionShield {
    <#
    .SYNOPSIS
        Performs deep security audits of installed browser extensions, permissions, and session protection.
    .DESCRIPTION
        Chromium tabanli tarayici profillerini tarar: Google Chrome, Microsoft Edge, Brave ve Opera GX.
        1. Eklenti Denetimi: Manifest dosyalarindaki yuksek riskli izinleri (webRequestBlocking, debugger, cookies)
           ve arka plan betiklerindeki C2 (Discord webhook, Telegram bot, eval/atob) kaliplarini tarar.
        2. Kisayol Enjeksiyon Denetimi: Masaustu, Baslat ve Gorev Cubugundaki tarayici kisayollarinda zararli
           argumanlari (--remote-debugging-port, --disable-web-security, --load-extension) denetler.
        3. App-Bound Encryption & Sertlestirme: -Harden ile App-Bound Encryption politikalarini (Chrome, Edge, Brave)
           etkinlestirir ve zararli kisayol argumanlarini temizler.
        4. Geri Alma: -Undo veya Undo-KaanBrowserSessionShield ile sertlestirme ilkelerini geri alir.
    .PARAMETER DeepScriptScan
        If specified, performs heuristic static analysis across extension JavaScript files.
    .PARAMETER AuditShortcuts
        If specified (default $true), audits browser shortcuts for argument tampering and injection.
    .PARAMETER Harden
        Enforces App-Bound Encryption and sanitizes suspicious browser shortcut arguments.
    .PARAMETER Undo
        Reverts browser hardening policies to previous state.
    .PARAMETER DryRun
        Simulates actions without making system changes.
    .OUTPUTS
        [pscustomobject[]] Findings list.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DeepScriptScan,
        [switch]$AuditShortcuts,
        [switch]$Harden,
        [switch]$Undo,
        [switch]$DryRun
    )

    $doAuditShortcuts = if ($PSBoundParameters.ContainsKey('AuditShortcuts')) { [bool]$AuditShortcuts } else { $true }
    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($Undo) {
        return (Undo-KaanBrowserSessionShield -DryRun:$isDryRun)
    }

    Write-KaanUiLog -Level "INFO" -Component "BrowserShield" -Message "Tarayici eklentileri ve oturum guvenligi denetimi baslatiliyor..."

    $findings = New-Object System.Collections.Generic.List[psobject]
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)

    $browserPaths = @(
        @{ Name = "Google Chrome"; Path = "$localAppData\Google\Chrome\User Data" },
        @{ Name = "Microsoft Edge"; Path = "$localAppData\Microsoft\Edge\User Data" },
        @{ Name = "Brave Browser"; Path = "$localAppData\BraveSoftware\Brave-Browser\User Data" },
        @{ Name = "Opera GX"; Path = "$appData\Opera Software\Opera GX Stable" }
    )

    $dangerousPerms = @('webRequestBlocking', 'debugger', 'proxy', 'cookies', '<all_urls>', '*://*/*', 'clipboardRead', 'nativeMessaging')

    # 1. Chromium Eklenti Denetimi
    foreach ($b in $browserPaths) {
        if (-not (Test-Path -LiteralPath $b.Path)) { continue }

        $extDirs = Get-ChildItem -Path "$($b.Path)\*\Extensions\*\*\manifest.json" -ErrorAction SilentlyContinue

        foreach ($mf in $extDirs) {
            try {
                $content = Get-Content -LiteralPath $mf.FullName -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                if (-not $content) { continue }
                $json = $content | ConvertFrom-Json -ErrorAction SilentlyContinue
                if (-not $json) { continue }

                $extName = if ($json.name -and -not $json.name.StartsWith('__MSG_')) { $json.name } else { (Split-Path (Split-Path (Split-Path $mf.FullName -Parent) -Parent) -Leaf) }
                $extId = Split-Path (Split-Path (Split-Path $mf.FullName -Parent) -Parent) -Leaf
                $version = [string]$json.version

                $permissions = @()
                if ($json.permissions) { $permissions += @($json.permissions) }
                if ($json.host_permissions) { $permissions += @($json.host_permissions) }

                $flaggedPerms = @()
                foreach ($p in $permissions) {
                    if ($dangerousPerms -contains [string]$p) {
                        $flaggedPerms += [string]$p
                    }
                }

                $risk = "Guvenli"
                if ($flaggedPerms -contains 'webRequestBlocking' -or $flaggedPerms -contains 'debugger') {
                    $risk = "Yuksek Risk"
                } elseif ($flaggedPerms.Count -gt 2) {
                    $risk = "Orta Risk"
                }

                $suspiciousNotes = New-Object System.Collections.Generic.List[string]

                # Deep Script Scan
                if ($DeepScriptScan) {
                    $jsFiles = Get-ChildItem -Path (Split-Path $mf.FullName -Parent) -Filter "*.js" -Recurse -ErrorAction SilentlyContinue
                    foreach ($js in $jsFiles) {
                        $scriptText = Get-Content -LiteralPath $js.FullName -Raw -ErrorAction SilentlyContinue
                        if ($scriptText) {
                            if ($scriptText.IndexOf('discord.com/api/webhooks', [StringComparison]::OrdinalIgnoreCase) -ge 0 -or
                                $scriptText.IndexOf('api.telegram.org/bot', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                                $suspiciousNotes.Add("Webhook/Telegram C2 iletisim izi ($($js.Name))")
                                $risk = "Kritik Tehdit"
                            }
                            if ($scriptText -like "*eval(atob(*") {
                                $suspiciousNotes.Add("Karartilmis eval/base64 yukleyici ($($js.Name))")
                                $risk = "Kritik Tehdit"
                            }
                        }
                    }
                }

                $findings.Add([pscustomobject]@{
                    Browser              = $b.Name
                    ExtensionName        = $extName
                    ExtensionId          = $extId
                    Version              = $version
                    RiskLevel            = $risk
                    HighRiskPermissions  = ($flaggedPerms -join ", ")
                    SuspiciousFindings   = ($suspiciousNotes -join "; ")
                })
            } catch { Write-KaanUiLog -Level "WARN" -Component "BrowserShield" -Message "Tarayici uzantisi ayristirilamadi; kayit atlandi: $($_.Exception.Message)" }
        }
    }

    # 2. Kisayol Arguman Enjeksiyon Denetimi
    if ($doAuditShortcuts) {
        $shortcutLocations = @(
            [Environment]::GetFolderPath([Environment+SpecialFolder]::Desktop),
            # CommonDesktopDirectory: "CommonDesktop" is no SpecialFolder value, it gave $null and
            # GetFolderPath threw, so every run with the default -AuditShortcuts stopped here
            [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonDesktopDirectory),
            [Environment]::GetFolderPath([Environment+SpecialFolder]::StartMenu),
            [Environment]::GetFolderPath([Environment+SpecialFolder]::CommonStartMenu),
            (Join-Path $appData 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar')
        ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_) }

        $browserExes = @('chrome.exe', 'msedge.exe', 'brave.exe', 'opera.exe', 'launcher.exe')
        $dangerousRegex = '(--remote-debugging-port|--disable-web-security|--load-extension|--user-data-dir\s*=\s*[\"''\w:\\\.\-_]+temp)'
        $regexOptions = [System.Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'

        $wscript = $null
        try {
            $wscript = New-Object -ComObject WScript.Shell
        } catch {
            $wscript = $null
        }

        if ($null -ne $wscript) {
            foreach ($loc in $shortcutLocations) {
                $lnkFiles = Get-ChildItem -Path $loc -Filter "*.lnk" -Recurse -ErrorAction SilentlyContinue
                foreach ($lnk in $lnkFiles) {
                    try {
                        $sc = $wscript.CreateShortcut($lnk.FullName)
                        $targetLeaf = Split-Path ([string]$sc.TargetPath) -Leaf
                        if ($browserExes -contains $targetLeaf) {
                            $scArgs = [string]$sc.Arguments
                            # CultureInvariant: under tr-TR an inline (?i) folds I to dotless i, and
                            # "--REMOTE-DEBUGGING-PORT" or "--DISABLE-WEB-SECURITY" went unseen
                            if ($scArgs -and [regex]::IsMatch($scArgs, $dangerousRegex, $regexOptions)) {
                                $findings.Add([pscustomobject]@{
                                    Browser              = $targetLeaf
                                    ExtensionName        = "Kisayol Enjeksiyonu ($($lnk.Name))"
                                    ExtensionId          = $lnk.FullName
                                    Version              = "N/A"
                                    RiskLevel            = "Kritik Tehdit"
                                    HighRiskPermissions  = "Shortcut Hijacking"
                                    SuspiciousFindings   = "Tehlikeli arguman tespit edildi: $scArgs"
                                })

                                if ($Harden -and -not $isDryRun) {
                                    $cleaned = [regex]::Replace($scArgs, '--remote-debugging-port(=|\s*)\d+', '', $regexOptions)
                                    $cleaned = [regex]::Replace($cleaned, '--disable-web-security', '', $regexOptions)
                                    $cleaned = [regex]::Replace($cleaned, '--load-extension=(?:"[^"]*"|''[^'']*''|\S+)', '', $regexOptions)
                                    $cleaned = [regex]::Replace($cleaned, '--user-data-dir=(?:"[^"]*"|''[^'']*''|\S+)', '', $regexOptions)
                                    $cleaned = [regex]::Replace($cleaned, '\s{2,}', ' ', $regexOptions)
                                    # The original goes on record first; without it the undo could not put a
                                    # developer's own debugging shortcut back, so the shortcut is left alone
                                    if (Save-KaanBrowserShortcutArguments -LinkPath $lnk.FullName -Arguments $scArgs) {
                                        $sc.Arguments = $cleaned.Trim()
                                        $sc.Save()
                                        Write-KaanUiLog -Level "SUCCESS" -Component "BrowserShield" -Message "Zararli kisayol argumani temizlendi: $($lnk.FullName)"
                                    } else {
                                        Write-KaanUiLog -Level "WARN" -Component "BrowserShield" -Message "Kisayolun ozgun argumanlari kaydedilemedi; kisayol degistirilmedi: $($lnk.FullName)"
                                    }
                                }
                            }
                        }
                    } catch {
                        Write-KaanUiLog -Level DEBUG -Component "BrowserShield" -Message "Suppressed error: $($_.Exception.Message)"
                    }
                }
            }
        }
    }

    # 3. App-Bound Encryption Ilke Denetimi
    $abePolicies = @(
        @{ Browser = "Google Chrome"; Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Name = "ApplicationBoundEncryptionEnabled" },
        @{ Browser = "Microsoft Edge"; Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Name = "ApplicationBoundEncryptionEnabled" },
        @{ Browser = "Brave Browser"; Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Name = "ApplicationBoundEncryptionEnabled" }
    )

    foreach ($p in $abePolicies) {
        $val = $null
        if (Test-Path -LiteralPath $p.Path) {
            $prop = Get-ItemProperty -LiteralPath $p.Path -Name $p.Name -ErrorAction SilentlyContinue
            if ($prop -and $null -ne $prop.$($p.Name)) { $val = [int]$prop.$($p.Name) }
        }
        if ($val -ne 1) {
            $findings.Add([pscustomobject]@{
                Browser              = $p.Browser
                ExtensionName        = "App-Bound Encryption Ilkesi"
                ExtensionId          = "$($p.Path)\$($p.Name)"
                Version              = "N/A"
                RiskLevel            = "Orta Risk"
                HighRiskPermissions  = "DPAPI Cerez Korumasi Eksik"
                SuspiciousFindings   = "App-Bound Encryption ilkesi etkin degil; stealer cerez dokumune karsi ilke sertlestirmesi onerilir."
            })
        }
    }

    # 4. Sertlestirme Modu (-Harden)
    if ($Harden) {
        Write-KaanUiLog -Level "INFO" -Component "BrowserShield" -Message "Tarayici App-Bound Encryption ilkeleri sertlestiriliyor..."
        $bundleValues = @(
            @{ Path = "HKLM:\SOFTWARE\Policies\Google\Chrome"; Name = "ApplicationBoundEncryptionEnabled"; Type = "DWord"; Value = 1 },
            @{ Path = "HKLM:\SOFTWARE\Policies\Microsoft\Edge"; Name = "ApplicationBoundEncryptionEnabled"; Type = "DWord"; Value = 1 },
            @{ Path = "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"; Name = "ApplicationBoundEncryptionEnabled"; Type = "DWord"; Value = 1 }
        )
        $hardenResult = Set-KaanPolicyBundle -BundleName "Browser_SessionShield" -Values $bundleValues -Component "BrowserShield" -DryRun:$isDryRun
        if ($hardenResult -is [bool] -and -not $hardenResult) {
            Write-KaanUiLog -Level "ERROR" -Component "BrowserShield" -Message "Tarayici oturum ve App-Bound Encryption kalkani uygulanamadi."
            return $false
        }
        if ($hardenResult) {
            Write-KaanUiLog -Level "SUCCESS" -Component "BrowserShield" -Message "Tarayici oturum ve App-Bound Encryption kalkani basariyla devreye alindi."
        }
    }

    $riskCount = @($findings | Where-Object { $_.RiskLevel -in @('Yuksek Risk', 'Kritik Tehdit') }).Count
    Write-KaanUiLog -Level $(if ($riskCount -gt 0) { "WARN" } else { "SUCCESS" }) -Component "BrowserShield" -Message ("Tarayici denetimi tamamlandi: Toplam {0} bulgu incelendi, Riskli: {1}" -f $findings.Count, $riskCount)

    return $findings.ToArray()
}