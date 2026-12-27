#===========================================================================
# Tests - files the elevated app writes and then runs live in a hardened folder (O1)
#===========================================================================
# %TEMP% and %LOCALAPPDATA% belong to the same user's non-elevated processes; a script checked
# there and then started elevated could be swapped in between.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanSecureStagingDirectory.ps1")
    function Set-KaanSecureDirectory { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Component, [switch]$DryRun); $null = $Path, $Component, $DryRun;  $true }
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    $script:previousProgramData = $env:ProgramData
}

AfterAll { $env:ProgramData = $script:previousProgramData }

Describe "Get-KaanSecureStagingDirectory" {
    BeforeEach {
        $env:ProgramData = Join-Path $TestDrive 'ProgramData'
        Mock Write-KaanUiLog { }
    }

    It "returns the hardened folder under ProgramData\KaanToolbox" {
        Mock Set-KaanSecureDirectory { $true }

        Get-KaanSecureStagingDirectory -Name 'bin' | Should -Be (Join-Path $env:ProgramData 'KaanToolbox\bin')
        Get-KaanSecureStagingDirectory | Should -Be (Join-Path $env:ProgramData 'KaanToolbox\staging')
        Should -Invoke Set-KaanSecureDirectory -Times 1 -Exactly -ParameterFilter { $Path -eq (Join-Path $env:ProgramData 'KaanToolbox\bin') }
    }

    It "returns nothing when the folder cannot be hardened, so nothing is run from it" {
        Mock Set-KaanSecureDirectory { $false }

        Get-KaanSecureStagingDirectory -Name 'staging' | Should -BeNullOrEmpty
        Should -Invoke Write-KaanUiLog -Times 1 -Exactly -ParameterFilter { $Level -eq 'ERROR' }
    }

    It "accepts only its own folder names" {
        { Get-KaanSecureStagingDirectory -Name '..\..\Windows' } | Should -Throw
        Mock Set-KaanSecureDirectory { $true }
        Get-KaanSecureStagingDirectory -Name 'PackageCache' | Should -Be (Join-Path $env:ProgramData 'KaanToolbox\PackageCache')
    }

    It "gives each -Unique call a subfolder of its own inside the hardened folder" {
        Mock Set-KaanSecureDirectory { $null = New-Item -ItemType Directory -Path $Path -Force; $true }

        $first = Get-KaanSecureStagingDirectory -Name 'staging' -Unique
        $second = Get-KaanSecureStagingDirectory -Name 'staging' -Unique

        $first | Should -Not -Be $second
        Split-Path -Parent $first | Should -Be (Join-Path $env:ProgramData 'KaanToolbox\staging')
        Test-Path -LiteralPath $first -PathType Container | Should -BeTrue
        Test-Path -LiteralPath $second -PathType Container | Should -BeTrue
    }
}

Describe "Clear-KaanPackageCache" {
    BeforeAll {
        . (Join-Path $script:repoRoot "functions\private\Invoke-KaanPackageCache.ps1")
        function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
        $script:previousLocalAppData = $env:LOCALAPPDATA
    }

    AfterAll { $env:LOCALAPPDATA = $script:previousLocalAppData }

    It "clears the hardened cache and the old one under LOCALAPPDATA" {
        $env:ProgramData = Join-Path $TestDrive 'pd-clear'
        $env:LOCALAPPDATA = Join-Path $TestDrive 'lad-clear'
        $hardened = Join-Path $env:ProgramData 'KaanToolbox\PackageCache\app'
        $legacy = Join-Path $env:LOCALAPPDATA 'KaanUtil\PackageCache\app'
        foreach ($folder in $hardened, $legacy) {
            $null = New-Item -ItemType Directory -Path $folder -Force
            [IO.File]::WriteAllText((Join-Path $folder 'setup.exe'), 'x')
        }

        Clear-KaanPackageCache | Should -BeTrue

        Test-Path -LiteralPath (Join-Path $env:ProgramData 'KaanToolbox\PackageCache') | Should -BeFalse
        Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'KaanUtil\PackageCache') | Should -BeFalse
    }

    It "the cache root is the hardened folder, and no cache is used without it" {
        Mock Get-KaanSecureStagingDirectory { $null }

        Get-KaanPackageCacheRoot | Should -BeNullOrEmpty
        Should -Invoke Get-KaanSecureStagingDirectory -Times 1 -Exactly -ParameterFilter { $Name -eq 'PackageCache' }
    }
}

Describe "Scripts started elevated are staged in the hardened folder" {
    It "<File> stages in Get-KaanSecureStagingDirectory and no longer in the user's temp folder" -ForEach @(
        @{ File = 'functions\public\Install-KaanUpstreamTool.ps1'; Variable = 'tempPath' }
        @{ File = 'functions\private\Install-WinUtilScoop.ps1'; Variable = 'installerPath' }
    ) {
        $text = Get-Content -LiteralPath (Join-Path $script:repoRoot $File) -Raw
        $text | Should -Match 'Get-KaanSecureStagingDirectory -Name ''staging'''
        $text | Should -Match ('\${0} = Join-Path \$stagingDirectory' -f $Variable)
        $text | Should -Not -Match ('\${0} = Join-Path \(\[IO\.Path\]::GetTempPath\(\)\)' -f $Variable)
        # Without the folder nothing is downloaded or run
        $text | Should -Match '(?s)if \(\[string\]::IsNullOrWhiteSpace\(\$stagingDirectory\)\) \{.{0,250}return'
    }

    It "GoodbyeDPI is downloaded and extracted in its own hardened subfolder, removed afterwards" {
        $text = Get-Content -LiteralPath (Join-Path $script:repoRoot 'functions\public\Install-KaanGoodbyeDpi.ps1') -Raw -Encoding UTF8
        $text | Should -Match '\$stagingDirectory = Get-KaanSecureStagingDirectory -Name ''staging'' -Unique'
        $text | Should -Match '\$tempZip = Join-Path \$stagingDirectory'
        $text | Should -Match '\$tempDir = Join-Path \$stagingDirectory'
        $text | Should -Not -Match 'GetTempPath'
        $text | Should -Match 'Remove-Item -LiteralPath \$stagingDirectory -Recurse -Force'
    }

    It "the Office setup is downloaded in a hardened subfolder, not under LOCALAPPDATA" {
        $text = Get-Content -LiteralPath (Join-Path $script:repoRoot 'functions\public\Install-KaanOfficeC2R.ps1') -Raw -Encoding UTF8
        $text | Should -Match '\$workDir = Get-KaanSecureStagingDirectory -Name ''staging'' -Unique'
        $text | Should -Not -Match '\$env:LOCALAPPDATA "KaanUtil\\Office"'
        $text | Should -Match '(?s)\} finally \{\s*Remove-Item -LiteralPath \$workDir -Recurse -Force'
    }
}
