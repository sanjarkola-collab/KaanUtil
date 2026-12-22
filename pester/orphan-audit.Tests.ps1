#===========================================================================
# Tests - Orphan & Leftover Audit + 2026 Win11Debloat Tweaks + Temp/Repair Regressions
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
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
    }

    It 'defines <Key> with reversible registry entries and Invoke-KaanCrysisTweak wiring' -TestCases @(
        @{ Key = 'WPFTweaksDisableStartupDelay'; MinReg = 2 },
        @{ Key = 'WPFTweaksDisableStartWebView2'; MinReg = 1 },
        @{ Key = 'WPFTweaksChromeAiFeatures'; MinReg = 16 },
        @{ Key = 'WPFTweaksHideM365CopilotSetup'; MinReg = 5 },
        @{ Key = 'WPFTweaksHideStartUserInfo'; MinReg = 1 }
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
}
