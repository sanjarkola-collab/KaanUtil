#===========================================================================
# Tests - Locale Key Parity, Placeholder Symmetry, Hygiene & Set-KaanLanguage
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:trPath = Join-Path $script:repoRoot 'config\locales\tr-TR.json'
    $script:enPath = Join-Path $script:repoRoot 'config\locales\en-US.json'
    . (Join-Path $script:repoRoot 'functions\public\Set-KaanLanguage.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Get-KaanLocalizedString.ps1')

    function Write-KaanUiLog {
        param($Level, $Component, $Message)
        $null = $Level, $Component, $Message
    }

    function script:Get-LocaleLeafMap {
        param(
            [Parameter(Mandatory)]$Node,
            [string]$Prefix = ''
        )
        $map = @{}
        foreach ($prop in $Node.PSObject.Properties) {
            $keyPath = if ([string]::IsNullOrEmpty($Prefix)) { $prop.Name } else { "$Prefix.$($prop.Name)" }
            if ($prop.Value -is [System.Management.Automation.PSCustomObject]) {
                $childMap = Get-LocaleLeafMap -Node $prop.Value -Prefix $keyPath
                foreach ($ck in $childMap.Keys) {
                    $map[$ck] = $childMap[$ck]
                }
            } else {
                $map[$keyPath] = [string]$prop.Value
            }
        }
        return $map
    }
}

Describe 'Locale JSON encoding and key parity (tr-TR vs en-US)' {
    It 'saves both locale JSON files with UTF-8 BOM and parses cleanly' {
        foreach ($p in @($script:trPath, $script:enPath)) {
            $bytes = [System.IO.File]::ReadAllBytes($p)
            ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeTrue -Because "$p must carry UTF-8 BOM"
            { [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8) | ConvertFrom-Json -ErrorAction Stop } | Should -Not -Throw
        }
    }

    It 'maintains 100% recursive key parity, non-empty values, and format placeholder parity' {
        $trObj = [System.IO.File]::ReadAllText($script:trPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        $enObj = [System.IO.File]::ReadAllText($script:enPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        $trMap = Get-LocaleLeafMap -Node $trObj
        $enMap = Get-LocaleLeafMap -Node $enObj

        foreach ($section in @('lang', 'name', 'tabs', 'buttons', 'labels', 'modules', 'dialogs', 'warnings', 'status', 'filters', 'shortcuts')) {
            $null -ne $trObj.PSObject.Properties[$section] | Should -BeTrue -Because "tr-TR.json must define $section"
            $null -ne $enObj.PSObject.Properties[$section] | Should -BeTrue -Because "en-US.json must define $section"
        }

        $missingInEn = @($trMap.Keys | Where-Object { -not $enMap.ContainsKey($_) } | Sort-Object)
        $missingInTr = @($enMap.Keys | Where-Object { -not $trMap.ContainsKey($_) } | Sort-Object)
        $missingInEn | Should -BeNullOrEmpty -Because "keys missing in en-US.json: $($missingInEn -join ', ')"
        $missingInTr | Should -BeNullOrEmpty -Because "keys missing in tr-TR.json: $($missingInTr -join ', ')"

        $emptyKeys = @($trMap.Keys | Where-Object { [string]::IsNullOrWhiteSpace($trMap[$_]) -or [string]::IsNullOrWhiteSpace($enMap[$_]) })
        $emptyKeys | Should -BeNullOrEmpty

        $placeholderRx = [regex]'\{\d+\}'
        foreach ($k in $trMap.Keys) {
            $trPh = @($placeholderRx.Matches($trMap[$k]) | ForEach-Object { $_.Value } | Sort-Object -Unique) -join ','
            $enPh = @($placeholderRx.Matches($enMap[$k]) | ForEach-Object { $_.Value } | Sort-Object -Unique) -join ','
            $trPh | Should -Be $enPh -Because "format placeholder mismatch on key $k"
        }
    }

    It 'contains zero forbidden legacy branding or stale claims in tr-TR.json' {
        $trRaw = [System.IO.File]::ReadAllText($script:trPath, [System.Text.Encoding]::UTF8)
        $trRaw | Should -Not -Match '(?i)CrysisTweaks|CrysisConfig|Crysis Tweaks|Crysis Config|CRYSIS CONFIG|NextDNS|NetworkThrottlingIndex|NtSetTimerResolution|0\.5\s*ms'
    }
}

Describe 'Set-KaanLanguage contract' {
    It 'loads tr-TR and en-US cleanly in -DryRun mode and rejects unsupported languages' {
        $origSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction Ignore
        try {
            Set-Variable -Name 'sync' -Scope Global -Value @{ configs = @{} }
            Set-KaanLanguage -Language 'tr-TR' -DryRun | Should -BeTrue
            Set-KaanLanguage -Language 'en-US' -DryRun | Should -BeTrue
            { Set-KaanLanguage -Language 'xx-XX' -DryRun } | Should -Throw
        } finally {
            if ($null -ne $origSync) {
                Set-Variable -Name 'sync' -Scope Global -Value $origSync
            } else {
                Remove-Variable -Name 'sync' -Scope Global -ErrorAction Ignore
            }
        }
    }
}

Describe 'Get-KaanLocalizedString helper' {
    It 'resolves nested keys in tr-TR and en-US, formats {0}, and falls back safely' {
        $trObj = [System.IO.File]::ReadAllText($script:trPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
        $enObj = [System.IO.File]::ReadAllText($script:enPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json

        Get-KaanLocalizedString -Key 'labels.StatusReady' -Locale $trObj | Should -Be 'Hazır.'
        Get-KaanLocalizedString -Key 'labels.StatusError' -FormatArgs @('E_TEST') -Locale $trObj | Should -Be 'Hata oluştu: E_TEST'
        Get-KaanLocalizedString -Key 'labels.StatusReady' -Locale $enObj | Should -Be $enObj.labels.StatusReady
        Get-KaanLocalizedString -Key 'labels.NoSuchKey' -Default 'Fallback' -Locale $trObj | Should -Be 'Fallback'
        Get-KaanLocalizedString -Key 'labels.NoSuchKey' -Locale $trObj | Should -Be 'labels.NoSuchKey'

        $origSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction Ignore
        try {
            Remove-Variable -Name 'sync' -Scope Global -ErrorAction Ignore
            Get-KaanLocalizedString -Key 'labels.StatusReady' -Default 'SafeDefault' | Should -Be 'SafeDefault'
            Set-Variable -Name 'sync' -Scope Global -Value @{ Locale = $trObj }
            Get-KaanLocalizedString -Key 'tabs.Install' | Should -Be 'Uygulamalar'
        } finally {
            if ($null -ne $origSync) {
                Set-Variable -Name 'sync' -Scope Global -Value $origSync
            } else {
                Remove-Variable -Name 'sync' -Scope Global -ErrorAction Ignore
            }
        }
    }
}
