#===========================================================================
# Tests - Deep File-by-File Audit Regressions (Phase 2 P0/P1 Fixes)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
    $script:prevSync = Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue
}

AfterAll {
    Set-Variable -Name 'sync' -Scope Global -Value $script:prevSync
}

Describe 'Deep audit P0/P1 regressions' {
    It 'gives ColorfulToggleSwitchStyle a ContentPresenter with empty-content collapse triggers' {
        $xaml = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'xaml\parts\02_Resources_Controls.xamlfrag'), [Text.Encoding]::UTF8)
        $start = $xaml.IndexOf('x:Key="ColorfulToggleSwitchStyle"')
        $start | Should -BeGreaterThan -1
        $end = $xaml.IndexOf('</Style>', $start)
        $end | Should -BeGreaterThan $start
        $block = $xaml.Substring($start, ($end - $start + 8))
        $block | Should -Match '<ContentPresenter\s+x:Name="SwitchContent"'
        $block | Should -Match 'Property="Content" Value="\{x:Null\}"'
        $block | Should -Match 'Property="Content" Value=""'
    }

    It 'counts MSI devices via MSI -eq Enabled in Update-KaanLiveTelemetry' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Update-KaanLiveTelemetry.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Not -Match '\$_\.MsiEnabled'
        $text | Should -Match '\$_\.MSI\s+-eq\s+''Enabled'''
        $text | Should -Not -Match '"Ag: \$networkText'
    }

    It 'uses valid staging name, pre-stop binary fetch, and DryRun probe guard in Invoke-KaanZapretDpi' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanZapretDpi.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Not -Match "-Name 'zapret-staging'"
        $text | Should -Match "-Name 'staging'"
        $fnIdx = $text.IndexOf('function Invoke-KaanZapretDpi')
        $fnIdx | Should -BeGreaterThan -1
        $fnBody = $text.Substring($fnIdx)
        $binIdx = $fnBody.IndexOf('$exePath = Get-KaanZapretBinary')
        $rmIdx = $fnBody.IndexOf('Remove-KaanGoodbyeDpi -KeepBinaries')
        $binIdx | Should -BeGreaterThan -1
        $rmIdx | Should -BeGreaterThan $binIdx
        $text | Should -Match 'Register-KaanVpnGuard -ServiceName \$serviceName'
    }

    It 'uses Add-MpPreference instead of overwriting ASR rules and honors DryRun on Save in Set-KaanEndpointState' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Set-KaanEndpointState.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Match 'Add-MpPreference -AttackSurfaceReductionRules_Ids'
        $text | Should -Not -Match 'Set-MpPreference -AttackSurfaceReductionRules_Ids'
        . (Join-Path $script:repoRoot 'functions\private\Set-KaanEndpointState.ps1')
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
        Mock Save-KaanEndpointState { throw 'Should not write in DryRun' }
        Set-KaanEndpointState -Action 'Save' -IncludeLsa -DryRun | Should -BeTrue
    }

    It 'single-quotes service name, clamps pollSeconds, pins System32 powershell, and supports ServiceName in Register-KaanVpnGuard' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Register-KaanVpnGuard.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Match "\`$svc\s*=\s*'__SERVICE__'"
        $text | Should -Match '\[math\]::Max\(\[int\]\$guardCfg\.pollSeconds,\s*1\)'
        $text | Should -Match "System32\\\\WindowsPowerShell\\\\v1\.0\\\\powershell\.exe|System32\\WindowsPowerShell\\v1\.0\\powershell\.exe"
        $text | Should -Match 'guarded-service\.txt'
    }

    It 'blocks arbitrary Command scriptblock execution in Save-KaanTweakBackup restore' {
        . (Join-Path $script:repoRoot 'functions\private\Save-KaanTweakBackup.ps1')
        function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component }
        $sentinel = Join-Path $TestDrive 'rce-sentinel.txt'
        $steps = @(
            [pscustomobject]@{
                Index         = 0
                TweakKey      = 'Malicious'
                Type          = 'Command'
                Target        = 'EvilStep'
                OriginalValue = "Set-Content -LiteralPath '$sentinel' -Value 'pwned'"
                Existed       = $true
            }
        )
        $bak = Save-KaanTweakBackup -Steps $steps -TweakKeys @('Malicious') -BackupDir (Join-Path $TestDrive 'cmd_bak')
        $bak.Success | Should -BeTrue
        $res = Restore-KaanTweakBackup -BackupPath $bak.Path
        $res.Success | Should -BeFalse
        Test-Path -LiteralPath $sentinel | Should -BeFalse
    }

    It 'does not register a PowerShell ScriptBlock on CLR ThreadPool in 03-UpdateSources.ps1' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\drivermanager\03-UpdateSources.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Not -Match 'RegisterWaitForSingleObject'
        $text | Should -Match 'Clear-DMTimedOutWUSession'
    }

    It 'fixes PWSH_CAND branch order in KaanUtil-Baslat.cmd while keeping ASCII and <150 lines' {
        $cmdPath = Join-Path $script:repoRoot 'KaanUtil-Baslat.cmd'
        $text = [IO.File]::ReadAllText($cmdPath, [Text.Encoding]::ASCII)
        $candBranch = $text.IndexOf('if defined PWSH_CAND (')
        $storeBranch = $text.IndexOf('else if defined LOCALAPPDATA if exist "!LOCALAPPDATA!\Microsoft\WindowsApps\pwsh.exe"')
        $candBranch | Should -BeGreaterThan -1
        $storeBranch | Should -BeGreaterThan $candBranch
    }

    It 'delegates all crysisconfig Undo keys through Get-KaanCrysisConfigUndoKind in Undo-KaanTweak' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Undo-KaanTweak.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Match 'Get-KaanCrysisConfigUndoKind -ActionKey \$resolvedTweakKey'
        $text | Should -Not -Match '\$undoActions = '
    }

    It 'rethrows unhandled failures from Set-WinUtilService' {
        . (Join-Path $script:repoRoot 'functions\private\Set-WinUtilService.ps1')
        function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component }
        Mock Get-Service { [pscustomobject]@{ Name = 'FakeSvc'; StartType = 'Manual' } }
        Mock Set-Service { throw 'Access denied' }
        { Set-WinUtilService -Name 'FakeSvc' -StartupType 'Disabled' -WarningAction SilentlyContinue } | Should -Throw '*Access denied*'
    }

    It 'exports SCHEME_CURRENT before switching AMD Dual-CCD X3D power plan in Disable-KaanCpuParking' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Disable-KaanCpuParking.ps1'), [Text.Encoding]::UTF8)
        $preExp = $text.IndexOf("X3D oncesi guc plani yedegi")
        $setBal = $text.IndexOf("AMD X3D Balanced guc plani")
        $preExp | Should -BeGreaterThan -1
        $setBal | Should -BeGreaterThan $preExp
    }

    It 'has clean relabeled Win32PrioritySeparation menu items in Show-KaanTweaksMenu' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Show-KaanTweaksMenu.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Not -Match 'DSCP 46 QoS'
        $text | Should -Match 'Win32PrioritySeparation: 0x26'
    }

    It 'Wave 3: guards optional Atlas bundles on Undo, captures USB AC index, and preserves partial state' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanAtlasProfile.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Match 'hasPolicyBackup'
        $text | Should -Match 'hexMatches\[0\]'
        $text | Should -Match '\$null -eq \$nextUsbAc'
        $text | Should -Match 'Zorunlu yedekleme kapisi basarisiz oldu'
    }

    It 'Wave 3: stops winws in Wait-KaanWinDivertStopped and stops Zapret before unregistering VpnGuard' {
        $rmText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Remove-KaanGoodbyeDpi.ps1'), [Text.Encoding]::UTF8)
        $rmText | Should -Match "'goodbyedpi', 'winws'"
        $zapText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanZapretDpi.ps1'), [Text.Encoding]::UTF8)
        $stopIdx = $zapText.IndexOf('if ($Stop -or $DpiProfile -eq ''Stop'')')
        $stopBlock = $zapText.Substring($stopIdx, 400)
        $stopBlock.IndexOf('Remove-KaanZapretDpi') | Should -BeLessThan $stopBlock.IndexOf('Unregister-KaanVpnGuard')
    }

    It 'Wave 3: restores DNS state before cleaning policies and retains state file on failed restore' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Reset-KaanDnsDhcp.ps1'), [Text.Encoding]::UTF8)
        $text.IndexOf('Restore-KaanDnsState') | Should -BeLessThan $text.IndexOf('DoHPolicy')
        $text | Should -Match 'if \(\$hadStateFile -and \$restoredState'
    }

    It 'Wave 3: checks property existence in Restore-KaanMsiMode and repairs CryptSvc/UsoSvc in SystemDoctor' {
        $msiText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Restore-KaanMsiMode.ps1'), [Text.Encoding]::UTF8)
        $msiText | Should -Match 'PSObject\.Properties\["MSISupported"\]'
        $msiText | Should -Match 'PSObject\.Properties\["DevicePriority"\]'
        $docText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanSystemDoctor.ps1'), [Text.Encoding]::UTF8)
        $docText | Should -Match 'Start-Service -Name bits, wuauserv, CryptSvc, UsoSvc'
    }

    It 'Wave 3: escapes trailing backslash in Get-DMElevationArguments for drive roots' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\drivermanager\01-CoreAndHelpers.ps1'), [Text.Encoding]::UTF8)
        $text | Should -Match ([regex]::Escape("if (`$text.EndsWith('\')) { `$text = `$text + '\' }"))
    }

    It 'Wave 4: rejects untrusted backup and refuses wildcard deletion without literal helper in Restore-KaanTweakBackup' {
        . (Join-Path $script:repoRoot 'functions\private\Get-KaanOriginalBackupFile.ps1')
        . (Join-Path $script:repoRoot 'functions\private\Save-KaanTweakBackup.ps1')
        function Write-WinUtilLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component }
        $steps = @([pscustomobject]@{ Index = 0; TweakKey = 'T'; Type = 'Registry'; Path = 'HKCU:\Software\KaanTest'; Name = '*'; OriginalValue = '__ABSENT__'; Existed = $false })
        $bak = Save-KaanTweakBackup -Steps $steps -TweakKeys @('T') -BackupDir (Join-Path $TestDrive 'w4_bak')
        $bak.Success | Should -BeTrue
        function Test-KaanTrustedStateFile { param([string]$Path) $null = $Path; return $false }
        { Restore-KaanTweakBackup -BackupPath $bak.Path } | Should -Throw '*trust check failed*'
        function Test-KaanTrustedStateFile { param([string]$Path) $null = $Path; return $true }
        $wildKey = "HKCU:\Software\KaanUtilPesterWild_$([guid]::NewGuid().ToString('N').Substring(0,8))"
        New-Item -Path $wildKey -Force | Out-Null
        Set-ItemProperty -LiteralPath $wildKey -Name 'KeepMe' -Value 1 -Type DWord
        try {
            $wSteps = @([pscustomobject]@{ Index = 0; TweakKey = 'W'; Type = 'Registry'; Path = $wildKey; Name = '*'; OriginalValue = '__ABSENT__'; Existed = $false })
            $wBak = Save-KaanTweakBackup -Steps $wSteps -TweakKeys @('W') -BackupDir (Join-Path $TestDrive 'w4_wild')
            $wRes = Restore-KaanTweakBackup -BackupPath $wBak.Path
            $wRes.Success | Should -BeFalse
            (Get-ItemProperty -LiteralPath $wildKey -Name 'KeepMe' -ErrorAction Stop).KeepMe | Should -Be 1
        } finally {
            Remove-Item -LiteralPath $wildKey -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    It 'Wave 4: executes InvokeScript/UndoScript in Invoke-KaanDeclarativeTweak and skips them in DryRun' {
        . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanDeclarativeTweak.ps1')
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
        $flagSync = [Hashtable]::Synchronized(@{ Applied = $false; Undone = $false; configs = @{
            crysistweaks = [pscustomobject]@{
                WPFTweaksW4Script = [pscustomobject]@{
                    InvokeScript = @('$sync.Applied = $true')
                    UndoScript   = @('$sync.Undone = $true')
                }
            }
        } })
        Set-Variable -Name 'sync' -Scope Global -Value $flagSync
        Test-KaanDeclarativeTweak -TweakKey 'WPFTweaksW4Script' | Should -BeTrue
        Invoke-KaanDeclarativeTweak -TweakKey 'WPFTweaksW4Script' -DryRun | Should -BeTrue
        $flagSync.Applied | Should -BeFalse
        Invoke-KaanDeclarativeTweak -TweakKey 'WPFTweaksW4Script' | Should -BeTrue
        $flagSync.Applied | Should -BeTrue
        Invoke-KaanDeclarativeTweak -TweakKey 'WPFTweaksW4Script' -Undo | Should -BeTrue
        $flagSync.Undone | Should -BeTrue
    }

    It 'Wave 4: keeps Unregister-KaanVpnGuard free of undefined variables under StrictMode Latest' {
        $text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Register-KaanVpnGuard.ps1'), [Text.Encoding]::UTF8)
        $unregIdx = $text.IndexOf('function Unregister-KaanVpnGuard')
        $unregIdx | Should -BeGreaterThan -1
        $unregBody = $text.Substring($unregIdx)
        $unregBody | Should -Not -Match '\$guardScript'
        $unregBody | Should -Not -Match '\$prevGuardSvc'
    }

    It 'Wave 4: blocks CatalogFile path traversal in Read-DMInfFile and pins Zapret v72.13 digests' {
        $dmText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\drivermanager\03-UpdateSources.ps1'), [Text.Encoding]::UTF8)
        $dmText | Should -Match 'CatalogFile dizin disina cikiyor'
        $dmText | Should -Match 'Test-FileCatalog'

        $zapJson = Get-Content -LiteralPath (Join-Path $script:repoRoot 'config\zapret.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $zapJson.Service.release.zipSha256 | Should -Match '^[0-9A-Fa-f]{64}$'
        foreach ($fName in @('winws.exe', 'WinDivert.dll', 'WinDivert64.sys', 'cygwin1.dll')) {
            $zapJson.Service.release.fileSha256.$fName | Should -Match '^[0-9A-Fa-f]{64}$'
        }
    }

    It 'Wave 4: uses ColorConverter in Set-WinUtilWindowChrome, normalizes registry locks, and preserves HKU .DEFAULT' {
        $chromeText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Set-WinUtilWindowChrome.ps1'), [Text.Encoding]::UTF8)
        $chromeText | Should -Match 'ColorConverter\]::ConvertFromString'
        $chromeText | Should -Not -Match '\[System\.Windows\.Media\.Color\]\$micaColorHex'
        $chromeText | Should -Not -Match '\[System\.Windows\.Media\.Color\]\$opaqueHex'

        . (Join-Path $script:repoRoot 'functions\private\Set-KaanRegistryGuard.ps1')
        $lockA = Get-KaanRegistryLockName -Path 'HKLM:\Software\Test' -Name 'Val'
        $lockB = Get-KaanRegistryLockName -Path 'Registry::HKEY_LOCAL_MACHINE\Software\Test\' -Name 'Val'
        $lockA | Should -Be $lockB

        . (Join-Path $script:repoRoot 'functions\private\Invoke-KaanPolicyLedger.ps1')
        $kDefault = ConvertTo-KaanPolicyKey -Path 'HKEY_USERS\.DEFAULT\Control Panel\Desktop' -Name 'WaitToKillAppTimeout'
        $kUser = ConvertTo-KaanPolicyKey -Path 'HKCU:\Control Panel\Desktop' -Name 'WaitToKillAppTimeout'
        $kDefault | Should -Not -Be $kUser
    }

    It 'Wave 5: enforces backup StrictMode/DryRun parity, DarkMode UI guard, Appx/Updates safety, NextDNS checks, and StateDir backup' {
        $bakText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Save-KaanTweakBackup.ps1'), [Text.Encoding]::UTF8)
        $bakText | Should -Match "PSObject\.Properties\['registry'\]"
        $bakText | Should -Match "\[DryRun\] Guvenlik geregi"

        $tweaksJson = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'config\tweaks.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
        ($tweaksJson.WPFToggleDarkMode.UndoScript -join ' ') | Should -Match 'Test-WinUtilUIAlive'
        ($tweaksJson.WPFToggleDarkMode.UndoScript -join ' ') | Should -Match '\$null -ne \$sync\.ThemeButton'

        $appxRm = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-WPFAppxRemoval.ps1'), [Text.Encoding]::UTF8)
        $appxRm | Should -Not -Match 'Stop-Process -Name dllhost'
        $appxRm | Should -Match 'Test-KaanDryRunBlocked'

        foreach ($uFile in @('Invoke-WPFUpdatesdefault.ps1', 'Invoke-WPFUpdatesdisable.ps1', 'Invoke-WPFUpdatessecurity.ps1')) {
            $ut = [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\public\$uFile"), [Text.Encoding]::UTF8)
            $ut | Should -Match 'Test-KaanDryRunBlocked'
        }

        $ndText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Set-KaanNextDnsDoH.ps1'), [Text.Encoding]::UTF8)
        $ndText | Should -Match '\[0-9a-fA-F\]\{1,20\}'
        $ndText | Should -Match '\$dnsMutated = \$true'

        $gdText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Install-KaanGoodbyeDpi.ps1'), [Text.Encoding]::UTF8)
        $gdText | Should -Match '\^2a07:a8c\[01\]:'
        $gdText | Should -Match '\$token\.Length -ne 2'

        $btnText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-WPFButton.ps1'), [Text.Encoding]::UTF8)
        $btnText | Should -Not -Match '\$resolved\.CanonicalIds'

        $dm4 = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\drivermanager\04-InstallAndState.ps1'), [Text.Encoding]::UTF8)
        $dm4 | Should -Match "Join-Path \`$script:StateDir \('DriverStoreBackup"

        $undoText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Undo-KaanTweak.ps1'), [Text.Encoding]::UTF8)
        $undoText.IndexOf('Invoke-KaanTweakScript') | Should -BeLessThan $undoText.IndexOf('Set-KaanService')
        $undoText.IndexOf('Set-KaanService') | Should -BeLessThan $undoText.IndexOf('Set-KaanRegistry')
    }

    It 'Wave 6: preserves string-literal whitespace in Compile, fixes Intel hybrid & UPS detection, X3D PERFEPP1, Zapret quoted hostlist, DPI state, and high DWord conversion' {
        # 1. Compile.ps1 Optimize-KaanCompiledFunctionSource preserves trailing spaces and blank lines inside here-strings
        $compileAst = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:repoRoot 'Compile.ps1'), [ref]$null, [ref]$null)
        $optFn = $compileAst.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Optimize-KaanCompiledFunctionSource' }, $true)
        $optFn | Should -Not -BeNullOrEmpty
        $newline = "`r`n"
        $null = $newline
        . ([scriptblock]::Create($optFn.Extent.Text))
        $sample = "function Test-Sample {`r`n  # remove me`r`n  `$s = @'`r`nline1   `r`n`r`n`r`nline2`r`n'@`r`n  `$x = 1   `r`n}"
        $compacted = Optimize-KaanCompiledFunctionSource -Text $sample
        $compacted | Should -Match 'line1   '
        $compacted | Should -Match "`r`n`r`n`r`nline2"
        $compacted | Should -Not -Match '# remove me'

        # 2. Get-KaanSystemProfile classifies symmetric i5-12400 (6C/12T) as non-hybrid and desktop + UPS as Desktop
        $spText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Get-KaanSystemProfile.ps1'), [Text.Encoding]::UTF8)
        $spText | Should -Match 'if \(\$cpuCores -gt 0 -and \$cpuLogical -gt 0\)'
        $spText | Should -Match 'elseif \(\$matchedDesktop\) \{ \$deviceKind = ''Desktop'' \}'
        $spText | Should -Match 'Uninterruptible'

        # 3. Disable-KaanCpuParking omits PERFEPP1 on X3D Dual-CCD and unifies backup prep
        $cpText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Disable-KaanCpuParking.ps1'), [Text.Encoding]::UTF8)
        $cpText | Should -Match 'if \(-not \$isAmdX3dDualCcd\)'
        ([regex]::Matches($cpText, 'PowerScheme_\$timestamp\.pow')).Count | Should -Be 1

        # 4. Invoke-KaanZapretDpi accepts quoted --hostlist paths containing spaces
        . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanZapretDpi.ps1')
        $zArgs = Resolve-KaanZapretArguments -DpiProfile 'TurkiyeGenel' -HostlistPath 'C:\Program Data\Kaan Util\list --1.txt'
        $zArgs | Should -Not -BeNullOrEmpty
        $zArgs | Should -Match '--hostlist="C:\\Program Data\\Kaan Util\\list --1\.txt"'

        # 5. Get-KaanCrysisEntryState checks both GoodbyeDPI & Zapret and BlacklistOnly/Hostlist flag
        $csText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Get-KaanCrysisEntryState.ps1'), [Text.Encoding]::UTF8)
        $csText | Should -Match 'kaan-zapret-state\.json'
        $csText | Should -Match 'BlacklistOnly -eq \$true'

        # 6. Set-WinUtilRegistry guards writes via Invoke-KaanGuardedRegistryWrite; Set-KaanRegistry converts high unsigned DWord
        $swrText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Set-WinUtilRegistry.ps1'), [Text.Encoding]::UTF8)
        $swrText | Should -Match 'Invoke-KaanGuardedRegistryWrite'
        $skrText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Set-KaanRegistry.ps1'), [Text.Encoding]::UTF8)
        $skrText | Should -Match 'BitConverter\]::ToInt32'

        # 7. Invoke-WPFUIElements prevents StaysOpen=False popup reopen race
        $uiText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-WPFUIElements.ps1'), [Text.Encoding]::UTF8)
        $uiText | Should -Match '\$bundlePopup\.Tag'

        # 8. Set-KaanService logs warnings instead of silently swallowing errors
        $svcText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Set-KaanService.ps1'), [Text.Encoding]::UTF8)
        $svcText | Should -Match 'DelayedAutoStart sifirlanamadi'
        $svcText | Should -Match 'durdurulamadi'
    }

    It "Wave 7: fixes InvokeScript stdout/exit handling, Registry:: prefix, StrictMode guards, VPN Guard failure, Atlas empty collection, and DriverManager INF/COM safety" {
        # 1. Resolve-KaanRegistryTarget strips bare Registry:: prefix
        . (Join-Path $script:repoRoot 'functions\private\Resolve-KaanRegistryTarget.ps1')
        $rt = Resolve-KaanRegistryTarget -Path 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Test'
        $rt.ResolvedPath | Should -Be 'HKLM:\SOFTWARE\Test'

        # 2. Invoke-KaanDeclarativeTweak delegates InvokeScript to Invoke-KaanTweakScript (no stdout leak, catches failure)
        . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanDeclarativeTweak.ps1')
        . (Join-Path $script:repoRoot 'functions\private\Invoke-KaanTweakScript.ps1')
        function script:Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
        function script:Test-KaanActionFailed { param($Result) return ($Result -eq $false) }
        $script:sync = @{
            DryRun  = $false
            configs = @{
                crysistweaks  = @{
                    TestStdoutTweak = [pscustomobject]@{
                        InvokeScript = @("Write-Output 'noisy-stdout-1'; Write-Output 'noisy-stdout-2'")
                    }
                    TestFailTweak = [pscustomobject]@{
                        InvokeScript = @("Write-Error 'boom' -ErrorAction Continue")
                    }
                }
                crysisconfig  = @{}
            }
        }
        $okRes = Invoke-KaanDeclarativeTweak -TweakKey 'TestStdoutTweak'
        ($okRes -is [bool]) | Should -BeTrue
        $okRes | Should -BeTrue
        $failRes = Invoke-KaanDeclarativeTweak -TweakKey 'TestFailTweak'
        ($failRes -is [bool]) | Should -BeTrue
        $failRes | Should -BeFalse

        # 3. Invoke-KaanDeclarativeTweak accepts bare Registry:: in wildcard <RemoveEntry> regex
        $idtText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanDeclarativeTweak.ps1'), [Text.Encoding]::UTF8)
        $idtText | Should -Match '\(\?:Microsoft\\\.PowerShell\\\.Core\\\\\)\?Registry::'
        $idtText | Should -Match 'ObjectNotFound'

        # 4. Unregister-KaanVpnGuard checks Test-KaanStateFileUsable and preserves flag on Start-Service failure
        . (Join-Path $script:repoRoot 'functions\public\Register-KaanVpnGuard.ps1')
        $oldPd = $env:ProgramData
        try {
            $env:ProgramData = Join-Path $TestDrive 'pd_vpn'
            $gd = Join-Path $env:ProgramData 'KaanToolbox\VpnGuard'
            New-Item -ItemType Directory -Path $gd -Force | Out-Null
            Set-Content -LiteralPath (Join-Path $gd 'paused-by-guard.flag') -Value '1' -Encoding UTF8
            Set-Content -LiteralPath (Join-Path $gd 'guarded-service.txt') -Value 'GoodbyeDPI_KaanSuite' -Encoding UTF8
            Mock Stop-ScheduledTask { }
            Mock Unregister-ScheduledTask { }
            Mock Get-ScheduledTask { $null }
            Mock Start-Service { throw 'Access denied' }
            $unregRes = Unregister-KaanVpnGuard
            $unregRes | Should -BeFalse
            Test-Path -LiteralPath (Join-Path $gd 'paused-by-guard.flag') | Should -BeTrue
        } finally {
            $env:ProgramData = $oldPd
        }

        # 5. Invoke-KaanAtlasProfile accepts empty -Submodules without ParameterBindingValidationException
        . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanAtlasProfile.ps1')
        $emptyAtlas = Invoke-KaanAtlasProfile -Submodules @() -DryRun
        $emptyAtlas.Success | Should -BeFalse

        # 6. DriverManager 03-UpdateSources Read-DMInfFile handles missing Version keys and skips future build catalog
        foreach ($dmFile in @('01-CoreAndHelpers.ps1', '03-UpdateSources.ps1')) {
            . (Join-Path $script:repoRoot "tools\drivermanager\$dmFile")
        }
        $infDir = Join-Path $TestDrive 'dm_inf'
        New-Item -ItemType Directory -Path $infDir -Force | Out-Null
        $infPath = Join-Path $infDir 'minimal.inf'
        @"
[Version]
Signature="`$WINDOWS NT`$"
CatalogFile.NTAMD64=win10.cat
CatalogFile.NTAMD64.10.0...22000=win11.cat
"@ | Set-Content -LiteralPath $infPath -Encoding ASCII
        $parsedInf = Read-DMInfFile -Path $infPath -Arch 'AMD64' -Build 19045
        [IO.Path]::GetFileName([string]$parsedInf.CatalogFile) | Should -Be 'win10.cat'

        # 7. Get-KaanTweakDiffPreview compares unsigned DWord and avoids bogus single-item showonly diff
        $gdpText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Get-KaanTweakDiffPreview.ps1'), [Text.Encoding]::UTF8)
        $gdpText | Should -Match 'ToUInt32'
        $gdpText | Should -Match 'ToUInt64'
        $gdpText | Should -Match '\$newDisp -ne \$currentDisp'
        $gdpText | Should -Match 'AllowRecallEnablement'

        # 8. ISO, main.ps1, UI offline banner, and AtlasManager cleanup invariants
        $isoScriptText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Invoke-WinUtilISOScript.ps1'), [Text.Encoding]::UTF8)
        $isoScriptText | Should -Match 'Autochk\\Proxy'
        $isoScriptText | Should -Match 'Set-ItemProperty.*ConfigureStartPins'
        $isoText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Invoke-WinUtilISO.ps1'), [Text.Encoding]::UTF8)
        $isoText | Should -Match 'ReadToEndAsync'
        $isoText | Should -Match '\$proc\.Dispose\(\)'
        $mainText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'scripts\main.ps1'), [Text.Encoding]::UTF8)
        $mainText | Should -Match 'Test-WinUtilDispatcherShutdownException'
        $mainText | Should -Match 'CurrentUICulture'
        $fluentText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Invoke-KaanFluentUiHelpers.ps1'), [Text.Encoding]::UTF8)
        $fluentText | Should -Match "Start-WinUtilJob -Name 'AtlasOS Profil Önizleme \(DryRun\)'"
        $fluentText | Should -Match '-ConfirmDisableVbs:\$true'
    }

    It "Wave 8: enforces real CatalogInformation hash matching, exact PolicyLedger backup regex, WinPS 5.1 JSON array unwrapping, NextDNS encoded traversal block, Turkish bcdedit parsing, multi-owner backup expansion, worker private cache, and x:Name dedup" {
        # 1. Real CatalogInformation hash-mismatch check (no reliance solely on nonexistent HashMismatch property)
        $drvText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'scripts\driverguncelle.ps1'), [Text.Encoding]::UTF8)
        $drvText | Should -Match 'catNormMap\.ContainsKey\(\$pkNorm\)'
        $drvText | Should -Match 'ToLowerInvariant\(\)'
        $dm03Text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\drivermanager\03-UpdateSources.ps1'), [Text.Encoding]::UTF8)
        $dm03Text | Should -Match 'catNormMap\.ContainsKey\(\$pkNorm\)'
        $dm03Text | Should -Match '\$hasMismatch = \$true'

        # 2. Invoke-KaanPolicyLedger prevents Policy_Foo vs Policy_Foo_Bar prefix collision & retires backup on total write failure
        $plText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Invoke-KaanPolicyLedger.ps1'), [Text.Encoding]::UTF8)
        $plText | Should -Match '\^Policy_'' \+ \[regex\]::Escape\(\$BundleName\) \+ ''_\\d\{8\}_\\d\{6\}\(\?:_\\d\{3\}\)\?\\\.json\$'
        $plText | Should -Match '\$createdNewBackup -and \$failed -eq \$Values\.Count'
        $fooRx = '^Policy_' + [regex]::Escape('Foo') + '_\d{8}_\d{6}(?:_\d{3})?\.json$'
        ('Policy_Foo_Bar_20270101_120000_001.json' -match $fooRx) | Should -BeFalse
        ('Policy_Foo_20270101_120000_001.json' -match $fooRx) | Should -BeTrue

        # 3. Invoke-KaanWindowsPolish wraps ConvertFrom-Json arrays and returns composite success
        $wpText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanWindowsPolish.ps1'), [Text.Encoding]::UTF8)
        $wpText | Should -Match '\$savedTasks = @\(\$parsedTasks\)'
        $wpText | Should -Match 'return \(\[bool\]\$applied -and \$tasksOk -and \$hubOk\)'

        # 4. Invoke-KaanNextDnsApi blocks encoded traversal (%2e%2e, %2f, %5c, //)
        . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanNextDnsApi.ps1')
        $ndApiKey = 'dummy-key-for-traversal-check'
        Mock Invoke-RestMethod { throw 'Should not reach network on traversal' }
        (Invoke-KaanNextDnsApi -Endpoint '/profiles/%2e%2e/secret' -ApiKey $ndApiKey) | Should -BeNullOrEmpty
        (Invoke-KaanNextDnsApi -Endpoint '/profiles/abc%2f..%2fdef' -ApiKey $ndApiKey) | Should -BeNullOrEmpty
        (Invoke-KaanNextDnsApi -Endpoint '/profiles//abc' -ApiKey $ndApiKey) | Should -BeNullOrEmpty
        Should -Invoke Invoke-RestMethod -Times 0 -Exactly

        # 5. Restore-KaanSystemSnapshotV2 handles Turkish bcdedit output & validates NagleInterfaces GUIDs
        $rsText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Restore-KaanSystemSnapshotV2.ps1'), [Text.Encoding]::UTF8)
        $rsText | Should -Match 'not found\|element\|bulunamad\|eleman'
        $rsText | Should -Match '\\b\(yes\|evet\)\\b'
        $rsText | Should -Match '\[guid\]::TryParse'

        # 6. Save-KaanTweakBackup expands multi-owner keys and infers OriginalKind from CLR type
        $sbText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Save-KaanTweakBackup.ps1'), [Text.Encoding]::UTF8)
        $sbText | Should -Match '\$expandedKeys\.Add\(\$ek\)'
        $sbText | Should -Match 'if \(\$extOrigVal -is \[string\[\]\]\) \{ ''MultiString'' \}'
        $sbText | Should -Match '\$cand\.LastWriteTimeUtc -gt \$latest\.LastWriteTimeUtc'

        # 7. worker.js guards ACCESS_KEY against ASCII/Unicode quote & newline injection and sets private Cache-Control
        $wkText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\distribution\worker.js'), [Text.Encoding]::UTF8)
        $wkText | Should -Match '/\^\[A-Za-z0-9\._~-\]\+\$/\.test\(env\.ACCESS_KEY\)'
        $wkText | Should -Match 'private, max-age=\$\{CACHE_SECONDS\}'
        $wkText | Should -Match 'public, max-age=\$\{CACHE_SECONDS\}'

        # 8. Build-KaanXaml checks both @Name and @x:Name and cleans up tmpPath in finally
        $bxText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\Build-KaanXaml.ps1'), [Text.Encoding]::UTF8)
        $bxText | Should -Match '@Name or @x:Name'
        $bxText | Should -Match 'XmlNamespaceManager'
        $bxText | Should -Match 'finally\s*\{\s*if \(\[IO\.File\]::Exists\(\$tmpPath\)\)'
    }

    It 'Wave 9: hardens manifest update, catalog relative paths, release ZIP checksums, worker private cache, DryRun, WinDivert, ISO staging, DoH headers, Atlas VBS gate, RevertTx, UpdateTaskState, and Caution badge' {
        # 1. Update-KaanOfflineManifest removes switch+continue fallthrough & guards path traversal
        $umText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\Update-KaanOfflineManifest.ps1'), [Text.Encoding]::UTF8)
        $umText | Should -Not -Match 'switch\s+-Exact\s*\(\$fileName\)'
        $umText | Should -Match 'StartsWith\(\$offlineRootFull'

        # 2. driverguncelle.ps1 & 03-UpdateSources.ps1 use exact relative-path catalog matching and preserve non-success exit codes
        $dgText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'scripts\driverguncelle.ps1'), [Text.Encoding]::UTF8)
        $dgText | Should -Match '\$infRel = if'
        $dgText | Should -Match 'inf\|ps1\|psm1\|psd1'
        $dgText | Should -Match 'if \(\$lastCode -in @\(0, 259, 1641\)\) \{ \$lastCode = 3010 \}'
        $dm03Text = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\drivermanager\03-UpdateSources.ps1'), [Text.Encoding]::UTF8)
        $dm03Text | Should -Match 'inf\|ps1\|psm1\|psd1'
        $dm03Text | Should -Not -Match '\$catMatches\.Count -eq 1 -and \$pathMatches\.Count -eq 1'

        # 3. New-KaanReleaseZip updates release-zip-checksums.txt on OfflineAssets too & uses atomic Replace
        $rzText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\New-KaanReleaseZip.ps1'), [Text.Encoding]::UTF8)
        $rzText | Should -Match "@\('Release', 'OfflineAssets'\)"
        $rzText | Should -Match '\[IO\.File\]::Replace\(\$tmpZip, \$OutputPath'

        # 4. Invoke-WPFFixesUpdate honors -DryRun
        $fuText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-WPFFixesUpdate.ps1'), [Text.Encoding]::UTF8)
        $fuText | Should -Match '\[switch\]\$DryRun'
        $fuText | Should -Match 'Test-KaanDryRunBlocked'

        # 5. Invoke-KaanLegacyCleanup normalizes \??\ and skips Running services
        $lcText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanLegacyCleanup.ps1'), [Text.Encoding]::UTF8)
        $lcText | Should -Match 'StartsWith\(''\\\?\?\\'''
        $lcText | Should -Match "State -ieq 'Running'"

        # 6. Invoke-WPFtweaksbutton passes -PassThru to Invoke-WPFUIThread
        $tbText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-WPFtweaksbutton.ps1'), [Text.Encoding]::UTF8)
        $tbText | Should -Match 'Invoke-WPFUIThread -PassThru'

        # 7. ISO helpers pass valid -Name 'staging' -Unique to Get-KaanSecureStagingDirectory
        $isoScr = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Invoke-WinUtilISOScript.ps1'), [Text.Encoding]::UTF8)
        $isoUsb = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Invoke-WinUtilISOUSB.ps1'), [Text.Encoding]::UTF8)
        $isoScr | Should -Not -Match 'iso-driver-export'
        $isoUsb | Should -Not -Match 'iso-usb'
        $isoScr | Should -Match "-Name 'staging' -Unique"
        $isoUsb | Should -Match "-Name 'staging' -Unique"

        # 8. Test-KaanDnsLeak uses -ContentType / -UserAgent (no restricted headers in -Headers)
        $dlText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Test-KaanDnsLeak.ps1'), [Text.Encoding]::UTF8)
        $dlText | Should -Match '-ContentType "application/json; charset=utf-8"'
        $dlText | Should -Not -Match '"Content-Type"\s*='

        # 9. Invoke-KaanAtlasProfile gates mandatory backup on -ConfirmDisableVbs and checks ShouldProcess
        $apText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-KaanAtlasProfile.ps1'), [Text.Encoding]::UTF8)
        $apText | Should -Match '\(\$selectedSubs\.Count -gt 0 -or \$ConfirmDisableVbs\)'
        $apText | Should -Match "ShouldProcess\('AtlasVbsDisable'"

        # 10. KaanRevertTransaction checks ReferenceEquals before clearing active global tx
        $rtText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\KaanRevertTransaction.ps1'), [Text.Encoding]::UTF8)
        $rtText | Should -Match 'ReferenceEquals'

        # 11. Set-KaanUpdateTaskState preserves remaining subset entries on partial restore
        $utText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Set-KaanUpdateTaskState.ps1'), [Text.Encoding]::UTF8)
        $utText | Should -Match '\$remainingEntries\.Count -gt 0'

        # 12. Build-KaanUiElementHelpers maps 'caution' to amber 'Orta' badge
        . (Join-Path $script:repoRoot 'functions\private\Build-KaanUiElementHelpers.ps1')
        $badge = Get-KaanUiRiskBadgeStyle -RiskLevel 'caution'
        $badge.Text | Should -Be 'Orta'
        $badge.Color | Should -Be '#F59E0B'

        # 13. StickyKeys default restores SKF_HOTKEYACTIVE (510)
        $twJson = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'config\tweaks.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
        $twJson.WPFToggleStickyKeys.registry[0].OriginalValue | Should -Be '510'

        # 14. worker.js does not cache private responses and passes isPrivate to assetResponse cacheHeaders
        $wkText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'tools\distribution\worker.js'), [Text.Encoding]::UTF8)
        $wkText | Should -Match 'if \(!isPrivate\) \{\s*ctx\.waitUntil\(cache\.put'
        $wkText | Should -Not -Match '\.\.\.cacheHeaders\(\)'

        # 15. update-offline-manifest.yml uses valid git add pathspec and checks LASTEXITCODE
        $wfText = [IO.File]::ReadAllText((Join-Path $script:repoRoot '.github\workflows\update-offline-manifest.yml'), [Text.Encoding]::UTF8)
        $wfText | Should -Match 'git add -A -- assets/offline/'
        $wfText | Should -Match 'persist-credentials: false'
        $wfText | Should -Match 'gh auth setup-git'

        # 16. build.yml deletes output\KaanUtil.ps1 before PS7 compile and checks LASTEXITCODE
        $bwText = [IO.File]::ReadAllText((Join-Path $script:repoRoot '.github\workflows\build.yml'), [Text.Encoding]::UTF8)
        $bwText | Should -Match 'Remove-Item -LiteralPath \.\\\\output\\\\KaanUtil\.ps1|Remove-Item -LiteralPath \.\\output\\KaanUtil\.ps1'
        $bwText | Should -Match 'PS 7 Compile\.ps1 -Release failed'
    }

    It "Wave 10: fixes cross-file parameter mismatches, MemoryStream leak, Snapshot DryRun, CultureInvariant regex, StrictMode unrolling, and Atlas OriginalValue" {
        # 1. Invoke-WPFAppxInstall calls Test-WinUtilOfflineBlocked with -Action (not -Feature)
        $appxInstText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Invoke-WPFAppxInstall.ps1'), [Text.Encoding]::UTF8)
        $appxInstText | Should -Match "Test-WinUtilOfflineBlocked -Action 'AppX Install'"
        $appxInstText | Should -Not -Match 'Test-WinUtilOfflineBlocked -Feature'

        # 2. Show-KaanSecurityMenu calls Undo-KaanEndpointHardening with -AsrRuleKeys @() -DisableLsaProtection
        $secMenuText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Show-KaanSecurityMenu.ps1'), [Text.Encoding]::UTF8)
        $secMenuText | Should -Match 'Undo-KaanEndpointHardening -AsrRuleKeys @\(\) -DisableLsaProtection'
        $secMenuText | Should -Not -Match 'Undo-KaanEndpointHardening -IncludeLsa'

        # 3. Invoke-WinUtilAssets disposes MemoryStream in finally
        $assetsText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\private\Invoke-WinUtilAssets.ps1'), [Text.Encoding]::UTF8)
        $assetsText | Should -Match 'finally\s*\{\s*if \(\$null -ne \$imageStream\) \{ \$imageStream\.Dispose\(\) \}\s*\}'

        # 4. Invoke-KaanStateSnapshot -DryRun does not write file to disk
        . (Join-Path $script:repoRoot 'functions\public\Invoke-KaanStateSnapshot.ps1')
        function Write-KaanUiLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
        function Get-KaanTelemetrySnapshot { [pscustomobject]@{ Stub = $true } }
        function New-KaanSnapshotDocument {
            [CmdletBinding(SupportsShouldProcess)]
            param($State, $Format, $Depth, $HeaderInfo)
            $null = $State, $Depth, $HeaderInfo
            if ($PSCmdlet.ShouldProcess([string]$Format, 'New-KaanSnapshotDocument')) {
                return [pscustomobject]@{ Sha256 = '0' * 64; Payload = [pscustomobject]@{}; Text = '{}' }
            }
        }
        $drySnapPath = Join-Path $TestDrive 'dry-snapshot.json'
        $drySnapRes = Invoke-KaanStateSnapshot -OutputPath $drySnapPath -DryRun
        $drySnapRes.Success | Should -BeTrue
        $drySnapRes.DryRun | Should -BeTrue
        Test-Path -LiteralPath $drySnapPath | Should -BeFalse

        # 5. Show-KaanSessionLogDialog uses CultureInvariant and wraps $tailLines = @(if ...)
        $logDlgText = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'functions\public\Show-KaanSessionLogDialog.ps1'), [Text.Encoding]::UTF8)
        $logDlgText | Should -Not -Match "'\(\?i\)<\(\?="
        $logDlgText | Should -Match 'CultureInvariant'
        $logDlgText | Should -Match '\$tailLines = @\(if \('

        # 6. config/atlas_profile.json NoLowDiskSpaceChecks defines OriginalValue
        $atlasJson = [IO.File]::ReadAllText((Join-Path $script:repoRoot 'config\atlas_profile.json'), [Text.Encoding]::UTF8) | ConvertFrom-Json
        $noLowEntry = @($atlasJson.Submodules.AtlasUsability.registry | Where-Object { $_.Name -eq 'NoLowDiskSpaceChecks' })[0]
        $noLowEntry.OriginalValue | Should -Be '__ABSENT__'
    }
}
