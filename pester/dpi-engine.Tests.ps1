#===========================================================================
# Tests - DPI engine: ISP detection and GoodbyeDPI argument resolution
#===========================================================================
# Network, DNS and service calls are stubbed; nothing is downloaded or installed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanIspProfile.ps1")
    . (Join-Path $script:repoRoot "functions\public\Install-KaanGoodbyeDpi.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }

    $script:shippedConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\goodbyedpi.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:previousSync = $global:sync

    function script:Set-TestDpiConfig {
        param($Config)
        $global:sync = [hashtable]::Synchronized(@{ configs = @{ goodbyedpi = $Config }; DryRun = $false })
    }

    # A config holding one profile, for argument strings the shipped file does not contain
    function script:New-SingleProfileConfig {
        param([string]$Arguments)
        [pscustomobject]@{
            DnsBackends = $script:shippedConfig.DnsBackends
            Profiles    = [pscustomobject]@{ Test = [pscustomobject]@{ args = $Arguments; dnsRedirect = $false } }
        }
    }
}

AfterAll { $global:sync = $script:previousSync }

Describe "Get-KaanIspProfile" {
    BeforeEach {
        $script:savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        [System.Threading.Thread]::CurrentThread.CurrentCulture = 'tr-TR'
        Mock Test-NetConnection { [pscustomobject]@{ TraceRoute = @('10.0.0.1') } }
        Mock Invoke-RestMethod { throw 'offline' }
    }

    AfterEach {
        [System.Threading.Thread]::CurrentThread.CurrentCulture = $script:savedCulture
    }

    It "recognises <Expected> from an upper-case hop name under tr-TR" -ForEach @(
        @{ Hop = 'ae1.IST.SUPERONLINE.NET'; Expected = 'Superonline' }
        @{ Hop = 'core1.MILLENICOM.COM.TR'; Expected = 'Millenicom' }
        @{ Hop = 'host.TTNET.COM.TR'; Expected = 'TurkTelekom' }
    ) {
        [System.Threading.Thread]::CurrentThread.CurrentCulture.Name | Should -Be 'tr-TR'
        $script:hop = $Hop
        Mock Resolve-DnsName { [pscustomobject]@{ NameHost = $script:hop } }

        $result = Get-KaanIspProfile

        $result.Profile | Should -Be $Expected
        $result.Method | Should -Be 'traceroute-ptr'
    }

    It "falls back to TurkiyeGenel when no hop names an ISP" {
        Mock Resolve-DnsName { [pscustomobject]@{ NameHost = 'router.example.net' } }

        $result = Get-KaanIspProfile

        $result.Profile | Should -Be 'TurkiyeGenel'
        $result.Method | Should -Be 'varsayilan'
    }
}
