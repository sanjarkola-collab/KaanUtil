#Requires -Version 5.1
# Tests - TUI menus never throw on a numeric-looking choice that does not fit [int]

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

Describe "TUI numeric choice validation" {
    It "does not let '^\d+$' guard an [int] cast in any console menu" {
        # \d also matches non-ASCII digits, and it puts no limit on length; both pass the guard and then throw in [int]
        $offenders = foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "functions\public") -Filter "Show-Kaan*.ps1") {
            $source = [IO.File]::ReadAllText($file.FullName)
            if ($source.Contains('^\d+$')) { $file.Name }
        }
        $offenders | Should -BeNullOrEmpty
    }

    It "accepts only what [int] can convert: '<Value>' -> <Accepted>" -TestCases @(
        @{ Value = '1'; Accepted = $true },
        @{ Value = '999999999'; Accepted = $true },
        @{ Value = '9999999999'; Accepted = $false },
        @{ Value = [string][char]0x0663; Accepted = $false },
        @{ Value = '-1'; Accepted = $false }
    ) {
        ($Value -match '^[0-9]{1,9}$') | Should -Be $Accepted
        if ($Accepted) { { [int]$Value } | Should -Not -Throw }
    }
}

Describe "Show-KaanCliToolsMenu numeric input" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanCliToolsMenu.ps1")
        function Show-KaanBanner { param($SubTitle) $null = $SubTitle  }
        function Get-KaanCliToolIds { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param() @('Tool.One', 'Tool.Two') }
        function Install-KaanApplication { param($PackageId, $Name, [switch]$DryRun) $null = $PackageId, $Name, $DryRun  }
        function Install-KaanCliTools { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([switch]$DryRun) $null = $DryRun  }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $true; configs = @{} }))
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Mock Write-Host { }
        Mock Install-KaanApplication { }
    }

    It "ignores '<Answer>' without throwing and installs nothing" -TestCases @(
        @{ Answer = '99999999999' },
        @{ Answer = [string][char]0x0663 },
        @{ Answer = '1, 99999999999' }
    ) {
        $script:answers = [System.Collections.Generic.Queue[string]]::new([string[]]@($Answer, '', '0'))
        Mock Read-Host { $script:answers.Dequeue() }

        { Show-KaanCliToolsMenu } | Should -Not -Throw
        $expected = if ($Answer -like '1,*') { 1 } else { 0 }
        Should -Invoke Install-KaanApplication -Times $expected -Exactly
    }

    It "still installs the tool a valid number picks" {
        $script:answers = [System.Collections.Generic.Queue[string]]::new([string[]]@('2', '', '0'))
        Mock Read-Host { $script:answers.Dequeue() }

        Show-KaanCliToolsMenu
        Should -Invoke Install-KaanApplication -Times 1 -Exactly -ParameterFilter { $PackageId -eq 'Tool.Two' }
    }
}

Describe "Show-KaanAppxMenu numeric input" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanAppxMenu.ps1")
        function Show-KaanBanner { param($SubTitle) $null = $SubTitle  }
        function Get-KaanInstalledAppxPackages {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param()
            @([pscustomobject]@{ DisplayName = 'Cortana'; PackageFamilyName = 'Microsoft.549981C3F5F10_8wekyb3d8bbwe'; PackageName = 'Microsoft.549981C3F5F10' })
        }
        function Invoke-KaanAppxCleanup { param([string[]]$PackageIds, [switch]$AllBloatware, [switch]$DryRun) $null = $PackageIds, $AllBloatware, $DryRun  }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun = $true
            configs = @{
                appx = [pscustomobject]@{
                    WPFAppxCortana = [pscustomobject]@{
                        Content = 'Cortana'
                        PackageId = 'Microsoft.549981C3F5F10'
                        Category = 'Utilities'
                    }
                }
            }
        }))
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Mock Write-Host { }
        Mock Invoke-KaanAppxCleanup { }
    }

    It "removes the bloatware package when a single number is picked in Windows PowerShell 5.1" {
        $script:answers = [System.Collections.Generic.Queue[string]]::new([string[]]@('1', '', '0'))
        Mock Read-Host { $script:answers.Dequeue() }

        Show-KaanAppxMenu
        Should -Invoke Invoke-KaanAppxCleanup -Times 1 -Exactly -ParameterFilter { $PackageIds -contains 'Microsoft.549981C3F5F10' }
    }
}

Describe "Show-KaanAppsMenu numeric input" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanAppsMenu.ps1")
        function Show-KaanBanner { param($SubTitle) $null = $SubTitle  }
        function Install-KaanApplication { param($PackageId, $Name, [switch]$DryRun) $null = $PackageId, $Name, $DryRun  }
        function Uninstall-KaanWingetAutoUpdate { param([switch]$DryRun) $null = $DryRun  }
        function Install-KaanRuntimes { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([switch]$DryRun) $null = $DryRun  }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            DryRun = $true
            configs = @{
                applications = [pscustomobject]@{
                    WPFInstallGit = [pscustomobject]@{
                        content = 'Git'
                        winget = 'Git.Git'
                        category = 'Development'
                    }
                }
            }
        }))
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Mock Write-Host { }
        Mock Install-KaanApplication { }
    }

    It "installs the application when a single number is picked in Windows PowerShell 5.1" {
        $script:answers = [System.Collections.Generic.Queue[string]]::new([string[]]@('1', 'E', '', '0'))
        Mock Read-Host { $script:answers.Dequeue() }

        Show-KaanAppsMenu
        Should -Invoke Install-KaanApplication -Times 1 -Exactly -ParameterFilter { $PackageId -eq 'Git.Git' }
    }
}

Describe "Enable-KaanMsiMode and Disable-KaanMsiMode single-device handling" {
    BeforeAll {
        function Get-KaanMsiDeviceList { param([switch]$ShowAll) $null = $ShowAll  }
        . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
        . (Join-Path $script:repoRoot "functions\public\Enable-KaanMsiMode.ps1")
        . (Join-Path $script:repoRoot "functions\public\Disable-KaanMsiMode.ps1")
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $true; winutildir = $TestDrive }))
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    It "Enable-KaanMsiMode returns true when a single targeted device succeeds" {
        Mock Get-KaanMsiDeviceList {
            @([pscustomobject]@{
                DeviceID = 'PCI\VEN_10DE&DEV_1234'
                Name = 'NVIDIA GPU'
                Category = 'GPU'
                MsiRegPath = 'HKLM:\dummy'
                AffinityRegPath = 'HKLM:\dummy\affinity'
            })
        }

        $result = Enable-KaanMsiMode -Categories @('GPU') -DryRun
        $result | Should -BeTrue
    }

    It "Disable-KaanMsiMode returns true when a single targeted device succeeds" {
        Mock Get-KaanMsiDeviceList {
            @([pscustomobject]@{
                DeviceID = 'PCI\VEN_10DE&DEV_1234'
                Name = 'NVIDIA GPU'
                Category = 'GPU'
                MsiRegPath = 'HKLM:\dummy'
                AffinityRegPath = 'HKLM:\dummy\affinity'
            })
        }

        $result = Disable-KaanMsiMode -Categories @('GPU') -DryRun
        $result | Should -BeTrue
    }
}
