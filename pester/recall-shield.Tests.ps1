#===========================================================================
# Tests - Invoke-KaanRecallShield / Undo-KaanRecallShield round trip
#===========================================================================
# The registry is a hashtable: Test-Path, Get-ItemProperty, Remove-ItemProperty
# and Set-KaanRegistry are replaced for HKLM:/HKCU: paths, and the policy-bundle
# backup lives under TestDrive. Nothing touches the machine.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanRecallShield.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-KaanWindowsPolish.ps1")
    . (Join-Path $script:repoRoot "functions\private\Get-KaanOriginalBackupFile.ps1")
    function Write-KaanUiLog { param($Level, $Component, $Message) }
    function Get-KaanLegacyBackupRoot { $null }
    function Test-KaanTrustedStateFile { param($Path) $true }
    function Set-KaanSecureDirectory { param($Path, $Component, [switch]$DryRun) $null = New-Item -ItemType Directory -Path $Path -Force; $true }
    function Set-KaanRegistry {
        param($Path, $Name, $Type, $Value, [switch]$DryRun)
        $script:registry["$Path\$Name"] = $Value
        $script:writes++
        return $true
    }

    $script:ai = "Policies\Microsoft\Windows\WindowsAI"
    $script:copilot = "Policies\Microsoft\Windows\WindowsCopilot"
}

Describe "Recall Shield" {
    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{ winutildir = (Join-Path $TestDrive ([guid]::NewGuid())); DryRun = $false })
        $script:backupDir = Join-Path $script:sync.winutildir "backups"
        Mock Get-KaanBackupRoot { $script:backupDir }
        $script:registry = @{}
        $script:writes = 0

        Mock Test-Path { $true } -ParameterFilter { $LiteralPath -like 'HK*' }
        # -LiteralPath and -Name are string[]; a hashtable key built from the array would not match
        Mock Get-ItemProperty {
            $valueName = [string]@($Name)[0]
            $key = "$(@($LiteralPath)[0])\$valueName"
            if ($script:registry.ContainsKey($key)) { [pscustomobject]@{ $valueName = $script:registry[$key] } }
        } -ParameterFilter { $LiteralPath -like 'HK*' }
        Mock Remove-ItemProperty { $script:registry.Remove("$(@($LiteralPath)[0])\$(@($Name)[0])") } -ParameterFilter { $LiteralPath -like 'HK*' }
    }

    It "writes only documented WindowsAI and WindowsCopilot policies" {
        $names = @(Get-KaanRecallShieldValues | ForEach-Object { $_.Name } | Sort-Object -Unique)

        $names | Should -Contain "DisableAIDataAnalysis"
        $names | Should -Contain "DisableClickToDo"
        $names | Should -Contain "TurnOffWindowsCopilot"
        $names | Should -Not -Contain "TurnOffRecall"
    }

    It "puts back a value that was already there and removes the ones that were not" {
        $gpo = "HKLM:\SOFTWARE\$script:copilot\TurnOffWindowsCopilot"
        $script:registry[$gpo] = 1
        $script:registry["HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\ShowCopilotButton"] = 1

        Invoke-KaanRecallShield | Should -BeTrue
        $script:registry["HKLM:\SOFTWARE\$script:ai\DisableAIDataAnalysis"] | Should -Be 1
        $script:registry["HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\ShowCopilotButton"] | Should -Be 0
        @(Get-ChildItem -LiteralPath $script:backupDir -Filter "Policy_RecallShield_*.json").Count | Should -Be 1

        Undo-KaanRecallShield | Should -BeTrue

        $script:registry[$gpo] | Should -Be 1
        $script:registry["HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\ShowCopilotButton"] | Should -Be 1
        $script:registry.ContainsKey("HKLM:\SOFTWARE\$script:ai\DisableAIDataAnalysis") | Should -BeFalse
        $script:registry.ContainsKey("HKCU:\Software\$script:ai\DisableClickToDo") | Should -BeFalse
        $script:registry.Count | Should -Be 2
    }

    It "removes the shield and the old TurnOffRecall values when no backup exists" {
        foreach ($v in Get-KaanRecallShieldValues) { $script:registry["$($v.Path)\$($v.Name)"] = $v.Value }
        $script:registry["HKLM:\SOFTWARE\$script:ai\TurnOffRecall"] = 1
        $script:registry["HKCU:\Software\$script:ai\TurnOffRecall"] = 1

        Undo-KaanRecallShield | Should -BeTrue

        $script:registry.Count | Should -Be 0
    }

    It "changes nothing and takes no backup in DryRun" {
        $script:sync.DryRun = $true

        Invoke-KaanRecallShield | Should -BeTrue
        Undo-KaanRecallShield | Should -BeTrue

        $script:writes | Should -Be 0
        $script:registry.Count | Should -Be 0
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
        Test-Path -LiteralPath $script:backupDir | Should -BeFalse
    }
}
