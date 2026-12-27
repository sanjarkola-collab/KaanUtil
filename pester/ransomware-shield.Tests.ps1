#===========================================================================
# Tests - Invoke/Undo-KaanRansomwareShield original-state capture and restore
#===========================================================================
# The Defender cmdlets are shadowed by stubs and mocked against an in-memory
# preference table; the state file lives under TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    # Undo records go through Test-KaanStateFileUsable and a hardened folder
    . (Join-Path $script:repoRoot "functions\private\Test-KaanStateFileUsable.ps1")
    function Test-KaanTrustedStateFile { param($Path); $null = $Path;  $true }
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Component, $DryRun;  $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanRansomwareShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanRansomwareShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanLolbasShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Undo-KaanLolbasShield.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Get-KaanTrustedToolRoots { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([switch]$IncludeUserData) $null = $IncludeUserData  }
    function Get-MpPreference { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() }
    function Set-MpPreference {
        [CmdletBinding()]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')]
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param($EnableControlledFolderAccess, $EnableNetworkProtection, $CloudBlockLevel, $CloudExtendedTimeout, $SubmitSamplesConsent) $null = $EnableControlledFolderAccess, $EnableNetworkProtection, $CloudBlockLevel, $CloudExtendedTimeout, $SubmitSamplesConsent
    }
    function Add-MpPreference { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([string[]]$ControlledFolderAccessAllowedApplications) $null = $ControlledFolderAccessAllowedApplications  }
    function Remove-MpPreference { [CmdletBinding()] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([string[]]$ControlledFolderAccessAllowedApplications) $null = $ControlledFolderAccessAllowedApplications  }
}

Describe "Invoke-KaanRansomwareShield and Undo-KaanRansomwareShield" {
    BeforeEach {
        $script:root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $toolRoot = Join-Path $script:root 'tools'
        $null = New-Item -ItemType Directory -Path $toolRoot -Force
        $script:newTool = Join-Path $toolRoot 'agent.exe'
        $script:userTool = Join-Path $toolRoot 'editor.exe'
        Set-Content -LiteralPath $script:newTool -Value 'x'
        Set-Content -LiteralPath $script:userTool -Value 'x'
        $script:statePath = Join-Path $script:root 'state\ransomware-shield.json'
        Mock Get-KaanRansomwareShieldStatePath { $script:statePath }
        Mock Get-KaanTrustedToolRoots { $toolRoot }

        # Before the shield: CFA in audit mode, and the user already allowed editor.exe.
        $script:mp = @{
            EnableControlledFolderAccess = 2
            EnableNetworkProtection      = 0
            CloudBlockLevel              = 0
            CloudExtendedTimeout         = 0
            SubmitSamplesConsent         = 1
            Allowed                      = [System.Collections.Generic.List[string]]::new()
        }
        $script:mp.Allowed.Add($script:userTool)
        $script:ignored = @()

        Mock Get-MpPreference {
            [pscustomobject]@{
                EnableControlledFolderAccess              = $script:mp.EnableControlledFolderAccess
                EnableNetworkProtection                   = $script:mp.EnableNetworkProtection
                CloudBlockLevel                           = $script:mp.CloudBlockLevel
                CloudExtendedTimeout                      = $script:mp.CloudExtendedTimeout
                SubmitSamplesConsent                      = $script:mp.SubmitSamplesConsent
                ControlledFolderAccessAllowedApplications = $script:mp.Allowed.ToArray()
            }
        }
        Mock Set-MpPreference {
            $bound = @{
                EnableControlledFolderAccess = $EnableControlledFolderAccess
                EnableNetworkProtection      = $EnableNetworkProtection
                CloudBlockLevel              = $CloudBlockLevel
                CloudExtendedTimeout         = $CloudExtendedTimeout
                SubmitSamplesConsent         = $SubmitSamplesConsent
            }
            foreach ($name in @($bound.Keys)) {
                if ($null -ne $bound[$name] -and $script:ignored -notcontains $name) { $script:mp[$name] = [int]$bound[$name] }
            }
        }
        Mock Add-MpPreference { foreach ($a in $ControlledFolderAccessAllowedApplications) { $script:mp.Allowed.Add($a) } }
        Mock Remove-MpPreference { foreach ($a in $ControlledFolderAccessAllowedApplications) { [void]$script:mp.Allowed.Remove($a) } }
    }

    It "restores the values the shield found, not blanket defaults" {
        Invoke-KaanRansomwareShield | Should -BeTrue
        $script:mp.EnableControlledFolderAccess | Should -Be 1
        $script:mp.CloudExtendedTimeout | Should -Be 50

        Undo-KaanRansomwareShield | Should -BeTrue

        $script:mp.EnableControlledFolderAccess | Should -Be 2
        $script:mp.EnableNetworkProtection | Should -Be 0
        $script:mp.CloudBlockLevel | Should -Be 0
        $script:mp.CloudExtendedTimeout | Should -Be 0
        $script:mp.SubmitSamplesConsent | Should -Be 1
        Test-Path -LiteralPath $script:statePath | Should -BeFalse
    }

    It "removes only the allowed applications it added" {
        Invoke-KaanRansomwareShield | Should -BeTrue
        $script:mp.Allowed | Should -Contain $script:newTool
        @((Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json).AddedApplications) | Should -Not -Contain $script:userTool

        Undo-KaanRansomwareShield | Should -BeTrue

        $script:mp.Allowed | Should -Not -Contain $script:newTool
        $script:mp.Allowed | Should -Contain $script:userTool
    }

    It "keeps the first captured values when applied twice" {
        Invoke-KaanRansomwareShield | Should -BeTrue
        Invoke-KaanRansomwareShield | Should -BeTrue

        (Get-Content -LiteralPath $script:statePath -Raw | ConvertFrom-Json).Original.EnableControlledFolderAccess | Should -Be 2
        Should -Invoke Add-MpPreference -Times 1 -Exactly
    }

    It "reports failure when a setting does not stick" {
        $script:ignored = @('EnableControlledFolderAccess')

        Invoke-KaanRansomwareShield | Should -BeFalse
    }

    It "refuses to undo without a saved state and changes nothing" {
        Undo-KaanRansomwareShield | Should -BeFalse

        Should -Invoke Set-MpPreference -Times 0 -Exactly
        Should -Invoke Remove-MpPreference -Times 0 -Exactly
    }

    It "writes nothing in DryRun" {
        Invoke-KaanRansomwareShield -DryRun | Should -BeTrue

        Test-Path -LiteralPath $script:statePath | Should -BeFalse
        Should -Invoke Set-MpPreference -Times 0 -Exactly
        Should -Invoke Add-MpPreference -Times 0 -Exactly
    }

    It "changes nothing when undo runs in DryRun" {
        Invoke-KaanRansomwareShield | Should -BeTrue

        Undo-KaanRansomwareShield -DryRun | Should -BeTrue

        $script:mp.EnableControlledFolderAccess | Should -Be 1
        $script:mp.Allowed | Should -Contain $script:newTool
        Test-Path -LiteralPath $script:statePath | Should -BeTrue
    }
}

Describe "Show-KaanSecurityMenu undo entries" {
    It "routes <Choice> to <Command>" -ForEach @(
        @{ Choice = '19'; Command = 'Undo-KaanRansomwareShield' },
        @{ Choice = '20'; Command = 'Undo-KaanLolbasShield' },
        @{ Choice = '23'; Command = 'Undo-KaanBrowserSessionShield' },
        @{ Choice = '24'; Command = 'Undo-KaanCanaryShield' },
        @{ Choice = '25'; Command = 'Invoke-KaanOfficeHardening' }
    ) {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot "functions\public\Show-KaanSecurityMenu.ps1"), [ref]$null, [ref]$null)
        $switch = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.SwitchStatementAst] }, $true)
        $clause = @($switch.Clauses | Where-Object { $_.Item1.Value -eq $Choice })
        $clause.Count | Should -Be 1
        $calls = @($clause[0].Item2.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
        $calls | Should -Contain $Command
    }

    It "asks the Office hardening for its undo on 25" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot "functions\public\Show-KaanSecurityMenu.ps1"), [ref]$null, [ref]$null)
        $switch = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.SwitchStatementAst] }, $true)
        $clause = @($switch.Clauses | Where-Object { $_.Item1.Value -eq '25' })
        $call = $clause[0].Item2.Find({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'Invoke-KaanOfficeHardening' }, $true)
        @($call.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] } | ForEach-Object { $_.ParameterName }) | Should -Contain 'Undo'
    }
}

Describe "Undo-KaanRansomwareShield definition" {
    BeforeEach {
        $script:missingState = Join-Path $TestDrive 'no-state\ransomware-shield.json'
        Mock Get-KaanRansomwareShieldStatePath { $script:missingState }
    }

    It "terminates in DryRun and never calls Invoke-KaanRansomwareShield" {
        Mock Invoke-KaanRansomwareShield { }

        { Undo-KaanRansomwareShield -DryRun } | Should -Not -Throw

        Should -Invoke Invoke-KaanRansomwareShield -Times 0 -Exactly
    }

    It "is called exactly once by Invoke-KaanRansomwareShield -Undo -DryRun" {
        Mock Undo-KaanRansomwareShield { $true }

        Invoke-KaanRansomwareShield -Undo -DryRun | Should -BeTrue

        Should -Invoke Undo-KaanRansomwareShield -Times 1 -Exactly
    }
}

Describe "LOLBAS shield undo" {
    BeforeEach {
        Mock Remove-ItemProperty { }
    }

    It "terminates in DryRun, changes nothing and never calls Invoke-KaanLolbasShield" {
        Mock Invoke-KaanLolbasShield { }

        Undo-KaanLolbasShield -DryRun | Should -BeTrue

        Should -Invoke Invoke-KaanLolbasShield -Times 0 -Exactly
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
    }

    It "is called exactly once by Invoke-KaanLolbasShield -Undo -DryRun" {
        Mock Undo-KaanLolbasShield { $true }

        Invoke-KaanLolbasShield -Undo -DryRun | Should -BeTrue

        Should -Invoke Undo-KaanLolbasShield -Times 1 -Exactly
    }
}
