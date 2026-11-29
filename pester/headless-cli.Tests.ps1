#===========================================================================
# Tests - Headless CLI, Mica Theme, XAML Virtualization and Config Impex
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:functionRoot = Join-Path $script:repoRoot "functions"
    $script:xamlPath = Join-Path $script:repoRoot "xaml\inputXML.xaml"
    $script:startScript = Get-Content -Path (Join-Path $script:repoRoot "scripts\start.ps1") -Raw
    $script:mainScript = Get-Content -Path (Join-Path $script:repoRoot "scripts\main.ps1") -Raw
    $script:chromeScript = Get-Content -Path (Join-Path $script:functionRoot "private\Set-WinUtilWindowChrome.ps1") -Raw

    . (Join-Path $script:functionRoot "private\Update-WinUtilSelections.ps1")
    . (Join-Path $script:functionRoot "public\Invoke-WPFImpex.ps1")

    function Write-WinUtilLog { param($Level, $Component, $Message, [switch]$Detail) }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon) return "OK" }
}

Describe "WPF XAML Virtualization (inputXML.xaml)" {
    It "configures VirtualizingStackPanel and recycling on major scrollable panels" {
        $xaml = Get-Content -Path $script:xamlPath -Raw
        $xaml | Should -Match 'VirtualizingStackPanel\.IsVirtualizing="True"'
        $xaml | Should -Match 'VirtualizingStackPanel\.VirtualizationMode="Recycling"'
        $xaml | Should -Match 'ScrollViewer\.CanContentScroll="True"'
    }

    It "enables virtualization on tweakspanel, featurespanel, appxpanel, crysisconfigpanel and crysistweakspanel" {
        $xaml = Get-Content -Path $script:xamlPath -Raw
        $xaml | Should -Match 'VirtualizingStackPanel\.IsVirtualizing="True"[\s\S]*?Name="tweakspanel"'
        $xaml | Should -Match 'VirtualizingStackPanel\.IsVirtualizing="True"[\s\S]*?Name="featurespanel"'
        $xaml | Should -Match 'VirtualizingStackPanel\.IsVirtualizing="True"[\s\S]*?Name="appxpanel"'
        $xaml | Should -Match 'VirtualizingStackPanel\.IsVirtualizing="True"[\s\S]*?Name="crysisconfigpanel"'
        $xaml | Should -Match 'VirtualizingStackPanel\.IsVirtualizing="True"[\s\S]*?Name="crysistweakspanel"'
    }
}

Describe "Windows 11 Mica Backdrop (Set-WinUtilWindowChrome)" {
    It "includes DWM attribute 38 (DWMWA_SYSTEMBACKDROP_TYPE) with 1029 fallback" {
        $script:chromeScript | Should -Match 'DwmSetWindowAttribute\(\$handle,\s*38,'
        $script:chromeScript | Should -Match 'DwmSetWindowAttribute\(\$handle,\s*1029,'
    }
}

Describe "Headless CLI Parameters and Aliases" {
    It "declares -Silent, -ImportConfig and -ExportConfig in scripts/start.ps1" {
        $startAst = [System.Management.Automation.Language.Parser]::ParseInput($script:startScript, [ref]$null, [ref]$null)
        $params = @($startAst.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
        $params | Should -Contain "Silent"
        $params | Should -Contain "ImportConfig"
        $params | Should -Contain "ExportConfig"
    }

    It "aliases -Silent to -Unattended" {
        $script:startScript | Should -Match 'if \(\$Silent\) \{\s*\$Unattended = \$true'
    }

    It "aliases -ImportConfig to -Config" {
        $script:startScript | Should -Match 'if \(-not \[string\]::IsNullOrWhiteSpace\(\$ImportConfig\)'
    }

    It "handles -ExportConfig in main script selection path" {
        $script:mainScript | Should -Match 'ExportConfig'
        $script:mainScript | Should -Match 'Invoke-WPFImpex -type "export" -Config'
    }
}

Describe "Configuration Impex Headless Pipeline" {
    BeforeEach {
        $global:sync = [hashtable]::Synchronized(@{
            selectedTweaks        = [System.Collections.Generic.List[string]]::new()
            selectedApps          = [System.Collections.Generic.List[string]]::new()
            selectedToggles       = [System.Collections.Generic.List[string]]::new()
            selectedFeatures      = [System.Collections.Generic.List[string]]::new()
            selectedAppx          = [System.Collections.Generic.List[string]]::new()
            selectedCrysisTweaks  = [System.Collections.Generic.List[string]]::new()
            selectedCrysisConfigs = [System.Collections.Generic.List[string]]::new()
            DryRun                = $false
            configs               = @{
                applicationsHashtable = @{ "WPFInstall7zip" = @{} }
                appxHashtable         = @{ "WPFAppxBing" = @{} }
                tweaks                = [pscustomobject]@{ "WPFTweaksLsaProtection" = @{}; "WPFTweaksDiskCleanup" = @{} }
                feature               = [pscustomobject]@{ "WPFFeaturesdotnet" = @{} }
                crysistweaks          = [pscustomobject]@{ "WPFCrysisNextDnsDoH" = @{} }
                crysisconfig          = [pscustomobject]@{}
            }
        })
    }

    It "exports selected configurations to a valid JSON array" {
        $testExportPath = Join-Path $TestDrive "test_export.json"
        $sync.selectedTweaks.Add("WPFTweaksLsaProtection")
        $sync.selectedCrysisTweaks.Add("WPFCrysisNextDnsDoH")

        Invoke-WPFImpex -type "export" -Config $testExportPath -ThrowOnError

        Test-Path -LiteralPath $testExportPath | Should -BeTrue
        $exportedData = Get-Content -LiteralPath $testExportPath -Raw | ConvertFrom-Json
        $exportedData | Should -Contain "WPFTweaksLsaProtection"
        $exportedData | Should -Contain "WPFCrysisNextDnsDoH"
    }

    It "imports configurations from a JSON array into sync collections" {
        $testImportPath = Join-Path $TestDrive "test_import.json"
        $testData = @("WPFTweaksLsaProtection", "WPFCrysisNextDnsDoH")
        $testData | ConvertTo-Json | Set-Content -LiteralPath $testImportPath -Encoding UTF8

        Invoke-WPFImpex -type "import" -Config $testImportPath -ThrowOnError

        $sync.selectedTweaks | Should -Contain "WPFTweaksLsaProtection"
        $sync.selectedCrysisTweaks | Should -Contain "WPFCrysisNextDnsDoH"
    }

    It "throws on export when nothing is selected and ThrowOnError is specified" {
        $testExportPath = Join-Path $TestDrive "empty_export.json"
        { Invoke-WPFImpex -type "export" -Config $testExportPath -ThrowOnError } | Should -Throw
    }
}
