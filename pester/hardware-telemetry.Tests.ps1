#===========================================================================
# Tests - Hardware Diagnostics & OS Telemetry
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Disable-KaanOsTelemetry.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    $script:previousSync = $global:sync
}

AfterAll {
    $global:sync = $script:previousSync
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
