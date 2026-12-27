#===========================================================================
# Tests - Set-KaanWallpaper finds the bundled image inside a runspace
#===========================================================================
# The desktop is never changed: a stand-in KaanWallpaperNative records the call instead of
# SystemParametersInfo, and the registry writes are stubbed.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanAssetPath.ps1")
    function Write-KaanUiLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }

    # The interface and job runspaces rebuild each function from its text, so $PSScriptRoot is
    # empty inside it; load it the same way
    $source = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Set-KaanWallpaper.ps1") -Raw
    . ([scriptblock]::Create($source))

    if (-not ("KaanWallpaperNative" -as [type])) {
        Add-Type -TypeDefinition 'public class KaanWallpaperNative { public static string LastPath; public static bool Apply(string path) { LastPath = path; return true; } }'
    }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Set-KaanWallpaper" {
    BeforeEach {
        $script:work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; KaanRoot = $script:repoRoot; winutildir = $script:work }))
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

Describe "Set-KaanWallpaper and Reset-KaanWallpaper original state" {
    BeforeEach {
        $script:work = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ DryRun = $false; KaanRoot = $script:repoRoot; winutildir = $script:work }))
        $script:stateFile = Join-Path $script:work 'backups\Wallpaper_original.json'
        $script:previousImage = Join-Path $script:work 'previous.jpg'
        $null = New-Item -ItemType Directory -Path (Join-Path $script:work 'backups') -Force
        Set-Content -LiteralPath $script:previousImage -Value 'x'
        Mock Set-ItemProperty { } -ParameterFilter { $Path -eq 'HKCU:\Control Panel\Desktop' }
        [KaanWallpaperNative]::LastPath = $null
    }

    # Set-KaanWallpaper writes WallpaperStyle and TileWallpaper too; only Wallpaper was saved
    It "backs up the style and tiling along with the image" {
        Remove-Item -LiteralPath $script:stateFile -ErrorAction SilentlyContinue
        Mock Get-ItemProperty {
            [pscustomobject]@{ Wallpaper = $script:previousImage; WallpaperStyle = '2'; TileWallpaper = '1' }
        } -ParameterFilter { $Path -eq 'HKCU:\Control Panel\Desktop' }

        Set-KaanWallpaper -Path (Join-Path $script:work 'cache\wallpaper.jpg') | Should -BeTrue

        $saved = Get-Content -LiteralPath $script:stateFile -Raw | ConvertFrom-Json
        $saved.Wallpaper | Should -Be $script:previousImage
        $saved.WallpaperStyle | Should -Be '2'
        $saved.TileWallpaper | Should -Be '1'
    }

    It "restores the style and tiling before applying the previous image" {
        [pscustomobject]@{ Wallpaper = $script:previousImage; WallpaperStyle = '2'; TileWallpaper = '1' } |
            ConvertTo-Json | Set-Content -LiteralPath $script:stateFile -Encoding UTF8

        Reset-KaanWallpaper | Should -BeTrue

        Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'WallpaperStyle' -and $Value -eq '2' }
        Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'TileWallpaper' -and $Value -eq '1' }
        Should -Invoke Set-ItemProperty -Times 1 -Exactly -ParameterFilter { $Name -eq 'Wallpaper' -and $Value -eq $script:previousImage }
        [KaanWallpaperNative]::LastPath | Should -Be $script:previousImage
    }

    It "leaves the style and tiling alone with a backup that holds only the image" {
        [pscustomobject]@{ Wallpaper = $script:previousImage } | ConvertTo-Json | Set-Content -LiteralPath $script:stateFile -Encoding UTF8

        Reset-KaanWallpaper | Should -BeTrue

        Should -Invoke Set-ItemProperty -Times 0 -Exactly -ParameterFilter { $Name -in @('WallpaperStyle', 'TileWallpaper') }
        [KaanWallpaperNative]::LastPath | Should -Be $script:previousImage
    }

    # After a restart the type is not loaded; the undo used to report success without applying
    It "reports failure, not success, when the native helper cannot be loaded" {
        [pscustomobject]@{ Wallpaper = $script:previousImage } | ConvertTo-Json | Set-Content -LiteralPath $script:stateFile -Encoding UTF8
        Mock Initialize-KaanWallpaperNative { $false }

        Reset-KaanWallpaper | Should -BeFalse

        Should -Invoke Initialize-KaanWallpaperNative -Times 1 -Exactly
        [KaanWallpaperNative]::LastPath | Should -BeNullOrEmpty
    }
}
