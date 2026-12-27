#===========================================================================
# Tests - Refactor Contracts (Button Routing, DryRun, Registry, Doctor, Optimizer)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:functionRoot = Join-Path $script:repoRoot "functions"
    . (Join-Path $script:functionRoot "private\Write-KaanUiLog.ps1")
    . (Join-Path $script:functionRoot "private\New-KaanResult.ps1")
    . (Join-Path $script:functionRoot "private\Test-KaanDryRunBlocked.ps1")
    . (Join-Path $script:functionRoot "private\Resolve-KaanRegistryTarget.ps1")
    . (Join-Path $script:functionRoot "private\Get-KaanCachedCimInstance.ps1")
    . (Join-Path $script:functionRoot "public\Invoke-WPFButton.ps1")
    . (Join-Path $script:functionRoot "public\Invoke-KaanSmartOptimizer.ps1")
    . (Join-Path $script:functionRoot "public\Invoke-KaanSystemDoctor.ps1")
    . (Join-Path $script:functionRoot "public\Test-KaanHealthCheck.ps1")
    . (Join-Path $script:functionRoot "public\Uninstall-KaanSysmon.ps1")
    . (Join-Path $script:functionRoot "public\Invoke-KaanBrowserSessionShield.ps1")

    function Write-WinUtilLog { param($Level, $Component, $Message, [switch]$Detail) $null = $Level, $Component, $Message, $Detail  }
    function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message  }
    function Step-WinUtilJob { param($Status, $Percent, $State, [switch]$Hide) $null = $Status, $Percent, $State, $Hide  }
    function Start-WinUtilJob { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param($Name, $Description, $Parameters, $ScriptBlock) $null = $Name, $Description, $Parameters, $ScriptBlock  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon); $null = $Message, $Title, $Button, $Icon;  return "OK" }
    function Invoke-WPFPresets { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param($preset, [string]$checkboxfilterpattern, [switch]$imported) $null = $preset, $checkboxfilterpattern, $imported  }
    function Invoke-WPFtweaksbutton { }
    function Invoke-WPFundoall { }
    function Get-PhysicalDisk { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Test shim is intentionally mocked by Pester.')] param() @() }
}

Describe "Invoke-WPFButton OrdinalIgnoreCase & DryRun Parity" {
    BeforeEach {
        $script:dryRunCalls = [System.Collections.Generic.List[string]]::new()
        $tweakList = [System.Collections.Generic.List[string]]::new()
        $tweakList.Add('WPFTweaksTelemetry')
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            ActiveJob      = $null
            DryRun         = $true
            selectedApps   = [System.Collections.Generic.List[string]]::new()
            selectedTweaks = $tweakList
            selectedAppx   = [System.Collections.Generic.List[string]]::new()
            preferences    = @{ packagemanager = 'Winget' }
            configs        = @{ feature = [pscustomobject]@{}; crysisconfig = [pscustomobject]@{} }
        }))
        Mock Test-KaanDryRunBlocked {
            param($Action, $Detail)
            $script:dryRunCalls.Add("$Action|$Detail")
            return $true
        }
    }

    It "blocks both WPFTweaksbutton and lowercase WPFtweaksbutton in DryRun" {
        Invoke-WPFButton -Button "WPFTweaksbutton"
        Invoke-WPFButton -Button "WPFtweaksbutton"

        $script:dryRunCalls.Count | Should -Be 2
        $script:dryRunCalls[0] | Should -Match 'WPFTweaksTelemetry'
        $script:dryRunCalls[1] | Should -Match 'WPFTweaksTelemetry'
    }

    It "blocks both WPFUndoall and lowercase WPFundoall in DryRun" {
        Invoke-WPFButton -Button "WPFUndoall"
        Invoke-WPFButton -Button "WPFundoall"

        $script:dryRunCalls.Count | Should -Be 2
    }

    It "routes both WPFstandard/WPFStandard and WPFminimal/WPFMinimal in Invoke-WPFButtonAction" {
        Mock Invoke-WPFPresets { }
        Invoke-WPFButtonAction -Button "WPFstandard"
        Invoke-WPFButtonAction -Button "WPFStandard"
        Invoke-WPFButtonAction -Button "WPFminimal"
        Invoke-WPFButtonAction -Button "WPFMinimal"

        Should -Invoke Invoke-WPFPresets -Times 4 -Exactly
    }
}

Describe "Resolve-KaanRegistryTarget Split-UAC Behavior" {
    It "does not redirect HKCU when interactive SID equals current process SID" {
        $currentSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ KaanInteractiveUserSid = $currentSid }))
        $res = Resolve-KaanRegistryTarget -Path 'HKCU:\Software\KaanUtilTest'

        $res.IsRedirected | Should -BeFalse
        $res.ResolvedPath | Should -Be 'HKCU:\Software\KaanUtilTest'
    }

    It "preserves OriginalValue on WPFTweaksIPv6Mode and WPFMultiplaneOverlay" {
        $tweaks = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\tweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $tweaks.WPFTweaksIPv6Mode.registry[0].OriginalValue | Should -Be '<RemoveEntry>'
        $tweaks.WPFMultiplaneOverlay.registry[0].OriginalValue | Should -Be '<RemoveEntry>'
        $tweaks.WPFMultiplaneOverlay.registry[1].OriginalValue | Should -Be '<RemoveEntry>'
    }
}

Describe "SmartOptimizer, SystemDoctor & HealthCheck Offline/DryRun" {
    It "skips GoodbyeDPI in SmartOptimizer when global Offline is true" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Offline = $true; DryRun = $true }))
        Mock Get-KaanCachedCimInstance {
            param($ClassName)
            if ($ClassName -eq 'Win32_Processor') {
                return @([pscustomobject]@{ Name = 'AMD Ryzen 7 7800X3D 8-Core Processor'; NumberOfCores = 8; NumberOfLogicalProcessors = 16 })
            }
            if ($ClassName -eq 'Win32_ComputerSystem') {
                return @([pscustomobject]@{ TotalPhysicalMemory = 34359738368; PCSystemType = 1 })
            }
            return @()
        }
        Mock Get-CimInstance { @() }

        $prevNextDnsId = $env:KAANUTIL_NEXTDNS_PROFILE_ID
        try {
            $env:KAANUTIL_NEXTDNS_PROFILE_ID = 'abc123'
            $res = Invoke-KaanSmartOptimizer -DryRun
            $res.RecommendedTweaks | Should -Not -Contain 'WPFTweaksGoodbyeDpi'
            $res.RecommendedTweaks | Should -Not -Contain 'WPFTweaksNextDnsStrict'
            $res.RecommendedTweaks | Should -Contain 'WPFCrysisNextDnsDoH'
        } finally {
            if ($null -eq $prevNextDnsId) { Remove-Item Env:\KAANUTIL_NEXTDNS_PROFILE_ID -ErrorAction SilentlyContinue }
            else { $env:KAANUTIL_NEXTDNS_PROFILE_ID = $prevNextDnsId }
        }
    }

    It "never calls Clear-DnsClientCache in SystemDoctor -DryRun" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Offline = $true; DryRun = $true }))
        Mock Clear-DnsClientCache { throw 'Clear-DnsClientCache must not run in DryRun' }
        Mock Get-NetIPConfiguration { @() }
        Mock Get-Service { @() }

        { Invoke-KaanSystemDoctor -DryRun } | Should -Not -Throw
        Should -Invoke Clear-DnsClientCache -Times 0 -Exactly
    }

    It "skips online DoH HTTP probe in Test-KaanHealthCheck when sync.Offline is true" {
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Offline = $true }))
        Mock Invoke-WebRequest { throw 'Network call must not run when Offline=true' }
        Mock Get-Service { $null }
        Mock Get-NetAdapter { @() }

        $hc = Test-KaanHealthCheck
        $hc | Should -Not -BeNullOrEmpty
        Should -Invoke Invoke-WebRequest -Times 0 -Exactly
    }
}

Describe "Sysmon Uninstall & BrowserSessionShield Security" {
    It "checks Authenticode signature before executing Sysmon uninstall" {
        $src = Get-Content -LiteralPath (Join-Path $script:repoRoot 'functions\public\Uninstall-KaanSysmon.ps1') -Raw -Encoding UTF8
        $src | Should -Match 'Get-AuthenticodeSignature'
        $src | Should -Match '-accepteula'
    }

    It "strips --user-data-dir and quoted --load-extension in BrowserSessionShield" {
        $src = Get-Content -LiteralPath (Join-Path $script:repoRoot 'functions\public\Invoke-KaanBrowserSessionShield.ps1') -Raw -Encoding UTF8
        $src | Should -Match '--user-data-dir='
        $src | Should -Match '--load-extension='
    }
}
