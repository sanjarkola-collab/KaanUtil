#===========================================================================
# Tests - with no backup, the AI and ads undos return to "value absent", the Windows default
#===========================================================================
# Restore-KaanPolicyBundle is mocked; the defaults each undo hands it are checked.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
}

Describe "Undo defaults of the AI and ads bundles" {
    BeforeEach {
        $script:capturedDefaults = $null
        Mock Write-KaanUiLog { }
        Mock Restore-KaanPolicyBundle { $script:capturedDefaults = @($Defaults); $true }
    }

    It "<Command> -Undo deletes its values instead of writing a fixed number" -TestCases @(
        @{ Command = 'Set-KaanCopilotState' }
        @{ Command = 'Set-KaanClickToDoState' }
        @{ Command = 'Set-KaanAppAiFeatureState' }
        @{ Command = 'Set-KaanWindowsAdsState' }
    ) {
        & $Command -Undo | Out-Null

        $script:capturedDefaults.Count | Should -BeGreaterThan 0
        @($script:capturedDefaults | Where-Object { [string]$_.Value -ne '__ABSENT__' } | ForEach-Object { $_.Name }) | Should -BeNullOrEmpty
    }
}
