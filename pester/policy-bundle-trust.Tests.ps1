#===========================================================================
# Tests - policy bundle backups are read only when trusted and restored only within the bundle
#===========================================================================
# Both backup roots live in TestDrive; the registry is a hashtable behind stubbed cmdlets, so
# nothing outside TestDrive is read or written.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Test-KaanTrustedStateFile { param($Path) $true }
    function Set-KaanSecureDirectory { param($Path, $Component, [switch]$DryRun) $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    function Set-KaanRegistry {
        param($Path, $Name, $Type, $Value, [switch]$DryRun)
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

    It "changes nothing when the hardened root cannot be secured" {
        Mock Set-KaanSecureDirectory { $false }

        Set-KaanPolicyBundle -BundleName 'Test' -Values $script:definition | Should -BeFalse

        $script:writes.Count | Should -Be 0
    }
}
