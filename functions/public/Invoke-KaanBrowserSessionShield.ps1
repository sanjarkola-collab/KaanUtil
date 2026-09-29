function Invoke-KaanBrowserSessionShield {
    <#
    .SYNOPSIS
        Performs deep security audits of installed browser extensions, permissions, and session protection.
    .DESCRIPTION
        Chromium tabanli tarayici profillerini tarar: Google Chrome, Microsoft Edge, Brave ve Opera GX.

        KAPSAM SINIRI: Mozilla Firefox TARANMAZ. Firefox eklentileri .xpi arsivi
        olarak saklandigi icin buradaki "Extensions\*\*\manifest.json" deseni
        Firefox'ta calismaz. Onceki aciklama Firefox'u taradigini soyluyordu;
        kullanicinin denetlenmedigi halde denetlendigini sanmasi, denetimin hic
        yapilmamasindan daha risklidir.
        Analyzes extension manifests for high-risk permissions (webRequestBlocking, debugger, cookies, <all_urls>)
        and scans background scripts for credential/session token stealing patterns.
    .PARAMETER DeepScriptScan
        If specified, performs heuristic static analysis across extension JavaScript files.
    .OUTPUTS
        [pscustomobject[]] Browser, ExtensionName, ExtensionId, Version, RiskLevel, HighRiskPermissions, SuspiciousFindings
    #>
    [CmdletBinding()]
    param(
        [switch]$DeepScriptScan
    )

    Write-KaanUiLog -Level "INFO" -Component "BrowserShield" -Message "Tarayici eklentileri ve oturum guvenligi denetimi baslatiliyor..."

    $findings = New-Object System.Collections.Generic.List[psobject]
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)

    $browserPaths = @(
        @{ Name = "Google Chrome"; Path = "$localAppData\Google\Chrome\User Data" },
        @{ Name = "Microsoft Edge"; Path = "$localAppData\Microsoft\Edge\User Data" },
        @{ Name = "Brave Browser"; Path = "$localAppData\BraveSoftware\Brave-Browser\User Data" },
        # Opera GX de Chromium tabanlidir; mevcut desen oldugu gibi calisir.
        @{ Name = "Opera GX"; Path = "$appData\Opera Software\Opera GX Stable" }
    )

    $dangerousPerms = @('webRequestBlocking', 'debugger', 'proxy', 'cookies', '<all_urls>', '*://*/*', 'clipboardRead', 'nativeMessaging')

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
                            # OrdinalIgnoreCase: tr-TR'de -like 'DISCORD.COM' / 'API.TELEGRAM.ORG' yazimini kaciriyordu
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

    $riskCount = @($findings | Where-Object { $_.RiskLevel -in @('Yuksek Risk', 'Kritik Tehdit') }).Count
    Write-KaanUiLog -Level $(if ($riskCount -gt 0) { "WARN" } else { "SUCCESS" }) -Component "BrowserShield" -Message ("Tarayici denetimi tamamlandi: Toplam {0} eklenti incelendi, Riskli: {1}" -f $findings.Count, $riskCount)

    return $findings.ToArray()
}