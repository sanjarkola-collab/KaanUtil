#===========================================================================
# Tests - System Helper Functions
#===========================================================================

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilCurrentSystem.ps1")
    . (Join-Path $script:repoRoot "functions\private\Set-WinUtilRegistry.ps1")
    . (Join-Path $script:repoRoot "functions\private\Set-WinUtilService.ps1")
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilInstallPSProfile.ps1")

    function winget {
        param([Parameter(ValueFromRemainingArguments = $true)]$Arguments) $null = $Arguments
    }
    function choco {
        param([Parameter(ValueFromRemainingArguments = $true)]$Arguments) $null = $Arguments
    }
    # The CLI path is what these tests cover; the module path is verified against real winget
    function Step-WinUtilJob { param([string]$Status, [int]$Percent, [string]$State, [string]$Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide  }
    function Write-WinUtilLog { }
}

Describe "Get-WinUtilPowerShell7Path" {
    It "finds a new standard install even before the current process PATH refreshes" {
        $expectedPath = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
        Mock Get-Command { $null } -ParameterFilter { $Name -eq "pwsh" }
        Mock Test-Path { $LiteralPath -eq $expectedPath }

        Get-WinUtilPowerShell7Path | Should -Be $expectedPath
    }

    It "checks ProgramW6432 so a 32-bit host on 64-bit Windows still finds 64-bit PowerShell 7" {
        $savedW64 = $env:ProgramW6432
        $savedPf = $env:ProgramFiles
        try {
            $env:ProgramW6432 = "C:\Program Files"
            $env:ProgramFiles = "C:\Program Files (x86)"
            $expectedPath = "C:\Program Files\PowerShell\7\pwsh.exe"
            Mock Get-Command { $null } -ParameterFilter { $Name -eq "pwsh" }
            Mock Test-Path { $LiteralPath -eq $expectedPath }

            Get-WinUtilPowerShell7Path | Should -Be $expectedPath
        } finally {
            $env:ProgramW6432 = $savedW64
            $env:ProgramFiles = $savedPf
        }
    }

    It "is also used by profile removal so a stale process PATH is supported" {
        $source = Get-Content (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilUninstallPSProfile.ps1") -Raw

        $source | Should -Match '\$pwshPath = Get-WinUtilPowerShell7Path'
        $source | Should -Match '& \$pwshPath -NoProfile'
        $source | Should -Not -Match 'Get-Command pwsh'
    }
}

Describe "Set-WinUtilProfileExecutionPolicy" {
    BeforeEach {
        $script:fakeShell = Join-Path $TestDrive ("fake-shell-{0}.ps1" -f [guid]::NewGuid().ToString('N'))
        $script:setCalls = Join-Path $TestDrive ("set-calls-{0}.txt" -f [guid]::NewGuid().ToString('N'))
        $script:stateFile = Join-Path $TestDrive ("state-{0}.txt" -f [guid]::NewGuid().ToString('N'))
        Mock Write-WinUtilLog { }
    }

    It "updates CurrentUser to RemoteSigned via UTF-16LE -EncodedCommand and verifies the post-update state" {
        [IO.File]::WriteAllText($script:stateFile, 'Undefined', [Text.UTF8Encoding]::new($false))
        $scriptBody = @"
`$argLine = `$args -join ' '
if (`$argLine -notlike '*-NoLogo*-NoProfile*-NonInteractive*-EncodedCommand*') {
    `$global:LASTEXITCODE = 2
    return
}
`$encIdx = [Array]::IndexOf(`$args, '-EncodedCommand')
`$decoded = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String([string]`$args[`$encIdx + 1]))
if (`$decoded -like '*Get-ExecutionPolicy*') {
    `$cur = (Get-Content -LiteralPath '$($script:stateFile.Replace("'","''"))' -Raw).Trim()
    'MachinePolicy=Undefined'
    'UserPolicy=Undefined'
    'Process=Bypass'
    "CurrentUser=`$cur"
    'LocalMachine=Restricted'
} elseif (`$decoded -like '*Set-ExecutionPolicy*') {
    Add-Content -LiteralPath '$($script:setCalls.Replace("'","''"))' -Value `$decoded
    [IO.File]::WriteAllText('$($script:stateFile.Replace("'","''"))', 'RemoteSigned', [Text.UTF8Encoding]::new(`$false))
}
`$global:LASTEXITCODE = 0
"@
        [IO.File]::WriteAllText($script:fakeShell, $scriptBody, [Text.UTF8Encoding]::new($true))

        $changed = Set-WinUtilProfileExecutionPolicy -ShellExe $script:fakeShell -ShellLabel 'TestShell'
        $changed | Should -BeTrue
        Test-Path -LiteralPath $script:setCalls | Should -BeTrue
        $setText = Get-Content -LiteralPath $script:setCalls -Raw
        $setText | Should -Match 'RemoteSigned -Scope CurrentUser'
        $setText | Should -Match 'PSExecutionPolicyPreference'
        $setText | Should -Match 'ExecutionPolicyOverride'
    }

    It "preserves MachinePolicy, UserPolicy, and AllSigned without downgrading" -ForEach @(
        @{ CaseName = 'MachinePolicy'; Lines = @('MachinePolicy=Restricted','UserPolicy=Undefined','CurrentUser=Undefined','LocalMachine=Undefined') }
        @{ CaseName = 'UserPolicy';    Lines = @('MachinePolicy=Undefined','UserPolicy=AllSigned','CurrentUser=Undefined','LocalMachine=Undefined') }
        @{ CaseName = 'AllSigned';     Lines = @('MachinePolicy=Undefined','UserPolicy=Undefined','CurrentUser=AllSigned','LocalMachine=Undefined') }
        @{ CaseName = 'RemoteSigned';  Lines = @('MachinePolicy=Undefined','UserPolicy=Undefined','CurrentUser=Undefined','LocalMachine=RemoteSigned') }
    ) {
        $joined = ($Lines | ForEach-Object { "'$_'" }) -join "`r`n"
        $scriptBody = @"
`$encIdx = [Array]::IndexOf(`$args, '-EncodedCommand')
`$decoded = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String([string]`$args[`$encIdx + 1]))
if (`$decoded -like '*Get-ExecutionPolicy*') {
$joined
} elseif (`$decoded -like '*Set-ExecutionPolicy*') {
    Add-Content -LiteralPath '$($script:setCalls.Replace("'","''"))' -Value `$decoded
}
`$global:LASTEXITCODE = 0
"@
        [IO.File]::WriteAllText($script:fakeShell, $scriptBody, [Text.UTF8Encoding]::new($true))

        $changed = Set-WinUtilProfileExecutionPolicy -ShellExe $script:fakeShell -ShellLabel $CaseName
        $changed | Should -BeFalse
        Test-Path -LiteralPath $script:setCalls | Should -BeFalse
    }

    It "fails closed when any of the 4 persistent scopes is missing from inspect output" {
        $scriptBody = @"
`$encIdx = [Array]::IndexOf(`$args, '-EncodedCommand')
`$decoded = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String([string]`$args[`$encIdx + 1]))
if (`$decoded -like '*Get-ExecutionPolicy*') {
    'MachinePolicy=Undefined'
    'CurrentUser=Undefined'
    'LocalMachine=Restricted'
} elseif (`$decoded -like '*Set-ExecutionPolicy*') {
    Add-Content -LiteralPath '$($script:setCalls.Replace("'","''"))' -Value `$decoded
}
`$global:LASTEXITCODE = 0
"@
        [IO.File]::WriteAllText($script:fakeShell, $scriptBody, [Text.UTF8Encoding]::new($true))

        $changed = Set-WinUtilProfileExecutionPolicy -ShellExe $script:fakeShell -ShellLabel 'MissingScope'
        $changed | Should -BeFalse
        Test-Path -LiteralPath $script:setCalls | Should -BeFalse
    }

    It "returns false when post-update verification shows CurrentUser did not become RemoteSigned" {
        $scriptBody = @"
`$encIdx = [Array]::IndexOf(`$args, '-EncodedCommand')
`$decoded = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String([string]`$args[`$encIdx + 1]))
if (`$decoded -like '*Get-ExecutionPolicy*') {
    'MachinePolicy=Undefined'
    'UserPolicy=Undefined'
    'CurrentUser=Restricted'
    'LocalMachine=Restricted'
} elseif (`$decoded -like '*Set-ExecutionPolicy*') {
    Add-Content -LiteralPath '$($script:setCalls.Replace("'","''"))' -Value `$decoded
}
`$global:LASTEXITCODE = 0
"@
        [IO.File]::WriteAllText($script:fakeShell, $scriptBody, [Text.UTF8Encoding]::new($true))

        $changed = Set-WinUtilProfileExecutionPolicy -ShellExe $script:fakeShell -ShellLabel 'UnverifiedUpdate'
        $changed | Should -BeFalse
        Test-Path -LiteralPath $script:setCalls | Should -BeTrue
    }

    It "matches persistent scope names case-insensitively under tr-TR culture" {
        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            [IO.File]::WriteAllText($script:stateFile, 'undefined', [Text.UTF8Encoding]::new($false))
            $scriptBody = @"
`$encIdx = [Array]::IndexOf(`$args, '-EncodedCommand')
`$decoded = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String([string]`$args[`$encIdx + 1]))
if (`$decoded -like '*Get-ExecutionPolicy*') {
    `$cur = (Get-Content -LiteralPath '$($script:stateFile.Replace("'","''"))' -Raw).Trim()
    'machinepolicy=undefined'
    'userpolicy=undefined'
    "currentuser=`$cur"
    'localmachine=restricted'
} elseif (`$decoded -like '*Set-ExecutionPolicy*') {
    [IO.File]::WriteAllText('$($script:stateFile.Replace("'","''"))', 'remotesigned', [Text.UTF8Encoding]::new(`$false))
}
`$global:LASTEXITCODE = 0
"@
            [IO.File]::WriteAllText($script:fakeShell, $scriptBody, [Text.UTF8Encoding]::new($true))

            $changed = Set-WinUtilProfileExecutionPolicy -ShellExe $script:fakeShell -ShellLabel 'TurkishCulture'
            $changed | Should -BeTrue
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
        }
    }

    It "clears inherited PSExecutionPolicyPreference=Bypass in real child shells without mutating the parent process" {
        $savedPref = [Environment]::GetEnvironmentVariable('PSExecutionPolicyPreference', 'Process')
        try {
            [Environment]::SetEnvironmentVariable('PSExecutionPolicyPreference', 'Bypass', 'Process')
            $shellsToTest = [System.Collections.Generic.List[string]]::new()
            $ps51 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
            if (Test-Path -LiteralPath $ps51 -PathType Leaf) { $shellsToTest.Add($ps51) }
            $pwshExe = Get-WinUtilPowerShell7Path
            if ($pwshExe -and (Test-Path -LiteralPath $pwshExe -PathType Leaf)) { $shellsToTest.Add($pwshExe) }
            $shellsToTest.Count | Should -BeGreaterThan 0

            $childProbe = @'
$beforeProc = [string](Get-ExecutionPolicy -Scope Process)
[Environment]::SetEnvironmentVariable('PSExecutionPolicyPreference', $null, 'Process')
$afterProc = [string](Get-ExecutionPolicy -Scope Process)
function Set-ExecutionPolicy {
    $null = $args
    $ex = [System.Management.Automation.RuntimeException]::new('Simulated override')
    $er = [System.Management.Automation.ErrorRecord]::new($ex, 'ExecutionPolicyOverride,Microsoft.PowerShell.Commands.SetExecutionPolicyCommand', [System.Management.Automation.ErrorCategory]::SecurityError, $null)
    throw $er
}
$caughtOverride = $false
try {
    Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force -ErrorAction Stop
} catch {
    if ($_.FullyQualifiedErrorId -notlike 'ExecutionPolicyOverride*') {
        throw
    }
    $caughtOverride = $true
}
Write-Output ("BEFORE={0}|AFTER={1}|OVERRIDE_HANDLED={2}" -f $beforeProc, $afterProc, $caughtOverride)
'@
            $encProbe = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($childProbe))
            foreach ($sh in $shellsToTest) {
                $out = (& $sh -NoLogo -NoProfile -NonInteractive -EncodedCommand $encProbe 2>$null | Out-String).Trim()
                $LASTEXITCODE | Should -Be 0 -Because "Child shell $sh failed: $out"
                $out | Should -Match 'BEFORE=Bypass\|AFTER=Undefined\|OVERRIDE_HANDLED=True'
            }
            [Environment]::GetEnvironmentVariable('PSExecutionPolicyPreference', 'Process') | Should -Be 'Bypass'
        } finally {
            [Environment]::SetEnvironmentVariable('PSExecutionPolicyPreference', $savedPref, 'Process')
        }
    }

    It "returns false cleanly without NativeCommandExitException when child shell exits non-zero under EAP=Stop" {
        $failCmd = Join-Path $TestDrive 'failing-shell.cmd'
        [IO.File]::WriteAllText($failCmd, "@exit /b 1`r`n", [Text.Encoding]::ASCII)
        $savedEap = $ErrorActionPreference
        $hadNativeVar = Test-Path -LiteralPath 'Variable:\PSNativeCommandUseErrorActionPreference'
        $savedNative = if ($hadNativeVar) { $PSNativeCommandUseErrorActionPreference } else { $null }
        try {
            $ErrorActionPreference = 'Stop'
            $PSNativeCommandUseErrorActionPreference = $true
            $changed = Set-WinUtilProfileExecutionPolicy -ShellExe $failCmd -ShellLabel 'FailingChild'
            $changed | Should -BeFalse
        } finally {
            $ErrorActionPreference = $savedEap
            if ($hadNativeVar) {
                $PSNativeCommandUseErrorActionPreference = $savedNative
            } else {
                Remove-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue
            }
        }
    }
}

Describe "Invoke-WinUtilCurrentSystem installed apps" {
    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            configs = [pscustomobject]@{
                applicationsHashtable = @{
                    WPFInstallGit = [pscustomobject]@{ winget = "Git.Git"; choco = "git" }
                    WPFInstallChatGPT = [pscustomobject]@{ winget = "msstore:9NT1R1C2HH7J"; choco = "na" }
                    WPFInstallMissing = [pscustomobject]@{ winget = "Git"; choco = "missing" }
                }
            }
        })

        Mock winget {
            $global:LASTEXITCODE = 0
            $script:wingetArguments = @($Arguments)
            @(
                "Name  Id  Version  Source",
                "--------------------------------",
                "Git  Git.Git  2.0  winget",
                "ChatGPT  9NT1R1C2HH7J  1.0  msstore"
            )
        }
        Mock choco {
            $script:chocoArguments = @($Arguments)
            @("Chocolatey v2", "git 2.0", "2 packages installed.")
        }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
        Remove-Variable -Name wingetArguments -Scope Script -ErrorAction SilentlyContinue
        Remove-Variable -Name chocoArguments -Scope Script -ErrorAction SilentlyContinue
    }

    It "matches single standard and Microsoft Store package IDs" {
        $result = @(Invoke-WinUtilCurrentSystem -CheckBox "winget")

        $result | Should -HaveCount 2
        $result | Should -Contain "WPFInstallGit"
        $result | Should -Contain "WPFInstallChatGPT"
        $result | Should -Not -Contain "WPFInstallMissing"
        Should -Invoke -CommandName winget -Times 1 -Exactly
        $script:wingetArguments | Should -Be @("list", "--accept-source-agreements", "--disable-interactivity")
    }

    It "fails promptly when Winget cannot list applications" {
        Mock winget {
            $global:LASTEXITCODE = 1
            "winget failed"
        }

        { Invoke-WinUtilCurrentSystem -CheckBox "winget" } | Should -Throw "winget list failed with exit code 1."
    }

    It "matches the primary Chocolatey package ID in one list call" {
        $result = @(Invoke-WinUtilCurrentSystem -CheckBox "choco")

        $result | Should -Be @("WPFInstallGit")
        Should -Invoke -CommandName choco -Times 1 -Exactly
        $script:chocoArguments | Should -Be @("list")
    }
}

Describe "Set-WinUtilRegistry" {
    BeforeEach {
        $script:testPathResults = @{}

        Mock Write-Host { }
        Mock Write-Warning { }
        Mock Write-WinUtilLog { }
        Mock Test-Path {
            param([string]$Path)

            if ($script:testPathResults.ContainsKey($Path)) {
                return $script:testPathResults[$Path]
            }

            throw "Unexpected Test-Path call: $Path"
        }
        Mock New-PSDrive { }
        Mock New-Item { }
        Mock Set-ItemProperty { }
        # Values present under the test key; removing one takes it out
        $script:presentValues = @{}
        Mock Remove-ItemProperty {
            param([string]$Path, [string]$Name); $null = $Path;
            $script:presentValues.Remove($Name)
        }
        Mock Get-ItemProperty {
            param([string]$Path, [string]$Name); $null = $Path;
            if ($Name -eq "Enabled") {
                return [pscustomobject]@{ Enabled = 1 }
            }
            if ($script:presentValues.ContainsKey($Name)) {
                return [pscustomobject]@{ $Name = $script:presentValues[$Name] }
            }
            return $null
        }
    }

    It "creates a missing registry path before setting a value" {
        $registryPath = "HKCU:\Software\WinUtilTest"
        $script:testPathResults["HKU:\"] = $true
        $script:testPathResults["HKCR:\"] = $true
        $script:testPathResults[$registryPath] = $false

        Set-WinUtilRegistry -Path $registryPath -Name "Enabled" -Type "DWord" -Value "1"

        Should -Invoke -CommandName New-PSDrive -Times 0 -Exactly
        Should -Invoke -CommandName New-Item -Times 1 -Exactly -ParameterFilter {
            $Path -eq $registryPath -and $Force -eq $true -and $ErrorAction -eq "Stop"
        }
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq $registryPath -and
                $Name -eq "Enabled" -and
                $Type -eq "DWord" -and
                $Value -eq "1" -and
                $Force -eq $true -and
                $ErrorAction -eq "Stop"
        }
        Should -Invoke -CommandName Remove-ItemProperty -Times 0 -Exactly
    }

    It "creates the HKU PSDrive when it is missing" {
        $registryPath = "HKCU:\Software\WinUtilTest"
        $script:testPathResults["HKU:\"] = $false
        $script:testPathResults["HKCR:\"] = $true
        $script:testPathResults[$registryPath] = $true

        Set-WinUtilRegistry -Path $registryPath -Name "Enabled" -Type "DWord" -Value "1"

        Should -Invoke -CommandName New-PSDrive -Times 1 -Exactly -ParameterFilter {
            $PSProvider -eq "Registry" -and
                $Name -eq "HKU" -and
                $Root -eq "HKEY_USERS"
        }
        Should -Invoke -CommandName New-Item -Times 0 -Exactly
        Should -Invoke -CommandName Set-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq $registryPath -and $Name -eq "Enabled" -and $Type -eq "DWord" -and $Value -eq "1"
        }
    }

    It "removes a registry value when requested" {
        $registryPath = "HKLM:\Software\WinUtilTest"
        $script:testPathResults["HKU:\"] = $true
        $script:testPathResults["HKCR:\"] = $true
        $script:testPathResults[$registryPath] = $true
        $script:presentValues["ObsoleteValue"] = "old"
        Set-WinUtilRegistry -Path $registryPath -Name "ObsoleteValue" -Type "String" -Value "<RemoveEntry>"

        Should -Invoke -CommandName Set-ItemProperty -Times 0 -Exactly
        Should -Invoke -CommandName Remove-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq $registryPath -and
                $Name -eq "ObsoleteValue" -and
                $Force -eq $true -and
                $ErrorAction -eq "Stop"
        }
    }

    # WPFToggleNewOutlook undo on a machine without Office: the value is not there, and the
    # removal used to throw out of the toggle handler and close the window
    It "treats a value under an existing key that is already absent as removed" {
        $registryPath = "HKCU:\Software\Policies\Microsoft\Office\16.0\Outlook\Preferences"
        $script:testPathResults["HKU:\"] = $true
        $script:testPathResults["HKCR:\"] = $true
        $script:testPathResults[$registryPath] = $true

        { Set-WinUtilRegistry -Path $registryPath -Name "NewOutlookMigrationUserSetting" -Type "DWord" -Value "<RemoveEntry>" } | Should -Not -Throw

        Should -Invoke -CommandName Remove-ItemProperty -Times 0 -Exactly
        Should -Invoke -CommandName New-Item -Times 0 -Exactly
        Should -Invoke -CommandName Write-Warning -Times 0 -Exactly
    }

    It "does not create a missing key only to remove a value from it" {
        $registryPath = "HKCU:\Software\WinUtilMissing"
        $script:testPathResults["HKU:\"] = $true
        $script:testPathResults["HKCR:\"] = $true
        $script:testPathResults[$registryPath] = $false

        { Set-WinUtilRegistry -Path $registryPath -Name "ObsoleteValue" -Type "String" -Value "<RemoveEntry>" } | Should -Not -Throw

        Should -Invoke -CommandName New-Item -Times 0 -Exactly
        Should -Invoke -CommandName Remove-ItemProperty -Times 0 -Exactly
        Should -Invoke -CommandName Get-ItemProperty -Times 0 -Exactly
    }

    It "marks a failure it already logged so the job layer does not count it again" {
        $registryPath = "HKLM:\Software\WinUtilTest"
        $script:testPathResults["HKU:\"] = $true
        $script:testPathResults["HKCR:\"] = $true
        $script:testPathResults[$registryPath] = $true
        Mock Set-ItemProperty { throw [System.UnauthorizedAccessException]::new("Requested registry access is not allowed.") }

        $caught = $null
        try {
            Set-WinUtilRegistry -Path $registryPath -Name "Enabled" -Type "DWord" -Value "1"
        } catch {
            $caught = $_
        }

        $caught | Should -Not -BeNullOrEmpty
        $caught.Exception.Data["WinUtilErrorReported"] | Should -BeTrue
        Should -Invoke -CommandName Write-Warning -Times 1 -Exactly
    }

}

Describe "Set-WinUtilService" {
    BeforeEach {
        Mock Write-Host { }
        Mock Write-Warning { }
        Mock Write-WinUtilLog { }
        Mock Get-Service { }
        Mock Set-Service { }
    }

    It "sets the startup type for an existing service" {
        Mock Get-Service {
            [pscustomobject]@{
                Name = "DiagTrack"
                StartType = "Automatic"
            }
        } -ParameterFilter { $Name -eq "DiagTrack" -and $ErrorAction -eq "Stop" }

        Set-WinUtilService -Name "DiagTrack" -StartupType "Disabled"

        Should -Invoke -CommandName Get-Service -Times 1 -Exactly -ParameterFilter {
            $Name -eq "DiagTrack" -and $ErrorAction -eq "Stop"
        }
        Should -Invoke -CommandName Set-Service -Times 1 -Exactly -ParameterFilter {
            $StartupType -eq "Disabled" -and $ErrorAction -eq "Stop"
        }
    }

    It "does not change a service that already has the requested startup type" {
        Mock Get-Service {
            [pscustomobject]@{
                Name = "DiagTrack"
                StartType = "Disabled"
            }
        } -ParameterFilter { $Name -eq "DiagTrack" -and $ErrorAction -eq "Stop" }

        Set-WinUtilService -Name "DiagTrack" -StartupType "Disabled"

        Should -Invoke -CommandName Get-Service -Times 1 -Exactly
        Should -Invoke -CommandName Set-Service -Times 0 -Exactly
    }

    It "does not call Set-Service when the service is missing" {
        Mock Get-Service {
            $exception = [Microsoft.PowerShell.Commands.ServiceCommandException]::new("Cannot find any service with service name '$Name'.")
            $errorRecord = [System.Management.Automation.ErrorRecord]::new(
                $exception,
                "NoServiceFoundForGivenName,Microsoft.PowerShell.Commands.GetServiceCommand",
                [System.Management.Automation.ErrorCategory]::ObjectNotFound,
                $Name
            )
            throw $errorRecord
        } -ParameterFilter { $Name -eq "MissingService" -and $ErrorAction -eq "Stop" }

        Set-WinUtilService -Name "MissingService" -StartupType "Disabled"

        Should -Invoke -CommandName Get-Service -Times 1 -Exactly -ParameterFilter {
            $Name -eq "MissingService" -and $ErrorAction -eq "Stop"
        }
        Should -Invoke -CommandName Set-Service -Times 0 -Exactly
        Should -Invoke -CommandName Write-Warning -Times 1 -Exactly -ParameterFilter {
            $Message -eq "Service MissingService was not found."
        }
    }
}
