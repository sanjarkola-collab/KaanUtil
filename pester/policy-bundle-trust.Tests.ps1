#===========================================================================
# Tests - policy bundle backups are read only when trusted and restored only within the bundle
#===========================================================================
# Both backup roots live in TestDrive; the registry is a hashtable behind stubbed cmdlets, so
# nothing outside TestDrive is read or written.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    . (Join-Path $script:repoRoot "functions\private\Remove-KaanRegistryValueLiteral.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    function Set-KaanRegistry {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($Path, $Name, $Type, $Value, [switch]$DryRun); $null = $DryRun;
        $script:registry["$Path\$Name"] = $Value
        $script:writes.Add([pscustomobject]@{ Path = $Path; Name = $Name; Type = $Type; Value = $Value })
        return $true
    }

    $script:path = 'HKLM:\SOFTWARE\Policies\KaanUtilTest'
    $script:definition = @(@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Value = 1 })

    function script:Write-TestBackup {
        param([string]$Directory, [string]$Name, [object[]]$Entries, [DateTime]$Written = (Get-Date))
        $null = New-Item -ItemType Directory -Path $Directory -Force
        $file = Join-Path $Directory $Name
        Set-Content -LiteralPath $file -Value (ConvertTo-Json -InputObject $Entries -Depth 4) -Encoding UTF8
        (Get-Item -LiteralPath $file).LastWriteTime = $Written
        return $file
    }
}

Describe "Policy bundle backup trust" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{ DryRun = $false })
        Mock Write-KaanUiLog { }
        $script:root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:hardened = Join-Path $script:root 'ProgramData\backups'
        $script:legacy = Join-Path $script:root 'LocalAppData\backups'
        Mock Get-KaanBackupRoot { $script:hardened }
        Mock Get-KaanLegacyBackupRoot { $script:legacy }
        $script:registry = @{}
        $script:writes = [System.Collections.Generic.List[object]]::new()
        Mock Test-Path { $script:registry.Keys | Where-Object { $_ -like "$(@($LiteralPath)[0])\*" } | Select-Object -First 1 } -ParameterFilter { "$LiteralPath" -like 'HK*' }
        Mock Get-ItemProperty {
            $valueName = [string]@($Name)[0]
            $key = "$(@($LiteralPath)[0])\$valueName"
            if ($script:registry.ContainsKey($key)) { [pscustomobject]@{ $valueName = $script:registry[$key] } }
        } -ParameterFilter { "$LiteralPath" -like 'HK*' }
        Mock Remove-ItemProperty { $script:registry.Remove("$(@($LiteralPath)[0])\$(@($Name)[0])") } -ParameterFilter { "$LiteralPath" -like 'HK*' }
    }

    It "never picks a back-dated backup whose owner is not trusted" {
        $planted = Write-TestBackup $script:legacy 'Policy_Test_20200101_000000.json' @([pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Previous = 7 }) ([DateTime]::new(2020, 1, 1))
        $genuine = Write-TestBackup $script:legacy 'Policy_Test_20260101_000000.json' @([pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Previous = 3 })
        Mock Test-KaanTrustedStateFile { $Path -ne $planted }

        (Get-KaanTrustedBackupFile -Filter 'Policy_Test_*.json').FullName | Should -Be $genuine
        Restore-KaanPolicyBundle -BundleName 'Test' -Values $script:definition | Should -BeTrue
        $script:registry["$($script:path)\Allowed"] | Should -Be 3
    }

    It "prefers the hardened root over the old LocalAppData one" {
        $null = Write-TestBackup $script:legacy 'Policy_Test_20200101_000000.json' @([pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Previous = 1 }) ([DateTime]::new(2020, 1, 1))
        $hardenedFile = Write-TestBackup $script:hardened 'Policy_Test_20260101_000000.json' @([pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Previous = 2 })

        (Get-KaanTrustedBackupFile -Filter 'Policy_Test_*.json').FullName | Should -Be $hardenedFile
    }

    It "restores only the values the bundle defines, with the bundle's own type" {
        $null = Write-TestBackup $script:hardened 'Policy_Test_20260101_000000.json' @(
            [pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'Binary'; Previous = 5 },
            [pscustomobject]@{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\sethc.exe'; Name = 'Debugger'; Type = 'String'; Previous = 'cmd.exe' }
        )

        Restore-KaanPolicyBundle -BundleName 'Test' -Values $script:definition | Should -BeTrue

        $script:writes.Count | Should -Be 1
        $script:writes[0].Name | Should -Be 'Allowed'
        $script:writes[0].Type | Should -Be 'DWord'
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'WARN' -and $Message -like '*sethc.exe\Debugger' }
    }

    It "does not restore an old LocalAppData backup without a bundle definition" {
        $legacyFile = Write-TestBackup $script:legacy 'Policy_Test_20260101_000000.json' @([pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Previous = 5 })

        Restore-KaanPolicyBundle -BundleName 'Test' | Should -BeFalse

        $script:writes.Count | Should -Be 0
        Test-Path -LiteralPath $legacyFile | Should -BeTrue
    }

    It "writes a new backup only into the hardened root" {
        Mock Set-KaanSecureDirectory { $null = New-Item -ItemType Directory -Path $Path -Force; $true }

        Set-KaanPolicyBundle -BundleName 'Test' -Values $script:definition | Should -BeTrue

        Should -Invoke Set-KaanSecureDirectory -Times 1 -Exactly -ParameterFilter { $Path -eq $script:hardened }
        @(Get-ChildItem -LiteralPath $script:hardened -Filter 'Policy_Test_*.json').Count | Should -Be 1
        Test-Path -LiteralPath $script:legacy | Should -BeFalse
    }

    It "adds a value first written by a later apply to the backup and keeps the saved ones" {
        $ifA = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\{AAAAAAAA-0000-0000-0000-000000000001}'
        $ifB = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\{BBBBBBBB-0000-0000-0000-000000000002}'
        $script:registry["$ifA\TcpAckFrequency"] = 2
        Set-KaanPolicyBundle -BundleName 'Tcp' -Values @(@{ Path = $ifA; Name = 'TcpAckFrequency'; Type = 'DWord'; Value = 1 }) | Should -BeTrue
        # A second adapter came up; the first one's value is ours now and must not replace its original
        Set-KaanPolicyBundle -BundleName 'Tcp' -Values @(
            @{ Path = $ifA; Name = 'TcpAckFrequency'; Type = 'DWord'; Value = 1 },
            @{ Path = $ifB; Name = 'TcpAckFrequency'; Type = 'DWord'; Value = 1 }
        ) | Should -BeTrue

        $backups = @(Get-ChildItem -LiteralPath $script:hardened -Filter 'Policy_Tcp_*.json')
        $backups.Count | Should -Be 1
        $saved = @((Get-Content -LiteralPath $backups[0].FullName -Raw | ConvertFrom-Json) | ForEach-Object { $_ })
        $saved.Count | Should -Be 2
        ($saved | Where-Object Path -eq $ifA).Previous | Should -Be 2
        ($saved | Where-Object Path -eq $ifB).Previous | Should -Be '__ABSENT__'

        $pattern = '^HKLM:\\SYSTEM\\CurrentControlSet\\Services\\Tcpip\\Parameters\\Interfaces\\\{[0-9A-Fa-f-]{36}\}$'
        Restore-KaanPolicyBundle -BundleName 'Tcp' -Values @(@{ PathPattern = $pattern; Name = 'TcpAckFrequency'; Type = 'DWord' }) | Should -BeTrue
        $script:registry["$ifA\TcpAckFrequency"] | Should -Be 2
        $script:registry.ContainsKey("$ifB\TcpAckFrequency") | Should -BeFalse
    }

    It "moves a legacy backup it has to extend into the hardened root" {
        $legacyFile = Write-TestBackup $script:legacy 'Policy_Test_20260101_000000.json' @([pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Previous = 4 })

        Set-KaanPolicyBundle -BundleName 'Test' -Values @($script:definition + @(@{ Path = $script:path; Name = 'Second'; Type = 'DWord'; Value = 1 })) | Should -BeTrue

        Test-Path -LiteralPath $legacyFile | Should -BeFalse
        $moved = Join-Path $script:hardened 'Policy_Test_20260101_000000.json'
        @((Get-Content -LiteralPath $moved -Raw | ConvertFrom-Json) | ForEach-Object { $_ }).Count | Should -Be 2
    }

    It "reports a value it could not remove and keeps the backup" {
        $backupFile = Write-TestBackup $script:hardened 'Policy_Test_20260101_000000.json' @([pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Previous = '__ABSENT__' })
        $script:registry["$($script:path)\Allowed"] = 1
        # As the real cmdlet reports a denied delete: a non-terminating error
        Mock Remove-ItemProperty { Write-Error 'Requested registry access is not allowed.' } -ParameterFilter { "$LiteralPath" -like 'HK*' }

        Restore-KaanPolicyBundle -BundleName 'Test' -Values $script:definition | Should -BeFalse

        Test-Path -LiteralPath $backupFile | Should -BeTrue
        Test-Path -LiteralPath "$backupFile.restored" | Should -BeFalse
    }

    It "removes a value named '*' by itself, never through the wildcard Remove-ItemProperty" {
        $moduleNames = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging\ModuleNames'
        $definition = @(@{ Path = $moduleNames; Name = '*'; Type = 'String'; Value = '*' })
        $null = Write-TestBackup $script:hardened 'Policy_Test_20260101_000000.json' @([pscustomobject]@{ Path = $moduleNames; Name = '*'; Type = 'String'; Previous = '__ABSENT__' })
        Mock Remove-KaanRegistryValueLiteral { }

        Restore-KaanPolicyBundle -BundleName 'Test' -Values $definition | Should -BeTrue

        Should -Invoke Remove-KaanRegistryValueLiteral -Times 1 -Exactly -ParameterFilter { $Path -eq $moduleNames -and $Name -eq '*' }
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
    }

    It "counts a failed literal removal as a failed restore" {
        $moduleNames = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging\ModuleNames'
        $definition = @(@{ Path = $moduleNames; Name = '*'; Type = 'String'; Value = '*' })
        $null = Write-TestBackup $script:hardened 'Policy_Test_20260101_000000.json' @([pscustomobject]@{ Path = $moduleNames; Name = '*'; Type = 'String'; Previous = '__ABSENT__' })
        Mock Remove-KaanRegistryValueLiteral { throw "access denied" }

        Restore-KaanPolicyBundle -BundleName 'Test' -Values $definition | Should -BeFalse
    }

    It "treats a value that is already gone as removed" {
        $backupFile = Write-TestBackup $script:hardened 'Policy_Test_20260101_000000.json' @([pscustomobject]@{ Path = $script:path; Name = 'Allowed'; Type = 'DWord'; Previous = '__ABSENT__' })
        Mock Remove-ItemProperty { throw 'nothing to remove' } -ParameterFilter { "$LiteralPath" -like 'HK*' }

        Restore-KaanPolicyBundle -BundleName 'Test' -Values $script:definition | Should -BeTrue

        Should -Invoke Remove-ItemProperty -Times 0 -Exactly -ParameterFilter { "$LiteralPath" -like 'HK*' }
        Test-Path -LiteralPath "$backupFile.restored" | Should -BeTrue
    }

    It "changes nothing when the hardened root cannot be secured" {
        Mock Set-KaanSecureDirectory { $false }

        Set-KaanPolicyBundle -BundleName 'Test' -Values $script:definition | Should -BeFalse

        $script:writes.Count | Should -Be 0
    }
}
