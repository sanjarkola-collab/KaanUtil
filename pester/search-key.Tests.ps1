#===========================================================================
# Tests - ConvertTo-WinUtilSearchKey (diacritic- and case-insensitive search text)
#===========================================================================
# Turkish letters are written as [char] codes so the file stays ASCII and reads the same under
# every code page.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\ConvertTo-WinUtilSearchKey.ps1")
}

Describe "ConvertTo-WinUtilSearchKey" {
    It "folds every Turkish letter to its plain base in lower case" {
        # C-cedilla G-breve dotted-I O-umlaut S-cedilla U-umlaut, then their lower-case forms and dotless i
        $upper = "$([char]0x00C7)$([char]0x011E)$([char]0x0130)$([char]0x00D6)$([char]0x015E)$([char]0x00DC)"
        $lower = "$([char]0x00E7)$([char]0x011F)i$([char]0x00F6)$([char]0x015F)$([char]0x00FC)$([char]0x0131)"

        ConvertTo-WinUtilSearchKey $upper | Should -BeExactly "cgiosu"
        ConvertTo-WinUtilSearchKey $lower | Should -BeExactly "cgiosui"
    }

    It "folds a capital I to a dotted i even when the current culture is Turkish" {
        $previousCulture = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo("tr-TR")
            ConvertTo-WinUtilSearchKey "ISO" | Should -BeExactly "iso"
            ConvertTo-WinUtilSearchKey "WINDOWS" | Should -BeExactly "windows"
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $previousCulture
        }
    }

    It "keeps every character that is not a letter, so literal searches still work" {
        ConvertTo-WinUtilSearchKey "C++ (x64) *v2*" | Should -BeExactly "c++ (x64) *v2*"
    }

    It "returns an empty string for null or empty input" {
        ConvertTo-WinUtilSearchKey $null | Should -BeExactly ""
        ConvertTo-WinUtilSearchKey "" | Should -BeExactly ""
    }

    It "gives the same key for the plain and the Turkish spelling of a label" {
        $turkish = ConvertTo-WinUtilSearchKey "G$([char]0x00F6)rev $([char]0x00C7)ubu$([char]0x011F)u"
        $plain = ConvertTo-WinUtilSearchKey "Gorev Cubugu"

        $turkish | Should -BeExactly $plain
    }
}
