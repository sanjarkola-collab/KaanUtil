function Test-KaanPreflightCheck {
    <#
    .SYNOPSIS
        Runs pre-execution environment checks (Admin, PendingReboot, FreeSpace, VSS/RestorePoint, OS Build).
    .DESCRIPTION
        Inspired by AME Wizard preflight validation. Non-blocking checks report warnings so
        batch runs can log readiness before applying system modifications.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [double]$MinFreeSpaceGB = 2.0,

        [Nullable[int]]$BuildNumber = $null,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $blockers = [System.Collections.Generic.List[string]]::new()
    $warnings = [System.Collections.Generic.List[string]]::new()
    $checks = [ordered]@{}

    # 1. Admin elevation
    $isAdmin = $false
    try {
        if (Get-Command -Name 'Test-KaanAdminElevation' -ErrorAction SilentlyContinue) {
            $isAdmin = [bool](Test-KaanAdminElevation)
        } else {
            $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
            $principal = [Security.Principal.WindowsPrincipal]::new($identity)
            $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        }
    } catch {
        $isAdmin = $false
    }
    $checks['IsAdmin'] = $isAdmin
    if (-not $isAdmin) {
        $warnings.Add('Yonetici yetkisi (Administrator) algilanamadi; bazi sistem ayarlari basarisiz olabilir.')
    }

    # 2. Pending reboot
    $pendingReboot = $false
    try {
        $cbsPending = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
        $wuPending = Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
        $smPath = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager'
        $pendingRename = $false
        if (Test-Path -LiteralPath $smPath) {
            $smProps = Get-ItemProperty -LiteralPath $smPath -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue
            if ($null -ne $smProps -and $null -ne $smProps.PendingFileRenameOperations) {
                $pendingRename = (@($smProps.PendingFileRenameOperations).Count -gt 0)
            }
        }
        $pendingReboot = ($cbsPending -or $wuPending -or $pendingRename)
    } catch {
        $pendingReboot = $false
    }
    $checks['PendingReboot'] = $pendingReboot
    if ($pendingReboot) {
        $warnings.Add('Bekleyen bir yeniden baslatma (Pending Reboot) algilandi.')
    }

    # 3. System drive free space
    $freeSpaceGB = $null
    try {
        $sysDriveLetter = if ($env:SystemDrive) { $env:SystemDrive.TrimEnd(':', '\') } else { 'C' }
        $drive = Get-PSDrive -Name $sysDriveLetter -PSProvider FileSystem -ErrorAction SilentlyContinue
        if ($null -ne $drive -and $null -ne $drive.Free) {
            $freeSpaceGB = [Math]::Round(($drive.Free / 1GB), 2)
        }
    } catch {
        $freeSpaceGB = $null
    }
    $checks['FreeSpaceGB'] = $freeSpaceGB
    if ($null -ne $freeSpaceGB -and $freeSpaceGB -lt $MinFreeSpaceGB) {
        $warnings.Add("Sistem surucusunde bos alan dusuk ($freeSpaceGB GB < $MinFreeSpaceGB GB).")
    }

    # 4. System Restore / VSS service availability
    $vssAvailable = $false
    try {
        $vss = Get-Service -Name 'VSS' -ErrorAction SilentlyContinue
        if ($null -ne $vss) {
            $vssAvailable = ([string]$vss.StartType -ne 'Disabled')
        }
    } catch {
        $vssAvailable = $false
    }
    $checks['SystemRestoreAvailable'] = $vssAvailable
    if (-not $vssAvailable) {
        $warnings.Add('VSS (Birim Golge Kopyasi) servisi kullanilamiyor veya devre disi; geri yukleme noktasi olusturulamayabilir.')
    }

    # 5. OS Version & Build
    $osInfo = if (Get-Command -Name 'Get-KaanOsBuildInfo' -ErrorAction SilentlyContinue) {
        Get-KaanOsBuildInfo -BuildNumber $BuildNumber
    } else {
        $b = if ($null -ne $BuildNumber) { [int]$BuildNumber } else { [int][Environment]::OSVersion.Version.Build }
        [PSCustomObject]@{
            Build          = $b
            UBR            = 0
            IsWin11        = ($b -ge 22000)
            MajorVersion   = if ($b -ge 22000) { 11 } else { 10 }
            DisplayVersion = ''
            ProductName    = ''
        }
    }
    $checks['OsBuild'] = $osInfo.Build
    $checks['IsWin11'] = $osInfo.IsWin11

    # 6. Active Directory Domain / GPO awareness (fail-open)
    $partOfDomain = $false
    try {
        if (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue) {
            $sysProfile = Get-KaanSystemProfile
            if ($null -ne $sysProfile -and $null -ne $sysProfile.OS -and $null -ne $sysProfile.OS.PartOfDomain) {
                $partOfDomain = [bool]$sysProfile.OS.PartOfDomain
            }
        } elseif (Get-Command -Name 'Get-KaanCachedCimInstance' -ErrorAction SilentlyContinue) {
            $cs = Get-KaanCachedCimInstance -ClassName 'Win32_ComputerSystem' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $cs -and $null -ne $cs.PartOfDomain) {
                $partOfDomain = [bool]$cs.PartOfDomain
            }
        } else {
            $cs = Get-CimInstance -ClassName 'Win32_ComputerSystem' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($null -ne $cs -and $null -ne $cs.PartOfDomain) {
                $partOfDomain = [bool]$cs.PartOfDomain
            }
        }
    } catch {
        $partOfDomain = $false
    }
    $checks['PartOfDomain'] = $partOfDomain
    if ($partOfDomain) {
        $warnings.Add('Sistem bir Active Directory etki alanina (Domain) bagli; Grup Ilkesi (GPO) ayarlari bazi sistem degisikliklerini ezebilir veya engelleyebilir.')
    }

    # 7. Zone.Identifier (Mark-of-the-Web) check & safe unblock
    $zoneBlockedCount = 0
    $zoneUnblockedCount = 0
    try {
        $kaanRoot = if ($null -ne $sync -and -not [string]::IsNullOrWhiteSpace([string]$sync.KaanRoot)) { [string]$sync.KaanRoot } else { $null }
        if ($kaanRoot -and (Test-Path -LiteralPath $kaanRoot -PathType Container)) {
            if (Get-Command -Name 'Unblock-KaanZoneIdentifier' -ErrorAction SilentlyContinue) {
                $zoneRes = Unblock-KaanZoneIdentifier -Path $kaanRoot -DryRun:$isDryRun
                if ($null -ne $zoneRes) {
                    $zoneBlockedCount = [int]$zoneRes.BlockedCount
                    $zoneUnblockedCount = [int]$zoneRes.UnblockedCount
                }
            } else {
                $targetExts = @('.ps1', '.psm1', '.psd1', '.cmd')
                $blockedFiles = @(
                    Get-ChildItem -LiteralPath $kaanRoot -Recurse -File -ErrorAction SilentlyContinue |
                        Where-Object { $targetExts -contains $_.Extension.ToLowerInvariant() } |
                        Where-Object { $null -ne (Get-Item -LiteralPath $_.FullName -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue) }
                )
                $zoneBlockedCount = $blockedFiles.Count
            }
        }
    } catch {
        $zoneBlockedCount = 0
        $zoneUnblockedCount = 0
    }
    $checks['ZoneIdentifierBlockedCount'] = $zoneBlockedCount
    $checks['ZoneIdentifierUnblockedCount'] = $zoneUnblockedCount
    if ($zoneBlockedCount -gt 0) {
        if ($zoneUnblockedCount -gt 0) {
            $warnings.Add("Internetten indirilen $zoneBlockedCount betik dosyasinda Zone.Identifier engeli algilandi ve $zoneUnblockedCount dosyanin engeli kaldirildi.")
        } else {
            $warnings.Add("Internetten indirilen $zoneBlockedCount betik dosyasinda Zone.Identifier (MOTW) engeli algilandi; PowerShell 5.1 altinda engel kaldirilmasi gerekebilir.")
        }
    }

    return [PSCustomObject]@{
        Passed      = ($blockers.Count -eq 0)
        HasWarnings = ($warnings.Count -gt 0)
        Blockers    = @($blockers)
        Warnings    = @($warnings)
        Checks      = [PSCustomObject]$checks
        OsInfo      = $osInfo
    }
}
