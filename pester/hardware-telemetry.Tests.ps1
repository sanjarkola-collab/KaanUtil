#===========================================================================
# Tests - Hardware Diagnostics & OS Telemetry
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Disable-KaanOsTelemetry.ps1")
    . (Join-Path $script:repoRoot "functions\public\Get-KaanHardwareDiagnostics.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    $script:previousSync = $global:sync
}

AfterAll {
    $global:sync = $script:previousSync
}

Describe "Get-KaanHardwareDiagnostics" {
    It "returns hardware profile object with expected properties" {
        $diag = Get-KaanHardwareDiagnostics
        $diag | Should -Not -BeNullOrEmpty
        $diag.CPU | Should -Not -BeNullOrEmpty
        $diag.Cores | Should -BeOfType [int]
        $diag.GPU | Should -Not -BeNullOrEmpty
        $diag.RAM_GB | Should -BeGreaterOrEqual 0
        $diag.SystemDrive | Should -Match '^[A-Za-z]:'
    }

    It "falls back to safe object when CIM fails" {
        Mock Get-CimInstance { throw "CIM service unavailable in test" }
        $diag = Get-KaanHardwareDiagnostics
        $diag.CPU | Should -Be "Hata"
        $diag.GPU | Should -Be "Hata"
        $diag.Cores | Should -Be 0
        $diag.SystemDrive | Should -Be "C:"
    }
}

Describe "Disable-KaanOsTelemetry" {
    BeforeEach {
        $script:mockInvoked = $false
        $script:mockUndo = $null
        function Invoke-WinUtilTweaks {
            param($CheckBox, $undo, $KeepServiceStartup)
            $script:mockInvoked = $true
            $script:mockUndo = $undo
        }
    }

    It "returns true in DryRun mode without invoking tweaks" {
        $res = Disable-KaanOsTelemetry -DryRun
        $res | Should -BeTrue
        $script:mockInvoked | Should -BeFalse
    }

    It "invokes WPFTweaksTelemetry when running without DryRun" {
        $res = Disable-KaanOsTelemetry
        $res | Should -BeTrue
        $script:mockInvoked | Should -BeTrue
        $script:mockUndo | Should -BeFalse
    }

    It "invokes WPFTweaksTelemetry with undo when -Undo is specified" {
        $res = Disable-KaanOsTelemetry -Undo
        $res | Should -BeTrue
        $script:mockInvoked | Should -BeTrue
        $script:mockUndo | Should -BeTrue
    }
}
