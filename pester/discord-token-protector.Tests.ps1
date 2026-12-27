#===========================================================================
# Tests - Invoke-KaanDiscordTokenProtector & Undo-KaanDiscordTokenProtector
#===========================================================================
# Folders live in TestDrive. The security descriptors are real .NET objects, but the write and the
# audit policy are stubbed, so no privilege is needed and nothing outside TestDrive changes.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanDiscordTokenProtector.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanDiscordTokenProtector.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanBackupRoot { Join-Path $TestDrive 'backups' }
    # Never the machine's %LocalAppData%\winutil\backups
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    function Get-KaanFileSystemAuditSetting { param($Component); $null = $Component;  0 }
    function Set-KaanFileSystemAuditSetting { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Value, $Component, [switch]$DryRun); $null = $Value, $Component, $DryRun;  $true }
    function Get-KaanCanaryDecoyPlan { [pscustomobject]@{ AuditBackupFile = (Join-Path $TestDrive 'canary\audit_filesystem_original.json') } }

    $script:userSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $script:trusted = @($script:userSid, 'S-1-5-18', 'S-1-5-32-544')

    function script:New-KaanTestTarget {
        param([string]$App, [string]$Leaf, [string[]]$Processes)
        $folder = Join-Path $TestDrive $Leaf
        $null = New-Item -ItemType Directory -Path $folder -Force
        [pscustomobject]@{ App = $App; Folder = $folder; Processes = $Processes }
    }

    # Windows PowerShell 5.1 has the instance method, PowerShell 7 only the extension
    function script:Get-KaanTestAcl {
        param([string]$Folder, [System.Security.AccessControl.AccessControlSections]$Sections)
        $info = [System.IO.DirectoryInfo]::new($Folder)
        if ($PSVersionTable.PSVersion.Major -ge 6) { return [System.IO.FileSystemAclExtensions]::GetAccessControl($info, $Sections) }
        return $info.GetAccessControl($Sections)
    }

    function script:Get-KaanTestBackup {
        @(Get-ChildItem -LiteralPath (Join-Path $TestDrive 'backups') -Filter 'TokenProtector_*.json' -ErrorAction SilentlyContinue)
    }

    function script:New-KaanTestEvent {
        param([string]$Object, [string]$Process)
        $xml = "<Event xmlns='http://schemas.microsoft.com/win/2004/08/events/event'><EventData><Data Name='ObjectName'>$Object</Data><Data Name='ProcessName'>$Process</Data></EventData></Event>"
        $evt = [pscustomobject]@{ TimeCreated = Get-Date }
        $evt | Add-Member -MemberType ScriptMethod -Name ToXml -Value ([scriptblock]::Create("'" + ($xml -replace "'", "''") + "'"))
        $evt
    }
}

Describe "Invoke-KaanDiscordTokenProtector apply" {
    BeforeEach {
        Remove-Item -LiteralPath (Join-Path $TestDrive 'backups') -Recurse -Force -ErrorAction SilentlyContinue
        $script:target = New-KaanTestTarget -App 'Discord' -Leaf 'discord\Local Storage\leveldb' -Processes @('Discord.exe')
        Mock Get-KaanTokenProtectorTarget { @($script:target) }
        # Access and owner only: reading the SACL needs SeSecurityPrivilege
        Mock Get-KaanTokenProtectorSecurity { Get-KaanTestAcl $Folder 'Access, Owner' }
        $script:written = $null
        $script:backupAtWrite = $false
        Mock Set-KaanTokenProtectorSecurity { $script:written = $Security; $script:backupAtWrite = @(Get-KaanTestBackup).Count -gt 0 }
        Mock Get-KaanFileSystemAuditSetting { 0 }
        Mock Set-KaanFileSystemAuditSetting { $true }
    }

    It "keeps only the user, SYSTEM and Administrators and stops inheritance" {
        Invoke-KaanDiscordTokenProtector | Should -BeTrue

        $script:written.AreAccessRulesProtected | Should -BeTrue
        $sids = @($script:written.GetAccessRules($true, $true, [System.Security.Principal.SecurityIdentifier]) | ForEach-Object { $_.IdentityReference.Value } | Sort-Object -Unique)
        @($sids | Where-Object { $script:trusted -notcontains $_ }) | Should -BeNullOrEmpty
        $sids | Should -Contain $script:userSid
    }

    It "adds a success audit rule for reads by anyone" {
        Invoke-KaanDiscordTokenProtector | Out-Null

        $rules = @($script:written.GetAuditRules($true, $false, [System.Security.Principal.SecurityIdentifier]))
        @($rules | Where-Object { $_.IdentityReference.Value -eq 'S-1-1-0' -and ($_.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::ReadData) -and $_.AuditFlags -eq 'Success' }).Count | Should -Be 1
    }

    It "saves the original SDDL and audit setting before it changes anything" {
        Invoke-KaanDiscordTokenProtector | Out-Null

        $script:backupAtWrite | Should -BeTrue
        $state = Get-Content -LiteralPath (Get-KaanTestBackup)[0].FullName -Raw | ConvertFrom-Json
        $state.AuditBefore | Should -Be 0
        $state.AuditChanged | Should -BeTrue
        @($state.Folders).Count | Should -Be 1
        $state.Folders[0].Folder | Should -Be $script:target.Folder
        $state.Folders[0].Sddl | Should -Match '^D:'
    }

    It "keeps the first captured SDDL when applied twice" {
        Invoke-KaanDiscordTokenProtector | Out-Null
        $first = (Get-Content -LiteralPath (Get-KaanTestBackup)[0].FullName -Raw | ConvertFrom-Json).Folders[0].Sddl

        Invoke-KaanDiscordTokenProtector | Out-Null

        @(Get-KaanTestBackup).Count | Should -Be 1
        (Get-Content -LiteralPath (Get-KaanTestBackup)[0].FullName -Raw | ConvertFrom-Json).Folders[0].Sddl | Should -Be $first
    }

    It "switches file system auditing on only when it was off, keeping the failure bit" {
        Mock Get-KaanFileSystemAuditSetting { 2 }

        Invoke-KaanDiscordTokenProtector | Out-Null

        Should -Invoke Set-KaanFileSystemAuditSetting -Times 1 -Exactly -ParameterFilter { $Value -eq 3 }
    }

    It "leaves auditing alone when it is already on" {
        Mock Get-KaanFileSystemAuditSetting { 1 }

        Invoke-KaanDiscordTokenProtector | Out-Null

        Should -Invoke Set-KaanFileSystemAuditSetting -Times 0 -Exactly
        (Get-Content -LiteralPath (Get-KaanTestBackup)[0].FullName -Raw | ConvertFrom-Json).AuditChanged | Should -BeFalse
    }

    It "changes nothing when the audit setting cannot be saved" {
        Mock Get-KaanFileSystemAuditSetting { $null }

        Invoke-KaanDiscordTokenProtector | Should -BeFalse

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
        Should -Invoke Set-KaanFileSystemAuditSetting -Times 0 -Exactly
    }

    It "does not follow a junction" {
        $real = New-KaanTestTarget -App 'Real' -Leaf 'elsewhere' -Processes @()
        $link = Join-Path $TestDrive 'Telegram Desktop\tdata'
        $null = New-Item -ItemType Directory -Path (Split-Path $link -Parent) -Force
        $null = New-Item -ItemType Junction -Path $link -Target $real.Folder
        Mock Get-KaanTokenProtectorTarget { @([pscustomobject]@{ App = 'Telegram Desktop'; Folder = $link; Processes = @('Telegram.exe') }) }

        Invoke-KaanDiscordTokenProtector | Should -BeFalse

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
        # Not in the backup either, so Undo never has to write through it
        @(Get-KaanTestBackup).Count | Should -Be 0
    }

    It "only logs in DryRun" {
        Invoke-KaanDiscordTokenProtector -DryRun | Should -BeTrue

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
        Should -Invoke Set-KaanFileSystemAuditSetting -Times 0 -Exactly
        @(Get-KaanTestBackup).Count | Should -Be 0
    }

    It "reports nothing applied when no client is installed" {
        Mock Get-KaanTokenProtectorTarget { @([pscustomobject]@{ App = 'Discord'; Folder = (Join-Path $TestDrive 'yok'); Processes = @('Discord.exe') }) }

        Invoke-KaanDiscordTokenProtector | Should -BeFalse

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
    }

    It "delegates -Undo" {
        Mock Undo-KaanDiscordTokenProtector { $true }

        Invoke-KaanDiscordTokenProtector -Undo | Should -BeTrue

        Should -Invoke Undo-KaanDiscordTokenProtector -Times 1 -Exactly
    }
}

Describe "Undo-KaanDiscordTokenProtector" {
    BeforeEach {
        Remove-Item -LiteralPath (Join-Path $TestDrive 'backups') -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath (Join-Path $TestDrive 'canary') -Recurse -Force -ErrorAction SilentlyContinue
        $script:target = New-KaanTestTarget -App 'Discord' -Leaf 'undo\leveldb' -Processes @('Discord.exe')
        $script:sddl = (Get-KaanTestAcl $script:target.Folder 'Access').GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]::Access)

        $null = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'backups') -Force
        $script:backupPath = Join-Path $TestDrive 'backups\TokenProtector_20260101_000000.json'
        $state = [pscustomobject]@{ SavedUtc = 'x'; AuditBefore = 0; AuditChanged = $true; Folders = @([pscustomobject]@{ App = 'Discord'; Folder = $script:target.Folder; Sddl = $script:sddl }) }
        Set-Content -LiteralPath $script:backupPath -Value (ConvertTo-Json -InputObject $state -Depth 4) -Encoding UTF8

        $script:written = $null
        Mock Get-KaanTokenProtectorTarget { @($script:target) }
        Mock Set-KaanTokenProtectorSecurity { $script:written = $Security }
        Mock Set-KaanFileSystemAuditSetting { $true }
        Mock Set-KaanBackupFileRestored { $true }
    }

    It "ignores a backup whose owner is not trusted" {
        Mock Test-KaanTrustedStateFile { $false }

        Undo-KaanDiscordTokenProtector | Should -BeTrue

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
        Should -Invoke Set-KaanFileSystemAuditSetting -Times 0 -Exactly
    }

    It "writes no SDDL to a folder the protector does not target" {
        $other = New-KaanTestTarget -App 'Other' -Leaf 'undo\other' -Processes @()
        $state = [pscustomobject]@{ SavedUtc = 'x'; AuditBefore = 0; AuditChanged = $false; Folders = @([pscustomobject]@{ App = 'Discord'; Folder = $other.Folder; Sddl = $script:sddl }) }
        Set-Content -LiteralPath $script:backupPath -Value (ConvertTo-Json -InputObject $state -Depth 4) -Encoding UTF8

        Undo-KaanDiscordTokenProtector | Should -BeTrue

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
    }

    It "writes back the saved SDDL, restores auditing and retires the backup" {
        Undo-KaanDiscordTokenProtector | Should -BeTrue

        $script:written.GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]::Access) | Should -Be $script:sddl
        Should -Invoke Set-KaanFileSystemAuditSetting -Times 1 -Exactly -ParameterFilter { $Value -eq 0 }
        Should -Invoke Set-KaanBackupFileRestored -Times 1 -Exactly -ParameterFilter { $Path -eq $script:backupPath }
    }

    It "leaves auditing on while Canary Sentry decoys rely on it" {
        $null = New-Item -ItemType Directory -Path (Join-Path $TestDrive 'canary') -Force
        Set-Content -LiteralPath (Join-Path $TestDrive 'canary\audit_filesystem_original.json') -Value '{"SettingValue":0}'

        Undo-KaanDiscordTokenProtector | Should -BeTrue

        Should -Invoke Set-KaanFileSystemAuditSetting -Times 0 -Exactly
    }

    It "also leaves auditing on for decoys of an earlier deployment in the profile vault" {
        $legacy = Join-Path $TestDrive 'canary-legacy\audit_filesystem_original.json'
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $legacy) -Force
        Set-Content -LiteralPath $legacy -Value '{"SettingValue":0}'
        Mock Get-KaanCanaryDecoyPlan { [pscustomobject]@{ AuditBackupFile = (Join-Path $TestDrive 'canary\audit_filesystem_original.json'); LegacyAuditBackupFile = $legacy } }

        Undo-KaanDiscordTokenProtector | Should -BeTrue

        Should -Invoke Set-KaanFileSystemAuditSetting -Times 0 -Exactly
        Remove-Item -LiteralPath (Split-Path -Parent $legacy) -Recurse -Force
    }

    It "keeps the backup when a folder cannot be restored" {
        Mock Set-KaanTokenProtectorSecurity { throw "erisim reddedildi" }

        Undo-KaanDiscordTokenProtector | Should -BeFalse

        Should -Invoke Set-KaanBackupFileRestored -Times 0 -Exactly
    }

    It "changes nothing in DryRun" {
        Undo-KaanDiscordTokenProtector -DryRun | Should -BeTrue

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
        Should -Invoke Set-KaanFileSystemAuditSetting -Times 0 -Exactly
        Should -Invoke Set-KaanBackupFileRestored -Times 0 -Exactly
    }

    It "succeeds without touching anything when protection was never applied" {
        Remove-Item -LiteralPath $script:backupPath -Force

        Undo-KaanDiscordTokenProtector | Should -BeTrue

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
    }
}

Describe "Invoke-KaanDiscordTokenProtector -Status" {
    BeforeEach {
        $script:discord = New-KaanTestTarget -App 'Discord' -Leaf 'status\discord' -Processes @('Discord.exe')
        $script:telegram = New-KaanTestTarget -App 'Telegram Desktop' -Leaf 'status\tdata' -Processes @('Telegram.exe')
        Mock Get-KaanTokenProtectorTarget { @($script:discord, $script:telegram) }
        Mock Get-KaanTokenProtectorSecurity {
            if ($Sections -band [System.Security.AccessControl.AccessControlSections]::Audit) { throw "SeSecurityPrivilege yok" }
            Get-KaanTestAcl $Folder 'Access, Owner'
        }
        Mock Get-KaanFileSystemAuditSetting { 1 }
    }

    It "counts reads by processes other than the client, ignoring case and culture" {
        $previous = [System.Threading.Thread]::CurrentThread.CurrentCulture
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
        try {
            Mock Get-WinEvent {
                @(
                    (New-KaanTestEvent -Object "$($script:discord.Folder)\000005.ldb" -Process 'C:\Users\x\AppData\Local\Discord\app-1.0\DISCORD.EXE'),
                    (New-KaanTestEvent -Object "$($script:discord.Folder)\000005.ldb" -Process 'C:\Users\x\AppData\Local\Temp\x.exe'),
                    (New-KaanTestEvent -Object "$($script:telegram.Folder)\key_datas" -Process 'C:\Program Files\Windows Defender\MsMpEng.exe'),
                    (New-KaanTestEvent -Object 'C:\Windows\win.ini' -Process 'C:\Users\x\AppData\Local\Temp\y.exe')
                )
            }

            $status = Invoke-KaanDiscordTokenProtector -Status
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $previous
        }

        $status.TargetCount | Should -Be 2
        $status.EventsRead | Should -BeTrue
        $status.UnexpectedReadCount | Should -Be 1
        $status.UnexpectedReads[0].Process | Should -BeLike '*\x.exe'
        $status.UnexpectedReads[0].App | Should -Be 'Discord'
        $status.AuditPolicyOn | Should -BeTrue
    }

    It "reports an unreadable SACL as unknown, not as unprotected" {
        Mock Get-WinEvent { throw [System.Exception]::new("No events were found") }

        $status = Invoke-KaanDiscordTokenProtector -Status

        @($status.Folders | Where-Object { $null -ne $_.Audited }).Count | Should -Be 0
        $status.AuditedCount | Should -Be 0
    }

    It "changes nothing" {
        Mock Set-KaanTokenProtectorSecurity { }
        Mock Set-KaanFileSystemAuditSetting { $true }
        Mock Get-WinEvent { @() }

        Invoke-KaanDiscordTokenProtector -Status | Out-Null

        Should -Invoke Set-KaanTokenProtectorSecurity -Times 0 -Exactly
        Should -Invoke Set-KaanFileSystemAuditSetting -Times 0 -Exactly
    }
}

Describe "WPFTweaksDiscordTokenProtector config" {
    It "is pruned from config/kaantweaks.json while standalone functions remain testable" {
        $entry = (Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json).WPFTweaksDiscordTokenProtector
        $entry | Should -BeNullOrEmpty
    }
}

Describe "Get-KaanTokenProtectorTarget" {
    It "returns the 5 default client targets when no portable Telegram is running" {
        Mock Get-CimInstance { @() }
        Mock Get-Process { @() }

        $targets = @(Get-KaanTokenProtectorTarget)
        $targets.Count | Should -Be 5
        $apps = @($targets | ForEach-Object { $_.App })
        $apps | Should -Contain 'Discord'
        $apps | Should -Contain 'Discord Canary'
        $apps | Should -Contain 'Discord PTB'
        $apps | Should -Contain 'Telegram Desktop'
        $apps | Should -Contain 'Session'
    }

    It "discovers portable Telegram.exe running outside AppData and adds its tdata directory" {
        $portableDir = Join-Path $TestDrive "PortableTelegram"
        $tdataDir = Join-Path $portableDir "tdata"
        $null = New-Item -ItemType Directory -Path $tdataDir -Force
        $exePath = Join-Path $portableDir "Telegram.exe"

        Mock Get-CimInstance {
            @([pscustomobject]@{ Name = 'Telegram.exe'; ExecutablePath = $exePath })
        } -ParameterFilter { $Filter -like "*Telegram.exe*" }

        $targets = @(Get-KaanTokenProtectorTarget)
        $portableTarget = @($targets | Where-Object { $_.App -eq 'Telegram Portable' })
        $portableTarget.Count | Should -Be 1
        $portableTarget[0].Folder | Should -Be $tdataDir
        $portableTarget[0].Processes | Should -Contain 'Telegram.exe'
    }

    It "does not add duplicate or AppData-located Telegram.exe as portable" {
        $appData = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
        $appDataTelegram = Join-Path $appData "Telegram Desktop\Telegram.exe"

        Mock Get-CimInstance {
            @([pscustomobject]@{ Name = 'Telegram.exe'; ExecutablePath = $appDataTelegram })
        } -ParameterFilter { $Filter -like "*Telegram.exe*" }

        $targets = @(Get-KaanTokenProtectorTarget)
        $portableTarget = @($targets | Where-Object { $_.App -eq 'Telegram Portable' })
        $portableTarget.Count | Should -Be 0
    }
}

