#===========================================================================
# Tests - WPFTweaksWindowsAI on Windows builds without the AI components (O2)
#===========================================================================
# Windows 10 and Windows 11 before 24H2 have no WSAIFabricSvc service and no Recall feature. The
# script called Set-Service and Disable-WindowsOptionalFeature regardless, both raised an error,
# and the tweak was reported as failed after its registry part had been applied. The script from
# tweaks.json is run with the system commands mocked.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $tweaks = Get-Content -LiteralPath (Join-Path $script:repoRoot "config\tweaks.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:applyScript = [scriptblock]::Create((@($tweaks.WPFTweaksWindowsAI.InvokeScript) -join "`n"))
    $script:previousLocalAppData = $env:LocalAppData

    function Get-AppxPackage { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($Name) $null = $Name  }
    function Remove-AppxPackage { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Package) $null = $Package  }
    function Get-WindowsOptionalFeature { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param([switch]$Online, $FeatureName, $ErrorAction) $null = $Online, $FeatureName, $ErrorAction  }
    function Disable-WindowsOptionalFeature { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param($FeatureName, [switch]$Online, [switch]$NoRestart) $null = $FeatureName, $Online, $NoRestart  }
}

AfterAll { $env:LocalAppData = $script:previousLocalAppData }

Describe "WPFTweaksWindowsAI apply" {
    BeforeEach {
        $env:LocalAppData = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
        Mock Get-AppxPackage { }
        Mock Remove-AppxPackage { }
        Mock Get-CimInstance { }
        Mock Get-Service { }
        Mock Set-Service { }
        Mock Get-WindowsOptionalFeature { }
        Mock Disable-WindowsOptionalFeature { }
        Mock Write-Host { }
        Mock New-Item { } -ParameterFilter { "$Path" -like 'HKLM:*' }
    }

    It "runs without an error where neither the service nor Recall exists" {
        $ErrorActionPreference = 'Stop'

        { & $script:applyScript } | Should -Not -Throw

        Should -Invoke Set-Service -Times 0 -Exactly
        Should -Invoke Disable-WindowsOptionalFeature -Times 0 -Exactly
    }

    It "disables the service and Recall where they exist and Recall is on" {
        Mock Get-Service { [pscustomobject]@{ Name = 'WSAIFabricSvc' } }
        Mock Get-WindowsOptionalFeature { [pscustomobject]@{ FeatureName = 'Recall'; State = 'Enabled' } }

        & $script:applyScript

        Should -Invoke Set-Service -Times 1 -Exactly -ParameterFilter { $Name -eq 'WSAIFabricSvc' -and $StartupType -eq 'Manual' }
        Should -Invoke Disable-WindowsOptionalFeature -Times 1 -Exactly
    }

    It "leaves Recall alone when it is already off" {
        Mock Get-WindowsOptionalFeature { [pscustomobject]@{ FeatureName = 'Recall'; State = 'Disabled' } }

        & $script:applyScript

        Should -Invoke Disable-WindowsOptionalFeature -Times 0 -Exactly
    }

    It "removes each registered CoreAI version under its own key" {
        Mock Get-AppxPackage { @([pscustomobject]@{ PackageFullName = 'CoreAI_1' }, [pscustomobject]@{ PackageFullName = 'CoreAI_2' }) }

        & $script:applyScript

        Should -Invoke Remove-AppxPackage -Times 2 -Exactly
        Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter { "$Path" -like '*\CoreAI_1' }
        Should -Invoke New-Item -Times 1 -Exactly -ParameterFilter { "$Path" -like '*\CoreAI_2' }
    }
}
