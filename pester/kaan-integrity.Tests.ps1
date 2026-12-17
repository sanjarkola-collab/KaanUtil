#===========================================================================
# Tests - Test-KaanIntegrity.ps1: preset references and batch launcher format
#===========================================================================
# The scanner is copied into a throw-away tree under TestDrive, so every case controls the
# whole repository it sees.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:scannerSource = Join-Path $script:repoRoot "Test-KaanIntegrity.ps1"

    function script:New-KaanScanRepo {
        param(
            [string[]]$Preset = @('WPFTweaksFoo'),
            [AllowNull()][byte[]]$CmdBytes = $null
        )
        $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        $null = New-Item -ItemType Directory -Path (Join-Path $root 'config'), (Join-Path $root 'xaml') -Force
        Copy-Item -LiteralPath $script:scannerSource -Destination (Join-Path $root 'Test-KaanIntegrity.ps1')
        $json = @{
            'tweaks.json'       = '{ "WPFTweaksFoo": { "Type": "Checkbox" }, "WPFToggleBar": { "Type": "Toggle" }, "WPFTweaksRunIt": { "Type": "Button" }, "WPFTweaksMode": { "Type": "Combobox" }, "_note": "metadata" }'
            'feature.json'      = '{ "WPFFeatureBaz": { } }'
            'appx.json'         = '{ "WPFAppxQux": { } }'
            'crysisconfig.json' = '{ "WPFCrysisThing": { "Type": "Checkbox" } }'
            'crysistweaks.json' = '{ "WPFCrysisTweakA": { "Type": "Checkbox" } }'
            'applications.json' = '{ "firefox": { "winget": "Mozilla.Firefox" } }'
            'themes.json'       = '{ "Dark": { "Background": "#000" }, "Light": { "Background": "#fff" } }'
            'dns.json'          = '{ "Cloudflare": { "Primary": "1.1.1.1" } }'
        }
        foreach ($name in $json.Keys) {
            [IO.File]::WriteAllText((Join-Path $root "config\$name"), $json[$name], (New-Object System.Text.UTF8Encoding($true)))
        }
        $presetJson = '{ "Test": [' + (($Preset | ForEach-Object { '"' + $_ + '"' }) -join ', ') + '] }'
        [IO.File]::WriteAllText((Join-Path $root 'config\preset.json'), $presetJson, (New-Object System.Text.UTF8Encoding($true)))
        [IO.File]::WriteAllText((Join-Path $root 'xaml\inputXML.xaml'), '<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"/>', (New-Object System.Text.UTF8Encoding($false)))
        if ($null -ne $CmdBytes) {
            [IO.File]::WriteAllBytes((Join-Path $root 'Launch.cmd'), $CmdBytes)
        }
        return $root
    }

    function script:Invoke-KaanScan {
        param([string]$Root)
        return @(& (Join-Path $Root 'Test-KaanIntegrity.ps1') 6>$null) | Select-Object -Last 1
    }
}

Describe "Test-KaanIntegrity preset references" {
    It "accepts keys from every selection catalog, and applications by bare or WPFInstall name" {
        $keys = 'WPFTweaksFoo', 'WPFToggleBar', 'WPFFeatureBaz', 'WPFAppxQux', 'WPFCrysisThing', 'WPFCrysisTweakA', 'WPFInstallfirefox', 'firefox'
        $result = Invoke-KaanScan -Root (New-KaanScanRepo -Preset $keys)

        @($result.Issues | Where-Object { $_.Type -like 'Preset*' }) | Should -BeNullOrEmpty
        $result.Counts.PresetReferences | Should -Be $keys.Count
    }

    It "rejects a key that only exists as a top-level key of a non-selection config" {
        $result = Invoke-KaanScan -Root (New-KaanScanRepo -Preset @('WPFTweaksFoo', 'Dark', 'Cloudflare'))

        $missing = @($result.Issues | Where-Object { $_.Type -eq 'PresetReferenceMissing' } | ForEach-Object { $_.Key } | Sort-Object)
        $missing | Should -Be @('Cloudflare', 'Dark')
    }

    It "rejects buttons, comboboxes and underscore metadata entries, which a preset cannot select" {
        $result = Invoke-KaanScan -Root (New-KaanScanRepo -Preset @('WPFTweaksRunIt', 'WPFTweaksMode', '_note'))

        $missing = @($result.Issues | Where-Object { $_.Type -eq 'PresetReferenceMissing' } | ForEach-Object { $_.Key } | Sort-Object)
        $missing | Should -Be @('WPFTweaksMode', 'WPFTweaksRunIt', '_note' | Sort-Object)
    }

}

Describe "Test-KaanIntegrity batch launchers" {
    It "accepts pure ASCII with CRLF line ends and no BOM" {
        $bytes = [Text.Encoding]::ASCII.GetBytes("@echo off`r`n:MAIN`r`necho hi`r`n")
        $result = Invoke-KaanScan -Root (New-KaanScanRepo -CmdBytes $bytes)

        $result.Counts.BatchFiles | Should -Be 1
        @($result.Issues | Where-Object { $_.Type -like 'BatchFile*' }) | Should -BeNullOrEmpty
    }

    It "flags a UTF-8 BOM" {
        $bytes = [byte[]](0xEF, 0xBB, 0xBF) + [Text.Encoding]::ASCII.GetBytes("@echo off`r`n")
        $result = Invoke-KaanScan -Root (New-KaanScanRepo -CmdBytes $bytes)

        @($result.Issues | Where-Object { $_.Type -eq 'BatchFileBom' }).Count | Should -Be 1
    }

    It "flags non-ASCII text and names the line" {
        $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes("@echo off`r`nrem Masa$([char]0x00FC)st$([char]0x00FC)`r`n")
        $result = Invoke-KaanScan -Root (New-KaanScanRepo -CmdBytes $bytes)

        $issue = @($result.Issues | Where-Object { $_.Type -eq 'BatchFileNonAscii' })
        $issue.Count | Should -Be 1
        $issue[0].Line | Should -Be 2
    }

    It "flags LF-only line ends, which break goto labels" {
        $bytes = [Text.Encoding]::ASCII.GetBytes("@echo off`r`n:MAIN`necho hi`r`n")
        $result = Invoke-KaanScan -Root (New-KaanScanRepo -CmdBytes $bytes)

        $issue = @($result.Issues | Where-Object { $_.Type -eq 'BatchFileLineEndings' })
        $issue.Count | Should -Be 1
        $issue[0].Line | Should -Be 2
    }

    It "holds the repository's own batch launchers to the same rule" {
        $result = Invoke-KaanScan -Root (New-KaanScanRepo)
        $result.Counts.BatchFiles | Should -Be 0

        # Filtered by extension, not -Include: with -LiteralPath, Windows PowerShell 5.1 also returns every
        # file in the root (AGENTS.md among them). The dot/underscore rule looks at the path inside the
        # repository only; on the full path a checkout under .claude\worktrees left nothing to check.
        $launchers = @(Get-ChildItem -LiteralPath $script:repoRoot -Recurse -File | Where-Object {
                $_.Extension -in '.cmd', '.bat' -and $_.FullName.Substring($script:repoRoot.Length) -notmatch '[\\/](\.|_)'
            })
        $launchers.Count | Should -BeGreaterThan 0
        foreach ($file in $launchers) {
            $bytes = [IO.File]::ReadAllBytes($file.FullName)
            $text = [Text.Encoding]::GetEncoding(28591).GetString($bytes)
            ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeFalse -Because "$($file.Name) must not start with a BOM"
            [regex]::IsMatch($text, '[^\x00-\x7F]') | Should -BeFalse -Because "$($file.Name) must be pure ASCII"
            [regex]::IsMatch($text, '(?<!\r)\n|\r(?!\n)') | Should -BeFalse -Because "$($file.Name) must use CRLF only"
        }
    }

    It "pins eol=crlf for batch files in .gitattributes, so a ZIP or LF checkout cannot break labels" {
        $attributes = [IO.File]::ReadAllText((Join-Path $script:repoRoot '.gitattributes'))
        $attributes | Should -Match '(?m)^\*\.cmd\s+text\s+eol=crlf\s*$'
        $attributes | Should -Match '(?m)^\*\.bat\s+text\s+eol=crlf\s*$'
    }
}

Describe "Test-KaanIntegrity encoding and line endings" {
    It "flags a PowerShell source file without UTF-8 BOM" {
        $root = New-KaanScanRepo
        [IO.File]::WriteAllText((Join-Path $root 'ascii-nobom.ps1'), "Write-Output 'hi'`r`n", (New-Object System.Text.UTF8Encoding($false)))
        $result = Invoke-KaanScan -Root $root

        @($result.Issues | Where-Object { $_.Type -eq 'PowerShellMissingUtf8Bom' }).Count | Should -Be 1
    }

    It "flags a PowerShell source file with bare LF line endings" {
        $root = New-KaanScanRepo
        [IO.File]::WriteAllText((Join-Path $root 'bare-lf.ps1'), "Write-Output 'a'`nWrite-Output 'b'`n", (New-Object System.Text.UTF8Encoding($true)))
        $result = Invoke-KaanScan -Root $root

        $issue = @($result.Issues | Where-Object { $_.Type -eq 'PowerShellLineEndings' })
        $issue.Count | Should -Be 1
        $issue[0].Line | Should -Be 1
    }

    It "flags a config JSON file without UTF-8 BOM" {
        $root = New-KaanScanRepo
        [IO.File]::WriteAllText((Join-Path $root 'config\themes.json'), '{ "Dark": { "Background": "#000" } }', (New-Object System.Text.UTF8Encoding($false)))
        $result = Invoke-KaanScan -Root $root

        @($result.Issues | Where-Object { $_.Type -eq 'JsonConfigMissingUtf8Bom' }).Count | Should -Be 1
    }
}
