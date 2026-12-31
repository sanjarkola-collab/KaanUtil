#===========================================================================
# Tests - every CrysisConfig action, CrysisTweak and Config-tab function in DryRun
#
# Each entry the window can run is run with DryRun on, the way the job layer runs it, while every
# command that changes the machine is replaced by a recorder. An entry passes when it does not
# throw and records nothing. Reads still run: on Windows they read the real machine; elsewhere the
# Windows-only commands are stubbed so the handlers can load and take their DryRun path.
#
# Recorders, not throwing mocks: most handlers wrap their work in try/catch, so a mock that throws
# would be caught and logged, and a DryRun violation would pass as a handled error.

BeforeDiscovery {
    $repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    function Read-KaanSweepConfig {
        param([string]$Name)
        $path = Join-Path $repoRoot "config\$Name.json"
        if (-not (Test-Path -LiteralPath $path)) {
            if ($Name -eq 'crysisconfig') { $path = Join-Path $repoRoot "config\kaanconfig.json" }
            elseif ($Name -eq 'crysistweaks') { $path = Join-Path $repoRoot "config\kaantweaks.json" }
        }
        Get-Content -Path $path -Raw -Encoding UTF8 | ConvertFrom-Json
    }

    $script:configActionCases = @(
        foreach ($entry in (Read-KaanSweepConfig -Name "crysisconfig").PSObject.Properties) {
            if ($entry.Name.StartsWith("_", [StringComparison]::Ordinal) -or $entry.Value -isnot [pscustomobject]) { continue }
            $handler = if ([string]::IsNullOrWhiteSpace([string]$entry.Value.function)) { "Invoke-KaanCrysisConfigAction" } else { [string]$entry.Value.function }
            @{ Key = $entry.Name; Handler = $handler; IsSwitch = ([string]$entry.Value.Type -eq "ToggleButton") }
        }
    )

    $script:tweakCases = @(
        foreach ($entry in (Read-KaanSweepConfig -Name "crysistweaks").PSObject.Properties) {
            if ($entry.Name.StartsWith("_", [StringComparison]::Ordinal) -or $entry.Value -isnot [pscustomobject]) { continue }
            @{ Key = $entry.Name }
        }
    )

    # tweaks.json through the upstream engine (the Tweaks button, Undo all and toggle switches
    # all call Invoke-WinUtilTweaks), and the combo boxes, which apply on selection
    $tweaksConfig = Read-KaanSweepConfig -Name "tweaks"
    $script:winUtilTweakCases = @(
        foreach ($entry in $tweaksConfig.PSObject.Properties) {
            if ($entry.Value -isnot [pscustomobject] -or [string]$entry.Value.Type -eq "Combobox") { continue }
            if (-not ($entry.Value.registry -or $entry.Value.service -or $entry.Value.InvokeScript -or $entry.Value.appx)) { continue }
            @{ Key = $entry.Name }
        }
    )
    $script:comboCases = @(
        foreach ($entry in $tweaksConfig.PSObject.Properties) {
            if ([string]$entry.Value.Type -ne "Combobox" -or -not $entry.Value.registry) { continue }
            $state = @($entry.Value.registry)[0].Values.PSObject.Properties.Name | Select-Object -First 1
            @{ Key = $entry.Name; State = [string]$state }
        }
    )

    # Buttons whose workflows come from upstream WinUtil and have no DryRun of their own
    $script:workButtonCases = @(
        "WPFInstall", "WPFUninstall", "WPFInstallUpgrade", "WPFTweaksbutton", "WPFUndoall",
        "WPFAddUltPerf", "WPFRemoveUltPerf", "WPFUpdatesdefault", "WPFUpdatesdisable", "WPFUpdatessecurity",
        "WPFInstallSelectedAppx", "WPFRemoveSelectedAppx"
    ) | ForEach-Object { @{ Button = $_ } }

    $script:isoCases = @(
        "Invoke-WinUtilISOModify", "Invoke-WinUtilISOExport", "Invoke-WinUtilISOWriteUSB", "Invoke-WinUtilISOCleanAndReset"
    ) | ForEach-Object { @{ Function = $_ } }

    # Config tab buttons. Applet shortcuts (WPFPanel* with only an InvokeScript) just open a
    # Windows window and are left out; the DryRun guard lets them run on purpose.
    $script:featureCases = @(
        foreach ($entry in (Read-KaanSweepConfig -Name "feature").PSObject.Properties) {
            if ([string]$entry.Value.Type -ne "Button") { continue }
            $hasFunction = -not [string]::IsNullOrWhiteSpace([string]$entry.Value.function)
            if (-not $hasFunction -and $entry.Name.StartsWith("WPFPanel", [StringComparison]::OrdinalIgnoreCase)) { continue }
            @{ Key = $entry.Name; Function = $(if ($hasFunction) { [string]$entry.Value.function } else { "InvokeScript" }) }
        }
    )
}

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    # Commands that change the machine. Missing ones (outside Windows) get a stub first, since
    # Mock can only replace a command that exists.
    $script:mutatingCommands = @(
        "Set-ItemProperty", "New-ItemProperty", "Remove-ItemProperty", "Rename-ItemProperty",
        "Set-Service", "Stop-Service", "Start-Service", "Restart-Service", "New-Service",
        "Register-ScheduledTask", "Unregister-ScheduledTask", "Enable-ScheduledTask", "Disable-ScheduledTask", "Start-ScheduledTask",
        "Set-DnsClientServerAddress", "Set-DnsClient", "Add-DnsClientDohServerAddress", "Remove-DnsClientDohServerAddress", "Set-DnsClientDohServerAddress",
        "Set-NetAdapterAdvancedProperty", "Set-NetAdapterRss", "Set-NetAdapterPowerManagement", "Enable-NetAdapterBinding", "Disable-NetAdapterBinding",
        "Set-NetTCPSetting", "Set-NetOffloadGlobalSetting", "New-NetFirewallRule", "Remove-NetFirewallRule", "Set-NetFirewallRule", "Enable-NetFirewallRule", "Disable-NetFirewallRule",
        "Set-MpPreference", "Add-MpPreference", "Remove-MpPreference",
        "Enable-WindowsOptionalFeature", "Disable-WindowsOptionalFeature", "Add-WindowsCapability", "Remove-WindowsCapability",
        "Remove-AppxPackage", "Remove-AppxProvisionedPackage", "Add-AppxPackage",
        "Checkpoint-Computer", "Restart-Computer", "Stop-Computer", "Set-ExecutionPolicy", "Set-Acl", "Stop-Process",
        "Start-BitsTransfer", "Expand-Archive"
    )
    $script:fileCommands = @("New-Item", "Remove-Item", "Copy-Item", "Move-Item", "Set-Content", "Add-Content", "Out-File")
    $script:windowsReads = @(
        "Get-CimInstance", "Get-WmiObject", "Get-Service", "Get-ScheduledTask", "Get-ScheduledTaskInfo", "Get-NetAdapter",
        "Get-NetAdapterAdvancedProperty", "Get-NetAdapterBinding", "Get-NetAdapterRss", "Get-NetIPConfiguration", "Get-NetIPInterface",
        "Get-NetRoute", "Get-NetTCPConnection", "Get-NetUDPEndpoint", "Get-NetTCPSetting", "Get-NetFirewallRule", "Get-NetConnectionProfile",
        "Get-DnsClientServerAddress", "Get-DnsClientDohServerAddress", "Get-DnsClientCache", "Clear-DnsClientCache", "Resolve-DnsName",
        "Get-MpPreference", "Get-MpComputerStatus", "Get-AppxPackage", "Get-AppxProvisionedPackage", "Get-WindowsOptionalFeature",
        "Get-WindowsCapability", "Get-Tpm", "Confirm-SecureBootUEFI", "Get-PnpDevice", "Get-PnpDeviceProperty", "Get-Volume",
        "Get-PhysicalDisk", "Get-Disk", "Get-StorageReliabilityCounter", "Get-Counter", "Get-WinEvent", "Get-ComputerRestorePoint",
        "Get-LocalUser", "Get-LocalGroupMember", "Get-SmbServerConfiguration", "Get-WindowsDriver", "Get-AuthenticodeSignature"
    )
    foreach ($name in @($script:mutatingCommands + $script:windowsReads)) {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) {
            New-Item -Path "function:global:$name" -Value ([scriptblock]::Create('param([Parameter(ValueFromRemainingArguments = $true)]$Rest)')) -Force | Out-Null
        }
    }

    # Every function the compiled script carries, so each handler finds what it calls
    foreach ($file in @(Get-ChildItem -Path (Join-Path $script:repoRoot "functions") -Recurse -Filter *.ps1 | Sort-Object FullName)) {
        . $file.FullName
    }

    function script:Read-KaanSweepConfig {
        param([string]$Name)
        Get-Content -Path (Join-Path $script:repoRoot "config\$Name.json") -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    $configs = [pscustomobject]@{}
    foreach ($file in @(Get-ChildItem -Path (Join-Path $script:repoRoot "config") -Filter *.json)) {
        $configs | Add-Member -MemberType NoteProperty -Name $file.BaseName -Value (Read-KaanSweepConfig -Name $file.BaseName)
    }
    if ($configs.PSObject.Properties['kaanconfig'] -and -not $configs.PSObject.Properties['crysisconfig']) { $configs | Add-Member -MemberType NoteProperty -Name crysisconfig -Value $configs.kaanconfig }
    if ($configs.PSObject.Properties['kaantweaks'] -and -not $configs.PSObject.Properties['crysistweaks']) { $configs | Add-Member -MemberType NoteProperty -Name crysistweaks -Value $configs.kaantweaks }
    $appTable = [System.Collections.Hashtable]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($app in $configs.applications.PSObject.Properties) { $appTable["WPFInstall$($app.Name)"] = $app.Value }
    $configs | Add-Member -MemberType NoteProperty -Name applicationsHashtable -Value $appTable

    $script:sweepRoot = Join-Path ([IO.Path]::GetTempPath()) ("kaan-dryrun-sweep-" + [guid]::NewGuid().ToString("N"))
    New-Item -Path $script:sweepRoot -ItemType Directory -Force | Out-Null

    # Outside Windows these are empty and paths built from them fail to bind before any DryRun
    # check is reached. Only missing ones are filled, so a Windows run is unchanged.
    foreach ($variable in @("SystemRoot", "windir", "ProgramData", "LOCALAPPDATA", "APPDATA", "USERPROFILE", "ProgramFiles", "SystemDrive")) {
        if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($variable))) {
            [Environment]::SetEnvironmentVariable($variable, (Join-Path $script:sweepRoot $variable))
        }
    }
    Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
        configs = $configs
        DryRun = $true
        DisableFileLogging = $true
        logPath = Join-Path $script:sweepRoot "sweep.log"
        winutildir = $script:sweepRoot
        KaanRoot = $script:repoRoot
        preferences = [pscustomobject]@{ packagemanager = "Winget" }
        selectedApps = [System.Collections.Generic.List[string]]::new()
        selectedTweaks = [System.Collections.Generic.List[string]]::new()
        selectedToggles = [System.Collections.Generic.List[string]]::new()
        selectedFeatures = [System.Collections.Generic.List[string]]::new()
        selectedAppx = [System.Collections.Generic.List[string]]::new()
        selectedCrysisTweaks = [System.Collections.Generic.List[string]]::new()
        selectedCrysisConfigs = [System.Collections.Generic.List[string]]::new()
        LoggedErrors = [System.Collections.ArrayList]::Synchronized([System.Collections.ArrayList]::new())
    }))

    $script:mutations = [System.Collections.Generic.List[string]]::new()
    $tempRoots = @([IO.Path]::GetTempPath(), $script:sweepRoot) | ForEach-Object { [IO.Path]::GetFullPath($_).TrimEnd('\', '/') }
    $script:isScratchPath = {
        param([string]$Target)
        if ([string]::IsNullOrWhiteSpace($Target)) { return $false }
        try { $full = [IO.Path]::GetFullPath($Target) } catch { return $false }
        foreach ($root in $tempRoots) {
            if ($full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { return $true }
        }
        return $false
    }.GetNewClosure()

    # Logging and prompts: quiet, and every prompt says yes so the path past it is exercised.
    # Defined after the dot-sourcing above, in the same scope, so these replace the real ones.
    function Write-KaanUiLog { param($Message, $Level, $Component) $null = $Message, $Level, $Component  }
    function Write-WinUtilLog { param($Message, $Level, $Component, [switch]$Detail) $null = $Message, $Level, $Component, $Detail  }
    function Show-WinUtilMessage { param($Message, $Title, $Button, $Icon); $null = $Message, $Title, $Button, $Icon;  "Yes" }
    function Show-KaanDialog { param($Message, $Title, $Icon) $null = $Message, $Title, $Icon  }
    function Show-CustomDialog { param($Message, $Title, $EnableScroll) $null = $Message, $Title, $EnableScroll  }
    function Step-WinUtilJob { param($Status, $Percent, $State, $Overlay, [switch]$Hide) $null = $Status, $Percent, $State, $Overlay, $Hide  }
    function Invoke-WPFUIThread { param($ScriptBlock, $Parameters, [switch]$Async) $null = $ScriptBlock, $Parameters, $Async  }
}

AfterAll {
    Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
    if ($script:sweepRoot -and (Test-Path -LiteralPath $script:sweepRoot)) {
        Remove-Item -LiteralPath $script:sweepRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Describe "Every window action in DryRun" {
    BeforeEach {
        $script:mutations.Clear()
        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).DryRun = $true

        foreach ($name in $script:mutatingCommands) {
            Mock -CommandName $name -MockWith ([scriptblock]::Create("`$script:mutations.Add('$name')"))
        }
        foreach ($name in $script:fileCommands) {
            Mock -CommandName $name -MockWith ([scriptblock]::Create(@"
`$target = @(`$Path, `$LiteralPath, `$FilePath, `$Destination) | Where-Object { `$_ } | Select-Object -First 1
if (-not (& `$script:isScratchPath ([string]`$target))) { `$script:mutations.Add('$name ' + [string]`$target) }
"@))
        }
        # A tool opened in its own DryRun mode is the only launch DryRun allows
        Mock Start-Process {
            $argumentText = @($ArgumentList) -join ' '
            # A launched tool must say it runs in DryRun: DriverManager -Mode DryRun, driverguncelle -DryRun
            if ($argumentText -notmatch '-Mode\s+DryRun' -and $argumentText -notmatch '(^|\s)-DryRun(\s|$)') { $script:mutations.Add("Start-Process $FilePath $argumentText") }
        }
        Mock Invoke-KaanNativeTool { if (-not $DryRun) { $script:mutations.Add("native $FilePath $($Arguments -join ' ')") }; [pscustomobject]@{ Success = $true; ExitCode = 0; Output = "" } }
        Mock Invoke-WebRequest { if ($OutFile -and -not (& $script:isScratchPath ([string]$OutFile))) { $script:mutations.Add("download $Uri") } }
        Mock Invoke-RestMethod { }
        Mock Test-Connection { }
        Mock Start-Sleep { }
        Mock Read-Host { "" }
        # A job is where the upstream workflows change the machine; in DryRun none may start
        Mock Start-WinUtilJob { $script:mutations.Add("job $Name") }
        Mock Confirm-WPFUpdatesdisable { $true }
    }

    It "starts no job for <Button> in DryRun" -ForEach $script:workButtonCases {
        { Invoke-WPFButton -Button $Button } | Should -Not -Throw
        $script:mutations | Should -BeNullOrEmpty -Because "DryRun must not change the machine ($Button)"
    }

    It "applies and undoes the tweaks.json entry <Key> through the WinUtil engine without changing the machine" -ForEach $script:winUtilTweakCases {
        { Invoke-WinUtilTweaks $Key } | Should -Not -Throw
        { Invoke-WinUtilTweaks $Key -undo $true } | Should -Not -Throw
        $script:mutations | Should -BeNullOrEmpty -Because "DryRun must not change the machine ($Key)"
    }

    It "refuses the combo box state '<State>' of <Key> in DryRun" -ForEach $script:comboCases {
        $entry = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).configs.tweaks.$Key
        { Set-WinUtilRegistryComboState -Registry $entry.registry -State $State } | Should -Throw "*DryRun*"
        $script:mutations | Should -BeNullOrEmpty -Because "DryRun must not change the machine ($Key)"
    }

    It "starts nothing from the ISO action <Function> in DryRun" -ForEach $script:isoCases {
        { & $Function } | Should -Not -Throw
        $script:mutations | Should -BeNullOrEmpty -Because "DryRun must not write media ($Function)"
    }

    It "runs the CrysisConfig action <Key> without changing the machine" -ForEach $script:configActionCases {
        $arguments = if ($Handler -eq "Invoke-KaanCrysisTweak") {
            @{ TweakKey = $Key; DryRun = $true }
        } else {
            @{ ActionKey = $Key; DryRun = $true }
        }
        if ($IsSwitch) { $arguments.ToggleState = $true }
        { $null = & $Handler @arguments } | Should -Not -Throw
        $script:mutations | Should -BeNullOrEmpty -Because "DryRun must not change the machine ($Key)"
    }

    It "applies and undoes the CrysisTweak <Key> without changing the machine" -ForEach $script:tweakCases {
        { $null = Invoke-KaanCrysisTweak -TweakKey $Key -DryRun } | Should -Not -Throw
        { $null = Invoke-KaanCrysisTweak -TweakKey $Key -Undo -DryRun } | Should -Not -Throw
        $script:mutations | Should -BeNullOrEmpty -Because "DryRun must not change the machine ($Key)"
    }

    It "runs the Config tab button <Key> (<Function>) without changing the machine" -ForEach $script:featureCases {
        # The path a click takes (the job body calls this), guard included
        { $null = Invoke-WPFButtonAction -Button $Key } | Should -Not -Throw
        $script:mutations | Should -BeNullOrEmpty -Because "DryRun must not change the machine ($Key)"
    }
}
