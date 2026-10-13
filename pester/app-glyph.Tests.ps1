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
    It "takes the card's fallback text from Get-KaanAppGlyphText, not from Substring/ToUpper" {
        $text = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Initialize-InstallAppEntry.ps1") -Raw

        $text | Should -Match '\$fallback\.Text\s*=\s*Get-KaanAppGlyphText\s+-Name\s+\$app\.content'
        $text | Should -Not -Match '\.Substring\(0,\s*1\)\.ToUpper\(\)'
    }
}
