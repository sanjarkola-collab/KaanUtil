#===========================================================================
# Tests - Install-KaanSysmon rule set and binary sources
#===========================================================================
# Sysmon is never installed: Start-Process, the signature check and the network are stubbed.

BeforeDiscovery {
    $script:sysmonZipPresent = Test-Path -LiteralPath (Join-Path $PSScriptRoot '..\assets\offline\Sysmon.zip')
}

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Install-KaanSysmon.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanAssetPath.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanRepoHubPath { param([string]$Repo, [string]$RelativePath) $null = $Repo, $RelativePath  }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Path, [string]$Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    function Test-KaanDownloadIntegrity { param($Path, [switch]$RequireSignature, $ExpectedSigner, $MinimumBytes, $Component, $ExpectedSha256) $null = $Path, $RequireSignature, $ExpectedSigner, $MinimumBytes, $Component, $ExpectedSha256  }
    . (Join-Path $script:repoRoot "functions\public\Get-KaanSysmonStatus.ps1")

    $script:manifest = Get-Content -LiteralPath (Join-Path $script:repoRoot 'assets\offline\manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

    function script:Set-TestSync {
        param([string]$KaanRoot, [bool]$Offline)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun = $false; Offline = $Offline; KaanRoot = $KaanRoot
            KaanOfflineManifest = $script:manifest; winutildir = $script:work
        }))
    }
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Install-KaanSysmon" {
    BeforeEach {
        $script:work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $script:toolsDir = Join-Path $script:work 'tools'
        $null = New-Item -ItemType Directory -Path $script:toolsDir -Force
        $script:emptyRoot = Join-Path $script:work 'emptyroot'
        $null = New-Item -ItemType Directory -Path $script:emptyRoot

        Mock Get-KaanRepoHubPath { $null }
        Mock Test-KaanDownloadIntegrity { $true }
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
        Mock Invoke-WebRequest { throw 'no network in tests' }
        Mock Get-KaanSysmonStatus { [pscustomobject]@{ Installed = $false } }
    }

    Context "rule set" {
        BeforeEach {
            # A stand-in binary so these cases exercise the rule set, not the binary source
            Set-Content -LiteralPath (Join-Path $script:toolsDir 'Sysmon64.exe') -Value 'stub'
        }

        It "installs sysmon-modular from the bundled copy, offline, without the network" {
            Set-TestSync -KaanRoot $script:repoRoot -Offline $true

            Install-KaanSysmon -RuleSet 'Modular' | Should -BeTrue

            Should -Invoke Invoke-WebRequest -Times 0 -Exactly
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { @($ArgumentList)[0] -eq '-accepteula' -and @($ArgumentList)[1] -eq '-i' -and @($ArgumentList)[2] -like '*sysmon-modular-sysmonconfig.xml' }
        }

        It "updates the configuration of an installed Sysmon with -c instead of installing again" {
            # Switching rule sets in the 'Sysmon Kural Seti' group, or applying one again, runs on
            # an installed Sysmon, where -i is refused and the rule set did not change
            Set-TestSync -KaanRoot $script:repoRoot -Offline $true
            Mock Get-KaanSysmonStatus { [pscustomobject]@{ Installed = $true } }

            Install-KaanSysmon -RuleSet 'Modular' | Should -BeTrue

            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { @($ArgumentList)[0] -eq '-accepteula' -and @($ArgumentList)[1] -eq '-c' -and @($ArgumentList)[2] -like '*sysmon-modular-sysmonconfig.xml' }
            Should -Invoke Start-Process -Times 0 -Exactly -ParameterFilter { @($ArgumentList) -contains '-i' }
        }

        It "does not install Sysmon without the requested rule set" {
            Set-TestSync -KaanRoot $script:emptyRoot -Offline $true

            Install-KaanSysmon -RuleSet 'SwiftOnSecurity' | Should -BeFalse

            Should -Invoke Start-Process -Times 0 -Exactly
        }

        It "downloads a missing rule set when online and installs with it" {
            Set-TestSync -KaanRoot $script:emptyRoot -Offline $false
            Mock Invoke-WebRequest { Set-Content -LiteralPath $OutFile -Value '<Sysmon schemaversion="4.90"><EventFiltering /></Sysmon>' }

            Install-KaanSysmon -RuleSet 'SwiftOnSecurity' | Should -BeTrue

            $expected = Join-Path $script:toolsDir 'sysmonconfig-export.xml'
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter { @($ArgumentList)[0] -eq '-accepteula' -and @($ArgumentList)[1] -eq '-i' -and @($ArgumentList)[2] -eq $expected }
        }

        It "refuses a download that is not a Sysmon configuration" {
            Set-TestSync -KaanRoot $script:emptyRoot -Offline $false
            Mock Invoke-WebRequest { Set-Content -LiteralPath $OutFile -Value '<html><body>404</body></html>' }

            Install-KaanSysmon -RuleSet 'SwiftOnSecurity' | Should -BeFalse

            Should -Invoke Start-Process -Times 0 -Exactly
            Test-Path -LiteralPath (Join-Path $script:toolsDir 'sysmonconfig-export.xml') | Should -BeFalse
        }
    }

    Context "binary" {
        It "takes Sysmon64.exe from the bundled archive offline" -Skip:(-not $script:sysmonZipPresent) {
            Set-TestSync -KaanRoot $script:repoRoot -Offline $true
            Mock Get-Command { $null } -ParameterFilter { @($Name) -contains 'Sysmon64.exe' }

            Install-KaanSysmon -RuleSet 'Modular' | Should -BeTrue

            $exe = Join-Path $script:toolsDir 'Sysmon64.exe'
            (Get-Item -LiteralPath $exe).Length | Should -BeGreaterThan 1MB
            Should -Invoke Invoke-WebRequest -Times 0 -Exactly
            Should -Invoke Test-KaanDownloadIntegrity -Times 1 -Exactly -ParameterFilter { $Path -eq $exe -and $RequireSignature }
        }

        It "does not try the network offline when there is no binary anywhere" {
            Set-TestSync -KaanRoot $script:emptyRoot -Offline $true
            Mock Get-KaanAssetPath { $null } -ParameterFilter { $RelativePath -like '*Sysmon.zip' }
            Mock Get-KaanAssetPath { Join-Path $script:repoRoot 'assets\offline\sysmon-modular-sysmonconfig.xml' } -ParameterFilter { $RelativePath -like '*sysmonconfig.xml' }
            Mock Get-Command { $null } -ParameterFilter { @($Name) -contains 'Sysmon64.exe' }

            Install-KaanSysmon -RuleSet 'Modular' | Should -BeFalse

            Should -Invoke Invoke-WebRequest -Times 0 -Exactly
            Should -Invoke Start-Process -Times 0 -Exactly
        }
    }
}

Describe "Get-KaanSysmonStatus" {
    It "returns Installed = false, Running = false, DriverLoaded = false when Sysmon is absent" {
        Mock Get-Service { $null }
        Mock Get-CimInstance { $null }

        $status = Get-KaanSysmonStatus
        $status.Installed | Should -BeFalse
        $status.Running | Should -BeFalse
        $status.ServiceName | Should -BeNullOrEmpty
        $status.DriverLoaded | Should -BeFalse
    }

    It "detects Sysmon64 running with driver loaded" {
        Mock Get-Service {
            [pscustomobject]@{ Name = 'Sysmon64'; Status = 'Running' }
        }
        Mock Get-CimInstance {
            [pscustomobject]@{ Name = 'SysmonDrv'; State = 'Running' }
        }

        $status = Get-KaanSysmonStatus
        $status.Installed | Should -BeTrue
        $status.Running | Should -BeTrue
        $status.ServiceName | Should -Be 'Sysmon64'
        $status.DriverLoaded | Should -BeTrue
    }

    It "detects Sysmon 32-bit service installed but stopped" {
        Mock Get-Service {
            [pscustomobject]@{ Name = 'Sysmon'; Status = 'Stopped' }
        }
        Mock Get-CimInstance { $null }

        $status = Get-KaanSysmonStatus
        $status.Installed | Should -BeTrue
        $status.Running | Should -BeFalse
        $status.ServiceName | Should -Be 'Sysmon'
        $status.DriverLoaded | Should -BeFalse
    }

    It "detects SysmonDrv driver running even if service is stopped" {
        Mock Get-Service {
            [pscustomobject]@{ Name = 'Sysmon64'; Status = 'Stopped' }
        }
        Mock Get-CimInstance {
            [pscustomobject]@{ Name = 'SysmonDrv'; State = 'Running' }
        }

        $status = Get-KaanSysmonStatus
        $status.Installed | Should -BeTrue
        $status.Running | Should -BeFalse
        $status.ServiceName | Should -Be 'Sysmon64'
        $status.DriverLoaded | Should -BeTrue
    }
}

