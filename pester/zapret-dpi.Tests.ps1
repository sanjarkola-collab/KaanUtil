#===========================================================================
# Tests - Real Zapret (winws.exe), Encrypted DoH DNS & Native TCP Tuning
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanZapretDpi.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Remove-KaanZapretDpi.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Install-KaanGoodbyeDpi.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Set-KaanEncryptedDns.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Get-KaanTcpGlobalState.ps1')
    . (Join-Path $script:repoRoot 'functions\public\Set-KaanTcpGlobalTuning.ps1')
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($Path, $Component) $null = $Path, $Component; return $true }
    function Invoke-KaanNativeTool { param($FilePath, $Arguments, $Component, $What) $null = $FilePath, $Arguments, $Component, $What; return [pscustomobject]@{ Success = $true; ExitCode = 0; Output = '' } }
    function Remove-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param([switch]$KeepBinaries, [switch]$DryRun) $null = $KeepBinaries, $DryRun; return $true }
    function Unregister-KaanVpnGuard { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param([switch]$DryRun) $null = $DryRun; return $true }
    function Register-KaanVpnGuard { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param([switch]$DryRun) $null = $DryRun; return $true }
    function Reset-KaanDnsDhcp { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param([switch]$DryRun) $null = $DryRun; return $true }
    function Set-KaanNextDnsDoH { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param($Provider, $DoHPolicy, $AllowFallbackToUdp, [switch]$StrictNoLeak, [switch]$SaveState, [switch]$PurgeStaleDns, $ProfileId, $DeviceName, [switch]$DryRun) $null = $Provider, $DoHPolicy, $AllowFallbackToUdp, $StrictNoLeak, $SaveState, $PurgeStaleDns, $ProfileId, $DeviceName, $DryRun; return $true }
    function Set-KaanNextDnsCliConfig { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Test stub.')] param([switch]$DryRun) $null = $DryRun; return $true }
    function Initialize-KaanStateDirectory { param($Path, $Component) $null = $Path, $Component; return $true }
    function Test-KaanStateFileUsable { param($Path, $Component) $null = $Path, $Component; return $true }
    if (-not (Get-Command -Name 'Get-NetTCPSetting' -ErrorAction SilentlyContinue)) {
        function Get-NetTCPSetting { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Cross-OS CI shim.')] param($SettingName) $null = $SettingName; return [pscustomobject]@{ AutoTuningLevelLocal = 'Normal'; EcnCapability = 'Enabled' } }
    }
    if (-not (Get-Command -Name 'Set-NetTCPSetting' -ErrorAction SilentlyContinue)) {
        function Set-NetTCPSetting { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Cross-OS CI shim.')] [CmdletBinding(SupportsShouldProcess)] param($SettingName, $AutoTuningLevelLocal, $EcnCapability) if ($PSCmdlet.ShouldProcess("$SettingName", "$AutoTuningLevelLocal/$EcnCapability")) { $null = $SettingName } }
    }
    if (-not (Get-Command -Name 'Get-NetOffloadGlobalSetting' -ErrorAction SilentlyContinue)) {
        function Get-NetOffloadGlobalSetting { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Cross-OS CI shim.')] param() return [pscustomobject]@{ ReceiveSideScaling = 'Disabled'; ReceiveSegmentCoalescing = 'Enabled' } }
    }
    if (-not (Get-Command -Name 'Set-NetOffloadGlobalSetting' -ErrorAction SilentlyContinue)) {
        function Set-NetOffloadGlobalSetting { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Cross-OS CI shim.')] [CmdletBinding(SupportsShouldProcess)] param($ReceiveSideScaling, $ReceiveSegmentCoalescing) if ($PSCmdlet.ShouldProcess('Offload', "$ReceiveSideScaling/$ReceiveSegmentCoalescing")) { $null = $ReceiveSideScaling } }
    }

    $script:zapCfg = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\zapret.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:gdCfg = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\goodbyedpi.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:prevSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue
    function script:Reset-ZapretTestSync {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun  = $false
            Offline = $false
            configs = @{
                zapret     = $script:zapCfg
                goodbyedpi = $script:gdCfg
            }
        }))
    }
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value $script:prevSync
}

Describe 'Zapret winws.exe real engine' {
    BeforeEach { Reset-ZapretTestSync }
    It 'resolves valid arguments for every profile and injects --hostlist cleanly' {
        foreach ($p in $script:zapCfg.Profiles.PSObject.Properties.Name) {
            $argsNoList = Resolve-KaanZapretArguments -DpiProfile $p
            $argsNoList | Should -Match '--wf-tcp=80,443'
            $argsNoList | Should -Match '--dpi-desync='

            $argsWithList = Resolve-KaanZapretArguments -DpiProfile $p -HostlistPath 'C:\ProgramData\KaanToolbox\Zapret\ZapretHostlist.txt'
            $argsWithList | Should -Match '--hostlist="C:\\ProgramData\\KaanToolbox\\Zapret\\ZapretHostlist\.txt"'
        }
    }

    It 'does not route to Install-KaanGoodbyeDpi and supports DryRun' {
        Mock Install-KaanGoodbyeDpi { throw 'Must not route Zapret to GoodbyeDPI!' }

        $res = Invoke-KaanZapretDpi -DpiProfile 'TurkTelekom' -UseHostlist -DryRun
        $res | Should -BeTrue
        Should -Invoke Install-KaanGoodbyeDpi -Times 0 -Exactly
    }

    It 'stops cleanly via -Stop without errors' {
        Mock Remove-KaanZapretDpi { return $true }
        (Invoke-KaanZapretDpi -Stop -DryRun) | Should -BeTrue
        Should -Invoke Remove-KaanZapretDpi -Times 1 -Exactly
    }

    It 'accepts SuperonlineAlt1 and SuperonlineAlt2 aliases and maps them to Superonline arguments' {
        $superArgs = Resolve-KaanZapretArguments -DpiProfile 'Superonline'
        foreach ($alias in @('SuperonlineAlt1', 'SuperonlineAlt2')) {
            (Resolve-KaanZapretArguments -DpiProfile $alias) | Should -Be $superArgs
            (Invoke-KaanZapretDpi -DpiProfile $alias -DryRun) | Should -BeTrue
        }
    }
}

Describe 'GoodbyeDPI-Turkey official profiles only' {
    BeforeEach { Reset-ZapretTestSync }
    It 'contains zero inferred profiles' {
        foreach ($prop in $script:gdCfg.Profiles.PSObject.Properties) {
            $prop.Value.verified | Should -Not -Be 'inferred' -Because "profile '$($prop.Name)' must be officially verified"
        }
    }

    It 'uses official flags for TurkiyeGenel, TurkTelekom, SuperonlineAlt1, SuperonlineAlt2, and Aggressive' {
        $script:gdCfg.Profiles.TurkiyeGenel.args | Should -Be '-5 --set-ttl 5'
        $script:gdCfg.Profiles.TurkTelekom.args | Should -Be '-3 --set-ttl 3'
        $script:gdCfg.Profiles.SuperonlineAlt1.args | Should -Be '-5'
        $script:gdCfg.Profiles.SuperonlineAlt1.dnsRedirect | Should -BeTrue
        $script:gdCfg.Profiles.SuperonlineAlt2.args | Should -Be '-5'
        $script:gdCfg.Profiles.SuperonlineAlt2.dnsRedirect | Should -BeFalse
        $script:gdCfg.Profiles.Aggressive.args | Should -Be '-9'
    }
}

Describe 'Set-KaanEncryptedDns' {
    BeforeEach { Reset-ZapretTestSync }
    It 'routes DHCP to Reset-KaanDnsDhcp and public providers to Set-KaanNextDnsDoH' {
        Mock Reset-KaanDnsDhcp { return $true }
        Mock Set-KaanNextDnsDoH { return $true }

        (Set-KaanEncryptedDns -Provider 'DHCP' -DryRun) | Should -BeTrue
        Should -Invoke Reset-KaanDnsDhcp -Times 1 -Exactly

        (Set-KaanEncryptedDns -Provider 'Cloudflare' -Mode 'NativeDoH' -DryRun) | Should -BeTrue
        (Set-KaanEncryptedDns -Provider 'Quad9' -Mode 'StrictDoH' -DryRun) | Should -BeTrue
        Should -Invoke Set-KaanNextDnsDoH -Times 2 -Exactly
    }
}

Describe 'Native locale-independent TCP/Offload tuning' {
    BeforeEach { Reset-ZapretTestSync }
    It 'reads state via Get-NetTCPSetting and Get-NetOffloadGlobalSetting without netsh' {
        Mock Get-NetTCPSetting { return [pscustomobject]@{ AutoTuningLevelLocal = 'Normal'; EcnCapability = 'Enabled' } }
        Mock Get-NetOffloadGlobalSetting { return [pscustomobject]@{ ReceiveSideScaling = 'Disabled'; ReceiveSegmentCoalescing = 'Enabled' } }

        $st = Get-KaanTcpGlobalState -Settings @(
            [pscustomobject]@{ Key = 'rss' },
            [pscustomobject]@{ Key = 'rsc' },
            [pscustomobject]@{ Key = 'autotuninglevel' },
            [pscustomobject]@{ Key = 'ecncapability' }
        )
        $st['rss'] | Should -Be 'disabled'
        $st['rsc'] | Should -Be 'enabled'
        $st['autotuninglevel'] | Should -Be 'normal'
        $st['ecncapability'] | Should -Be 'enabled'
        Should -Invoke Get-NetTCPSetting -Times 1 -Exactly
        Should -Invoke Get-NetOffloadGlobalSetting -Times 1 -Exactly
    }

    It 'performs zero writes in -DryRun mode' {
        Mock Set-NetTCPSetting { }
        Mock Set-NetOffloadGlobalSetting { }

        $ok = Set-KaanTcpGlobalTuning -DryRun -StatePath (Join-Path $TestDrive 'tcp.json')
        $ok | Should -BeTrue
        Should -Invoke Set-NetTCPSetting -Times 0 -Exactly
        Should -Invoke Set-NetOffloadGlobalSetting -Times 0 -Exactly
    }
}
