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
        if (-not (Test-Path -LiteralPath $plan.ManifestFile -PathType Leaf)) { return @() }
        $text = Get-Content -LiteralPath $plan.ManifestFile -Raw -Encoding UTF8 -ErrorAction Stop
        if ([string]::IsNullOrWhiteSpace($text)) { return @() }
        # Windows PowerShell 5.1 returns a JSON array as one object; unroll it
        return @(($text | ConvertFrom-Json -ErrorAction Stop) | ForEach-Object { $_ })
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
        try { $manifest = & $readManifest } catch {
            Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Canary manifesti okunamadi; hangi dosyalarin tuzak oldugu bilinmedigi icin hicbir sey silinmedi: $($_.Exception.Message)"
            return $false
        }

        $ok = $true
        foreach ($item in $manifest) {
            $path = [string]$item.Path
            if ([string]::IsNullOrWhiteSpace($path)) { continue }
            $isCurrent = $null -ne $item.PSObject.Properties['CreatedDirs']
            if (Test-Path -LiteralPath $path -PathType Leaf) {
                if (-not $isCurrent) {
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
            # Deepest first, and only while empty: a program installed since then keeps its files
            foreach ($dir in @($item.CreatedDirs | Sort-Object { ([string]$_).Length } -Descending)) {
                if ([string]::IsNullOrWhiteSpace([string]$dir) -or -not (Test-Path -LiteralPath $dir -PathType Container)) { continue }
                if ($null -ne (Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue | Select-Object -First 1)) { continue }
                if ($isDryRun) { Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Silinecek bos klasor: $dir"; continue }
                try { Remove-Item -LiteralPath $dir -Force -ErrorAction Stop } catch { Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Klasor kaldirilamadi ($dir): $($_.Exception.Message)" }
            }
        }

        foreach ($legacyRoot in $plan.LegacyRoots) {
            if (-not (Test-Path -LiteralPath $legacyRoot)) { continue }
            if ($isDryRun) { Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Eski tuzak klasoru silinecek: $legacyRoot"; continue }
            try { Remove-Item -LiteralPath $legacyRoot -Recurse -Force -ErrorAction Stop } catch {
                Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Eski tuzak klasoru kaldirilamadi ($legacyRoot): $($_.Exception.Message)"
                $ok = $false
            }
        }

        if (Test-Path -LiteralPath $plan.AuditBackupFile -PathType Leaf) {
            $original = $null
            try { $original = [int](Get-Content -LiteralPath $plan.AuditBackupFile -Raw -Encoding UTF8 | ConvertFrom-Json).SettingValue } catch { $original = $null }
            if ($null -eq $original) {
                Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Denetim ayari yedegi okunamadi: $($plan.AuditBackupFile). Dosya sistemi denetimi elle geri alinmali."
                $ok = $false
            } elseif ($isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "[DryRun] Dosya sistemi denetimi onceki ayarina ($original) dondurulecek."
            } elseif (-not (& $setAuditSetting $original)) {
                $ok = $false
            }
        }

        if ($isDryRun) { return $true }
        if (-not $ok) {
            # The vault stays so a second run can finish the restore
            Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Canary tuzaklari tam kaldirilamadi; kayitlar $($plan.VaultDir) icinde birakildi."
            return $false
        }
        if (Test-Path -LiteralPath $plan.VaultDir) {
            try { Remove-Item -LiteralPath $plan.VaultDir -Recurse -Force -ErrorAction Stop } catch {
                Write-KaanUiLog -Level "WARN" -Component "CanarySentry" -Message "Canary kayit klasoru kaldirilamadi ($($plan.VaultDir)): $($_.Exception.Message)"
            }
        }
        Write-KaanUiLog -Level "SUCCESS" -Component "CanarySentry" -Message "Canary tuzaklari kaldirildi ve dosya sistemi denetimi onceki ayarina dondu."
        return $true
    }

    if ($DeployDecoys -or -not $Status) {
        Write-KaanUiLog -Level "INFO" -Component "CanarySentry" -Message "Canary tuzaklari yerlestiriliyor (DryRun=$isDryRun)..."
        try { $existing = @(& $readManifest) } catch {
            Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Mevcut Canary manifesti okunamadi; uzerine yazilmadi: $($_.Exception.Message)"
            return $false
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
            $null = New-Item -ItemType Directory -Path $plan.VaultDir -Force -ErrorAction Stop
            if (-not (Test-Path -LiteralPath $plan.AuditBackupFile -PathType Leaf)) {
                $original = & $readAuditSetting
                if ($null -eq $original) {
                    Write-KaanUiLog -Level "ERROR" -Component "CanarySentry" -Message "Dosya sistemi denetim ayari okunamadi; geri alinamayacagi icin hicbir sey degistirilmedi (yonetici olarak calistirin)."
                    return $false
                }
                $backup = [pscustomobject]@{ Subcategory = $fileSystemAuditGuid; SettingValue = $original; SavedUtc = [DateTime]::UtcNow.ToString('o') }
                [IO.File]::WriteAllText($plan.AuditBackupFile, (ConvertTo-Json -InputObject $backup), (New-Object System.Text.UTF8Encoding($false)))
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
    try { $manifest = @(& $readManifest) } catch { $manifest = @() }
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
