#===========================================================================
# Tests - undoing the network tweak keeps the RSS backup until RSS is restored
#===========================================================================
# The registry bundles and Set-NetAdapterRss are stubbed; the backup lives in TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Optimize-KaanNetworkLatency.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Restore-KaanPolicyBundle { param($BundleName, $Values, $Component, [switch]$DryRun); $null = $BundleName, $Values, $Component, $DryRun;  $true }
    function Restore-KaanMmcssTuning { param([switch]$DryRun); $null = $DryRun;  $true }
    function Get-KaanBackupRoot { $script:backupRoot }
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    if (-not (Get-Command -Name Set-NetAdapterRss -ErrorAction SilentlyContinue)) {
        function Set-NetAdapterRss { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $Enabled, [switch]$NoRestart, $BaseProcessorNumber) $null = $Name, $Enabled, $NoRestart, $BaseProcessorNumber  }
    }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Optimize-KaanNetworkLatency -Undo, RSS" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        $script:backupRoot = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path $script:backupRoot
        $script:rssFile = Join-Path $script:backupRoot 'NetworkRss_20260101_000000.json'
        '[{ "Name": "Ethernet", "Enabled": true, "BaseProcessorNumber": 0 }]' | Set-Content -LiteralPath $script:rssFile -Encoding UTF8
        Mock Write-KaanUiLog { }
        Mock Restore-KaanPolicyBundle { $true }
    }

    It "retires the backup once every adapter is restored" {
        Mock Set-NetAdapterRss { }

        Optimize-KaanNetworkLatency -Undo | Should -BeTrue

        Test-Path -LiteralPath $script:rssFile | Should -BeFalse
        Should -Invoke Set-NetAdapterRss -Times 1 -Exactly -ParameterFilter { $Name -eq 'Ethernet' -and $Enabled -eq $true -and $BaseProcessorNumber -eq 0 }
    }

    It "restores each adapter of a backup that holds two" {
        '[{ "Name": "Ethernet", "Enabled": true, "BaseProcessorNumber": 0 }, { "Name": "Wi-Fi", "Enabled": false, "BaseProcessorNumber": 2 }]' | Set-Content -LiteralPath $script:rssFile -Encoding UTF8
        Mock Set-NetAdapterRss { }

        Optimize-KaanNetworkLatency -Undo | Should -BeTrue

        Should -Invoke Set-NetAdapterRss -Times 1 -Exactly -ParameterFilter { $Name -eq 'Ethernet' -and $BaseProcessorNumber -eq 0 }
        Should -Invoke Set-NetAdapterRss -Times 1 -Exactly -ParameterFilter { $Name -eq 'Wi-Fi' -and $Enabled -eq $false -and $null -eq $BaseProcessorNumber }
    }

    It "keeps the backup and reports the failure when an adapter cannot be restored" {
        # As the real cmdlet reports it: a non-terminating error
        Mock Set-NetAdapterRss { Write-Error "No MSFT_NetAdapterRssSettingData objects found with property 'Name' equal to 'Ethernet'." }

        Optimize-KaanNetworkLatency -Undo | Should -BeFalse

        Test-Path -LiteralPath $script:rssFile | Should -BeTrue
        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Level -eq 'SUCCESS' -and $Message -like 'RSS*' }
    }
}
