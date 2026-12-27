#===========================================================================
# Tests - CrysisConfig / CrysisTweaks entries that reported or claimed what they did not do
#===========================================================================
# Nothing touches the machine: every command that would change it, and every read whose answer
# a case depends on, is mocked.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }

    # Stubs for Windows-only commands, so Mock can replace them where they do not exist
    foreach ($name in @(
            'Get-DnsClientServerAddress', 'Get-DnsClientDohServerAddress', 'Set-DnsClientDohServerAddress',
            'Add-DnsClientDohServerAddress', 'Set-DnsClientServerAddress', 'Clear-DnsClientCache', 'Get-NetAdapter',
            'Confirm-SecureBootUEFI', 'Get-Tpm', 'Get-MpPreference', 'Remove-MpPreference', 'Add-MpPreference', 'Set-MpPreference')) {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) {
            New-Item -Path "function:global:$name" -Value ([scriptblock]::Create('param([Parameter(ValueFromRemainingArguments = $true)]$Rest)')) -Force | Out-Null
        }
    }

    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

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
        function Invoke-WPFUIThread { param([switch]$Async, [hashtable]$Parameters, [scriptblock]$ScriptBlock) $null = $Async, $Parameters, $ScriptBlock  }
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{}))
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

Describe "Stealer Sentry V2 scan" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisConfigAction.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        function Invoke-KaanStealerSentryV2 { param([switch]$DryRun) $null = $DryRun  }
        function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }

        function New-SentryReport {
            [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
            param([int]$Critical)
            [pscustomobject]@{
                Summary = [pscustomobject]@{
                    TotalFindings = $Critical + 2; CriticalCount = $Critical; SuspiciousCount = 2
                    ExtensionFindings = 1; AutorunFindings = 1; ScheduledTaskFindings = 0; SideloadFindings = $Critical
                }
            }
        }
    }

    BeforeEach {
        Mock Invoke-KaanStealerSentryV2 { New-SentryReport -Critical 0 }
        # The dialog returns its button; an action that leaked it would no longer return $true
        Mock Show-WinUtilMessage { 'OK' }
    }

    It "plans the scan under DryRun without running it" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $true }))

        Invoke-KaanCrysisConfigAction -ActionKey 'WPFRunStealerSentryV2' | Should -BeTrue
        Should -Invoke Invoke-KaanStealerSentryV2 -Times 0 -Exactly
        Should -Invoke Show-WinUtilMessage -Times 0 -Exactly
    }

    It "runs the scan and returns only `$true with no window open" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))

        $result = @(Invoke-KaanCrysisConfigAction -ActionKey 'WPFRunStealerSentryV2')

        $result.Count | Should -Be 1
        $result[0] | Should -BeTrue
        Should -Invoke Invoke-KaanStealerSentryV2 -Times 1 -Exactly
        Should -Invoke Show-WinUtilMessage -Times 0 -Exactly
    }

    It "shows the summary as <Icon> for <Critical> critical findings and returns only `$true" -TestCases @(
        @{ Critical = 0; Icon = 'Information' }
        @{ Critical = 3; Icon = 'Warning' }
    ) {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; Form = [pscustomobject]@{} }))
        Mock Invoke-KaanStealerSentryV2 { New-SentryReport -Critical $Critical }
        # Inside the filter `$Icon is the dialog's own parameter
        $expectedIcon = $Icon

        $result = @(Invoke-KaanCrysisConfigAction -ActionKey 'WPFRunStealerSentryV2')

        $result.Count | Should -Be 1
        $result[0] | Should -BeTrue
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter {
            $Icon -eq $expectedIcon -and $Message -match "Kritik Seviye: $Critical\b" -and $Message -match "Sideload DLL'ler: $Critical\b"
        }
    }

    It "is a read-only button in the security category" {
        $config = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaanconfig.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $entry = $config.WPFRunStealerSentryV2

        $entry | Should -Not -BeNullOrEmpty
        $entry.Type | Should -Be 'Button'
        $entry.function | Should -Be 'Invoke-KaanCrysisConfigAction'
        $entry.Category | Should -Be '04__Güvenlik, Zararlı Tarama & Onarım'
        $entry.Risk | Should -Be 'safe'
        @($entry.Tags) | Should -Contain 'Read-Only'
    }
}

Describe "Cloudflare DoH result" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Set-KaanCloudflareDoH.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanDnsState.ps1")
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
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

    It "changes no DoH registration when no adapter is up (no half apply)" {
        Mock Get-NetAdapter { @() }

        Set-KaanCloudflareDoH 3>$null | Should -BeFalse
        Should -Invoke Add-DnsClientDohServerAddress -Times 0 -Exactly
        Should -Invoke Set-DnsClientDohServerAddress -Times 0 -Exactly
        Should -Invoke Clear-DnsClientCache -Times 0 -Exactly
    }

    Context "with -SaveState" {
        BeforeEach {
            $script:dnsStateFile = Join-Path ([System.IO.Path]::GetTempPath()) "kaan-dns-state-$([guid]::NewGuid().ToString('N')).json"
            Mock Get-KaanDnsStatePath { $script:dnsStateFile }
            Mock Save-KaanDnsState { $true }
            Mock Write-KaanUiLog { }
        }

        AfterEach {
            Remove-Item -LiteralPath $script:dnsStateFile -Force -ErrorAction SilentlyContinue
        }

        It "records the previous DNS state once, then applies" {
            Set-KaanCloudflareDoH -SaveState 3>$null | Should -BeTrue

            Should -Invoke Save-KaanDnsState -Times 1 -Exactly -ParameterFilter {
                $ConfigureBrowsers -eq $false -and $IncludeStrictNoLeak -eq $false -and @($DohServerAddresses).Count -eq 4
            }
            Should -Invoke Set-DnsClientServerAddress -Times 1 -Exactly
        }

        It "applies nothing when the previous state cannot be recorded" {
            Mock Save-KaanDnsState { $false }

            Set-KaanCloudflareDoH -SaveState 3>$null | Should -BeFalse
            Should -Invoke Add-DnsClientDohServerAddress -Times 0 -Exactly
            Should -Invoke Set-DnsClientDohServerAddress -Times 0 -Exactly
            Should -Invoke Set-DnsClientServerAddress -Times 0 -Exactly
        }

        It "keeps an existing record (the state before the first change) and applies" {
            Set-Content -LiteralPath $script:dnsStateFile -Value '{}'

            Set-KaanCloudflareDoH -SaveState 3>$null | Should -BeTrue
            Should -Invoke Save-KaanDnsState -Times 0 -Exactly
            Should -Invoke Set-DnsClientServerAddress -Times 1 -Exactly
        }

        It "does not record anything without -SaveState" {
            Set-KaanCloudflareDoH 3>$null | Should -BeTrue
            Should -Invoke Save-KaanDnsState -Times 0 -Exactly
        }
    }
}

Describe "Cloudflare DoH undo" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisConfigAction.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-KaanCrysisConfigUndoKind.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        function Get-KaanDnsStatePath { param([string]$StatePath) $null = $StatePath  }
        function Restore-KaanDnsState { param([string]$StatePath, [switch]$DryRun) $null = $StatePath, $DryRun  }
        function Reset-KaanDnsDhcp { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$DryRun) $null = $DryRun  }
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:dnsStateFile = Join-Path ([System.IO.Path]::GetTempPath()) "kaan-dns-undo-$([guid]::NewGuid().ToString('N')).json"
        Mock Get-KaanDnsStatePath { $script:dnsStateFile }
        Mock Restore-KaanDnsState { $true }
        Mock Reset-KaanDnsDhcp { $true }
    }

    AfterEach {
        Remove-Item -LiteralPath $script:dnsStateFile -Force -ErrorAction SilentlyContinue
    }

    It "names the state restore undo for the legacy Cloudflare DoH entry via WPFCrysisPublicDoH" {
        Get-KaanCrysisConfigUndoKind -ActionKey 'WPFCrysisCloudflareDoH' | Should -Be 'RestoreDnsState'
        Get-KaanCrysisConfigUndoKind -ActionKey 'WPFCrysisPublicDoH' | Should -Be 'RestoreDnsState'
        Get-KaanCrysisConfigUndoKind -ActionKey 'WPFCrysisPurgeNonNextDns' | Should -Be 'RestoreDnsStateOrDhcp'
    }

    It "restores the saved DNS state when undoing WPFCrysisCloudflareDoH" {
        Set-Content -LiteralPath $script:dnsStateFile -Value '{}'

        Invoke-KaanCrysisConfigAction -ActionKey 'WPFCrysisCloudflareDoH' -Undo | Should -BeTrue
        Should -Invoke Restore-KaanDnsState -Times 1 -Exactly
        Should -Invoke Reset-KaanDnsDhcp -Times 0 -Exactly
    }

    It "falls back to the DHCP reset for WPFCrysisPurgeNonNextDns when nothing was saved" {
        Invoke-KaanCrysisConfigAction -ActionKey 'WPFCrysisPurgeNonNextDns' -Undo | Should -BeTrue
        Should -Invoke Reset-KaanDnsDhcp -Times 1 -Exactly
        Should -Invoke Restore-KaanDnsState -Times 0 -Exactly
    }

    It "routes WPFCrysisNextDnsCli apply and -Undo to Set-KaanNextDnsCliConfig" {
        function Set-KaanNextDnsCliConfig { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$ProfileId, [switch]$Uninstall, [switch]$DryRun) $null = $ProfileId, $Uninstall, $DryRun; $true }
        Mock Set-KaanNextDnsCliConfig { $true }

        Get-KaanCrysisConfigUndoKind -ActionKey 'WPFCrysisNextDnsCli' | Should -Be 'UninstallNextDnsCli'
        Invoke-KaanCrysisConfigAction -ActionKey 'WPFCrysisNextDnsCli' | Should -BeTrue
        Should -Invoke Set-KaanNextDnsCliConfig -Times 1 -Exactly -ParameterFilter { -not $Uninstall }

        Invoke-KaanCrysisConfigAction -ActionKey 'WPFCrysisNextDnsCli' -Undo | Should -BeTrue
        Should -Invoke Set-KaanNextDnsCliConfig -Times 1 -Exactly -ParameterFilter { $Uninstall -eq $true }
    }

    It "includes computed official endpoints and CLI status in WPFRunNextDnsDiagnostics" {
        function Test-KaanNextDnsConnection { [pscustomobject]@{ Status = 'ok'; Protocol = 'DOH'; Profile = 'a1b2c3'; Server = 'ist-1'; Anycast = $true; BrowserDohPolicyCount = 0; Warnings = @() } }
        function Get-KaanNextDnsConfig { [pscustomobject]@{ ProfileId = 'a1b2c3'; DeviceName = 'LabPC'; HasApiKey = $false } }
        function Get-KaanNextDnsEndpoints { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([string]$ProfileId, [string]$DeviceName) $null = $ProfileId, $DeviceName; [pscustomobject]@{ DoHUrl = 'https://dns.nextdns.io/a1b2c3/LabPC'; DoTHostname = 'LabPC-a1b2c3.dns.nextdns.io'; Ipv6Servers = @('2a07:a8c0::a1:b2c3') } }
        function Get-KaanNextDnsProfileSummary { param([string]$ProfileId) $null = $ProfileId; $null }
        Mock Write-KaanUiLog { }

        $diag = Invoke-KaanCrysisConfigAction -ActionKey 'WPFRunNextDnsDiagnostics'
        $diag.Connection.Status | Should -Be 'ok'
        $diag.Endpoints.DoHUrl | Should -BeExactly 'https://dns.nextdns.io/a1b2c3/LabPC'
        $diag.PSObject.Properties.Name | Should -Contain 'CliInstalled'
        $diag.PSObject.Properties.Name | Should -Contain 'CliStatus'
    }
}

Describe "GoodbyeDPI removal result" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Remove-KaanGoodbyeDpi.ps1")
        function Invoke-KaanElevatedProcess { param($FilePath, $ArgumentList, $TimeoutSeconds) $null = $FilePath, $ArgumentList, $TimeoutSeconds  }
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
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
            # CPMINCORES1 and PERFEPP1 (the second efficiency class) are missing on this machine
            if ($setting -in @('0cc5b647-c1df-4637-891a-dec35c318584', '36687f9e-e3a5-4dbf-b1dc-15eb381c6864')) { return 'Ungueltige Parameter -- Weitere Informationen mit "/?".' }
            $ac = if ($setting -eq '36687f9e-e3a5-4dbf-b1dc-15eb381c6863') { '0x00000000' } else { '0x00000064' }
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
        . (Join-Path $script:repoRoot "functions\private\Set-KaanEndpointState.ps1")
    }

    BeforeEach {
        Mock Save-KaanEndpointState { $true }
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

    It "records exactly the exclusions it is about to remove, before removing them" {
        Mock Get-MpPreference {
            [pscustomobject]@{ ExclusionPath = @('C:\', 'C:\Templates', 'D:\Games\Tempest', 'C:\Users\x\Downloads') }
        }
        Mock Remove-MpPreference { }

        Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions | Should -BeTrue

        Should -Invoke Save-KaanEndpointState -Times 1 -Exactly -ParameterFilter {
            (@($ExclusionPaths) -join '|') -eq 'C:\|C:\Users\x\Downloads'
        }
        Should -Invoke Remove-MpPreference -Times 2 -Exactly
        Should -Invoke Remove-MpPreference -Times 1 -Exactly -ParameterFilter { $ExclusionPath -contains 'C:\' }
        Should -Invoke Remove-MpPreference -Times 1 -Exactly -ParameterFilter { $ExclusionPath -contains 'C:\Users\x\Downloads' }
    }

    It "removes nothing and fails when the record cannot be saved" {
        Mock Get-MpPreference { [pscustomobject]@{ ExclusionPath = @('C:\', 'C:\Users\x\Downloads') } }
        Mock Remove-MpPreference { }
        Mock Save-KaanEndpointState { $false }

        Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions | Should -BeFalse
        Should -Invoke Remove-MpPreference -Times 0 -Exactly
    }

    It "saves nothing when no exclusion is risky" {
        Mock Get-MpPreference { [pscustomobject]@{ ExclusionPath = @('D:\Games\Tempest', 'D:\Templates') } }
        Mock Remove-MpPreference { }

        Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions | Should -BeTrue
        Should -Invoke Save-KaanEndpointState -Times 0 -Exactly
        Should -Invoke Remove-MpPreference -Times 0 -Exactly
    }

    It "still recognises a drive root such as I:\ under the Turkish culture" {
        Mock Get-MpPreference { [pscustomobject]@{ ExclusionPath = @('I:\') } }
        Mock Remove-MpPreference { }

        $previousCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            Invoke-KaanEndpointHardening -AsrRuleKeys @() -ClearRiskyExclusions | Out-Null
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture
        }

        Should -Invoke Save-KaanEndpointState -Times 1 -Exactly -ParameterFilter { @($ExclusionPaths) -contains 'I:\' }
        Should -Invoke Remove-MpPreference -Times 1 -Exactly -ParameterFilter { $ExclusionPath -contains 'I:\' }
    }
}

Describe "Endpoint state: removed Defender exclusions" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Set-KaanEndpointState.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanSecureDirectory.ps1")
    }

    BeforeEach {
        # The record goes to a temp file, never to the real ProgramData state; the directory lock-down
        # and the owner check (real ACLs) are mocked, the trust cases set them per test
        $script:endpointStateFile = Join-Path ([System.IO.Path]::GetTempPath()) "kaan-endpoint-state-$([guid]::NewGuid().ToString('N')).json"
        Mock Get-KaanEndpointStatePath { $script:endpointStateFile }
        Mock Set-KaanSecureDirectory { $true }
        Mock Test-KaanTrustedStateFile { $true }
        Mock Add-MpPreference { }
        # Write sets the owner of the file it writes; no real ACL is read or changed
        Mock Get-Acl {
            $fake = [pscustomobject]@{ NewOwner = $null }
            Add-Member -InputObject $fake -MemberType ScriptMethod -Name SetOwner -Value { param($sid) $this.NewOwner = $sid.Value }
            $fake
        }
        Mock Set-Acl { }
    }

    AfterEach {
        # The record, and whatever was set aside next to it
        Get-ChildItem -Path "$script:endpointStateFile*" -Force -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    }

    It "saves removed paths once (case-insensitive) and reads them back" {
        Save-KaanEndpointState -ExclusionPaths @('C:\', 'D:\Downloads') | Should -BeTrue
        Save-KaanEndpointState -ExclusionPaths @('c:\', 'D:\DOWNLOADS', 'E:\Temp') | Should -BeTrue

        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\', 'D:\Downloads', 'E:\Temp')
    }

    It "reads an older state file that has no Exclusions field" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":1,"Asr":{},"Lsa":{"RunAsPPL":{"Exists":true,"Value":2}}}')

        $state = Read-KaanEndpointState
        $state.Exclusions.Count | Should -Be 0
        $state.Lsa.ContainsKey('RunAsPPL') | Should -BeTrue
    }

    It "re-adds every recorded exclusion and deletes the file once nothing else is recorded" {
        Save-KaanEndpointState -ExclusionPaths @('C:\', 'D:\Downloads') | Out-Null

        Restore-KaanEndpointState -IncludeExclusions | Should -BeTrue

        Should -Invoke Add-MpPreference -Times 2 -Exactly
        Should -Invoke Add-MpPreference -Times 1 -Exactly -ParameterFilter { $ExclusionPath -eq 'C:\' }
        Should -Invoke Add-MpPreference -Times 1 -Exactly -ParameterFilter { $ExclusionPath -eq 'D:\Downloads' }
        Test-Path -LiteralPath $script:endpointStateFile | Should -BeFalse
    }

    It "keeps the file when other state (LSA) is still recorded" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{"RunAsPPL":{"Exists":true,"Value":2}},"WDigest":{},"Exclusions":["C:\\"]}')

        Restore-KaanEndpointState -IncludeExclusions | Should -BeTrue

        Test-Path -LiteralPath $script:endpointStateFile | Should -BeTrue
        (Read-KaanEndpointState).Exclusions.Count | Should -Be 0
    }

    It "keeps a path that could not be re-added and reports failure" {
        Save-KaanEndpointState -ExclusionPaths @('C:\', 'D:\Downloads') | Out-Null
        Mock Add-MpPreference { throw 'Access denied' } -ParameterFilter { $ExclusionPath -eq 'C:\' }

        Restore-KaanEndpointState -IncludeExclusions | Should -BeFalse

        Should -Invoke Add-MpPreference -Times 2 -Exactly
        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\')
    }

    It "only reports in DryRun: nothing is added and the record stays" {
        Save-KaanEndpointState -ExclusionPaths @('C:\') | Out-Null

        Restore-KaanEndpointState -IncludeExclusions -DryRun | Should -BeTrue

        Should -Invoke Add-MpPreference -Times 0 -Exactly
        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\')
    }

    It "counts an empty record as nothing to restore" {
        Restore-KaanEndpointState -IncludeExclusions | Should -BeTrue
        Should -Invoke Add-MpPreference -Times 0 -Exactly
    }

    It "re-adds nothing from a record whose owner is not trusted, and leaves the paths in it" {
        Save-KaanEndpointState -ExclusionPaths @('C:\', 'D:\Downloads') | Out-Null
        Mock Test-KaanTrustedStateFile { $false }

        Restore-KaanEndpointState -IncludeExclusions | Should -BeFalse

        Should -Invoke Add-MpPreference -Times 0 -Exactly
        # Read the file itself: an untrusted record reads back empty, but the paths are still in it
        (Get-Content -LiteralPath $script:endpointStateFile -Raw -Encoding UTF8) | Should -Match 'D:\\\\Downloads'
    }

    It "re-adds nothing when the state directory cannot be locked down" {
        Save-KaanEndpointState -ExclusionPaths @('C:\', 'D:\Downloads') | Out-Null
        Mock Set-KaanSecureDirectory { $false }

        Restore-KaanEndpointState -IncludeExclusions | Should -BeFalse

        Should -Invoke Add-MpPreference -Times 0 -Exactly
        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\', 'D:\Downloads')
    }

    It "locks the directory down for a real restore, not for a DryRun" {
        Save-KaanEndpointState -ExclusionPaths @('C:\') | Out-Null
        Restore-KaanEndpointState -IncludeExclusions | Out-Null
        Should -Invoke Set-KaanSecureDirectory -Times 2 -Exactly -ParameterFilter { $Path -eq (Split-Path -Parent $script:endpointStateFile) }

        Save-KaanEndpointState -ExclusionPaths @('C:\') | Out-Null
        Restore-KaanEndpointState -IncludeExclusions -DryRun | Out-Null
        Should -Invoke Set-KaanSecureDirectory -Times 3 -Exactly
    }

    It "skips a recorded path the cleanup could never have recorded and re-adds the rest" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":["D:\\Tools","C:\\"]}')

        Restore-KaanEndpointState -IncludeExclusions | Should -BeTrue

        Should -Invoke Add-MpPreference -Times 1 -Exactly
        Should -Invoke Add-MpPreference -Times 1 -Exactly -ParameterFilter { $ExclusionPath -eq 'C:\' }
        Should -Invoke Add-MpPreference -Times 0 -Exactly -ParameterFilter { $ExclusionPath -eq 'D:\Tools' }
        Test-Path -LiteralPath $script:endpointStateFile | Should -BeFalse
    }

    It "records nothing and fails when the state directory cannot be locked down" {
        Mock Set-KaanSecureDirectory { $false }

        Save-KaanEndpointState -ExclusionPaths @('C:\') | Should -BeFalse

        Test-Path -LiteralPath $script:endpointStateFile | Should -BeFalse
    }

    It "records only the paths the cleanup would remove" {
        Save-KaanEndpointState -ExclusionPaths @('D:\Tools', 'C:\') | Should -BeTrue

        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\')
    }

    It "still locks the directory down when there is no risky path to record: the record is read and rewritten" {
        Save-KaanEndpointState -ExclusionPaths @('D:\Tools') | Should -BeTrue

        Should -Invoke Set-KaanSecureDirectory -Times 1 -Exactly
        @((Read-KaanEndpointState).Exclusions).Count | Should -Be 0
    }

    It "leaves an untrusted record byte for byte as found: nothing re-added, nothing written back" {
        # A record someone else planted: writing it back from this process would make it look trusted
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":["C:\\"]}')
        $before = [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile))
        Mock Test-KaanTrustedStateFile { $false }
        Mock Write-KaanEndpointState { }
        Mock Write-KaanUiLog { }

        Restore-KaanEndpointState -IncludeExclusions | Should -BeFalse

        Should -Invoke Add-MpPreference -Times 0 -Exactly
        Should -Invoke Write-KaanEndpointState -Times 0 -Exactly
        # An error, not "nothing recorded": the untrusted record reads back empty
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'ERROR' -and $Message -like '*guvenilir degil*' }
        Test-Path -LiteralPath $script:endpointStateFile | Should -BeTrue
        [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile)) | Should -Be $before
    }

    It "does not clean up an untrusted record either, even one with nothing left in it" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":[]}')
        Mock Test-KaanTrustedStateFile { $false }

        Restore-KaanEndpointState -IncludeExclusions | Should -BeFalse

        Test-Path -LiteralPath $script:endpointStateFile | Should -BeTrue
    }

    It "reads the exclusions of a trusted record" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":["C:\\","D:\\Downloads"]}')

        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\', 'D:\Downloads')
    }

    It "ignores every bucket of an untrusted record with one warning, and says it is untrusted" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{"RunAsPPL":{"Exists":true,"Value":2}},"WDigest":{},"Exclusions":["C:\\"]}')
        Mock Test-KaanTrustedStateFile { $false }
        Mock Write-KaanUiLog { }

        $state = Read-KaanEndpointState

        $state.Exclusions.Count | Should -Be 0
        $state.Lsa.ContainsKey('RunAsPPL') | Should -BeFalse
        $state.Trusted | Should -BeFalse
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'WARN' -and $Message -like '*guvenilir degil*yok sayildi*' }
    }

    It "does not warn about an untrusted record that holds no exclusions" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":[]}')
        Mock Test-KaanTrustedStateFile { $false }
        Mock Write-KaanUiLog { }

        (Read-KaanEndpointState).Exclusions.Count | Should -Be 0

        Should -Invoke Write-KaanUiLog -Times 0 -Exactly
    }

    It "does not launder a planted record through an LSA save (elevated rewrite)" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":["C:\\"]}')
        Mock Test-KaanTrustedStateFile { $false }
        Mock Get-ItemProperty { $null }

        Save-KaanEndpointState -IncludeLsa | Should -BeTrue

        $written = Get-Content -LiteralPath $script:endpointStateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        @($written.Exclusions).Count | Should -Be 0
        $written.Lsa.PSObject.Properties.Name | Should -Contain 'RunAsPPL'
        # The next undo, now that an elevated process wrote the file, still has nothing to re-add
        Mock Test-KaanTrustedStateFile { $true }
        Restore-KaanEndpointState -IncludeExclusions | Should -BeTrue
        Should -Invoke Add-MpPreference -Times 0 -Exactly
    }

    It "sets an untrusted record aside and starts a new one instead of merging with it" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":["C:\\"]}')
        Mock Test-KaanTrustedStateFile { $false }

        Save-KaanEndpointState -ExclusionPaths @('D:\Downloads') | Should -BeTrue

        # The file written now is the new one (a real run owns it as Administrators)
        Mock Test-KaanTrustedStateFile { $true }
        @((Read-KaanEndpointState).Exclusions) | Should -Be @('D:\Downloads')
        $aside = @(Get-ChildItem -Path "$script:endpointStateFile.untrusted-*" -Force)
        $aside.Count | Should -Be 1
        (Get-Content -LiteralPath $aside[0].FullName -Raw) | Should -Match 'C:'
    }

    It "records nothing and fails when an untrusted record cannot be set aside" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":["C:\\"]}')
        $before = [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile))
        Mock Test-KaanTrustedStateFile { $false }
        Mock Rename-Item { throw 'Access denied' }
        Mock Write-KaanEndpointState { }

        Save-KaanEndpointState -ExclusionPaths @('D:\Downloads') | Should -BeFalse

        Should -Invoke Write-KaanEndpointState -Times 0 -Exactly
        [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile)) | Should -Be $before
    }

    It "keeps a trusted record when it saves more paths" {
        Save-KaanEndpointState -ExclusionPaths @('C:\') | Out-Null
        Save-KaanEndpointState -ExclusionPaths @('D:\Downloads') | Should -BeTrue

        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\', 'D:\Downloads')
        @(Get-ChildItem -Path "$script:endpointStateFile.untrusted-*" -Force -ErrorAction SilentlyContinue).Count | Should -Be 0
    }

    It "always writes Exclusions as a JSON array, for one path and for none" {
        Save-KaanEndpointState -ExclusionPaths @('C:\') | Out-Null
        (Get-Content -LiteralPath $script:endpointStateFile -Raw -Encoding UTF8) | Should -Match '"Exclusions":\s*\['

        Restore-KaanEndpointState -IncludeExclusions | Out-Null
        Save-KaanEndpointState -IncludeLsa | Out-Null
        (Get-Content -LiteralPath $script:endpointStateFile -Raw -Encoding UTF8) | Should -Match '"Exclusions":\s*\[\s*\]'
    }

    It "makes Administrators the owner of the record it writes" {
        Save-KaanEndpointState -ExclusionPaths @('C:\') | Should -BeTrue

        Should -Invoke Set-Acl -Times 1 -Exactly -ParameterFilter {
            $LiteralPath -like "$script:endpointStateFile.tmp.*" -and $AclObject.NewOwner -eq 'S-1-5-32-544'
        }
        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\')
    }

    It "still writes the record when the owner cannot be set" {
        Mock Set-Acl { throw 'Access denied' }

        Save-KaanEndpointState -ExclusionPaths @('C:\') | Should -BeTrue

        Test-Path -LiteralPath $script:endpointStateFile | Should -BeTrue
        @((Read-KaanEndpointState).Exclusions) | Should -Be @('C:\')
    }

    It "previews in DryRun the set a real restore would re-add" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":["D:\\Tools","C:\\"]}')
        $before = [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile))
        Mock Write-KaanUiLog { }

        Restore-KaanEndpointState -IncludeExclusions -DryRun | Should -BeTrue

        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Message -eq '[DryRun] Beklenmeyen muafiyet kaydi atlanacak: D:\Tools' }
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Message -eq '[DryRun] Defender muafiyeti geri eklenecek: C:\' }
        Should -Invoke Add-MpPreference -Times 0 -Exactly
        # Reading the owner is all DryRun does with the ACL: no lock-down, no write
        Should -Invoke Set-KaanSecureDirectory -Times 0 -Exactly
        [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile)) | Should -Be $before
    }
}

Describe "Endpoint state file trust" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Set-KaanEndpointState.ps1")
        # Get-KaanTrustedOwnerSid lives here; the owner list itself is mocked per test
        . (Join-Path $script:repoRoot "functions\private\Set-KaanSecureDirectory.ps1")
    }

    BeforeEach {
        $script:trustFile = Join-Path ([System.IO.Path]::GetTempPath()) "kaan-trust-$([guid]::NewGuid().ToString('N')).json"
        [System.IO.File]::WriteAllText($script:trustFile, '{}')
        $script:ownerSid = 'S-1-5-32-544'
        # SYSTEM, Administrators, TrustedInstaller: what Get-KaanTrustedOwnerSid lists with a split token
        $script:trustedOwners = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
        Mock Get-KaanTrustedOwnerSid { $script:trustedOwners }
        # No real ACL is read: the mock answers GetOwner with the SID the test names
        Mock Get-Acl {
            $fake = [pscustomobject]@{ OwnerSid = $script:ownerSid }
            Add-Member -InputObject $fake -MemberType ScriptMethod -Name GetOwner -Value { param($targetType); $null = $targetType;  [pscustomobject]@{ Value = $this.OwnerSid } }
            $fake
        }
    }

    AfterEach {
        Remove-Item -LiteralPath $script:trustFile -Force -ErrorAction SilentlyContinue
    }

    It "trusts <Name> as the owner" -TestCases @(
        @{ Name = 'Administrators'; Sid = 'S-1-5-32-544' }
        @{ Name = 'SYSTEM'; Sid = 'S-1-5-18' }
        @{ Name = 'TrustedInstaller'; Sid = 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464' }
    ) {
        $script:ownerSid = $Sid

        Test-KaanTrustedStateFile -Path $script:trustFile | Should -BeTrue
    }

    It "does not trust a standard user as the owner" {
        $script:ownerSid = 'S-1-5-21-1111111111-2222222222-3333333333-1001'

        Test-KaanTrustedStateFile -Path $script:trustFile | Should -BeFalse
    }

    It "trusts the current user as the owner when Get-KaanTrustedOwnerSid lists that user" {
        # No split admin token (UAC off / built-in Administrator): the user's own elevated files are not foreign
        $script:ownerSid = 'S-1-5-21-1111111111-2222222222-3333333333-1001'
        $script:trustedOwners = @($script:trustedOwners) + $script:ownerSid

        Test-KaanTrustedStateFile -Path $script:trustFile | Should -BeTrue
    }

    It "does not trust a user-owned file when Get-KaanTrustedOwnerSid leaves that user out" {
        $script:ownerSid = 'S-1-5-21-1111111111-2222222222-3333333333-1001'
        $script:trustedOwners = @($script:trustedOwners)

        Test-KaanTrustedStateFile -Path $script:trustFile | Should -BeFalse
    }

    It "does not trust another user's file even when Get-KaanTrustedOwnerSid lists the current user" {
        $script:ownerSid = 'S-1-5-21-1111111111-2222222222-3333333333-1002'
        $script:trustedOwners = @($script:trustedOwners) + 'S-1-5-21-1111111111-2222222222-3333333333-1001'

        Test-KaanTrustedStateFile -Path $script:trustFile | Should -BeFalse
    }

    It "does not trust a reparse point, whoever owns it" {
        Mock Get-Item { [pscustomobject]@{ Attributes = [System.IO.FileAttributes]::ReparsePoint } }

        Test-KaanTrustedStateFile -Path $script:trustFile | Should -BeFalse
    }

    It "does not trust a file whose owner cannot be read" {
        Mock Get-Acl { throw 'Access denied' }

        Test-KaanTrustedStateFile -Path $script:trustFile | Should -BeFalse
    }

    It "does not trust a file that is not there" {
        Test-KaanTrustedStateFile -Path "$script:trustFile.missing" | Should -BeFalse
    }
}

Describe "Endpoint state: ASR / LSA / WDigest record trust" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Set-KaanEndpointState.ps1")
        . (Join-Path $script:repoRoot "functions\private\Set-KaanSecureDirectory.ps1")
        . (Join-Path $script:repoRoot "functions\public\Undo-KaanEndpointHardening.ps1")
        $script:asrGuid = '9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2'
        # An undo that turns the LSASS ASR rule off and deletes RunAsPPL / turns WDigest on: what a
        # standard user would plant. Owned by Administrators, the same content is a real record.
        $script:plantedRecord = '{"Version":2,"Asr":{"9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2":{"Exists":true,"Action":0}},"Lsa":{"RunAsPPL":{"Exists":false,"Value":null},"RunAsPPLBoot":{"Exists":false,"Value":null}},"WDigest":{"UseLogonCredential":{"Exists":true,"Value":1}},"Exclusions":[]}'
        $script:standardUserSid = 'S-1-5-21-1111111111-2222222222-3333333333-1001'
    }

    BeforeEach {
        # A temp file stands in for the record. The real Test-KaanTrustedStateFile runs against a mocked
        # ACL whose owner is $script:stateAcl.Owner; Write-KaanEndpointState's Set-Acl makes it
        # Administrators. No real ACL, registry value or Defender setting is read or changed.
        $script:endpointStateFile = Join-Path ([System.IO.Path]::GetTempPath()) "kaan-endpoint-trust-$([guid]::NewGuid().ToString('N')).json"
        $script:stateAcl = @{ Owner = $script:standardUserSid }
        $script:order = [System.Collections.Generic.List[string]]::new()
        Mock Get-KaanEndpointStatePath { $script:endpointStateFile }
        Mock Set-KaanSecureDirectory { $script:order.Add('secure'); $true }
        # A split token exists: SYSTEM, Administrators, TrustedInstaller (the token/registry is not read)
        Mock Get-KaanTrustedOwnerSid { @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464') }
        Mock Get-Acl {
            $script:order.Add('acl')
            $fake = [pscustomobject]@{ OwnerSid = $script:stateAcl.Owner; NewOwner = $null }
            Add-Member -InputObject $fake -MemberType ScriptMethod -Name GetOwner -Value { param($targetType); $null = $targetType;  [pscustomobject]@{ Value = $this.OwnerSid } }
            Add-Member -InputObject $fake -MemberType ScriptMethod -Name SetOwner -Value { param($sid) $this.NewOwner = $sid.Value }
            $fake
        }
        Mock Set-Acl { $script:stateAcl.Owner = $AclObject.NewOwner }
        # What is on the machine now: the rule in Block (1), RunAsPPL 2, WDigest off
        Mock Get-MpPreference { [pscustomobject]@{ AttackSurfaceReductionRules_Ids = @($script:asrGuid); AttackSurfaceReductionRules_Actions = @(1) } }
        Mock Set-MpPreference { }
        Mock Remove-MpPreference { }
        Mock Get-ItemProperty { [pscustomobject]@{ RunAsPPL = 2; RunAsPPLBoot = 2; UseLogonCredential = 0 } }
        Mock Set-ItemProperty { }
        Mock Remove-ItemProperty { }
        Mock Write-KaanUiLog { }
    }

    AfterEach {
        Get-ChildItem -Path "$script:endpointStateFile*" -Force -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    }

    It "reads none of the ASR / LSA / WDigest entries of an untrusted record, with one warning" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)

        $state = Read-KaanEndpointState

        $state.Trusted | Should -BeFalse
        $state.Asr.Count | Should -Be 0
        $state.Lsa.Count | Should -Be 0
        $state.WDigest.Count | Should -Be 0
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'WARN' -and $Message -like '*guvenilir degil*ASR/LSA/WDigest*yok sayildi*' }
    }

    It "reads every entry of a record owned by Administrators" {
        $script:stateAcl.Owner = 'S-1-5-32-544'
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)

        $state = Read-KaanEndpointState

        $state.Trusted | Should -BeTrue
        $state.Asr[$script:asrGuid].Action | Should -Be 0
        $state.Lsa.ContainsKey('RunAsPPL') | Should -BeTrue
        $state.WDigest['UseLogonCredential'].Value | Should -Be 1
    }

    It "restores nothing from an untrusted record for <Name>, fails, and leaves it byte for byte" -TestCases @(
        @{ Name = 'ASR'; Splat = @{ AsrGuids = @('9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2') } }
        @{ Name = 'LSA'; Splat = @{ IncludeLsa = $true } }
        @{ Name = 'WDigest'; Splat = @{ IncludeWDigest = $true } }
        @{ Name = 'the full undo scope'; Splat = @{ AsrGuids = @('9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2'); IncludeLsa = $true; IncludeWDigest = $true } }
    ) {
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)
        $before = [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile))

        Restore-KaanEndpointState @Splat | Should -BeFalse

        Should -Invoke Set-MpPreference -Times 0 -Exactly
        Should -Invoke Remove-MpPreference -Times 0 -Exactly
        Should -Invoke Set-ItemProperty -Times 0 -Exactly
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        # Not rewritten with an Administrators owner, and not deleted as "nothing left"
        Should -Invoke Set-Acl -Times 0 -Exactly
        [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile)) | Should -Be $before
        # One error naming the cause, not "no earlier state recorded"
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'ERROR' -and $Message -like '*guvenilir degil*' }
        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Message -like '*onceki durum kaydi yok*' }
    }

    It "fails a DryRun over an untrusted record too, without locking anything down" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)

        Restore-KaanEndpointState -AsrGuids @($script:asrGuid) -IncludeLsa -IncludeWDigest -DryRun | Should -BeFalse

        Should -Invoke Set-KaanSecureDirectory -Times 0 -Exactly
        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { "$Message".StartsWith('[DryRun]') }
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'ERROR' -and $Message -like '*guvenilir degil*' }
    }

    It "locks the state directory down before it checks the owner, then restores a trusted record" {
        $script:stateAcl.Owner = 'S-1-5-32-544'
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)

        Restore-KaanEndpointState -IncludeLsa | Should -BeTrue

        Should -Invoke Set-KaanSecureDirectory -Times 1 -Exactly -ParameterFilter {
            $Path -eq (Split-Path -Parent $script:endpointStateFile) -and $Component -eq 'Hardening'
        }
        $script:order[0] | Should -Be 'secure'
        $script:order | Should -Contain 'acl'
        Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'RunAsPPL' }
        # ASR / WDigest were not asked for and stay recorded
        $state = Read-KaanEndpointState
        $state.Lsa.Count | Should -Be 0
        $state.Asr.ContainsKey($script:asrGuid) | Should -BeTrue
        $state.WDigest.ContainsKey('UseLogonCredential') | Should -BeTrue
    }

    It "restores nothing, not even from a trusted record, when the state directory cannot be locked down" {
        $script:stateAcl.Owner = 'S-1-5-32-544'
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)
        $before = [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile))
        Mock Set-KaanSecureDirectory { $false }

        Restore-KaanEndpointState -AsrGuids @($script:asrGuid) -IncludeLsa -IncludeWDigest | Should -BeFalse

        Should -Invoke Set-MpPreference -Times 0 -Exactly
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        Should -Invoke Set-ItemProperty -Times 0 -Exactly
        [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile)) | Should -Be $before
    }

    It "saves nothing and fails when the state directory cannot be locked down" {
        Mock Set-KaanSecureDirectory { $false }

        Save-KaanEndpointState -AsrGuids @($script:asrGuid) -IncludeLsa -IncludeWDigest | Should -BeFalse

        Test-Path -LiteralPath $script:endpointStateFile | Should -BeFalse
        Should -Invoke Get-MpPreference -Times 0 -Exactly
        Should -Invoke Get-ItemProperty -Times 0 -Exactly
    }

    It "locks the state directory down before an LSA save checks and reads the record" {
        $script:stateAcl.Owner = 'S-1-5-32-544'
        [System.IO.File]::WriteAllText($script:endpointStateFile, '{"Version":2,"Asr":{},"Lsa":{},"WDigest":{},"Exclusions":[]}')

        Save-KaanEndpointState -IncludeLsa | Should -BeTrue

        Should -Invoke Set-KaanSecureDirectory -Times 1 -Exactly -ParameterFilter {
            $Path -eq (Split-Path -Parent $script:endpointStateFile) -and $Component -eq 'Hardening'
        }
        $script:order[0] | Should -Be 'secure'
        (Read-KaanEndpointState).Lsa['RunAsPPL'].Value | Should -Be 2
    }

    It "sets an untrusted record aside instead of merging into it: its values are not laundered" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)

        Save-KaanEndpointState -AsrGuids @($script:asrGuid) -IncludeLsa -IncludeWDigest | Should -BeTrue

        # The planted record is kept next to it, not deleted
        $aside = @(Get-ChildItem -Path "$script:endpointStateFile.untrusted-*" -Force)
        $aside.Count | Should -Be 1
        [System.IO.File]::ReadAllText($aside[0].FullName) | Should -Be $script:plantedRecord
        # The new record (Administrators-owned now) holds what is on the machine, not what was planted
        $state = Read-KaanEndpointState
        $state.Trusted | Should -BeTrue
        $state.Asr[$script:asrGuid].Action | Should -Be 1
        $state.Lsa['RunAsPPL'].Exists | Should -BeTrue
        $state.Lsa['RunAsPPL'].Value | Should -Be 2
        $state.WDigest['UseLogonCredential'].Value | Should -Be 0

        # And the undo from it puts those values back: no rule set to off, no RunAsPPL deleted
        Restore-KaanEndpointState -AsrGuids @($script:asrGuid) -IncludeLsa -IncludeWDigest | Should -BeTrue
        Should -Invoke Set-MpPreference -Times 1 -Exactly
        Should -Invoke Set-MpPreference -Times 0 -Exactly -ParameterFilter { @($AttackSurfaceReductionRules_Actions | ForEach-Object { [int]$_ }) -contains 0 }
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'RunAsPPL' -and $Value -eq 2 }
        Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'UseLogonCredential' -and $Value -eq 0 }
    }

    It "does not write over a record that is still untrusted after setting it aside" {
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)
        $before = [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile))
        # Reports success, but the file is still there (put back, or the move raced)
        Mock Rename-Item { }

        Save-KaanEndpointState -IncludeLsa | Should -BeFalse

        Should -Invoke Set-Acl -Times 0 -Exactly
        [System.Convert]::ToBase64String([System.IO.File]::ReadAllBytes($script:endpointStateFile)) | Should -Be $before
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'ERROR' -and $Message -like '*guvenilir degil*' }
    }

    It "does not report the endpoint undo as done over an untrusted record" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        [System.IO.File]::WriteAllText($script:endpointStateFile, $script:plantedRecord)

        Undo-KaanEndpointHardening -AsrRuleKeys @('BlockLsassCredentialTheft') -DisableLsaProtection | Should -BeFalse

        Should -Invoke Set-MpPreference -Times 0 -Exactly
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Level -eq 'SUCCESS' }
    }
}

Describe "Defender exclusion tweak undo" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
        . (Join-Path $script:repoRoot "functions\private\Test-KaanActionFailed.ps1")
        function Restore-KaanEndpointState { param([string[]]$AsrGuids, [switch]$IncludeLsa, [switch]$IncludeWDigest, [switch]$IncludeExclusions, [switch]$DryRun) $null = $AsrGuids, $IncludeLsa, $IncludeWDigest, $IncludeExclusions, $DryRun  }
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Restore-KaanEndpointState { $true }
    }

    It "restores the recorded exclusions instead of reporting it cannot undo" {
        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksClearDefenderExclusions' -Undo | Should -BeTrue

        Should -Invoke Restore-KaanEndpointState -Times 1 -Exactly -ParameterFilter { $IncludeExclusions -and -not $IncludeLsa -and -not $DryRun }
    }

    It "fails when the restore fails" {
        Mock Restore-KaanEndpointState { $false }

        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksClearDefenderExclusions' -Undo | Should -BeFalse
    }

    It "passes DryRun through" {
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun = $true

        Invoke-KaanCrysisTweak -TweakKey 'WPFTweaksClearDefenderExclusions' -Undo | Should -BeTrue
        Should -Invoke Restore-KaanEndpointState -Times 1 -Exactly -ParameterFilter { $DryRun }
    }
}

Describe "CrysisConfig 'Reversible' tag" {
    It "is carried only by entries Undo can reverse, or by the undo entries themselves" {
        . (Join-Path $script:repoRoot "functions\private\Get-KaanCrysisConfigUndoKind.ps1")
        $config = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaanconfig.json") -Raw -Encoding UTF8 | ConvertFrom-Json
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

Describe "Crysis tab data layout" -ForEach @(
    @{ Name = 'kaantweaks' }
    @{ Name = 'kaanconfig' }
) {
    BeforeAll {
        $config = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\$Name.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:layoutRaw = @(foreach ($entry in $config.PSObject.Properties) {
            if ($entry.Name.StartsWith('_')) { continue }
            $entry.Value | Add-Member -NotePropertyName Key -NotePropertyValue $entry.Name -PassThru -Force
        })
        $script:layoutRows = @($script:layoutRaw | ForEach-Object {
            [pscustomobject]@{ Key = $_.Key; Category = [string]$_.Category; Panel = [string]$_.Panel; Order = [string]$_.Order }
        })
    }

    It "<Name>: every category starts with a two-digit NN__ prefix, and a prefix names one category" {
        $missing = @($script:layoutRows | Where-Object { $_.Category -notmatch '^\d{2}__' } | ForEach-Object Key)
        $missing | Should -BeNullOrEmpty

        $byPrefix = $script:layoutRows | Group-Object { $_.Category.Substring(0, 2) }
        foreach ($group in $byPrefix) {
            @($group.Group | ForEach-Object Category | Select-Object -Unique).Count | Should -Be 1 -Because "prefix $($group.Name) must not be shared"
        }
    }

    It "<Name>: Panel and Order stay strings, and Order is a unique integer inside each category" {
        foreach ($entry in $script:layoutRaw) {
            $entry.Panel | Should -BeOfType [string]
            $entry.Order | Should -BeOfType [string]
        }
        foreach ($category in ($script:layoutRows | Group-Object Category)) {
            $orders = @($category.Group | ForEach-Object {
                $parsed = 0
                [int]::TryParse($_.Order, [ref]$parsed) | Should -BeTrue -Because "$($_.Key) Order '$($_.Order)'"
                $parsed
            })
            @($orders | Select-Object -Unique).Count | Should -Be $orders.Count -Because "$($category.Name) has a repeated Order"
        }
    }

    It "<Name>: a category sits in one panel, and every panel 0 category sorts before panel 1" {
        foreach ($category in ($script:layoutRows | Group-Object Category)) {
            @($category.Group | ForEach-Object Panel | Select-Object -Unique).Count | Should -Be 1 -Because "$($category.Name) is split over panels"
        }
        $panel0 = @($script:layoutRows | Where-Object { $_.Panel -eq '0' } | ForEach-Object { [int]$_.Category.Substring(0, 2) })
        $panel1 = @($script:layoutRows | Where-Object { $_.Panel -eq '1' } | ForEach-Object { [int]$_.Category.Substring(0, 2) })
        $panel0.Count | Should -BeGreaterThan 0
        $panel1.Count | Should -BeGreaterThan 0
        ($panel0 | Measure-Object -Maximum).Maximum | Should -BeLessThan ($panel1 | Measure-Object -Minimum).Minimum
    }
}

Describe "CrysisTweaks text keeps its Turkish characters" {
    BeforeAll {
        $config = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $script:tweakEntries = @(foreach ($entry in $config.PSObject.Properties) {
            if (-not $entry.Name.StartsWith('_')) { [pscustomobject]@{ Key = $entry.Name; Category = [string]$entry.Value.Category; Content = [string]$entry.Value.Content } }
        })
    }

    It "has a non-ASCII character in every category name" {
        $ascii = @($script:tweakEntries | Where-Object { $_.Category -cnotmatch '[^\x00-\x7F]' } | ForEach-Object { "$($_.Key): $($_.Category)" })
        $ascii | Should -BeNullOrEmpty
    }

    It "carries no ASCII-folded Turkish word in a category or caption" {
        $folded = 'Cekirdek|Sertlestirme|Kisisellestirme|Gecikmesi & Hosts Korumasi|Korumali'
        $hits = @($script:tweakEntries | Where-Object { $_.Category -cmatch $folded -or $_.Content -cmatch $folded } | ForEach-Object Key)
        $hits | Should -BeNullOrEmpty
    }

    It "marks the exclusion cleanup as reversible now that its undo restores the removed paths" {
        $config = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $entry = $config.WPFTweaksClearDefenderExclusions
        $entry.Risk | Should -Be 'caution'
        @($entry.Tags) | Should -Contain 'Reversible'
        @($entry.Tags) | Should -Not -Contain 'Irreversible'
    }

    It "ships December 2026 Win11Debloat Deep AI, Edge startup boost, and AI policies" {
        $config = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\kaantweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $config.WPFTweaksDeepAiDisable | Should -Not -BeNullOrEmpty
        $config.WPFTweaksDeepAiDisable.function | Should -Be 'Invoke-KaanCrysisTweak'
        $config.WPFTweaksDisableEdgeStartupBoost | Should -Not -BeNullOrEmpty
        @($config.WPFTweaksDisableEdgeStartupBoost.registry | ForEach-Object Name) | Should -Contain 'StartupBoostEnabled'
        @($config.WPFTweaksDisableEdgeStartupBoost.registry | ForEach-Object Name) | Should -Contain 'BackgroundModeEnabled'

        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanAiDebloat.ps1")
        $aiValues = @(Invoke-KaanAiDebloat -ValuesOnly)
        $aiNames = @($aiValues | ForEach-Object { $_.Name })
        foreach ($expected in @('RecallPin', 'CopilotPWAPin', 'TaskbarCompanion', 'ShowCopilotNudges', '{CB3B0003-8088-4EDE-8769-8B354AB2FF8C}', 'Microsoft365CopilotChatIconEnabled', 'BuiltInAIAPIsEnabled', 'AIGenThemesEnabled', 'ShareBrowsingHistoryWithCopilotSearchAllowed')) {
            $aiNames | Should -Contain $expected
        }
        $aiPaths = @($aiValues | ForEach-Object { $_.Path })
        @($aiPaths | Where-Object { $_ -like '*systemAIModels*' }).Count | Should -BeGreaterThan 0
    }
}
