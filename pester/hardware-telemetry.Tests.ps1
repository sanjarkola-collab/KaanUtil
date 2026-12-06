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

    It "filters virtual adapters and prioritizes discrete primary GPU over integrated GPU" {
        Mock Get-CimInstance {
            param($ClassName)
            switch ($ClassName) {
                'Win32_LogicalDisk' { return [pscustomobject]@{ DeviceID = 'C:'; FreeSpace = 100GB; Size = 500GB } }
                'Win32_Processor' { return [pscustomobject]@{ Name = 'Intel(R) Core(TM) i7-14700H'; NumberOfLogicalProcessors = 20 } }
                'Win32_VideoController' {
                    return @(
                        [pscustomobject]@{ Name = 'Microsoft Basic Display Adapter'; PNPDeviceID = 'ROOT\DISPLAY\0000'; AdapterRAM = 0; Availability = 3; Status = 'OK' },
                        [pscustomobject]@{ Name = 'Intel(R) Iris(R) Xe Graphics'; PNPDeviceID = 'PCI\VEN_8086&DEV_A7A0'; AdapterRAM = 1GB; Availability = 3; Status = 'OK' },
                        [pscustomobject]@{ Name = 'NVIDIA GeForce RTX 4070 Laptop GPU'; PNPDeviceID = 'PCI\VEN_10DE&DEV_2820'; AdapterRAM = 4GB; Availability = 3; Status = 'OK' }
                    )
                }
                'Win32_PhysicalMemory' { return [pscustomobject]@{ Capacity = 32GB } }
                default { return @() }
            }
        }

        $diag = Get-KaanHardwareDiagnostics
        $diag.CPU | Should -Be 'Intel(R) Core(TM) i7-14700H'
        $diag.Cores | Should -Be 20
        $diag.GPU | Should -Be 'NVIDIA GeForce RTX 4070 Laptop GPU'
        $diag.RAM_GB | Should -Be 32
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
