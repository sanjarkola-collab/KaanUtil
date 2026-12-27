#===========================================================================
# Tests - Set-KaanNetworkAdapterPolicy PowerSaving record and undo
#===========================================================================
# The NetAdapter commands are shadowed by stubs working on an in-memory adapter table; the
# undo record lives in TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    # Undo records go through Test-KaanStateFileUsable and a hardened folder
    . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    . (Join-Path $script:repoRoot "functions\public\Set-KaanNetworkAdapterPolicy.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-NetAdapter { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([switch]$Physical) $null = $Physical  }
    function Get-NetAdapterPowerManagement { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name) $null = $Name  }
    function Set-NetAdapterPowerManagement {
        [CmdletBinding(SupportsShouldProcess)]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($InputObject, $SelectiveSuspend, $DeviceSleepOnDisconnect, [switch]$NoRestart)
        if ($PSCmdlet.ShouldProcess('mock', 'Set')) { $null = $InputObject, $SelectiveSuspend, $DeviceSleepOnDisconnect, $NoRestart }
    }
    function Get-NetAdapterAdvancedProperty { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name, [switch]$AllProperties) $null = $Name, $AllProperties  }
    function Set-NetAdapterAdvancedProperty {
        [CmdletBinding(SupportsShouldProcess)]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        param($InputObject, $Name, $RegistryKeyword, $RegistryValue, [switch]$NoRestart)
        if ($PSCmdlet.ShouldProcess('mock', 'Set')) { $null = $InputObject, $Name, $RegistryKeyword, $RegistryValue, $NoRestart }
    }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Set-KaanNetworkAdapterPolicy PowerSaving" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:statePath = Join-Path $TestDrive "network-adapter-policy-$([guid]::NewGuid().ToString('N')).json"
        # What each adapter has before KaanUtil touches it
        $script:nic = @{
            'Wi-Fi'    = @{ SelectiveSuspend = 'Enabled'; DeviceSleepOnDisconnect = 'Enabled'; EEE = '1' }
            'Ethernet' = @{ SelectiveSuspend = 'Enabled'; DeviceSleepOnDisconnect = 'Disabled'; EEE = '1' }
        }
        $script:upAdapters = @('Wi-Fi')

        Mock Write-KaanUiLog { }
        Mock Get-NetAdapter {
            foreach ($name in $script:upAdapters) {
                [pscustomobject]@{ Name = $name; Status = 'Up'; InterfaceDescription = "Intel $name"; HardwareInterface = $true; Virtual = $false }
            }
        }
        Mock Get-NetAdapterPowerManagement {
            [pscustomobject]@{ Name = $Name; SelectiveSuspend = $script:nic[$Name].SelectiveSuspend; DeviceSleepOnDisconnect = $script:nic[$Name].DeviceSleepOnDisconnect }
        }
        Mock Set-NetAdapterPowerManagement {
            if ($null -ne $SelectiveSuspend) { $script:nic[$InputObject.Name].SelectiveSuspend = [string]$SelectiveSuspend }
            if ($null -ne $DeviceSleepOnDisconnect) { $script:nic[$InputObject.Name].DeviceSleepOnDisconnect = [string]$DeviceSleepOnDisconnect }
        }
        Mock Get-NetAdapterAdvancedProperty {
            [pscustomobject]@{ Name = $Name; RegistryKeyword = '*EEE'; RegistryValue = @($script:nic[$Name].EEE) }
        }
        Mock Set-NetAdapterAdvancedProperty {
            $target = if ($InputObject) { $InputObject.Name } else { $Name }
            $script:nic[$target].EEE = [string]@($RegistryValue)[0]
        }
    }

    It "records an adapter that came up after the first run and restores it on undo" {
        Set-KaanNetworkAdapterPolicy -Mode PowerSaving -StatePath $script:statePath | Should -BeTrue
        $script:nic['Wi-Fi'].EEE | Should -Be '0'

        # Ethernet is plugged in later; the second run changes it too
        $script:upAdapters = @('Wi-Fi', 'Ethernet')
        Set-KaanNetworkAdapterPolicy -Mode PowerSaving -StatePath $script:statePath | Should -BeTrue
        $script:nic['Ethernet'].EEE | Should -Be '0'
        $script:nic['Ethernet'].SelectiveSuspend | Should -Be 'Disabled'

        $record = Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json
        @($record.PowerSaving).Count | Should -Be 2
        # Wi-Fi keeps the values from before the first run, not the ones that run wrote
        $wifi = @($record.PowerSaving | Where-Object Name -eq 'Wi-Fi')[0]
        $wifi.PowerManagement.SelectiveSuspend | Should -Be 'Enabled'
        @($wifi.Advanced)[0].RegistryValue | Should -Be '1'

        Set-KaanNetworkAdapterPolicy -Mode PowerSaving -StatePath $script:statePath -Undo | Should -BeTrue

        $script:nic['Ethernet'].EEE | Should -Be '1'
        $script:nic['Ethernet'].SelectiveSuspend | Should -Be 'Enabled'
        $script:nic['Ethernet'].DeviceSleepOnDisconnect | Should -Be 'Disabled'
        $script:nic['Wi-Fi'].EEE | Should -Be '1'
        $script:nic['Wi-Fi'].SelectiveSuspend | Should -Be 'Enabled'
        Test-Path -LiteralPath $script:statePath | Should -BeFalse
    }

    It "does not rewrite the record when every up adapter is already listed" {
        Set-KaanNetworkAdapterPolicy -Mode PowerSaving -StatePath $script:statePath | Should -BeTrue
        $firstWrite = (Get-Item -LiteralPath $script:statePath).LastWriteTimeUtc
        $firstContent = Get-Content -LiteralPath $script:statePath -Raw

        Set-KaanNetworkAdapterPolicy -Mode PowerSaving -StatePath $script:statePath | Should -BeTrue

        Get-Content -LiteralPath $script:statePath -Raw | Should -Be $firstContent
        (Get-Item -LiteralPath $script:statePath).LastWriteTimeUtc | Should -Be $firstWrite
    }
}
