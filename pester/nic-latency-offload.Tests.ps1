#===========================================================================
# Tests - Invoke-KaanNicLatencyOffload and Restore-KaanNicLatencyOffload
#===========================================================================
# NetAdapter commands are mocked with in-memory adapter property tables.
# The undo record lives in TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }

    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanNicLatencyOffload.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanNicLatencyOffload.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanNicLatencyTuning.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-NetAdapter { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([switch]$Physical) $null = $Physical  }
    function Get-NetAdapterAdvancedProperty { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name, $RegistryKeyword) $null = $Name, $RegistryKeyword  }
    function Set-NetAdapterAdvancedProperty {
        [CmdletBinding(SupportsShouldProcess)]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($InputObject, $Name, $RegistryKeyword, $RegistryValue, [switch]$NoRestart)
        if ($PSCmdlet.ShouldProcess('mock', 'Set')) { $null = $InputObject, $Name, $RegistryKeyword, $RegistryValue, $NoRestart }
    }

    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync)
}

Describe "NIC Latency Offload Engine" -Tag "Network", "NicOffload" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:statePath = Join-Path $TestDrive "nic-offload-$([guid]::NewGuid().ToString('N')).json"

        # Mock initial NIC hardware properties
        $script:adapters = @{
            'Ethernet' = @{
                '*InterruptModeration'    = '1'
                '*RSS'                    = '0'
                '*UDPChecksumOffloadIPv4' = '1'
                '*FlowControl'            = '3'
            }
            'Wi-Fi' = @{
                '*InterruptModeration'    = '1'
                '*RSS'                    = '1'
                '*UDPChecksumOffloadIPv4' = '3'
                '*FlowControl'            = '0'
            }
        }
        $script:upAdapters = @(
            [pscustomobject]@{ Name = 'Ethernet'; Status = 'Up'; InterfaceDescription = 'Intel(R) Ethernet Controller I225-V' },
            [pscustomobject]@{ Name = 'Wi-Fi'; Status = 'Up'; InterfaceDescription = 'Intel(R) Wi-Fi 6E AX211 160MHz' },
            [pscustomobject]@{ Name = 'vEthernet (Default Switch)'; Status = 'Up'; InterfaceDescription = 'Hyper-V Virtual Ethernet Adapter' },
            [pscustomobject]@{ Name = 'wg0'; Status = 'Up'; InterfaceDescription = 'WireGuard Tunnel' }
        )

        Mock Write-KaanUiLog { }
        Mock Get-NetAdapter { $script:upAdapters }
        Mock Get-NetAdapterAdvancedProperty {
            param($Name, $RegistryKeyword)
            if ($script:adapters.ContainsKey($Name) -and $script:adapters[$Name].ContainsKey($RegistryKeyword)) {
                [pscustomobject]@{
                    Name            = $Name
                    RegistryKeyword = $RegistryKeyword
                    RegistryValue   = @($script:adapters[$Name][$RegistryKeyword])
                }
            } else {
                throw "Keyword $RegistryKeyword unsupported on $Name"
            }
        }
        Mock Set-NetAdapterAdvancedProperty {
            param($Name, $RegistryKeyword, $RegistryValue, [switch]$NoRestart); $null = $NoRestart;
            if ($script:adapters.ContainsKey($Name)) {
                $script:adapters[$Name][$RegistryKeyword] = [string]$RegistryValue
            }
        }
    }

    It "filters out virtual and VPN adapters, applying only to physical interfaces" {
        $result = Invoke-KaanNicLatencyOffload -StatePath $script:statePath
        $result | Should -BeTrue

        # Ethernet should be optimized
        $script:adapters['Ethernet']['*InterruptModeration'] | Should -Be '0'
        $script:adapters['Ethernet']['*RSS'] | Should -Be '1'
        $script:adapters['Ethernet']['*UDPChecksumOffloadIPv4'] | Should -Be '3'
        $script:adapters['Ethernet']['*FlowControl'] | Should -Be '0'

        # Wi-Fi should have interrupt moderation turned off
        $script:adapters['Wi-Fi']['*InterruptModeration'] | Should -Be '0'
    }

    It "records previous hardware values in state file and restores completely on Undo" {
        $result = Invoke-KaanNicLatencyOffload -StatePath $script:statePath
        $result | Should -BeTrue

        Test-Path -LiteralPath $script:statePath -PathType Leaf | Should -BeTrue
        $saved = Get-Content -LiteralPath $script:statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $saved.Records.Count | Should -BeGreaterThan 0

        # Now execute Restore-KaanNicLatencyOffload
        $undoResult = Restore-KaanNicLatencyOffload -StatePath $script:statePath
        $undoResult | Should -BeTrue

        # Original Ethernet values must be restored
        $script:adapters['Ethernet']['*InterruptModeration'] | Should -Be '1'
        $script:adapters['Ethernet']['*RSS'] | Should -Be '0'
        $script:adapters['Ethernet']['*UDPChecksumOffloadIPv4'] | Should -Be '1'
        $script:adapters['Ethernet']['*FlowControl'] | Should -Be '3'

        # State file should be removed upon complete restore
        Test-Path -LiteralPath $script:statePath -PathType Leaf | Should -BeFalse
    }

    It "respects DryRun without mutating hardware or writing state file" {
        $result = Invoke-KaanNicLatencyOffload -DryRun -StatePath $script:statePath
        $result | Should -BeTrue

        # State file must not exist
        Test-Path -LiteralPath $script:statePath -PathType Leaf | Should -BeFalse

        # Values must remain unmodified
        $script:adapters['Ethernet']['*InterruptModeration'] | Should -Be '1'
        $script:adapters['Ethernet']['*FlowControl'] | Should -Be '3'
    }

    It "handles unsupported keywords gracefully without crashing" {
        # Ethernet without UDP checksum offload
        $script:adapters['Ethernet'].Remove('*UDPChecksumOffloadIPv4')

        $result = Invoke-KaanNicLatencyOffload -StatePath $script:statePath
        $result | Should -BeTrue

        $script:adapters['Ethernet']['*InterruptModeration'] | Should -Be '0'
        $script:adapters['Ethernet']['*FlowControl'] | Should -Be '0'
    }
}
