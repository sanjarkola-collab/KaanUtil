function Invoke-KaanOrphanAudit {
    <#
    .SYNOPSIS
        Performs a safe, read-only audit of Windows leftover and orphan artifacts (PATH, shortcuts, uninstallers, ghost services, crash dumps).
    .DESCRIPTION
        Inspired by WinTrash-style leftover hygiene audits, inspects five high-signal categories without
        modifying the system by default:
          1. Dead and duplicate User/Machine PATH entries (expanding %ENV% variables before checking).
          2. Broken Desktop and Start Menu .lnk shortcuts (skipping UNC/network paths and MSI advertised shortcuts).
          3. Orphaned Uninstall registry entries whose InstallLocation directory no longer exists.
          4. Ghost non-Microsoft Windows services whose ImagePath executable is missing on disk.
          5. Reclaimable CrashDump and Windows Error Reporting (WER) queue files.

        Optionally cleans dead/duplicate PATH entries ONLY when -CleanDeadPath is explicitly specified
        and -DryRun is not active, saving a trusted JSON backup first via Save-KaanTrustedBackupFile.
    .PARAMETER CleanDeadPath
        When explicitly passed (and not in DryRun), removes dead and duplicate entries from User PATH
        (and Machine PATH when running elevated) after saving a reversible JSON backup.
    .PARAMETER DryRun
        Simulates the audit/cleanup without touching the live machine.
    .OUTPUTS
        [PSCustomObject]
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [OutputType([PSCustomObject])]
    param(
        [switch]$CleanDeadPath,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "OrphanAudit" -Message "Artik & hayalet kalinti denetimi baslatiliyor..."

    $deadPaths       = [System.Collections.Generic.List[object]]::new()
    $duplicatePaths  = [System.Collections.Generic.List[object]]::new()
    $brokenShortcuts = [System.Collections.Generic.List[object]]::new()
    $orphanUninstall = [System.Collections.Generic.List[object]]::new()
    $ghostServices   = [System.Collections.Generic.List[object]]::new()
    $dumpFileCount   = 0
    [int64]$dumpBytes = 0
    $cleanedPathCount = 0
    $backupPath      = $null

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "OrphanAudit" -Message "[DryRun] PATH, kisayol (.lnk), Uninstall, hayalet servis ve CrashDump/WER salt okunur denetimi simule edildi."
        return [pscustomobject]@{
            DeadPathEntries        = @()
            DuplicatePathEntries   = @()
            BrokenShortcuts        = @()
            OrphanUninstallEntries = @()
            GhostServices          = @()
            StaleDumpFileCount     = 0
            StaleDumpSizeMB        = 0.0
            CleanedPathCount       = 0
            BackupPath             = $null
            TotalFindings          = 0
            DryRun                 = $true
        }
    }

    # -------------------------------------------------------------------------
    # 1. Dead & Duplicate PATH entries (User + Machine)
    # -------------------------------------------------------------------------
    $pathScopes = [ordered]@{
        User    = 'HKCU:\Environment'
        Machine = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    }
    $rawScopeValues = @{}
    foreach ($scopeName in $pathScopes.Keys) {
        try {
            $regPath = $pathScopes[$scopeName]
            if (-not (Test-Path -LiteralPath $regPath)) { continue }
            $rawVal = $null
            try {
                $baseKey = if ($scopeName -eq 'User') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
                $subPath = if ($scopeName -eq 'User') { 'Environment' } else { 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment' }
                $rk = $baseKey.OpenSubKey($subPath, $false)
                if ($null -ne $rk) {
                    try {
                        $rawVal = [string]$rk.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                    } finally {
                        $rk.Dispose()
                    }
                }
            } catch {
                $prop = Get-ItemProperty -LiteralPath $regPath -Name 'Path' -ErrorAction SilentlyContinue
                if ($null -ne $prop) { $rawVal = [string]$prop.Path }
            }
            if ([string]::IsNullOrWhiteSpace($rawVal)) { continue }
            $rawScopeValues[$scopeName] = $rawVal

            $seenInScope = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            foreach ($segment in ($rawVal -split ';')) {
                $trimmed = $segment.Trim()
                if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
                $expanded = [Environment]::ExpandEnvironmentVariables($trimmed)
                $normKey = $expanded.TrimEnd('\')
                if (-not $seenInScope.Add($normKey)) {
                    $duplicatePaths.Add([pscustomobject]@{
                        Scope    = $scopeName
                        Raw      = $trimmed
                        Expanded = $expanded
                    })
                    continue
                }
                # Skip entries containing unexpanded %VAR% tokens or UNC paths to prevent false positives
                if ($expanded.Contains('%') -or $expanded.StartsWith('\\', [StringComparison]::Ordinal)) { continue }
                if (-not (Test-Path -LiteralPath $expanded -PathType Container)) {
                    $deadPaths.Add([pscustomobject]@{
                        Scope    = $scopeName
                        Raw      = $trimmed
                        Expanded = $expanded
                    })
                }
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "PATH ($scopeName) okunamadi: $($_.Exception.Message)"
        }
    }

    # Optional safe cleanup of dead/duplicate PATH entries (ONLY when explicitly requested)
    if ($CleanDeadPath -and ($deadPaths.Count -gt 0 -or $duplicatePaths.Count -gt 0)) {
        if ($PSCmdlet.ShouldProcess("User/Machine PATH", "Olu ve yinelenen PATH girdilerini yedekleyerek temizle")) {
            $backupPayload = [pscustomobject]@{
                CreatedUtc = [DateTime]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
                UserPath   = if ($rawScopeValues.ContainsKey('User')) { $rawScopeValues['User'] } else { $null }
                MachinePath = if ($rawScopeValues.ContainsKey('Machine')) { $rawScopeValues['Machine'] } else { $null }
            }
            $backupSaved = $false
            try {
                $backupJson = $backupPayload | ConvertTo-Json -Depth 4
                $backupName = "PathBackup_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss')
                if (Get-Command -Name 'Save-KaanTrustedBackupFile' -ErrorAction SilentlyContinue) {
                    $backupPath = Save-KaanTrustedBackupFile -Name $backupName -Content $backupJson -Component 'OrphanAudit'
                    $backupSaved = -not [string]::IsNullOrWhiteSpace($backupPath)
                } elseif (Get-Command -Name 'Get-KaanBackupRoot' -ErrorAction SilentlyContinue) {
                    $bRoot = Get-KaanBackupRoot
                    if (-not (Test-Path -LiteralPath $bRoot -PathType Container)) { $null = New-Item -ItemType Directory -Path $bRoot -Force }
                    $backupPath = Join-Path $bRoot $backupName
                    [IO.File]::WriteAllText($backupPath, $backupJson, [Text.UTF8Encoding]::new($false))
                    $backupSaved = $true
                }
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "OrphanAudit" -Message "PATH yedegi yazilamadi; temizlik iptal edildi: $($_.Exception.Message)"
                $backupSaved = $false
            }

            if ($backupSaved) {
                $isAdmin = $false
                try {
                    $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
                    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
                } catch { $isAdmin = $false }

                foreach ($scopeName in @('User', 'Machine')) {
                    if ($scopeName -eq 'Machine' -and -not $isAdmin) { continue }
                    if (-not $rawScopeValues.ContainsKey($scopeName)) { continue }
                    $keep = [System.Collections.Generic.List[string]]::new()
                    $seenKeep = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                    $origSegments = @($rawScopeValues[$scopeName] -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_.Trim()) })
                    foreach ($seg in $origSegments) {
                        $t = $seg.Trim()
                        $exp = [Environment]::ExpandEnvironmentVariables($t)
                        $nk = $exp.TrimEnd('\')
                        if (-not $seenKeep.Add($nk)) {
                            $cleanedPathCount++
                            continue
                        }
                        if ($exp.Contains('%') -or $exp.StartsWith('\\', [StringComparison]::Ordinal) -or (Test-Path -LiteralPath $exp -PathType Container)) {
                            $keep.Add($t)
                        } else {
                            $cleanedPathCount++
                        }
                    }
                    if ($keep.Count -ne $origSegments.Count) {
                        try {
                            $targetKind = if ($scopeName -eq 'User') { [EnvironmentVariableTarget]::User } else { [EnvironmentVariableTarget]::Machine }
                            [Environment]::SetEnvironmentVariable('Path', ($keep -join ';'), $targetKind)
                        } catch {
                            Write-KaanUiLog -Level "WARN" -Component "OrphanAudit" -Message "PATH ($scopeName) guncellenemedi: $($_.Exception.Message)"
                        }
                    }
                }
                Write-KaanUiLog -Level "SUCCESS" -Component "OrphanAudit" -Message "PATH temizlendi ($cleanedPathCount girdi kaldirildi). Yedek: $backupPath"
            }
        }
    }

    # -------------------------------------------------------------------------
    # 2. Broken Desktop & Start Menu .lnk shortcuts
    # -------------------------------------------------------------------------
    $shellCom = $null
    try {
        $shellCom = New-Object -ComObject WScript.Shell -ErrorAction Stop
        $shortcutDirs = @(
            [Environment]::GetFolderPath('Desktop'),
            [Environment]::GetFolderPath('CommonDesktopDirectory'),
            [Environment]::GetFolderPath('Programs'),
            [Environment]::GetFolderPath('CommonPrograms')
        ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_ -PathType Container) } | Sort-Object -Unique

        foreach ($sDir in $shortcutDirs) {
            foreach ($lnk in @(Get-ChildItem -LiteralPath $sDir -Filter '*.lnk' -Recurse -File -ErrorAction SilentlyContinue)) {
                try {
                    $sc = $shellCom.CreateShortcut($lnk.FullName)
                    $target = [string]$sc.TargetPath
                    if ([string]::IsNullOrWhiteSpace($target)) { continue }
                    # Skip UNC shares, URLs, and MSI advertised targets under Windows\Installer
                    if ($target.StartsWith('\\', [StringComparison]::Ordinal) -or
                        $target.IndexOf('\Windows\Installer\', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                        continue
                    }
                    $expandedTarget = [Environment]::ExpandEnvironmentVariables($target)
                    if ($expandedTarget.Contains('%')) { continue }
                    if (-not (Test-Path -LiteralPath $expandedTarget)) {
                        $brokenShortcuts.Add([pscustomobject]@{
                            ShortcutPath = $lnk.FullName
                            TargetPath   = $expandedTarget
                        })
                    }
                } catch {
                    Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "Kisayol okunamadi ($($lnk.Name)): $($_.Exception.Message)"
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "WScript.Shell kisayol taramasi atlandi: $($_.Exception.Message)"
    } finally {
        if ($null -ne $shellCom) {
            try { $null = [Runtime.InteropServices.Marshal]::ReleaseComObject($shellCom) } catch { Write-Verbose $_.Exception.Message }
        }
    }

    # -------------------------------------------------------------------------
    # 3. Orphaned Uninstall Registry Entries (missing InstallLocation)
    # -------------------------------------------------------------------------
    $uninstallRoots = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall'
    )
    foreach ($uRoot in $uninstallRoots) {
        if (-not (Test-Path -LiteralPath $uRoot)) { continue }
        foreach ($sub in @(Get-ChildItem -LiteralPath $uRoot -ErrorAction SilentlyContinue)) {
            try {
                $props = Get-ItemProperty -LiteralPath $sub.PSPath -ErrorAction SilentlyContinue
                if ($null -eq $props) { continue }
                $displayName = if ($props.PSObject.Properties['DisplayName']) { [string]$props.DisplayName } else { '' }
                $installLoc  = if ($props.PSObject.Properties['InstallLocation']) { ([string]$props.InstallLocation).Trim().Trim('"') } else { '' }
                if ([string]::IsNullOrWhiteSpace($displayName) -or [string]::IsNullOrWhiteSpace($installLoc)) { continue }
                if ($installLoc.StartsWith('\\', [StringComparison]::Ordinal) -or $installLoc.Length -lt 4) { continue }
                $expLoc = [Environment]::ExpandEnvironmentVariables($installLoc)
                if ($expLoc.Contains('%')) { continue }
                if (-not (Test-Path -LiteralPath $expLoc)) {
                    $orphanUninstall.Add([pscustomobject]@{
                        DisplayName     = $displayName
                        InstallLocation = $expLoc
                        RegistryKey     = $sub.Name
                    })
                }
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "Uninstall kaydi okunamadi ($($sub.PSChildName)): $($_.Exception.Message)"
            }
        }
    }

    # -------------------------------------------------------------------------
    # 4. Ghost Non-Microsoft Services (missing ImagePath executable)
    # -------------------------------------------------------------------------
    try {
        $svcRegRoot = 'HKLM:\SYSTEM\CurrentControlSet\Services'
        $sysRoot = if ([string]::IsNullOrWhiteSpace($env:SystemRoot)) { 'C:\Windows' } else { $env:SystemRoot }
        foreach ($svcKey in @(Get-ChildItem -LiteralPath $svcRegRoot -ErrorAction SilentlyContinue)) {
            try {
                $sp = Get-ItemProperty -LiteralPath $svcKey.PSPath -ErrorAction SilentlyContinue
                if ($null -eq $sp -or -not $sp.PSObject.Properties['ImagePath'] -or -not $sp.PSObject.Properties['Type']) { continue }
                # Only inspect Win32 user-mode services (0x10 OwnProcess / 0x20 ShareProcess)
                $svcType = [int]$sp.Type
                if (($svcType -band 0x30) -eq 0) { continue }
                $rawImg = ([string]$sp.ImagePath).Trim()
                if ([string]::IsNullOrWhiteSpace($rawImg)) { continue }
                $expImg = [Environment]::ExpandEnvironmentVariables($rawImg)
                $exePath = if ($expImg.StartsWith('"', [StringComparison]::Ordinal)) {
                    $endQuote = $expImg.IndexOf('"', 1)
                    if ($endQuote -gt 1) { $expImg.Substring(1, $endQuote - 1) } else { '' }
                } else {
                    $mExe = [regex]::Match($expImg, '^([^\r\n]+?\.(?:exe|com|bat|cmd))(?:\s|$)', [Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [Text.RegularExpressions.RegexOptions]::CultureInvariant)
                    if ($mExe.Success) { $mExe.Groups[1].Value } else { '' }
                }
                if ([string]::IsNullOrWhiteSpace($exePath) -or $exePath.Contains('%')) { continue }
                if ($exePath.StartsWith('\??\', [StringComparison]::Ordinal)) { $exePath = $exePath.Substring(4) }
                # Skip Windows core services under %SystemRoot%
                if ($exePath.StartsWith($sysRoot, [StringComparison]::OrdinalIgnoreCase)) { continue }
                if (-not [IO.Path]::IsPathRooted($exePath)) { continue }
                if (-not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
                    $ghostServices.Add([pscustomobject]@{
                        ServiceName = $svcKey.PSChildName
                        ImagePath   = $exePath
                    })
                }
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "Servis okunamadi ($($svcKey.PSChildName)): $($_.Exception.Message)"
            }
        }
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "Servis denetimi atlandi: $($_.Exception.Message)"
    }

    # -------------------------------------------------------------------------
    # 5. Stale Crash Dumps & Windows Error Reporting (WER) Queue
    # -------------------------------------------------------------------------
    $dumpDirs = @(
        (Join-Path $env:LOCALAPPDATA 'CrashDumps'),
        (Join-Path $env:SystemRoot 'Minidump'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportQueue'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\WER\ReportArchive')
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and (Test-Path -LiteralPath $_ -PathType Container) }

    foreach ($dDir in $dumpDirs) {
        try {
            foreach ($df in @(Get-ChildItem -LiteralPath $dDir -Recurse -File -ErrorAction SilentlyContinue)) {
                $dumpFileCount++
                $dumpBytes += [int64]$df.Length
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "Dokum klasoru okunamadi ($dDir): $($_.Exception.Message)"
        }
    }

    $dumpMB = [math]::Round(($dumpBytes / 1MB), 2)
    $totalFindings = $deadPaths.Count + $duplicatePaths.Count + $brokenShortcuts.Count + $orphanUninstall.Count + $ghostServices.Count + $(if ($dumpFileCount -gt 0) { 1 } else { 0 })

    Write-KaanUiLog -Level "SUCCESS" -Component "OrphanAudit" -Message (
        "Denetim tamamlandi: OluPATH=$($deadPaths.Count), YinelenenPATH=$($duplicatePaths.Count), KirikKisayol=$($brokenShortcuts.Count), YetimUninstall=$($orphanUninstall.Count), HayaletServis=$($ghostServices.Count), Dokum=$dumpFileCount ($dumpMB MB)."
    )

    return [pscustomobject]@{
        DeadPathEntries        = @($deadPaths.ToArray())
        DuplicatePathEntries   = @($duplicatePaths.ToArray())
        BrokenShortcuts        = @($brokenShortcuts.ToArray())
        OrphanUninstallEntries = @($orphanUninstall.ToArray())
        GhostServices          = @($ghostServices.ToArray())
        StaleDumpFileCount     = $dumpFileCount
        StaleDumpSizeMB        = $dumpMB
        CleanedPathCount       = $cleanedPathCount
        BackupPath             = $backupPath
        TotalFindings          = $totalFindings
        DryRun                 = $false
    }
}
