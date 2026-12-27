#===========================================================================
# Tests - NextDNS DPAPI Vault, API Client & Anti-Leak Diagnostics
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanNextDnsApi.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanNextDnsDoH.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
    function Set-KaanTlsSecurityProtocol { [CmdletBinding(SupportsShouldProcess = $true)] param() $null = $PSCmdlet.ShouldProcess('TLS', 'Configure') }
}

Describe "NextDNS DPAPI Local Config Vault" {
    BeforeEach {
        $script:prevProfile = $env:KAANUTIL_NEXTDNS_PROFILE_ID
        $script:prevDevice  = $env:KAANUTIL_NEXTDNS_DEVICE_NAME
        $script:prevApiKey  = $env:KAANUTIL_NEXTDNS_API_KEY
        Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue
        Remove-Item Env:\KAANUTIL_NEXTDNS_DEVICE_NAME -ErrorAction SilentlyContinue
        Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue
        $script:vaultPath = Join-Path $TestDrive ("nextdns-" + [guid]::NewGuid().ToString("N") + ".json")
    }

    AfterEach {
        if ($null -ne $script:prevProfile) { $env:KAANUTIL_NEXTDNS_PROFILE_ID = $script:prevProfile } else { Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue }
        if ($null -ne $script:prevDevice) { $env:KAANUTIL_NEXTDNS_DEVICE_NAME = $script:prevDevice } else { Remove-Item Env:\KAANUTIL_NEXTDNS_DEVICE_NAME -ErrorAction SilentlyContinue }
        if ($null -ne $script:prevApiKey) { $env:KAANUTIL_NEXTDNS_API_KEY = $script:prevApiKey } else { Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue }
    }

    It "encrypts the API key with DPAPI on disk and never stores plaintext" {
        $dummySecret = "dummy-test-api-key-00000000"
        $saved = Set-KaanNextDnsConfig -ProfileId "a1b2c3" -DeviceName "TestPC" -ApiKey $dummySecret -ConfigPath $script:vaultPath

        $saved | Should -BeTrue
        Test-Path -LiteralPath $script:vaultPath | Should -BeTrue

        $rawFile = [IO.File]::ReadAllText($script:vaultPath, [Text.Encoding]::UTF8)
        $rawFile | Should -Not -Match ([regex]::Escape($dummySecret))

        $publicCfg = Get-KaanNextDnsConfig -ConfigPath $script:vaultPath
        $publicCfg.ProfileId | Should -Be "a1b2c3"
        $publicCfg.DeviceName | Should -Be "TestPC"
        $publicCfg.HasApiKey | Should -BeTrue
        $publicCfg.ApiKey | Should -BeNullOrEmpty

        $secretCfg = Get-KaanNextDnsConfig -IncludeSecret -ConfigPath $script:vaultPath
        $secretCfg.ApiKey | Should -Be $dummySecret
    }

    It "clears ApiKeyProtected on -ClearApiKey while preserving ProfileId" {
        Set-KaanNextDnsConfig -ProfileId "a1b2c3" -ApiKey "dummy-test-api-key-00000000" -ConfigPath $script:vaultPath | Should -BeTrue
        Set-KaanNextDnsConfig -ClearApiKey -ConfigPath $script:vaultPath | Should -BeTrue

        $cfg = Get-KaanNextDnsConfig -IncludeSecret -ConfigPath $script:vaultPath
        $cfg.ProfileId | Should -Be "a1b2c3"
        $cfg.HasApiKey | Should -BeFalse
        $cfg.ApiKey | Should -BeNullOrEmpty
    }

    It "rejects invalid ProfileId values" {
        Set-KaanNextDnsConfig -ProfileId "bad id with spaces!" -ConfigPath $script:vaultPath | Should -BeFalse
        Test-Path -LiteralPath $script:vaultPath | Should -BeFalse
    }

    It "does not mutate process environment variables when -ConfigPath is specified" {
        Set-KaanNextDnsConfig -ProfileId "a1b2c3" -DeviceName "CustomVaultPC" -ConfigPath $script:vaultPath | Should -BeTrue
        $env:KAANUTIL_NEXTDNS_PROFILE_ID | Should -BeNullOrEmpty
        $env:KAANUTIL_NEXTDNS_DEVICE_NAME | Should -BeNullOrEmpty
    }

    It "updates and clears default-path environment variables inside isolated winutildir" {
        $isolatedDir = Join-Path $TestDrive ("winutil-" + [guid]::NewGuid().ToString("N"))
        $prevSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        try {
            Set-Variable -Name 'sync' -Scope Global -Value (@{ winutildir = $isolatedDir; DryRun = $false })
            Set-KaanNextDnsConfig -ProfileId "a1b2c3" -DeviceName "IsolatedPC" | Should -BeTrue
            $env:KAANUTIL_NEXTDNS_PROFILE_ID | Should -Be "a1b2c3"
            $env:KAANUTIL_NEXTDNS_DEVICE_NAME | Should -Be "IsolatedPC"

            Set-KaanNextDnsConfig -ProfileId "" -DeviceName "" | Should -BeTrue
            $env:KAANUTIL_NEXTDNS_PROFILE_ID | Should -BeNullOrEmpty
            $env:KAANUTIL_NEXTDNS_DEVICE_NAME | Should -BeNullOrEmpty
        } finally {
            Set-Variable -Name 'sync' -Scope Global -Value ($prevSync)
        }
    }
}

Describe "Invoke-KaanNextDnsApi" {
    BeforeEach {
        $script:prevApiKey = $env:KAANUTIL_NEXTDNS_API_KEY
        $env:KAANUTIL_NEXTDNS_API_KEY = "dummy-test-api-key-00000000"
        Mock Write-KaanUiLog { }
    }

    AfterEach {
        if ($null -ne $script:prevApiKey) { $env:KAANUTIL_NEXTDNS_API_KEY = $script:prevApiKey } else { Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue }
    }

    It "sends X-Api-Key header to api.nextdns.io" {
        Mock Invoke-RestMethod { [pscustomobject]@{ data = @([pscustomobject]@{ id = "a1b2c3"; name = "Main" }) } }

        $res = Invoke-KaanNextDnsApi -Endpoint "/profiles"
        $res.data[0].id | Should -Be "a1b2c3"
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            $Uri -eq "https://api.nextdns.io/profiles" -and $Headers['X-Api-Key'] -eq "dummy-test-api-key-00000000"
        }
    }

    It "rejects external or non-relative endpoints" {
        Mock Invoke-RestMethod { throw "Should not be called" }

        Invoke-KaanNextDnsApi -Endpoint "https://evil.example/steal" | Should -BeNullOrEmpty
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly
    }

    It "returns null with a warning when no API key is configured" {
        Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue
        Mock Get-KaanNextDnsConfig { [pscustomobject]@{ HasApiKey = $false; ApiKey = $null; ProfileId = '' } }

        Invoke-KaanNextDnsApi -Endpoint "/profiles" | Should -BeNullOrEmpty
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq "WARN" }
    }
}

Describe "Get-KaanNextDnsProfileSummary & Set-KaanNextDnsListEntry" {
    BeforeEach {
        $script:prevApiKey = $env:KAANUTIL_NEXTDNS_API_KEY
        $env:KAANUTIL_NEXTDNS_API_KEY = "dummy-test-api-key-00000000"
        Mock Write-KaanUiLog { }
    }

    AfterEach {
        if ($null -ne $script:prevApiKey) { $env:KAANUTIL_NEXTDNS_API_KEY = $script:prevApiKey } else { Remove-Item Env:\KAANUTIL_NEXTDNS_API_KEY -ErrorAction SilentlyContinue }
    }

    It "computes query, block, encrypted, and unidentified metrics from analytics responses" {
        Mock Invoke-RestMethod {
            if ($Uri -like "*/profiles/a1b2c3") {
                return [pscustomobject]@{ data = [pscustomobject]@{ id = "a1b2c3"; name = "Ev"; setup = [pscustomobject]@{ linkedIp = [pscustomobject]@{ ddns = "host.ddns.net" } } } }
            }
            if ($Uri -like "*/analytics/status*") {
                return [pscustomobject]@{ data = @(
                    [pscustomobject]@{ status = "default"; queries = 800 },
                    [pscustomobject]@{ status = "blocked"; queries = 200 }
                ) }
            }
            if ($Uri -like "*/analytics/protocols*") {
                return [pscustomobject]@{ data = @(
                    [pscustomobject]@{ protocol = "DoH"; queries = 900 },
                    [pscustomobject]@{ protocol = "UDP"; queries = 100 }
                ) }
            }
            if ($Uri -like "*/analytics/devices*") {
                return [pscustomobject]@{ data = @(
                    [pscustomobject]@{ id = "DEV1"; name = "Kaan-PC"; queries = 900 },
                    [pscustomobject]@{ id = "__UNIDENTIFIED__"; name = ""; queries = 100 }
                ) }
            }
        }

        $summary = Get-KaanNextDnsProfileSummary -ProfileId "a1b2c3"
        $summary.ProfileName | Should -Be "Ev"
        $summary.TotalQueries | Should -Be 1000
        $summary.BlockedQueries | Should -Be 200
        $summary.BlockedPercent | Should -Be 20.0
        $summary.EncryptedQueries | Should -Be 900
        $summary.UnencryptedQueries | Should -Be 100
        $summary.EncryptedPercent | Should -Be 90.0
        $summary.UnidentifiedQueries | Should -Be 100
        $summary.DeviceCount | Should -Be 2
    }

    It "posts denylist entries and rejects invalid domains" {
        Mock Invoke-RestMethod { [pscustomobject]@{ data = [pscustomobject]@{ id = "ads.example.com"; active = $true } } }

        Set-KaanNextDnsListEntry -List Denylist -Domain "ads.example.com" -ProfileId "a1b2c3" | Should -BeTrue
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            $Uri -eq "https://api.nextdns.io/profiles/a1b2c3/denylist" -and $Method -eq "Post"
        }

        Set-KaanNextDnsListEntry -List Denylist -Domain "not a valid domain!" -ProfileId "a1b2c3" | Should -BeFalse
    }

    It "treats HTTP 204 No Content (null body) on DELETE as success and throws/errors as failure" {
        Mock Invoke-RestMethod { $null }
        Set-KaanNextDnsListEntry -List Denylist -Domain "ads.example.com" -ProfileId "a1b2c3" -Remove | Should -BeTrue

        Mock Invoke-RestMethod { throw [System.Net.WebException]::new("404 Not Found") }
        Set-KaanNextDnsListEntry -List Denylist -Domain "ads.example.com" -ProfileId "a1b2c3" -Remove | Should -BeFalse
    }

    It "handles unidentified device rows without id/name under StrictMode and rejects invalid ProfileId" {
        Set-StrictMode -Version Latest
        try {
            Get-KaanNextDnsProfileSummary -ProfileId "../evil" | Should -BeNullOrEmpty

            Mock Invoke-RestMethod {
                if ($Uri -like "*/profiles/a1b2c3") {
                    return [pscustomobject]@{ data = [pscustomobject]@{ id = "a1b2c3"; name = "Ev" } }
                }
                if ($Uri -like "*/analytics/devices*") {
                    return [pscustomobject]@{ data = @([pscustomobject]@{ queries = 25 }) }
                }
                return [pscustomobject]@{ data = @() }
            }

            $summary = Get-KaanNextDnsProfileSummary -ProfileId "a1b2c3"
            $summary.UnidentifiedQueries | Should -Be 25
            $summary.DeviceCount | Should -Be 1
        } finally {
            Set-StrictMode -Off
        }
    }
}

Describe "Test-KaanNextDnsConnection & Device-Named DoH" {
    It "reports ok/DOH with no protocol warning when test.nextdns.io matches" {
        Mock Invoke-RestMethod {
            [pscustomobject]@{
                status     = "ok"
                protocol   = "DOH"
                profile    = "a1b2c3"
                server     = "zepto-ist-1"
                clientName = "Kaan-PC"
                anycast    = $true
            }
        }
        Mock Get-NetAdapter { @() }
        Mock Get-ItemProperty { [pscustomobject]@{ DnsOverHttpsMode = "automatic"; Enabled = 1 } }

        $res = Test-KaanNextDnsConnection -ExpectedProfileId "a1b2c3"
        $res.Status | Should -Be "ok"
        $res.Protocol | Should -Be "DOH"
        $res.MatchesExpectedProfile | Should -BeTrue
        $res.Warnings | Should -BeNullOrEmpty
    }

    It "sends Accept application/json and accepts NextDNS hashed fingerprint profiles while flagging plain mismatches" {
        Mock Invoke-RestMethod {
            [pscustomobject]@{
                status     = "ok"
                protocol   = "DOH"
                profile    = "fp0123456789abcdef"
                server     = "zepto-ist-1"
                clientName = "nextdns-cli"
                anycast    = $false
            }
        }
        Mock Get-NetAdapter { @() }
        Mock Get-ItemProperty { [pscustomobject]@{ DnsOverHttpsMode = "automatic"; Enabled = 1 } }

        $fpRes = Test-KaanNextDnsConnection -ExpectedProfileId "a1b2c3"
        Should -Invoke Invoke-RestMethod -Times 1 -Exactly -ParameterFilter {
            $null -ne $Headers -and $Headers['Accept'] -eq 'application/json'
        }
        $fpRes.Status | Should -Be "ok"
        $fpRes.MatchesExpectedProfile | Should -BeTrue
        $fpRes.Warnings | Should -BeNullOrEmpty

        Mock Invoke-RestMethod {
            [pscustomobject]@{ status = "ok"; protocol = "DOH"; profile = "other99"; server = "zepto-ist-1"; anycast = $false }
        }
        $mismatch = Test-KaanNextDnsConnection -ExpectedProfileId "a1b2c3"
        $mismatch.MatchesExpectedProfile | Should -BeFalse
        @($mismatch.Warnings | Where-Object { $_ -like '*farkli*' }).Count | Should -Be 1
    }

    It "warns when protocol is unencrypted UDP" {
        Mock Invoke-RestMethod {
            [pscustomobject]@{ status = "ok"; protocol = "UDP"; profile = "a1b2c3"; server = "zepto-ist-1"; anycast = $true }
        }
        Mock Get-NetAdapter { @() }
        Mock Get-ItemProperty { $null }

        $res = Test-KaanNextDnsConnection -ExpectedProfileId "a1b2c3"
        ($res.Warnings -join " ") | Should -Match "UDP"
    }

    It "builds URL-encoded device-named DoH template in Set-KaanNextDnsDoH" {
        Mock Write-Host { }
        $out = Set-KaanNextDnsDoH -Provider NextDNS -ProfileId "a1b2c3" -DeviceName "Kaan PC" -DryRun
        $out | Should -BeTrue
        Should -Invoke Write-Host -Times 1 -ParameterFilter {
            $Object -match "https://dns\.nextdns\.io/a1b2c3/Kaan%20PC"
        }
    }

    It "passes Current config object into Invoke-WPFUIThread Parameters in Show-KaanNextDnsConfigDialog" {
        function Invoke-WPFUIThread { param([scriptblock]$ScriptBlock, [hashtable]$Parameters, [switch]$Async, [switch]$PassThru) $null = $ScriptBlock, $Parameters, $Async, $PassThru }
        $prevSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        try {
            Set-Variable -Name 'sync' -Scope Global -Value (@{ Form = [pscustomobject]@{}; DryRun = $false })
            Mock Get-KaanNextDnsConfig {
                [pscustomobject]@{ ProfileId = "z9y8x7"; DeviceName = "DeskPC"; HasApiKey = $true; ApiKey = $null }
            }
            Mock Invoke-WPFUIThread {
                [pscustomobject]@{ Accepted = $false }
            }

            Show-KaanNextDnsConfigDialog | Should -BeFalse
            Should -Invoke Invoke-WPFUIThread -Times 1 -Exactly -ParameterFilter {
                $PassThru -eq $true -and
                $null -ne $Parameters -and
                $null -ne $Parameters['Current'] -and
                $Parameters['Current'].ProfileId -eq "z9y8x7" -and
                $Parameters['Current'].DeviceName -eq "DeskPC" -and
                $Parameters['Current'].HasApiKey -eq $true
            }
        } finally {
            Set-Variable -Name 'sync' -Scope Global -Value ($prevSync)
        }
    }

    It "defaults PurgeStaleDns to true when omitted and skips DHCP DNS reset when -PurgeStaleDns:`$false" {
        function Get-NetAdapter { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([switch]$Physical) $null = $Physical; @([pscustomobject]@{ Name = 'Ethernet'; Status = 'Up'; InterfaceIndex = 12; InterfaceGuid = [guid]::Empty }) }
        function Set-DnsClientServerAddress { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($InterfaceIndex, $ServerAddresses, [switch]$ResetServerAddresses) $null = $InterfaceIndex, $ServerAddresses, $ResetServerAddresses }
        function Get-DnsClientDohServerAddress { param($ServerAddress) $null = $ServerAddress; $null }
        function Add-DnsClientDohServerAddress { param($ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade) $null = $ServerAddress, $DohTemplate, $AllowFallbackToUdp, $AutoUpgrade }
        function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name, $Type, $Value) $null = $Path, $Name, $Type, $Value; $true }
        function Clear-DnsClientCache { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }

        $script:resetCalls = 0
        Mock Set-DnsClientServerAddress { if ($ResetServerAddresses) { $script:resetCalls++ } }

        Set-KaanNextDnsDoH -Provider Cloudflare | Should -BeTrue
        $script:resetCalls | Should -Be 1

        $script:resetCalls = 0
        Set-KaanNextDnsDoH -Provider Cloudflare -PurgeStaleDns:$false | Should -BeTrue
        $script:resetCalls | Should -Be 0
    }

    It "computes official DoH, DoT (-- space encoding), IPv4 DoH, and IPv6 endpoints under tr-TR" {
        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            $ep = Get-KaanNextDnsEndpoints -ProfileId 'a1b2c3' -DeviceName 'John Router'
            $ep | Should -Not -BeNullOrEmpty
            $ep.DoHUrl | Should -BeExactly 'https://dns.nextdns.io/a1b2c3/John%20Router'
            $ep.DoTHostname | Should -BeExactly 'John--Router-a1b2c3.dns.nextdns.io'
            $ep.Ipv4DoH | Should -Be @('45.90.28.0', '45.90.30.0')
            $ep.Ipv6Servers | Should -Be @('2a07:a8c0::a1:b2c3', '2a07:a8c1::a1:b2c3')

            $nonHex = Get-KaanNextDnsEndpoints -ProfileId 'a1I2c3' -DeviceName ''
            $nonHex.DoHUrl | Should -BeExactly 'https://dns.nextdns.io/a1I2c3'
            $nonHex.DoTHostname | Should -BeExactly 'a1I2c3.dns.nextdns.io'
            $nonHex.Ipv6Servers.Count | Should -Be 0
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
        }
    }

    It "lists profiles from /profiles via Get-KaanNextDnsProfiles and supports DryRun" {
        Get-KaanNextDnsProfiles -DryRun | Should -BeNullOrEmpty

        $env:KAANUTIL_NEXTDNS_API_KEY = 'dummy-test-key'
        Mock Invoke-RestMethod {
            [pscustomobject]@{ data = @([pscustomobject]@{ id = 'a1b2c3'; name = 'Default' }) }
        }
        $profiles = @(Get-KaanNextDnsProfiles)
        $profiles.Count | Should -Be 1
        $profiles[0].id | Should -BeExactly 'a1b2c3'
    }

    It "validates ProfileId and formats DryRun/Uninstall calls in Set-KaanNextDnsCliConfig" {
        Mock Write-KaanUiLog { }
        Set-KaanNextDnsCliConfig -ProfileId 'bad id!' -DryRun | Should -BeFalse
        Set-KaanNextDnsCliConfig -ProfileId 'a1b2c3' -DryRun | Should -BeTrue
        Should -Invoke Write-KaanUiLog -Times 1 -ParameterFilter {
            $Message -match 'nextdns\.exe install -config a1b2c3 -auto-activate -report-client-info -cache-size 10MB -max-ttl 5s'
        }
        Set-KaanNextDnsCliConfig -Uninstall -DryRun | Should -BeTrue
    }

    It "auto-discovers the first ProfileId via Get-KaanNextDnsProfiles when ProfileId is left blank in Show-KaanNextDnsConfigDialog" {
        function Invoke-WPFUIThread { param([scriptblock]$ScriptBlock, [hashtable]$Parameters, [switch]$Async, [switch]$PassThru) $null = $ScriptBlock, $Parameters, $Async, $PassThru }
        $prevSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        $isolatedDir = Join-Path $TestDrive ("winutil-autodiscover-" + [guid]::NewGuid().ToString("N"))
        try {
            Set-Variable -Name 'sync' -Scope Global -Value (@{ Form = [pscustomobject]@{}; DryRun = $false; winutildir = $isolatedDir })
            Mock Invoke-WPFUIThread {
                [pscustomobject]@{ Accepted = $true; ProfileId = ''; DeviceName = 'AutoPC'; ApiKey = 'dummy-test-api-key-00000000' }
            }
            Mock Get-KaanNextDnsProfiles {
                @([pscustomobject]@{ id = 'a1b2c3'; name = 'Primary' })
            }
            Mock Write-KaanUiLog { }

            Show-KaanNextDnsConfigDialog | Should -BeTrue
            $savedCfg = Get-KaanNextDnsConfig
            $savedCfg.ProfileId | Should -BeExactly 'a1b2c3'
            $savedCfg.DeviceName | Should -BeExactly 'AutoPC'
            $savedCfg.HasApiKey | Should -BeTrue
        } finally {
            Set-Variable -Name 'sync' -Scope Global -Value ($prevSync)
        }
    }
}
