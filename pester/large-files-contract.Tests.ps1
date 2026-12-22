#===========================================================================
# Tests - Large File Structural & Dual-Engine Contracts
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:windowsPowerShell = (Get-Command -Name 'powershell.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
}

Describe "Large file structural contracts" {
    It "keeps assets/KaanProfile.ps1 UTF-8 BOM + CRLF, 0 AST errors in PS 5.1/7+, >= 8 regions, and core commands" {
        $path = Join-Path $script:repoRoot 'assets\KaanProfile.ps1'
        $bytes = [IO.File]::ReadAllBytes($path)
        ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeTrue
        $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
        [regex]::IsMatch($text, '(?<!\r)\n|\r(?!\n)') | Should -BeFalse

        $regions = [regex]::Matches($text, '(?m)^\s*#region\s+')
        $regions.Count | Should -BeGreaterOrEqual 8

        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
        @($errors).Count | Should -Be 0

        $fnNames = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]@($ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true) | ForEach-Object { $_.Name }),
            [StringComparer]::OrdinalIgnoreCase
        )
        foreach ($expected in @('global:guncelle', 'global:dnsleaktest', 'global:hiz-capraz', 'global:dpi-baslat', 'global:dpi-durdur')) {
            $fnNames.Contains($expected) | Should -BeTrue -Because "KaanProfile.ps1 must define $expected"
        }

        if ($script:windowsPowerShell) {
            $out = & $script:windowsPowerShell -NoLogo -NoProfile -NonInteractive -Command "`$e = `$null; [void][System.Management.Automation.Language.Parser]::ParseFile('$($path.Replace("'", "''"))', [ref]`$null, [ref]`$e); @(`$e).Count"
            [int]($out | Select-Object -Last 1) | Should -Be 0
        }
    }

    It "keeps tools/DriverManager.ps1 and its tools/drivermanager/*.ps1 modules UTF-8 BOM + CRLF, 0 AST errors in PS 5.1/7+, >= 15 regions, and core entrypoints" {
        $path = Join-Path $script:repoRoot 'tools\DriverManager.ps1'
        $modDir = Join-Path $script:repoRoot 'tools\drivermanager'
        $dmFiles = @((Get-Item -LiteralPath $path)) + @(Get-ChildItem -LiteralPath $modDir -Filter '*.ps1' -File | Sort-Object Name)
        $dmFiles.Count | Should -BeGreaterOrEqual 6

        $allTextBuilder = New-Object System.Text.StringBuilder
        $fnNames = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        foreach ($f in $dmFiles) {
            $bytes = [IO.File]::ReadAllBytes($f.FullName)
            ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeTrue -Because "$($f.Name) must have UTF-8 BOM"
            $text = [IO.File]::ReadAllText($f.FullName, [Text.Encoding]::UTF8)
            [regex]::IsMatch($text, '(?<!\r)\n|\r(?!\n)') | Should -BeFalse -Because "$($f.Name) must use CRLF"
            [void]$allTextBuilder.AppendLine($text)

            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
            @($errors).Count | Should -Be 0 -Because "$($f.Name) must have 0 AST errors"
            foreach ($fn in $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $true)) {
                [void]$fnNames.Add($fn.Name)
            }

            if ($script:windowsPowerShell) {
                $out = & $script:windowsPowerShell -NoLogo -NoProfile -NonInteractive -Command "`$e = `$null; [void][System.Management.Automation.Language.Parser]::ParseFile('$($f.FullName.Replace("'", "''"))', [ref]`$null, [ref]`$e); @(`$e).Count"
                [int]($out | Select-Object -Last 1) | Should -Be 0 -Because "$($f.Name) must parse in PS 5.1"
            }
        }

        $regions = [regex]::Matches($allTextBuilder.ToString(), '(?m)^\s*#region\s+')
        $regions.Count | Should -BeGreaterOrEqual 15

        foreach ($expected in @('Start-DMDriverManager', 'Start-DMMenu')) {
            $fnNames.Contains($expected) | Should -BeTrue -Because "DriverManager modules must define $expected"
        }
    }

    It "keeps xaml/inputXML.xaml section-commented, strict XML valid, and WPF XamlReader loadable" {
        $xamlPath = Join-Path $script:repoRoot 'xaml\inputXML.xaml'
        $text = [IO.File]::ReadAllText($xamlPath, [Text.Encoding]::UTF8)
        $text | Should -Match 'SECTION: Window Resources & Themes'
        $text | Should -Match 'SECTION: Main Layout & Tabs'
        foreach ($ctrl in @('WPFTab1BT', 'WPFTab2BT', 'WPFOfflineBanner', 'SearchBar', 'WPFTabNav')) {
            $text | Should -Match ("Name=`"$ctrl`"")
        }

        $settings = New-Object System.Xml.XmlReaderSettings
        $settings.DtdProcessing = [System.Xml.DtdProcessing]::Prohibit
        $settings.XmlResolver = $null
        $reader = [System.Xml.XmlReader]::Create($xamlPath, $settings)
        try {
            $xml = New-Object System.Xml.XmlDocument
            $xml.XmlResolver = $null
            $xml.Load($reader)
        } finally {
            $reader.Dispose()
        }

        if ($script:windowsPowerShell) {
            $loadScript = @'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
[xml]$x = Get-Content -LiteralPath $env:KAAN_XAML_CONTRACT_PATH -Raw -Encoding UTF8
$r = New-Object System.Xml.XmlNodeReader $x
$w = [Windows.Markup.XamlReader]::Load($r)
if ($null -eq $w) { exit 2 }
exit 0
'@
            $prev = $env:KAAN_XAML_CONTRACT_PATH
            $env:KAAN_XAML_CONTRACT_PATH = $xamlPath
            try {
                $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($loadScript))
                & $script:windowsPowerShell -NoLogo -NoProfile -NonInteractive -EncodedCommand $enc
                $LASTEXITCODE | Should -Be 0
            } finally {
                if ($null -ne $prev) { $env:KAAN_XAML_CONTRACT_PATH = $prev } else { Remove-Item Env:\KAAN_XAML_CONTRACT_PATH -ErrorAction SilentlyContinue }
            }
        }
    }
}
