function Invoke-KaanCanarySentry {
    <#
    .SYNOPSIS
        Places decoy files where InfoStealers look and makes Windows log every read of them.
    .DESCRIPTION
        The decoys go to the paths RedLine, Vidar and Lumma read (Telegram tdata, Exodus,
        Electrum and Atomic wallets, Chrome, Brave, Yandex and Opera cookie stores); the list
        is in Get-KaanCanaryDecoyPlan. A decoy is planted only for a program that is not
        installed, so no real profile, cookie database or wallet is touched.

        Each decoy gets an audit rule (SACL: Everyone, ReadData/WriteData/Delete, success),
        and the 'File System' audit subcategory is switched on for success, so every open
        of a decoy writes Security event 4663 with the process that opened it.
        Invoke-KaanStealerHunter reports those events, and reports a decoy that was deleted
        or changed. The audit setting that was there before is saved first; if it cannot be
        read and saved, nothing is changed.

        Installing one of these programs later can make it find a decoy in its folder:
        run -Decommission first.
    .PARAMETER DeployDecoys
        Places the decoys, sets their audit rules and switches on file system auditing.
    .PARAMETER Decommission
        Removes the decoys and the folders created for them, and restores the audit setting.
        Only a file at one of Get-KaanCanaryDecoyPlan's paths, with no junction on the way and
        the size and write time it had when placed, is deleted; a changed file (a program
        installed since) is left with a warning. Only empty parent folders of a decoy below the
        profile folder are removed. The audit setting comes only from a backup with a trusted owner.
    .PARAMETER Status
        Reports which decoys are in place and which carry an audit rule.
    .PARAMETER DryRun
        Lists what would be done without touching files or the audit policy.
    .EXAMPLE
        Invoke-KaanCanarySentry -DeployDecoys
    .EXAMPLE
        Invoke-KaanCanarySentry -Decommission
    #>
    [CmdletBinding()]
    param(
        [switch]$DeployDecoys,
        [switch]$Decommission,
        [switch]$Status,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $plan = Get-KaanCanaryDecoyPlan
    # 'File System' audit subcategory. The GUID works on every display language; the name
    # is 'Dosya Sistemi' on Turkish Windows.
    $fileSystemAuditGuid = '{0CCE921D-69AE-11D9-BED3-505054503030}'
    $auditpolExe = Join-Path $env:SystemRoot 'System32\auditpol.exe'
    # Decoys from the version that kept them in the vault or in browser folders; only a file
    # holding one of these markers is deleted, never a real cookie store
    $legacyMarkers = @('KAANUTIL_CANARY_SENTINEL', 'CANARY_HONEYTOKEN', 'SECURECORE_CANARY', 'CONFIDENTIAL_FINANCIAL_DECOY', 'canary_honeytoken', 'abandon ability able')

    $readManifest = {
        param([string]$File)
        if ([string]::IsNullOrWhiteSpace($File) -or -not (Test-Path -LiteralPath $File -PathType Leaf)) { return @() }
        $text = Get-Content -LiteralPath $File -Raw -Encoding UTF8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($text)) { return @() }
        # Windows PowerShell 5.1 returns a JSON array as one object; unroll it
        return @(($text | ConvertFrom-Json -ErrorAction Stop) | ForEach-Object { $_ })
    }
    # The manifest in the hardened vault, or the one an earlier version kept in the user profile
    $currentManifestFile = if (Test-Path -LiteralPath $plan.ManifestFile -PathType Leaf) { $plan.ManifestFile } else { $plan.LegacyManifestFile }

    # Only these paths are ever deleted: whatever a manifest says, a decoy is one of the plan's paths
    $decoyByPath = New-Object 'System.Collections.Generic.Dictionary[string,object]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($d in @($plan.Decoys)) { $decoyByPath[[string]$d.Path] = $d }
    $getDecoyRoot = {
        param($Decoy)
        if ($Decoy.PSObject.Properties['Root'] -and -not [string]::IsNullOrWhiteSpace([string]$Decoy.Root)) { return ([string]$Decoy.Root).TrimEnd('\') }
        return (Split-Path -Parent ([string]$Decoy.AppRoot))
    }
    # A junction between the profile folder and the decoy would point the delete somewhere else
    $hasReparsePoint = {
        param([string]$Path, [string]$StopAt)
        $probe = $Path
        while (-not [string]::IsNullOrWhiteSpace($probe) -and $probe.Length -gt $StopAt.Length) {
            if (Test-Path -LiteralPath $probe) {
                if ([bool]((Get-Item -LiteralPath $probe -Force -ErrorAction Stop).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { return $true }
            }
            $probe = Split-Path -Parent $probe
        }
        return $false
    }
    # Invoke-KaanDiscordTokenProtector switches the same subcategory on and saves the setting from
    # before it. While its protection is applied and it made that change, its AuditBefore is the
    # real original (the current setting is its own); otherwise $null.
    $readTokenProtectorAudit = {
        $file = Get-KaanTrustedBackupFile -Filter 'TokenProtector_*.json' -Component "CanarySentry"
        if (-not $file) { return $null }
        try { $state = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop } catch { return $null }
        if (-not [bool]$state.AuditChanged -or [string]$state.AuditBefore -notmatch '^[0-3]$') { return $null }
        return [int]$state.AuditBefore
    }
    # 0-3 from a backup file, or $null; a missing value must not read as 0
    $readAuditBackup = {
        param([string]$File)
        try { $raw = [string](Get-Content -LiteralPath $File -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop).SettingValue } catch { return $null }
        if ($raw -match '^[0-3]$') { return [int]$raw }
        return $null
    }

    # 0 no auditing, 1 success, 2 failure, 3 both: the 'Setting Value' auditpol writes
    $readAuditSetting = {
        $res = Invoke-KaanNativeTool -FilePath $auditpolExe -Arguments @('/get', "/subcategory:$fileSystemAuditGuid", '/r') -Component 'CanarySentry' -What 'Dosya sistemi denetim ayarini okuma'
        if (-not $res.Success) { return $null }
        foreach ($line in @(([string]$res.Output) -split "`r?`n")) {
            if ($line.IndexOf($fileSystemAuditGuid, [StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
            $value = ($line -split ',')[-1].Trim()
            if ($value -match '^[0-3]$') { return [int]$value }
        }
        return $null
    }

    $setAuditSetting = {
        param([int]$Value)
        $success = if ($Value -band 1) { 'enable' } else { 'disable' }
        $failure = if ($Value -band 2) { 'enable' } else { 'disable' }
        $res = Invoke-KaanNativeTool -FilePath $auditpolExe -Arguments @('/set', "/subcategory:$fileSystemAuditGuid", "/success:$success", "/failure:$failure") -Component 'CanarySentry' -What "Dosya sistemi denetimi (success=$success, failure=$failure)"
        return [bool]$res.Success
    }

    # Adds an audit rule and reads it back; the Audit section needs SeSecurityPrivilege, which
    # .NET enables itself for an elevated caller
    $addAuditRule = {
        param([string]$Path)
        $fileInfo = [System.IO.FileInfo]::new($Path)
        $sections = [System.Security.AccessControl.AccessControlSections]::Audit
        $isCore = $PSVersionTable.PSVersion.Major -ge 6
        $security = if ($isCore) { [System.IO.FileSystemAclExtensions]::GetAccessControl($fileInfo, $sections) } else { $fileInfo.GetAccessControl($sections) }
        $everyone = New-Object System.Security.Principal.SecurityIdentifier([System.Security.Principal.WellKnownSidType]::WorldSid, $null)
        $rights = [System.Security.AccessControl.FileSystemRights]'ReadData, WriteData, Delete'
        $rule = New-Object System.Security.AccessControl.FileSystemAuditRule($everyone, $rights, [System.Security.AccessControl.AuditFlags]::Success)
        $security.AddAuditRule($rule)
        if ($isCore) { [System.IO.FileSystemAclExtensions]::SetAccessControl($fileInfo, $security) } else { $fileInfo.SetAccessControl($security) }

        $check = if ($isCore) { [System.IO.FileSystemAclExtensions]::GetAccessControl($fileInfo, $sections) } else { $fileInfo.GetAccessControl($sections) }
        return (@($check.GetAuditRules($true, $false, [System.Security.Principal.SecurityIdentifier])).Count -gt 0)
    }

    if ($Decommission) {
        Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "Canary tuzaklari kaldiriliyor (DryRun=$isDryRun)..."
        $manifest = [System.Collections.Generic.List[object]]::new()
        foreach ($file in @($plan.ManifestFile, $plan.LegacyManifestFile)) {
            if ([string]::IsNullOrWhiteSpace($file) -or -not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
            if (-not (Test-KaanTrustedStateFile -Path $file)) {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Canary manifestinin sahibi guvenilir degil ($file); yalniz plandaki tuzak yollarinda, boyutu ve yazma zamani tutan dosyalar silinir."
            }
            try { $entries = @(& $readManifest $file) } catch {
                Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Canary manifesti okunamadi; hangi dosyalarin tuzak oldugu bilinmedigi icin hicbir sey silinmedi: $($_.Exception.Message)"
                return $false
            }
            foreach ($entry in $entries) {
                if (-not ($manifest | Where-Object { [string]::Equals([string]$_.Path, [string]$entry.Path, [StringComparison]::OrdinalIgnoreCase) })) { $manifest.Add($entry) }
            }
        }
        $legacyFolders = @(@($plan.LegacyRoots) + @($plan.LegacyVaultDir) | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })

        $ok = $true
        foreach ($item in $manifest) {
            $path = [string]$item.Path
            if ([string]::IsNullOrWhiteSpace($path)) { continue }
            if (-not $decoyByPath.ContainsKey($path)) {
                # Old-layout decoys under the legacy folders go with those folders below
                if (-not ($legacyFolders | Where-Object { $path.StartsWith(([string]$_).TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) })) {
                    Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Tuzak planinda olmayan yol silinmedi: $path"
                }
                continue
            }
            $stopAt = & $getDecoyRoot $decoyByPath[$path]
            $redirected = $true
            try { $redirected = & $hasReparsePoint $path $stopAt } catch { $redirected = $true }
            if ($redirected) {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Tuzak yolunda baglanti noktasi (junction/symlink) var ya da okunamadi; hedefi baska bir yer olabilecegi icin silinmedi: $path"
                continue
            }
            $isCurrent = $null -ne $item.PSObject.Properties['CreatedDirs']
            if (Test-Path -LiteralPath $path -PathType Leaf) {
                if ($isCurrent) {
                    # Still the decoy: same size and write time as when it was placed. Otherwise a
                    # program installed since then wrote its own file there.
                    $file = Get-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
                    $unchanged = $null -ne $file -and $null -ne $item.Length -and $file.Length -eq [long]$item.Length -and
                        $file.LastWriteTimeUtc.ToString('o') -eq (ConvertTo-KaanRoundtripUtcText $item.LastWriteUtc)
                    if (-not $unchanged) {
                        Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Dosya tuzak yerlestirildiginden beri degismis (sonradan kurulan bir programin gercek dosyasi olabilir); silinmedi: $path"
                        continue
                    }
                } else {
                    $head = try { [IO.File]::ReadAllText($path) } catch { '' }
                    $isOurs = $false
                    foreach ($marker in $legacyMarkers) { if ($head.IndexOf($marker, [StringComparison]::Ordinal) -ge 0) { $isOurs = $true; break } }
                    if (-not $isOurs) {
                        Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Tuzak isaretini tasimayan dosya silinmedi: $path"
                        continue
                    }
                }
                if ($isDryRun) {
                    Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Silinecek tuzak: $path"
                } else {
                    try { Remove-Item -LiteralPath $path -Force -ErrorAction Stop } catch {
                        Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Tuzak silinemedi ($path): $($_.Exception.Message)"
                        $ok = $false
                    }
                }
            }
            # Deepest first, only the decoy's own parent folders below the profile folder, and only
            # while empty: a program installed since then keeps its files
            foreach ($dir in @($item.CreatedDirs | Sort-Object { ([string]$_).Length } -Descending)) {
                $dir = ([string]$dir).TrimEnd('\')
                if ([string]::IsNullOrWhiteSpace($dir)) { continue }
                if ($dir.Length -le $stopAt.Length -or -not $path.StartsWith($dir + '\', [StringComparison]::OrdinalIgnoreCase)) {
                    Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Tuzagin ust klasoru olmayan kayit silinmedi: $dir"
                    continue
                }
                if (-not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
                if ($null -ne (Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue | Select-Object -First 1)) { continue }
                if ($isDryRun) { Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Silinecek bos klasor: $dir"; continue }
                # Not recursive: a folder that is no longer empty fails instead of losing its files
                try { [System.IO.Directory]::Delete($dir, $false) } catch { Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Klasor kaldirilamadi ($dir): $($_.Exception.Message)" }
            }
        }

        foreach ($legacyRoot in $plan.LegacyRoots) {
            if (-not (Test-Path -LiteralPath $legacyRoot)) { continue }
            if ($isDryRun) { Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Eski tuzak klasoru silinecek: $legacyRoot"; continue }
            # .NET removes a junction without following it; Remove-Item -Recurse on Windows PowerShell 5.1 can follow it
            try { [System.IO.Directory]::Delete($legacyRoot, $true) } catch {
                Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Eski tuzak klasoru kaldirilamadi ($legacyRoot): $($_.Exception.Message)"
                $ok = $false
            }
        }

        # Another user's decoys (their manifest in the shared vault) still rely on auditing
        $otherManifests = @()
        if (Test-Path -LiteralPath $plan.VaultDir -PathType Container) {
            $ownManifest = [IO.Path]::GetFullPath($plan.ManifestFile)
            $otherManifests = @(Get-ChildItem -LiteralPath $plan.VaultDir -Filter 'canary_manifest_*.json' -File -ErrorAction SilentlyContinue |
                    Where-Object { -not [string]::Equals($_.FullName, $ownManifest, [StringComparison]::OrdinalIgnoreCase) })
        }

        # The audit setting is restored only from a backup with a trusted owner
        $auditSource = $null
        $auditUntrusted = $false
        foreach ($file in @($plan.AuditBackupFile, $plan.LegacyAuditBackupFile)) {
            if ([string]::IsNullOrWhiteSpace($file) -or -not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
            if (Test-KaanTrustedStateFile -Path $file) { $auditSource = $file; break }
            Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Sahibi guvenilmeyen denetim ayari yedegi yok sayildi: $file"
            $auditUntrusted = $true
        }
        $tokenProtectorAudit = & $readTokenProtectorAudit
        if ($otherManifests.Count -gt 0) {
            Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "Baska bir kullanicinin Canary tuzaklari dosya sistemi denetimine dayandigi icin denetim acik birakildi."
        } elseif ($null -ne $tokenProtectorAudit) {
            # Undo-KaanDiscordTokenProtector puts back its AuditBefore once this backup is gone
            Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "Oturum anahtari korumasi da dosya sistemi denetimine dayaniyor; denetim acik birakildi, onceki ayari ($tokenProtectorAudit) onun geri almasi yukler."
        } elseif ($auditSource) {
            $original = & $readAuditBackup $auditSource
            if ($null -eq $original) {
                Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Denetim ayari yedegi okunamadi: $auditSource. Dosya sistemi denetimi elle geri alinmali."
                $ok = $false
            } elseif ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Dosya sistemi denetimi onceki ayarina ($original) dondurulecek."
            } elseif (-not (& $setAuditSetting $original)) {
                $ok = $false
            }
        } elseif ($auditUntrusted) {
            Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Denetim ayari yedegi guvenilir degil; dosya sistemi denetimi elle geri alinmali (auditpol /set /subcategory:$fileSystemAuditGuid)."
            $ok = $false
        }

        if ($isDryRun) { return $true }
        if (-not $ok) {
            # The records stay so a second run can finish the restore
            Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Canary tuzaklari tam kaldirilamadi; kayitlar $($plan.VaultDir) icinde birakildi."
            return $false
        }
        $records = @($plan.ManifestFile)
        if ($otherManifests.Count -eq 0) { $records += $plan.AuditBackupFile }
        foreach ($record in $records) {
            if (Test-Path -LiteralPath $record -PathType Leaf) {
                try { Remove-Item -LiteralPath $record -Force -ErrorAction Stop } catch {
                    Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Canary kaydi kaldirilamadi ($record): $($_.Exception.Message)"
                }
            }
        }
        if (-not [string]::IsNullOrWhiteSpace($plan.LegacyVaultDir) -and (Test-Path -LiteralPath $plan.LegacyVaultDir)) {
            # .NET removes a junction without following it
            try { [System.IO.Directory]::Delete($plan.LegacyVaultDir, $true) } catch {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Eski Canary kayit klasoru kaldirilamadi ($($plan.LegacyVaultDir)): $($_.Exception.Message)"
            }
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "CanarySentry" -Message "Canary tuzaklari kaldirildi ve dosya sistemi denetimi onceki ayarina dondu."
        return $true
    }

    if ($DeployDecoys -or -not $Status) {
        Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "Canary tuzaklari yerlestiriliyor (DryRun=$isDryRun)..."
        # -Decommission deletes files as administrator from these records: the vault is locked down
        # before they are read or written, and a record planted before that is set aside
        if (-not $isDryRun) {
            if ((Set-KaanSecureDirectory -Path $plan.VaultDir -Component "CanarySentry") -ne $true) {
                Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Canary kayit klasoru sertlestirilemedi; tuzak yerlestirilmedi: $($plan.VaultDir)"
                return $false
            }
            try {
                foreach ($record in @($plan.ManifestFile, $plan.AuditBackupFile)) {
                    if ((Test-Path -LiteralPath $record -PathType Leaf) -and -not (Test-KaanTrustedStateFile -Path $record)) {
                        $aside = "{0}.untrusted-{1}" -f (Split-Path -Leaf $record), (Get-Date -Format 'yyyyMMddHHmmss')
                        Rename-Item -LiteralPath $record -NewName $aside -ErrorAction Stop
                        Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Sahibi guvenilmeyen Canary kaydi kenara alindi: $aside"
                    }
                }
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Guvenilmeyen Canary kaydi kenara alinamadi; tuzak yerlestirilmedi: $($_.Exception.Message)"
                return $false
            }
        }
        $existing = @()
        if (Test-Path -LiteralPath $currentManifestFile -PathType Leaf) {
            if (Test-KaanTrustedStateFile -Path $currentManifestFile) {
                try { $existing = @(& $readManifest $currentManifestFile) } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Mevcut Canary manifesti okunamadi; uzerine yazilmadi: $($_.Exception.Message)"
                    return $false
                }
            } else {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Sahibi guvenilmeyen Canary manifesti yok sayildi: $currentManifestFile"
            }
        }
        $existingPaths = @($existing | ForEach-Object { [string]$_.Path })

        # A folder that exists belongs to an installed program, unless an earlier run made it
        $targets = @($plan.Decoys | Where-Object { $existingPaths -contains $_.Path -or -not (Test-Path -LiteralPath $_.AppRoot) })
        foreach ($skipped in @($plan.Decoys | Where-Object { $targets -notcontains $_ })) {
            Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "$($skipped.Name) kurulu; gercek dosyalarina dokunulmadi ($($skipped.AppRoot))."
        }
        if ($targets.Count -eq 0) {
            Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Tuzak yerlestirilmedi: planlanan tum programlar bu sistemde kurulu ve gercek dosyalarina tuzak yazilmaz."
            return $false
        }

        if ($isDryRun) {
            foreach ($t in $targets) { Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Tuzak ve okuma denetimi kurali: $($t.Path)" }
            Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Dosya sistemi denetimi (basari) acilacak; onceki ayar $($plan.AuditBackupFile) dosyasina yedeklenecek."
            return $true
        }

        # Rule 4: the audit setting is saved before it changes, and the first saved one is kept
        try {
            if (-not (Test-Path -LiteralPath $plan.AuditBackupFile -PathType Leaf)) {
                # An earlier deployment (profile vault) saved the setting from before it
                $original = $null
                if ((Test-Path -LiteralPath $plan.LegacyAuditBackupFile -PathType Leaf) -and (Test-KaanTrustedStateFile -Path $plan.LegacyAuditBackupFile)) {
                    $original = & $readAuditBackup $plan.LegacyAuditBackupFile
                }
                if ($null -eq $original) { $original = & $readTokenProtectorAudit }
                if ($null -eq $original) { $original = & $readAuditSetting }
                if ($null -eq $original) {
                    Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Dosya sistemi denetim ayari okunamadi; geri alinamayacagi icin hicbir sey degistirilmedi (yonetici olarak calistirin)."
                    return $false
                }
                $backup = [pscustomobject]@{ Subcategory = $fileSystemAuditGuid; SettingValue = $original; SavedUtc = [DateTime]::UtcNow.ToString('o') }
                [IO.File]::WriteAllText($plan.AuditBackupFile, (ConvertTo-Json -InputObject $backup -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Denetim ayari yedeklenemedi; hicbir sey degistirilmedi: $($_.Exception.Message)"
            return $false
        }

        $auditOn = & $setAuditSetting 1
        if (-not $auditOn) {
            Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Dosya sistemi denetimi acilamadi; tuzaklarin okunmasi kaydedilmez, yalnizca silinmesi veya degismesi fark edilir."
        }

        $manifest = [System.Collections.Generic.List[object]]::new()
        $deployedUtc = [DateTime]::UtcNow.ToString('o')
        foreach ($t in $targets) {
            $previous = @($existing | Where-Object { [string]$_.Path -eq $t.Path }) | Select-Object -First 1
            $createdDirs = [System.Collections.Generic.List[string]]::new()
            if ($previous -and $previous.PSObject.Properties['CreatedDirs']) { foreach ($d in @($previous.CreatedDirs)) { $createdDirs.Add([string]$d) } }
            # A file already there is recorded only while it is still our decoy; a program installed
            # since the last run may have replaced it, and -Decommission deletes what is recorded
            $present = Get-Item -LiteralPath $t.Path -Force -ErrorAction SilentlyContinue
            if ($present -and -not ($previous -and $previous.PSObject.Properties['CreatedDirs'] -and $null -ne $previous.Length -and
                    $present.Length -eq [long]$previous.Length -and $present.LastWriteTimeUtc.ToString('o') -eq (ConvertTo-KaanRoundtripUtcText $previous.LastWriteUtc))) {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "$($t.Name): yoldaki dosya tuzak degil (gercek program dosyasi olabilir); dokunulmadi ve kaydedilmedi: $($t.Path)"
                continue
            }
            try {
                $dir = Split-Path -Parent $t.Path
                $missing = [System.Collections.Generic.List[string]]::new()
                $probe = $dir
                while (-not [string]::IsNullOrWhiteSpace($probe) -and -not (Test-Path -LiteralPath $probe)) {
                    $missing.Add($probe)
                    $probe = Split-Path -Parent $probe
                }
                foreach ($m in $missing) { if (-not $createdDirs.Contains($m)) { $createdDirs.Add($m) } }
                if ($missing.Count -gt 0) { $null = New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop }
                if (-not (Test-Path -LiteralPath $t.Path -PathType Leaf)) {
                    $bytes = New-Object byte[] 48
                    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
                    [IO.File]::WriteAllText($t.Path, [Convert]::ToBase64String($bytes), (New-Object System.Text.UTF8Encoding($false)))
                }
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Tuzak olusturulamadi ($($t.Path)): $($_.Exception.Message)"
                if ($createdDirs.Count -eq 0) { continue }
            }

            $audited = $false
            if ($auditOn -and (Test-Path -LiteralPath $t.Path -PathType Leaf)) {
                try { $audited = [bool](& $addAuditRule $t.Path) } catch {
                    Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Denetim kurali yazilamadi ($($t.Path)): $($_.Exception.Message)"
                }
            }

            $file = Get-Item -LiteralPath $t.Path -Force -ErrorAction SilentlyContinue
            $manifest.Add([pscustomobject]@{
                    Name         = $t.Name
                    Path         = $t.Path
                    Length       = if ($file) { $file.Length } else { $null }
                    LastWriteUtc = if ($file) { $file.LastWriteTimeUtc.ToString('o') } else { $null }
                    Audited      = $audited
                    DeployedUtc  = if ($previous -and $previous.DeployedUtc) { [string]$previous.DeployedUtc } else { $deployedUtc }
                    CreatedDirs  = $createdDirs.ToArray()
                })
        }

        # Entries from the older layout stay listed so -Decommission can still find them
        foreach ($old in $existing) {
            if ($null -eq $old.PSObject.Properties['CreatedDirs'] -and @($targets | ForEach-Object { $_.Path }) -notcontains [string]$old.Path) { $manifest.Add($old) }
        }

        try {
            # -InputObject keeps a one-item list a JSON array on Windows PowerShell 5.1
            [IO.File]::WriteAllText($plan.ManifestFile, (ConvertTo-Json -InputObject $manifest.ToArray() -Depth 4), (New-Object System.Text.UTF8Encoding($false)))
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Canary manifesti yazilamadi; tuzaklar izlenemez ve -Decommission bunlari bulamaz: $($_.Exception.Message)"
            return $false
        }

        $placed = @($manifest | Where-Object { $null -ne $_.Length }).Count
        $audits = @($manifest | Where-Object { $_.Audited }).Count
        if ($placed -eq 0) {
            Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Hicbir tuzak dosyasi olusturulamadi."
            return $false
        }
        $readNote = if ($audits -eq $placed) { "okunmalari Guvenlik olayi 4663 olarak kaydedilir" } elseif ($audits -gt 0) { "$audits tanesinin okunmasi olay 4663 olarak kaydedilir, digerlerinin yalnizca silinmesi veya degismesi fark edilir" } else { "okunmalari KAYDEDILMEZ (denetim kurali yazilamadi); yalnizca silinmesi veya degismesi fark edilir" }
        Write-KaanUiLog -Level "SUCCESS" -Component "CanarySentry" -Message "$placed tuzak yerlestirildi; $readNote. Sonuclari 'InfoStealer Taramasi' bildirir."
        return $true
    }

    # Status
    try { $manifest = @(& $readManifest $currentManifestFile) } catch { $manifest = @() }
    $present = @($manifest | Where-Object { Test-Path -LiteralPath ([string]$_.Path) -PathType Leaf })
    $report = [pscustomobject]@{
        Status         = if ($present.Count -gt 0) { "Tuzaklar yerlestirilmis" } else { "Tuzak yok" }
        TotalDecoys    = $manifest.Count
        ActiveDecoys   = $present.Count
        AuditedDecoys  = @($present | Where-Object { $_.Audited }).Count
        DecoyLocations = @($manifest | ForEach-Object { [string]$_.Path })
    }
    Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message ("Canary durumu: {0} ({1}/{2} yerinde, {3} tanesi okuma denetiminde)" -f $report.Status, $report.ActiveDecoys, $report.TotalDecoys, $report.AuditedDecoys)
    return $report
}
