#===========================================================================
# Tests - a second run keeps the originals an earlier run recorded
#===========================================================================
# Adapter properties and netsh are a hashtable here; the state files live under TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    # Undo records go through Test-KaanStateFileUsable and a hardened folder
    . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    . (Join-Path $script:repoRoot "functions\public\Set-KaanNicLatencyTuning.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanTcpGlobalTuning.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanLegacyCleanup.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanTcpGlobalState { param($Settings); $null = $Settings;  $copy = @{}; foreach ($k in $script:tcp.Keys) { $copy[$k] = $script:tcp[$k] }; $copy }
    function Set-NetOffloadGlobalSetting {
        [CmdletBinding(SupportsShouldProcess)]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($ReceiveSideScaling, $ReceiveSegmentCoalescing)
        if ($PSCmdlet.ShouldProcess('offload', 'Set')) { $null = $ReceiveSideScaling, $ReceiveSegmentCoalescing }
    }
    function Set-NetTCPSetting {
        [CmdletBinding(SupportsShouldProcess)]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($SettingName, $AutoTuningLevelLocal, $EcnCapability)
        if ($PSCmdlet.ShouldProcess('tcp', 'Set')) { $null = $SettingName, $AutoTuningLevelLocal, $EcnCapability }
    }
    function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name, $Type, $Value, $Owner); $null = $Path, $Name, $Type, $Value, $Owner;  $true }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Set-KaanNicLatencyTuning record" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:statePath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\nic-latency.json')
        $script:nic = @{ '*InterruptModeration' = '0'; 'ITR' = '2000' }
        $script:refused = @('ITR')
        Mock Get-NetAdapter { [pscustomobject]@{ Name = 'Ethernet'; InterfaceDescription = 'Intel(R) Ethernet'; Status = 'Up' } }
        Mock Get-NetAdapterAdvancedProperty {
            # -RegistryKeyword binds as string[]
            $keyword = [string]@($RegistryKeyword)[0]
            if (-not $script:nic.ContainsKey($keyword)) { throw 'unsupported' }
            [pscustomobject]@{ RegistryValue = @($script:nic[$keyword]) }
        }
        Mock Set-NetAdapterAdvancedProperty {
            $keyword = [string]@($RegistryKeyword)[0]
            if ($script:refused -contains $keyword) { throw 'refused by the driver' }
            $script:nic[$keyword] = [string]@($RegistryValue)[0]
        }
    }

    It "keeps the first run's original of a setting the second run no longer lists" {
        Set-KaanNicLatencyTuning -StatePath $script:statePath | Should -BeFalse   # ITR refused
        $script:refused = @()
        Set-KaanNicLatencyTuning -StatePath $script:statePath | Should -BeTrue

        $records = @((Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json).Records)
        @($records | Where-Object { $_.Keyword -eq '*InterruptModeration' }).Previous | Should -Be '0'
        @($records | Where-Object { $_.Keyword -eq 'ITR' }).Previous | Should -Be '2000'
    }
}

Describe "Set-KaanTcpGlobalTuning record" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:statePath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\tcp-global.json')
        $script:tcp = @{ rss = 'disabled'; autotuninglevel = 'normal'; ecncapability = 'disabled'; rsc = 'enabled' }
        $script:refused = @('rsc')
        Mock Set-NetOffloadGlobalSetting {
            param($ReceiveSideScaling, $ReceiveSegmentCoalescing)
            if ($null -ne $ReceiveSideScaling) {
                if ($script:refused -contains 'rss') { throw 'refused' }
                $script:tcp['rss'] = ([string]$ReceiveSideScaling).ToLowerInvariant()
            }
            if ($null -ne $ReceiveSegmentCoalescing) {
                if ($script:refused -contains 'rsc') { throw 'refused' }
                $script:tcp['rsc'] = ([string]$ReceiveSegmentCoalescing).ToLowerInvariant()
            }
        }
        Mock Set-NetTCPSetting {
            param($AutoTuningLevelLocal, $EcnCapability)
            if ($null -ne $AutoTuningLevelLocal) { $script:tcp['autotuninglevel'] = ([string]$AutoTuningLevelLocal).ToLowerInvariant() }
            if ($null -ne $EcnCapability) { $script:tcp['ecncapability'] = ([string]$EcnCapability).ToLowerInvariant() }
        }
    }

    It "keeps the first run's original of a setting the second run no longer lists" {
        Set-KaanTcpGlobalTuning -StatePath $script:statePath | Should -BeFalse   # rsc refused
        $script:refused = @()
        Set-KaanTcpGlobalTuning -StatePath $script:statePath | Should -BeTrue

        $record = Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json
        $record.rss | Should -Be 'disabled'
        $record.rsc | Should -Be 'enabled'
    }
}

Describe "Invoke-KaanLegacyCleanup record" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:statePath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\legacy-cleanup.json')
        Mock Get-CimInstance { }
        Mock Get-NetAdapter { }
        Mock Set-DnsClientServerAddress { }
        Mock Get-DnsClientServerAddress { }
    }

    It "keeps the DoHPolicy original of an earlier run that a later run no longer sees" {
        $script:dohPolicy = 3
        Mock Get-ItemProperty { if ($null -ne $script:dohPolicy) { [pscustomobject]@{ DoHPolicy = $script:dohPolicy } } } -ParameterFilter { $Name -eq 'DoHPolicy' }
        Invoke-KaanLegacyCleanup -StatePath $script:statePath | Out-Null
        (Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json).DoHPolicy.Previous | Should -Be 3

        # The next run finds a tunnel adapter's DNS but no DoHPolicy residue any more
        $script:dohPolicy = $null
        Mock Get-NetAdapter { [pscustomobject]@{ Name = 'WireGuard Tunnel'; InterfaceDescription = 'WireGuard Tunnel'; ifIndex = 9 } }
        Mock Get-DnsClientServerAddress { [pscustomobject]@{ ServerAddresses = @('10.2.0.1') } }
        Invoke-KaanLegacyCleanup -StatePath $script:statePath | Out-Null

        $record = Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json
        $record.DoHPolicy.Changed | Should -BeTrue
        $record.DoHPolicy.Previous | Should -Be 3
        @($record.TunnelDns).Count | Should -Be 1
    }
}

# A record a standard user planted before the first run must not become "the original" that an
# elevated undo replays
Describe "Undo records whose owner is not trusted" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Set-KaanDnsState.ps1")
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:statePath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\planted.json')
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $script:statePath) -Force
        $script:planted = '{ "rss": "planted-value" }'
        Set-Content -LiteralPath $script:statePath -Value $script:planted -Encoding UTF8 -NoNewline
        $script:tcp = @{ rss = 'disabled'; autotuninglevel = 'normal'; ecncapability = 'disabled'; rsc = 'enabled' }
        Mock Test-KaanTrustedStateFile { $false }
        Mock Set-NetOffloadGlobalSetting { }
        Mock Set-NetTCPSetting { }
    }

    It "neither merges nor overwrites it, and changes nothing" {
        Set-KaanTcpGlobalTuning -StatePath $script:statePath | Should -BeFalse

        Get-Content -LiteralPath $script:statePath -Raw | Should -Be $script:planted
        Should -Invoke Set-NetOffloadGlobalSetting -Times 0 -Exactly
        Should -Invoke Set-NetTCPSetting -Times 0 -Exactly
    }

    It "does not replay it on undo" {
        Set-KaanTcpGlobalTuning -Undo -StatePath $script:statePath | Should -BeFalse

        Should -Invoke Set-NetOffloadGlobalSetting -Times 0 -Exactly
        Should -Invoke Set-NetTCPSetting -Times 0 -Exactly
        Test-Path -LiteralPath $script:statePath | Should -BeTrue
    }

    It "is not restored by the DNS undo" {
        Restore-KaanDnsState -StatePath $script:statePath | Should -BeFalse
    }
}

Describe "DNS undo whose record cannot be deleted" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Set-KaanDnsState.ps1")
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:statePath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '\dns-state.json')
        $null = New-Item -ItemType Directory -Path (Split-Path -Parent $script:statePath) -Force
        Set-Content -LiteralPath $script:statePath -Value '{ "Adapters": [], "RegistryValues": [] }' -Encoding UTF8 -NoNewline
        Mock Test-KaanTrustedStateFile { $true }
        Mock Test-KaanDnsStateObject { $true }
        Mock Get-NetAdapter { }
        Mock Clear-DnsClientCache { }
        Mock Write-KaanUiLog { }
        Mock Remove-Item { throw [System.IO.IOException]::new('The process cannot access the file because it is being used by another process.') } -ParameterFilter { $LiteralPath -eq $script:statePath }
    }

    It "still reports the restore as done and warns that the record stayed" {
        { $script:result = Restore-KaanDnsState -StatePath $script:statePath } | Should -Not -Throw
        $script:result | Should -BeTrue
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'WARN' -and $Message -like '*kaydi silinemedi*' }
    }
}
