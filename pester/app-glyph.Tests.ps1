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
    It "draws the card icon with New-KaanAppGlyph and asks no web server for one" {
        $text = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Initialize-InstallAppEntry.ps1") -Raw

        $text | Should -Match 'New-KaanAppGlyph -Name \$app\.content -Key \$appKey'
        $text | Should -Not -Match '\.Substring\(0,\s*1\)\.ToUpper\(\)'
        # The Google favicon Source sent 393 requests and stalled the interface thread
        $text | Should -Not -Match 'Windows\.Controls\.Image'
        $text | Should -Not -Match '\.Source\s*='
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
        function Get-WinUtilEntryToolTip { param($Description, $Key) "$Key" }
        function New-WinUtilFossBadge { New-Object Windows.Controls.Border }
        function Invoke-WPFSelectedCheckboxesUpdate { param($type, $checkboxName) }
        $script:previousSync = $global:sync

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

    AfterAll { $global:sync = $script:previousSync }

    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{
            Form = [pscustomobject]@{ Resources = @{} }
            selectedApps = [System.Collections.Generic.List[string]]::new()
            configs = @{ applicationsHashtable = @{
                    'WPFInstallchrome' = [pscustomobject]@{ content = 'Google Chrome'; description = 'Browser'; link = 'https://www.google.com/chrome/'; foss = $false }
                    'WPFInstallbrave'  = [pscustomobject]@{ content = 'Brave'; description = 'Browser'; link = 'https://brave.com/'; foss = $true }
                } }
        })
    }

    It "puts a local monogram tile on a card that has a website, and no Image" {
        $panel = New-Object Windows.Controls.WrapPanel

        $checkBox = Initialize-InstallAppEntry -TargetElement $panel -appKey 'WPFInstallchrome'

        $checkBox | Should -BeOfType [Windows.Controls.CheckBox]
        $elements = @(Get-CardElement -Root $panel.Children[0])
        @($elements | Where-Object { $_ -is [Windows.Controls.Image] }).Count | Should -Be 0
        @($elements | Where-Object { $_ -is [Windows.Controls.TextBlock] -and $_.Text -eq 'GC' }).Count | Should -Be 1
    }

    It "shares one frozen brush between cards of the same color" {
        $panel = New-Object Windows.Controls.WrapPanel
        $null = Initialize-InstallAppEntry -TargetElement $panel -appKey 'WPFInstallchrome'
        $null = Initialize-InstallAppEntry -TargetElement $panel -appKey 'WPFInstallchrome'

        $tiles = @(foreach ($card in $panel.Children) { Get-CardElement -Root $card | Where-Object { $_ -is [Windows.Controls.Border] -and $_.Child -is [Windows.Controls.TextBlock] -and $_.Child.Text -eq 'GC' } })
        $tiles.Count | Should -Be 2
        [object]::ReferenceEquals($tiles[0].Background, $tiles[1].Background) | Should -BeTrue
        $tiles[0].Background.IsFrozen | Should -BeTrue
    }
}
