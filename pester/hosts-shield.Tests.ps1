#===========================================================================
# Tests - Install-KaanHostsShield list source
#===========================================================================
# SystemRoot points at TestDrive for each test, so the machine's hosts file is never read or
# written; the network and the repo hub are stubbed. The bundled archive is the real one.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanAssetPath.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanRepoHubPath { param([string]$Repo, [string]$RelativePath) $null = $Repo, $RelativePath  }
    function ipconfig { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidAssignmentToAutomaticVariable', '', Justification = 'Mock mirrors target function parameter name (-Profile).')] param($CmdArgs) $null = $CmdArgs }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

    # The tests redirect SystemRoot, and Windows PowerShell 5.1 loads ConvertFrom-Json's and the zip
    # assemblies from the GAC through a path built from it. The compiled script hands the manifest
    # over already parsed ($sync.KaanOfflineManifest, see Compile.ps1), so do the same here.
    $script:manifest = Get-Content -LiteralPath (Join-Path $script:repoRoot 'assets\offline\manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Add-Type -AssemblyName System.IO.Compression.FileSystem
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Install-KaanHostsShield list source" {
    BeforeEach {
        $script:previousSystemRoot = $env:SystemRoot
        $fakeRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $etc = Join-Path $fakeRoot 'System32\drivers\etc'
        $null = New-Item -ItemType Directory -Path $etc -Force
        $script:hostsFile = Join-Path $etc 'hosts'
        Set-Content -LiteralPath $script:hostsFile -Value '127.0.0.1 my.own.entry' -Encoding ASCII
        $env:SystemRoot = $fakeRoot

        $script:emptyRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:emptyRoot

        Mock Get-KaanBackupRoot { Join-Path $TestDrive 'backup' }
        Mock ipconfig { }
        Mock Invoke-WebRequest { throw 'no network in tests' }
        Mock Get-KaanRepoHubPath { $null }
    }

    AfterEach { $env:SystemRoot = $script:previousSystemRoot }

    It "writes the chosen variant from the bundled archive offline, without the network" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; Offline = $true; KaanRoot = $script:repoRoot; KaanOfflineManifest = $script:manifest }))

        Install-KaanHostsShield -Variant 'Gambling' | Should -BeTrue

        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
        $written = Get-Content -LiteralPath $script:hostsFile -Raw
        $written | Should -Match ([regex]::Escape('stevenblack-hosts.zip (Gambling/hosts)'))
        $written | Should -Match ([regex]::Escape('127.0.0.1 my.own.entry'))
        ([regex]::Matches($written, '(?m)^0\.0\.0\.0 ')).Count | Should -BeGreaterThan 1000
    }

    It "falls back to the bundled archive when the download fails" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; KaanRoot = $script:repoRoot; KaanOfflineManifest = $script:manifest }))

        Install-KaanHostsShield -Variant 'Base' | Should -BeTrue

        Should -Invoke Invoke-WebRequest -Times 1 -Exactly
        Get-Content -LiteralPath $script:hostsFile -Raw | Should -Match ([regex]::Escape('(Base/hosts)'))
    }

    It "asks the repo hub for the chosen variant, not always the base list" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; KaanRoot = $script:emptyRoot; KaanOfflineManifest = $script:manifest }))

        Install-KaanHostsShield -Variant 'Gambling' -WarningAction SilentlyContinue | Should -BeFalse

        Should -Invoke Get-KaanRepoHubPath -Times 1 -Exactly -ParameterFilter { $RelativePath -eq 'alternates/gambling/hosts' }
        Get-Content -LiteralPath $script:hostsFile -Raw | Should -Not -Match 'KAANUTIL HOSTS SHIELD'
    }
}
