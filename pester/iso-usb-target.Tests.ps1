#===========================================================================
# Tests - the USB writer erases only the disk the user confirmed
#===========================================================================
# diskpart and the Storage cmdlets are replaced: a missing stub here would erase a real disk.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilISOUSB.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    function Write-WinUtilISOLog { param([Parameter(Position = 0)]$Message, $Level) $null = $Message, $Level  }
    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Name, [string]$Description, [hashtable]$Parameters, [scriptblock]$ScriptBlock) $null = $Name, $Description, $Parameters, $ScriptBlock  }
    function Step-WinUtilJob { param([string]$Status, [int]$Percent, [string]$State) $null = $Status, $Percent, $State  }
    function Invoke-WPFUIThread { param([scriptblock]$ScriptBlock, [hashtable]$Parameters, [switch]$Async) $null = $ScriptBlock, $Parameters, $Async  }
    # Found before diskpart.exe on PATH
    function diskpart { $script:diskpartRuns++ }

    function script:New-TestDisk {
        param([int]$Number = 3, [string]$Serial = 'STICK-1', [uint64]$Size = 16GB, [string]$Name = 'SanDisk Ultra', [string]$Bus = 'USB', [bool]$IsSystem = $false, [bool]$IsBoot = $false)
        [pscustomobject]@{ Number = $Number; UniqueId = "UID-$Serial"; SerialNumber = $Serial; Size = $Size; FriendlyName = $Name; BusType = $Bus; IsSystem = $IsSystem; IsBoot = $IsBoot; PartitionStyle = 'MBR' }
    }
}

Describe "Test-WinUtilISOUSBTarget" {
    BeforeEach { $script:expected = New-TestDisk }

    It "accepts the disk that is still the one listed" {
        Mock Get-Disk { New-TestDisk }
        Test-WinUtilISOUSBTarget -Expected $script:expected | Should -BeNullOrEmpty
    }

    It "refuses another disk that took the same number" {
        Mock Get-Disk { New-TestDisk -Serial 'BACKUP-HDD' -Size 2TB -Name 'WD Elements' }
        Test-WinUtilISOUSBTarget -Expected $script:expected | Should -Match 'degismis'
    }

    It "refuses a disk that now holds the system or boot partition" {
        Mock Get-Disk { New-TestDisk -IsBoot $true }
        Test-WinUtilISOUSBTarget -Expected $script:expected | Should -Match 'onyukleme'
    }

    It "refuses a disk that is gone" {
        Mock Get-Disk { }
        Test-WinUtilISOUSBTarget -Expected $script:expected | Should -Match 'bagli degil'
    }
}

Describe "USB drive list and write" {
    BeforeEach {
        $script:diskpartRuns = 0
        $script:capturedJob = $null
        $contents = Join-Path $TestDrive 'contents'
        $null = New-Item -ItemType Directory -Path $contents -Force
        $script:sync = [Hashtable]::Synchronized(@{
            DryRun                       = $false
            Win11ISOContentsDir          = $contents
            Win11ISOUSBDisks             = @(New-TestDisk)
            WPFWin11ISOUSBDriveComboBox  = [pscustomobject]@{ Items = [System.Collections.ArrayList]::new(); SelectedIndex = 0; SelectedItem = 'Disk 3: SanDisk Ultra' }
        })
        Mock Show-WinUtilMessage { 'Yes' }
        Mock Start-WinUtilJob { $script:capturedJob = [pscustomobject]@{ Parameters = $Parameters; ScriptBlock = $ScriptBlock } }
    }

    AfterEach { Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue }

    It "does not offer a USB-attached system or boot disk" {
        Mock Get-Disk { (New-TestDisk -Number 1 -Serial 'EXT-SSD' -IsBoot $true), (New-TestDisk -Number 3) }

        Invoke-WinUtilISORefreshUSBDrives

        @($script:sync["Win11ISOUSBDisks"].Number) | Should -Be @(3)
    }

    It "neither asks nor starts the job when the listed disk was swapped" {
        Mock Get-Disk { New-TestDisk -Serial 'BACKUP-HDD' -Size 2TB -Name 'WD Elements' }

        Invoke-WinUtilISOWriteUSB

        Should -Invoke Show-WinUtilMessage -Times 0 -ParameterFilter { $Button -eq 'YesNo' }
        Should -Invoke Start-WinUtilJob -Times 0 -Exactly
    }

    It "stops the job before diskpart when the disk changed after the confirmation" {
        Mock Get-Disk { New-TestDisk }
        Invoke-WinUtilISOWriteUSB
        $script:capturedJob | Should -Not -BeNullOrEmpty

        Mock Get-Disk { New-TestDisk -Serial 'BACKUP-HDD' -Size 2TB -Name 'WD Elements' }
        $jobParameters = $script:capturedJob.Parameters
        { & $script:capturedJob.ScriptBlock @jobParameters } | Should -Throw '*degismis*'

        $script:diskpartRuns | Should -Be 0
    }
}
