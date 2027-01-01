#===========================================================================
# Tests - DPI engine: ISP detection and GoodbyeDPI argument resolution
#===========================================================================
# Network, DNS and service calls are stubbed; nothing is downloaded or installed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanIspProfile.ps1")
    . (Join-Path $script:repoRoot "functions\public\Install-KaanGoodbyeDpi.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanAssetPath.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Path, [string]$Component) $null = $Path, $Component  }
    # The hardened staging folder, inside the test drive
    function Get-KaanSecureStagingDirectory {
        param($Name, [switch]$Unique, $Component); $null = $Name, $Unique, $Component;
        $folder = Join-Path $TestDrive ("staging\" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        $folder
    }

    $script:shippedConfig = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\goodbyedpi.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

    function script:Set-TestDpiConfig {
        param($Config)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ configs = @{ goodbyedpi = $Config }; DryRun = $false }))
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

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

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
        @{ Hop = 'ae1.IST.SUPERONLINE.NET'; Expected = 'SuperonlineAlt1' }
        @{ Hop = 'core1.MILLENICOM.COM.TR'; Expected = 'TurkTelekom' }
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

Describe "Resolve-KaanDpiArguments" {
    BeforeEach { Set-TestDpiConfig $script:shippedConfig }

    It "accepts every shipped profile" {
        foreach ($name in $script:shippedConfig.Profiles.PSObject.Properties.Name) {
            Resolve-KaanDpiArguments -Profile $name | Should -Not -BeNullOrEmpty -Because "profile '$name' must start goodbyedpi.exe"
        }
    }

    It "appends the profile's DNS backend to a redirecting profile" {
        Resolve-KaanDpiArguments -Profile 'TurkiyeGenel' |
            Should -Be '-5 --set-ttl 5 --dns-addr 9.9.9.9 --dns-port 9953 --dnsv6-addr 2620:fe::fe --dnsv6-port 9953'
    }

    It "uses an explicit DNS backend over the profile's own" {
        Resolve-KaanDpiArguments -Profile 'TurkiyeGenel' -DnsBackend 'Cloudflare' |
            Should -Be '-5 --set-ttl 5 --dns-addr 1.1.1.1 --dns-port 53 --dnsv6-addr 2606:4700:4700::1111 --dnsv6-port 53'
    }

    It "adds no DNS redirect for backend None or a non-redirecting profile" {
        Resolve-KaanDpiArguments -Profile 'TurkiyeGenel' -DnsBackend 'None' | Should -Be '-5 --set-ttl 5'
        Resolve-KaanDpiArguments -Profile 'Minimal' | Should -Be '-4'
    }

    It "falls back to the same arguments as the shipped config when the config is not loaded" {
        # The built-in table is used only when $sync.configs.goodbyedpi is missing; it must not
        # silently start a different profile than the one the user picked
        foreach ($property in $script:shippedConfig.Profiles.PSObject.Properties) {
            Set-Variable -Name 'sync' -Scope Global -Value ($null)
            $fallback = Resolve-KaanDpiArguments -Profile $property.Name -DnsBackend 'None'
            $fallback | Should -Be ([string]$property.Value.args) -Because "profile '$($property.Name)' must match config/goodbyedpi.json"

            $redirected = Resolve-KaanDpiArguments -Profile $property.Name -DnsBackend 'Quad9'
            ($redirected -match '--dns-addr') | Should -Be ([bool]$property.Value.dnsRedirect) -Because "dnsRedirect of '$($property.Name)'"
        }
    }
    It "rejects an option goodbyedpi.exe does not know" {
        Set-TestDpiConfig (New-SingleProfileConfig '-5 --max-ttl 4')

        Resolve-KaanDpiArguments -Profile 'Test' | Should -BeNullOrEmpty
    }

    It "drops --auto-ttl next to --set-ttl without eating the following option" -ForEach @(
        @{ Arguments = '-5 --set-ttl 4 --auto-ttl -q'; Expected = '-5 --set-ttl 4 -q' }
        @{ Arguments = '-5 --set-ttl 4 --auto-ttl --frag-by-sni'; Expected = '-5 --set-ttl 4 --frag-by-sni' }
        @{ Arguments = '-5 --set-ttl 4 --auto-ttl 1-4-10 -q'; Expected = '-5 --set-ttl 4 -q' }
    ) {
        Set-TestDpiConfig (New-SingleProfileConfig $Arguments)

        Resolve-KaanDpiArguments -Profile 'Test' | Should -Be $Expected
    }
}

Describe "Get-KaanGoodbyeDpiBinary package source" {
    BeforeEach {
        $script:installDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:emptyRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:emptyRoot
        Mock Invoke-WebRequest { throw 'no network in tests' }
        Mock Set-KaanSecureDirectory { $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    }

    It "installs from the bundled, manifest-verified copy without the network" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ configs = @{ goodbyedpi = $script:shippedConfig }; DryRun = $false; KaanRoot = $script:repoRoot }))

        $exe = Get-KaanGoodbyeDpiBinary -InstallDir $script:installDir

        $exe | Should -Be (Join-Path $script:installDir 'goodbyedpi.exe')
        Test-Path -LiteralPath $exe -PathType Leaf | Should -BeTrue
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        Test-Path -LiteralPath (Join-Path $script:repoRoot 'assets\offline\goodbyedpi-0.2.3rc3-turkey.zip') | Should -BeTrue -Because 'the bundled package must not be consumed'
    }

    It "does not try the network in offline mode when there is no local copy" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ configs = @{ goodbyedpi = $script:shippedConfig }; DryRun = $false; KaanRoot = $script:emptyRoot; Offline = $true }))

        Get-KaanGoodbyeDpiBinary -InstallDir $script:installDir -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
    }

    It "falls back to the release download when there is no local copy" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ configs = @{ goodbyedpi = $script:shippedConfig }; DryRun = $false; KaanRoot = $script:emptyRoot }))

        Get-KaanGoodbyeDpiBinary -InstallDir $script:installDir -WarningAction SilentlyContinue | Should -BeNullOrEmpty
        Should -Invoke Invoke-WebRequest -Times 1 -Exactly -ParameterFilter { $Uri -eq $script:shippedConfig.Service.release.url }
    }
}

Describe "Get-KaanGoodbyeDpiBinary with a binary already installed" {
    BeforeEach {
        $script:installDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:installDir
        # The real, verified goodbyedpi.exe from the bundled package
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        $zip = [System.IO.Compression.ZipFile]::OpenRead((Join-Path $script:repoRoot 'assets\offline\goodbyedpi-0.2.3rc3-turkey.zip'))
        try {
            $arch = if ([Environment]::Is64BitOperatingSystem) { 'x86_64' } else { 'x86' }
            $sysName = if ($arch -eq 'x86_64') { 'WinDivert64.sys' } else { 'WinDivert32.sys' }
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry("$arch/goodbyedpi.exe"), (Join-Path $script:installDir 'goodbyedpi.exe'))
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry("$arch/WinDivert.dll"), (Join-Path $script:installDir 'WinDivert.dll'))
            [System.IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry("$arch/$sysName"), (Join-Path $script:installDir $sysName))
        } finally { $zip.Dispose() }
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ configs = @{ goodbyedpi = $script:shippedConfig }; DryRun = $false; KaanRoot = $script:repoRoot }))
        Mock Invoke-WebRequest { throw 'no network in tests' }
    }

    It "hardens the directory before reusing the binary in it" {
        Mock Set-KaanSecureDirectory { $true }

        Get-KaanGoodbyeDpiBinary -InstallDir $script:installDir | Should -Be (Join-Path $script:installDir 'goodbyedpi.exe')

        Should -Invoke Set-KaanSecureDirectory -Times 1 -Exactly -ParameterFilter { $Path -eq $script:installDir }
    }

    It "does not hand out a binary from a directory it could not harden" {
        Mock Set-KaanSecureDirectory { $false }

        Get-KaanGoodbyeDpiBinary -InstallDir $script:installDir | Should -BeNullOrEmpty
    }

    It "neither trusts nor deletes an unverified binary in DryRun" {
        Mock Set-KaanSecureDirectory { $true }
        $exe = Join-Path $script:installDir 'goodbyedpi.exe'
        [System.IO.File]::WriteAllText($exe, 'not goodbyedpi')

        Get-KaanGoodbyeDpiBinary -InstallDir $script:installDir -DryRun | Out-Null

        Test-Path -LiteralPath $exe | Should -BeTrue
        Should -Invoke Set-KaanSecureDirectory -Times 0 -Exactly
    }
}

Describe "Invoke-KaanZapretDpi -Stop" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanZapretDpi.ps1")
        function Unregister-KaanVpnGuard { param([switch]$DryRun) $null = $DryRun  }
        function Remove-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$KeepBinaries, [switch]$DryRun) $null = $KeepBinaries, $DryRun  }
        function Remove-KaanZapretDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$KeepBinaries, [switch]$DryRun) $null = $KeepBinaries, $DryRun  }
    }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Unregister-KaanVpnGuard { $true }
        Mock Remove-KaanGoodbyeDpi { $true }
        Mock Remove-KaanZapretDpi { $true }
    }

    It "removes the ZapretDPI service and its VPN Guard" {
        Invoke-KaanZapretDpi -Stop | Should -BeTrue

        Should -Invoke Unregister-KaanVpnGuard -Times 1 -Exactly
        Should -Invoke Remove-KaanZapretDpi -Times 1 -Exactly -ParameterFilter { $KeepBinaries }
    }

    It "reports a failed Zapret removal instead of success" {
        Mock Remove-KaanZapretDpi { $false }

        Invoke-KaanZapretDpi -Profile 'Stop' | Should -BeFalse
    }

    It "passes DryRun to every step" {
        Invoke-KaanZapretDpi -Stop -DryRun | Should -BeTrue

        Should -Invoke Unregister-KaanVpnGuard -Times 1 -Exactly -ParameterFilter { $DryRun }
        Should -Invoke Remove-KaanZapretDpi -Times 1 -Exactly -ParameterFilter { $DryRun }
    }
}

Describe "Install-KaanGoodbyeDpi blacklist mode" {
    BeforeEach {
        $script:installDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:installDir
        $script:exe = Join-Path $script:installDir 'goodbyedpi.exe'
        function script:Set-BlacklistConfig {
            param([string[]]$Domains)
            $config = $script:shippedConfig | ConvertTo-Json -Depth 8 | ConvertFrom-Json
            $config.Service.installDir = $script:installDir
            $config.Blacklist.domains = @($Domains)
            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ configs = @{ goodbyedpi = $config }; DryRun = $false }))
        }
        function Remove-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$KeepBinaries, [switch]$DryRun) $null = $KeepBinaries, $DryRun  }
        function Register-KaanVpnGuard { param([switch]$DryRun) $null = $DryRun  }
        Mock Remove-KaanGoodbyeDpi { $true }
        Mock Get-KaanGoodbyeDpiBinary { $script:exe }
        Mock New-Service { }
        Mock Start-Service { }
        Mock Get-Service { [pscustomobject]@{ Name = 'GoodbyeDPI_KaanSuite'; Status = 'Running' } }
        Mock Test-KaanNextDnsActive { $false }
    }

    It "registers no service when the domain list is empty" {
        Set-BlacklistConfig -Domains @()

        Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' -UseBlacklist | Should -BeFalse

        Should -Invoke New-Service -Times 0 -Exactly
    }

    It "writes the list and points the service at it" {
        Set-BlacklistConfig -Domains @('discord.com', 'roblox.com')

        Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' -UseBlacklist | Should -BeTrue

        $list = Join-Path $script:installDir 'DpiBlacklist.txt'
        @(Get-Content -LiteralPath $list) | Should -Be @('discord.com', 'roblox.com')
        Should -Invoke New-Service -Times 1 -Exactly -ParameterFilter { $BinaryPathName.Contains(('--blacklist "{0}"' -f $list)) }
    }
}

Describe "Install-KaanGoodbyeDpi failed start" {
    BeforeEach {
        $script:installDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:installDir
        $script:exe = Join-Path $script:installDir 'goodbyedpi.exe'
        $config = $script:shippedConfig | ConvertTo-Json -Depth 8 | ConvertFrom-Json
        $config.Service.installDir = $script:installDir
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ configs = @{ goodbyedpi = $config }; DryRun = $false }))
        function Remove-KaanGoodbyeDpi { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$KeepBinaries, [switch]$DryRun) $null = $KeepBinaries, $DryRun  }
        function Register-KaanVpnGuard { param([switch]$DryRun) $null = $DryRun  }
        Mock Remove-KaanGoodbyeDpi { $true }
        Mock Get-KaanGoodbyeDpiBinary { $script:exe }
        Mock New-Service { }
        Mock Start-Service { }
        Mock Get-Service { [pscustomobject]@{ Name = 'GoodbyeDPI_KaanSuite'; Status = 'Running' } }
        Mock Test-KaanNextDnsActive { $false }
        Mock Test-KaanEncryptedDnsActive { $false }
    }

    It "removes the registered service again when Start-Service throws" {
        Mock Start-Service { throw 'start failed' }

        Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' | Should -BeFalse

        # once for the pre-install cleanup, once for the rollback, both keeping the binaries
        Should -Invoke Remove-KaanGoodbyeDpi -Times 2 -Exactly -ParameterFilter { $KeepBinaries }
        Test-Path -LiteralPath (Join-Path $script:installDir 'kaan-dpi-state.json') | Should -BeFalse
    }

    It "removes the registered service again when it does not reach Running" {
        Mock Get-Service { [pscustomobject]@{ Name = 'GoodbyeDPI_KaanSuite'; Status = 'Stopped' } }

        Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' | Should -BeFalse

        Should -Invoke Remove-KaanGoodbyeDpi -Times 2 -Exactly -ParameterFilter { $KeepBinaries }
    }

    It "still reports failure when the rollback itself throws" {
        Mock Start-Service { throw 'start failed' }
        $script:removeCalls = 0
        Mock Remove-KaanGoodbyeDpi { $script:removeCalls++; if ($script:removeCalls -gt 1) { throw 'sc delete failed' }; $true }

        { Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' | Should -BeFalse } | Should -Not -Throw
    }

    It "does not run a rollback or stop the existing service when binary preparation fails" {
        Mock Get-KaanGoodbyeDpiBinary { $null }

        Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' | Should -BeFalse

        Should -Invoke New-Service -Times 0 -Exactly
        Should -Invoke Remove-KaanGoodbyeDpi -Times 0 -Exactly
    }

    It "keeps the service and writes the state file on success" {
        Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' | Should -BeTrue

        Should -Invoke Remove-KaanGoodbyeDpi -Times 1 -Exactly
        $statePath = Join-Path $script:installDir 'kaan-dpi-state.json'
        Test-Path -LiteralPath $statePath | Should -BeTrue
        $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $state.DnsBackend | Should -Be 'Quad9'
    }

    It "sets DnsBackend to None and omits --dns-addr when NextDNS is active" {
        Mock Test-KaanNextDnsActive { $true }
        Mock Test-KaanEncryptedDnsActive { $true }

        Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' | Should -BeTrue

        $statePath = Join-Path $script:installDir 'kaan-dpi-state.json'
        Test-Path -LiteralPath $statePath | Should -BeTrue
        $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
        $state.DnsBackend | Should -Be 'None'
        $state.Arguments | Should -Not -Match '--dns-addr'
    }

    It "registers and removes nothing in DryRun" {
        Install-KaanGoodbyeDpi -Profile 'TurkiyeGenel' -DryRun | Should -BeTrue

        Should -Invoke New-Service -Times 0 -Exactly
        Should -Invoke Remove-KaanGoodbyeDpi -Times 0 -Exactly
    }
}
