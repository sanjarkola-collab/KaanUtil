#===========================================================================
# Tests - actions that need the internet say so when KaanUtil is offline (O3, O4)
#===========================================================================
# Offline, winget and Chocolatey started anyway, waited for minutes and then showed only an error
# code; the ISP detection ran a 30-hop trace into nothing.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Test-WinUtilOfflineBlocked.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFInstall.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanIspProfile.ps1")
    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon); $null = $Message, $Title, $Button, $Icon;  'OK' }
    function Test-WinUtilUIAlive { $true }
    function Test-KaanInternetConnection { param($TimeoutMilliseconds); $null = $TimeoutMilliseconds;  $false }
    function Test-KaanDryRunBlocked { param($Action, $Detail); $null = $Action, $Detail;  $false }
    function Get-WinUtilPackageLogSummary { param($Packages, $Preference); $null = $Packages, $Preference;  @() }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $Description, [switch]$DisableAppList, $Parameters, $ScriptBlock) $null = $Name, $Description, $DisableAppList, $Parameters, $ScriptBlock  }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Test-WinUtilOfflineBlocked" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Offline = $false; OfflineSource = $null }))
        Mock Show-WinUtilMessage { 'OK' }
        Mock Test-KaanInternetConnection { $false }
    }

    It "lets everything through online, without probing" {
        Test-WinUtilOfflineBlocked -Action 'Kurulum' | Should -BeFalse
        Should -Invoke Test-KaanInternetConnection -Times 0 -Exactly
        Should -Invoke Show-WinUtilMessage -Times 0 -Exactly
    }

    It "refuses under -Offline and tells the user the internet is needed" {
        $sync.Offline = $true
        $sync.OfflineSource = 'Parameter'

        Test-WinUtilOfflineBlocked -Action 'Uygulama kurulumu' | Should -BeTrue

        Should -Invoke Test-KaanInternetConnection -Times 0 -Exactly
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Message -like 'Uygulama kurulumu icin internet gerekli*-Offline*' }
    }

    It "looks again when the startup probe found no internet, and goes ahead once it is back" {
        $sync.Offline = $true
        $sync.OfflineSource = 'Probe'
        Mock Test-KaanInternetConnection { $true }

        Test-WinUtilOfflineBlocked -Action 'Kurulum' | Should -BeFalse

        $sync.Offline | Should -BeFalse
        Should -Invoke Show-WinUtilMessage -Times 0 -Exactly
    }

    It "still refuses when the probe finds no internet again" {
        $sync.Offline = $true
        $sync.OfflineSource = 'Probe'

        Test-WinUtilOfflineBlocked -Action 'Kurulum' | Should -BeTrue
        $sync.Offline | Should -BeTrue
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Message -like '*Internet baglantisi bulunamadi*' }
    }

    It "looks again at most every 30 seconds" {
        $sync.Offline = $true
        $sync.OfflineSource = 'Probe'

        Test-WinUtilOfflineBlocked -Action 'Kurulum' -Quiet | Should -BeTrue
        Test-WinUtilOfflineBlocked -Action 'Kurulum' -Quiet | Should -BeTrue
        Should -Invoke Test-KaanInternetConnection -Times 1 -Exactly

        $sync.OfflineProbeAt = [datetime]::Now.AddSeconds(-31)
        Test-WinUtilOfflineBlocked -Action 'Kurulum' -Quiet | Should -BeTrue
        Should -Invoke Test-KaanInternetConnection -Times 2 -Exactly
    }

    It "only logs with -Quiet" {
        $sync.Offline = $true
        $sync.OfflineSource = 'Parameter'

        Test-WinUtilOfflineBlocked -Action 'Kurulum' -Quiet | Should -BeTrue
        Should -Invoke Show-WinUtilMessage -Times 0 -Exactly
    }
}

Describe "Install and upgrade offline" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Offline = $true; OfflineSource = 'Parameter'; preferences = @{ packagemanager = 'Winget' } }))
        Mock Start-WinUtilJob { }
        Mock Show-WinUtilMessage { 'OK' }
    }

    It "Invoke-WPFInstall starts no package job and shows why" {
        Invoke-WPFInstall -PackagesToInstall @([pscustomobject]@{ Name = 'Firefox'; winget = 'Mozilla.Firefox' })

        Should -Invoke Start-WinUtilJob -Times 0 -Exactly
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter { $Title -eq 'KaanUtil - Internet gerekli' }
    }

    It "Invoke-WPFInstall still runs online" {
        $sync.Offline = $false

        Invoke-WPFInstall -PackagesToInstall @([pscustomobject]@{ Name = 'Firefox'; winget = 'Mozilla.Firefox' })

        Should -Invoke Start-WinUtilJob -Times 1 -Exactly
    }

    It "the upgrade button is refused on the interface thread before its job starts" {
        $button = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1") -Raw
        $check = $button.IndexOf('if ($Button -eq "WPFInstallUpgrade" -and -not ($sync.DryRun -eq $true) -and (Test-WinUtilOfflineBlocked -Action "Paket guncelleme"))')
        $check | Should -BeGreaterThan 0
        $check | Should -BeLessThan $button.IndexOf('Start-WinUtilJob -Name (Get-WinUtilButtonLabel -Button $Button)')
    }

    It "opens on the Tweaks tab when the startup probe found no internet" {
        $ui = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1") -Raw -Encoding UTF8
        $ui | Should -Match '(?s)if \(\$sync\.StartTab -eq "WPFTab2BT"\) \{.{0,400}Invoke-WPFTab "WPFTab2BT" -Yield'
    }
}

Describe "Get-KaanIspProfile offline (O4)" {
    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Offline = $true }))
        Mock Test-NetConnection { [pscustomobject]@{ TraceRoute = @() } }
        Mock Invoke-RestMethod { throw 'no network' }
    }

    It "returns the default profile without tracing or asking a web service" {
        $result = Get-KaanIspProfile

        $result.Profile | Should -Be 'TurkiyeGenel'
        $result.Method | Should -Be 'cevrimdisi'
        Should -Invoke Test-NetConnection -Times 0 -Exactly
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly
    }

    It "detects the ISP once the internet the startup probe missed is back" {
        $sync.OfflineSource = 'Probe'
        Mock Test-KaanInternetConnection { $true }

        $result = Get-KaanIspProfile

        $result.Method | Should -Not -Be 'cevrimdisi'
        $sync.Offline | Should -BeFalse
        Should -Invoke Test-NetConnection -Times 1 -Exactly
    }

    It "online, traces only the hops it reads" {
        $sync.Offline = $false

        $null = Get-KaanIspProfile -MaxHops 4

        Should -Invoke Test-NetConnection -Times 1 -Exactly -ParameterFilter { $TraceRoute -and $Hops -eq 4 }
    }
}
