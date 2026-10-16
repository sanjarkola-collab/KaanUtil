#===========================================================================
# Tests - CrysisDaye: the elevated arguments and exit codes
#===========================================================================
# Y1: the elevated child lost -Undo, -NoVpnCompat, -NoDevPorts and -LegacyProfile, so an undo
#     started from a normal shell ran the full hardening after UAC.
# O5: the elevation path always ended with exit code 0, a declined UAC prompt included.
# The functions are taken from CrysisDaye.ps1 by AST; the script itself is not run.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:crysisPath = Join-Path $script:repoRoot "CrysisDaye.ps1"
    $tokens = $null
    $parseErrors = $null
    $script:crysisAst = [System.Management.Automation.Language.Parser]::ParseFile($script:crysisPath, [ref]$tokens, [ref]$parseErrors)
    foreach ($name in 'Get-SecureCoreElevationArguments', 'Get-SecureCoreElevationExitCode') {
        $definition = $script:crysisAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
        if ($null -eq $definition) { throw "$name not found in CrysisDaye.ps1" }
        . ([scriptblock]::Create($definition.Extent.Text))
    }
    $script:crysisText = [IO.File]::ReadAllText($script:crysisPath)
}

Describe "Get-SecureCoreElevationArguments (Y1)" {
    It "forwards every switch the script declares, -Undo and the compatibility switches included" {
        $switches = @($script:crysisAst.ParamBlock.Parameters | Where-Object { $_.StaticType -eq [switch] } | ForEach-Object { $_.Name.VariablePath.UserPath } | Where-Object { $_ -ne 'Unattended' })
        $switches | Should -Contain 'Undo'
        $bound = @{}
        foreach ($name in $switches) { $bound[$name] = [switch]$true }

        $arguments = Get-SecureCoreElevationArguments -RunPath 'C:\x\CrysisDaye.ps1' -BoundParameters $bound

        foreach ($name in $switches) { $arguments | Should -Contain "-$name" -Because $name }
    }

    It "turns -Undo into an undo in the elevated child, not a full hardening" {
        $arguments = Get-SecureCoreElevationArguments -RunPath 'C:\x\CrysisDaye.ps1' -BoundParameters @{ Undo = [switch]$true; NoVpnCompat = [switch]$true; NoDevPorts = [switch]$true; LegacyProfile = [switch]$true }

        $arguments | Should -Contain '-Undo'
        $arguments | Should -Contain '-NoVpnCompat'
        $arguments | Should -Contain '-NoDevPorts'
        $arguments | Should -Contain '-LegacyProfile'
    }

    It "passes a switch only when it is on, and without a value" {
        $arguments = Get-SecureCoreElevationArguments -RunPath 'C:\x\CrysisDaye.ps1' -BoundParameters @{ Undo = [switch]$false; DryRun = [switch]$true }

        $arguments | Should -Not -Contain '-Undo'
        $arguments | Should -Contain '-DryRun'
        @($arguments | Where-Object { $_ -match ':' -and $_ -like '-*' }).Count | Should -Be 0
    }

    It "adds -WhatIf only when -DryRun is not given, and -Unattended when asked" {
        (Get-SecureCoreElevationArguments -RunPath 'C:\x\c.ps1' -BoundParameters @{} -WhatIfMode) | Should -Contain '-WhatIf'
        (Get-SecureCoreElevationArguments -RunPath 'C:\x\c.ps1' -BoundParameters @{ DryRun = [switch]$true } -WhatIfMode) | Should -Not -Contain '-WhatIf'
        (Get-SecureCoreElevationArguments -RunPath 'C:\x\c.ps1' -BoundParameters @{} -Unattended) | Should -Contain '-Unattended'
    }

    It "quotes the script path and passes -OnlyBolum as one comma separated value" {
        $arguments = Get-SecureCoreElevationArguments -RunPath 'C:\My Tools\CrysisDaye.ps1' -BoundParameters @{} -OnlyBolum @('3', '4', '6')

        $arguments[0..4] | Should -Be @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '"C:\My Tools\CrysisDaye.ps1"')
        $index = [array]::IndexOf($arguments, '-OnlyBolum')
        $index | Should -BeGreaterThan 0
        $arguments[$index + 1] | Should -Be '3,4,6'
    }

    It "is what the elevation block uses, with the script's own bound parameters" {
        $script:crysisText | Should -Match '\$elevArgs = Get-SecureCoreElevationArguments -RunPath \$runPath -BoundParameters \$PSBoundParameters'
    }
}

Describe "CrysisDaye elevation exit codes (O5)" {
    It "returns 1223 for a declined UAC prompt" {
        Get-SecureCoreElevationExitCode -ErrorRecord ([System.ComponentModel.Win32Exception]::new(1223)) | Should -Be 1223
        $record = [System.Management.Automation.ErrorRecord]::new([System.InvalidOperationException]::new('wrapped', [System.ComponentModel.Win32Exception]::new(1223)), 'x', 'NotSpecified', $null)
        Get-SecureCoreElevationExitCode -ErrorRecord $record | Should -Be 1223
        Get-SecureCoreElevationExitCode -ErrorRecord ([System.Exception]::new('The operation was canceled by the user.')) | Should -Be 1223
    }

    It "returns 1 for any other failure" {
        Get-SecureCoreElevationExitCode -ErrorRecord ([System.ComponentModel.Win32Exception]::new(2)) | Should -Be 1
        Get-SecureCoreElevationExitCode -ErrorRecord ([System.Exception]::new('boom')) | Should -Be 1
    }

    It "waits for the elevated run and exits with its code instead of 0" {
        $script:crysisText | Should -Match '(?s)\$elevated = Start-Process -FilePath \$elevHost.{0,200}-PassThru'
        $script:crysisText | Should -Match '\$elevated\.WaitForExit\(\)'
        $script:crysisText | Should -Match 'exit \(\[int\]\$elevated\.ExitCode\)'
        $script:crysisText | Should -Match 'exit \(Get-SecureCoreElevationExitCode -ErrorRecord \$_\)'
    }
}
