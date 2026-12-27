#===========================================================================
# Tests - Windows Update reset (Invoke-WPFFixesUpdate) and its button
#===========================================================================
# Every command that changes the machine is mocked: services, registry, files, processes, BITS,
# the update COM object and reg.exe. HKCU\Software\Policies is writable without elevation, so a
# missing mock here would delete real policy values.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFFixesUpdate.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFButton.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")

    function Step-WinUtilJob { param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide  }
    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Write-WinUtilErrorRecord { param($ErrorRecord, $Component, $Context) $null = $ErrorRecord, $Component, $Context  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon  }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string]$Name, [scriptblock]$ScriptBlock, [hashtable]$Parameters) $null = $Name, $ScriptBlock, $Parameters  }
    function Invoke-WPFSystemRepair { }
    function Get-KaanBackupRoot { 'C:\KaanTestBackups' }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Path, $Component, $DryRun;  $true }
    # Found before reg.exe on PATH; records the export and answers with the exit code the test sets
    function reg.exe {
        $script:calls.Add("reg export $($args[1])")
        $global:LASTEXITCODE = $script:regExitCode
    }
}

Describe "Invoke-WPFFixesUpdate" {
    BeforeEach {
        $script:calls = [System.Collections.Generic.List[string]]::new()
        $script:regExitCode = 0
        Mock Write-Progress { }
        Mock Write-Host { }
        Mock Start-Sleep { }
        Mock Stop-Service { }
        Mock Start-Service { }
        Mock Set-Service { }
        Mock Get-Service { }
        Mock Rename-Item { }
        Mock Set-ItemProperty { }
        Mock Remove-ItemProperty { }
        Mock Set-Location { }
        Mock Get-Location { 'C:\' }
        Mock Test-Path { $true }
        Mock Remove-Item { $script:calls.Add("Remove-Item $Path$LiteralPath") }
        Mock Start-Process { $script:calls.Add("Start-Process $FilePath $(@($ArgumentList) -join ' ')") }
        Mock Get-BitsTransfer { }
        Mock Remove-BitsTransfer { }
        Mock New-Object { [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name DetectNow -Value { } -PassThru } -ParameterFilter { $ComObject }
    }

    It "leaves the Policies hives, the local GPO and the security policy alone in the normal repair" {
        Invoke-WPFFixesUpdate

        @($script:calls | Where-Object { $_ -match 'Policies|WindowsSelfHost|secedit|GroupPolicy|gpupdate|reg export' }) | Should -BeNullOrEmpty
        Should -Invoke Remove-ItemProperty -ParameterFilter { $Name -eq 'ExcludeWUDriversInQualityUpdate' }
    }

    It "waits for the three network resets" {
        Invoke-WPFFixesUpdate

        Should -Invoke Start-Process -Times 3 -Exactly -ParameterFilter { $FilePath -eq 'netsh' -and $Wait }
    }

    It "exports every policy hive before the aggressive repair deletes it" {
        Invoke-WPFFixesUpdate -Aggressive $true

        $exports = @($script:calls | Where-Object { $_ -like 'reg export *' })
        $exports.Count | Should -Be 11
        $firstDelete = $script:calls.FindIndex([Predicate[string]] { param($c) $c -like 'Remove-Item Registry::*' })
        $firstDelete | Should -BeGreaterThan $script:calls.IndexOf($exports[-1])
        @($script:calls | Where-Object { $_ -like 'Start-Process secedit *' }).Count | Should -Be 1
    }

    It "deletes none of them when an export fails" {
        $script:regExitCode = 1

        Invoke-WPFFixesUpdate -Aggressive $true

        @($script:calls | Where-Object { $_ -match 'Registry::|secedit|GroupPolicy|gpupdate' }) | Should -BeNullOrEmpty
    }
}

Describe "Windows Update reset button" {
    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            ActiveJob = $null
            DryRun    = $false
            configs   = @{
                feature = @{
                    WPFFixesUpdate = [pscustomobject]@{ Content = "Windows Update Bilesenlerini Sifirla"; function = "Invoke-WPFFixesUpdate" }
                }
            }
        })
        Mock Start-WinUtilJob { }
        Mock Write-WinUtilLog { }
        Mock Confirm-WPFFixesUpdate { $true }
    }

    AfterEach { Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue }

    It "asks first and starts nothing when the answer is no" {
        Mock Confirm-WPFFixesUpdate { $false }

        Invoke-WPFButton -Button "WPFFixesUpdate"

        Should -Invoke Confirm-WPFFixesUpdate -Times 1 -Exactly
        Should -Invoke Start-WinUtilJob -Times 0 -Exactly
    }

    It "starts the reset after a yes" {
        Invoke-WPFButton -Button "WPFFixesUpdate"

        Should -Invoke Start-WinUtilJob -Times 1 -Exactly
    }

    It "does not ask in DryRun, where the job only logs" {
        $script:sync.DryRun = $true

        Invoke-WPFButton -Button "WPFFixesUpdate"

        Should -Invoke Confirm-WPFFixesUpdate -Times 0 -Exactly
        Should -Invoke Start-WinUtilJob -Times 1 -Exactly
    }
}
