function Get-KaanCrysisTabLayout {
    <#
    .SYNOPSIS
        The static controls of one advanced tab, by the name of its generated panel or its tab.
    .DESCRIPTION
        One table, so the renderer, the search, the counter and the tests agree on the names
        xaml/inputXML.xaml gives these controls (with legacy CrysisConfig/CrysisTweaks aliases).
        Returns $null for anything else.
    #>
    param(
        [string]$TargetGridName,
        [string]$TabName
    )

    $layouts = @(
        @{
            Tab = "KaanConfig"; LegacyTab = "CrysisConfig"
            Panel = "kaanconfigpanel"; LegacyPanel = "crysisconfigpanel"
            ListName = "selectedCrysisConfigs"
            Search = "SearchBar"; LegacySearch = "WPFCrysisConfigSearch"
            Count = "WPFKaanConfigSelectedCount"; LegacyCount = "WPFCrysisConfigSelectedCount"
            Summary = "WPFKaanConfigSummary"; LegacySummary = "WPFCrysisConfigSummary"
            Empty = "WPFKaanConfigEmpty"; LegacyEmpty = "WPFCrysisConfigEmpty"
        },
        @{
            Tab = "KaanTweaks"; LegacyTab = "CrysisTweaks"
            Panel = "kaantweakspanel"; LegacyPanel = "crysistweakspanel"
            ListName = "selectedCrysisTweaks"
            Search = "SearchBar"; LegacySearch = "WPFCrysisTweaksSearch"
            Count = "WPFKaanTweaksSelectedCount"; LegacyCount = "WPFCrysisTweaksSelectedCount"
            Summary = "WPFKaanTweaksSummary"; LegacySummary = "WPFCrysisTweaksSummary"
            Empty = "WPFKaanTweaksEmpty"; LegacyEmpty = "WPFCrysisTweaksEmpty"
        }
    )

    foreach ($layout in $layouts) {
        if ([string]::Equals($layout.Panel, $TargetGridName, [System.StringComparison]::OrdinalIgnoreCase) -or
            [string]::Equals($layout.LegacyPanel, $TargetGridName, [System.StringComparison]::OrdinalIgnoreCase) -or
            [string]::Equals($layout.Tab, $TabName, [System.StringComparison]::OrdinalIgnoreCase) -or
            [string]::Equals($layout.LegacyTab, $TabName, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $layout
        }
    }
    return $null
}

function ConvertTo-KaanSearchFold {
    <#
    .SYNOPSIS
        Lower-cases text for searching, the same way on every Windows locale.
    .DESCRIPTION
        The configs mix Turkish ("Sızıntı") with ASCII transliterations ("Sizinti"), and on a
        Turkish system ToLower() turns 'I' into 'ı'. Both sides of a search go through this, so
        "sizinti", "SIZINTI" and "Sızıntı" all find the same entry: Turkish letters fold to their
        ASCII base, everything else is lowered with the invariant culture.
    #>
    param([string]$Text)

    if ([string]::IsNullOrEmpty($Text)) {
        return ""
    }

    # Native Replace calls, not a character loop: this runs over every entry's text on each build
    $folded = $Text.Replace([string][char]0x0130, "i").Replace([string][char]0x0131, "i")
    $folded = $folded.Replace([string][char]0x015E, "s").Replace([string][char]0x015F, "s")
    $folded = $folded.Replace([string][char]0x011E, "g").Replace([string][char]0x011F, "g")
    $folded = $folded.Replace([string][char]0x00DC, "u").Replace([string][char]0x00FC, "u")
    $folded = $folded.Replace([string][char]0x00D6, "o").Replace([string][char]0x00F6, "o")
    $folded = $folded.Replace([string][char]0x00C7, "c").Replace([string][char]0x00E7, "c")
    return $folded.ToLowerInvariant()
}

function Test-KaanRegistryEntryState {
    <#
    .SYNOPSIS
        Whether one declarative registry entry currently holds its applied value. READ-ONLY.
    .DESCRIPTION
        Opens the key read-only through Microsoft.Win32.Registry; nothing is created or written.
        '<RemoveEntry>' as the applied value means "absent". Returns $true / $false, or $null when
        the state cannot be read (unsupported path, access denied, a value type not compared).
    #>
    param(
        [string]$Path,
        [string]$Name,
        $Expected
    )

    $pathMatch = [regex]::Match([string]$Path, '^(HKLM|HKEY_LOCAL_MACHINE|HKCU|HKEY_CURRENT_USER):?\\(.+)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
    if (-not $pathMatch.Success -or [string]::IsNullOrEmpty($Name)) {
        return $null
    }
    $hive = $pathMatch.Groups[1].Value.ToUpperInvariant()
    $baseKey = if ($hive -eq "HKLM" -or $hive -eq "HKEY_LOCAL_MACHINE") { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
    $isRemoval = [string]$Expected -eq "<RemoveEntry>"

    $key = $null
    try {
        $key = $baseKey.OpenSubKey($pathMatch.Groups[2].Value, $false)
        if ($null -eq $key) {
            return $isRemoval
        }
        $present = $false
        foreach ($valueName in $key.GetValueNames()) {
            if ([string]::Equals($valueName, $Name, [System.StringComparison]::OrdinalIgnoreCase)) {
                $present = $true
                break
            }
        }
        if ($isRemoval) {
            return (-not $present)
        }
        if (-not $present) {
            return $false
        }

        $actual = $key.GetValue($Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($null -eq $actual) {
            return $false
        }
        if ($actual -is [int] -or $actual -is [long]) {
            $actualNumber = [long]$actual
            if ($actual -is [int] -and $actualNumber -lt 0) {
                # A DWORD above 0x7FFFFFFF reads back as a negative Int32
                $actualNumber += 4294967296
            }
            $expectedNumber = 0L
            $expText = ([string]$Expected).Trim()
            $parsedOk = if ($expText.StartsWith('0x', [StringComparison]::OrdinalIgnoreCase)) {
                [long]::TryParse($expText.Substring(2), [System.Globalization.NumberStyles]::AllowHexSpecifier, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$expectedNumber)
            } else {
                [long]::TryParse($expText, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$expectedNumber)
            }
            if (-not $parsedOk) {
                return $false
            }
            return ($actualNumber -eq $expectedNumber)
        }
        if ($actual -is [string]) {
            return [string]::Equals($actual, [string]$Expected, [System.StringComparison]::Ordinal)
        }
        return $null
    } catch {
        return $null
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
    }
}

function Test-KaanServiceStartState {
    <#
    .SYNOPSIS
        Whether a service is set to the given startup type. READ-ONLY (reads the Services key).
    .OUTPUTS
        $true / $false, or $null when the service or its Start value does not exist.
    #>
    param(
        [string]$Name,
        [string]$StartupType
    )

    if ([string]::IsNullOrWhiteSpace($Name) -or [string]::IsNullOrWhiteSpace($StartupType)) {
        return $null
    }

    $key = $null
    try {
        $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey("SYSTEM\CurrentControlSet\Services\$Name", $false)
        if ($null -eq $key) {
            return $null
        }
        $start = $key.GetValue("Start", $null)
        $delayed = $key.GetValue("DelayedAutostart", 0)
    } catch {
        return $null
    } finally {
        if ($null -ne $key) {
            $key.Close()
        }
    }
    if ($null -eq $start) {
        return $null
    }

    $actual = switch ([int]$start) {
        0 { "Boot" }
        1 { "System" }
        2 { if ([int]$delayed -eq 1) { "AutomaticDelayedStart" } else { "Automatic" } }
        3 { "Manual" }
        4 { "Disabled" }
        default { $null }
    }
    if ($null -eq $actual) {
        return $null
    }
    return [string]::Equals($actual, $StartupType, [System.StringComparison]::OrdinalIgnoreCase)
}

function Get-KaanCrysisHandWrittenKey {
    <#
    .SYNOPSIS
        Keys that Invoke-KaanCrysisTweak handles in a hand-written switch branch. READ-ONLY.
    .DESCRIPTION
        Read once from the handler's own switch, so the list cannot drift from the code, and
        kept in $sync. An empty set when the handler is not loaded.
    #>
    if ($null -ne $sync -and $null -ne $sync.KaanCrysisHandWrittenKeys) {
        return , $sync.KaanCrysisHandWrittenKeys
    }

    $keys = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $command = Get-Command -Name Invoke-KaanCrysisTweak -CommandType Function -ErrorAction SilentlyContinue
    if ($null -ne $command -and $null -ne $command.ScriptBlock) {
        $switches = $command.ScriptBlock.Ast.FindAll({
            param($node)
            $node -is [System.Management.Automation.Language.SwitchStatementAst] -and
            $node.Condition.Extent.Text -match '\$TweakKey\b'
        }, $true)
        foreach ($switchAst in $switches) {
            foreach ($clause in $switchAst.Clauses) {
                if ($clause.Item1 -is [System.Management.Automation.Language.StringConstantExpressionAst]) {
                    [void]$keys.Add($clause.Item1.Value)
                }
            }
        }
        if ($null -ne $sync) {
            $sync.KaanCrysisHandWrittenKeys = $keys
        }
    }
    return , $keys
}

function Get-KaanActiveDpiState {
    <#
    .SYNOPSIS
        Returns active DPI state object (Engine, Profile, BlacklistOnly) from GoodbyeDPI or Zapret, or $null. READ-ONLY.
    #>
    [CmdletBinding()]
    param()

    $engines = @(
        @{
            Engine     = 'GoodbyeDPI'
            SvcName    = 'GoodbyeDPI_KaanSuite'
            InstallDir = "$env:ProgramData\KaanToolbox\GoodbyeDPI"
            StateFile  = 'kaan-dpi-state.json'
            CfgKey     = 'goodbyedpi'
        },
        @{
            Engine     = 'Zapret'
            SvcName    = 'ZapretDPI_KaanSuite'
            InstallDir = "$env:ProgramData\KaanToolbox\Zapret"
            StateFile  = 'kaan-zapret-state.json'
            CfgKey     = 'zapret'
        }
    )

    foreach ($eng in $engines) {
        $svcName = $eng.SvcName
        $installDir = $eng.InstallDir
        if ($null -ne $sync -and $null -ne $sync.configs) {
            $engVal = $null
            if ($sync.configs -is [System.Collections.IDictionary]) {
                if ($sync.configs.Contains($eng.CfgKey)) { $engVal = $sync.configs[$eng.CfgKey] }
            } else {
                $engProp = $sync.configs.PSObject.Properties[$eng.CfgKey]
                if ($null -ne $engProp) { $engVal = $engProp.Value }
            }
            if ($null -ne $engVal -and $null -ne $engVal.PSObject.Properties['Service'] -and $null -ne $engVal.Service) {
                $svcCfg = $engVal.Service
                if ($null -ne $svcCfg.PSObject.Properties['name'] -and -not [string]::IsNullOrWhiteSpace([string]$svcCfg.name)) {
                    $svcName = [string]$svcCfg.name
                }
                if ($null -ne $svcCfg.PSObject.Properties['installDir'] -and -not [string]::IsNullOrWhiteSpace([string]$svcCfg.installDir)) {
                    $installDir = [string]$svcCfg.installDir
                }
            }
        }
        try {
            $svc = Get-Service -Name $svcName -ErrorAction SilentlyContinue
            if ($null -eq $svc -or [string]$svc.Status -ne 'Running') { continue }
            $statePath = Join-Path $installDir $eng.StateFile
            if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) { continue }
            $raw = [IO.File]::ReadAllText($statePath, [Text.Encoding]::UTF8)
            if ([string]::IsNullOrWhiteSpace($raw)) { continue }
            $stateObj = $raw | ConvertFrom-Json -ErrorAction Stop
            $prof = if ($null -ne $stateObj -and $null -ne $stateObj.PSObject.Properties['Profile']) { [string]$stateObj.Profile } else { '' }
            if ([string]::IsNullOrWhiteSpace($prof)) { continue }
            $blOnly = $false
            if ($null -ne $stateObj.PSObject.Properties['BlacklistOnly'] -and $stateObj.BlacklistOnly -eq $true) { $blOnly = $true }
            if ($null -ne $stateObj.PSObject.Properties['Hostlist'] -and $stateObj.Hostlist -eq $true) { $blOnly = $true }
            return [pscustomobject]@{
                Engine        = $eng.Engine
                Profile       = $prof.Trim()
                BlacklistOnly = $blOnly
            }
        } catch {
            continue
        }
    }
    return $null
}

function Get-KaanActiveDpiProfile {
    <#
    .SYNOPSIS
        Returns the active DPI profile name (GoodbyeDPI or Zapret) when running, or $null. READ-ONLY.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $st = Get-KaanActiveDpiState
    if ($null -eq $st -or [string]::IsNullOrWhiteSpace([string]$st.Profile)) { return $null }
    return [string]$st.Profile
}

function Get-KaanCrysisEntryState {
    <#
    .SYNOPSIS
        Applied state of a declarative (registry / service) Crysis entry. READ-ONLY.
    .DESCRIPTION
        Only entries whose whole effect is described by their registry and service fields can be
        judged from them; an entry with a hand-written handler is not, and returns $null rather
        than a guess. Returns "Applied", "Partial", "NotApplied" or $null (unknown).
    #>
    param(
        $Info,
        [string]$Key
    )

    if ($null -eq $Info) {
        return $null
    }

    # Live DPI profile badge lookup
    $dpiProfileMap = @{
        'WPFDpiTurkiyeGenel'  = 'TurkiyeGenel'
        'WPFDpiTurkTelekom'   = 'TurkTelekom'
        'WPFDpiTurkNet'       = 'TurkNet'
        'WPFDpiSuperonline'   = 'Superonline'
        'WPFDpiAggressive'    = 'Aggressive'
    }
    if (-not [string]::IsNullOrEmpty($Key) -and ($dpiProfileMap.ContainsKey($Key) -or $Key -in @('WPFAutoSelectDpi', 'WPFDpiBlacklistOnly'))) {
        $activeState = Get-KaanActiveDpiState
        if ($null -eq $activeState -or [string]::IsNullOrWhiteSpace([string]$activeState.Profile)) { return "NotApplied" }
        if ($Key -eq 'WPFAutoSelectDpi') { return "Applied" }
        if ($Key -eq 'WPFDpiBlacklistOnly') {
            return $(if ($activeState.BlacklistOnly -eq $true) { "Applied" } else { "NotApplied" })
        }
        if ([string]::Equals([string]$activeState.Profile, $dpiProfileMap[$Key], [System.StringComparison]::OrdinalIgnoreCase)) {
            return "Applied"
        }
        return "NotApplied"
    }

    if (-not [string]::IsNullOrEmpty($Key) -and (Get-KaanCrysisHandWrittenKey).Contains($Key)) {
        return $null
    }
    $taskProperty = $Info.PSObject.Properties['ScheduledTask']
    if ($null -ne $taskProperty -and @($taskProperty.Value | Where-Object { $null -ne $_ }).Count -gt 0) {
        return $null
    }

    $checks = 0
    $hits = 0
    $registryProperty = $Info.PSObject.Properties['registry']
    if ($null -ne $registryProperty) {
        foreach ($item in @($registryProperty.Value)) {
            if ($null -eq $item) { continue }
            $result = Test-KaanRegistryEntryState -Path $item.Path -Name $item.Name -Expected $item.Value
            if ($null -eq $result) { return $null }
            $checks++
            if ($result) { $hits++ }
        }
    }
    $serviceProperty = $Info.PSObject.Properties['service']
    if ($null -ne $serviceProperty) {
        foreach ($service in @($serviceProperty.Value)) {
            if ($null -eq $service) { continue }
            $result = Test-KaanServiceStartState -Name $service.Name -StartupType $service.StartupType
            if ($null -eq $result) { return $null }
            $checks++
            if ($result) { $hits++ }
        }
    }

    if ($checks -eq 0) { return $null }
    if ($hits -eq $checks) { return "Applied" }
    if ($hits -gt 0) { return "Partial" }
    return "NotApplied"
}

function Test-KaanVpnGuardTaskPresent {
    <#
    .SYNOPSIS
        Whether the VPN Guard scheduled task is registered. READ-ONLY.
    .DESCRIPTION
        Asks the Task Scheduler through its COM interface, which only reads and needs no module
        import on the interface thread. $true / $false, or $null when the scheduler cannot be
        asked (the switch then shows off, and the action itself re-reads the task).
    #>
    param()

    $taskName = "KaanUtil_VpnGuard"
    if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.goodbyedpi -and
        $null -ne $sync.configs.goodbyedpi.VpnGuard -and -not [string]::IsNullOrWhiteSpace([string]$sync.configs.goodbyedpi.VpnGuard.taskName)) {
        $taskName = [string]$sync.configs.goodbyedpi.VpnGuard.taskName
    }

    $scheduler = $null
    try {
        $scheduler = New-Object -ComObject "Schedule.Service"
        $scheduler.Connect()
        $rootFolder = $scheduler.GetFolder("\")
        try {
            $null = $rootFolder.GetTask($taskName)
            return $true
        } catch {
            $exception = $_.Exception
            while ($null -ne $exception) {
                if ($exception -is [System.Runtime.InteropServices.COMException]) {
                    # 0x80070002 / 0x80070003: no such task
                    if ($exception.HResult -eq -2147024894 -or $exception.HResult -eq -2147024893) {
                        return $false
                    }
                    break
                }
                $exception = $exception.InnerException
            }
            return $null
        }
    } catch {
        return $null
    } finally {
        if ($null -ne $scheduler) {
            [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($scheduler)
        }
    }
}

function Get-KaanCrysisSwitchState {
    <#
    .SYNOPSIS
        The real state behind a CrysisConfig switch (ToggleButton). READ-ONLY.
    .OUTPUTS
        $true / $false, or $null when this switch has no state that can be read.
    #>
    param([string]$Name)

    switch ($Name) {
        "WPFKaanVpnGuardToggle" { return (Test-KaanVpnGuardTaskPresent) }
        default { return $null }
    }
}
