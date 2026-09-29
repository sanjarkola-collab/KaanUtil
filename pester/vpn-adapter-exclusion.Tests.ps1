#===========================================================================
# Tests - VPN tunnel adapters stay out of NIC tuning and trip the VPN Guard
#===========================================================================
# Runs under tr-TR, where an upper-case 'I' does not fold to 'i': culture-sensitive
# -match / -like missed adapter names such as 'WINTUN' and 'WIREGUARD'. Adapters
# are stubbed; nothing is changed.

BeforeDiscovery {
    $tunnels = @(
        @{ Name = 'WG0'; Description = 'WIREGUARD TUNNEL' }
        @{ Name = 'OVPN'; Description = 'TAP-WINDOWS ADAPTER V9' }
        @{ Name = 'WINTUN'; Description = 'Wintun Userspace Tunnel' }
    )
}

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Set-KaanNicLatencyTuning.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }

    # Define a function that lives inside other script text (a nested helper, or the
    # watcher Register-KaanVpnGuard writes out) at this script's scope
    function script:Import-NestedFunction {
        param([string]$Source, [string]$Name)
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($Source, [ref]$null, [ref]$null)
        $fn = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $Name }, $true)
        if (-not $fn) { throw "$Name not found" }
        Set-Item -Path "function:script:$Name" -Value $fn.Body.GetScriptBlock()
    }

    $policySource = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Set-KaanNetworkAdapterPolicy.ps1") -Raw
    Import-NestedFunction -Source $policySource -Name 'Test-KaanPhysicalAdapterCandidate'

    $guardPath = Join-Path $script:repoRoot "functions\public\Register-KaanVpnGuard.ps1"
    $guardAst = [System.Management.Automation.Language.Parser]::ParseFile($guardPath, [ref]$null, [ref]$null)
    $watcher = $guardAst.Find({ param($n)
        $n -is [System.Management.Automation.Language.StringConstantExpressionAst] -and
        $n.StringConstantType -eq 'SingleQuotedHereString' -and $n.Value -match 'function Test-VpnActive'
    }, $true)
    Import-NestedFunction -Source $watcher.Value -Name 'Test-VpnActive'

    $gdp = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\goodbyedpi.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:patterns = @($gdp.VpnGuard.adapterPatterns)

    function script:New-TestAdapter {
        param([string]$Name, [string]$Description, [bool]$Virtual = $false, [string]$Status = 'Up')
        [pscustomobject]@{ Name = $Name; InterfaceDescription = $Description; Status = $Status; Virtual = $Virtual; HardwareInterface = $true }
    }

    $script:tunnels = @(
        @{ Name = 'WG0'; Description = 'WIREGUARD TUNNEL' }
        @{ Name = 'OVPN'; Description = 'TAP-WINDOWS ADAPTER V9' }
        @{ Name = 'WINTUN'; Description = 'Wintun Userspace Tunnel' }
    )
}

Describe "VPN tunnel adapters under tr-TR" {
    BeforeEach {
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        [System.Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
    }

    AfterEach {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
    }

    Context "Set-KaanNetworkAdapterPolicy candidate filter" {
        It "leaves out <Name> (<Description>)" -ForEach $tunnels {
            Test-KaanPhysicalAdapterCandidate -Adapter (New-TestAdapter $Name $Description) | Should -BeFalse
        }

        It "keeps a physical NIC" {
            Test-KaanPhysicalAdapterCandidate -Adapter (New-TestAdapter 'Ethernet' 'Intel(R) Ethernet Connection I219-V') | Should -BeTrue
        }
    }

    Context "Set-KaanNicLatencyTuning adapter filter" {
        It "tunes the physical NIC and never touches a tunnel" {
            $script:adapters = @((New-TestAdapter 'Ethernet' 'Intel(R) Ethernet Connection I219-V')) +
                @($script:tunnels | ForEach-Object { New-TestAdapter $_.Name $_.Description })
            Mock Get-NetAdapter { $script:adapters }
            Mock Get-NetAdapterAdvancedProperty { throw 'unsupported' }

            Set-KaanNicLatencyTuning -DryRun | Should -BeTrue

            Should -Invoke Get-NetAdapterAdvancedProperty -ParameterFilter { $Name -eq 'Ethernet' }
            foreach ($tunnel in $script:tunnels) {
                $script:tunnelName = $tunnel.Name
                Should -Invoke Get-NetAdapterAdvancedProperty -Times 0 -Exactly -ParameterFilter { $Name -eq $script:tunnelName }
            }
        }
    }

    Context "VPN Guard watcher" {
        It "sees <Name> (<Description>) as a running VPN" -ForEach $tunnels {
            $script:adapters = @(New-TestAdapter $Name $Description -Virtual $true)
            Mock Get-NetAdapter { $script:adapters }

            Test-VpnActive | Should -BeTrue
        }

        It "ignores a physical NIC and a tunnel that is down" {
            $script:adapters = @(
                (New-TestAdapter 'Ethernet' 'Intel(R) Ethernet Connection I219-V'),
                (New-TestAdapter 'WG0' 'WIREGUARD TUNNEL' -Virtual $true -Status 'Disconnected')
            )
            Mock Get-NetAdapter { $script:adapters }

            Test-VpnActive | Should -BeFalse
        }
    }
}
