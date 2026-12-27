#===========================================================================
# Tests - App product icons resolve their root from $sync.KaanRoot
#===========================================================================
# The functions used to read $script:KaanRoot, which nothing assigns, so product icons were only
# found when the working directory happened to be the repository.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    Add-Type -AssemblyName PresentationCore, WindowsBase -ErrorAction SilentlyContinue

    # The interface and job runspaces rebuild each function from its text, so $PSScriptRoot is
    # empty inside it; load it the same way
    $source = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Get-KaanAppProductIconSource.ps1") -Raw
    . ([scriptblock]::Create($source))

    $script:pngBytes = [Convert]::FromBase64String("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==")
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
    $script:previousLocalAppData = $env:LOCALAPPDATA
    $script:previousLocation = (Get-Location).Path
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync)
    $env:LOCALAPPDATA = $script:previousLocalAppData
    Set-Location -LiteralPath $script:previousLocation
}

Describe "App product icon lookup" {
    BeforeEach {
        $script:work = Join-Path $TestDrive ([guid]::NewGuid().ToString("N"))
        $script:fakeRoot = Join-Path $script:work "root"
        $script:elsewhere = Join-Path $script:work "elsewhere"
        New-Item -ItemType Directory -Path (Join-Path $script:fakeRoot "assets\icons"), $script:elsewhere -Force | Out-Null
        $env:LOCALAPPDATA = Join-Path $script:work "localappdata"
        # Not the repository: only $sync.KaanRoot can lead to the icons
        Set-Location -LiteralPath $script:elsewhere
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ KaanRoot = $script:fakeRoot }))
    }

    It "copies assets\icons from `$sync.KaanRoot into the icon cache" {
        [IO.File]::WriteAllBytes((Join-Path $script:fakeRoot "assets\icons\alpha.png"), $script:pngBytes)

        Initialize-KaanAppIconBundle

        Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA "KaanToolbox\cache\icons\alpha.png") -PathType Leaf | Should -BeTrue
    }

    It "extracts assets\icons.zip from `$sync.KaanRoot when there is no icons folder" {
        Remove-Item -LiteralPath (Join-Path $script:fakeRoot "assets\icons") -Recurse -Force
        $staging = Join-Path $script:work "staging"
        New-Item -ItemType Directory -Path $staging -Force | Out-Null
        [IO.File]::WriteAllBytes((Join-Path $staging "gamma.png"), $script:pngBytes)
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::CreateFromDirectory($staging, (Join-Path $script:fakeRoot "assets\icons.zip"))

        Initialize-KaanAppIconBundle

        Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA "KaanToolbox\cache\icons\gamma.png") -PathType Leaf | Should -BeTrue
    }

    It "returns a frozen bitmap for an icon that only exists under `$sync.KaanRoot" {
        [IO.File]::WriteAllBytes((Join-Path $script:fakeRoot "assets\icons\beta.png"), $script:pngBytes)
        Mock Initialize-KaanAppIconBundle { }

        $icon = Get-KaanAppProductIconSource -Key "WPFInstallbeta"

        $icon | Should -Not -BeNullOrEmpty
        $icon | Should -BeOfType ([System.Windows.Media.Imaging.BitmapImage])
        $icon.IsFrozen | Should -BeTrue
    }
}
