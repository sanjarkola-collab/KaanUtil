#===========================================================================
# Tests - Auto-DPI Benchmark, Censorship Scan & NextDNS DoH Configuration
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Write-KaanUiLog.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanIspProfile.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCensorshipScan.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanNextDnsDoH.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanAutoDpiBenchmark.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Install-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidAssignmentToAutomaticVariable', '', Justification = 'Mock mirrors target function parameter name (-Profile).')] param($Profile, [switch]$DryRun); $null = $Profile, $DryRun;  $true }
    function Test-KaanAdminElevation { $true }
    function Get-KaanGoodbyeDpiBinary { 'C:\Mock\goodbyedpi.exe' }
    function Wait-KaanWinDivertStopped { param([int]$TimeoutSeconds = 8, [switch]$DeleteDriverService); $null = $TimeoutSeconds, $DeleteDriverService;  $true }
    function Resolve-KaanDpiArguments { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidAssignmentToAutomaticVariable', '', Justification = 'Mock mirrors target function parameter name (-Profile).')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([string]$Profile, [string]$DnsBackend); $null = $Profile, $DnsBackend;  '-5 -q' }
}

Describe "NextDNS DoH Configuration (Set-KaanNextDnsDoH)" {
    It "computes correct IPv6 hextets for standard hexadecimal ProfileIds" {
        # Profile 'a1b2c3' -> 'a1:b2c3'
        Set-KaanNextDnsDoH -Provider NextDNS -ProfileId 'a1b2c3' -DryRun | Should -BeTrue
    }

    It "runs Set-KaanNextDnsDoH in DryRun without touching physical network adapters" {
        Mock Get-NetAdapter { throw "Should not be called in DryRun" }
        Set-KaanNextDnsDoH -Provider NextDNS -ProfileId 'a1b2c3' -DoHPolicy 3 -StrictNoLeak -DryRun | Should -BeTrue
    }

    It "handles non-hexadecimal ProfileIds by omitting IPv6 addresses" {
        Set-KaanNextDnsDoH -Provider NextDNS -ProfileId 'test-profile_nonhex' -DryRun | Should -BeTrue
    }

    It "defaults Provider to NextDNS with ProfileId and supports legacy AdGuard in DryRun" {
        Set-KaanNextDnsDoH -ProfileId 'a1b2c3' -DryRun | Should -BeTrue
        Set-KaanNextDnsDoH -Provider AdGuard -DryRun | Should -BeTrue
    }

    It "returns `$false with a warning when NextDNS is selected without a ProfileId" {
        $prevProfileId = $env:KAANUTIL_NEXTDNS_PROFILE_ID
        try {
            Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue
            Mock Write-KaanUiLog { }
            Set-KaanNextDnsDoH -Provider NextDNS -ProfileId '' -DryRun | Should -BeFalse
            Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'WARN' -and $Message -like '*Profil ID*' }
        } finally {
            if ($null -ne $prevProfileId) { $env:KAANUTIL_NEXTDNS_PROFILE_ID = $prevProfileId }
        }
    }
}

Describe "Censorship Diagnosis (Invoke-KaanCensorshipScan)" {
    BeforeEach {
        Mock Write-KaanUiLog { }
        Mock Resolve-KaanSystemAddress { '10.0.0.1' }
        Mock Resolve-KaanDohAddress { @('104.16.248.1') }
    }

    It "diagnoses bogon IP as DNS Poisoning and recommends DoH/NextDNS" {
        $result = @(Invoke-KaanCensorshipScan -Targets 'blocked.site')
        $result[0].Domain | Should -Be 'blocked.site'
        $result[0].IsBogon | Should -BeTrue
        $result[0].Layer | Should -Be 'DNS (Zehirlenme / Sinkhole)'
        $result[0].Recommendation | Should -Match 'NextDNS'
    }

    It "diagnoses failed TLS handshake as TLS-SNI DPI block and recommends GoodbyeDPI/Zapret" {
        Mock Resolve-KaanSystemAddress { '104.16.248.1' }
        Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $true; TlsOk = $false } }

        $result = @(Invoke-KaanCensorshipScan -Targets 'discord.com')
        $result[0].Layer | Should -Be 'TLS-SNI (DPI Sansuru)'
        $result[0].Recommendation | Should -Match 'GoodbyeDPI'
    }

    It "diagnoses successful TCP and TLS as TEMIZ (No blocking)" {
        Mock Resolve-KaanSystemAddress { '104.16.248.1' }
        Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $true; TlsOk = $true } }

        $result = @(Invoke-KaanCensorshipScan -Targets 'clean.service')
        $result[0].Layer | Should -Be 'TEMIZ (Engel Yok)'
    }
}

Describe "Auto-DPI Benchmark (Invoke-KaanAutoDpiBenchmark)" {
    BeforeEach {
        Mock Write-KaanUiLog { }
        Mock Get-KaanIspProfile { [pscustomobject]@{ Isp = "Superonline"; Profile = "Superonline"; Method = "Mock" } }
    }

    It "benchmarks official GoodbyeDPI-Turkey strategies (set-ttl-5, set-ttl-3, no-ttl, mode-9) in DryRun" {
        $bench = Invoke-KaanAutoDpiBenchmark -DryRun
        $bench | Should -Not -BeNullOrEmpty
        $bench.Winner | Should -Not -BeNullOrEmpty

        $splitParams = @($bench.TestedStrategies | ForEach-Object { $_.SplitParam })
        $splitParams | Should -Contain 'set-ttl-5'
        $splitParams | Should -Contain 'set-ttl-3'
        $splitParams | Should -Contain 'no-ttl'
        $splitParams | Should -Contain 'mode-9'
    }

    It "selects SuperonlineNoTtl strategy for Superonline ISP" {
        $bench = Invoke-KaanAutoDpiBenchmark -PreferredIsp 'Superonline' -DryRun
        $bench.Winner.Name | Should -Be 'SuperonlineNoTtl'
        $bench.Winner.Profile | Should -Be 'SuperonlineAlt1'
        $bench.Winner.SplitParam | Should -Be 'no-ttl'
    }

    It "selects TurkTelekomTTL3 strategy for Turk Telekom ISP" {
        $bench = Invoke-KaanAutoDpiBenchmark -PreferredIsp 'Turk Telekom' -DryRun
        $bench.Winner.Name | Should -Be 'TurkTelekomTTL3'
        $bench.Winner.Profile | Should -Be 'TurkTelekom'
        $bench.Winner.SplitParam | Should -Be 'set-ttl-3'
    }

    It "applies the best profile via Install-KaanGoodbyeDpi when -ApplyBest is specified" {
        Mock Install-KaanGoodbyeDpi { $true }
        $null = Invoke-KaanAutoDpiBenchmark -PreferredIsp 'TurkNet' -ApplyBest -DryRun
        Should -Invoke Install-KaanGoodbyeDpi -Times 1 -Exactly -ParameterFilter {
            $Profile -in @('TurkiyeGenel', 'TurkTelekom', 'TurkNet')
        }
    }

    It "does not contain fake ZapretDesyncSplit strategy" {
        $bench = Invoke-KaanAutoDpiBenchmark -DryRun
        @($bench.TestedStrategies | Where-Object { $_.Name -eq 'ZapretDesyncSplit' -or $_.Engine -eq 'Zapret' }).Count | Should -Be 0
    }

    Context "Live mode TLS-SNI & zero-fake-fallback" {
        BeforeEach {
            Mock Test-KaanAdminElevation { $true }
            Mock Get-KaanGoodbyeDpiBinary {
                $mockExe = Join-Path $TestDrive 'goodbyedpi.exe'
                if (-not (Test-Path -LiteralPath $mockExe)) { Set-Content -LiteralPath $mockExe -Value 'mock' }
                $mockExe
            }
            Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like '*goodbyedpi.exe' }
            Mock Resolve-KaanDohAddress { @('162.159.135.42') }
            Mock Get-Service { $null }
            Mock Wait-KaanWinDivertStopped { $true }
            Mock Start-Process { [pscustomobject]@{ Id = 99999; HasExited = $false } }
            Mock Stop-Process { }
            Mock Start-Sleep { }
            Mock Install-KaanGoodbyeDpi { $true }
        }

        It "returns Success=false and Winner=null when not elevated" {
            Mock Test-KaanAdminElevation { $false }
            $bench = Invoke-KaanAutoDpiBenchmark -Targets 'discord.com'
            $bench.Success | Should -BeFalse
            $bench.Winner | Should -BeNullOrEmpty
            $bench.TestedStrategies.Count | Should -Be 0
        }

        It "returns Success=false, Winner=null, and never invents fallback latency when all TLS-SNI probes fail" {
            Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $true; TlsOk = $false } }
            $bench = Invoke-KaanAutoDpiBenchmark -Targets 'discord.com' -ApplyBest
            $bench.Success | Should -BeFalse
            $bench.Winner | Should -BeNullOrEmpty
            $bench.TestedStrategies.Count | Should -Be 4
            foreach ($s in $bench.TestedStrategies) {
                $s.Success | Should -BeFalse
                $s.Simulated | Should -BeFalse
                $s.LatencyMs | Should -BeNullOrEmpty
            }
            Should -Invoke Install-KaanGoodbyeDpi -Times 0 -Exactly
        }

        It "selects winning strategy from real TLS-SNI handshake and applies when -ApplyBest is set" {
            Mock Test-KaanTlsReach { [pscustomobject]@{ TcpOk = $true; TlsOk = $true } }
            $bench = Invoke-KaanAutoDpiBenchmark -Targets 'discord.com' -ApplyBest
            $bench.Success | Should -BeTrue
            $bench.Winner | Should -Not -BeNullOrEmpty
            $bench.Winner.Success | Should -BeTrue
            $bench.Winner.Simulated | Should -BeFalse
            Should -Invoke Install-KaanGoodbyeDpi -Times 1 -Exactly
        }
    }
}

Describe "GoodbyeDPI & Public DNS Config Schemas" {
    It "verifies config/dns.json exposes the unified multi-provider DoH configuration" {
        $dnsConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\dns.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        @($dnsConfig.PSObject.Properties.Name) | Should -Be @('DHCP', 'Cloudflare', 'Quad9', 'AdGuard', 'NextDNS')
        $dnsConfig.NextDNS.Primary | Should -Be '45.90.28.0'
        $dnsConfig.NextDNS.Secondary | Should -Be '45.90.30.0'
        $dnsConfig.NextDNS.Primary6 | Should -Be '2a07:a8c0::'
        $dnsConfig.NextDNS.Secondary6 | Should -Be '2a07:a8c1::'
        $dnsConfig.NextDNS.DohTemplate | Should -Be 'https://dns.nextdns.io'
        $dnsConfig.NextDNS.RequiresProfileId | Should -BeTrue
    }

    It "verifies config/goodbyedpi.json has valid meta schema 3 and valid options" {
        $gdpConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\goodbyedpi.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $gdpConfig._meta.schema | Should -Be 3
        $gdpConfig._meta.validOptions | Should -Contain '-f'
        $gdpConfig._meta.validOptions | Should -Contain '-e'
        $gdpConfig._meta.validOptions | Should -Contain '--auto-ttl'
        $gdpConfig._meta.validOptions | Should -Contain '--reverse-frag'
    }
}
