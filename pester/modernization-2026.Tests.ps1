#===========================================================================
# Tests - 2026 Modernization Contracts (SystemDoctor, StealerSentryV2,
#         GZIP Bundle Decoder, Theme #AARRGGBB, Profile Sync Drift Gate)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanSystemDoctor.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Resolve-KaanBundledScript.ps1')
    . (Join-Path $script:repoRoot 'functions\private\Invoke-WinutilThemeChange.ps1')

    function Write-KaanUiLog {
        param($Level, $Component, $Message)
        $null = $Level, $Component, $Message
    }
    function Get-KaanSecureStagingDirectory {
        param($Name, $Component)
        $null = $Name, $Component
        return $script:stagingOverride
    }
    function Get-WinUtilToggleStatus {
        param($Name, [switch]$BypassCache)
        $null = $Name, $BypassCache
        return $true
    }
    function Invoke-WinUtilFontScaling {
        param([double]$ScaleFactor)
        $null = $ScaleFactor
    }
}

Describe 'Invoke-KaanSystemDoctor DISM 3010 & WMI verification' {
    It 'defers SFC when DISM /RestoreHealth exits with 3010 (reboot required)' {
        $script:invokedProcs = [System.Collections.Generic.List[string]]::new()
        function winmgmt {
            param([Parameter(ValueFromRemainingArguments = $true)]$Rest)
            $null = $Rest
            Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value 0
            return 'WMI repository is consistent'
        }
        Mock Start-Process {
            param($FilePath, $ArgumentList, [switch]$Wait, [switch]$PassThru, [switch]$NoNewWindow)
            $null = $ArgumentList, $Wait, $PassThru, $NoNewWindow
            $script:invokedProcs.Add([string]$FilePath)
            if ($FilePath -eq 'dism.exe') {
                return [pscustomobject]@{ ExitCode = 3010 }
            }
            return [pscustomobject]@{ ExitCode = 0 }
        }
        Mock Get-Service { [pscustomobject]@{ Status = 'Running'; StartType = 'Automatic' } }
        Mock Stop-Service {}
        Mock Start-Service {}
        function Get-PhysicalDisk {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Pester 5.8 Mock fails on Storage CDXML PhysicalDiskUsage type in WinPS 5.1.')]
            param()
            @([pscustomobject]@{ FriendlyName = 'NVMe'; Size = 500GB; MediaType = 'SSD'; HealthStatus = 'Healthy'; OperationalStatus = 'OK' })
        }
        Mock Get-ChildItem { @() }

        $report = Invoke-KaanSystemDoctor -RepairAll
        $report.RebootRequired | Should -BeTrue
        $report.SfcDeferred | Should -BeTrue
        ($script:invokedProcs -contains 'dism.exe') | Should -BeTrue
        ($script:invokedProcs -contains 'sfc.exe') | Should -BeFalse
    }

    It 'does not report WMI repair success when /salvagerepository verification stays inconsistent' {
        $script:wmiCallCount = 0
        function winmgmt {
            param([Parameter(ValueFromRemainingArguments = $true)]$Rest)
            $arg0 = if ($Rest -and $Rest.Count -gt 0) { [string]$Rest[0] } else { '' }
            if ($arg0 -eq '/salvagerepository') {
                Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value 1
                return 'WMI repository salvage failed'
            }
            $script:wmiCallCount++
            Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value 0
            return 'WMI repository is inconsistent'
        }
        Mock Start-Process { [pscustomobject]@{ ExitCode = 0 } }
        Mock Get-Service { [pscustomobject]@{ Status = 'Running'; StartType = 'Automatic' } }
        Mock Stop-Service {}
        Mock Start-Service {}
        function Get-PhysicalDisk {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Pester 5.8 Mock fails on Storage CDXML PhysicalDiskUsage type in WinPS 5.1.')]
            param()
            @()
        }
        Mock Get-ChildItem { @() }

        $report = Invoke-KaanSystemDoctor -RepairAll
        $report.WmiRepositoryHealthy | Should -BeFalse
        @($report.RepairsPerformed | Where-Object { $_ -match 'WMI repository basariyla onarildi' }).Count | Should -Be 0
        @($report.IssuesFound | Where-Object { $_ -match 'WMI repository onarimi basarisiz' }).Count | Should -Be 1
        $script:wmiCallCount | Should -BeGreaterOrEqual 2
    }
}

Describe 'Resolve-KaanBundledScript GZIP and legacy plain Base64 decoding' {
    It 'decodes both GZIP:<base64> and plain <base64> embedded scripts with UTF-8 BOM' {
        Add-Type -AssemblyName System.IO.Compression -ErrorAction SilentlyContinue
        $script:stagingOverride = Join-Path $TestDrive 'bin'
        $null = New-Item -ItemType Directory -Path $script:stagingOverride -Force

        $payloadText = "# KaanUtil test script`r`nWrite-Output 'Merhaba Turkce: şğıöüç'`r`n"
        $payloadBytes = [Text.UTF8Encoding]::new($false).GetBytes($payloadText)

        $ms = New-Object System.IO.MemoryStream
        $gz = New-Object System.IO.Compression.GZipStream($ms, [System.IO.Compression.CompressionLevel]::Optimal, $true)
        $gz.Write($payloadBytes, 0, $payloadBytes.Length)
        $gz.Dispose()
        $gzB64 = 'GZIP:' + [Convert]::ToBase64String($ms.ToArray())
        $ms.Dispose()
        $plainB64 = [Convert]::ToBase64String($payloadBytes)

        $emptyRoot = Join-Path $TestDrive 'no_local_root'
        $null = New-Item -ItemType Directory -Path $emptyRoot -Force

        $origSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction Ignore
        try {
            Set-Variable -Name 'sync' -Scope Global -Value @{
                KaanRoot            = $emptyRoot
                DryRun              = $false
                KaanEmbeddedScripts = @{
                    'DriverManager.ps1' = $gzB64
                }
            }

            $pGz = Resolve-KaanBundledScript -Name 'DriverManager.ps1' -Root $emptyRoot
            $pGz | Should -Not -BeNullOrEmpty

            $bytesGz = [IO.File]::ReadAllBytes($pGz)
            ($bytesGz[0] -eq 0xEF -and $bytesGz[1] -eq 0xBB -and $bytesGz[2] -eq 0xBF) | Should -BeTrue
            [IO.File]::ReadAllText($pGz, [Text.Encoding]::UTF8) | Should -Match 'Merhaba Turkce'

            Remove-Item -LiteralPath $pGz -Force -ErrorAction SilentlyContinue
            $sync.KaanEmbeddedScripts = @{ 'DriverManager.ps1' = $plainB64 }
            $pPlain = Resolve-KaanBundledScript -Name 'DriverManager.ps1' -Root $emptyRoot
            $pPlain | Should -Not -BeNullOrEmpty
            $bytesPlain = [IO.File]::ReadAllBytes($pPlain)
            ($bytesPlain[0] -eq 0xEF -and $bytesPlain[1] -eq 0xBB -and $bytesPlain[2] -eq 0xBF) | Should -BeTrue
            $bytesGz.Length | Should -Be $bytesPlain.Length
        } finally {
            if ($null -ne $origSync) {
                Set-Variable -Name 'sync' -Scope Global -Value $origSync
            } else {
                Remove-Variable -Name 'sync' -Scope Global -ErrorAction Ignore
            }
        }
    }
}

Describe 'Invoke-WinutilThemeChange #AARRGGBB color companion support' {
    It 'parses 8-digit #AARRGGBB companion colors without throwing' {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase -ErrorAction SilentlyContinue
        $fakeRes = [System.Windows.ResourceDictionary]::new()
        $fakeForm = [pscustomobject]@{ Resources = $fakeRes }
        $fakeForm | Add-Member -MemberType ScriptMethod -Name 'FindName' -Value {
            param([string]$Name)
            $null = $Name
            return $null
        }
        $origSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction Ignore
        try {
            Set-Variable -Name 'sync' -Scope Global -Value @{
                preferences = @{ theme = 'Dark' }
                Form        = $fakeForm
                configs     = @{
                    themes = [pscustomobject]@{
                        shared = [pscustomobject]@{}
                        Dark   = [pscustomobject]@{
                            BorderColor                    = '#80112233'
                            ButtonBackgroundMouseoverColor = '#445566'
                            MainBackgroundColor            = '#151921'
                        }
                    }
                }
            }
            { Invoke-WinutilThemeChange -theme 'Dark' } | Should -Not -Throw
            $fakeRes.Contains('CBorderColor') | Should -BeTrue
            $fakeRes['CBorderColor'].A | Should -Be 0x80
            $fakeRes['CBorderColor'].R | Should -Be 0x11
            $fakeRes['CBorderColor'].G | Should -Be 0x22
            $fakeRes['CBorderColor'].B | Should -Be 0x33
            $fakeRes.Contains('CButtonBackgroundMouseoverColor') | Should -BeTrue
            $fakeRes['CButtonBackgroundMouseoverColor'].A | Should -Be 0xFF
        } finally {
            if ($null -ne $origSync) {
                Set-Variable -Name 'sync' -Scope Global -Value $origSync
            } else {
                Remove-Variable -Name 'sync' -Scope Global -ErrorAction Ignore
            }
        }
    }
}

Describe '2026 Deep De-AI (RemoveWindowsAI MIT) & AtlasOS v0.6.2 Clean-Room Tweaks' {
    It 'includes the 17 new 2026 RemoveWindowsAI policy keys in Get-KaanAiPolicyCatalog' {
        . (Join-Path $script:repoRoot 'functions\private\Get-KaanAiPolicyCatalog.ps1')
        $all = @(Get-KaanAiPolicyCatalog -Section 'All')
        $expectedNames = @(
            'AllowRecallExport', 'DisableAgentConnectors', 'DisableAgentWorkspaces', 'DisableRemoteAgentConnectors',
            'LetAppsAccessSystemAIModels', 'LetAppsAccessForegroundText', 'SetCopilotHardwareKey',
            'DisableCopilotPinScreen', 'AutoStartDelayEnabled', 'IsCompanionWindowAvailable',
            'AgentActivationEnabled', 'InsightsEnabled', 'AllowBrowsingWithCopilot',
            'CopilotNewTabPageEnabled', 'M365LinksAutoOpenCopilotEnabled',
            'CopilotAddressBarSuggestionsEnabled', 'disabletraining'
        )
        foreach ($name in $expectedNames) {
            @($all | Where-Object { $_.Name -eq $name }).Count | Should -BeGreaterOrEqual 1 -Because "catalog must include $name"
        }
    }

    It 'defines the 4 reversible AtlasOS v0.6.2 clean-room tweaks across kaantweaks.json and kaanconfig.json' {
        $kt = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaantweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $kc = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaanconfig.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in @(
            'WPFTweaksAtlasFaultTolerantHeap',
            'WPFTweaksAtlasTimerCoalescing',
            'WPFTweaksAtlasDisableSleepStudyAndAppArchiving',
            'WPFTweaksAtlasHardenRemoteAssistance'
        )) {
            $entry = if ($kt.PSObject.Properties[$key]) { $kt.$key } else { $kc.$key }
            $entry | Should -Not -BeNullOrEmpty -Because "$key must exist"
            $entry.function | Should -Be 'Invoke-KaanCrysisTweak'
            @($entry.registry).Count | Should -BeGreaterOrEqual 1
            foreach ($reg in @($entry.registry)) {
                $reg.Path | Should -Not -BeNullOrEmpty
                $reg.Name | Should -Not -BeNullOrEmpty
                $null -ne $reg.PSObject.Properties['OriginalValue'] | Should -BeTrue
            }
        }
    }
}

Describe 'Round 3 CrapFixer/Sophia Tweaks and SystemDoctor RebootReasons/UWF' {
    It 'defines the surviving MIT-inspired hardening and privacy tweaks across kaantweaks.json and kaanconfig.json' {
        $kt = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaantweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $kc = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaanconfig.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($key in @(
            'WPFTweaksCrapFixerAutoRunHardening',
            'WPFTweaksCrapFixerSpeechAndNarratorPrivacy',
            'WPFTweaksWin11StartMorePinsLayout'
        )) {
            $entry = if ($kt.PSObject.Properties[$key]) { $kt.$key } else { $kc.$key }
            $entry | Should -Not -BeNullOrEmpty -Because "$key must exist"
            $entry.function | Should -Be 'Invoke-KaanCrysisTweak'
            foreach ($reg in @($entry.registry)) {
                $null -ne $reg.PSObject.Properties['OriginalValue'] | Should -BeTrue
                [string]$reg.Value | Should -Not -Be ([string]$reg.OriginalValue)
            }
        }
    }

    It 'exposes RebootReasons list and UwfProtected boolean from Invoke-KaanSystemDoctor -DryRun' {
        function winmgmt {
            param([Parameter(ValueFromRemainingArguments = $true)]$Rest)
            $null = $Rest
            Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value 0
            return 'WMI repository is consistent'
        }
        Mock Get-Service { [pscustomobject]@{ Status = 'Running'; StartType = 'Automatic' } }
        function Get-PhysicalDisk {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Pester 5.8 Mock fails on Storage CDXML PhysicalDiskUsage type in WinPS 5.1.')]
            param()
            @()
        }
        $rep = Invoke-KaanSystemDoctor -DryRun
        $null -ne $rep.PSObject.Properties['RebootReasons'] | Should -BeTrue
        $null -ne $rep.PSObject.Properties['UwfProtected'] | Should -BeTrue
        $rep.UwfProtected | Should -BeOfType [bool]
    }
}

Describe 'Phase 1 & 3 2026 Final Contracts (RAW:, Edge AI, LLMNR, Doctor Firmware)' {
    It 'round-trips RAW: bundled scripts containing line-start here-string terminators, sentinel text, and Turkish chars' {
        $script:stagingOverride = Join-Path $TestDrive 'bin_raw'
        $null = New-Item -ItemType Directory -Path $script:stagingOverride -Force
        $sample = "# KaanUtil RAW test`r`n`$x = @'`r`nsatir1 <<KAAN_HS_AT>>`r`n'@`r`n  '@`r`nWrite-Output 'şğıöüçİĞÜŞÖÇ'`r`n"
        $escaped = $sample.Replace('<<KAAN_HS_AT>>', '<<KAAN_HS_AT_ESC>>')
        $escaped = [regex]::Replace($escaped, "(?m)^([ \t]*)'@", "`$1'<<KAAN_HS_AT>>")
        $rawLiteral = 'RAW:' + $escaped
        $emptyRoot = Join-Path $TestDrive 'empty_raw_root'
        $null = New-Item -ItemType Directory -Path $emptyRoot -Force
        $origSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction Ignore
        try {
            Set-Variable -Name 'sync' -Scope Global -Value @{
                KaanRoot            = $emptyRoot
                DryRun              = $false
                KaanEmbeddedScripts = @{ 'DriverManager.ps1' = $rawLiteral }
            }
            $outPath = Resolve-KaanBundledScript -Name 'DriverManager.ps1' -Root $emptyRoot
            $outPath | Should -Not -BeNullOrEmpty
            $decoded = [IO.File]::ReadAllText($outPath, [Text.Encoding]::UTF8)
            if ($decoded.Length -gt 0 -and $decoded[0] -eq [char]0xFEFF) { $decoded = $decoded.Substring(1) }
            $decoded | Should -Be $sample
        } finally {
            if ($null -ne $origSync) { Set-Variable -Name 'sync' -Scope Global -Value $origSync }
            else { Remove-Variable -Name 'sync' -Scope Global -ErrorAction Ignore }
        }
    }

    It 'includes the 3 Win11Debloat #1004 Edge AI policy keys in Get-KaanAiPolicyCatalog' {
        . (Join-Path $script:repoRoot 'functions\private\Get-KaanAiPolicyCatalog.ps1')
        $all = @(Get-KaanAiPolicyCatalog -Section 'All')
        foreach ($name in @('CopilotCoworkToolActionsEnabled', 'RemixAvailability', 'BlueprintGWAAvailability')) {
            @($all | Where-Object { $_.Name -eq $name -and $_.Value -eq 0 }).Count | Should -BeGreaterOrEqual 1 -Because "catalog must disable $name"
        }
    }

    It 'enforces single-owner uniqueness across tweaks.json, kaantweaks.json, and kaanconfig.json' {
        $kt = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaantweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $kc = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaanconfig.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $tw = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\tweaks.json') -Raw -Encoding UTF8 | ConvertFrom-Json

        $kc.WPFTweaksHardenLlmnrMulticast | Should -Not -BeNullOrEmpty

        $seen = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
        $dups = [System.Collections.Generic.List[string]]::new()
        foreach ($cfg in @($tw, $kt, $kc)) {
            foreach ($prop in $cfg.PSObject.Properties) {
                if ($prop.Name.StartsWith('_', [StringComparison]::Ordinal)) { continue }
                foreach ($reg in @($prop.Value.registry)) {
                    if ($null -eq $reg -or [string]::IsNullOrWhiteSpace([string]$reg.Path) -or [string]::IsNullOrWhiteSpace([string]$reg.Name)) { continue }
                    $k = (([string]$reg.Path).TrimEnd('\') + '|' + [string]$reg.Name).ToUpperInvariant()
                    if (-not $seen.Add($k)) { $dups.Add("$($prop.Name):$k") }
                }
            }
        }
        $dups.Count | Should -Be 0 -Because ($dups -join '; ')
    }

    It 'evaluates LLMNR hardening cleanly via Get-KaanTweakCurrentState and Get-KaanTweakDiffPreview (read-only)' {
        . (Join-Path $script:repoRoot 'functions\public\Get-KaanTweakCurrentState.ps1')
        . (Join-Path $script:repoRoot 'functions\public\Get-KaanTweakDiffPreview.ps1')
        $kc = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\kaanconfig.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $origSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction Ignore
        try {
            Set-Variable -Name 'sync' -Scope Global -Value @{ configs = @{ tweaks = $kc } }
            $k = 'WPFTweaksHardenLlmnrMulticast'
            $st = Get-KaanTweakCurrentState -TweakEntry $kc.$k -TweakKey $k -SkipSlowCim
            @('Applied', 'NotApplied', 'Blocked', 'Unknown') | Should -Contain $st
            $prev = Get-KaanTweakDiffPreview -TweakKeys @($k)
            @($prev.Items).Count | Should -Be 1
        } finally {
            if ($null -ne $origSync) { Set-Variable -Name 'sync' -Scope Global -Value $origSync }
            else { Remove-Variable -Name 'sync' -Scope Global -ErrorAction Ignore }
        }
    }

    It 'exposes FirmwareMode and SecureBootEnabled in Invoke-KaanSystemDoctor -DryRun' {
        function winmgmt {
            param([Parameter(ValueFromRemainingArguments = $true)]$Rest)
            $null = $Rest
            Set-Variable -Name 'LASTEXITCODE' -Scope Global -Value 0
            return 'WMI repository is consistent'
        }
        Mock Get-Service { [pscustomobject]@{ Status = 'Running'; StartType = 'Automatic' } }
        function Get-PhysicalDisk {
            [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidOverwritingBuiltInCmdlets', '', Justification = 'Pester 5.8 Mock fails on Storage CDXML PhysicalDiskUsage type in WinPS 5.1.')]
            param()
            @()
        }
        $rep = Invoke-KaanSystemDoctor -DryRun
        $null -ne $rep.PSObject.Properties['FirmwareMode'] | Should -BeTrue
        $null -ne $rep.PSObject.Properties['SecureBootEnabled'] | Should -BeTrue
        @('UEFI', 'Legacy', 'Unknown') | Should -Contain $rep.FirmwareMode
    }
}
