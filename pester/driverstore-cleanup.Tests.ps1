#===========================================================================
# Tests - DriverManager's DriverStore cleanup keeps a way back
#===========================================================================
# Deleting a driver package cannot be undone by pnputil, so each package is
# exported first and a package whose export fails is left in place.
# pnputil is replaced by a function; nothing touches the machine.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $toolPath = Join-Path $script:repoRoot "tools\DriverManager.ps1"
    $dmFiles = @($toolPath)
    $dmModDir = Join-Path $script:repoRoot "tools\drivermanager"
    if (Test-Path -LiteralPath $dmModDir -PathType Container) {
        $dmFiles += @(Get-ChildItem -LiteralPath $dmModDir -Filter '*.ps1' -File | Sort-Object Name | ForEach-Object { $_.FullName })
    }
    $wanted = @('Invoke-DMDriverStoreCleanup', 'New-DMMap', 'Limit-DMText')
    foreach ($filePath in $dmFiles) {
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($filePath, [ref]$tokens, [ref]$errors)
        foreach ($definition in $ast.EndBlock.Statements | Where-Object {
                $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $wanted -contains $_.Name }) {
            . ([scriptblock]::Create($definition.Extent.Text))
        }
    }

    function Write-DMOut { param($Text, $Kind); $null = $Kind;  $script:out.Add([string]$Text) }
    function Write-DMLog { param($Level, $Action, $Driver, $Version, $Source, $Result, $ErrorText, [switch]$Quiet); $null = $Level, $Action, $Driver, $Version, $Source, $ErrorText, $Quiet;  $script:log.Add([string]$Result) }
    function Read-DMTypedConfirm { param($Prompt); $null = $Prompt;  $true }
    function Get-DMPnpUtilPath { 'Invoke-FakePnpUtil' }
    function Get-DMDriverStorePackages {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
        param([switch]$Refresh); $null = $Refresh;
        [pscustomobject]@{ Success = $true; Packages = @($script:store | ForEach-Object { [pscustomobject]@{ PublishedName = $_ } }) }
    }
    function Invoke-FakePnpUtil {
        $script:calls.Add(($args -join ' '))
        switch ($args[0]) {
            '/export-driver' {
                if ($script:failExport -contains $args[1]) { $global:LASTEXITCODE = 5; return 'Access denied' }
                Set-Content -LiteralPath (Join-Path $args[2] 'pkg.inf') -Value '[Version]'
                $global:LASTEXITCODE = 0
            }
            '/delete-driver' {
                $name = $args[1]
                $script:store = @($script:store | Where-Object { $_ -ne $name })
                $global:LASTEXITCODE = 0
            }
        }
    }
}

Describe "Invoke-DMDriverStoreCleanup" {
    BeforeEach {
        $script:BaseDir = Join-Path $TestDrive ([guid]::NewGuid())
        $script:StateDir = $script:BaseDir
        $script:RunStamp = '20260929-010203'
        $script:Opt = @{ DryRun = $false; IsAdmin = $true; Unattended = $false; Interactive = $true }
        $script:Cache = @{ DriverStoreAnalysis = 'stale' }
        $script:out = [System.Collections.Generic.List[string]]::new()
        $script:log = [System.Collections.Generic.List[string]]::new()
        $script:calls = [System.Collections.Generic.List[string]]::new()
        $script:failExport = @()
        $script:store = @('oem10.inf', 'oem11.inf', 'oem12.inf')
        $script:analysis = [pscustomobject]@{ Candidates = @(
                [pscustomobject]@{ PublishedName = 'oem10.inf'; DriverVersion = '1.0' },
                [pscustomobject]@{ PublishedName = 'oem11.inf'; DriverVersion = '1.1' }) }
    }

    It "exports every package before deleting it and keeps the export" {
        Invoke-DMDriverStoreCleanup -Analysis $script:analysis

        $backupRoot = Join-Path $script:BaseDir 'DriverStoreBackup\20260929-010203'
        $script:calls[0] | Should -Be ('/export-driver oem10.inf ' + (Join-Path $backupRoot 'oem10.inf'))
        $script:calls[1] | Should -Be '/delete-driver oem10.inf'
        $script:calls[2] | Should -Be ('/export-driver oem11.inf ' + (Join-Path $backupRoot 'oem11.inf'))
        $script:calls[3] | Should -Be '/delete-driver oem11.inf'
        Test-Path -LiteralPath (Join-Path $backupRoot 'oem10.inf\pkg.inf') | Should -BeTrue
        Test-Path -LiteralPath (Join-Path $backupRoot 'oem11.inf\pkg.inf') | Should -BeTrue
        $script:store | Should -Be @('oem12.inf')
        ($script:out -join "`n") | Should -Match 'pnputil /add-driver'
    }

    It "does not delete a package whose export failed" {
        $script:failExport = @('oem10.inf')
        Invoke-DMDriverStoreCleanup -Analysis $script:analysis

        $script:calls | Should -Not -Contain '/delete-driver oem10.inf'
        $script:calls | Should -Contain '/delete-driver oem11.inf'
        $script:store | Should -Contain 'oem10.inf'
        ($script:log -join "`n") | Should -Match 'Yedeklenemedi'
    }

    It "does not delete when the export reported success but wrote no INF" {
        Mock Set-Content { }
        Invoke-DMDriverStoreCleanup -Analysis $script:analysis

        @($script:calls | Where-Object { $_ -like '/delete-driver*' }).Count | Should -Be 0
        $script:store.Count | Should -Be 3
        ($script:out -join "`n") | Should -Not -Match 'pnputil /add-driver'
    }

    It "neither exports nor deletes in DryRun" {
        $script:Opt.DryRun = $true
        Invoke-DMDriverStoreCleanup -Analysis $script:analysis

        $script:calls.Count | Should -Be 0
        Test-Path -LiteralPath (Join-Path $script:BaseDir 'DriverStoreBackup') | Should -BeFalse
    }
}
