function Install-KaanCanaryDecoys {
    <#
    .SYNOPSIS
        Ransomware ve InfoStealer zararlılarına karşı sahte bal küpü (Canary Decoy) dosyalarını yerleştirir.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Canary" -Message "Canary bal küpü (Honeypot) tuzakları yerleştiriliyor..."

    $userProfile = [System.Environment]::GetFolderPath([System.Environment+SpecialFolder]::UserProfile)
    $decoyDir = Join-Path $userProfile ".kaan_canary_vault"

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Canary" -Message "[DryRun] Tuzak dizini ($decoyDir) ve sahte dosyalar oluşturulacak."
        return $true
    }

    try {
        if (-not (Test-Path $decoyDir)) {
            $dirInfo = New-Item -Path $decoyDir -ItemType Directory -Force
            $dirInfo.Attributes = [System.IO.FileAttributes]::Hidden
        }

        # Sahte tuzak dosyaları
        $decoys = @{
            "passwords_backup.kdbx" = "SECURECORE_CANARY_HONEYPOT_HEADER_V1"
            "metamask_recovery_phrase.txt" = "abandon ability able about above absent absorb abstract absurd abuse access accident"
            "financial_report_2026.docx" = "CONFIDENTIAL_FINANCIAL_DECOY_CONTENT"
            "chrome_honeytoken_session.dat" = "CANARY_TOKEN_TRAP_CHROME_SESSION_VAULT"
            "metamask_extension_vault.json" = '{"vault":"{\"data\":\"canary_honeytoken_seed\"}"}'
        }

        $manifestList = @()
        foreach ($df in $decoys.Keys) {
            $filePath = Join-Path $decoyDir $df
            [System.IO.File]::WriteAllText($filePath, $decoys[$df], [System.Text.Encoding]::UTF8)
            $hash = (Get-FileHash -LiteralPath $filePath -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
            $manifestList += [pscustomobject]@{
                Name = $df
                Path = $filePath
                Hash = $hash
            }
        }

        # Tarayici Sahte Bal Kupu Cerez Tuzaklari (Chrome, Edge, Brave)
        $browserDecoyTargets = @(
            "AppData\Local\Google\Chrome\User Data\Default\Network",
            "AppData\Local\Microsoft\Edge\User Data\Default\Network",
            "AppData\Local\BraveSoftware\Brave-Browser\User Data\Default\Network"
        )
        foreach ($bTarget in $browserDecoyTargets) {
            $targetDir = Join-Path $userProfile $bTarget
            if (-not (Test-Path -LiteralPath $targetDir)) {
                New-Item -Path $targetDir -ItemType Directory -Force | Out-Null
                $honeyCookies = Join-Path $targetDir "Cookies"
                if (-not (Test-Path -LiteralPath $honeyCookies)) {
                    [System.IO.File]::WriteAllText($honeyCookies, "CANARY_HONEYTOKEN_COOKIE_STORE", [System.Text.Encoding]::UTF8)
                    $cHash = (Get-FileHash -LiteralPath $honeyCookies -Algorithm SHA256 -ErrorAction SilentlyContinue).Hash
                    $manifestList += [pscustomobject]@{
                        Name = "Cookies ($bTarget)"
                        Path = $honeyCookies
                        Hash = $cHash
                    }
                }
            }
        }

        # Butunluk Takip Manifestosu (StealerHunter aktif karsilastirmasi icin)
        $manifestPath = Join-Path $decoyDir "canary_manifest.json"
        $manifestList | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

        # Windows Guvenlik Olayi (Event ID 4663 - File System Object Access) Denetimini Etkinlestir
        try {
            $auditpolExe = Join-Path $env:SystemRoot "System32\auditpol.exe"
            if (Test-Path -LiteralPath $auditpolExe) {
                & $auditpolExe /set /subcategory:"File System" /success:enable /failure:enable 2>$null | Out-Null
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "Canary" -Message "AuditPol nesne erisim denetimi atlandi: $($_.Exception.Message)"
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "Canary" -Message "Canary bal kupu tuzaklari (KDBX, Cuzdan, Tarayici Honeytokenlari) basariyla aktif edildi: $decoyDir"
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Canary" -Message "Canary kurulum hatası: $($_.Exception.Message)"
        return $false
    }
}
