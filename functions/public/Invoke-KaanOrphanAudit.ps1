function Invoke-KaanOrphanAudit {
    <#
    .SYNOPSIS
        Performs a safe, read-only audit of Windows leftover and orphan artifacts (PATH, shortcuts, uninstallers, ghost services, crash dumps).
    .DESCRIPTION
        Inspired by WinTrash-style leftover hygiene audits, inspects five high-signal categories without
        modifying the system by default:
          1. Dead and duplicate User/Machine PATH entries (expanding %ENV% variables and stripping quotes before checking).
          2. Broken Desktop and Start Menu .lnk shortcuts (skipping UNC/network paths and MSI advertised shortcuts).
          3. Orphaned Uninstall registry entries whose drive-rooted InstallLocation directory no longer exists.
          4. Ghost non-Microsoft Windows services whose ImagePath executable is missing on disk.
          5. Reclaimable CrashDump and Windows Error Reporting (WER) queue files.

        Optionally cleans dead/duplicate PATH entries ONLY when -CleanDeadPath is explicitly specified
        and -DryRun is not active, saving a trusted JSON backup first via Save-KaanTrustedBackupFile
        and writing back via Set-KaanEnvironmentPathValue to preserve REG_EXPAND_SZ (ExpandString).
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

    $isDriveRooted = {
        param([string]$Candidate)
        if ([string]::IsNullOrWhiteSpace($Candidate) -or $Candidate.Length -lt 3) { return $false }
        $c0 = $Candidate[0]
        $isAsciiLetter = (($c0 -ge 'A' -and $c0 -le 'Z') -or ($c0 -ge 'a' -and $c0 -le 'z'))
        return ($isAsciiLetter -and $Candidate[1] -eq ':' -and ($Candidate[2] -eq '\' -or $Candidate[2] -eq '/'))
    }

    # -------------------------------------------------------------------------
    # 1. Dead & Duplicate PATH entries (User + Machine)
    # -------------------------------------------------------------------------
    $hasGetPathHelper = [bool](Get-Command -Name 'Get-KaanEnvironmentPathValue' -ErrorAction SilentlyContinue)
    $rawScopeInfo = @{}
    foreach ($scopeName in @('User', 'Machine')) {
        try {
            $rawVal = $null
            $valKind = [Microsoft.Win32.RegistryValueKind]::ExpandString
            if ($hasGetPathHelper) {
                $pathInfo = Get-KaanEnvironmentPathValue -Scope $scopeName
                if ($null -ne $pathInfo) {
                    $rawVal = [string]$pathInfo.Value
                    if ($null -ne $pathInfo.PSObject.Properties['ValueKind'] -and $null -ne $pathInfo.ValueKind) {
                        $valKind = $pathInfo.ValueKind
                    }
                }
            } else {
                $baseKey = if ($scopeName -eq 'User') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
                $subPath = if ($scopeName -eq 'User') { 'Environment' } else { 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment' }
                $rk = $baseKey.OpenSubKey($subPath, $false)
                if ($null -ne $rk) {
                    try {
                        $rawObj = $rk.GetValue('Path', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                        if ($null -ne $rawObj) {
                            $rawVal = [string]$rawObj
                            try { $valKind = $rk.GetValueKind('Path') } catch { $valKind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
                        }
                    } finally {
                        $rk.Dispose()
                    }
                }
            }

            if ([string]::IsNullOrWhiteSpace($rawVal)) { continue }
            $rawScopeInfo[$scopeName] = [pscustomobject]@{
                Value     = $rawVal
                ValueKind = $valKind
            }

            $seenInScope = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            foreach ($segment in ($rawVal -split ';')) {
                $trimmed = $segment.Trim()
                if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
                $unquoted = $trimmed.Trim('"').Trim()
                if ([string]::IsNullOrWhiteSpace($unquoted)) { continue }
                $expanded = [Environment]::ExpandEnvironmentVariables($unquoted)
                $normKey = $expanded.TrimEnd('\')
                if ([string]::IsNullOrEmpty($normKey)) { $normKey = $expanded }
                if (-not $seenInScope.Add($normKey)) {
                    $duplicatePaths.Add([pscustomobject]@{
                        Scope    = $scopeName
                        Raw      = $trimmed
                        Expanded = $expanded
                    })
                    continue
                }
                # Skip entries containing unexpanded %VAR% tokens, UNC paths, or disconnected/unmounted drives
                if ($expanded.Contains('%') -or $expanded.StartsWith('\\', [StringComparison]::Ordinal)) { continue }
                if ((& $isDriveRooted $expanded) -and -not [System.IO.Directory]::Exists($expanded.Substring(0, 3))) { continue }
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
        $isAdmin = if (Get-Command -Name 'Test-KaanAdminElevation' -ErrorAction SilentlyContinue) {
            [bool](Test-KaanAdminElevation)
        } else {
            try {
                $principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
                $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
            } catch { $false }
        }

        $cleanupPlans = [System.Collections.Generic.List[object]]::new()
        $skippedMachineNoAdmin = $false

        foreach ($scopeName in @('User', 'Machine')) {
            if (-not $rawScopeInfo.ContainsKey($scopeName)) { continue }
            $scopeObj = $rawScopeInfo[$scopeName]
            $keep = [System.Collections.Generic.List[string]]::new()
            $seenKeep = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            $origSegments = @($scopeObj.Value -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_.Trim()) })
            $removedInScope = 0
            foreach ($seg in $origSegments) {
                $t = $seg.Trim()
                $uq = $t.Trim('"').Trim()
                if ([string]::IsNullOrWhiteSpace($uq)) {
                    $removedInScope++
                    continue
                }
                $exp = [Environment]::ExpandEnvironmentVariables($uq)
                $nk = $exp.TrimEnd('\')
                if ([string]::IsNullOrEmpty($nk)) { $nk = $exp }
                if (-not $seenKeep.Add($nk)) {
                    $removedInScope++
                    continue
                }
                if ($exp.Contains('%') -or $exp.StartsWith('\\', [StringComparison]::Ordinal) -or ((& $isDriveRooted $exp) -and -not [System.IO.Directory]::Exists($exp.Substring(0, 3))) -or (Test-Path -LiteralPath $exp -PathType Container)) {
                    $keep.Add($t)
                } else {
                    $removedInScope++
                }
            }

            if ($removedInScope -gt 0) {
                if ($scopeName -eq 'Machine' -and -not $isAdmin) {
                    $skippedMachineNoAdmin = $true
                    continue
                }
                $newValue = ($keep -join ';')
                $effectiveKind = if ($scopeObj.ValueKind -eq [Microsoft.Win32.RegistryValueKind]::ExpandString -or $newValue.Contains('%')) {
                    [Microsoft.Win32.RegistryValueKind]::ExpandString
                } else {
                    [Microsoft.Win32.RegistryValueKind]::String
                }
                $cleanupPlans.Add([pscustomobject]@{
                    Scope        = $scopeName
                    NewValue     = $newValue
                    ValueKind    = $effectiveKind
                    RemovedCount = $removedInScope
                })
            }
        }

        if ($skippedMachineNoAdmin) {
            Write-KaanUiLog -Level "WARN" -Component "OrphanAudit" -Message "Machine PATH temizligi Yonetici (Administrator) yetkisi gerektirir; atlandi."
        }

        if ($cleanupPlans.Count -gt 0 -and $PSCmdlet.ShouldProcess("User/Machine PATH", "Olu ve yinelenen PATH girdilerini yedekleyerek temizle")) {
            $backupPayload = [pscustomobject]@{
                CreatedUtc      = [DateTime]::UtcNow.ToString('o', [Globalization.CultureInfo]::InvariantCulture)
                UserPath        = if ($rawScopeInfo.ContainsKey('User')) { $rawScopeInfo['User'].Value } else { $null }
                UserValueKind   = if ($rawScopeInfo.ContainsKey('User')) { [string]$rawScopeInfo['User'].ValueKind } else { $null }
                MachinePath     = if ($rawScopeInfo.ContainsKey('Machine')) { $rawScopeInfo['Machine'].Value } else { $null }
                MachineValueKind = if ($rawScopeInfo.ContainsKey('Machine')) { [string]$rawScopeInfo['Machine'].ValueKind } else { $null }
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
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "OrphanAudit" -Message "Yedekleme yardimcisi yuklu olmadigi icin PATH temizligi guvenlik amaciyla iptal edildi."
                }
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "OrphanAudit" -Message "PATH yedegi yazilamadi; temizlik iptal edildi: $($_.Exception.Message)"
                $backupSaved = $false
            }

            if ($backupSaved) {
                $hasSetPathHelper = [bool](Get-Command -Name 'Set-KaanEnvironmentPathValue' -ErrorAction SilentlyContinue)
                foreach ($plan in $cleanupPlans) {
                    try {
                        if ($hasSetPathHelper) {
                            $written = Set-KaanEnvironmentPathValue -Scope $plan.Scope -Value $plan.NewValue -ValueKind $plan.ValueKind
                            if ($written -ne $false) {
                                $cleanedPathCount += $plan.RemovedCount
                            }
                        } else {
                            $baseKey = if ($plan.Scope -eq 'User') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
                            $subPath = if ($plan.Scope -eq 'User') { 'Environment' } else { 'SYSTEM\CurrentControlSet\Control\Session Manager\Environment' }
                            $rkW = $baseKey.OpenSubKey($subPath, $true)
                            if ($null -eq $rkW) { throw "Registry key could not be opened for writing: $($plan.Scope)\$subPath" }
                            try {
                                $rkW.SetValue('Path', $plan.NewValue, $plan.ValueKind)
                            } finally {
                                $rkW.Dispose()
                            }
                            $cleanedPathCount += $plan.RemovedCount
                        }
                    } catch {
                        Write-KaanUiLog -Level "WARN" -Component "OrphanAudit" -Message "PATH ($($plan.Scope)) guncellenemedi: $($_.Exception.Message)"
                    }
                }
                if ($cleanedPathCount -gt 0) {
                    try {
                        if (-not ('KaanUtil.OrphanEnvBroadcast' -as [type])) {
                            $broadcastCs = @'
using System;
using System.Runtime.InteropServices;
namespace KaanUtil {
    public static class OrphanEnvBroadcast {
        [DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
        private static extern IntPtr SendMessageTimeout(
            IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam,
            uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
        public static void NotifyEnvironmentChanged() {
            UIntPtr result;
            SendMessageTimeout(new IntPtr(0xffff), 0x001A, UIntPtr.Zero, "Environment", 0x0002, 2000, out result);
        }
    }
}
'@
                            Add-Type -TypeDefinition $broadcastCs -ErrorAction Stop
                        }
                        [KaanUtil.OrphanEnvBroadcast]::NotifyEnvironmentChanged()
                    } catch {
                        Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "WM_SETTINGCHANGE yayini atlandi: $($_.Exception.Message)"
                    }
                    Write-KaanUiLog -Level "SUCCESS" -Component "OrphanAudit" -Message "PATH temizlendi ($cleanedPathCount girdi kaldirildi, REG_EXPAND_SZ korundu). Yedek: $backupPath"
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "OrphanAudit" -Message "PATH temizligi uygulanamadi (0 girdi kaldirildi). Yedek korundu: $backupPath"
                }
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
                $sc = $null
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
                    if ($expandedTarget.Contains('%') -or -not (& $isDriveRooted $expandedTarget)) { continue }
                    if (-not [System.IO.Directory]::Exists($expandedTarget.Substring(0, 3))) { continue }
                    if (-not (Test-Path -LiteralPath $expandedTarget)) {
                        $brokenShortcuts.Add([pscustomobject]@{
                            ShortcutPath = $lnk.FullName
                            TargetPath   = $expandedTarget
                        })
                    }
                } catch {
                    Write-KaanUiLog -Level "DEBUG" -Component "OrphanAudit" -Message "Kisayol okunamadi ($($lnk.Name)): $($_.Exception.Message)"
                } finally {
                    if ($null -ne $sc) {
                        try { $null = [Runtime.InteropServices.Marshal]::ReleaseComObject($sc) } catch { Write-Verbose $_.Exception.Message }
                    }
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
    # 3. Orphaned Uninstall Registry Entries (missing drive-rooted InstallLocation)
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
                if ($expLoc.Contains('%') -or -not (& $isDriveRooted $expLoc)) { continue }
                if (-not [System.IO.Directory]::Exists($expLoc.Substring(0, 3))) { continue }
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
        $sysRootPrefix = $sysRoot.TrimEnd('\') + '\'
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
                if ($exePath.StartsWith('\SystemRoot\', [StringComparison]::OrdinalIgnoreCase)) {
                    $exePath = $sysRootPrefix + $exePath.Substring('\SystemRoot\'.Length)
                }
                # Skip Windows core services under %SystemRoot%\
                if ($exePath.StartsWith($sysRootPrefix, [StringComparison]::OrdinalIgnoreCase)) { continue }
                if (-not (& $isDriveRooted $exePath)) { continue }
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
