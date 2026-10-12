#===========================================================================
# Tests - GitHub Actions workflows: least privilege, pinned actions, a lint gate that can fail
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:workflowFiles = @(Get-ChildItem -LiteralPath (Join-Path $script:repoRoot '.github\workflows') -File | Where-Object { $_.Extension -in '.yml', '.yaml' })
}

Describe "GitHub Actions workflows" {
    It "finds the workflows it is meant to check" {
        $script:workflowFiles.Count | Should -BeGreaterThan 0
    }

    It "restricts the default token to read-only at the top of every workflow" {
        foreach ($file in $script:workflowFiles) {
            [IO.File]::ReadAllText($file.FullName) | Should -Match '(?m)^permissions:\s*\r?\n\s+contents:\s*read\s*$' -Because "$($file.Name) needs a top-level 'permissions: contents: read'; a job that must write asks for it itself"
        }
    }

    It "pins every third-party action to a full commit SHA" {
        foreach ($file in $script:workflowFiles) {
            $uses = @(([IO.File]::ReadAllText($file.FullName) -split "`r?`n") | Where-Object { $_ -match '^\s*(-\s+)?uses:\s*(\S+)' } | ForEach-Object { $Matches[2] })
            foreach ($reference in $uses) {
                $reference | Should -Match '^[\w.-]+/[\w./-]+@[0-9a-f]{40}$' -Because "$($file.Name): '$reference' must name a commit, not a movable tag"
            }
        }
    }

    It "fails the lint job on error-severity diagnostics and parse errors" {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot '.github\workflows\unittests.yaml'))
        $text | Should -Match "Where-Object \{ \[string\]\`$_\.Severity -in @\('Error', 'ParseError'\) \}"
        $text | Should -Match '(?s)\$blocking\.Count -gt 0\)\s*\{[^}]*exit 1'
    }
}
