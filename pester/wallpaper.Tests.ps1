#===========================================================================
# Tests - Set-KaanWallpaper finds the bundled image inside a runspace
#===========================================================================
# The desktop is never changed: a stand-in KaanWallpaperNative records the call instead of
# SystemParametersInfo, and the registry writes are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanAssetPath.ps1")
    function Write-KaanUiLog { param($Message, $Level, $Component) }

    # The interface and job runspaces rebuild each function from its text, so $PSScriptRoot is
    # empty inside it; load it the same way
    $source = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Set-KaanWallpaper.ps1") -Raw
    . ([scriptblock]::Create($source))

    if (-not ("KaanWallpaperNative" -as [type])) {
        Add-Type -TypeDefinition 'public class KaanWallpaperNative { public static string LastPath; public static bool Apply(string path) { LastPath = path; return true; } }'
    }
    $script:previousSync = $global:sync
}

AfterAll { $global:sync = $script:previousSync }

Describe "Set-KaanWallpaper" {
    BeforeEach {
        $script:work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $global:sync = [hashtable]::Synchronized(@{ DryRun = $false; KaanRoot = $script:repoRoot; winutildir = $script:work })
        Mock Set-ItemProperty { } -ParameterFilter { $Path -eq 'HKCU:\Control Panel\Desktop' }
        [KaanWallpaperNative]::LastPath = $null
    }

    It "copies the bundled assets\wallpaper.jpg and applies it when built from text" {
        $target = Join-Path $script:work 'cache\wallpaper.jpg'

        Set-KaanWallpaper -Path $target | Should -BeTrue

        Test-Path -LiteralPath $target | Should -BeTrue
        (Get-FileHash -LiteralPath $target).Hash | Should -Be (Get-FileHash -LiteralPath (Join-Path $script:repoRoot 'assets\wallpaper.jpg')).Hash
        [KaanWallpaperNative]::LastPath | Should -Be $target
    }

    It "leaves the wallpaper alone when the previous one cannot be backed up" {
        # A file where the backups directory should be: the backup cannot be written
        $null = New-Item -ItemType Directory -Path $script:work -Force
        $null = New-Item -ItemType File -Path (Join-Path $script:work 'backups')
        $target = Join-Path $script:work 'cache\wallpaper.jpg'

        Set-KaanWallpaper -Path $target | Should -BeFalse

        [KaanWallpaperNative]::LastPath | Should -BeNullOrEmpty
        Should -Invoke Set-ItemProperty -Times 0 -Exactly -ParameterFilter { $Path -eq 'HKCU:\Control Panel\Desktop' }
    }
}
