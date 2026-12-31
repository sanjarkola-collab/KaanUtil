#===========================================================================
# Tests - Redesign v2 Regressions (UI, NextDNS-only, Auto-DPI, FastCard, DeepAI)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanCrysisEntryState.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanAiPolicyCatalog.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanAutoDpiBenchmark.ps1")
}

Describe "Redesign v2 regressions" {
    It "clamps window dimensions to WorkArea and compensates maximized WindowChrome overscan" {
        $uiSource = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1") -Raw -Encoding UTF8
        $uiSource | Should -Match '\[System\.Windows\.SystemParameters\]::WorkArea'
        $uiSource | Should -Match '\.Add_StateChanged\('
        $uiSource | Should -Match 'WindowResizeBorderThickness'
        $uiSource | Should -Match '\[System\.Windows\.WindowState\]::Maximized'
    }

    It "configures unified multi-provider DoH DNS schema and WinGet CLI auto-install" {
        $dns = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\dns.json") -Raw -Encoding UTF8 | ConvertFrom-Json
        @($dns.PSObject.Properties.Name) | Should -Be @('DHCP', 'Cloudflare', 'Quad9', 'AdGuard', 'NextDNS')
        $dns.NextDNS.Primary | Should -Be '45.90.28.0'
        $dns.NextDNS.Secondary | Should -Be '45.90.30.0'
        $dns.NextDNS.Primary6 | Should -Be '2a07:a8c0::'
        $dns.NextDNS.Secondary6 | Should -Be '2a07:a8c1::'
        $dns.NextDNS.DohTemplate | Should -Be 'https://dns.nextdns.io'
        $dns.NextDNS.RequiresProfileId | Should -BeTrue

        $xaml = [xml](Get-Content -LiteralPath (Join-Path $script:repoRoot "xaml\inputXML.xaml") -Raw -Encoding UTF8)
        $combo = $xaml.SelectSingleNode('//*[local-name()="ComboBox"][@Name="WPFDnsProviderCombo"]')
        @($combo.SelectNodes('./*[local-name()="ComboBoxItem"]') | ForEach-Object { $_.GetAttribute('Tag') }) | Should -Be @('DHCP', 'Cloudflare', 'Quad9', 'AdGuard', 'NextDNS')

        $apiSource = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-KaanNextDnsApi.ps1") -Raw -Encoding UTF8
        $apiSource | Should -Match 'install\s+--id\s+NextDNS\.NextDNS\.CLI'
    }

    It "keeps discord.com as the strict primary Auto-DPI benchmark target" {
        $cmd = Get-Command -Name 'Invoke-KaanAutoDpiBenchmark' -ErrorAction Stop
        $defaultTargets = $cmd.Parameters['Targets'].Attributes | Where-Object { $_ -is [System.Management.Automation.ParameterAttribute] }
        $defaultTargets | Should -Not -BeNullOrEmpty
        $benchSource = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-KaanAutoDpiBenchmark.ps1") -Raw -Encoding UTF8
        $benchSource | Should -Match "\`$Targets\s*=\s*@\(\s*'discord\.com'"
        $installSource = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Install-KaanGoodbyeDpi.ps1") -Raw -Encoding UTF8
        $installSource | Should -Match 'Test-KaanNextDnsActive'
    }

    It "defines WPFDpiStop as a static Button in WPFTab7 and reads active DPI profile via Get-KaanActiveDpiProfile" {
        $xaml = [xml](Get-Content -LiteralPath (Join-Path $script:repoRoot "xaml\inputXML.xaml") -Raw -Encoding UTF8)
        $stopBtn = $xaml.SelectSingleNode('//*[local-name()="TabItem"][@Name="WPFTab7"]//*[@Name="WPFDpiStop"]')
        $stopBtn | Should -Not -BeNullOrEmpty
        $stopBtn.LocalName | Should -Be 'Button'

        $installDir = Join-Path $TestDrive 'gdpi'
        New-Item -ItemType Directory -Path $installDir -Force | Out-Null
        @{ Profile = 'Superonline' } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $installDir 'kaan-dpi-state.json') -Encoding UTF8

        $prevSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue
        try {
            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
                configs = @{
                    goodbyedpi = [pscustomobject]@{
                        Service = [pscustomobject]@{ name = 'GoodbyeDPI_KaanSuite'; installDir = $installDir }
                    }
                }
            }))
            Mock Get-Service { [pscustomobject]@{ Name = 'GoodbyeDPI_KaanSuite'; Status = 'Running' } }
            Get-KaanActiveDpiProfile | Should -Be 'Superonline'

            Mock Get-Service { [pscustomobject]@{ Name = 'GoodbyeDPI_KaanSuite'; Status = 'Stopped' } }
            Get-KaanActiveDpiProfile | Should -BeNullOrEmpty
        } finally {
            if ($null -eq $prevSync) { Remove-Variable -Name 'sync' -Scope Global -ErrorAction SilentlyContinue }
            else { Set-Variable -Name 'sync' -Scope Global -Value $prevSync }
        }
    }

    It "uses horizontal appscategory toolbar, FastCardFactory, and ClearValue hover/check styling" {
        $xaml = Get-Content -LiteralPath (Join-Path $script:repoRoot "xaml\inputXML.xaml") -Raw -Encoding UTF8
        $xaml | Should -Match '<Grid Name="appscategory" Grid\.Row="0"'
        $xaml | Should -Match 'AppEntryBorderStyle'
        $xaml | Should -Match 'CharacterEllipsis'

        $uiElements = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\public\Invoke-WPFUIElements.ps1") -Raw -Encoding UTF8
        $uiElements | Should -Match 'appscategory'

        $entrySrc = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Initialize-InstallAppEntry.ps1") -Raw -Encoding UTF8
        $entrySrc | Should -Match 'KaanUtil\.FastCardFactory'

        $handlerSrc = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Get-WinUtilAppEntryHandlers.ps1") -Raw -Encoding UTF8
        $handlerSrc | Should -Match '\.ClearValue\(\[Windows\.Controls\.Border\]::BackgroundProperty\)'
        $handlerSrc | Should -Match '\.ClearValue\(\[Windows\.Controls\.Border\]::BorderBrushProperty\)'
    }

    It "includes systemAIModels capability deny policy under DeepAi catalog" {
        $deepAiPolicies = @(Get-KaanAiPolicyCatalog -Section 'DeepAi')
        $match = @($deepAiPolicies | Where-Object {
            $_.Path -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\systemAIModels' -and
            $_.Name -eq 'Value' -and
            $_.Value -eq 'Deny'
        })
        $match.Count | Should -Be 1
    }
}
