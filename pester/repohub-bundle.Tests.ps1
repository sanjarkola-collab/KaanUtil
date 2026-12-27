#===========================================================================
# Tests - RepoHub tools load from the bundled, manifest-verified archives
#===========================================================================
# Nothing is downloaded and no audit runs: Invoke-HardeningKitty is replaced by a recorder.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanRepoHubTool.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanAssetPath.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanRepoHubPath { param([string]$Repo, [string]$RelativePath) $null = $Repo, $RelativePath  }
    function Get-KaanSecurityDashboard { }

    $script:manifest = Get-Content -LiteralPath (Join-Path $script:repoRoot 'assets\offline\manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:hardeningZip = Join-Path $script:repoRoot 'assets\offline\HardeningKitty.zip'
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

    function script:Set-TestSync {
        param([string]$Root, [bool]$Offline = $false)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; Offline = $Offline; KaanRoot = $Root; KaanOfflineManifest = $script:manifest; winutildir = $Root }))
    }
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Get-KaanRepoHubToolPath" {
    BeforeEach { Mock Get-KaanRepoHubPath { $null } }

    It "returns the bundled HardeningKitty archive before any unverified source" {
        Set-TestSync $script:repoRoot

        Get-KaanRepoHubToolPath -Tool 'HardeningKitty' | Should -Be ("BUNDLE:$($script:hardeningZip)|HardeningKitty-master/HardeningKitty.psm1")
        Should -Invoke Get-KaanRepoHubPath -Times 0 -Exactly
    }

    It "uses no unverified module source when the archive is not there" {
        $emptyRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $emptyRoot
        Set-TestSync $emptyRoot
        # A clone and a cached copy that would have been loaded before
        Mock Get-KaanRepoHubPath { Join-Path $emptyRoot 'HardeningKitty.psm1' }
        Set-Content -LiteralPath (Join-Path $emptyRoot 'HardeningKitty.psm1') -Value 'function Invoke-HardeningKitty {}'
        $cache = Join-Path $emptyRoot 'upstream\HardeningKitty'
        $null = New-Item -ItemType Directory -Path $cache -Force
        Set-Content -LiteralPath (Join-Path $cache 'HardeningKitty.psm1') -Value 'function Invoke-HardeningKitty {}'

        Get-KaanRepoHubToolPath -Tool 'HardeningKitty' | Should -BeNullOrEmpty
        Get-KaanRepoHubToolPath -Tool 'PersistenceSniper' | Should -BeNullOrEmpty
        Should -Invoke Get-KaanRepoHubPath -Times 0 -Exactly
    }

    It "falls back to the built-in engines instead of loading an unverified module" {
        $emptyRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $emptyRoot
        Set-TestSync $emptyRoot
        function Invoke-KaanPersistenceScan { $true }
        Mock Invoke-KaanPersistenceScan { $true }
        Mock Get-KaanSecurityDashboard { [pscustomobject]@{ Score = 1 } }
        Mock Import-KaanInMemoryModule { $true }
        Mock Import-Module { }

        Invoke-KaanPersistenceSniper | Should -BeTrue
        Invoke-KaanHardeningAudit | Should -BeTrue

        Should -Invoke Invoke-KaanPersistenceScan -Times 1 -Exactly
        Should -Invoke Get-KaanSecurityDashboard -Times 1 -Exactly
        Should -Invoke Import-KaanInMemoryModule -Times 0 -Exactly
        Should -Invoke Import-Module -Times 0 -Exactly
    }

    It "does not stream from GitHub in offline mode when there is no local copy" {
        $emptyRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $emptyRoot
        Set-TestSync $emptyRoot -Offline $true

        Get-KaanRepoHubToolPath -Tool 'PersistenceSniper' | Should -BeNullOrEmpty
    }
}

Describe "Import-KaanInMemoryModule" {
    It "downloads and runs nothing when no SHA-256 is pinned" {
        function Test-KaanUpstreamUrl { param($Url); $null = $Url;  $true }
        Mock New-Object { throw 'a download was attempted' } -ParameterFilter { $TypeName -eq 'System.Net.WebClient' }
        Mock New-Module { throw 'code was run' }

        Import-KaanInMemoryModule -RawUrl 'https://raw.githubusercontent.com/scipag/HardeningKitty/master/HardeningKitty.psm1' -ModuleName 'HardeningKitty' | Should -BeFalse

        Should -Invoke New-Object -Times 0 -Exactly -ParameterFilter { $TypeName -eq 'System.Net.WebClient' }
        Should -Invoke New-Module -Times 0 -Exactly
    }
}

Describe "Import-KaanBundledModule" {
    AfterEach { Remove-Module -Name 'HardeningKitty' -Force -ErrorAction SilentlyContinue }

    It "loads the real HardeningKitty module from the archive without extracting it" {
        Import-KaanBundledModule -ArchivePath $script:hardeningZip -EntryPath 'HardeningKitty-master/HardeningKitty.psm1' -ModuleName 'HardeningKitty' | Should -BeTrue

        Get-Command -Name Invoke-HardeningKitty -Module HardeningKitty -ErrorAction SilentlyContinue | Should -Not -BeNullOrEmpty
    }

    It "reports a missing entry instead of loading an empty module" {
        Import-KaanBundledModule -ArchivePath $script:hardeningZip -EntryPath 'HardeningKitty-master/absent.psm1' -ModuleName 'HardeningKitty' | Should -BeFalse
    }
}

Describe "Invoke-KaanHardeningAudit finding list" {
    BeforeEach {
        Set-TestSync $script:repoRoot
        Mock Get-KaanRepoHubPath { $null }
        Mock Get-KaanSecurityDashboard { [pscustomobject]@{ Score = 0 } }
        $script:reportPath = Join-Path $TestDrive ([guid]::NewGuid().ToString('N') + '.csv')
        Set-Variable -Name 'KaanHkList' -Scope Global -Value ($null)
        Set-Variable -Name 'KaanHkListHeader' -Scope Global -Value ($null)
        Mock Import-KaanBundledModule {
            function global:Invoke-HardeningKitty {
                param($Mode, $FileFindingList, [switch]$Report, $ReportFile, [switch]$SkipMachineInformation); $null = $Mode, $Report, $SkipMachineInformation;
                Set-Variable -Name 'KaanHkList' -Scope Global -Value ($FileFindingList)
                Set-Variable -Name 'KaanHkListHeader' -Scope Global -Value (Get-Content -LiteralPath $FileFindingList -TotalCount 1)
                Set-Content -LiteralPath $ReportFile -Value 'ID,Severity'
            }
            $true
        }
    }

    AfterEach {
        Remove-Item -Path function:global:Invoke-HardeningKitty -ErrorAction SilentlyContinue
        Remove-Variable -Name KaanHkList, KaanHkListHeader -Scope Global -ErrorAction SilentlyContinue
    }

    It "audits <Baseline> with the list from the same archive, in a fresh file it removes" -ForEach @(
        @{ Baseline = '0x6d69636b' }
        @{ Baseline = 'CIS' }
        @{ Baseline = 'BSI' }
    ) {
        Invoke-KaanHardeningAudit -Baseline $Baseline -ReportPath $script:reportPath | Should -BeTrue

        Should -Invoke Get-KaanSecurityDashboard -Times 0 -Exactly
        (Get-Variable -Name 'KaanHkList' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty
        [IO.Path]::GetFileName((Get-Variable -Name 'KaanHkList' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)) | Should -Not -Be "hk_finding_$Baseline.csv"
        (Get-Variable -Name 'KaanHkListHeader' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | Should -Match 'ID'
        Test-Path -LiteralPath (Get-Variable -Name 'KaanHkList' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) | Should -BeFalse
    }
}
