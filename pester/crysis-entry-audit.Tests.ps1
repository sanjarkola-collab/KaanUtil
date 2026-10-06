#===========================================================================
# Tests - CrysisConfig / CrysisTweaks entries that reported or claimed what they did not do
#===========================================================================
# Nothing touches the machine: every command that would change it, and every read whose answer
# a case depends on, is mocked.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    function Write-KaanUiLog { param($Level, $Component, $Message) }

    # Stubs for Windows-only commands, so Mock can replace them where they do not exist
    foreach ($name in @(
            'Get-DnsClientServerAddress', 'Get-DnsClientDohServerAddress', 'Set-DnsClientDohServerAddress',
            'Add-DnsClientDohServerAddress', 'Set-DnsClientServerAddress', 'Clear-DnsClientCache', 'Get-NetAdapter',
            'Confirm-SecureBootUEFI', 'Get-Tpm', 'Get-MpPreference', 'Remove-MpPreference')) {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) {
            New-Item -Path "function:global:$name" -Value ([scriptblock]::Create('param([Parameter(ValueFromRemainingArguments = $true)]$Rest)')) -Force | Out-Null
        }
    }

    $script:previousSync = $global:sync
}

AfterAll { $global:sync = $script:previousSync }

Describe "Security dashboard DoH" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Get-KaanSecurityDashboard.ps1")
    }

    BeforeEach {
        Mock Confirm-SecureBootUEFI { $false }
        Mock Get-Tpm { $null }
        Mock Get-CimInstance { $null }
        Mock Get-MpPreference { $null }
        Mock Get-ItemProperty { $null } -ParameterFilter { $Path -like '*\Lsa' }
        Mock Get-ItemProperty { $null } -ParameterFilter { $Path -like '*\DNSClient' }
        # What Windows 11 ships: well-known DoH servers registered with AutoUpgrade off
        Mock Get-DnsClientDohServerAddress {
            [pscustomobject]@{ ServerAddress = '1.1.1.1'; AutoUpgrade = $false }
            [pscustomobject]@{ ServerAddress = '8.8.8.8'; AutoUpgrade = $false }
        }
        Mock Get-DnsClientServerAddress { [pscustomobject]@{ ServerAddresses = @('192.168.1.1') } }
    }

    It "does not count the DoH servers Windows registers out of the box" {
        (Get-KaanSecurityDashboard).DoHActive | Should -BeFalse
    }

    It "counts a configured DNS server whose DoH registration upgrades automatically" {
        Mock Get-DnsClientDohServerAddress {
            [pscustomobject]@{ ServerAddress = '1.1.1.1'; AutoUpgrade = $false }
            [pscustomobject]@{ ServerAddress = '45.90.28.0'; AutoUpgrade = $true }
        }
        Mock Get-DnsClientServerAddress { [pscustomobject]@{ ServerAddresses = @('45.90.28.0', '45.90.30.0') } }

        (Get-KaanSecurityDashboard).DoHActive | Should -BeTrue
    }

    It "counts DoHPolicy 2 and refuses DoHPolicy 1 (prohibited)" {
        Mock Get-ItemProperty { [pscustomobject]@{ DoHPolicy = 2 } } -ParameterFilter { $Path -like '*\DNSClient' }
        (Get-KaanSecurityDashboard).DoHActive | Should -BeTrue

        Mock Get-ItemProperty { [pscustomobject]@{ DoHPolicy = 1 } } -ParameterFilter { $Path -like '*\DNSClient' }
        Mock Get-DnsClientDohServerAddress { [pscustomobject]@{ ServerAddress = '45.90.28.0'; AutoUpgrade = $true } }
        Mock Get-DnsClientServerAddress { [pscustomobject]@{ ServerAddresses = @('45.90.28.0') } }
        (Get-KaanSecurityDashboard).DoHActive | Should -BeFalse
    }
}

Describe "Live telemetry DoH probe" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Update-KaanLiveTelemetry.ps1")
        function Invoke-WPFUIThread { param([switch]$Async, [hashtable]$Parameters, [scriptblock]$ScriptBlock) }
    }

    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{})
        Mock Measure-KaanPingTarget { $null }
        Mock Get-NetRoute { throw 'no route in tests' }
        Mock Get-ItemProperty { $null } -ParameterFilter { $Path -like '*\DNSClient' }
        Mock Get-ItemProperty { $null } -ParameterFilter { $Path -like '*\Dnscache\Parameters' }
    }

    It "reads the DoHPolicy the DoH entries write" {
        Mock Get-ItemProperty { [pscustomobject]@{ DoHPolicy = 3 } } -ParameterFilter { $Path -like '*\DNSClient' }

        (Get-KaanTelemetrySnapshot).DohConfigured | Should -Be 3
    }

    It "falls back to EnableAutoDoh only when there is no DoHPolicy" {
        Mock Get-ItemProperty { [pscustomobject]@{ EnableAutoDoh = 2 } } -ParameterFilter { $Path -like '*\Dnscache\Parameters' }
        (Get-KaanTelemetrySnapshot).DohConfigured | Should -Be 2

        Mock Get-ItemProperty { $null } -ParameterFilter { $Path -like '*\Dnscache\Parameters' }
        (Get-KaanTelemetrySnapshot).DohConfigured | Should -BeNullOrEmpty
    }
}

Describe "Speed test ping samples" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisConfigAction.ps1")
    }

    BeforeEach {
        Mock Invoke-WebRequest { throw 'no network in tests' }
    }

    It "leaves PowerShell 7 timeouts (Status TimedOut, Latency 0) out of the average" {
        Mock Test-Connection {
            [pscustomobject]@{ Status = 'Success'; Latency = 20 }
            [pscustomobject]@{ Status = 'TimedOut'; Latency = 0 }
            [pscustomobject]@{ Status = 'Success'; Latency = 30 }
            [pscustomobject]@{ Status = 'TimedOut'; Latency = 0 }
        }

        $result = Measure-KaanNetworkQuality -PingCount 4
        $result.Samples | Should -Be 2
        $result.PingMs | Should -Be 25
        $result.JitterMs | Should -Be 10
    }

    It "leaves Windows PowerShell 5.1 failures (StatusCode not 0) out and keeps the replies that arrived" {
        Mock Test-Connection {
            [pscustomobject]@{ StatusCode = 0; ResponseTime = 12 }
            [pscustomobject]@{ StatusCode = 11010; ResponseTime = 0 }
            [pscustomobject]@{ StatusCode = 0; ResponseTime = 14 }
        }

        $result = Measure-KaanNetworkQuality -PingCount 3
        $result.Samples | Should -Be 2
        $result.PingMs | Should -Be 13
    }
}

Describe "Ransomware (Controlled Folder Access) check" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisConfigAction.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
    }

    BeforeEach { $global:sync = [hashtable]::Synchronized(@{ DryRun = $false }) }

    It "names every EnableControlledFolderAccess mode Set-MpPreference documents" -TestCases @(
        @{ Mode = 1; Expected = 'Aktif (Engelleme Modu)' }
        @{ Mode = 3; Expected = 'Yalniz Disk Degisikligi Engelleme' }
        @{ Mode = 4; Expected = 'Yalniz Disk Degisikligi Denetimi' }
    ) {
        Mock Get-MpPreference { [pscustomobject]@{ EnableControlledFolderAccess = $Mode } }

        Invoke-KaanCrysisConfigAction -ActionKey 'WPFRunRansomwareCheck' | Should -Be $Expected
    }
}

Describe "Cloudflare DoH result" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Set-KaanCloudflareDoH.ps1")
    }

    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false })
        Mock Write-Host { }
        Mock Get-DnsClientDohServerAddress { [pscustomobject]@{ ServerAddress = 'x' } }
        Mock Set-DnsClientDohServerAddress { }
        Mock Add-DnsClientDohServerAddress { }
        Mock Clear-DnsClientCache { }
        Mock Get-NetAdapter { [pscustomobject]@{ Name = 'Ethernet'; InterfaceIndex = 7; Status = 'Up'; InterfaceDescription = 'NIC' } }
        Mock Set-DnsClientServerAddress { }
    }

    It "reports success when every write succeeds" {
        Set-KaanCloudflareDoH 3>$null | Should -BeTrue
        Should -Invoke Set-DnsClientServerAddress -Times 1 -Exactly
    }

    It "reports a refused adapter write as a failure instead of success" {
        Mock Set-DnsClientServerAddress { throw 'Access denied' }

        Set-KaanCloudflareDoH 3>$null | Should -BeFalse
    }

    It "reports a refused DoH registration as a failure" {
        Mock Set-DnsClientDohServerAddress { throw 'Access denied' }

        Set-KaanCloudflareDoH 3>$null | Should -BeFalse
    }

    It "fails when no active physical adapter got the addresses" {
        Mock Get-NetAdapter { @() }

        Set-KaanCloudflareDoH 3>$null | Should -BeFalse
        Should -Invoke Set-DnsClientServerAddress -Times 0 -Exactly
    }
}

Describe "GoodbyeDPI removal result" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Remove-KaanGoodbyeDpi.ps1")
        function Invoke-KaanElevatedProcess { param($FilePath, $ArgumentList, $TimeoutSeconds) }
    }

    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false })
        Mock Get-Service { $null }
        Mock Get-Service { [pscustomobject]@{ Name = 'GoodbyeDPI_KaanSuite'; Status = 'Stopped' } } -ParameterFilter { $Name -eq 'GoodbyeDPI_KaanSuite' }
        # Force the sc.exe path, which Windows PowerShell 5.1 always takes
        Mock Get-Command { $null } -ParameterFilter { $Name -eq 'Remove-Service' }
    }

    It "reports a service sc.exe could not delete as a failure" {
        Mock Invoke-KaanElevatedProcess { [pscustomobject]@{ ExitCode = 5 } }

        Remove-KaanGoodbyeDpi -KeepBinaries | Should -BeFalse
    }

    It "reports success when every present service is deleted" {
        Mock Invoke-KaanElevatedProcess { [pscustomobject]@{ ExitCode = 0 } }

        Remove-KaanGoodbyeDpi -KeepBinaries | Should -BeTrue
        Should -Invoke Invoke-KaanElevatedProcess -Times 1 -Exactly
    }
}

Describe "CPU parking audit on a translated powercfg" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Get-KaanCpuParkingStatus.ps1")
    }

    It "reads the AC index without matching the English label" {
        # German powercfg output: the labels are powercfg.exe.mui strings
        function powercfg {
            $setting = [string]$args[-1]
            if ($setting -like '*1') { return 'Ungueltige Parameter -- Weitere Informationen mit "/?".' }
            $ac = if ($setting -eq 'PERFEPP') { '0x00000000' } else { '0x00000064' }
            @(
                "  Energieeinstellungs-GUID: 0cc5b647-c1df-4637-891a-dec35c318583  (Minimale Kerne)",
                "      Minimal moeglicher Wert: 0x00000000",
                "      Maximal moeglicher Wert: 0x00000064",
                "      Inkrement der moeglichen Werte: 0x00000001",
                "      Einheit der moeglichen Werte: %",
                "    Index der aktuellen Wechselstromeinstellung: $ac",
                "    Index der aktuellen Gleichstromeinstellung: 0x0000000a"
            )
        }

        $status = Get-KaanCpuParkingStatus
        $status.CpMinCores | Should -Be 100
        $status.PerfEpp | Should -Be 0
        $status.CpMinCores1 | Should -BeNullOrEmpty
        $status.ParkingDisabled | Should -BeTrue
    }
}

Describe "Risky Defender exclusion cleanup" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanEndpointHardening.ps1")
    }

    It "removes drive roots and Temp / Downloads folders, never a folder that only starts with those names" {
        Mock Get-MpPreference {
            [pscustomobject]@{ ExclusionPath = @('D:\', 'C:\Users\k\Downloads', 'C:\Users\k\AppData\Local\Temp\setup', 'D:\Games\Tempest Rising', 'D:\Templates', 'E:\DownloadsArchive') }
        }
        Mock Remove-MpPreference { }

        Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions | Out-Null

        foreach ($removed in @('D:\', 'C:\Users\k\Downloads', 'C:\Users\k\AppData\Local\Temp\setup')) {
            Should -Invoke Remove-MpPreference -Times 1 -Exactly -ParameterFilter { $ExclusionPath -contains $removed }
        }
        foreach ($kept in @('D:\Games\Tempest Rising', 'D:\Templates', 'E:\DownloadsArchive')) {
            Should -Invoke Remove-MpPreference -Times 0 -Exactly -ParameterFilter { $ExclusionPath -contains $kept }
        }
    }
}

Describe "CrysisConfig 'Reversible' tag" {
    It "is carried only by entries Undo can reverse, or by the undo entries themselves" {
        . (Join-Path $script:repoRoot "functions\private\Get-KaanCrysisConfigUndoKind.ps1")
        $config = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\crysisconfig.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        # The stop / reset / uninstall entries are the undo of another entry; a toggle is its own undo
        $undoEntries = @('WPFDpiStop', 'WPFResetDnsDhcp', 'WPFUninstallSysmon')

        $wrong = @(foreach ($entry in $config.PSObject.Properties) {
            if (@($entry.Value.Tags) -notcontains 'Reversible') { continue }
            if ([string]$entry.Value.Type -eq 'ToggleButton' -or $undoEntries -contains $entry.Name) { continue }
            if ($null -eq (Get-KaanCrysisConfigUndoKind -ActionKey $entry.Name)) { $entry.Name }
        })
        $wrong | Should -BeNullOrEmpty
    }
}
