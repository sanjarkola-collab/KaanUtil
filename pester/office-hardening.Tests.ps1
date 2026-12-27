#===========================================================================
# Tests - Invoke-KaanOfficeHardening keeps the true originals and undoes everything it applied
#===========================================================================
# The registry is a hashtable here; the state file lives under TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    # Undo records go through Test-KaanStateFileUsable and a hardened folder
    . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanOfficeHardening.ps1")

    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Invoke-KaanEndpointHardening { param([string[]]$AsrRuleKeys, [switch]$DryRun); $null = $AsrRuleKeys, $DryRun;  $true }
    function Undo-KaanEndpointHardening { param([string[]]$AsrRuleKeys, [switch]$DisableLsaProtection, [switch]$DryRun); $null = $AsrRuleKeys, $DisableLsaProtection, $DryRun;  $true }
    function Set-KaanRegistry {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($Path, $Name, $Type, $Value, $Owner); $null = $Type, $Owner;
        $key = "$Path|$Name"
        if ($Value -eq '<RemoveEntry>') {
            if ($script:failRemovals) { return $false }
            $script:registry.Remove($key)
        } else {
            $script:registry[$key] = $Value
        }
        return $true
    }
}

Describe "Invoke-KaanOfficeHardening" {
    BeforeEach {
        $script:registry = @{}
        $script:failRemovals = $false
        $script:statePath = Join-Path $TestDrive ("state\office-{0}.json" -f [guid]::NewGuid().ToString('N'))
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false }))
        Mock Get-ItemProperty {
            $valueName = [string]@($Name)[0]
            $key = "$LiteralPath|$valueName"
            if (-not $script:registry.ContainsKey($key)) { throw "Property $valueName does not exist." }
            [pscustomobject]@{ $valueName = $script:registry[$key] }
        }
    }

    AfterEach { Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue }

    It "keeps the originals of the first apply when it runs a second time, so undo leaves nothing behind" {
        Invoke-KaanOfficeHardening -StatePath $script:statePath | Should -BeTrue
        $script:registry.Count | Should -BeGreaterThan 0

        Invoke-KaanOfficeHardening -StatePath $script:statePath | Should -BeTrue
        $entries = @((Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json).Entries)
        @($entries | Where-Object { [bool]$_.Existed }) | Should -BeNullOrEmpty

        Invoke-KaanOfficeHardening -Undo -StatePath $script:statePath | Should -BeTrue
        $script:registry.Count | Should -Be 0
        Test-Path -LiteralPath $script:statePath | Should -BeFalse
    }

    It "reports a value it could not restore and keeps the record" {
        Invoke-KaanOfficeHardening -StatePath $script:statePath | Should -BeTrue
        $script:failRemovals = $true

        Invoke-KaanOfficeHardening -Undo -StatePath $script:statePath | Should -BeFalse

        Test-Path -LiteralPath $script:statePath | Should -BeTrue
    }

    It "undoes the Office ASR rules it turned on" {
        Mock Undo-KaanEndpointHardening { $true }
        Invoke-KaanOfficeHardening -IncludeAsr -StatePath $script:statePath | Should -BeTrue

        Invoke-KaanOfficeHardening -Undo -StatePath $script:statePath | Should -BeTrue

        Should -Invoke Undo-KaanEndpointHardening -Times 1 -Exactly -ParameterFilter { $AsrRuleKeys -contains 'BlockOfficeMacroWin32Api' -and @($AsrRuleKeys).Count -eq 5 }
    }

    It "leaves the ASR rules alone when the apply did not include them" {
        Mock Undo-KaanEndpointHardening { $true }
        Invoke-KaanOfficeHardening -StatePath $script:statePath | Should -BeTrue

        Invoke-KaanOfficeHardening -Undo -StatePath $script:statePath | Should -BeTrue

        Should -Invoke Undo-KaanEndpointHardening -Times 0 -Exactly
    }
}
