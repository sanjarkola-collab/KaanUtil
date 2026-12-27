#===========================================================================
# Tests - Hardware Diagnostics & OS Telemetry
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Disable-KaanOsTelemetry.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync)
}

Describe "Disable-KaanOsTelemetry" {
    BeforeEach {
        $script:mockInvoked = $false
        $script:mockUndo = $null
        function Invoke-WinUtilTweaks {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
            param($CheckBox, $undo, $KeepServiceStartup); $null = $CheckBox, $KeepServiceStartup;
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
