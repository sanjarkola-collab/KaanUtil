#Requires -Version 5.1
# Tests - TUI menus never throw on a numeric-looking choice that does not fit [int]

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

Describe "TUI numeric choice validation" {
    It "does not let '^\d+$' guard an [int] cast in any console menu" {
        # \d also matches non-ASCII digits, and it puts no limit on length; both pass the guard and then throw in [int]
        $offenders = foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot "functions\public") -Filter "Show-Kaan*.ps1") {
            $source = [IO.File]::ReadAllText($file.FullName)
            if ($source.Contains('^\d+$')) { $file.Name }
        }
        $offenders | Should -BeNullOrEmpty
    }

    It "accepts only what [int] can convert: '<Value>' -> <Accepted>" -TestCases @(
        @{ Value = '1'; Accepted = $true },
        @{ Value = '999999999'; Accepted = $true },
        @{ Value = '9999999999'; Accepted = $false },
        @{ Value = [string][char]0x0663; Accepted = $false },
        @{ Value = '-1'; Accepted = $false }
    ) {
        ($Value -match '^[0-9]{1,9}$') | Should -Be $Accepted
        if ($Accepted) { { [int]$Value } | Should -Not -Throw }
    }
}

Describe "Show-KaanCliToolsMenu numeric input" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanCliToolsMenu.ps1")
        function Show-KaanBanner { param($SubTitle) }
        function Get-KaanCliToolIds { @('Tool.One', 'Tool.Two') }
        function Install-KaanApplication { param($PackageId, $Name, [switch]$DryRun) }
        function Install-KaanCliTools { param([switch]$DryRun) }
        $script:previousSync = $global:sync
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $true; configs = @{} })
    }

    AfterAll { $global:sync = $script:previousSync }

    BeforeEach {
        Mock Write-Host { }
        Mock Install-KaanApplication { }
    }

    It "ignores '<Answer>' without throwing and installs nothing" -TestCases @(
        @{ Answer = '99999999999' },
        @{ Answer = [string][char]0x0663 },
        @{ Answer = '1, 99999999999' }
    ) {
        $script:answers = [System.Collections.Generic.Queue[string]]::new([string[]]@($Answer, '', '0'))
        Mock Read-Host { $script:answers.Dequeue() }

        { Show-KaanCliToolsMenu } | Should -Not -Throw
        $expected = if ($Answer -like '1,*') { 1 } else { 0 }
        Should -Invoke Install-KaanApplication -Times $expected -Exactly
    }

    It "still installs the tool a valid number picks" {
        $script:answers = [System.Collections.Generic.Queue[string]]::new([string[]]@('2', '', '0'))
        Mock Read-Host { $script:answers.Dequeue() }

        Show-KaanCliToolsMenu
        Should -Invoke Install-KaanApplication -Times 1 -Exactly -ParameterFilter { $PackageId -eq 'Tool.Two' }
    }
}
