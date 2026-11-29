function Undo-KaanDiscordTokenProtector {
    <#
    .SYNOPSIS
        Invoke-KaanDiscordTokenProtector'in degistirdigi izinleri ve denetim ayarini geri yukler.
    .DESCRIPTION
        TokenProtector_*.json yedegindeki her klasorun DACL ve SACL'i (SDDL) aynen geri yazilir;
        miras yeniden acilir ve okuma denetim kurali kalkar. Klasor artik yoksa atlanir.

        'File System' denetim alt kategorisi yalniz koruyucu onu actiysa onceki degerine doner.
        Canary Sentry ayni alt kategoriye dayanir: onun yedegi duruyorsa (tuzaklar yerinde)
        denetim acik birakilir ve gunluge yazilir.

        Tum klasorler geri yuklenirse yedek '.restored' olarak emekliye ayrilir; aksi halde
        ikinci bir calistirma kalani bitirebilsin diye yerinde kalir.
    .PARAMETER DryRun
        Sistemi degistirmeden yapilacaklari gunluge yazar.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "Oturum anahtari korumasi geri aliniyor (DryRun=$isDryRun)..."

    # Only a backup with a trusted owner is read (Get-KaanTrustedBackupFile)
    $backupFile = Get-KaanTrustedBackupFile -Filter 'TokenProtector_*.json' -Component "TokenProtector"
    if (-not $backupFile) {
        Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "Oturum anahtari korumasi yedegi yok; koruma uygulanmamis, degistirilecek bir sey yok."
        return $true
    }

    try {
        $state = Get-Content -LiteralPath $backupFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "TokenProtector" -Message "Yedek okunamadi ($($backupFile.FullName)); hicbir sey degistirilmedi: $($_.Exception.Message)"
        return $false
    }

    # Canary Sentry's audit backup: the hardened vault, or the profile vault of an earlier deployment
    $canaryPlan = Get-KaanCanaryDecoyPlan
    $canaryNeedsAudit = @(@($canaryPlan.AuditBackupFile, $canaryPlan.LegacyAuditBackupFile) |
            Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) -and (Test-Path -LiteralPath $_ -PathType Leaf) }).Count -gt 0

    if ($isDryRun) {
        foreach ($entry in @($state.Folders)) {
            Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "[DryRun] Onceki izinler geri yuklenecek: $($entry.Folder)"
        }
        if ([bool]$state.AuditChanged -and -not $canaryNeedsAudit) {
            Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "[DryRun] Dosya sistemi denetimi onceki ayarina ($($state.AuditBefore)) dondurulecek."
        }
        return $true
    }

    # The SDDL is written with admin rights: only to the folders the protector itself targets, never
    # to a folder a modified backup names
    $targetFolders = @(Get-KaanTokenProtectorTarget | ForEach-Object { [string]$_.Folder })
    $failed = 0
    foreach ($entry in @($state.Folders)) {
        $folder = [string]$entry.Folder
        if ([string]::IsNullOrWhiteSpace($folder) -or -not (Test-Path -LiteralPath $folder -PathType Container)) { continue }
        $isKnownTarget = ($targetFolders | Where-Object { [string]::Equals($_, $folder, [StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
        $isPortableTdata = ([string]$entry.App -eq 'Telegram Portable') -and ([string]::Equals([System.IO.Path]::GetFileName($folder.TrimEnd('\', '/')), 'tdata', [StringComparison]::OrdinalIgnoreCase))
        if (-not $isKnownTarget -and -not $isPortableTdata) {
            Write-KaanUiLog -Level "WARN" -Component "TokenProtector" -Message "Koruyucunun hedefi olmayan klasor yedekte; izinleri yazilmadi: $folder"
            continue
        }
        try {
            $item = Get-Item -LiteralPath $folder -Force -ErrorAction Stop
            if ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                throw "klasor artik bir baglanti noktasi; izinler hedefine yazilmadi"
            }
            $sec = New-Object System.Security.AccessControl.DirectorySecurity
            $sec.SetSecurityDescriptorSddlForm([string]$entry.Sddl, [System.Security.AccessControl.AccessControlSections]'Access, Audit')
            Set-KaanTokenProtectorSecurity -Folder $folder -Security $sec
            Write-KaanUiLog -Level "SUCCESS" -Component "TokenProtector" -Message "$($entry.App): onceki izinler geri yuklendi."
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "TokenProtector" -Message "$($entry.App) izinleri geri yuklenemedi ($folder): $($_.Exception.Message)"
        }
    }

    if ([bool]$state.AuditChanged) {
        if ($canaryNeedsAudit) {
            Write-KaanUiLog -Level "INFO" -Component "TokenProtector" -Message "Canary Sentry tuzaklari dosya sistemi denetimine dayandigi icin denetim acik birakildi."
        } elseif (-not (Set-KaanFileSystemAuditSetting -Value ([int]$state.AuditBefore) -Component "TokenProtector")) {
            $failed++
        }
    }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "TokenProtector" -Message "Oturum anahtari korumasi tam geri alinamadi ($failed hata); yedek korunuyor: $($backupFile.FullName)"
        return $false
    }

    Set-KaanBackupFileRestored -Path $backupFile.FullName -Component "TokenProtector" | Out-Null
    Write-KaanUiLog -Level "SUCCESS" -Component "TokenProtector" -Message "Oturum anahtari korumasi geri alindi; izinler ve denetim ayari onceki haline dondu."
    return $true
}
