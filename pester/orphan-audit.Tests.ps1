#===========================================================================
# Tests - Orphan & Leftover Audit + 2026 Win11Debloat Tweaks + Temp/Repair Regressions
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    . (Join-Path $script:repoRoot 'functions\private\Get-KaanEnvironmentPathValue.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Set-KaanEnvironmentPathValue.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Test-KaanAdminElevation.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanOrphanAudit.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Get-KaanTrustedToolRoots.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Clear-KaanTempFiles.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Get-KaanDpcLatency.ps1')

    function Write-KaanUiLog {
        param($Level, $Component, $Message)
        $null = $Level
        $null = $Component
        $null = $Message
    }
    function Save-KaanTrustedBackupFile {
        param($Name, $Content, $Component)
        $null = $Name, $Content, $Component
        return $null
    }
    function Get-KaanMsiDeviceList { @() }
}

Describe 'Invoke-KaanOrphanAudit' {
    It 'simulates read-only audit safely in DryRun without touching system state' {
        $res = Invoke-KaanOrphanAudit -DryRun
        $res | Should -Not -BeNullOrEmpty
        $res.DryRun | Should -BeTrue
        $res.TotalFindings | Should -Be 0
        $res.CleanedPathCount | Should -Be 0
        $res.BackupPath | Should -BeNullOrEmpty
    }

    It 'returns structured audit report on live read-only scan without deleting anything' {
        $res = Invoke-KaanOrphanAudit
        $res | Should -Not -BeNullOrEmpty
        $res.DryRun | Should -BeFalse
        $res.CleanedPathCount | Should -Be 0
        $res.PSObject.Properties['DeadPathEntries'] | Should -Not -BeNullOrEmpty
        $res.PSObject.Properties['DuplicatePathEntries'] | Should -Not -BeNullOrEmpty
        $res.PSObject.Properties['BrokenShortcuts'] | Should -Not -BeNullOrEmpty
        $res.PSObject.Properties['OrphanUninstallEntries'] | Should -Not -BeNullOrEmpty
        $res.PSObject.Properties['GhostServices'] | Should -Not -BeNullOrEmpty
        $res.StaleDumpFileCount | Should -BeGreaterOrEqual 0
        $res.StaleDumpSizeMB | Should -BeGreaterOrEqual 0.0
    }

    It 'preserves REG_EXPAND_SZ, quoted valid dirs, %VAR%, UNC paths and writes JSON backup on -CleanDeadPath' {
        $validDir = Join-Path $TestDrive 'Valid Dir With Space'
        $validDir2 = Join-Path $TestDrive 'ValidTwo'
        $null = New-Item -ItemType Directory -Path $validDir -Force
        $null = New-Item -ItemType Directory -Path $validDir2 -Force
        $deadDir = Join-Path $TestDrive 'DefinitelyMissingDir_999'

        $userRaw = "`"$validDir`";$validDir2;$validDir2\;$deadDir;%UNKNOWN_KAAN_VAR%\bin;\\nas-server\share\tools"
        $machRaw = "%SystemRoot%\system32;$deadDir"

        $script:savedBackupJson = $null
        $script:writtenPaths = @{}

        Mock Test-KaanAdminElevation { $true }
        Mock Get-KaanEnvironmentPathValue {
            param($Scope)
            if ($Scope -eq 'User') {
                return [pscustomobject]@{ Scope = 'User'; Value = $userRaw; ValueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
            }
            return [pscustomobject]@{ Scope = 'Machine'; Value = $machRaw; ValueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
        }
        Mock Save-KaanTrustedBackupFile {
            param($Name, $Content, $Component)
            $null = $Component
            $script:savedBackupJson = $Content
            return (Join-Path $TestDrive $Name)
        }
        Mock Set-KaanEnvironmentPathValue {
            param($Scope, $Value, $ValueKind)
            $script:writtenPaths[$Scope] = [pscustomobject]@{ Value = $Value; ValueKind = $ValueKind }
            return $true
        }

        $res = Invoke-KaanOrphanAudit -CleanDeadPath
        $res.CleanedPathCount | Should -Be 3
        $res.BackupPath | Should -Not -BeNullOrEmpty

        $bkpObj = $script:savedBackupJson | ConvertFrom-Json
        $bkpObj.UserPath | Should -Be $userRaw
        $bkpObj.MachinePath | Should -Be $machRaw
        $bkpObj.MachineValueKind | Should -Be 'ExpandString'

        $script:writtenPaths['User'].ValueKind | Should -Be ([Microsoft.Win32.RegistryValueKind]::ExpandString)
        $script:writtenPaths['User'].Value | Should -Be "`"$validDir`";$validDir2;%UNKNOWN_KAAN_VAR%\bin;\\nas-server\share\tools"
        $script:writtenPaths['Machine'].ValueKind | Should -Be ([Microsoft.Win32.RegistryValueKind]::ExpandString)
        $script:writtenPaths['Machine'].Value | Should -Be '%SystemRoot%\system32'
    }

    It 'aborts -CleanDeadPath without modifying PATH when backup fails' {
        $deadDir = Join-Path $TestDrive 'MissingBackupAbort_888'
        Mock Test-KaanAdminElevation { $true }
        Mock Get-KaanEnvironmentPathValue {
            param($Scope)
            if ($Scope -eq 'User') {
                return [pscustomobject]@{ Scope = 'User'; Value = "$env:SystemRoot;$deadDir"; ValueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
            }
            return $null
        }
        Mock Save-KaanTrustedBackupFile { return $null }
        Mock Set-KaanEnvironmentPathValue { throw 'Should never be called when backup fails' }

        $res = Invoke-KaanOrphanAudit -CleanDeadPath
        $res.CleanedPathCount | Should -Be 0
        Should -Not -Invoke -CommandName Set-KaanEnvironmentPathValue
    }

    It 'does not claim cleaned entries or SUCCESS when registry write fails' {
        $deadDir = Join-Path $TestDrive 'MissingWriteFail_777'
        Mock Test-KaanAdminElevation { $true }
        Mock Get-KaanEnvironmentPathValue {
            param($Scope)
            if ($Scope -eq 'User') {
                return [pscustomobject]@{ Scope = 'User'; Value = "$env:SystemRoot;$deadDir"; ValueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
            }
            return $null
        }
        Mock Save-KaanTrustedBackupFile { param($Name) Join-Path $TestDrive $Name }
        Mock Set-KaanEnvironmentPathValue { throw 'Simulated access denied' }
        Mock Write-KaanUiLog { }

        $res = Invoke-KaanOrphanAudit -CleanDeadPath
        $res.CleanedPathCount | Should -Be 0
        Should -Not -Invoke -CommandName Write-KaanUiLog -ParameterFilter {
            $Level -eq 'SUCCESS' -and $Message -like '*PATH temizlendi*'
        }
    }

    It 'skips Machine PATH cleanup without writing a backup when caller is non-admin and User PATH is clean' {
        $deadDir = Join-Path $TestDrive 'MissingMachineOnly_666'
        Mock Test-KaanAdminElevation { $false }
        Mock Get-KaanEnvironmentPathValue {
            param($Scope)
            if ($Scope -eq 'User') {
                return [pscustomobject]@{ Scope = 'User'; Value = $env:SystemRoot; ValueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
            }
            return [pscustomobject]@{ Scope = 'Machine'; Value = "%SystemRoot%\system32;$deadDir"; ValueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString }
        }
        Mock Save-KaanTrustedBackupFile { throw 'Should not write backup when no writable scope has cleanable items' }
        Mock Set-KaanEnvironmentPathValue { throw 'Should not write Machine PATH when non-admin' }

        $res = Invoke-KaanOrphanAudit -CleanDeadPath
        $res.CleanedPathCount | Should -Be 0
        $res.BackupPath | Should -BeNullOrEmpty
        Should -Not -Invoke -CommandName Save-KaanTrustedBackupFile
        Should -Not -Invoke -CommandName Set-KaanEnvironmentPathValue
    }
}

Describe 'WPFTweaksRemoveOneDrive try/finally ACL restoration & hidden file protection' {
    It 'removes *S-1-5-32-544 deny ACL even when uninstaller fails and preserves folders with hidden files' {
        $tweaksJson = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\tweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $scriptBody = [string]$tweaksJson.WPFTweaksRemoveOneDrive.InvokeScript[0]

        $scriptBody | Should -Match 'try\s*\{'
        $scriptBody | Should -Match 'finally\s*\{'
        $scriptBody | Should -Match 'icacls\s+\$OneDrivePath\s+/remove:d\s+"\*S-1-5-32-544"'
        $scriptBody | Should -Match 'Get-ChildItem\s+-LiteralPath\s+\$OneDrivePath\s+-Force'

        # Verify real icacls try/finally restoration and hidden-file guard in an isolated TestDrive sandbox
        $sandboxOd = Join-Path $TestDrive ('OneDriveSandbox_' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $sandboxOd -Force
        $hiddenFile = Join-Path $sandboxOd '.env'
        [IO.File]::WriteAllText($hiddenFile, 'secret=keep')
        (Get-Item -LiteralPath $hiddenFile).Attributes = [IO.FileAttributes]::Hidden

        $protected = $false
        try {
            try {
                $null = & icacls $sandboxOd /deny "*S-1-5-32-544:(D,DC)" 2>&1
                $protected = ($LASTEXITCODE -eq 0)
                throw 'Simulated OneDriveSetup failure'
            } finally {
                if ($protected -and (Test-Path -LiteralPath $sandboxOd)) {
                    $null = & icacls $sandboxOd /remove:d "*S-1-5-32-544" 2>&1
                }
            }
        } catch {
            $null = $_
        }

        $remainingDeny = @((Get-Acl -LiteralPath $sandboxOd).Access | Where-Object { $_.AccessControlType -eq 'Deny' })
        $remainingDeny.Count | Should -Be 0 -Because 'finally block must always remove temporary deny ACL on error'

        $hasItemsWithForce = @(Get-ChildItem -LiteralPath $sandboxOd -Force -ErrorAction SilentlyContinue).Count -gt 0
        $hasItemsWithForce | Should -BeTrue -Because 'Get-ChildItem -Force must detect hidden user files before deleting OneDrive folder'
    }
}

Describe 'Clear-KaanTempFiles PS7 remoteIpMoProxy protection' {
    It 'preserves >24h old remoteIpMoProxy_* directories while removing ordinary old temp folders' {
        Mock Get-KaanTrustedToolRoots { @() }
        Mock Test-KaanTrustedToolPath { $false }
        $sandbox = Join-Path $TestDrive ('temp_proxy_' + [guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $sandbox -Force
        $proxyDir = Join-Path $sandbox 'remoteIpMoProxy_Appx_2.0.1.0_localhost_abc123'
        $staleDir = Join-Path $sandbox 'old_garbage_dir'
        $null = New-Item -ItemType Directory -Path $proxyDir -Force
        $null = New-Item -ItemType Directory -Path $staleDir -Force
        $oldStamp = (Get-Date).AddHours(-48)
        (Get-Item -LiteralPath $proxyDir).CreationTime = $oldStamp
        (Get-Item -LiteralPath $proxyDir).LastWriteTime = $oldStamp
        (Get-Item -LiteralPath $staleDir).CreationTime = $oldStamp
        (Get-Item -LiteralPath $staleDir).LastWriteTime = $oldStamp

        $prevTemp = $env:TEMP
        $prevSysRoot = $env:SystemRoot
        try {
            $env:TEMP = $sandbox
            $env:SystemRoot = Join-Path $sandbox 'fake_sysroot'
            $ok = Clear-KaanTempFiles
            $ok | Should -BeTrue
            Test-Path -LiteralPath $proxyDir | Should -BeTrue -Because 'PS7 compatibility proxy folders must never be deleted'
            Test-Path -LiteralPath $staleDir | Should -BeFalse -Because 'ordinary >24h old folders should still be removed'
        } finally {
            $env:TEMP = $prevTemp
            $env:SystemRoot = $prevSysRoot
        }
    }
}

Describe 'Get-KaanDpcLatency combined high-DPC and MSI status' {
    It 'preserves MSI recommendation in Status even when DPC time exceeds 5%' {
        Mock Get-Counter {
            [pscustomobject]@{
                CounterSamples = @(
                    [pscustomobject]@{ Path = '\Processor Information(_Total)\% DPC Time'; CookedValue = 9.0 },
                    [pscustomobject]@{ Path = '\Processor Information(_Total)\% Interrupt Time'; CookedValue = 1.0 },
                    [pscustomobject]@{ Path = '\Processor Information(_Total)\DPCs Queued/sec'; CookedValue = 1500 },
                    [pscustomobject]@{ Path = '\Processor Information(_Total)\Interrupts/sec'; CookedValue = 2500 }
                )
            }
        }
        Mock Get-KaanMsiDeviceList {
            @([pscustomobject]@{ Name = 'Test GPU'; Category = 'GPU'; MSISupported = 0; Service = 'nvlddmkm'; Driver = 'nvlddmkm.sys' })
        }

        $report = Get-KaanDpcLatency
        $report.Status | Should -Match 'Yuksek Gecikme'
        $report.Status | Should -Match 'MSI'
        $report.MsiRecommendation | Should -Match 'Enable-KaanMsiMode'
    }
}

Describe '2026 Win11Debloat & Chrome AI declarative tweaks in config/kaantweaks.json' {
    BeforeAll {
        $script:ktJson = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaantweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:twJson = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\tweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        . (Join-Path $script:repoRoot 'functions\private\Get-KaanAiPolicyCatalog.ps1')
    }

    It 'defines <Key> with reversible registry entries and Invoke-KaanCrysisTweak wiring' -TestCases @(
        @{ Key = 'WPFTweaksChromeAiFeatures'; MinReg = 16 },
        @{ Key = 'WPFTweaksDisableEdgeStartupBoost'; MinReg = 2 },
        @{ Key = 'WPFTweaksHagsLowLatency'; MinReg = 1 },
        @{ Key = 'WPFTweaksPreventBitLockerAutoEncryption'; MinReg = 1 },
        @{ Key = 'WPFTweaksDisableExplorerPreload'; MinReg = 1 },
        @{ Key = 'WPFTweaksDisableStartWebView2AndPhoneLink'; MinReg = 2 },
        @{ Key = 'WPFTweaksDisableStartupDelayAndCoInstallers'; MinReg = 3 },
        @{ Key = 'WPFTweaksDisableUpdateAsap'; MinReg = 1 }
    ) {
        param([string]$Key, [int]$MinReg)
        $entry = $script:ktJson.$Key
        $entry | Should -Not -BeNullOrEmpty
        $entry.function | Should -Be 'Invoke-KaanCrysisTweak'
        $entry.Risk | Should -Be 'safe'
        @($entry.registry).Count | Should -BeGreaterOrEqual $MinReg
        foreach ($reg in @($entry.registry)) {
            $reg.PSObject.Properties['OriginalValue'] | Should -Not -BeNullOrEmpty
            ([string]$reg.Value) | Should -Not -Be ([string]$reg.OriginalValue)
        }
    }

    It 'includes DisableConsumerAccountStateContent in Get-KaanAiPolicyCatalog OfgbAds section' {
        $ofgb = @(Get-KaanAiPolicyCatalog -Section 'OfgbAds')
        $hit = @($ofgb | Where-Object { $_.Name -eq 'DisableConsumerAccountStateContent' -and [int]$_.Value -eq 1 })
        $hit.Count | Should -Be 1
    }

    It 'includes 2026 Edge ad/bloat keys in WPFTweaksEdgeDebloat' {
        $edgeReg = @($script:twJson.WPFTweaksEdgeDebloat.registry)
        @($edgeReg | Where-Object { $_.Name -eq 'ShowAcrobatSubscriptionButton' -and [string]$_.Value -eq '0' }).Count | Should -Be 1
        @($edgeReg | Where-Object { $_.Name -eq 'SpotlightExperiencesAndRecommendationsEnabled' -and [string]$_.Value -eq '0' }).Count | Should -Be 1
    }

    It 'does not flag unmounted drive letters as dead PATH entries' {
        $unmountedDrive = 'Q:\NonExistentKaanFolder_999'
        if (-not [System.IO.Directory]::Exists('Q:\')) {
            Mock Get-KaanEnvironmentPathValue {
                param($Scope)
                if ($Scope -eq 'User') {
                    return [pscustomobject]@{
                        Value     = $unmountedDrive
                        ValueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString
                    }
                }
                return $null
            }
            Mock Get-ChildItem { @() }
            Mock Get-ItemProperty { $null }
            $res = Invoke-KaanOrphanAudit
            @($res.DeadPathEntries | Where-Object { $_.Expanded -eq $unmountedDrive }).Count | Should -Be 0
        }
    }
}
