#===========================================================================
# Tests - Everything that changes the system goes through the job layer

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:functionRoot = Join-Path $script:repoRoot "functions"
    $script:configRoot = Join-Path $script:repoRoot "config"
}

Describe "Work routing" {
    It "never hands work to a console window of its own" {
        # A separate console takes the work outside the job layer, so it gets no progress bar,
        # no taskbar state and no log lines, and the window outlives WinUtil
        $offenders = @()
        foreach ($file in (Get-ChildItem -Path $script:functionRoot -Filter *.ps1 -Recurse)) {
            $text = Get-Content -Path $file.FullName -Raw
            foreach ($line in ($text -split "`r?`n")) {
                if ($line -match '^\s*#') { continue }
                if ($line -match 'wt\s+new-tab') { $offenders += "$($file.Name): $($line.Trim())" }
                if ($line -match 'Start-Process\s+.*(powershell|pwsh)\.exe' -and $line -notmatch '-NoNewWindow') {
                    $offenders += "$($file.Name): $($line.Trim())"
                }
            }
        }

        if ($offenders.Count -gt 0) { throw ($offenders -join "`n") }
    }





    It "probes for optional commands without throwing when they are absent" {
        $offenders = @()
        foreach ($file in (Get-ChildItem -Path $script:functionRoot -Filter *.ps1 -Recurse)) {
            $text = Get-Content -Path $file.FullName -Raw
            foreach ($line in ($text -split "`r?`n")) {
                if ($line -match 'if\s*\(\s*-not\s*\(Get-Command\s+[^\)]+\)\s*\)' -and $line -notmatch 'ErrorAction') {
                    $offenders += "$($file.Name): $($line.Trim())"
                }
            }
        }

        if ($offenders.Count -gt 0) { throw ($offenders -join "`n") }
    }





    It "never leaves the runspace handle in the pipeline" {
        # Invoke-WPFRunspace returns an IAsyncResult. An unassigned call prints it to the
        # console, or folds it into whatever the calling workflow returns. Read from the syntax
        # tree, so a comment that happens to start with the name is not a call, and a call piped
        # to Out-Null or assigned is not an offender.
        $offenders = @()
        foreach ($file in (Get-ChildItem -Path $script:functionRoot -Filter *.ps1 -Recurse)) {
            if ($file.Name -eq "Invoke-WPFRunspace.ps1") { continue }
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
            $calls = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq "Invoke-WPFRunspace"
            }, $true)
            foreach ($call in $calls) {
                $pipeline = $call.Parent
                $isBareStatement = $pipeline -is [System.Management.Automation.Language.PipelineAst] -and
                    $pipeline.PipelineElements.Count -eq 1 -and
                    ($pipeline.Parent -is [System.Management.Automation.Language.NamedBlockAst] -or
                     $pipeline.Parent -is [System.Management.Automation.Language.StatementBlockAst])
                if ($isBareStatement) { $offenders += "$($file.Name):$($call.Extent.StartLineNumber)" }
            }
        }

        if ($offenders.Count -gt 0) { throw ($offenders -join "`n") }
    }

    It "reports job progress only through parameters Step-WinUtilJob declares" {
        # An undeclared -Label once swallowed every Crysis progress line without an error
        $stepAst = [System.Management.Automation.Language.Parser]::ParseFile(
            (Join-Path $script:functionRoot "private\Step-WinUtilJob.ps1"), [ref]$null, [ref]$null)
        $stepFunction = $stepAst.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)
        $declared = @($stepFunction.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
        $declared | Should -Contain "Status"

        $offenders = @()
        foreach ($file in (Get-ChildItem -Path $script:functionRoot -Filter *.ps1 -Recurse)) {
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
            $calls = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq "Step-WinUtilJob"
            }, $true)
            foreach ($call in $calls) {
                foreach ($element in $call.CommandElements) {
                    if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and $declared -notcontains $element.ParameterName) {
                        $offenders += "$($file.Name):$($call.Extent.StartLineNumber) -$($element.ParameterName)"
                    }
                }
            }
        }

        if ($offenders.Count -gt 0) { throw ($offenders -join "`n") }
    }

    It "calls Invoke-WPFRunspace only with the parameters it declares" {
        # It is an advanced function, so anything else is a binding error at the moment the work
        # was meant to start
        $declared = @("ScriptBlock", "ArgumentList", "ParameterList")
        $offenders = @()
        foreach ($file in (Get-ChildItem -Path $script:functionRoot -Filter *.ps1 -Recurse)) {
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$parseErrors)
            $calls = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and $node.GetCommandName() -eq "Invoke-WPFRunspace"
            }, $true)
            foreach ($call in $calls) {
                foreach ($element in $call.CommandElements) {
                    if ($element -is [System.Management.Automation.Language.CommandParameterAst] -and $declared -notcontains $element.ParameterName) {
                        $offenders += "$($file.Name):$($call.Extent.StartLineNumber) -$($element.ParameterName)"
                    }
                }
            }
        }

        if ($offenders.Count -gt 0) { throw ($offenders -join "`n") }
    }






}
