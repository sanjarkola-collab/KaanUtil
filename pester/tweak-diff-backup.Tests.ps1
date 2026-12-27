BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanTweakOsCompatibility.ps1")
    . (Join-Path $script:repoRoot "functions\private\Save-KaanTweakBackup.ps1")
    . (Join-Path $script:repoRoot "functions\public\Get-KaanTweakDiffPreview.ps1")

    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Set-WinUtilService { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $StartupType) $null = $Name, $StartupType  }
}

Describe "Tweak diff preview and pre-tweak backup/restore" {
    BeforeEach {
        $script:regTestPath = "HKCU:\Software\KaanUtilPesterTest_$([guid]::NewGuid().ToString('N').Substring(0,8))"
        New-Item -Path $script:regTestPath -Force | Out-Null
        Set-ItemProperty -Path $script:regTestPath -Name "AlreadySet" -Value 1 -Type DWord
        Set-ItemProperty -Path $script:regTestPath -Name "NeedsChange" -Value 0 -Type DWord

        $script:sync = [Hashtable]::Synchronized(@{
            configs = @{
                tweaks = [pscustomobject]@{
                    TweakAlready = [pscustomobject]@{
                        Content = "Already Applied"
                        Risk = "safe"
                        Reversible = $true
                        registry = @(
                            [pscustomobject]@{ Path = $script:regTestPath; Name = "AlreadySet"; Type = "DWord"; Value = "1"; OriginalValue = "0" }
                        )
                    }
                    TweakWillApply = [pscustomobject]@{
                        Content = "Needs Apply"
                        Risk = "advanced"
                        Reversible = $true
                        registry = @(
                            [pscustomobject]@{ Path = $script:regTestPath; Name = "NeedsChange"; Type = "DWord"; Value = "1"; OriginalValue = "0" },
                            [pscustomobject]@{ Path = $script:regTestPath; Name = "AbsentKey"; Type = "DWord"; Value = "1"; OriginalValue = "<RemoveEntry>" }
                        )
                    }
                    TweakIncompat = [pscustomobject]@{
                        Content = "Future Build"
                        MinBuild = 99999
                        Risk = "caution"
                        Reversible = $true
                        registry = @(
                            [pscustomobject]@{ Path = $script:regTestPath; Name = "AlreadySet"; Type = "DWord"; Value = "0"; OriginalValue = "1" }
                        )
                    }
                }
            }
        })
    }

    AfterEach {
        if (Test-Path -LiteralPath $script:regTestPath) {
            Remove-Item -LiteralPath $script:regTestPath -Recurse -Force -ErrorAction SilentlyContinue
        }
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "classifies AlreadyApplied, WillApply, IncompatibleOs, and HighRisk in Get-KaanTweakDiffPreview" {
        $preview = Get-KaanTweakDiffPreview -TweakKeys @('TweakAlready', 'TweakWillApply', 'TweakIncompat') -BuildNumber 26100

        $preview.Summary.Total | Should -Be 3
        $preview.Summary.AlreadyApplied | Should -Be 1
        $preview.Summary.WillApply | Should -Be 1
        $preview.Summary.IncompatibleOs | Should -Be 1
        $preview.Summary.HighRisk | Should -Be 2

        ($preview.Items | Where-Object Key -eq 'TweakWillApply').Changes.Count | Should -Be 2
    }

    It "writes nothing in Save-KaanTweakBackup -DryRun" {
        $dryDir = Join-Path $TestDrive "dry_backups"
        $res = Save-KaanTweakBackup -TweakKeys @('TweakWillApply') -BackupDir $dryDir -DryRun
        $res.Success | Should -BeTrue
        $res.DryRun | Should -BeTrue
        Test-Path -LiteralPath $dryDir | Should -BeFalse
    }

    It "round-trips backup and restore including __ABSENT__ removal and detects SHA-256 tampering" {
        $bakDir = Join-Path $TestDrive "backups"
        $bak = Save-KaanTweakBackup -TweakKeys @('TweakWillApply') -BackupDir $bakDir
        $bak.Success | Should -BeTrue
        Test-Path -LiteralPath $bak.Path -PathType Leaf | Should -BeTrue

        # Simulate applying tweak
        Set-ItemProperty -Path $script:regTestPath -Name "NeedsChange" -Value 1 -Type DWord
        Set-ItemProperty -Path $script:regTestPath -Name "AbsentKey" -Value 1 -Type DWord

        # Restore
        $restored = Restore-KaanTweakBackup -BackupPath $bak.Path
        $restored.Success | Should -BeTrue
        $restored.RestoredRegistry | Should -Be 2

        (Get-ItemProperty -Path $script:regTestPath -Name "NeedsChange").NeedsChange | Should -Be 0
        (Get-ItemProperty -Path $script:regTestPath).PSObject.Properties['AbsentKey'] | Should -BeNullOrEmpty

        # Tamper test
        $raw = Get-Content -LiteralPath $bak.Path -Raw
        $tampered = $raw -replace 'NeedsChange', 'TamperedKey'
        $tamperPath = Join-Path $bakDir "Tampered.json"
        [IO.File]::WriteAllText($tamperPath, $tampered, [Text.UTF8Encoding]::new($false))
        { Restore-KaanTweakBackup -BackupPath $tamperPath } | Should -Throw "*SHA-256*"
    }

    It "skips writing empty backup files when tweaks have 0 registry/service entries" {
        $script:sync.configs.tweaks | Add-Member -MemberType NoteProperty -Name 'TweakScriptOnly' -Value ([pscustomobject]@{
            Content      = 'Script Only'
            InvokeScript = @('Write-Output "noop"')
        }) -Force
        $emptyDir = Join-Path $TestDrive "empty_skip_backups"
        $res = Save-KaanTweakBackup -TweakKeys @('TweakScriptOnly') -BackupDir $emptyDir
        $res.Success | Should -BeTrue
        $res.EntryCount | Should -Be 0
        $res.Skipped | Should -BeTrue
        $res.Path | Should -BeNullOrEmpty
        Test-Path -LiteralPath $emptyDir | Should -BeFalse
    }

    It "honors DefaultState='true' and includes Current -> New diff details in SummaryText" {
        $script:sync.configs.tweaks | Add-Member -MemberType NoteProperty -Name 'TweakDefaultTrue' -Value ([pscustomobject]@{
            Content  = 'Default True'
            Risk     = 'safe'
            registry = @(
                [pscustomobject]@{ Path = $script:regTestPath; Name = 'MissingButDefaultTrue'; Type = 'DWord'; Value = '1'; OriginalValue = '0'; DefaultState = 'true' }
            )
        }) -Force

        $preview = Get-KaanTweakDiffPreview -TweakKeys @('TweakDefaultTrue', 'TweakWillApply') -BuildNumber 26100
        ($preview.Items | Where-Object Key -eq 'TweakDefaultTrue').Status | Should -Be 'AlreadyApplied'
        $preview.SummaryText | Should -Match 'NeedsChange: 0 -> 1'
    }
}

Describe "Invoke-WPFRestoreTweakBackup" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-WPFRestoreTweakBackup.ps1")
        function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
        function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Name, [scriptblock]$ScriptBlock, [hashtable]$Parameters, [string]$Description) $null = $Name, $ScriptBlock, $Parameters, $Description  }
        function Step-WinUtilJob { param([string]$Status, [int]$Percent) $null = $Status, $Percent  }
    }

    It "tells the user and starts no job when there is no backup" {
        $oldLocal = $env:LocalAppData
        $env:LocalAppData = Join-Path $TestDrive "empty_local"
        try {
            Mock Show-WinUtilMessage { "OK" }
            Mock Start-WinUtilJob { }
            Invoke-WPFRestoreTweakBackup
            Should -Invoke Show-WinUtilMessage -Times 1 -Exactly
            Should -Invoke Start-WinUtilJob -Times 0 -Exactly
        } finally {
            $env:LocalAppData = $oldLocal
        }
    }

    It "starts no job when the user declines" {
        $oldLocal = $env:LocalAppData
        $env:LocalAppData = Join-Path $TestDrive "local_with_backup"
        try {
            $dir = Join-Path $env:LocalAppData 'winutil\backups'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $dir 'TweakBackup_20260101_000000.json') -Value '{}'
            Mock Show-WinUtilMessage { "No" }
            Mock Start-WinUtilJob { }
            Invoke-WPFRestoreTweakBackup
            Should -Invoke Start-WinUtilJob -Times 0 -Exactly
        } finally {
            $env:LocalAppData = $oldLocal
        }
    }

    It "starts the restore job when the user agrees" {
        $oldLocal = $env:LocalAppData
        $env:LocalAppData = Join-Path $TestDrive "local_with_backup2"
        try {
            $dir = Join-Path $env:LocalAppData 'winutil\backups'
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $dir 'TweakBackup_20260101_000000.json') -Value '{}'
            Mock Show-WinUtilMessage { "Yes" }
            Mock Start-WinUtilJob { }
            Invoke-WPFRestoreTweakBackup
            Should -Invoke Start-WinUtilJob -Times 1 -Exactly
        } finally {
            $env:LocalAppData = $oldLocal
        }
    }

    It "prefers unified backup root over legacy root and falls back to legacy when unified is empty" {
        $oldLocal = $env:LocalAppData
        $savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        $env:LocalAppData = Join-Path $TestDrive "legacy_fallback_local"
        $unifiedDir = Join-Path $TestDrive "unified_root\backups"
        $legacyDir = Join-Path $env:LocalAppData 'winutil\backups'
        New-Item -ItemType Directory -Path $unifiedDir -Force | Out-Null
        New-Item -ItemType Directory -Path $legacyDir -Force | Out-Null

        try {
            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive "unified_root") }))
            $legacyBak = Join-Path $legacyDir 'TweakBackup_20260101_000001.json'
            Set-Content -LiteralPath $legacyBak -Value '{}'

            Mock Show-WinUtilMessage { "Yes" }
            $script:capturedBackupPath = $null
            Mock Start-WinUtilJob {
                param($Name, $ScriptBlock, $Parameters, $Description); $null = $Name, $ScriptBlock, $Description;
                $script:capturedBackupPath = $Parameters.BackupPath
            }

            Invoke-WPFRestoreTweakBackup
            $script:capturedBackupPath | Should -Be $legacyBak

            $unifiedBak = Join-Path $unifiedDir 'TweakBackup_20260102_000001.json'
            Set-Content -LiteralPath $unifiedBak -Value '{}'
            Invoke-WPFRestoreTweakBackup
            $script:capturedBackupPath | Should -Be $unifiedBak
        } finally {
            $env:LocalAppData = $oldLocal
            Set-Variable -Name 'sync' -Scope Global -Value ($savedSync)
        }
    }
}

Describe "KaanUtil-TweakBackup-v2 LIFO Ledger, .reg Export, Atomic Writer & Unified Root" {
    BeforeEach {
        $script:v2RegPath = "HKCU:\Software\KaanUtilV2Test_$([guid]::NewGuid().ToString('N').Substring(0,8))"
        New-Item -Path $script:v2RegPath -Force | Out-Null
        Set-ItemProperty -Path $script:v2RegPath -Name "DWordVal" -Value 42 -Type DWord
        Set-ItemProperty -Path $script:v2RegPath -Name "QWordVal" -Value ([int64]8589934592) -Type QWord
        Set-ItemProperty -Path $script:v2RegPath -Name "StringVal" -Value "Hello" -Type String
        Set-ItemProperty -Path $script:v2RegPath -Name "ExpandVal" -Value "%SystemRoot%\System32" -Type ExpandString
        Set-ItemProperty -Path $script:v2RegPath -Name "BinaryVal" -Value ([byte[]]@(1, 2, 3, 255)) -Type Binary

        $script:sync = [Hashtable]::Synchronized(@{
            winutildir = (Join-Path $TestDrive ([guid]::NewGuid().ToString('N')))
            configs = @{
                tweaks = [pscustomobject]@{
                    TweakKinds = [pscustomobject]@{
                        Content = "All Registry Kinds"
                        registry = @(
                            [pscustomobject]@{ Path = $script:v2RegPath; Name = "DWordVal"; Type = "DWord"; Value = "99" },
                            [pscustomobject]@{ Path = $script:v2RegPath; Name = "QWordVal"; Type = "QWord"; Value = "123" },
                            [pscustomobject]@{ Path = $script:v2RegPath; Name = "StringVal"; Type = "String"; Value = "Changed" },
                            [pscustomobject]@{ Path = $script:v2RegPath; Name = "ExpandVal"; Type = "ExpandString"; Value = "%TEMP%" },
                            [pscustomobject]@{ Path = $script:v2RegPath; Name = "BinaryVal"; Type = "Binary"; Value = ([byte[]]@(9)) },
                            [pscustomobject]@{ Path = $script:v2RegPath; Name = "NewAbsentVal"; Type = "DWord"; Value = "1" }
                        )
                    }
                }
                crysistweaks = [pscustomobject]@{}
            }
        })
    }

    AfterEach {
        if (Test-Path -LiteralPath $script:v2RegPath) {
            Remove-Item -LiteralPath $script:v2RegPath -Recurse -Force -ErrorAction SilentlyContinue
        }
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "writes KaanUtil-TweakBackup-v2 with OriginalKind, __ABSENT__, .reg UTF-16 LE BOM export, and zero .tmp leftovers" {
        $bakDir = Join-Path $TestDrive "v2_backups"
        $bak = Save-KaanTweakBackup -TweakKeys @('TweakKinds') -BackupDir $bakDir

        $bak.Success | Should -BeTrue
        $bak.EntryCount | Should -Be 6
        Test-Path -LiteralPath $bak.Path -PathType Leaf | Should -BeTrue
        Test-Path -LiteralPath $bak.RegExportPath -PathType Leaf | Should -BeTrue
        @(Get-ChildItem -LiteralPath $bakDir -Filter '*.tmp.*' -File).Count | Should -Be 0

        $envelope = Get-Content -LiteralPath $bak.Path -Raw | ConvertFrom-Json
        $envelope.Format | Should -Be 'KaanUtil-TweakBackup-v2'
        $state = $envelope.StateJson | ConvertFrom-Json
        @($state.Steps).Count | Should -Be 6

        ($state.Steps | Where-Object Name -eq 'DWordVal').OriginalKind | Should -Be 'DWord'
        ($state.Steps | Where-Object Name -eq 'QWordVal').OriginalKind | Should -Be 'QWord'
        ($state.Steps | Where-Object Name -eq 'ExpandVal').OriginalKind | Should -Be 'ExpandString'
        ($state.Steps | Where-Object Name -eq 'ExpandVal').OriginalValue | Should -Be '%SystemRoot%\System32'
        ($state.Steps | Where-Object Name -eq 'BinaryVal').OriginalKind | Should -Be 'Binary'
        ($state.Steps | Where-Object Name -eq 'NewAbsentVal').Existed | Should -BeFalse
        ($state.Steps | Where-Object Name -eq 'NewAbsentVal').OriginalValue | Should -Be '__ABSENT__'

        $regBytes = [System.IO.File]::ReadAllBytes($bak.RegExportPath)
        $regBytes[0] | Should -Be 0xFF
        $regBytes[1] | Should -Be 0xFE
        $regText = [System.Text.Encoding]::Unicode.GetString($regBytes, 2, $regBytes.Length - 2)
        $regText | Should -Match 'Windows Registry Editor Version 5\.00'
        $regText | Should -Match '"DWordVal"=dword:0000002a'
        $regText | Should -Match '"NewAbsentVal"=-'

        # Mutate all values and restore
        Set-ItemProperty -Path $script:v2RegPath -Name "DWordVal" -Value 99 -Type DWord
        Set-ItemProperty -Path $script:v2RegPath -Name "QWordVal" -Value ([int64]123) -Type QWord
        Set-ItemProperty -Path $script:v2RegPath -Name "StringVal" -Value "Changed" -Type String
        Set-ItemProperty -Path $script:v2RegPath -Name "ExpandVal" -Value "%TEMP%" -Type ExpandString
        Set-ItemProperty -Path $script:v2RegPath -Name "BinaryVal" -Value ([byte[]]@(9, 8)) -Type Binary
        Set-ItemProperty -Path $script:v2RegPath -Name "NewAbsentVal" -Value 1 -Type DWord

        $restore = Restore-KaanTweakBackup -BackupPath $bak.Path
        $restore.Success | Should -BeTrue
        $restore.RestoredRegistry | Should -Be 6

        (Get-ItemProperty -Path $script:v2RegPath -Name "DWordVal").DWordVal | Should -Be 42
        (Get-ItemProperty -Path $script:v2RegPath -Name "QWordVal").QWordVal | Should -Be ([int64]8589934592)
        (Get-ItemProperty -Path $script:v2RegPath -Name "StringVal").StringVal | Should -Be "Hello"
        $restoredExpand = (Get-Item -LiteralPath $script:v2RegPath).GetValue("ExpandVal", $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        $restoredExpand | Should -Be '%SystemRoot%\System32'
        [byte[]](Get-ItemProperty -Path $script:v2RegPath -Name "BinaryVal").BinaryVal | Should -Be ([byte[]]@(1, 2, 3, 255))
        (Get-ItemProperty -Path $script:v2RegPath).PSObject.Properties['NewAbsentVal'] | Should -BeNullOrEmpty
    }

    It "executes Steps[] rollback in strict descending Index (LIFO) order" {
        $bakDir = Join-Path $TestDrive "lifo_backups"
        $executionOrder = [System.Collections.Generic.List[string]]::new()
        function Set-WinUtilRegistry {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
            param($Name, $Path, $Type, $Value); $null = $Path, $Type;
            $executionOrder.Add("$Name=$Value")
        }

        $steps = @(
            [pscustomobject]@{ Index = 0; TweakKey = 'T1'; Type = 'Registry'; Path = $script:v2RegPath; Name = 'First'; OriginalValue = 10; OriginalKind = 'DWord'; Existed = $true },
            [pscustomobject]@{ Index = 1; TweakKey = 'T1'; Type = 'Registry'; Path = $script:v2RegPath; Name = 'Second'; OriginalValue = 20; OriginalKind = 'DWord'; Existed = $true },
            [pscustomobject]@{ Index = 2; TweakKey = 'T2'; Type = 'Registry'; Path = $script:v2RegPath; Name = 'Third'; OriginalValue = 30; OriginalKind = 'DWord'; Existed = $true }
        )

        $bak = Save-KaanTweakBackup -Steps $steps -TweakKeys @('T1', 'T2') -BackupDir $bakDir
        $bak.Success | Should -BeTrue

        $restore = Restore-KaanTweakBackup -BackupPath $bak.Path
        $restore.Success | Should -BeTrue
        $executionOrder | Should -Be @('Third=30', 'Second=20', 'First=10')
    }

    It "writes atomically via Write-KaanAtomicTextFile without leaving temp files on create or overwrite" {
        $targetFile = Join-Path $TestDrive "atomic_dir\state.json"
        Write-KaanAtomicTextFile -Path $targetFile -Content '{"v":1}'
        (Get-Content -LiteralPath $targetFile -Raw) | Should -Be '{"v":1}'

        Write-KaanAtomicTextFile -Path $targetFile -Content '{"v":2}'
        (Get-Content -LiteralPath $targetFile -Raw) | Should -Be '{"v":2}'
        @(Get-ChildItem -LiteralPath (Split-Path -Parent $targetFile) -Filter '*.tmp.*' -File).Count | Should -Be 0
    }

    It "resolves Get-KaanUnifiedBackupRoot across explicit, TestDrive winutildir, redirected LocalAppData, and Get-KaanBackupRoot" {
        $oldLocal = $env:LocalAppData
        $savedSync = $script:sync
        try {
            Get-KaanUnifiedBackupRoot -BackupDirectory 'C:\CustomBackups' | Should -Be 'C:\CustomBackups'

            $script:sync = [hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive 'td_root') })
            Get-KaanUnifiedBackupRoot | Should -Be (Join-Path $script:sync.winutildir 'backups')

            $script:sync = $null
            $env:LocalAppData = Join-Path $TestDrive 'redir_local'
            Get-KaanUnifiedBackupRoot | Should -Be (Join-Path $env:LocalAppData 'winutil\backups')

            $env:LocalAppData = [Environment]::GetFolderPath('LocalApplicationData')
            Mock Get-Command { [pscustomobject]@{ Name = 'Get-KaanBackupRoot' } } -ParameterFilter { $Name -eq 'Get-KaanBackupRoot' }
            function Get-KaanBackupRoot { 'C:\HardenedTestRoot\backups' }
            Get-KaanUnifiedBackupRoot | Should -Be 'C:\HardenedTestRoot\backups'
        } finally {
            $env:LocalAppData = $oldLocal
            $script:sync = $savedSync
        }
    }

    It "supports Start-KaanRevertTransaction, Add-KaanRevertStep (first-capture-wins), and Complete-KaanRevertTransaction" {
        $bakDir = Join-Path $TestDrive "tx_backups"
        $tx = Start-KaanRevertTransaction -Name "TxTest" -BackupDir $bakDir
        Add-KaanRevertStep -TweakKey "T1" -Type "Registry" -Path $script:v2RegPath -Name "DWordVal" -OriginalKind "DWord" | Should -BeTrue
        # Mutate live value and attempt second capture for same target: must ignore second capture
        Set-ItemProperty -Path $script:v2RegPath -Name "DWordVal" -Value 777 -Type DWord
        Add-KaanRevertStep -TweakKey "T2" -Type "Registry" -Path $script:v2RegPath -Name "DWordVal" -OriginalKind "DWord" | Should -BeFalse

        $res = Complete-KaanRevertTransaction -Transaction $tx
        $res.Success | Should -BeTrue
        $res.EntryCount | Should -Be 1

        $restore = Restore-KaanTweakBackup -BackupPath $res.Path
        $restore.Success | Should -BeTrue
        (Get-ItemProperty -Path $script:v2RegPath -Name "DWordVal").DWordVal | Should -Be 42
    }
}

Describe "Condition Gate and AppX Allowlist Wiring" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Test-KaanAppxProtected.ps1")
        . (Join-Path $script:repoRoot "functions\private\Resolve-KaanTweakId.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")
        . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilTweaks.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanDeclarativeTweak.ps1")

        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
        function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
        function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name, $Type, $Value, $Owner, [switch]$DryRun); $null = $Path, $Name, $Type, $Value, $Owner, $DryRun;  $true }
        function Set-WinUtilRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $Path, $Type, $Value) $null = $Name, $Path, $Type, $Value  }
        function Remove-WinUtilAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name) $null = $Name  }
        function Remove-WinUtilProvisionedAPPX { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($PackageList) $null = $PackageList  }
    }

    It "skips incompatible tweaks safely (returns true + logs WARN) in Invoke-KaanTweak, Invoke-KaanCrysisTweak, and Invoke-KaanDeclarativeTweak" {
        $savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun = $false
            configs = @{
                tweaks = [pscustomobject]@{
                    FutureWinTweak = [pscustomobject]@{
                        Content  = 'Future Tweak'
                        MinBuild = 99999
                        registry = @([pscustomobject]@{ Path = 'HKCU:\Software\KaanTest'; Name = 'X'; Type = 'DWord'; Value = '1' })
                    }
                }
                crysistweaks = [pscustomobject]@{
                    FutureCrysisTweak = [pscustomobject]@{
                        Content  = 'Future Crysis'
                        MinBuild = 99999
                        registry = @([pscustomobject]@{ Path = 'HKCU:\Software\KaanTest'; Name = 'Y'; Type = 'DWord'; Value = '1' })
                    }
                }
            }
        }))
        try {
            Mock Write-KaanUiLog { }
            Mock Set-KaanRegistry { $true }

            (Invoke-KaanTweak -TweakId 'FutureWinTweak') | Should -BeTrue
            (Invoke-KaanCrysisTweak -TweakKey 'FutureCrysisTweak') | Should -BeTrue
            (Invoke-KaanDeclarativeTweak -TweakKey 'FutureCrysisTweak') | Should -BeTrue

            Should -Invoke Set-KaanRegistry -Times 0 -Exactly
            Should -Invoke Write-KaanUiLog -Times 3 -Exactly -ParameterFilter { $Level -eq 'WARN' -and $Message -like 'Tweak skipped*' }
        } finally {
            Set-Variable -Name 'sync' -Scope Global -Value ($savedSync)
        }
    }

    It "blocks removal of protected AppX packages in Invoke-KaanTweak and Invoke-WinUtilTweaks" {
        $savedSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun = $false
            configs = @{
                tweaks = [pscustomobject]@{
                    RemoveProtectedApp = [pscustomobject]@{
                        appx = @('Microsoft.WindowsStore', 'Contoso.UnprotectedApp')
                    }
                }
                appx = [pscustomobject]@{
                    WPFAppxMicrosoft_WindowsStore = [pscustomobject]@{
                        Content   = 'Microsoft Store'
                        PackageId = 'Microsoft.WindowsStore'
                        Protected = $true
                    }
                }
            }
        }))
        try {
            Mock Write-KaanUiLog { }
            Mock Write-WinUtilLog { }
            Mock Remove-WinUtilAPPX { }
            Mock Remove-WinUtilProvisionedAPPX { }

            (Invoke-KaanTweak -TweakId 'WPFAppxMicrosoft_WindowsStore') | Should -BeFalse
            Should -Invoke Remove-WinUtilAPPX -Times 0 -Exactly

            Invoke-WinUtilTweaks -CheckBox 'RemoveProtectedApp'
            Should -Invoke Remove-WinUtilAPPX -Times 1 -Exactly -ParameterFilter { $Name -eq 'Contoso.UnprotectedApp' }
            Should -Invoke Remove-WinUtilAPPX -Times 0 -Exactly -ParameterFilter { $Name -eq 'Microsoft.WindowsStore' }
        } finally {
            Set-Variable -Name 'sync' -Scope Global -Value ($savedSync)
        }
    }
}

Describe "Restore-KaanTweakBackup with Set-WinUtilRegistry loaded (ExpandString & High-Bit DWord)" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Set-WinUtilRegistry.ps1")
    }

    BeforeEach {
        $script:probe4bRegPath = "HKCU:\Software\KaanUtilProbe4b_$([guid]::NewGuid().ToString('N').Substring(0,8))"
        New-Item -Path $script:probe4bRegPath -Force | Out-Null
        Set-ItemProperty -LiteralPath $script:probe4bRegPath -Name "ExpandVal" -Value "%SystemRoot%\System32" -Type ExpandString
        Set-ItemProperty -LiteralPath $script:probe4bRegPath -Name "HighDword" -Value ([int32]-1) -Type DWord
        Set-ItemProperty -LiteralPath $script:probe4bRegPath -Name "HighQword" -Value ([int64]-1) -Type QWord

        $script:sync = [Hashtable]::Synchronized(@{
            winutildir = (Join-Path $TestDrive ([guid]::NewGuid().ToString('N')))
            configs = @{
                tweaks = [pscustomobject]@{
                    TweakProbe4b = [pscustomobject]@{
                        Content = "Probe4b ExpandString and HighBit DWord"
                        registry = @(
                            [pscustomobject]@{ Path = $script:probe4bRegPath; Name = "ExpandVal"; Type = "ExpandString"; Value = "%TEMP%" },
                            [pscustomobject]@{ Path = $script:probe4bRegPath; Name = "HighDword"; Type = "DWord"; Value = "0" },
                            [pscustomobject]@{ Path = $script:probe4bRegPath; Name = "HighQword"; Type = "QWord"; Value = "0" }
                        )
                    }
                }
                crysistweaks = [pscustomobject]@{}
            }
        })
        Mock Write-Host { }
    }

    AfterEach {
        if (Test-Path -LiteralPath $script:probe4bRegPath) {
            Remove-Item -LiteralPath $script:probe4bRegPath -Recurse -Force -ErrorAction SilentlyContinue
        }
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "restores unexpanded ExpandString and high-bit DWord (0xFFFFFFFF) cleanly when Set-WinUtilRegistry is loaded" {
        $bakDir = Join-Path $TestDrive "probe4b_backups"
        $bak = Save-KaanTweakBackup -TweakKeys @('TweakProbe4b') -BackupDir $bakDir
        $bak.Success | Should -BeTrue
        $bak.EntryCount | Should -Be 3

        Set-ItemProperty -LiteralPath $script:probe4bRegPath -Name "ExpandVal" -Value "C:\Changed" -Type ExpandString
        Set-ItemProperty -LiteralPath $script:probe4bRegPath -Name "HighDword" -Value 0 -Type DWord
        Set-ItemProperty -LiteralPath $script:probe4bRegPath -Name "HighQword" -Value ([int64]0) -Type QWord

        $restored = Restore-KaanTweakBackup -BackupPath $bak.Path
        $restored.Success | Should -BeTrue
        $restored.Errors.Count | Should -Be 0
        $restored.RestoredRegistry | Should -Be 3

        $regKey = Get-Item -LiteralPath $script:probe4bRegPath
        try {
            $regKey.GetValue("ExpandVal", $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) | Should -Be '%SystemRoot%\System32'
            $regKey.GetValueKind("ExpandVal") | Should -Be ([Microsoft.Win32.RegistryValueKind]::ExpandString)
            ([int64]$regKey.GetValue("HighDword") -band 0xFFFFFFFFL) | Should -Be 0xFFFFFFFFL
            $regKey.GetValue("HighQword") | Should -Be ([int64]-1)
        } finally {
            $regKey.Dispose()
        }
    }

    It "verifies direct Set-WinUtilRegistry calls for ExpandString and signed/unsigned high-bit DWord" {
        { Set-WinUtilRegistry -Path $script:probe4bRegPath -Name "DirectExpand" -Type "ExpandString" -Value "%SystemRoot%\System32" } | Should -Not -Throw
        { Set-WinUtilRegistry -Path $script:probe4bRegPath -Name "DirectHighSigned" -Type "DWord" -Value ([int32]-1) } | Should -Not -Throw
        { Set-WinUtilRegistry -Path $script:probe4bRegPath -Name "DirectHighUint" -Type "DWord" -Value ([int64]4294967295) } | Should -Not -Throw

        $regKey = Get-Item -LiteralPath $script:probe4bRegPath
        try {
            $regKey.GetValue("DirectExpand", $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) | Should -Be '%SystemRoot%\System32'
            ([int64]$regKey.GetValue("DirectHighSigned") -band 0xFFFFFFFFL) | Should -Be 0xFFFFFFFFL
            ([int64]$regKey.GetValue("DirectHighUint") -band 0xFFFFFFFFL) | Should -Be 0xFFFFFFFFL
        } finally {
            $regKey.Dispose()
        }
    }
}