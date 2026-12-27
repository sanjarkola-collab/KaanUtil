#===========================================================================
# Tests - app card monogram (Get-KaanAppGlyphText) and its use by the install tab
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\New-KaanAppGlyph.ps1")
}

Describe "Get-KaanAppGlyphText" {
    It "gives '?' for the name '<Name>' instead of throwing" -TestCases @(
        @{ Name = '' }
        @{ Name = '.' }
        @{ Name = '   ' }
        @{ Name = $null }
    ) {
        Get-KaanAppGlyphText -Name $Name | Should -BeExactly '?'
    }

    It "upper-cases invariantly under tr-TR: '<Name>' gives '<Glyph>'" -TestCases @(
        @{ Name = 'iTunes'; Glyph = 'IT' }
        @{ Name = 'iPerf3'; Glyph = 'IP' }
        @{ Name = '.NET Desktop Runtime'; Glyph = 'ND' }
    ) {
        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            Get-KaanAppGlyphText -Name $Name | Should -BeExactly $Glyph
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
        }
    }
}

Describe "Initialize-InstallAppEntry monogram" {
    It "draws the shipped logo or a New-KaanAppGlyph tile and asks no web server for one" {
        $text = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Initialize-InstallAppEntry.ps1") -Raw

        $text | Should -Match 'Get-KaanAppProductIconSource -Key \$appKey .*-LocalOnly'
        $text | Should -Match 'New-KaanAppGlyph -Name \$app\.content -Key \$appKey'
        $text | Should -Not -Match '\.Substring\(0,\s*1\)\.ToUpper\(\)'
        # The Google favicon Source sent 393 requests and stalled the interface thread
        $text | Should -Not -Match '\.Source\s*=\s*"https?:'
    }

    It "has no remote icon address anywhere in the shipped code" {
        $hits = foreach ($file in Get-ChildItem -LiteralPath (Join-Path $script:repoRoot 'functions'), (Join-Path $script:repoRoot 'scripts'), (Join-Path $script:repoRoot 'xaml') -Recurse -File) {
            Select-String -LiteralPath $file.FullName -Pattern 's2/favicons\?', 'icon\.horse', 'logo\.clearbit' -SimpleMatch:$false |
                Where-Object { $_.Line.TrimStart() -notmatch '^#|^https://www\.google\.com/s2/favicons\?sz=64&domain_url=<' }
        }
        @($hits | ForEach-Object { "$($_.Path):$($_.LineNumber)" }) | Should -BeNullOrEmpty
    }
}

Describe "Initialize-InstallAppEntry card" {
    BeforeAll {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        . (Join-Path $script:repoRoot "functions\private\Initialize-InstallAppEntry.ps1")
        . (Join-Path $script:repoRoot "functions\private\Get-WinUtilAppEntryHandlers.ps1")
        # Loaded without $PSScriptRoot, so only the test's own icon folder is searched, not the repo's
        . ([scriptblock]::Create([IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\private\Get-KaanAppProductIconSource.ps1"))))
        function Get-WinUtilEntryToolTip { param($Description, $Key) $null = $Description; "$Key" }
        function New-WinUtilFossBadge { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param() New-Object Windows.Controls.Border }
        function Invoke-WPFSelectedCheckboxesUpdate { param($type, $checkboxName) $null = $type, $checkboxName }
        function Get-KaanAppShortcutIconSource { param($Name, $Key, $Winget) $null = $Name, $Key, $Winget }
        $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)

        $script:kaanRoot = Join-Path $TestDrive 'kaanroot'
        $iconFolder = Join-Path $script:kaanRoot 'assets\icons'
        $null = New-Item -ItemType Directory -Path $iconFolder -Force
        # A real 4x4 PNG, the way the shipped logos are stored
        $bitmap = [System.Windows.Media.Imaging.WriteableBitmap]::new(4, 4, 96, 96, [System.Windows.Media.PixelFormats]::Bgra32, $null)
        $encoder = [System.Windows.Media.Imaging.PngBitmapEncoder]::new()
        $encoder.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
        $script:logoPath = Join-Path $iconFolder 'kaantesticon.png'
        $stream = [IO.File]::Create($script:logoPath)
        try { $encoder.Save($stream) } finally { $stream.Dispose() }

        # Every element under a card, by the logical tree
        function Get-CardElement {
            param($Root)
            $pending = [System.Collections.Generic.Queue[object]]::new()
            $pending.Enqueue($Root)
            while ($pending.Count -gt 0) {
                $node = $pending.Dequeue()
                $node
                if ($node -is [System.Windows.DependencyObject]) {
                    foreach ($child in [System.Windows.LogicalTreeHelper]::GetChildren($node)) { $pending.Enqueue($child) }
                }
            }
        }
    }

    AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

    BeforeEach {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            Form = [pscustomobject]@{ Resources = @{} }
            KaanRoot = $script:kaanRoot
            selectedApps = [System.Collections.Generic.List[string]]::new()
            configs = @{ applicationsHashtable = @{
                    'WPFInstallkaantesticon' = [pscustomobject]@{ content = 'Kaan Logo App'; description = 'Has a shipped logo'; link = 'https://example.com/'; foss = $false }
                    'WPFInstallkaantestapp'  = [pscustomobject]@{ content = 'Kaan Test App'; description = 'No shipped logo'; link = 'https://example.org/'; foss = $true }
                } }
        }))
        # Fresh lookup state; the working folder holds no assets\icons of its own
        $script:KaanAppProductIconCache = $null
        $script:KaanAppIconDirs = $null
        Push-Location -LiteralPath $TestDrive
    }

    AfterEach { Pop-Location }

    It "puts the shipped product logo on a card, as a frozen bitmap read from disk" {
        $panel = New-Object Windows.Controls.WrapPanel

        $checkBox = Initialize-InstallAppEntry -TargetElement $panel -appKey 'WPFInstallkaantesticon'

        $checkBox | Should -BeOfType [Windows.Controls.CheckBox]
        $images = @(Get-CardElement -Root $panel.Children[0] | Where-Object { $_ -is [Windows.Controls.Image] })
        $images.Count | Should -Be 1
        $images[0].Source | Should -BeOfType [System.Windows.Media.Imaging.BitmapImage]
        $images[0].Source.IsFrozen | Should -BeTrue
        $images[0].Source.UriSource.IsFile | Should -BeTrue
        $images[0].Source.UriSource.LocalPath | Should -Be $script:logoPath
    }

    It "puts a local monogram tile on a card whose app has no shipped logo, and no Image" {
        $panel = New-Object Windows.Controls.WrapPanel

        $null = Initialize-InstallAppEntry -TargetElement $panel -appKey 'WPFInstallkaantestapp'

        $elements = @(Get-CardElement -Root $panel.Children[0])
        @($elements | Where-Object { $_ -is [Windows.Controls.Image] }).Count | Should -Be 0
        @($elements | Where-Object { $_ -is [Windows.Controls.TextBlock] -and $_.Text -eq 'KT' }).Count | Should -Be 1
    }

    It "shares one frozen brush between cards of the same color" {
        $panel = New-Object Windows.Controls.WrapPanel
        $null = Initialize-InstallAppEntry -TargetElement $panel -appKey 'WPFInstallkaantestapp'
        $null = Initialize-InstallAppEntry -TargetElement $panel -appKey 'WPFInstallkaantestapp'

        $tiles = @(foreach ($card in $panel.Children) { Get-CardElement -Root $card | Where-Object { $_ -is [Windows.Controls.Border] -and $_.Child -is [Windows.Controls.TextBlock] -and $_.Child.Text -eq 'KT' } })
        $tiles.Count | Should -Be 2
        [object]::ReferenceEquals($tiles[0].Background, $tiles[1].Background) | Should -BeTrue
        $tiles[0].Background.IsFrozen | Should -BeTrue
    }

    It "never scans installed shortcuts for a card, and reads the icon folder in place without copying it" {
        Mock Get-KaanAppShortcutIconSource { throw 'must not scan shortcuts on the interface thread' }
        Mock Initialize-KaanAppIconBundle { }

        Get-KaanAppProductIconSource -Key 'WPFInstallkaantestapp' -Name 'Kaan Test App' -LocalOnly | Should -BeNullOrEmpty
        Get-KaanAppProductIconSource -Key 'WPFInstallkaantesticon' -LocalOnly | Should -Not -BeNullOrEmpty

        Should -Invoke Get-KaanAppShortcutIconSource -Times 0 -Exactly
        Should -Invoke Initialize-KaanAppIconBundle -Times 0 -Exactly
    }

    It "unpacks the icon bundle only when no icon folder can be read in place" {
        $sync.KaanRoot = Join-Path $TestDrive 'empty-root'
        Mock Initialize-KaanAppIconBundle { }

        $null = Get-KaanAppProductIconSource -Key 'WPFInstallkaantestapp' -LocalOnly

        Should -Invoke Initialize-KaanAppIconBundle -Times 1 -Exactly
    }
}

Describe "Application catalog fallback glyphs for entries without shipped PNGs" {
    It "generates valid tr-TR-safe monogram tiles for every catalog app lacking an assets/icons PNG" {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
        $appsPath = Join-Path $script:repoRoot "config\applications.json"
        $iconsDir = Join-Path $script:repoRoot "assets\icons"
        $apps = Get-Content -LiteralPath $appsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $iconSet = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]@(Get-ChildItem -LiteralPath $iconsDir -Filter '*.png' -File | ForEach-Object { $_.BaseName }),
            [StringComparer]::OrdinalIgnoreCase
        )
        $missingKeys = @($apps.PSObject.Properties | Where-Object { $_.Name -notlike '_*' -and -not $iconSet.Contains($_.Name) } | ForEach-Object { $_.Name })
        $sampleKeys = @('opencode', 'syncthing', 'synctrayzor', 'fileconverter', 'pstools', 'nextdns', 'nextdnscli', 'yogadns')
        $keysToTest = @($missingKeys + $sampleKeys | Where-Object { $null -ne $apps.PSObject.Properties[$_] } | Sort-Object -Unique)
        $keysToTest.Count | Should -BeGreaterOrEqual $sampleKeys.Count

        $savedCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            foreach ($k in $keysToTest) {
                $app = $apps.$k
                $glyphText = Get-KaanAppGlyphText -Name $app.content
                $glyphText | Should -Match '^(?-i)[A-Z0-9]{1,2}$'
                $colorHex = Get-KaanAppGlyphColor -Key $k
                $colorHex | Should -Match '^#[0-9A-Fa-f]{6}$'
                $tile = New-KaanAppGlyph -Name $app.content -Key $k
                $tile | Should -BeOfType [Windows.Controls.Border]
                $tile.Background.IsFrozen | Should -BeTrue
                $tile.Child | Should -BeOfType [Windows.Controls.TextBlock]
                $tile.Child.Text | Should -BeExactly $glyphText
            }
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $savedCulture
        }
    }
}
