#===========================================================================
# Tests - composite applies report a failed sub-step instead of success
#===========================================================================
# Every handler is a stub; the ping is a fake object, so nothing reaches the network or registry.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisDayiBatch.ps1")
    . (Join-Path $script:repoRoot "functions\public\Optimize-KaanNetworkLatency.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanGamingLatency.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Set-KaanNicLatencyTuning { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun, $StatePath); $null = $Undo, $DryRun, $StatePath;  $true }
    function Set-KaanTcpGlobalTuning { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun, $StatePath); $null = $Undo, $DryRun, $StatePath;  $true }
    function Set-KaanTcpCongestionProvider { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun); $null = $Undo, $DryRun;  $true }
    function Set-KaanTimerResolutionBcd { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$DryRun); $null = $DryRun;  $true }
    function Set-KaanNextDnsDoH { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Provider, $ProfileId, $DoHPolicy, $AllowFallbackToUdp, [switch]$SaveState, [switch]$DryRun); $null = $Provider, $ProfileId, $DoHPolicy, $AllowFallbackToUdp, $SaveState, $DryRun;  $true }
    function Set-KaanHostsShield { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Variant, [switch]$Undo, [switch]$DryRun); $null = $Variant, $Undo, $DryRun;  $true }
    function Invoke-KaanEndpointHardening { param([switch]$DryRun); $null = $DryRun;  $true }
    function Invoke-KaanAiDebloat { param([switch]$DryRun); $null = $DryRun;  $true }
    function Invoke-KaanTweak { param($TweakId, [switch]$DryRun); $null = $TweakId, $DryRun;  $true }
    function Install-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidAssignmentToAutomaticVariable', '', Justification = 'Mock mirrors target function parameter name (-Profile).')] param($Profile, [switch]$EnableVpnGuard, [switch]$DryRun); $null = $Profile, $EnableVpnGuard, $DryRun;  $true }
    function Disable-KaanCpuParking { param([switch]$DryRun); $null = $DryRun;  $true }
    function Set-KaanUltimatePowerPlan { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun); $null = $Undo, $DryRun;  $true }
    function Set-KaanPolicyBundle { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($BundleName, $Values, $Component, [switch]$DryRun); $null = $BundleName, $Values, $Component, $DryRun;  $true }
    function Set-KaanMmcssTuning { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Undo, [switch]$DryRun); $null = $Undo, $DryRun;  $true }
}

Describe "Invoke-KaanCrysisDayiBatch" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Write-Host { }
        Mock Write-KaanUiLog { }
    }

    AfterEach { Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue }

    It "succeeds only when every step does" {
        Invoke-KaanCrysisDayiBatch | Should -BeTrue
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'SUCCESS' -and $Component -eq 'CrysisDayi' }
    }

    It "reports a step whose handler returned `$false and claims no success" {
        Mock Invoke-KaanEndpointHardening { $false }

        $result = @(Invoke-KaanCrysisDayiBatch)

        $result | Should -Be @($false)
        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Level -eq 'SUCCESS' -and $Component -eq 'CrysisDayi' }
        Should -Invoke Write-KaanUiLog -ParameterFilter { $Level -eq 'WARN' -and $Message -like '*ASR sertlestirmesi*' }
    }
}

Describe "Optimize-KaanNetworkLatency" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Get-NetAdapter { }
        Mock New-Object {
            $ping = [pscustomobject]@{}
            $ping | Add-Member -MemberType ScriptMethod -Name Send -Value { param($HostName, $Timeout); $null = $HostName, $Timeout;  [pscustomobject]@{ Status = 'Success'; RoundtripTime = 12 } }
            $ping
        } -ParameterFilter { $TypeName -like '*Ping' }
    }

    AfterEach { Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue }

    It "returns `$true, not the ping, when every step goes through" {
        $result = @(Optimize-KaanNetworkLatency -EnableRss:$false -DisableNicPowerSaving:$false)

        $result | Should -Be @($true)
    }

    It "returns `$false when a sub-step fails" -TestCases @(
        @{ Command = 'Set-KaanPolicyBundle' }
        @{ Command = 'Set-KaanMmcssTuning' }
        @{ Command = 'Set-KaanTcpGlobalTuning' }
        @{ Command = 'Set-KaanNicLatencyTuning' }
    ) {
        Mock $Command { $false }

        Optimize-KaanNetworkLatency -EnableRss:$false -DisableNicPowerSaving:$false | Should -BeFalse
    }
}

Describe "Set-KaanGamingLatency" {
    BeforeEach { Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false })) }
    AfterEach { Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue }

    It "fails when its TCP or NIC sub-step fails" -TestCases @(
        @{ Command = 'Set-KaanTcpGlobalTuning' }
        @{ Command = 'Set-KaanNicLatencyTuning' }
    ) {
        Mock $Command { $false }

        Set-KaanGamingLatency | Should -BeFalse
    }

    It "succeeds when both do" {
        Set-KaanGamingLatency | Should -BeTrue
    }
}
