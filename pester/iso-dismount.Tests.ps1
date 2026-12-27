#===========================================================================
# Tests - the verified source ISO does not stay mounted untracked
#===========================================================================
# Get-DiskImage and Dismount-DiskImage are mocked; no image is mounted or dismounted.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Invoke-WinUtilISO.ps1")
    function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
}

Describe "Dismount-WinUtilTrackedISO" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{ Win11ISOImagePath = 'D:\iso\Win11.iso' })
        Mock Write-WinUtilISOLog { }
        Mock Dismount-DiskImage { }
    }

    AfterEach { Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue }

    It "dismounts the tracked image while it is attached and forgets it" {
        Mock Get-DiskImage { [pscustomobject]@{ Attached = $true } }

        Dismount-WinUtilTrackedISO

        Should -Invoke Dismount-DiskImage -Times 1 -Exactly -ParameterFilter { $ImagePath -eq 'D:\iso\Win11.iso' }
        $script:sync["Win11ISOImagePath"] | Should -BeNullOrEmpty
    }

    It "leaves an image alone that is no longer attached" {
        Mock Get-DiskImage { [pscustomobject]@{ Attached = $false } }

        Dismount-WinUtilTrackedISO

        Should -Invoke Dismount-DiskImage -Times 0 -Exactly
        $script:sync["Win11ISOImagePath"] | Should -BeNullOrEmpty
    }

    It "does nothing when no image is tracked" {
        $script:sync["Win11ISOImagePath"] = $null
        Mock Get-DiskImage { throw 'must not be read' }

        { Dismount-WinUtilTrackedISO } | Should -Not -Throw
        Should -Invoke Dismount-DiskImage -Times 0 -Exactly
    }
}

Describe "Where the tracked ISO is dismounted" {
    It "dismounts the earlier ISO before step 2 mounts a new one" {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot "functions\private\Invoke-WinUtilISO.ps1"), [ref]$null, [ref]$null)
        $verify = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Invoke-WinUtilISOMountAndVerify' }, $true)
        $calls = @($verify.FindAll({ param($node) $node -is [System.Management.Automation.Language.CommandAst] }, $true))
        $dismount = @($calls | Where-Object { $_.GetCommandName() -eq 'Dismount-WinUtilTrackedISO' })
        $mount = @($calls | Where-Object { $_.GetCommandName() -eq 'Mount-DiskImage' })

        $dismount.Count | Should -Be 1
        $dismount[0].Extent.StartOffset | Should -BeLessThan $mount[0].Extent.StartOffset
    }

    It "dismounts it when the window has closed, before the worker pool goes" {
        $source = [IO.File]::ReadAllText((Join-Path $script:repoRoot "scripts\main.ps1"))
        $dismountAt = $source.IndexOf('Dismount-WinUtilTrackedISO', [StringComparison]::Ordinal)

        $dismountAt | Should -BeGreaterThan $source.IndexOf('Wait-WinUtilRemainingWork', [StringComparison]::Ordinal)
        $dismountAt | Should -BeLessThan $source.LastIndexOf('Close-WinUtilRunspacePool', [StringComparison]::Ordinal)
    }
}
