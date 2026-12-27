#===========================================================================
# Tests - Invoke-KaanCanarySentry decoy placement, audit backup and removal
#===========================================================================
# Every path lives under TestDrive; auditpol is stubbed. The audit rule itself needs an
# elevated token, so without one the decoys are placed with Audited = $false.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanCanaryDecoyPlan.ps1")
    . (Join-Path $script:repoRoot "functions\private\ConvertTo-KaanRoundtripUtcText.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCanarySentry.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Invoke-KaanNativeTool { param($FilePath, $Arguments, $Component, $What, [switch]$DryRun) $null = $FilePath, $Arguments, $Component, $What, $DryRun  }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    # Token Protector's backup; none unless a test provides one
    function Get-KaanTrustedBackupFile { param($Filter, $Component); $null = $Filter, $Component;  $null }

    # A manifest entry as Invoke-KaanCanarySentry -DeployDecoys writes it, for a file that exists
    function script:New-TestManifestEntry {
        param([string]$Path, [string[]]$CreatedDirs = @())
        $file = Get-Item -LiteralPath $Path -Force
        [pscustomobject]@{ Name = 'x'; Path = $Path; Length = $file.Length; LastWriteUtc = $file.LastWriteTimeUtc.ToString('o'); Audited = $false; DeployedUtc = 'x'; CreatedDirs = $CreatedDirs }
    }
}

Describe "Invoke-KaanCanarySentry" {
    BeforeEach {
        $script:root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:root
        $vault = Join-Path $script:root 'vault'
        $legacyVault = Join-Path $script:root 'profile\.kaan_canary_vault'
        $script:plan = [pscustomobject]@{
            VaultDir              = $vault
            ManifestFile          = Join-Path $vault 'canary_manifest_S-1-5-21-1.json'
            AuditBackupFile       = Join-Path $vault 'audit_filesystem_original.json'
            LegacyVaultDir        = $legacyVault
            LegacyManifestFile    = Join-Path $legacyVault 'canary_manifest.json'
            LegacyAuditBackupFile = Join-Path $legacyVault 'audit_filesystem_original.json'
            Decoys          = @(
                [pscustomobject]@{ Name = 'Telegram tdata'; Root = (Join-Path $script:root 'Roaming'); AppRoot = (Join-Path $script:root 'Roaming\Telegram Desktop'); Path = (Join-Path $script:root 'Roaming\Telegram Desktop\tdata\key_datas') },
                [pscustomobject]@{ Name = 'Chrome cookies'; Root = (Join-Path $script:root 'Local'); AppRoot = (Join-Path $script:root 'Local\Google\Chrome'); Path = (Join-Path $script:root 'Local\Google\Chrome\User Data\Default\Network\Cookies') }
            )
            LegacyRoots     = @(Join-Path $script:root 'Roaming\KaanDecoy')
        }
        Mock Get-KaanCanaryDecoyPlan { $script:plan }

        $script:auditSets = [System.Collections.Generic.List[string]]::new()
        $script:auditReadable = $true
        Mock Invoke-KaanNativeTool {
            if ($Arguments[0] -eq '/get') {
                if (-not $script:auditReadable) { return [pscustomobject]@{ Success = $false; ExitCode = 5; Output = 'denied' } }
                return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "Machine Name,Policy Target,Subcategory,Subcategory GUID,Inclusion Setting,Exclusion Setting,Setting Value`r`nPC,System,Dosya Sistemi,{0CCE921D-69AE-11D9-BED3-505054503030},Denetim Yok,,0" }
            }
            $script:auditSets.Add(($Arguments -join ' '))
            [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' }
        }
    }

    It "plants a decoy only for a program that is not installed" {
        $null = New-Item -ItemType Directory -Path $script:plan.Decoys[1].AppRoot -Force

        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue

        Test-Path -LiteralPath $script:plan.Decoys[0].Path | Should -BeTrue
        Test-Path -LiteralPath $script:plan.Decoys[1].Path | Should -BeFalse
        $manifest = @((Get-Content -LiteralPath $script:plan.ManifestFile -Raw | ConvertFrom-Json) | ForEach-Object { $_ })
        $manifest.Count | Should -Be 1
        @($manifest[0].CreatedDirs) | Should -Contain $script:plan.Decoys[0].AppRoot
        $manifest[0].Length | Should -BeGreaterThan 0
    }

    It "saves the audit setting before switching file system auditing on" {
        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue

        (Get-Content -LiteralPath $script:plan.AuditBackupFile -Raw | ConvertFrom-Json).SettingValue | Should -Be 0
        $script:auditSets | Should -Contain '/set /subcategory:{0CCE921D-69AE-11D9-BED3-505054503030} /success:enable /failure:disable'
    }

    It "changes nothing when the audit setting cannot be read" {
        $script:auditReadable = $false

        Invoke-KaanCanarySentry -DeployDecoys | Should -BeFalse

        $script:auditSets.Count | Should -Be 0
        Test-Path -LiteralPath $script:plan.Decoys[0].Path | Should -BeFalse
        Test-Path -LiteralPath $script:plan.AuditBackupFile | Should -BeFalse
    }

    It "keeps the first audit backup on a second run" {
        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue
        # The second run reads the setting the first one made
        Mock Invoke-KaanNativeTool {
            if ($Arguments[0] -eq '/get') { return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = 'PC,System,x,{0CCE921D-69AE-11D9-BED3-505054503030},x,,1' } }
            [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' }
        }

        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue

        (Get-Content -LiteralPath $script:plan.AuditBackupFile -Raw | ConvertFrom-Json).SettingValue | Should -Be 0
        Test-Path -LiteralPath $script:plan.Decoys[0].Path | Should -BeTrue
    }

    It "removes its decoys and folders, restores auditing and leaves an installed program alone" {
        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue
        # A program installed afterwards put its own file next to the decoy
        $ownFile = Join-Path $script:plan.Decoys[0].AppRoot 'Telegram.exe'
        Set-Content -LiteralPath $ownFile -Value 'x'

        Invoke-KaanCanarySentry -Decommission | Should -BeTrue

        Test-Path -LiteralPath $script:plan.Decoys[0].Path | Should -BeFalse
        Test-Path -LiteralPath (Split-Path -Parent $script:plan.Decoys[0].Path) | Should -BeFalse
        Test-Path -LiteralPath $ownFile | Should -BeTrue
        $script:auditSets[-1] | Should -Be '/set /subcategory:{0CCE921D-69AE-11D9-BED3-505054503030} /success:disable /failure:disable'
        # The hardened vault is shared by every user's records; only this user's records go
        Test-Path -LiteralPath $script:plan.ManifestFile | Should -BeFalse
        Test-Path -LiteralPath $script:plan.AuditBackupFile | Should -BeFalse
    }

    It "deletes an old-layout entry only at a decoy path and only with a decoy marker" {
        $null = New-Item -ItemType Directory -Path $script:plan.LegacyVaultDir -Force
        $outside = Join-Path $script:root 'Local\Microsoft\Edge\User Data\Default\Network\Cookies'
        $real = $script:plan.Decoys[1].Path
        $old = $script:plan.Decoys[0].Path
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $outside), (Split-Path -Parent $real), (Split-Path -Parent $old) -Force
        Set-Content -LiteralPath $outside -Value 'CANARY_HONEYTOKEN_COOKIE_STORE'
        Set-Content -LiteralPath $real -Value 'SQLite format 3'
        Set-Content -LiteralPath $old -Value 'CANARY_HONEYTOKEN_COOKIE_STORE'
        ConvertTo-Json -InputObject @(
            [pscustomobject]@{ Name = 'Cookies'; Path = $outside; Hash = 'x' },
            [pscustomobject]@{ Name = 'Cookies'; Path = $real; Hash = 'y' },
            [pscustomobject]@{ Name = 'tdata'; Path = $old; Hash = 'z' }
        ) | Set-Content -LiteralPath $script:plan.LegacyManifestFile

        Invoke-KaanCanarySentry -Decommission | Should -BeTrue

        Test-Path -LiteralPath $outside | Should -BeTrue
        Test-Path -LiteralPath $real | Should -BeTrue
        Test-Path -LiteralPath $old | Should -BeFalse
    }

    It "leaves a file that changed since the decoy was placed" {
        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue
        # Telegram installed afterwards and wrote its real key file over the decoy
        [IO.File]::WriteAllText($script:plan.Decoys[0].Path, 'real telegram key data, not a decoy')

        Invoke-KaanCanarySentry -Decommission | Should -BeTrue

        Get-Content -LiteralPath $script:plan.Decoys[0].Path -Raw | Should -Be 'real telegram key data, not a decoy'
    }

    It "deletes nothing outside the plan, whatever the manifest lists" {
        $victim = Join-Path $script:root 'Elsewhere\important.db'
        $emptyDir = Join-Path $script:root 'Elsewhere\empty'
        $null = New-Item -ItemType Directory -Path $emptyDir -Force
        Set-Content -LiteralPath $victim -Value 'x'
        $null = New-Item -ItemType Directory -Path $script:plan.VaultDir -Force
        $decoyDir = Split-Path -Parent $script:plan.Decoys[0].Path
        $null = New-Item -ItemType Directory -Path $decoyDir -Force
        Set-Content -LiteralPath $script:plan.Decoys[0].Path -Value 'decoy'
        ConvertTo-Json -Depth 4 -InputObject @(
            (New-TestManifestEntry $victim @($emptyDir)),
            (New-TestManifestEntry $script:plan.Decoys[0].Path @($emptyDir, $script:root))
        ) | Set-Content -LiteralPath $script:plan.ManifestFile

        Invoke-KaanCanarySentry -Decommission | Should -BeTrue

        Test-Path -LiteralPath $victim | Should -BeTrue
        Test-Path -LiteralPath $emptyDir | Should -BeTrue
        Test-Path -LiteralPath $script:plan.Decoys[0].Path | Should -BeFalse
    }

    It "does not delete through a junction in the decoy path" {
        $target = Join-Path $script:root 'OtherUser\tdata'
        $null = New-Item -ItemType Directory -Path $target -Force
        Set-Content -LiteralPath (Join-Path $target 'key_datas') -Value 'other user'
        $null = New-Item -ItemType Directory -Path $script:plan.Decoys[0].AppRoot -Force
        $null = New-Item -ItemType Junction -Path (Split-Path -Parent $script:plan.Decoys[0].Path) -Target $target
        $null = New-Item -ItemType Directory -Path $script:plan.VaultDir -Force
        ConvertTo-Json -Depth 4 -InputObject @(New-TestManifestEntry $script:plan.Decoys[0].Path) | Set-Content -LiteralPath $script:plan.ManifestFile

        Invoke-KaanCanarySentry -Decommission | Should -BeTrue

        Test-Path -LiteralPath (Join-Path $target 'key_datas') | Should -BeTrue
    }

    It "removes the decoys of a deployment from the old profile vault and restores its audit setting" {
        $null = New-Item -ItemType Directory -Path $script:plan.LegacyVaultDir, (Split-Path -Parent $script:plan.Decoys[0].Path) -Force
        Set-Content -LiteralPath $script:plan.Decoys[0].Path -Value 'decoy'
        ConvertTo-Json -Depth 4 -InputObject @(New-TestManifestEntry $script:plan.Decoys[0].Path @($script:plan.Decoys[0].AppRoot, (Split-Path -Parent $script:plan.Decoys[0].Path))) | Set-Content -LiteralPath $script:plan.LegacyManifestFile
        Set-Content -LiteralPath $script:plan.LegacyAuditBackupFile -Value '{"SettingValue":0}'

        Invoke-KaanCanarySentry -Decommission | Should -BeTrue

        Test-Path -LiteralPath $script:plan.Decoys[0].AppRoot | Should -BeFalse
        $script:auditSets[-1] | Should -Be '/set /subcategory:{0CCE921D-69AE-11D9-BED3-505054503030} /success:disable /failure:disable'
        Test-Path -LiteralPath $script:plan.LegacyVaultDir | Should -BeFalse
    }

    It "does not restore auditing from an untrusted backup and reports the failure" {
        $null = New-Item -ItemType Directory -Path $script:plan.LegacyVaultDir -Force
        Set-Content -LiteralPath $script:plan.LegacyAuditBackupFile -Value '{"SettingValue":0}'
        Mock Test-KaanTrustedStateFile { $false }

        Invoke-KaanCanarySentry -Decommission | Should -BeFalse

        $script:auditSets.Count | Should -Be 0
        Test-Path -LiteralPath $script:plan.LegacyAuditBackupFile | Should -BeTrue
    }

    It "does not record a file a program put at a decoy path since the last run" {
        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue
        [IO.File]::WriteAllText($script:plan.Decoys[0].Path, 'real telegram key data')

        Invoke-KaanCanarySentry -DeployDecoys | Out-Null

        @((Get-Content -LiteralPath $script:plan.ManifestFile -Raw | ConvertFrom-Json) | ForEach-Object { $_ } | Where-Object { $_.Path -eq $script:plan.Decoys[0].Path }).Count | Should -Be 0
        Get-Content -LiteralPath $script:plan.Decoys[0].Path -Raw | Should -Be 'real telegram key data'
    }

    It "saves Token Protector's original audit setting when it switched auditing on first" {
        $tp = Join-Path $script:root 'TokenProtector_20260101_000000.json'
        Set-Content -LiteralPath $tp -Value '{"AuditBefore":0,"AuditChanged":true,"Folders":[]}'
        Mock Get-KaanTrustedBackupFile { Get-Item -LiteralPath $tp } -ParameterFilter { $Filter -eq 'TokenProtector_*.json' }
        # The current setting is the one Token Protector made
        Mock Invoke-KaanNativeTool {
            if ($Arguments[0] -eq '/get') { return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = 'PC,System,x,{0CCE921D-69AE-11D9-BED3-505054503030},x,,1' } }
            $script:auditSets.Add(($Arguments -join ' '))
            [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' }
        }

        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue

        (Get-Content -LiteralPath $script:plan.AuditBackupFile -Raw | ConvertFrom-Json).SettingValue | Should -Be 0
    }

    It "leaves auditing on while Token Protector still relies on it" {
        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue
        $setsAfterDeploy = $script:auditSets.Count
        $tp = Join-Path $script:root 'TokenProtector_20260101_000000.json'
        Set-Content -LiteralPath $tp -Value '{"AuditBefore":0,"AuditChanged":true,"Folders":[]}'
        Mock Get-KaanTrustedBackupFile { Get-Item -LiteralPath $tp } -ParameterFilter { $Filter -eq 'TokenProtector_*.json' }

        Invoke-KaanCanarySentry -Decommission | Should -BeTrue

        $script:auditSets.Count | Should -Be $setsAfterDeploy
        Test-Path -LiteralPath $script:plan.AuditBackupFile | Should -BeFalse
    }

    It "keeps its records in the hardened vault, set up before anything is written" {
        Mock Set-KaanSecureDirectory { $null = New-Item -ItemType Directory -Path $Path -Force; $true }

        Invoke-KaanCanarySentry -DeployDecoys | Should -BeTrue

        Should -Invoke Set-KaanSecureDirectory -Times 1 -Exactly -ParameterFilter { $Path -eq $script:plan.VaultDir }
        Test-Path -LiteralPath $script:plan.ManifestFile | Should -BeTrue
        Test-Path -LiteralPath $script:plan.LegacyVaultDir | Should -BeFalse
    }

    It "only lists what it would do in DryRun" {
        Invoke-KaanCanarySentry -DeployDecoys -DryRun | Should -BeTrue

        $script:auditSets.Count | Should -Be 0
        Test-Path -LiteralPath $script:plan.VaultDir | Should -BeFalse
    }
}

Describe "Invoke-KaanCanaryShield and Undo-KaanCanaryShield wrappers" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCanaryShield.ps1")
        . (Join-Path $script:repoRoot "functions\public\Undo-KaanCanaryShield.ps1")
    }

    It "delegates deployment to Invoke-KaanCanarySentry -DeployDecoys" {
        Mock Invoke-KaanCanarySentry { $true } -ParameterFilter { $DeployDecoys -eq $true }
        Invoke-KaanCanaryShield | Should -BeTrue
        Should -Invoke -CommandName Invoke-KaanCanarySentry -Times 1 -ParameterFilter { $DeployDecoys -eq $true }
    }

    It "delegates undo to Invoke-KaanCanarySentry -Decommission via -Undo" {
        Mock Invoke-KaanCanarySentry { $true } -ParameterFilter { $Decommission -eq $true }
        Invoke-KaanCanaryShield -Undo | Should -BeTrue
        Should -Invoke -CommandName Invoke-KaanCanarySentry -Times 1 -ParameterFilter { $Decommission -eq $true }
    }

    It "delegates decommission via Undo-KaanCanaryShield" {
        Mock Invoke-KaanCanarySentry { $true } -ParameterFilter { $Decommission -eq $true }
        Undo-KaanCanaryShield | Should -BeTrue
        Should -Invoke -CommandName Invoke-KaanCanarySentry -Times 1 -ParameterFilter { $Decommission -eq $true }
    }
}

