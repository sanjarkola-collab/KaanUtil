#===========================================================================
# Tests - live telemetry names the GoodbyeDPI profile in use
#===========================================================================
# The service and the network probes are stubbed; the state file lives in TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Update-KaanLiveTelemetry.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Invoke-WPFUIThread { param([switch]$Async, [hashtable]$Parameters, [scriptblock]$ScriptBlock) $null = $Async, $Parameters, $ScriptBlock  }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "GoodbyeDPI profile in the telemetry" {
    BeforeEach {
        $script:installDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:installDir
        $service = [pscustomobject]@{ name = 'GoodbyeDPI_KaanSuite'; installDir = $script:installDir }
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ configs = @{ goodbyedpi = [pscustomobject]@{ Service = $service } } }))
        Mock Get-Service { [pscustomobject]@{ Name = 'GoodbyeDPI_KaanSuite'; Status = 'Running' } } -ParameterFilter { $Name -eq 'GoodbyeDPI_KaanSuite' }
        Mock Measure-KaanPingTarget { $null }
        Mock Get-NetRoute { throw 'no route in tests' }
    }

    It "reads the profile Install-KaanGoodbyeDpi recorded and shows it in the summary" {
        '{ "Profile": "TurkNetTtl4", "ServiceName": "GoodbyeDPI_KaanSuite" }' | Set-Content -LiteralPath (Join-Path $script:installDir 'kaan-dpi-state.json') -Encoding UTF8
        Mock Invoke-WPFUIThread { $script:summary = $Parameters.SummaryText }

        $snapshot = Get-KaanTelemetrySnapshot
        $snapshot.DpiService | Should -Be 'Running'
        $snapshot.DpiProfile | Should -Be 'TurkNetTtl4'

        Update-KaanTelemetryUi -Snapshot $snapshot | Out-Null
        $script:summary | Should -Match 'GoodbyeDPI calisiyor \(TurkNetTtl4\)'
    }

    It "leaves the profile out without a state file, and records no error for it" {
        $snapshot = Get-KaanTelemetrySnapshot

        $snapshot.DpiProfile | Should -BeNullOrEmpty
        @($snapshot.Errors | Where-Object { $_ -like 'DpiProfile*' }).Count | Should -Be 0
    }
}
