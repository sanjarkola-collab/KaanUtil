#===========================================================================
# Tests - Functions
#===========================================================================

$functionRoot = Join-Path $PSScriptRoot "..\functions"
$functionCases = @(
    Get-ChildItem -Path $functionRoot -Filter *.ps1 -Recurse | ForEach-Object {
        @{
            Name = $_.Name
            Path = $_.FullName
        }
    }
)

Describe "Function source files" {
    foreach ($functionCase in $functionCases) {
        Context "Checking $($functionCase.Path)" {
            It "has no parser errors" -TestCases $functionCase {
                param([string]$Path)

                $tokens = $null
                $syntaxErrors = $null
                [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$syntaxErrors) | Out-Null

                if ($syntaxErrors.Count -ne 0) {
                    throw ($syntaxErrors | Out-String)
                }
            }

            It "defines top-level functions with approved verb-noun names" -TestCases $functionCase {
                param([string]$Path)

                $tokens = $null
                $syntaxErrors = $null
                $approvedVerbs = (Get-Verb).Verb
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$syntaxErrors)
                if ($syntaxErrors.Count -ne 0) {
                    throw ($syntaxErrors | Out-String)
                }

                $topLevelFunctions = @(
                    $ast.EndBlock.Statements |
                        Where-Object { $_ -is [System.Management.Automation.Language.FunctionDefinitionAst] }
                )

                if ($topLevelFunctions.Count -eq 0) {
                    throw "No top-level function was found in $Path."
                }

                foreach ($function in $topLevelFunctions) {
                    # Case-sensitive: an ignore-case match is culture-aware on Windows PowerShell
                    # 5.1, and under tr-TR 'I' lowers to a dotless i (U+0131) outside [a-z]
                    if ($function.Name -cnotmatch '^[A-Za-z]+-[A-Za-z0-9]+$') {
                        throw "Function '$($function.Name)' does not use Verb-Noun naming."
                    }

                    $verb = ($function.Name -split '-', 2)[0]
                    if ($approvedVerbs -notcontains $verb) {
                        throw "Function '$($function.Name)' does not use an approved PowerShell verb."
                    }
                }
            }

            It "is saved as UTF-8 with BOM when it contains non-ASCII characters" -TestCases $functionCase {
                param([string]$Path)

                # Windows PowerShell 5.1 reads a BOM-less file as ANSI: Turkish text turns into
                # mojibake whenever the file is dot-sourced (tests) or run directly
                $bytes = [IO.File]::ReadAllBytes($Path)
                $hasBom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
                if (-not $hasBom) {
                    # [regex]::IsMatch is case-sensitive; Should -Match is not, and under tr-TR
                    # its lowering turns every 'I' into a non-ASCII character
                    $byteText = [Text.Encoding]::GetEncoding(28591).GetString($bytes)
                    [regex]::IsMatch($byteText, '[^\x00-\x7F]') | Should -BeFalse -Because "$Path contains non-ASCII text and needs a UTF-8 BOM"
                }
            }

            It "imports without throwing" -TestCases $functionCase {
                param([string]$Path)

                try {
                    . $Path
                } catch {
                    throw "Failed to import ${Path}: $_"
                }
            }
        }
    }
}
