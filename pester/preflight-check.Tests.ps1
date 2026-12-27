BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Test-KaanTweakOsCompatibility.ps1")
    . (Join-Path $script:repoRoot "functions\private\Unblock-KaanZoneIdentifier.ps1")
    . (Join-Path $script:repoRoot "functions\public\Test-KaanPreflightCheck.ps1")
    . (Join-Path $script:repoRoot "functions\private\Measure-WinUtilStep.ps1")
    . (Join-Path $script:repoRoot "functions\private\Save-KaanTweakBackup.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFtweaksbutton.ps1")

    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Name, [scriptblock]$ScriptBlock, [hashtable]$Parameters, [string]$Description) $null = $Name, $ScriptBlock, $Parameters, $Description  }
    function Step-WinUtilJob { param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay) $null = $Status, $Percent, $State, $Overlay  }
    function Invoke-WinUtilTweaks { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param($CheckBox, $undo) $null = $CheckBox, $undo  }
    function Set-WinUtilDNS { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($DNSProvider); $null = $DNSProvider;  $true }
    function Test-WinUtilUIAlive { $false }
}

Describe "Test-KaanPreflightCheck & Structured Tweak Reporting" {
    It "returns structured preflight check fields" {
        $res = Test-KaanPreflightCheck -MinFreeSpaceGB 0.1 -BuildNumber 26100

        $res.Passed | Should -BeTrue
        $res.OsInfo.Build | Should -Be 26100
        $res.OsInfo.IsWin11 | Should -BeTrue
        $res.Checks.PSObject.Properties.Name | Should -Contain 'IsAdmin'
        $res.Checks.PSObject.Properties.Name | Should -Contain 'PendingReboot'
        $res.Checks.PSObject.Properties.Name | Should -Contain 'FreeSpaceGB'
        $res.Checks.PSObject.Properties.Name | Should -Contain 'SystemRestoreAvailable'
        $res.Checks.PSObject.Properties.Name | Should -Contain 'PartOfDomain'
        $res.Checks.PSObject.Properties.Name | Should -Contain 'ZoneIdentifierBlockedCount'
    }

    It "emits a Turkish GPO warning when PartOfDomain is true" {
        Mock Get-CimInstance { [pscustomobject]@{ PartOfDomain = $true } } -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' }

        $res = Test-KaanPreflightCheck -MinFreeSpaceGB 0.1 -BuildNumber 26100

        $res.Passed | Should -BeTrue
        $res.Checks.PartOfDomain | Should -BeTrue
        $res.HasWarnings | Should -BeTrue
        ($res.Warnings -join '|') | Should -Match 'Domain|GPO|Grup Ilkesi'
    }

    It "reports ZoneIdentifierBlockedCount in DryRun without unblocking, and unblocks when not DryRun" {
        $zoneDir = Join-Path $TestDrive ("ZoneTest_" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $zoneDir -Force | Out-Null
        $ps1File = Join-Path $zoneDir "sample.ps1"
        Set-Content -LiteralPath $ps1File -Value "Write-Output 'ok'" -Encoding UTF8
        Set-Content -LiteralPath $ps1File -Stream 'Zone.Identifier' -Value "[ZoneTransfer]`r`nZoneId=3"

        $script:sync = [Hashtable]::Synchronized(@{ KaanRoot = $zoneDir; DryRun = $false })
        try {
            $dryRes = Test-KaanPreflightCheck -MinFreeSpaceGB 0.1 -BuildNumber 26100 -DryRun
            $dryRes.Checks.ZoneIdentifierBlockedCount | Should -Be 1
            $dryRes.Checks.ZoneIdentifierUnblockedCount | Should -Be 0
            (Get-Item -LiteralPath $ps1File -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue) | Should -Not -BeNullOrEmpty

            $liveRes = Test-KaanPreflightCheck -MinFreeSpaceGB 0.1 -BuildNumber 26100
            $liveRes.Checks.ZoneIdentifierBlockedCount | Should -Be 1
            $liveRes.Checks.ZoneIdentifierUnblockedCount | Should -Be 1
            (Get-Item -LiteralPath $ps1File -Stream 'Zone.Identifier' -ErrorAction SilentlyContinue) | Should -BeNullOrEmpty
        } finally {
            Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        }
    }

    It "skips UNC paths safely in Unblock-KaanZoneIdentifier" {
        $uncRes = Unblock-KaanZoneIdentifier -Path "\\nonexistent-server\share\KaanUtil"
        $uncRes.IsLocal | Should -BeFalse
        $uncRes.BlockedCount | Should -Be 0
        $uncRes.UnblockedCount | Should -Be 0
    }

    It "records LastTweakRunReport with Applied and Skipped outcomes" {
        $script:capturedJob = $null
        $script:sync = [Hashtable]::Synchronized(@{
            selectedTweaks = @('TweakOk', 'TweakBadBuild')
            configs = @{
                tweaks = [pscustomobject]@{
                    TweakOk = [pscustomobject]@{
                        Risk = 'safe'
                        registry = @()
                    }
                    TweakBadBuild = [pscustomobject]@{
                        MinBuild = 99999
                        Risk = 'safe'
                        registry = @()
                    }
                }
            }
        })

        Mock Start-WinUtilJob {
            $script:capturedJob = [pscustomobject]@{
                ScriptBlock = $ScriptBlock
                Parameters  = $Parameters
            }
        }
        Mock Invoke-WinUtilTweaks { }
        Mock Save-KaanTweakBackup { [pscustomobject]@{ Success = $true } }
        Mock Write-WinUtilLog { }

        Invoke-WPFtweaksbutton
        $script:capturedJob | Should -Not -BeNullOrEmpty

        $jobParams = $script:capturedJob.Parameters
        & $script:capturedJob.ScriptBlock @jobParams

        $script:sync['LastTweakRunReport'] | Should -Not -BeNullOrEmpty
        ($script:sync['LastTweakRunReport'] | Where-Object Key -eq 'TweakOk').Status | Should -Be 'Applied'
        ($script:sync['LastTweakRunReport'] | Where-Object Key -eq 'TweakBadBuild').Status | Should -Be 'Skipped'
        Should -Invoke Invoke-WinUtilTweaks -Times 1 -Exactly

        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        Remove-Variable -Name capturedJob -Scope Script -ErrorAction SilentlyContinue
    }
}
