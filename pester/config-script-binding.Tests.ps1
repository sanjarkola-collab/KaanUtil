#===========================================================================
# Tests - every cmdlet call in a config InvokeScript/UndoScript can bind
#===========================================================================
# The BitLocker undo was "Enable-BitLocker -MountPoint $Env:SystemDrive". Every parameter set of
# Enable-BitLocker needs a protector switch, so it failed to bind each time and the drive stayed
# decrypted. StaticParameterBinder resolves the names, aliases and positions; a call is fine when
# one parameter set has all its mandatory parameters bound (or fed by the pipeline). Commands that
# are not installed on the machine running the tests are skipped.

BeforeDiscovery {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:scriptCases = foreach ($configName in 'tweaks', 'crysistweaks', 'feature', 'appx', 'crysisconfig') {
        $path = Join-Path $repoRoot "config\$configName.json"
        if (-not (Test-Path -LiteralPath $path)) { continue }
        $config = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($entry in $config.PSObject.Properties) {
            foreach ($field in 'InvokeScript', 'UndoScript') {
                $scripts = @($entry.Value.$field | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
                if ($scripts.Count -gt 0) { @{ Name = "$configName/$($entry.Name)/$field"; Scripts = $scripts } }
            }
        }
    }
}

Describe "Config script calls" {
    It "binds every installed command in <Name>" -TestCases $script:scriptCases {
        $unbound = foreach ($script in $Scripts) {
            $ast = [System.Management.Automation.Language.Parser]::ParseInput([string]$script, [ref]$null, [ref]$null)
            foreach ($command in $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true)) {
                if (@($command.CommandElements | Where-Object { $_ -is [System.Management.Automation.Language.VariableExpressionAst] -and $_.Splatted }).Count) { continue }
                $info = Get-Command -Name $command.GetCommandName() -CommandType Cmdlet, Function -ErrorAction SilentlyContinue | Select-Object -First 1
                if (-not $info -or -not $info.ParameterSets) { continue }

                $bound = @([System.Management.Automation.Language.StaticParameterBinder]::BindCommand($command, $true).BoundParameters.Keys)
                $piped = $command.Parent -is [System.Management.Automation.Language.PipelineAst] -and $command.Parent.PipelineElements.IndexOf($command) -gt 0
                $bindable = $false
                foreach ($set in $info.ParameterSets) {
                    $missing = @($set.Parameters | Where-Object {
                            $_.IsMandatory -and $bound -notcontains $_.Name -and -not ($piped -and ($_.ValueFromPipeline -or $_.ValueFromPipelineByPropertyName))
                        })
                    if ($missing.Count -eq 0) { $bindable = $true; break }
                }
                if (-not $bindable) { $command.Extent.Text }
            }
        }

        @($unbound) | Should -BeNullOrEmpty
    }
}

Describe "Retired risky tweaks legacy mapping" {
    It "retires WPFTweaksDisableBitLocker and WPFTweaksRemoveEdge from tweaks.json and maps them to safe replacements" {
        $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
        $tweaks = Get-Content -LiteralPath (Join-Path $repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        $tweaks.PSObject.Properties.Name | Should -Not -Contain 'WPFTweaksDisableBitLocker'
        $tweaks.PSObject.Properties.Name | Should -Not -Contain 'WPFTweaksRemoveEdge'

        . (Join-Path $repoRoot "functions\private\Get-KaanLegacyKeyMap.ps1")
        $legacyMap = Get-KaanLegacyKeyMap
        $legacyMap['WPFTweaksDisableBitLocker'].Keys | Should -Contain 'WPFTweaksPreventBitLockerAutoEncryption'
        $legacyMap['WPFTweaksRemoveEdge'].Keys | Should -Contain 'WPFTweaksEdgeDebloat'
    }
}
