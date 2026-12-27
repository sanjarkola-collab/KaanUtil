#===========================================================================
# Tests - Restore-KaanTimerResolutionBcd puts back exactly what Set-KaanTimerResolutionBcd changed
#===========================================================================
# bcdedit and the registry are simulated in memory; the undo record lives under TestDrive.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanBcdEnumText.ps1")
    . (Join-Path $script:repoRoot "functions\public\Set-KaanTimerResolutionBcd.ps1")
    . (Join-Path $script:repoRoot "functions\public\Restore-KaanTimerResolutionBcd.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Set-KaanRegistry { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Path, $Name, $Type, $Value, [switch]$DryRun) $null = $Path, $Name, $Type, $Value, $DryRun  }
    function Invoke-KaanNativeTool { param($FilePath, $Arguments, $Component, $What, [switch]$DryRun) $null = $FilePath, $Arguments, $Component, $What, $DryRun  }
    function Test-KaanTimerResolutionSupported { $true }
    function Test-KaanIsMobileChassis { $false }
}

Describe "Timer/BCD undo" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive ([guid]::NewGuid())) })
        $script:backupDir = Join-Path $script:sync.winutildir "backups"
        $script:bcd = @{}
        $script:timer = $null
        $script:bcdReadable = $true
        $script:nativeCalls = [System.Collections.Generic.List[string]]::new()

        Mock Test-Path { $true } -ParameterFilter { "$LiteralPath" -like '*bcdedit.exe' }
        Mock Get-KaanBcdEnumText {
            if (-not $script:bcdReadable) { return [pscustomobject]@{ Success = $false; ExitCode = 1; Text = "Access is denied." } }
            $lines = @("Windows Boot Loader", "-------------------", "identifier              {current}")
            foreach ($key in $script:bcd.Keys) { $lines += ("{0,-23} {1}" -f $key, $script:bcd[$key]) }
            [pscustomobject]@{ Success = $true; ExitCode = 0; Text = ($lines -join "`r`n") }
        }
        Mock Invoke-KaanNativeTool {
            $script:nativeCalls.Add(("{0}{1}" -f $(if ($DryRun) { "[DryRun] " } else { "" }), ($Arguments -join ' ')))
            if (-not $DryRun) {
                if ($Arguments[0] -eq '/set') { $script:bcd[$Arguments[1]] = (Get-Culture).TextInfo.ToTitleCase($Arguments[2]) }
                elseif ($Arguments[0] -eq '/deletevalue') { $script:bcd.Remove($Arguments[1]) }
            }
            [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "" }
        }
        Mock Set-KaanRegistry {
            if (-not $DryRun) {
                if ("$Value" -eq '<RemoveEntry>') { $script:timer = $null } else { $script:timer = $Value }
            }
            $true
        }
        Mock Get-ItemProperty {
            if ($null -eq $script:timer) { return $null }
            [pscustomobject]@{ GlobalTimerResolutionRequests = $script:timer }
        } -ParameterFilter { $Name -eq 'GlobalTimerResolutionRequests' }
    }

    It "puts back a useplatformclock that the apply removed" {
        $script:bcd['useplatformclock'] = 'Yes'

        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeTrue
        $script:bcd.ContainsKey('useplatformclock') | Should -BeFalse
        $script:timer | Should -Be 1

        Restore-KaanTimerResolutionBcd | Should -BeTrue
        $script:bcd['useplatformclock'] | Should -Be 'Yes'
        $script:timer | Should -BeNullOrEmpty
        @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'TimerBcdState_*.json').Count | Should -Be 0
        @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'TimerBcdState_*.json.restored').Count | Should -Be 1
    }

    It "leaves values the apply never touched, and restores a timer value that was already set" {
        $script:bcd['disabledynamictick'] = 'Yes'
        $script:bcd['useplatformtick'] = 'No'
        $script:timer = 1

        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeTrue
        Restore-KaanTimerResolutionBcd | Should -BeTrue

        $script:bcd['disabledynamictick'] | Should -Be 'Yes'
        $script:bcd['useplatformtick'] | Should -Be 'No'
        $script:timer | Should -Be 1
        @($script:nativeCalls | Where-Object { $_ -like '*deletevalue*' }).Count | Should -Be 0
    }

    It "keeps the first recorded state when applied twice and never touches disabledynamictick" {
        $script:bcd['useplatformclock'] = 'Yes'

        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeTrue
        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeTrue
        $script:bcd.ContainsKey('disabledynamictick') | Should -BeFalse
        @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'TimerBcdState_*.json').Count | Should -Be 1

        Restore-KaanTimerResolutionBcd | Should -BeTrue
        $script:bcd['useplatformclock'] | Should -Be 'Yes'
        $script:bcd.ContainsKey('disabledynamictick') | Should -BeFalse
        $script:bcd.ContainsKey('useplatformtick') | Should -BeFalse
        $script:timer | Should -BeNullOrEmpty
    }

    It "does not fall back to deleting values once the record was restored" {
        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeTrue
        Restore-KaanTimerResolutionBcd | Should -BeTrue
        $script:bcd['useplatformclock'] = 'Yes'
        $script:nativeCalls.Clear()

        Restore-KaanTimerResolutionBcd | Should -BeTrue
        $script:bcd['useplatformclock'] | Should -Be 'Yes'
        $script:nativeCalls.Count | Should -Be 0
    }

    It "does not delete a useplatformclock whose value it could not write back" {
        $script:bcd['useplatformclock'] = 'Evet'

        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeTrue
        $script:bcd['useplatformclock'] | Should -Be 'Evet'
        @($script:nativeCalls | Where-Object { $_ -like '*useplatformclock*' }).Count | Should -Be 0
    }

    It "changes nothing when the BCD cannot be read" {
        $script:bcdReadable = $false

        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeFalse
        $script:timer | Should -BeNullOrEmpty
        Test-Path -LiteralPath $script:backupDir | Should -BeFalse
        Should -Invoke Set-KaanRegistry -Times 0 -Exactly
    }

    It "writes no record and changes nothing in DryRun" {
        $script:bcd['useplatformclock'] = 'Yes'

        Set-KaanTimerResolutionBcd -OptimizeBcd -DryRun | Should -BeTrue
        $script:bcd['useplatformclock'] | Should -Be 'Yes'
        $script:bcd.ContainsKey('disabledynamictick') | Should -BeFalse
        $script:timer | Should -BeNullOrEmpty
        Test-Path -LiteralPath $script:backupDir | Should -BeFalse
        @($script:nativeCalls | Where-Object { $_ -notlike '`[DryRun`]*' }).Count | Should -Be 0
    }

    It "leaves the machine and the record alone when restoring in DryRun" {
        $script:bcd['useplatformclock'] = 'Yes'
        Set-KaanTimerResolutionBcd -OptimizeBcd | Should -BeTrue

        $script:sync.DryRun = $true
        Restore-KaanTimerResolutionBcd | Should -BeTrue
        $script:bcd.ContainsKey('useplatformclock') | Should -BeFalse
        $script:timer | Should -Be 1
        @(Get-ChildItem -LiteralPath $script:backupDir -Filter 'TimerBcdState_*.json').Count | Should -Be 1
    }
}

Describe "Get-KaanBcdElementValue" {
    It "reads '<Raw>' as '<Expected>'" -ForEach @(
        @{ Raw = 'Yes'; Expected = 'Yes' }
        @{ Raw = 'NO'; Expected = 'No' }
        @{ Raw = 'on'; Expected = 'Yes' }
        @{ Raw = 'Evet'; Expected = $null }
    ) {
        $text = "identifier              {current}`r`nuseplatformclock        $Raw`r`n"
        $value = Get-KaanBcdElementValue -EnumText $text -Name 'useplatformclock'
        $value.Present | Should -BeTrue
        $value.Value | Should -Be $Expected
    }

    It "matches the element name under tr-TR" {
        $saved = [System.Threading.Thread]::CurrentThread.CurrentCulture
        try {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo('tr-TR')
            (Get-KaanBcdElementValue -EnumText "DISABLEDYNAMICTICK      Yes" -Name 'disabledynamictick').Present | Should -BeTrue
        } finally {
            [System.Threading.Thread]::CurrentThread.CurrentCulture = $saved
        }
    }

    It "reports an absent element" {
        (Get-KaanBcdElementValue -EnumText "identifier              {current}" -Name 'useplatformtick').Present | Should -BeFalse
    }
}
