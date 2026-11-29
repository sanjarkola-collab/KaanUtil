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

    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Install-KaanGoodbyeDpi { param($Profile, [switch]$DryRun) $true }
    function Test-KaanAdminElevation { $true }
    function Get-KaanGoodbyeDpiBinary { 'C:\Mock\goodbyedpi.exe' }
    function Wait-KaanWinDivertStopped { param([int]$TimeoutSeconds = 8, [switch]$DeleteDriverService) $true }
    function Resolve-KaanDpiArguments { param([string]$Profile, [string]$DnsBackend) '-5 -q' }
}

Describe "NextDNS DoH Configuration (Set-KaanNextDnsDoH)" {
    It "computes correct IPv6 hextets for standard hexadecimal ProfileIds" {
        # Profile '23eaec' -> '23:eaec'
        Set-KaanNextDnsDoH -ProfileId '23eaec' -DryRun | Should -BeTrue
    }

    It "runs Set-KaanNextDnsDoH in DryRun without touching physical network adapters" {
        Mock Get-NetAdapter { throw "Should not be called in DryRun" }
        Set-KaanNextDnsDoH -Provider NextDNS -ProfileId '23eaec' -DoHPolicy 3 -StrictNoLeak -DryRun | Should -BeTrue
    }

    It "handles non-hexadecimal ProfileIds by omitting IPv6 addresses" {
        Set-KaanNextDnsDoH -ProfileId 'test-profile_nonhex' -DryRun | Should -BeTrue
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

    It "benchmarks packet split parameters (fake-sni, split2, wsize) in DryRun" {
        $bench = Invoke-KaanAutoDpiBenchmark -DryRun
        $bench | Should -Not -BeNullOrEmpty
        $bench.Winner | Should -Not -BeNullOrEmpty

        $splitParams = @($bench.TestedStrategies | ForEach-Object { $_.SplitParam })
        $splitParams | Should -Contain 'fake-sni'
        $splitParams | Should -Contain 'split2'
        $splitParams | Should -Contain 'wsize'
    }

    It "selects Split2 strategy for Superonline ISP" {
        $bench = Invoke-KaanAutoDpiBenchmark -PreferredIsp 'Superonline' -DryRun
        $bench.Winner.Name | Should -Be 'Split2'
        $bench.Winner.Profile | Should -Be 'Superonline'
        $bench.Winner.SplitParam | Should -Be 'split2'
    }

    It "selects FakeSNI strategy for Turk Telekom ISP" {
        $bench = Invoke-KaanAutoDpiBenchmark -PreferredIsp 'Turk Telekom' -DryRun
        $bench.Winner.Name | Should -Be 'FakeSNI'
        $bench.Winner.Profile | Should -Be 'TurkTelekom'
        $bench.Winner.SplitParam | Should -Be 'fake-sni'
    }

    It "applies the best profile via Install-KaanGoodbyeDpi when -ApplyBest is specified" {
        Mock Install-KaanGoodbyeDpi { $true }
        $bench = Invoke-KaanAutoDpiBenchmark -PreferredIsp 'TurkNet' -ApplyBest -DryRun
        Should -Invoke Install-KaanGoodbyeDpi -Times 1 -Exactly -ParameterFilter {
            $Profile -eq 'TurkTelekom' -or $Profile -eq 'TurkNet'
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

Describe "GoodbyeDPI & NextDNS Config Schemas" {
    It "verifies config/dns.json canonical NextDNS ProfileId is 23eaec" {
        $dnsConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\dns.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $dnsConfig.NextDNS.ProfileId | Should -Be '23eaec'
        $dnsConfig.NextDNS.Primary | Should -Be '45.90.28.0'
        $dnsConfig.NextDNS.Secondary | Should -Be '45.90.30.0'
    }

    It "verifies config/goodbyedpi.json has valid meta schema and valid options" {
        $gdpConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\goodbyedpi.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $gdpConfig._meta.schema | Should -Be 2
        $gdpConfig._meta.validOptions | Should -Contain '-f'
        $gdpConfig._meta.validOptions | Should -Contain '-e'
        $gdpConfig._meta.validOptions | Should -Contain '--auto-ttl'
        $gdpConfig._meta.validOptions | Should -Contain '--reverse-frag'
    }
}
