#===========================================================================
# Tests - Set-KaanNetworkAdapterPolicy PowerSaving record and undo
#===========================================================================
# The NetAdapter commands are shadowed by stubs working on an in-memory adapter table; the
# undo record lives in TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    # Undo records go through Test-KaanStateFileUsable and a hardened folder
    . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
    function Test-KaanTrustedStateFile { param($Path) $true }
    function Set-KaanSecureDirectory { param($Path, $Component, [switch]$DryRun) $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    . (Join-Path $script:repoRoot "functions\public\Set-KaanNetworkAdapterPolicy.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Get-NetAdapter { [CmdletBinding()] param([switch]$Physical) }
    function Get-NetAdapterPowerManagement { [CmdletBinding()] param($Name) }
    function Set-NetAdapterPowerManagement {
        [CmdletBinding(SupportsShouldProcess)]
        param($InputObject, $SelectiveSuspend, $DeviceSleepOnDisconnect, [switch]$NoRestart)
    }
    function Get-NetAdapterAdvancedProperty { [CmdletBinding()] param($Name, [switch]$AllProperties) }
    function Set-NetAdapterAdvancedProperty {
        [CmdletBinding(SupportsShouldProcess)]
        param($InputObject, $Name, $RegistryKeyword, $RegistryValue, [switch]$NoRestart)
    }
    $script:previousSync = $global:sync
}

AfterAll { $global:sync = $script:previousSync }

Describe "Set-KaanNetworkAdapterPolicy PowerSaving" {
    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false })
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
