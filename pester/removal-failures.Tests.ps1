#===========================================================================
# Tests - a removal or restore that fails is reported, not counted as done
#===========================================================================
# Set-KaanRegistry runs against a key of its own under HKCU\Software\KaanUtilTests, deleted after
# each test. Everything else is mocked.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    # Undo records go through Test-KaanStateFileUsable and a hardened folder
    . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    . (Join-Path $script:repoRoot "functions\private\Set-KaanRegistry.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanLolbasShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanLegacyCleanup.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanEndpointHardening.ps1")
    # Global: Set-KaanRegistry writes from a GetNewClosure() block, which does not see this script scope
    function global:Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Invoke-KaanGuardedRegistryWrite { param($Path, $Name, $Owner, [scriptblock]$Write); $null = $Path, $Name, $Owner;  & $Write }
    function Test-KaanAdminElevation { $true }
    if (-not (Get-Command -Name Get-MpPreference -ErrorAction SilentlyContinue)) { function Get-MpPreference { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() } }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync)
    Remove-Item -Path 'Function:\Write-KaanUiLog' -ErrorAction SilentlyContinue
    $testRoot = 'HKCU:\Software\KaanUtilTests'
    if ((Test-Path -LiteralPath $testRoot) -and -not (Get-ChildItem -LiteralPath $testRoot)) { Remove-Item -LiteralPath $testRoot -Force }
}

Describe "Set-KaanRegistry value removal" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:testKey = "HKCU:\Software\KaanUtilTests\{0}" -f [guid]::NewGuid().ToString('N')
        $null = New-Item -Path $script:testKey -Force
    }

    AfterEach { Remove-Item -LiteralPath $script:testKey -Recurse -Force -ErrorAction SilentlyContinue }

    It "removes a value that is there and reports it" {
        $null = New-ItemProperty -LiteralPath $script:testKey -Name 'KaanValue' -Value 1 -PropertyType DWord

        Set-KaanRegistry -Path $script:testKey -Name 'KaanValue' -Value '<RemoveEntry>' | Should -BeTrue

        (Get-Item -LiteralPath $script:testKey).GetValueNames() | Should -Not -Contain 'KaanValue'
    }

    It "treats a value that is already absent as removed" {
        Set-KaanRegistry -Path $script:testKey -Name 'NeverThere' -Value '<RemoveEntry>' | Should -BeTrue
    }
}

Describe "Undo-KaanLolbasShield" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Write-KaanUiLog { }
        Mock Test-Path { $true }
        Mock Get-ItemProperty { [pscustomobject]@{ Enabled = 0 } }
    }

    It "reports a value it could not remove instead of success" {
        Mock Remove-ItemProperty { throw 'Erisim reddedildi' }

        Undo-KaanLolbasShield | Should -BeFalse

        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Level -eq 'SUCCESS' }
    }

    It "succeeds when both values are removed" {
        Mock Remove-ItemProperty { }

        Undo-KaanLolbasShield | Should -BeTrue
    }
}

Describe "Invoke-KaanLegacyCleanup -Undo" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:statePath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\legacy-cleanup.json')
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $script:statePath) -Force
        '{ "TunnelDns": [ { "Alias": "WireGuard", "InterfaceIndex": 12, "Servers": [ "10.2.0.1" ] } ], "RemovedServices": [] }' |
            Set-Content -LiteralPath $script:statePath -Encoding UTF8
        Mock Write-KaanUiLog { }
    }

    It "keeps the record and reports failure when a DNS restore fails" {
        Mock Set-DnsClientServerAddress { throw 'adapter gone' }

        $result = Invoke-KaanLegacyCleanup -Undo -StatePath $script:statePath

        $result.Success | Should -BeFalse
        Test-Path -LiteralPath $script:statePath | Should -BeTrue
    }

    It "retires the record when everything is restored" {
        Mock Set-DnsClientServerAddress { }

        $result = Invoke-KaanLegacyCleanup -Undo -StatePath $script:statePath

        $result.Success | Should -BeTrue
        $result.Changed | Should -Be 1
        Test-Path -LiteralPath $script:statePath | Should -BeFalse
    }
}

Describe "Invoke-KaanEndpointHardening -ClearRiskyExclusions" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Write-KaanUiLog { }
    }

    It "does not report success when Defender cannot be read" {
        Mock Get-MpPreference { throw 'Defender is not available' }

        Invoke-KaanEndpointHardening -ClearRiskyExclusions | Should -BeFalse

        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Level -eq 'SUCCESS' }
    }
}
