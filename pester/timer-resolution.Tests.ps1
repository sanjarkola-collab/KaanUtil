#===========================================================================
# Tests - NT Timer Resolution and DPC Latency Diagnostics
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Write-KaanUiLog.ps1")
    . (Join-Path $script:repoRoot "functions\private\New-KaanResult.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanTimerResolutionNt.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanTimerResolutionNt.ps1")
    . (Join-Path $script:repoRoot "functions\public\Get-KaanDpcLatency.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanMsiDeviceList { }
}

Describe "Set-KaanTimerResolutionNt & Restore-KaanTimerResolutionNt" {
    It "runs Set-KaanTimerResolutionNt in DryRun without modifying the system" {
        $result = Set-KaanTimerResolutionNt -DesiredResolutionMs 0.5 -DryRun
        $result | Should -Not -BeNullOrEmpty
        $result.Success | Should -BeTrue
        $result.Changed | Should -BeFalse
        $result.Message | Should -Match '\[DryRun\]'
    }

    It "reverts timer resolution via Restore-KaanTimerResolutionNt in DryRun" {
        $result = Restore-KaanTimerResolutionNt -DryRun
        $result | Should -Not -BeNullOrEmpty
        $result.Success | Should -BeTrue
        $result.Changed | Should -BeFalse
    }

    It "delegates -Undo switch in Set-KaanTimerResolutionNt to revert mode" {
        $result = Set-KaanTimerResolutionNt -Undo -DryRun
        $result | Should -Not -BeNullOrEmpty
        $result.Success | Should -BeTrue
        $result.Changed | Should -BeFalse
    }

    It "successfully queries and applies 0.5ms resolution in real invocation" {
        $result = Set-KaanTimerResolutionNt -DesiredResolutionMs 0.5
        $result | Should -Not -BeNullOrEmpty
        $result.Success | Should -BeTrue
        $result.Message | Should -Match '\d+(\.\d+)?\s*ms'

        [uint32]$min = 0
        [uint32]$max = 0
        [uint32]$cur = 0
        $null = [KaanNtTimerNative]::NtQueryTimerResolution([ref]$min, [ref]$max, [ref]$cur)
        $expectedMs = [math]::Round([math]::Max($max, 5000) / 10000.0, 4)
        $result.AppliedResolutionMs | Should -BeGreaterOrEqual $expectedMs
        $result.AppliedResolutionMs | Should -BeLessOrEqual ([math]::Round($min / 10000.0, 4))

        # Restore immediately
        $restore = Restore-KaanTimerResolutionNt
        $restore | Should -Not -BeNullOrEmpty
        $restore.Success | Should -BeTrue
    }
}

Describe "Get-KaanDpcLatency" {
    It "returns a well-formed latency and timer diagnostic report" {
        $report = Get-KaanDpcLatency
        $report | Should -Not -BeNullOrEmpty
        $report.MinTimerResolutionMs | Should -BeGreaterThan 0.0
        $report.MaxTimerResolutionMs | Should -BeGreaterThan 0.0
        $report.CurrentTimerResolutionMs | Should -BeGreaterThan 0.0
        $report.Status | Should -Not -BeNullOrEmpty
    }

    It "includes MSI driver analysis and recommendations when unoptimized devices exist" {
        Mock Get-KaanMsiDeviceList {
            @(
                [pscustomobject]@{ Name = 'NVIDIA GeForce RTX 4090'; Category = 'GPU'; MSISupported = 0 },
                [pscustomobject]@{ Name = 'Realtek Gaming 2.5GbE Family Controller'; Category = 'Network'; MSISupported = 1 }
            )
        }

        $report = Get-KaanDpcLatency
        $report.HighLatencyDrivers | Should -Contain 'NVIDIA GeForce RTX 4090 (GPU)'
        $report.MsiRecommendation | Should -Match 'Enable-KaanMsiMode'
        $report.Status | Should -Match 'MSI'
    }

    It "flags high latency when DPC or Interrupt time exceeds threshold" {
        Mock Get-Counter {
            [pscustomobject]@{
                CounterSamples = @(
                    [pscustomobject]@{ Path = '\Processor Information(_Total)\% DPC Time'; CookedValue = 8.5 },
                    [pscustomobject]@{ Path = '\Processor Information(_Total)\% Interrupt Time'; CookedValue = 6.2 },
                    [pscustomobject]@{ Path = '\Processor Information(_Total)\DPCs Queued/sec'; CookedValue = 1200 },
                    [pscustomobject]@{ Path = '\Processor Information(_Total)\Interrupts/sec'; CookedValue = 3500 }
                )
            }
        }

        $report = Get-KaanDpcLatency
        $report.DpcTimePercent | Should -Be 8.5
        $report.InterruptTimePercent | Should -Be 6.2
        $report.Status | Should -Match 'Yuksek Gecikme'
    }
}
