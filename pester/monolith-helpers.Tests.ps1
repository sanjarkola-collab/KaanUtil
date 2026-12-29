#===========================================================================
# Tests - Refactored Monolith Helper Contracts (UI, Button, Policy, RegExport)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    . (Join-Path $script:repoRoot 'functions\private\Build-KaanUiElementHelpers.ps1')
    . (Join-Path $script:repoRoot 'functions\private\ConvertTo-KaanRegExportContent.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Invoke-KaanPolicyLedger.ps1')
}

Describe 'ConvertTo-KaanUiOrganizedData' {
    It 'groups entries by Panel and Category, skips _ metadata keys, and applies defaults' {
        $cfg = [pscustomobject]@{
            _meta   = [pscustomobject]@{ Version = 1 }
            ItemA   = [pscustomobject]@{ Content = 'Alpha'; Category = 'Privacy'; Panel = '1'; Type = 'CheckBox' }
            ItemB   = [pscustomobject]@{ Content = 'Beta' }
        }
        $res = ConvertTo-KaanUiOrganizedData -ConfigObject $cfg
        $res.ConfigHashtable.ContainsKey('_meta') | Should -BeFalse
        $res.ConfigHashtable.Count | Should -Be 2
        $res.OrganizedData['1']['Privacy'].Count | Should -Be 1
        $res.OrganizedData['1']['Privacy'][0].Name | Should -Be 'ItemA'
        $res.OrganizedData['0']['General'].Count | Should -Be 1
        $res.OrganizedData['0']['General'][0].Name | Should -Be 'ItemB'
    }
}

Describe 'Get-KaanUiEntrySortTuple' {
    It 'ranks default/checkbox, Button, Combobox, and Note deterministically and parses Order' {
        (Get-KaanUiEntrySortTuple -Entry ([pscustomobject]@{ Type = 'CheckBox'; Content = 'A'; Order = '5' }) -SortByOrder).Order | Should -Be 5
        (Get-KaanUiEntrySortTuple -Entry ([pscustomobject]@{ Type = 'CheckBox'; Content = 'A'; Order = 'bad' }) -SortByOrder).Order | Should -Be 9999
        (Get-KaanUiEntrySortTuple -Entry ([pscustomobject]@{ Type = 'CheckBox'; Content = 'A' })).TypeRank | Should -Be 0
        (Get-KaanUiEntrySortTuple -Entry ([pscustomobject]@{ Type = 'Button'; Content = 'B' })).TypeRank | Should -Be 1
        (Get-KaanUiEntrySortTuple -Entry ([pscustomobject]@{ Type = 'Combobox'; Content = 'C' })).TypeRank | Should -Be 2
        (Get-KaanUiEntrySortTuple -Entry ([pscustomobject]@{ Type = 'Note'; Content = 'D' })).TypeRank | Should -Be 3
    }
}

Describe 'Get-KaanUiRiskBadgeStyle' {
    It 'maps blocked and standard risk levels to badge text and color' {
        $blocked = Get-KaanUiRiskBadgeStyle -RiskLevel 'safe' -IsConditionBlocked -BlockedReason 'Win11 only'
        $blocked.Text | Should -Be 'Kilitli'
        $blocked.Tooltip | Should -Be 'Win11 only'

        (Get-KaanUiRiskBadgeStyle -RiskLevel 'Safe').Text | Should -Be 'Guvenli'
        (Get-KaanUiRiskBadgeStyle -RiskLevel 'moderate').Text | Should -Be 'Orta'
        (Get-KaanUiRiskBadgeStyle -RiskLevel 'advanced').Text | Should -Be 'Gelismis'
        (Get-KaanUiRiskBadgeStyle -RiskLevel 'irreversible').Text | Should -Be 'Kalici'
        (Get-KaanUiRiskBadgeStyle -RiskLevel '').Text | Should -Be 'Standart'
    }
}

Describe 'Get-KaanButtonDryRunPlan' {
    It 'formats known button plans and returns null for unknown buttons' {
        $state = @{
            selectedApps   = @('7zip', 'Git')
            selectedTweaks = @('WPFTweaksTelemetry')
            selectedAppx   = @('AppX1')
            preferences    = @{ packagemanager = 'Winget' }
        }
        Get-KaanButtonDryRunPlan -Button 'WPFInstall' -SyncState $state | Should -Be 'kurulacak uygulamalar: 7zip, Git'
        Get-KaanButtonDryRunPlan -Button 'WPFTweaksbutton' -SyncState $state | Should -Be 'uygulanacak ayarlar: WPFTweaksTelemetry'
        Get-KaanButtonDryRunPlan -Button 'WPFInstallUpgrade' -SyncState $state | Should -Be 'yuklu tum paketler guncellenecek (Winget)'
        Get-KaanButtonDryRunPlan -Button 'WPFUnknownButton' -SyncState $state | Should -BeNullOrEmpty
    }
}

Describe 'ConvertTo-KaanPolicyKey' {
    It 'normalizes full Registry provider paths and short hives to the same uppercase key' {
        $k1 = ConvertTo-KaanPolicyKey -Path 'Microsoft.PowerShell.Core\Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Test\' -Name 'AllowAI'
        $k2 = ConvertTo-KaanPolicyKey -Path 'HKLM:\SOFTWARE\Policies\Test' -Name 'AllowAI'
        $k1 | Should -Be $k2
        $k1 | Should -Be 'HKLM:\SOFTWARE\POLICIES\TEST|ALLOWAI'

        $k3 = ConvertTo-KaanPolicyKey -Path 'HKEY_CURRENT_USER\Software\Test\' -Name 'Flag'
        $k4 = ConvertTo-KaanPolicyKey -Path 'HKCU:\Software\Test' -Name 'Flag'
        $k3 | Should -Be $k4
    }
}

Describe 'ConvertTo-KaanRegExportContent' {
    It 'renders valid .reg v5.00 output for absent, DWord, String, and Binary steps' {
        $steps = @(
            [pscustomobject]@{ Type = 'Registry'; Path = 'HKLM:\SOFTWARE\KaanTest'; Name = 'AbsentVal'; Existed = $false; OriginalValue = '__ABSENT__'; OriginalKind = 'DWord' }
            [pscustomobject]@{ Type = 'Registry'; Path = 'HKLM:\SOFTWARE\KaanTest'; Name = 'DWordVal'; Existed = $true; OriginalValue = 1; OriginalKind = 'DWord' }
            [pscustomobject]@{ Type = 'Registry'; Path = 'HKCU:\Software\KaanTest'; Name = 'StrVal'; Existed = $true; OriginalValue = 'C:\Temp\"A"'; OriginalKind = 'String' }
            [pscustomobject]@{ Type = 'Registry'; Path = 'HKCU:\Software\KaanTest'; Name = 'BinVal'; Existed = $true; OriginalValue = ([Convert]::ToBase64String([byte[]]@(0x0A, 0xFF))); OriginalKind = 'Binary' }
            [pscustomobject]@{ Type = 'Service'; Path = ''; Name = 'IgnoreMe' }
        )
        $reg = ConvertTo-KaanRegExportContent -Steps $steps
        $reg | Should -Match '^Windows Registry Editor Version 5\.00'
        $reg | Should -Match '\[HKEY_LOCAL_MACHINE\\SOFTWARE\\KaanTest\]'
        $reg | Should -Match '"AbsentVal"=-'
        $reg | Should -Match '"DWordVal"=dword:00000001'
        $reg | Should -Match '\[HKEY_CURRENT_USER\\Software\\KaanTest\]'
        $reg | Should -Match '"StrVal"="C:\\\\Temp\\\\\\"A\\""'
        $reg | Should -Match '"BinVal"=hex:0a,ff'
    }

    It 'returns null when no valid Registry steps are provided' {
        ConvertTo-KaanRegExportContent -Steps @([pscustomobject]@{ Type = 'Service'; Path = 'HKLM:\X'; Name = 'Svc' }) | Should -BeNullOrEmpty
    }
}
