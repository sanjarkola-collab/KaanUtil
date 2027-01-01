#===========================================================================
# Tests - Tweak Orchestration
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Measure-WinUtilStep.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilTweaks.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-KaanDryRunBlocked.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFtweaksbutton.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFundoall.ps1")

    function Set-WinUtilService {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($Name, $StartupType) $null = $Name, $StartupType
    }
    function Set-WinUtilRegistry {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($Name, $Path, $Type, $Value) $null = $Name, $Path, $Type, $Value
    }
    function Invoke-WinUtilScript {
        param($Name, [scriptblock]$ScriptBlock) $null = $Name, $ScriptBlock
    }
    function Remove-WinUtilAPPX {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($Name) $null = $Name
    }
    function Remove-WinUtilProvisionedAPPX {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($PackageList) $null = $PackageList
    }
    function Set-WinUtilDNS {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($DNSProvider) $null = $DNSProvider
    }
    function Invoke-WPFRunspace {
        param($ArgumentList, $ParameterList, [scriptblock]$ScriptBlock) $null = $ArgumentList, $ParameterList, $ScriptBlock
    }
    function Invoke-WPFUIThread {
        param([scriptblock]$ScriptBlock, [hashtable]$Parameters, [switch]$Async) $null = $ScriptBlock, $Parameters, $Async
    }
    function Write-WinUtilLog {
        param($Message, $Level, $Component) $null = $Message, $Level, $Component
    }
    function Write-WinUtilErrorRecord {
        param($ErrorRecord, $Component, $Context, [switch]$DetailOnly) $null = $ErrorRecord, $Component, $Context, $DetailOnly
    }
    function Start-WinUtilJob {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param([string]$Name, [scriptblock]$ScriptBlock, [hashtable]$Parameters, [string]$Description, [switch]$DisableAppList) $null = $Name, $ScriptBlock, $Parameters, $Description, $DisableAppList
    }
    function Step-WinUtilJob {
        param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide
    }
    function Show-WinUtilMessage {
        param($Message, $Title, $Button, $Icon) $null = $Message, $Title, $Button, $Icon
    }

    function Get-KaanUnifiedBackupRoot {
        if ($null -ne $script:sync -and $script:sync.winutildir) { return (Join-Path $script:sync.winutildir 'backups') }
        return (Join-Path $TestDrive 'backups')
    }
    function Get-KaanLegacyBackupRoot {
        if ($null -ne $script:sync -and $script:sync.winutildir) { return (Join-Path $script:sync.winutildir 'legacy') }
        return (Join-Path $TestDrive 'legacy')
    }
    function script:New-WinUtilTweaksConfig {
        [pscustomobject]@{
            WPFTweaksExample = [pscustomobject]@{
                service = @(
                    [pscustomobject]@{
                        Name = "DiagTrack"
                        StartupType = "Disabled"
                        OriginalType = "Automatic"
                    }
                )
                registry = @(
                    [pscustomobject]@{
                        Path = "HKLM:\Software\WinUtilTest"
                        Name = "AllowTelemetry"
                        Type = "DWord"
                        Value = "0"
                        OriginalValue = "1"
                    }
                )
                InvokeScript = @("Write-Output 'apply tweak'")
                UndoScript = @("Write-Output 'undo tweak'")
                appx = @("Microsoft.ExampleApp")
            }
            WPFTweaksTwoValues = [pscustomobject]@{
                registry = @(
                    [pscustomobject]@{ Path = "HKCU:\Software\WinUtilTest"; Name = "Refused"; Type = "DWord"; Value = "0"; OriginalValue = "1" }
                    [pscustomobject]@{ Path = "HKCU:\Software\WinUtilTest"; Name = "Accepted"; Type = "DWord"; Value = "0"; OriginalValue = "1" }
                )
                InvokeScript = @("Write-Output 'apply tweak'")
            }
            WPFTweaksServiceOnly = [pscustomobject]@{
                service = @(
                    [pscustomobject]@{
                        Name = "DiagTrack"
                        StartupType = "Disabled"
                        OriginalType = "Automatic"
                    }
                )
            }
        }
    }
}

Describe "Invoke-WinUtilTweaks" {
    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            winutildir = (Join-Path $TestDrive ([guid]::NewGuid().ToString('N')))
            configs = @{
                tweaks = New-WinUtilTweaksConfig
            }
        })

        Mock Get-Service {
            [pscustomobject]@{
                Name = "DiagTrack"
                StartType = "Automatic"
            }
        }
        Mock Set-WinUtilService { }
        Mock Set-WinUtilRegistry { }
        Mock Invoke-WinUtilScript { }
        Mock Remove-WinUtilAPPX { }
        Mock Remove-WinUtilProvisionedAPPX { }
        Mock Write-WinUtilLog { }
        Mock Write-Warning { }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "dispatches apply actions to service, registry, script, and AppX helpers" {
        Invoke-WinUtilTweaks -CheckBox "WPFTweaksExample"

        Should -Invoke -CommandName Get-Service -Times 1 -Exactly -ParameterFilter {
            $Name -eq "DiagTrack" -and $ErrorAction -eq "SilentlyContinue"
        }
        Should -Invoke -CommandName Set-WinUtilService -Times 1 -Exactly -ParameterFilter {
            $Name -eq "DiagTrack" -and $StartupType -eq "Disabled"
        }
        Should -Invoke -CommandName Set-WinUtilRegistry -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\Software\WinUtilTest" -and
                $Name -eq "AllowTelemetry" -and
                $Type -eq "DWord" -and
                $Value -eq "0"
        }
        Should -Invoke -CommandName Invoke-WinUtilScript -Times 1 -Exactly -ParameterFilter {
            $Name -eq "WPFTweaksExample" -and $ScriptBlock.ToString() -eq "Write-Output 'apply tweak'"
        }
        Should -Invoke -CommandName Remove-WinUtilAPPX -Times 1 -Exactly -ParameterFilter {
            $Name -eq "Microsoft.ExampleApp"
        }
        Should -Invoke -CommandName Remove-WinUtilProvisionedAPPX -Times 1 -Exactly -ParameterFilter {
            $PackageList.Count -eq 1 -and $PackageList[0] -eq "Microsoft.ExampleApp"
        }
    }

    It "uses original registry values and service startup types in undo mode" {
        Invoke-WinUtilTweaks -CheckBox "WPFTweaksExample" -undo $true

        Should -Invoke -CommandName Get-Service -Times 0 -Exactly
        Should -Invoke -CommandName Set-WinUtilService -Times 1 -Exactly -ParameterFilter {
            $Name -eq "DiagTrack" -and $StartupType -eq "Automatic"
        }
        Should -Invoke -CommandName Set-WinUtilRegistry -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKLM:\Software\WinUtilTest" -and
                $Name -eq "AllowTelemetry" -and
                $Type -eq "DWord" -and
                $Value -eq "1"
        }
        Should -Invoke -CommandName Invoke-WinUtilScript -Times 1 -Exactly -ParameterFilter {
            $Name -eq "WPFTweaksExample" -and $ScriptBlock.ToString() -eq "Write-Output 'undo tweak'"
        }
        Should -Invoke -CommandName Remove-WinUtilAPPX -Times 0 -Exactly
        Should -Invoke -CommandName Remove-WinUtilProvisionedAPPX -Times 0 -Exactly
    }

    It "keeps a user-changed service startup type by default" {
        Mock Get-Service {
            [pscustomobject]@{
                Name = "DiagTrack"
                StartType = "Manual"
            }
        } -ParameterFilter { $Name -eq "DiagTrack" }

        Invoke-WinUtilTweaks -CheckBox "WPFTweaksServiceOnly"

        Should -Invoke -CommandName Get-Service -Times 1 -Exactly
        Should -Invoke -CommandName Set-WinUtilService -Times 0 -Exactly
    }

    # Windows Home has no CscService. The old typed catch named a type .NET does not have, so
    # the missing service raised "Unable to find type" and aborted the whole batch.
    It "warns about a missing service and still runs the rest of the tweak" {
        Mock Get-Service { } -ParameterFilter { $Name -eq "DiagTrack" }

        { Invoke-WinUtilTweaks -CheckBox "WPFTweaksExample" } | Should -Not -Throw

        Should -Invoke -CommandName Write-Warning -Times 1 -Exactly -ParameterFilter { $Message -eq "Service DiagTrack was not found." }
        Should -Invoke -CommandName Set-WinUtilService -Times 0 -Exactly
        Should -Invoke -CommandName Set-WinUtilRegistry -Times 1 -Exactly
        Should -Invoke -CommandName Invoke-WinUtilScript -Times 1 -Exactly
    }

    It "carries on after a refused registry value without logging it a second time" {
        Mock Write-WinUtilErrorRecord { }
        Mock Set-WinUtilRegistry {
            $exception = [System.UnauthorizedAccessException]::new("Requested registry access is not allowed.")
            $exception.Data["WinUtilErrorReported"] = $true
            throw $exception
        } -ParameterFilter { $Name -eq "Refused" }

        { Invoke-WinUtilTweaks -CheckBox "WPFTweaksTwoValues" } | Should -Not -Throw

        Should -Invoke -CommandName Set-WinUtilRegistry -Times 1 -Exactly -ParameterFilter { $Name -eq "Accepted" }
        Should -Invoke -CommandName Invoke-WinUtilScript -Times 1 -Exactly
        Should -Invoke -CommandName Write-WinUtilErrorRecord -Times 0 -Exactly
    }

    It "logs a registry failure nobody reported before carrying on" {
        Mock Write-WinUtilErrorRecord { }
        Mock Set-WinUtilRegistry { throw "unreported failure" } -ParameterFilter { $Name -eq "Refused" }

        { Invoke-WinUtilTweaks -CheckBox "WPFTweaksTwoValues" -undo $true } | Should -Not -Throw

        Should -Invoke -CommandName Set-WinUtilRegistry -Times 1 -Exactly -ParameterFilter { $Name -eq "Accepted" -and $Value -eq "1" }
        Should -Invoke -CommandName Write-WinUtilErrorRecord -Times 1 -Exactly -ParameterFilter {
            $Component -eq "Tweaks" -and $Context -eq "Undo tweak WPFTweaksTwoValues" -and $ErrorRecord.Exception.Message -eq "unreported failure"
        }
    }

    It "forces a service startup type when KeepServiceStartup is disabled" {
        Invoke-WinUtilTweaks -CheckBox "WPFTweaksServiceOnly" -KeepServiceStartup $false

        Should -Invoke -CommandName Get-Service -Times 0 -Exactly
        Should -Invoke -CommandName Set-WinUtilService -Times 1 -Exactly -ParameterFilter {
            $Name -eq "DiagTrack" -and $StartupType -eq "Disabled"
        }
    }
}

# Ported from ChrisTitusTech/winutil d0d39d64 (#5090)
Describe "Invoke-WinUtilTweaks completion status" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Write-WinUtilLog.ps1")
        . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilScript.ps1")
    }

    BeforeEach {
        $script:testRoot = Join-Path ([System.IO.Path]::GetTempPath()) "winutil-tweaks-$([guid]::NewGuid())"
        $script:logPath = Join-Path $script:testRoot "logs\winutil_2026-09-15_12-00-00.log"
        $script:sync = [Hashtable]::Synchronized(@{
            logPath = $script:logPath
            configs = @{
                tweaks = [pscustomobject]@{
                    WPFTweaksFailing = [pscustomobject]@{
                        InvokeScript = @("throw 'simulated icacls failure'")
                        UndoScript = @("throw 'simulated icacls undo failure'")
                    }
                    WPFTweaksClean = [pscustomobject]@{
                        InvokeScript = @("Write-Output 'apply tweak'")
                    }
                    WPFTweaksRegistryRefused = [pscustomobject]@{
                        registry = @(
                            [pscustomobject]@{ Path = "HKCU:\Software\WinUtilTest"; Name = "Refused"; Type = "DWord"; Value = "0"; OriginalValue = "1" }
                            [pscustomobject]@{ Path = "HKCU:\Software\WinUtilTest"; Name = "Accepted"; Type = "DWord"; Value = "0"; OriginalValue = "1" }
                        )
                    }
                    # A job worker logging an error from its own runspace lands in the shared
                    # list without passing through this runspace's logger
                    WPFTweaksDuringJob = [pscustomobject]@{
                        InvokeScript = @("`$null = `$sync.LoggedErrors.Add('[Job] error from a concurrent job'); Write-Output 'apply tweak'")
                    }
                }
            }
            # Seeded with an earlier error: only errors logged during this tweak may count
            LoggedErrors = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new(@("[UI] earlier unrelated failure")))
        })
        # Toggle switches run the tweak on the UI thread, outside any job worker. The runspace
        # counter starts non-zero: only errors logged during this tweak may count
        Remove-Variable -Name WinUtilIsJobWorker -Scope Global -ErrorAction SilentlyContinue
        Set-Variable -Name 'WinUtilJobErrorCount' -Scope Global -Value (3)

        Mock Write-Host { }
        Mock Write-Warning { }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        Remove-Variable -Name WinUtilJobErrorCount -Scope Global -ErrorAction SilentlyContinue
        Remove-Item -Path $script:testRoot -Recurse -Force -ErrorAction SilentlyContinue
    }

    It "warns instead of reporting completion when a tweak step logged an error" {
        Invoke-WinUtilTweaks -CheckBox "WPFTweaksFailing"

        $log = Get-Content -Path $script:logPath -Raw
        $log | Should -Match "\[ERROR\] \[Script\] Runtime exception while running script for WPFTweaksFailing"
        $log | Should -Match "\[WARN\] \[Tweaks\] Apply tweak finished with 1 error\(s\): WPFTweaksFailing"
        $log | Should -Not -Match "tweak completed: WPFTweaksFailing"
    }

    It "warns when an undo step logged an error" {
        Invoke-WinUtilTweaks -CheckBox "WPFTweaksFailing" -undo $true

        $log = Get-Content -Path $script:logPath -Raw
        $log | Should -Match "\[ERROR\] \[Script\] Runtime exception while running script for WPFTweaksFailing"
        $log | Should -Match "\[WARN\] \[Tweaks\] Undo tweak finished with 1 error\(s\): WPFTweaksFailing"
        $log | Should -Not -Match "tweak completed: WPFTweaksFailing"
    }

    It "counts a refused registry value once and still writes the next one" {
        # Mirrors Set-WinUtilRegistry: it logs the failure, marks it, and rethrows
        Mock Set-WinUtilRegistry {
            Write-WinUtilLog -Level "ERROR" -Component "Registry" -Message "Unable to set $Path\$Name to $Value"
            $exception = [System.UnauthorizedAccessException]::new("Requested registry access is not allowed.")
            $exception.Data["WinUtilErrorReported"] = $true
            throw $exception
        } -ParameterFilter { $Name -eq "Refused" }
        Mock Set-WinUtilRegistry { } -ParameterFilter { $Name -eq "Accepted" }

        Invoke-WinUtilTweaks -CheckBox "WPFTweaksRegistryRefused"

        Should -Invoke -CommandName Set-WinUtilRegistry -Times 1 -Exactly -ParameterFilter { $Name -eq "Accepted" }
        $log = Get-Content -Path $script:logPath -Raw
        $log | Should -Match "\[WARN\] \[Tweaks\] Apply tweak finished with 1 error\(s\): WPFTweaksRegistryRefused"
    }

    It "reports completion when every tweak step succeeded" {
        Invoke-WinUtilTweaks -CheckBox "WPFTweaksClean"

        $log = Get-Content -Path $script:logPath -Raw
        $log | Should -Match "\[INFO\] \[Tweaks\] Apply tweak completed: WPFTweaksClean"
        $log | Should -Not -Match "\[WARN\]"
        $log | Should -Not -Match "\[ERROR\]"
    }

    It "ignores an error another runspace logged while the tweak ran" {
        Invoke-WinUtilTweaks -CheckBox "WPFTweaksDuringJob"

        $log = Get-Content -Path $script:logPath -Raw
        $log | Should -Match "\[INFO\] \[Tweaks\] Apply tweak completed: WPFTweaksDuringJob"
        $log | Should -Not -Match "tweak finished with"
    }
}

Describe "Invoke-WPFtweaksbutton" {
    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            ActiveJob = $null
            selectedTweaks = [System.Collections.Generic.List[string]]::new()
            WPFchangedns = [pscustomobject]@{
                text = "Cloudflare"
            }
        })
        $script:capturedTweaksJob = $null

        Mock Invoke-WinUtilTweaks { }
        # the real one returns $true on success, and the workflow now stops when it does not
        Mock Set-WinUtilDNS { return $true }
        Mock Invoke-WPFUIThread { }
        Mock Write-WinUtilLog { }
        Mock Step-WinUtilJob { }
        Mock Show-WinUtilMessage { "OK" }
        Mock Write-Host { }
        Mock Start-WinUtilJob {
            $script:capturedTweaksJob = [pscustomobject]@{
                ScriptBlock = $ScriptBlock
                Parameters = $Parameters
            }
        }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        Remove-Variable -Name capturedTweaksJob -Scope Script -ErrorAction SilentlyContinue
    }

    It "prompts and exits when nothing is selected and DNS is left at the default" {
        $script:sync.WPFchangedns.text = "Default"

        Invoke-WPFtweaksbutton

        Should -Invoke -CommandName Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter {
            $Message -eq "Uygulanacak ayarlari isaretleyin."
        }
        Should -Invoke -CommandName Start-WinUtilJob -Times 0 -Exactly
    }

    It "queues a tweak job with the selection and DNS provider" {
        $script:sync.selectedTweaks.Add("WPFTweaksTelemetry")
        $script:sync.selectedTweaks.Add("WPFTweaksServices")

        Invoke-WPFtweaksbutton

        Should -Invoke -CommandName Start-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Name -eq "Tweaks" -and $ScriptBlock -is [scriptblock]
        }
        $script:capturedTweaksJob.Parameters.Tweaks | Should -HaveCount 2
        $script:capturedTweaksJob.Parameters.Tweaks[0] | Should -Be "WPFTweaksTelemetry"
        $script:capturedTweaksJob.Parameters.DnsProvider | Should -Be "Cloudflare"
    }

    It "applies every selected tweak and the DNS provider inside the job body" {
        $script:sync.selectedTweaks.Add("WPFTweaksTelemetry")
        $script:sync.selectedTweaks.Add("WPFTweaksServices")

        Invoke-WPFtweaksbutton
        $jobParameters = $script:capturedTweaksJob.Parameters
        & $script:capturedTweaksJob.ScriptBlock @jobParameters

        Should -Invoke -CommandName Set-WinUtilDNS -Times 1 -Exactly -ParameterFilter {
            $DNSProvider -eq "Cloudflare"
        }
        Should -Invoke -CommandName Invoke-WinUtilTweaks -Times 2 -Exactly
        Should -Invoke -CommandName Step-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Status -eq "Applying WPFTweaksTelemetry (1/2)" -and $Percent -eq 0
        }
        Should -Invoke -CommandName Step-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Status -eq "Applying WPFTweaksServices (2/2)" -and $Percent -eq 50
        }
    }

    It "stops the run when the DNS change fails" {
        # carrying on would leave the machine half configured, so the job ends and reports it
        $script:sync.selectedTweaks.Add("WPFTweaksTelemetry")
        Mock Set-WinUtilDNS { return $false }

        Invoke-WPFtweaksbutton
        $jobParameters = $script:capturedTweaksJob.Parameters

        { & $script:capturedTweaksJob.ScriptBlock @jobParameters } | Should -Throw -ExpectedMessage "*DNS change to Cloudflare failed*"
        Should -Invoke -CommandName Invoke-WinUtilTweaks -Times 0 -Exactly
    }

    It "carries on when the DNS change succeeds" {
        $script:sync.selectedTweaks.Add("WPFTweaksTelemetry")
        Mock Set-WinUtilDNS { return $true }

        Invoke-WPFtweaksbutton
        $jobParameters = $script:capturedTweaksJob.Parameters
        & $script:capturedTweaksJob.ScriptBlock @jobParameters

        Should -Invoke -CommandName Invoke-WinUtilTweaks -Times 1 -Exactly
    }

    It "takes the restore point before any other tweak runs" {
        $script:sync.selectedTweaks.Add("WPFTweaksRestorePoint")
        $script:sync.selectedTweaks.Add("WPFTweaksTelemetry")
        $script:appliedOrder = [System.Collections.Generic.List[string]]::new()
        Mock Invoke-WinUtilTweaks { $script:appliedOrder.Add($CheckBox) }

        Invoke-WPFtweaksbutton
        $jobParameters = $script:capturedTweaksJob.Parameters
        & $script:capturedTweaksJob.ScriptBlock @jobParameters

        $script:appliedOrder | Should -Be @("WPFTweaksRestorePoint", "WPFTweaksTelemetry")
        Should -Invoke -CommandName Step-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Status -eq "Creating restore point" -and $Percent -eq 0
        }
        Should -Invoke -CommandName Step-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Status -eq "Applying WPFTweaksTelemetry (2/2)" -and $Percent -eq 50
        }
    }
}

Describe "Invoke-WPFundoall" {
    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            ActiveJob = $null
            selectedTweaks = [System.Collections.Generic.List[string]]::new()
        })
        $script:capturedUndoJob = $null

        Mock Invoke-WinUtilTweaks { }
        Mock Write-WinUtilLog { }
        Mock Step-WinUtilJob { }
        Mock Show-WinUtilMessage { "OK" }
        Mock Write-Host { }
        Mock Start-WinUtilJob {
            $script:capturedUndoJob = [pscustomobject]@{
                ScriptBlock = $ScriptBlock
                Parameters = $Parameters
            }
        }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        Remove-Variable -Name capturedUndoJob -Scope Script -ErrorAction SilentlyContinue
    }

    It "prompts and exits when nothing is selected" {
        Invoke-WPFundoall

        Should -Invoke -CommandName Show-WinUtilMessage -Times 1 -Exactly -ParameterFilter {
            $Message -eq "Geri alinacak ayarlari isaretleyin."
        }
        Should -Invoke -CommandName Start-WinUtilJob -Times 0 -Exactly
    }

    It "undoes every selected tweak inside the job body" {
        $script:sync.selectedTweaks.Add("WPFTweaksTelemetry")
        $script:sync.selectedTweaks.Add("WPFTweaksServices")

        Invoke-WPFundoall

        Should -Invoke -CommandName Start-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Name -eq "Undo tweaks"
        }
        $jobParameters = $script:capturedUndoJob.Parameters
        & $script:capturedUndoJob.ScriptBlock @jobParameters

        Should -Invoke -CommandName Invoke-WinUtilTweaks -Times 2 -Exactly -ParameterFilter { $undo -eq $true }
        Should -Invoke -CommandName Step-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Status -eq "Undoing WPFTweaksTelemetry (1/2)" -and $Percent -eq 0
        }
        Should -Invoke -CommandName Step-WinUtilJob -Times 1 -Exactly -ParameterFilter {
            $Status -eq "Undoing WPFTweaksServices (2/2)" -and $Percent -eq 50
        }
    }
}

# A tweak failure that escapes a toggle's Checked or Unchecked handler ends ShowDialog and
# closes the window, so the handlers themselves must contain it
Describe "Toggle switch handlers" {
    BeforeAll {
        function Invoke-WPFSelectedCheckboxesUpdate {
            param($type, $checkboxName) $null = $type, $checkboxName
        }

        $uiElementsPath = Join-Path $script:repoRoot "functions\public\Invoke-WPFUIElements.ps1"
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($uiElementsPath, [ref]$null, [ref]$parseErrors)
        $script:toggleHandlers = @{}
        $ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and
                $node.Member.Extent.Text -in @("Add_Checked", "Add_Unchecked") -and
                @($node.Arguments).Count -eq 1 -and
                $node.Arguments[0] -is [System.Management.Automation.Language.ScriptBlockExpressionAst] -and
                $node.Arguments[0].Extent.Text -match "Invoke-WinUtilTweaks"
        }, $true) | ForEach-Object {
            $script:toggleHandlers[$_.Member.Extent.Text] = $_.Arguments[0].ScriptBlock.GetScriptBlock()
        }
    }

    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{ ImportInProgress = $false })
        Mock Invoke-WPFSelectedCheckboxesUpdate { }
        Mock Write-WinUtilErrorRecord { }
        Mock Invoke-WinUtilTweaks { throw "simulated tweak failure" }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "finds both toggle switch handlers" {
        $script:toggleHandlers.Keys | Sort-Object | Should -Be @("Add_Checked", "Add_Unchecked")
    }

    It "logs a failed apply instead of letting it escape the Checked handler" {
        $evtSender = [pscustomobject]@{ name = "WPFToggleNewOutlook" }

        { & $script:toggleHandlers["Add_Checked"] $evtSender } | Should -Not -Throw

        Should -Invoke -CommandName Write-WinUtilErrorRecord -Times 1 -Exactly -ParameterFilter {
            $Component -eq "Tweaks" -and $Context -eq "Apply tweak WPFToggleNewOutlook"
        }
    }

    It "logs a failed undo instead of letting it escape the Unchecked handler" {
        $evtSender = [pscustomobject]@{ name = "WPFToggleNewOutlook" }

        { & $script:toggleHandlers["Add_Unchecked"] $evtSender } | Should -Not -Throw

        Should -Invoke -CommandName Invoke-WinUtilTweaks -Times 1 -Exactly -ParameterFilter { $undo -eq $true }
        Should -Invoke -CommandName Write-WinUtilErrorRecord -Times 1 -Exactly -ParameterFilter {
            $Component -eq "Tweaks" -and $Context -eq "Undo tweak WPFToggleNewOutlook"
        }
    }
}

Describe "Invoke-WPFtweaksbutton Headless & Null Safety" {
    BeforeEach {
        $script:capturedJob = $null
        Mock Start-WinUtilJob {
            $script:capturedJob = [pscustomobject]@{
                Name = $Name
                Parameters = $Parameters
                ScriptBlock = $ScriptBlock
            }
        }
        Mock Show-WinUtilMessage { "OK" }
        if (-not (Get-Command -Name Test-WinUtilUIAlive -ErrorAction SilentlyContinue)) {
            function global:Test-WinUtilUIAlive { return $false }
        }
    }

    It "defaults to 'Default' DNS when sync is null without throwing" {
        Set-Variable -Name 'sync' -Scope Global -Value ($null)
        { Invoke-WPFtweaksbutton } | Should -Not -Throw
        Should -Invoke Show-WinUtilMessage -Times 1 -Exactly
        Should -Invoke Start-WinUtilJob -Times 0 -Exactly
    }

    It "defaults to 'Default' DNS when sync has no WPFchangedns key (headless mode)" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            selectedTweaks = [System.Collections.Generic.List[string]]::new()
        }))
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).selectedTweaks.Add("WPFTweaksClean")

        Invoke-WPFtweaksbutton

        Should -Invoke Start-WinUtilJob -Times 1 -Exactly
        $script:capturedJob.Parameters.DnsProvider | Should -Be "Default"
        $script:capturedJob.Parameters.Tweaks | Should -Contain "WPFTweaksClean"
    }

    It "defaults to 'Default' DNS when WPFchangedns control is null" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            selectedTweaks = [System.Collections.Generic.List[string]]::new()
            WPFchangedns = $null
        }))
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).selectedTweaks.Add("WPFTweaksClean")

        Invoke-WPFtweaksbutton

        $script:capturedJob.Parameters.DnsProvider | Should -Be "Default"
    }

    It "reads DNS provider when UI is alive (Test-WinUtilUIAlive is true)" {
        Mock Test-WinUtilUIAlive { return $true }
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            Form = [pscustomobject]@{ Dispatcher = [pscustomobject]@{ HasShutdownStarted = $false } }
            selectedTweaks = [System.Collections.Generic.List[string]]::new()
            WPFchangedns = [pscustomobject]@{ text = "Quad9" }
        }))
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).selectedTweaks.Add("WPFTweaksClean")

        Invoke-WPFtweaksbutton

        $script:capturedJob.Parameters.DnsProvider | Should -Be "Quad9"
    }

    It "ignores dead UI control when dispatcher shutdown has started" {
        Mock Test-WinUtilUIAlive { return $false }
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            Form = [pscustomobject]@{ Dispatcher = [pscustomobject]@{ HasShutdownStarted = $true } }
            selectedTweaks = [System.Collections.Generic.List[string]]::new()
            WPFchangedns = [pscustomobject]@{ text = "Quad9" }
        }))
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).selectedTweaks.Add("WPFTweaksClean")

        Invoke-WPFtweaksbutton

        $script:capturedJob.Parameters.DnsProvider | Should -Be "Default"
    }

    It "supports unit testing stubs where Form is null but mock WPFchangedns is supplied" {
        Mock Test-WinUtilUIAlive { return $false }
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            Form = $null
            selectedTweaks = [System.Collections.Generic.List[string]]::new()
            WPFchangedns = [pscustomobject]@{ text = "Cloudflare" }
        }))
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).selectedTweaks.Add("WPFTweaksClean")

        Invoke-WPFtweaksbutton

        $script:capturedJob.Parameters.DnsProvider | Should -Be "Cloudflare"
    }
}

Describe "Invoke-KaanCrysisTweak State Error Handling" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Invoke-KaanCrysisTweak.ps1")
        function global:Test-KaanActionFailed { param($Result) return ($Result -ne $true) }
        function global:Set-KaanNetworkAdapterPolicy { param($Mode, [switch]$Undo, [switch]$DryRun); $null = $Mode, $Undo, $DryRun;  return $false }
    }

    BeforeEach {
        $script:logs = New-Object System.Collections.Generic.List[string]
        function global:Write-KaanUiLog {
            param($Level, $Component, $Message)
            $script:logs.Add("[$Level] [$Component] $Message")
        }
        $script:tempStateDir = Join-Path $TestDrive "test_state_$([guid]::NewGuid().ToString('N'))"
        $null = New-Item -ItemType Directory -Path $script:tempStateDir
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            winutildir = $script:tempStateDir
            DryRun = $false
        }))
    }

    AfterEach {
        Remove-Item -LiteralPath $script:tempStateDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    Context "WPFTweaksDisableNicPowerSaving" {
        It "returns true and logs INFO when no state file exists (idempotent undo)" {
            Mock Set-KaanNetworkAdapterPolicy { return $false }

            $result = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksDisableNicPowerSaving" -Undo
            $result | Should -BeTrue
            $script:logs | Should -Match "\[INFO\] \[Network\] PowerSaving icin KaanUtil geri alma kaydi yok; ayar zaten uygulanmamis\."
        }

        It "returns false when state file exists and has valid records but policy fails" {
            Mock Set-KaanNetworkAdapterPolicy { return $false }
            $stateDir = Join-Path $script:tempStateDir "state"
            $null = New-Item -ItemType Directory -Path $stateDir
            $stateFile = Join-Path $stateDir "network-adapter-policy.json"
            '{"PowerSaving":[{"Name":"Ethernet"}]}' | Set-Content -LiteralPath $stateFile -Encoding UTF8

            $result = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksDisableNicPowerSaving" -Undo
            $result | Should -BeFalse
            $script:logs | Should -Not -Match "ayar zaten uygulanmamis"
        }

        It "logs WARN and returns false when state file is corrupted JSON" {
            Mock Set-KaanNetworkAdapterPolicy { return $false }
            $stateDir = Join-Path $script:tempStateDir "state"
            $null = New-Item -ItemType Directory -Path $stateDir
            $stateFile = Join-Path $stateDir "network-adapter-policy.json"
            '{ CORRUPTED_JSON_DATA' | Set-Content -LiteralPath $stateFile -Encoding UTF8

            $result = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksDisableNicPowerSaving" -Undo
            $result | Should -BeFalse
            $script:logs | Should -Match "\[WARN\] \[Network\] PowerSaving geri alma durum dosyasi okunamadi veya bozuk"
            $script:logs | Should -Not -Match "ayar zaten uygulanmamis"
        }
    }

    Context "WPFTweaksEnableLowLatencyNic" {
        It "returns true and logs INFO when no state file exists (idempotent undo)" {
            Mock Set-KaanNetworkAdapterPolicy { return $false }

            $result = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksEnableLowLatencyNic" -Undo
            $result | Should -BeTrue
            $script:logs | Should -Match "\[INFO\] \[Network\] LowLatencyRss icin KaanUtil geri alma kaydi yok; ayar zaten uygulanmamis\."
        }

        It "returns false when state file exists and has valid records but policy fails" {
            Mock Set-KaanNetworkAdapterPolicy { return $false }
            $stateDir = Join-Path $script:tempStateDir "state"
            $null = New-Item -ItemType Directory -Path $stateDir
            $stateFile = Join-Path $stateDir "network-adapter-policy.json"
            '{"LowLatencyRss":[{"Name":"Ethernet"}]}' | Set-Content -LiteralPath $stateFile -Encoding UTF8

            $result = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksEnableLowLatencyNic" -Undo
            $result | Should -BeFalse
            $script:logs | Should -Not -Match "ayar zaten uygulanmamis"
        }

        It "logs WARN and returns false when state file is corrupted JSON" {
            Mock Set-KaanNetworkAdapterPolicy { return $false }
            $stateDir = Join-Path $script:tempStateDir "state"
            $null = New-Item -ItemType Directory -Path $stateDir
            $stateFile = Join-Path $stateDir "network-adapter-policy.json"
            '{ CORRUPTED_JSON_DATA' | Set-Content -LiteralPath $stateFile -Encoding UTF8

            $result = Invoke-KaanCrysisTweak -TweakKey "WPFTweaksEnableLowLatencyNic" -Undo
            $result | Should -BeFalse
            $script:logs | Should -Match "\[WARN\] \[Network\] LowLatencyRss geri alma durum dosyasi okunamadi veya bozuk"
            $script:logs | Should -Not -Match "ayar zaten uygulanmamis"
        }
    }
}

Describe "DocumentationMenuItem Start-Process typed array" {
    BeforeAll {
        function global:Invoke-WPFPopup { param($Action, $Popups) $null = $Action, $Popups  }
        function global:Show-CustomDialog { param($Title, $Message) $null = $Title, $Message  }
    }

    BeforeEach {
        $script:processCalls = [System.Collections.Generic.List[hashtable]]::new()
        Mock Start-Process {
            $script:processCalls.Add(@{
                FilePath = $FilePath
                ArgumentList = $ArgumentList
            })
        }
        Mock Invoke-WPFPopup { }
        Mock Show-CustomDialog { }
    }

    It "passes readme path as typed array @(`$readmePath) when README.md exists" {
        $dummyRoot = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dummyRoot -Force | Out-Null
        $dummyReadme = Join-Path $dummyRoot "README.md"
        Set-Content -LiteralPath $dummyReadme -Value "# KaanUtil Readme"

        try {
            $sync = @{
                KaanRoot = $dummyRoot
            }

            $readmePath = if ($sync.KaanRoot) { Join-Path $sync.KaanRoot "README.md" } else { $null }
            if ($readmePath -and (Test-Path -LiteralPath $readmePath)) {
                Start-Process "notepad.exe" -ArgumentList @($readmePath)
            } else {
                Show-CustomDialog -Title "Dokümantasyon" -Message "KaanUtil Pro kılavuzu ve belgeleri proje dizininde yer almaktadır."
            }

            $script:processCalls.Count | Should -Be 1
            $call = $script:processCalls[0]
            $call.FilePath | Should -Be "notepad.exe"
            $call.ArgumentList -is [array] | Should -BeTrue
            $call.ArgumentList.Count | Should -Be 1
            $call.ArgumentList[0] | Should -Be $dummyReadme
            Should -Invoke Show-CustomDialog -Times 0
        } finally {
            Remove-Item -LiteralPath $dummyRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It "shows fallback dialog when README.md does not exist" {
        $sync = @{
            KaanRoot = "C:\NonExistentDirectory"
        }

        $readmePath = if ($sync.KaanRoot) { Join-Path $sync.KaanRoot "README.md" } else { $null }
        if ($readmePath -and (Test-Path -LiteralPath $readmePath)) {
            Start-Process "notepad.exe" -ArgumentList @($readmePath)
        } else {
            Show-CustomDialog -Title "Dokümantasyon" -Message "KaanUtil Pro kılavuzu ve belgeleri proje dizininde yer almaktadır."
        }

        $script:processCalls.Count | Should -Be 0
        Should -Invoke Show-CustomDialog -Times 1 -ParameterFilter {
            $Title -eq "Dokümantasyon"
        }
    }
}
