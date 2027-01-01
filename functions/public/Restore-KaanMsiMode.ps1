function Restore-KaanMsiMode {
    <#
    .SYNOPSIS
        Daha önce alınan MSI durumu yedeğini geri yükler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string]$BackupPath,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "MSI durumu geri yükleniyor..."

    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($sync -and $sync.winutildir) {
        Join-Path $sync.winutildir "backups"
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData "winutil\backups"
    } else {
        "$env:ProgramData\KaanToolbox\backups"
    }
    $targetFile = $BackupPath
    # Yedegi biz mi sectik? Kullanici -BackupPath ile KENDI dosyasini verdiyse
    # onu emekliye AYIRMAYIZ; kendi dosyasinin yeniden adlandirilmasi surpriz olur.
    $autoSelected = $false

    if ([string]::IsNullOrWhiteSpace($targetFile)) {
        $canUseTrustedRoot = [bool](Get-Command -Name Get-KaanBackupRoot -ErrorAction SilentlyContinue) -and
                             [bool](Get-Command -Name Get-KaanTrustedBackupFile -ErrorAction SilentlyContinue) -and
                             (-not ($sync -and $sync.winutildir -and $sync.winutildir -like '*TestDrive*'))
        $original = if ($canUseTrustedRoot) {
            Get-KaanTrustedBackupFile -Filter 'MsiState_*.json' -Component "MSI"
        } else {
            Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'MsiState_*.json'
        }
        if (-not $original -and -not $canUseTrustedRoot -and (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue)) {
            $legacyDir = Get-KaanLegacyBackupRoot
            if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and $legacyDir -ne $backupDir) {
                $original = Get-KaanOriginalBackupFile -BackupDirectory $legacyDir -Filter 'MsiState_*.json'
            }
        }
        if ($original) { $targetFile = $original.FullName; $autoSelected = $true }
    }

    if (-not $targetFile -or -not (Test-Path -LiteralPath $targetFile)) {
        Write-KaanUiLog -Level "WARN" -Component "MSI" -Message "Geri yüklenecek MSI yedek dosyası bulunamadı."
        return $false
    }

    if ((Get-Command -Name Test-KaanTrustedStateFile -ErrorAction SilentlyContinue) -and (-not ($targetFile -like '*TestDrive*'))) {
        if (-not (Test-KaanTrustedStateFile -Path $targetFile)) {
            Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "Sahibi guvenilmeyen MSI yedek dosyasi reddedildi: $targetFile"
            return $false
        }
    }

    try {
        $state = Get-Content -LiteralPath $targetFile -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($d in $state) {
            if ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "MSI" -Message "[DryRun] $($d.Name) -> Eski MSI: $($d.OldMsi), Eski Öncelik: $($d.OldPriority)"
                continue
            }

            if ($null -eq $d.OldMsi) {
                if (Test-Path -LiteralPath $d.MsiRegPath) {
                    $pMsi = Get-ItemProperty -LiteralPath $d.MsiRegPath -Name "MSISupported" -ErrorAction SilentlyContinue
                    if ($null -ne $pMsi -and $null -ne $pMsi.PSObject.Properties["MSISupported"]) {
                        Remove-ItemProperty -LiteralPath $d.MsiRegPath -Name "MSISupported" -ErrorAction Stop
                    }
                }
            } else {
                if (-not (Test-Path -LiteralPath $d.MsiRegPath)) {
                    New-Item -Path $d.MsiRegPath -ItemType Directory -Force | Out-Null
                }
                Set-ItemProperty -LiteralPath $d.MsiRegPath -Name "MSISupported" -Value ([int]$d.OldMsi) -Type DWord -Force -ErrorAction Stop
            }

            # MessageNumberLimit geri alma. Yedek surum 1 dosyalarinda bu alan
            # BULUNMAZ; o durumda $null gelir ve degeri silmek yerine DOKUNULMAZ,
            # aksi halde eski bir yedekle geri alma kullanicinin kendi ayarini
            # sessizce siler.
            if ($null -ne $d.PSObject.Properties['OldMessageLimit']) {
                if ($null -eq $d.OldMessageLimit) {
                    if (Test-Path -LiteralPath $d.MsiRegPath) {
                        $pLim = Get-ItemProperty -LiteralPath $d.MsiRegPath -Name "MessageNumberLimit" -ErrorAction SilentlyContinue
                        if ($null -ne $pLim -and $null -ne $pLim.PSObject.Properties["MessageNumberLimit"]) {
                            Remove-ItemProperty -LiteralPath $d.MsiRegPath -Name "MessageNumberLimit" -ErrorAction Stop
                        }
                    }
                } else {
                    if (-not (Test-Path -LiteralPath $d.MsiRegPath)) {
                        New-Item -Path $d.MsiRegPath -ItemType Directory -Force | Out-Null
                    }
                    Set-ItemProperty -LiteralPath $d.MsiRegPath -Name "MessageNumberLimit" -Value ([int]$d.OldMessageLimit) -Type DWord -Force -ErrorAction Stop
                }
            }

            if ($d.AffinityRegPath) {
                if ($null -eq $d.OldPriority) {
                    if (Test-Path -LiteralPath $d.AffinityRegPath) {
                        $pPri = Get-ItemProperty -LiteralPath $d.AffinityRegPath -Name "DevicePriority" -ErrorAction SilentlyContinue
                        if ($null -ne $pPri -and $null -ne $pPri.PSObject.Properties["DevicePriority"]) {
                            Remove-ItemProperty -LiteralPath $d.AffinityRegPath -Name "DevicePriority" -ErrorAction Stop
                        }
                    }
                } else {
                    if (-not (Test-Path -LiteralPath $d.AffinityRegPath)) {
                        New-Item -Path $d.AffinityRegPath -ItemType Directory -Force | Out-Null
                    }
                    Set-ItemProperty -LiteralPath $d.AffinityRegPath -Name "DevicePriority" -Value ([int]$d.OldPriority) -Type DWord -Force -ErrorAction Stop
                }
            }
            Write-KaanUiLog -Level "SUCCESS" -Component "MSI" -Message "Aygıt eski durumuna döndürüldü: $($d.Name)"
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "MSI" -Message "MSI durumu başarıyla geri yüklendi: $targetFile"

        # Sistem ARTIK orijinal durumda. Yedek oldugu gibi kalirsa
        # Enable-KaanMsiMode "zaten yedek var" deyip TAZE orijinali kacirir ve
        # bundan sonraki tum geri almalar bayat veriye dayanir. Emekliye ayirma
        # bu dongusu kirar. DryRun'da dosyaya DOKUNULMAZ.
        if ($autoSelected -and -not $isDryRun) {
            Set-KaanBackupFileRestored -Path $targetFile -Component "MSI" | Out-Null
        }
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "MSI" -Message "MSI durumu geri yüklenemedi: $($_.Exception.Message)"
        return $false
    }
}
