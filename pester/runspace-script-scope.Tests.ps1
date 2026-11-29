#===========================================================================
# Tests - Values a function needs must reach background runspaces
#===========================================================================
# New-WinUtilSessionState carries every function and four variables into the interface and
# worker runspaces. A $script: variable assigned at file level lives only in the main script
# scope, so a function that read one saw $null there: LSA protection failed on
# Get-ItemProperty -Path $null, and the ransomware shield looped over nothing and reported
# itself active. These tests run the functions in a runspace built the same way.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    # Function definitions only, the way New-WinUtilSessionState hands them to a runspace;
    # nothing at file level runs
    function script:Get-FunctionEntry {
        param([string[]]$RelativePath)
        foreach ($relative in $RelativePath) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot $relative), [ref]$null, [ref]$null)
            foreach ($definition in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
                $body = $definition.Body.Extent.Text
                [System.Management.Automation.Runspaces.SessionStateFunctionEntry]::new($definition.Name, $body.Substring(1, $body.Length - 2))
            }
        }
    }

    function script:Invoke-InFunctionsOnlyRunspace {
        param([string[]]$RelativePath, [string]$Script, [hashtable]$Parameters = @{})
        $sessionState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
        foreach ($entry in (Get-FunctionEntry -RelativePath $RelativePath)) {
            $sessionState.Commands.Add($entry)
        }
        $shell = [powershell]::Create($sessionState)
        try {
            $null = $shell.AddScript($Script).AddParameters($Parameters)
            $output = $shell.Invoke()
            if ($shell.Streams.Error.Count -gt 0) {
                throw ($shell.Streams.Error | ForEach-Object { $_.ToString() }) -join "; "
            }
            return $output
        } finally {
            $shell.Dispose()
        }
    }
}

Describe "Function files" {
    It "assign no variables at file level" {
        $offenders = foreach ($file in Get-ChildItem -Path (Join-Path $script:repoRoot "functions") -Recurse -Filter *.ps1) {
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
            foreach ($statement in $ast.EndBlock.Statements) {
                if ($statement -is [System.Management.Automation.Language.AssignmentStatementAst]) {
                    "$($file.Name):$($statement.Extent.StartLineNumber)"
                }
            }
        }
        @($offenders) | Should -BeNullOrEmpty
    }
}

Describe "Ransomware shield in a background runspace" {
    It "writes and verifies every Defender target" {
        $statePath = Join-Path $TestDrive "ransomware-shield-$([guid]::NewGuid().ToString('N')).json"

        $result = Invoke-InFunctionsOnlyRunspace -RelativePath @(
            "functions\public\Invoke-KaanRansomwareShield.ps1",
            "functions\public\Undo-KaanRansomwareShield.ps1",
            "functions\private\Test-KaanStateFileUsable.ps1"
        ) -Parameters @{ StatePath = $statePath } -Script @'
param($StatePath)
$global:KaanTestStatePath = $StatePath
$global:mp = @{ EnableControlledFolderAccess = 0; EnableNetworkProtection = 0; CloudBlockLevel = 0; CloudExtendedTimeout = 0; SubmitSamplesConsent = 0 }
function Write-KaanUiLog { param($Level, $Component, $Message) }
function Get-KaanTrustedToolRoots { param([switch]$IncludeUserData) }
function Get-KaanRansomwareShieldStatePath { $global:KaanTestStatePath }
function Test-KaanTrustedStateFile { param($Path) $true }
function Set-KaanSecureDirectory { param($Path, $Component, [switch]$DryRun) $null = New-Item -ItemType Directory -Path $Path -Force; $true }
function Get-MpPreference { [CmdletBinding()] param() [pscustomobject]$global:mp }
function Set-MpPreference {
    [CmdletBinding()]
    param($EnableControlledFolderAccess, $EnableNetworkProtection, $CloudBlockLevel, $CloudExtendedTimeout, $SubmitSamplesConsent)
    foreach ($name in @($PSBoundParameters.Keys)) {
        if ($global:mp.ContainsKey($name)) { $global:mp[$name] = [int]$PSBoundParameters[$name] }
    }
}
function Add-MpPreference { [CmdletBinding()] param([string[]]$ControlledFolderAccessAllowedApplications) }
function Remove-MpPreference { [CmdletBinding()] param([string[]]$ControlledFolderAccessAllowedApplications) }

$applied = Invoke-KaanRansomwareShield
$afterApply = $global:mp.Clone()
$undone = Undo-KaanRansomwareShield
[pscustomobject]@{ Applied = $applied; AfterApply = $afterApply; Undone = $undone; AfterUndo = $global:mp.Clone() }
'@

        $result.Applied | Should -BeTrue
        $result.AfterApply.EnableControlledFolderAccess | Should -Be 1
        $result.AfterApply.EnableNetworkProtection | Should -Be 1
        $result.AfterApply.CloudBlockLevel | Should -Be 2
        $result.AfterApply.CloudExtendedTimeout | Should -Be 50
        $result.AfterApply.SubmitSamplesConsent | Should -Be 1
        $result.Undone | Should -BeTrue
        @($result.AfterUndo.Values | Where-Object { $_ -ne 0 }) | Should -BeNullOrEmpty
    }
}

Describe "WDigest record in a background runspace" {
    BeforeAll {
        $script:endpointFiles = @(
            "functions\private\Set-KaanEndpointState.ps1"
        )
        # Stubs for everything around the WDigest step; Get/Set/Remove-ItemProperty record the
        # path they were given and refuse a null one, as the real cmdlets do
        $script:endpointStubs = @'
$global:calls = [System.Collections.Generic.List[string]]::new()
function Write-KaanUiLog { param($Level, $Component, $Message) }
function Set-KaanSecureDirectory { param($Path, $Component) $true }
function Get-KaanEndpointStatePath { "C:\nonexistent\endpoint-hardening.json" }
function Test-KaanTrustedStateFile { param($Path) $true }
function Write-KaanEndpointState { param($State) $global:written = $State }
function Get-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, [string]$Name)
    $global:calls.Add("Get $Path")
    if ($Path -like '*\WDigest') { [pscustomobject]@{ UseLogonCredential = 0 } }
}
function Set-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, $Name, $Type, $Value, [switch]$Force)
    $global:calls.Add("Set $Path\$Name=$Value")
}
function Remove-ItemProperty {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path, $Name, [switch]$Force)
    $global:calls.Add("Remove $Path\$Name")
}
'@
    }

    It "records UseLogonCredential from the WDigest key" {
        $result = Invoke-InFunctionsOnlyRunspace -RelativePath $script:endpointFiles -Script ($script:endpointStubs + @'
function Read-KaanEndpointState {
    [pscustomobject]@{ Trusted = $true; Asr = @{}; Lsa = @{}; WDigest = @{}; Exclusions = [System.Collections.Generic.List[string]]::new() }
}
$saved = Save-KaanEndpointState -IncludeWDigest
[pscustomobject]@{ Saved = $saved; Written = $global:written; Calls = @($global:calls) }
'@)

        $result.Saved | Should -BeTrue
        $result.Written.WDigest["UseLogonCredential"].Exists | Should -BeTrue
        $result.Written.WDigest["UseLogonCredential"].Value | Should -Be 0
        $result.Calls | Should -Contain "Get HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest"
    }

    It "restores UseLogonCredential to the WDigest key" {
        $result = Invoke-InFunctionsOnlyRunspace -RelativePath $script:endpointFiles -Script ($script:endpointStubs + @'
function Read-KaanEndpointState {
    [pscustomobject]@{ Trusted = $true; Asr = @{}; Lsa = @{}; WDigest = @{ UseLogonCredential = @{ Exists = $true; Value = 0 } }; Exclusions = [System.Collections.Generic.List[string]]::new() }
}
$restored = Restore-KaanEndpointState -IncludeWDigest
[pscustomobject]@{ Restored = $restored; Calls = @($global:calls) }
'@)

        $result.Restored | Should -BeTrue
        $result.Calls | Should -Contain "Set HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest\UseLogonCredential=0"
    }
}
