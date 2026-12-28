#===========================================================================
# Tests - System repair exit codes
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFSystemRepair.ps1")

    function Step-WinUtilJob {
        param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay, [switch]$Hide)
        $null = $Status, $Percent, $State, $Overlay, $Hide
    }
    function Write-WinUtilLog {
        param($Message, $Level, $Component)
        $null = $Message, $Level, $Component
    }
    function Show-WinUtilMessage {
        param($Message, $Title, $Button, $Icon)
        $null = $Message, $Title, $Button, $Icon
    }
}

Describe "Invoke-WPFSystemRepair chkdsk exit codes" {
    BeforeEach {
        Mock Write-WinUtilLog { }
        Mock Write-Warning { }
        Mock Step-WinUtilJob { }
        Mock Show-WinUtilMessage { }
    }

    It "runs CHKDSK, DISM, then SFC in order when each succeeds" {
        $script:repairOrder = [System.Collections.Generic.List[string]]::new()
        Mock Start-Process {
            $script:repairOrder.Add(($ArgumentList -join ' '))
            [pscustomobject]@{ ExitCode = 0 }
        }

        { Invoke-WPFSystemRepair } | Should -Not -Throw
        Should -Invoke -CommandName Start-Process -Times 3 -Exactly
        $script:repairOrder[0] | Should -Be '/c chkdsk /scan /perf'
        $script:repairOrder[1] | Should -Be '/c dism /online /cleanup-image /restorehealth'
        $script:repairOrder[2] | Should -Be '/c sfc /scannow'
    }

    It "treats chkdsk exit code 1 as success and says what it means" {
        Mock Start-Process {
            [pscustomobject]@{ ExitCode = $(if (($ArgumentList -join " ") -match "chkdsk") { 1 } else { 0 }) }
        }

        { Invoke-WPFSystemRepair } | Should -Not -Throw
        Should -Invoke -CommandName Write-Warning -ParameterFilter {
            $Message -like "*errors were found and fixed*"
        }
    }

    It "treats chkdsk exit code 2 as success and says what it means" {
        Mock Start-Process {
            [pscustomobject]@{ ExitCode = $(if (($ArgumentList -join " ") -match "chkdsk") { 2 } else { 0 }) }
        }

        { Invoke-WPFSystemRepair } | Should -Not -Throw
        Should -Invoke -CommandName Write-Warning -ParameterFilter {
            $Message -like "*cleanup was performed*"
        }
    }

    It "fails on chkdsk exit code 3, which an online scan cannot repair" {
        Mock Start-Process {
            [pscustomobject]@{ ExitCode = $(if (($ArgumentList -join " ") -match "chkdsk") { 3 } else { 0 }) }
        }

        { Invoke-WPFSystemRepair } | Should -Throw "*Checking the disk for errors failed with exit code 3*"
    }

    It "does not run the later steps once chkdsk has failed" {
        Mock Start-Process {
            [pscustomobject]@{ ExitCode = $(if (($ArgumentList -join " ") -match "chkdsk") { 3 } else { 0 }) }
        }

        { Invoke-WPFSystemRepair } | Should -Throw
        Should -Invoke -CommandName Start-Process -Times 1 -Exactly
    }
}

Describe "Invoke-WPFSystemRepair per step codes" {
    BeforeEach {
        Mock Write-WinUtilLog { }
        Mock Write-Warning { }
        Mock Step-WinUtilJob { }
        Mock Show-WinUtilMessage { }
    }

    It "accepts 3010 from DISM as a repaired image awaiting a restart" {
        Mock Start-Process {
            [pscustomobject]@{ ExitCode = $(if (($ArgumentList -join " ") -match "dism") { 3010 } else { 0 }) }
        }

        { Invoke-WPFSystemRepair } | Should -Not -Throw
        Should -Invoke -CommandName Start-Process -Times 2 -Exactly
        Should -Invoke -CommandName Write-Warning -ParameterFilter {
            $Message -like "*a restart is needed*"
        }
        Should -Invoke -CommandName Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter {
            $Title -eq "Yeniden Başlatma Gerekli"
        }
    }

    It "does not run SFC when DISM fails" {
        Mock Start-Process {
            [pscustomobject]@{ ExitCode = $(if (($ArgumentList -join " ") -match "dism") { 87 } else { 0 }) }
        }

        { Invoke-WPFSystemRepair } | Should -Throw "*Repairing the Windows image failed with exit code 87*"
        Should -Invoke -CommandName Start-Process -Times 2 -Exactly
    }

    It "fails on 3010 from chkdsk, where it does not mean a pending restart" {
        Mock Start-Process {
            [pscustomobject]@{ ExitCode = $(if (($ArgumentList -join " ") -match "chkdsk") { 3010 } else { 0 }) }
        }

        { Invoke-WPFSystemRepair } | Should -Throw "*exit code 3010*"
    }

    It "fails on any non-zero from sfc, which has no success codes of its own" {
        Mock Start-Process {
            [pscustomobject]@{ ExitCode = $(if (($ArgumentList -join " ") -match "sfc") { 1 } else { 0 }) }
        }

        { Invoke-WPFSystemRepair } | Should -Throw "*Scanning protected system files failed with exit code 1*"
    }
}
