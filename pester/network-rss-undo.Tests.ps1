#===========================================================================
# Tests - undoing the network tweak keeps the RSS backup until RSS is restored
#===========================================================================
# The registry bundles and Set-NetAdapterRss are stubbed; the backup lives in TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Optimize-KaanNetworkLatency.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Restore-KaanPolicyBundle { param($BundleName, $Values, $Component, [switch]$DryRun) $true }
    function Restore-KaanMmcssTuning { param([switch]$DryRun) $true }
    function Get-KaanBackupRoot { $script:backupRoot }
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path) $true }
    if (-not (Get-Command -Name Set-NetAdapterRss -ErrorAction SilentlyContinue)) {
        function Set-NetAdapterRss { param($Name, $Enabled, [switch]$NoRestart, $BaseProcessorNumber) }
    }
    $script:previousSync = $global:sync
}

AfterAll { $global:sync = $script:previousSync }

Describe "Optimize-KaanNetworkLatency -Undo, RSS" {
    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false })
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
        Should -Invoke Set-NetAdapterRss -Times 1 -Exactly -ParameterFilter { $Name -eq 'Wi-Fi' -and $BaseProcessorNumber -eq 2 }
    }

    It "keeps the backup and reports the failure when an adapter cannot be restored" {
        # As the real cmdlet reports it: a non-terminating error
        Mock Set-NetAdapterRss { Write-Error "No MSFT_NetAdapterRssSettingData objects found with property 'Name' equal to 'Ethernet'." }

        Optimize-KaanNetworkLatency -Undo | Should -BeFalse

        Test-Path -LiteralPath $script:rssFile | Should -BeTrue
        Should -Invoke Write-KaanUiLog -Times 0 -Exactly -ParameterFilter { $Level -eq 'SUCCESS' -and $Message -like 'RSS*' }
    }
}
