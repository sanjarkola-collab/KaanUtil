Write-Host @'
  _  __                  _   _ _   _ _
 | |/ /__ _  __ _ _ __  | | | | |_(_) |
 | ' // _` |/ _` | '_ \ | | | | __| | |
 | . \ (_| | (_| | | | || |_| | |_| | |
 |_|\_\__,_|\__,_|_| |_| \___/ \__|_|_|

   KaanUtil Pro - Windows 10/11 Optimizasyon ve Guvenlik Paketi
'@ -ForegroundColor Cyan
if ($sync.DryRun) {
    Write-Host "   [DryRun] Simulasyon kipi: hicbir sistem ayari degistirilmez." -ForegroundColor Yellow
}

# Load the configuration files

#region KaanAppCatalog
# applications.json is embedded exactly as written; every consumer uses the WPFInstall-prefixed
# key, so the prefix is added here, once. One key per app: a second, unprefixed alias used to
# double every Install card and every "Kaan Apps" selection (790 cards and 264 selections for
# 395 and 132 apps). The lookup ignores case ordinally so Turkish casing rules cannot miss a key.
$kaanPrefixedApplications = [ordered]@{}
$sync.configs.applicationsHashtable = [System.Collections.Hashtable]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($kaanAppProperty in $sync.configs.applications.PSObject.Properties) {
    $kaanAppKey = if ($kaanAppProperty.Name.StartsWith("WPFInstall", [StringComparison]::Ordinal)) {
        $kaanAppProperty.Name
    } else {
        "WPFInstall$($kaanAppProperty.Name)"
    }
    $kaanPrefixedApplications[$kaanAppKey] = $kaanAppProperty.Value
    $sync.configs.applicationsHashtable[$kaanAppKey] = $kaanAppProperty.Value
}
$sync.configs.applications = [pscustomobject]$kaanPrefixedApplications
#endregion KaanAppCatalog

$sync.configs.appxHashtable = [Hashtable]::new([StringComparer]::OrdinalIgnoreCase)
$sync.configs.appx.PSObject.Properties | ForEach-Object {
    $sync.configs.appxHashtable[$_.Name] = $_.Value
}
# Dark is the default theme. A theme already set in $sync.preferences (Auto, Dark or Light) is kept.
if ($sync.preferences.theme) {
    $sync.preferences.themeExplicit = $true
} else {
    $sync.preferences.theme = "Dark"
}
$sync.preferences.packagemanager = "Winget"

function Test-KaanInternetConnection {
    <#
    .SYNOPSIS
        Whether any well-known resolver answers a TCP connect on port 443 within the timeout.

    .DESCRIPTION
        Read-only: opens and closes TCP connections, sends nothing. IP literals keep a broken
        DNS from stretching the wait. All probes run at once, so an offline machine costs at
        most TimeoutMilliseconds.
    #>
    param(
        [int]$TimeoutMilliseconds = 3000
    )

    try {
        if (-not [System.Net.NetworkInformation.NetworkInterface]::GetIsNetworkAvailable()) {
            return $false
        }
    } catch {
        Write-Verbose "Network availability query failed: $($_.Exception.Message)"
    }

    $clients = New-Object System.Collections.Generic.List[System.Net.Sockets.TcpClient]
    $attempts = New-Object System.Collections.Generic.List[object]
    $handles = New-Object System.Collections.Generic.List[System.Threading.WaitHandle]
    try {
        foreach ($address in @("1.1.1.1", "8.8.8.8", "9.9.9.9")) {
            $client = New-Object System.Net.Sockets.TcpClient
            $clients.Add($client)
            try {
                $ar = $client.BeginConnect([System.Net.IPAddress]::Parse($address), 443, $null, $null)
                $attempts.Add($ar)
                if ($ar -and $ar.AsyncWaitHandle) {
                    $handles.Add($ar.AsyncWaitHandle)
                }
            } catch {
                Write-Verbose "Probe to $address could not start: $($_.Exception.Message)"
            }
        }

        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        while ($clock.ElapsedMilliseconds -lt $TimeoutMilliseconds) {
            foreach ($client in $clients) {
                if ($client.Connected) { return $true }
            }
            $hasPending = $false
            foreach ($attempt in $attempts) {
                if (-not $attempt.IsCompleted) {
                    $hasPending = $true
                    break
                }
            }
            if (-not $hasPending) { break }

            $remaining = $TimeoutMilliseconds - [int]$clock.ElapsedMilliseconds
            if ($remaining -le 0) { break }

            if ($handles.Count -gt 0) {
                $waitMs = [Math]::Min($remaining, 50)
                [void][System.Threading.WaitHandle]::WaitAny([System.Threading.WaitHandle[]]$handles.ToArray(), $waitMs)
            } else {
                Start-Sleep -Milliseconds 25
            }
        }
        foreach ($client in $clients) {
            if ($client.Connected) { return $true }
        }
        return $false
    } finally {
        foreach ($handle in $handles) {
            try { $handle.Close() } catch { $null = $_ }
        }
        foreach ($client in $clients) {
            try { $client.Close() } catch { Write-Verbose "Probe socket close failed: $($_.Exception.Message)" }
        }
    }
}

#===========================================================================
# Headless runs never build a window
#===========================================================================
#
# scripts/start.ps1 has already rejected unknown names, unknown actions and conflicting modes
# (exit 4) and picked one run mode. Every headless mode honours -DryRun ($sync.DryRun).

$kaanRunMode = if ($script:KaanRunMode) { $script:KaanRunMode } else { "Gui" }
$kaanDryRun = [bool]$sync.DryRun

if ($kaanRunMode -ne "Gui" -and $kaanRunMode -ne "Terminal") {
    $headlessCode = $null

    # Turns what a fast path returned into an exit code. Success has to be reported: a $true or
    # a result whose Success is set. Nothing at all, or any $false, is a failure.
    $kaanExitCodeFromResult = {
        param([object[]]$Output)
        $reportedSuccess = $false
        foreach ($item in @($Output)) {
            if ($null -eq $item) { continue }
            if ($item -is [bool]) {
                if (-not $item) { return 1 }
                $reportedSuccess = $true
                continue
            }
            $successProperty = $item.PSObject.Properties["Success"]
            if ($null -ne $successProperty) {
                if (-not [bool]$successProperty.Value) { return 1 }
                $reportedSuccess = $true
            }
        }
        if ($reportedSuccess) { return 0 }
        return 1
    }

    try {
        # What the run selects: a preset, a config file and/or apps. QuickTweak is the Gaming
        # preset; InstallApps with -OnlyApps installs those apps without the menu.
        $kaanSelection = $null
        if ($kaanRunMode -eq "Selection") {
            $kaanSelection = @{ Preset = $Preset; Config = $Config; Apps = @($OnlyApps) }
            if (-not [string]::IsNullOrWhiteSpace($ExportConfig)) { $kaanSelection['ExportConfig'] = $ExportConfig }
        } elseif ($kaanRunMode -eq "Action" -and $Action -eq "QuickTweak") {
            $kaanSelection = @{ Preset = "Standard"; Config = $null; Apps = @() }
        } elseif ($kaanRunMode -eq "Action" -and $Action -eq "InstallApps" -and @($OnlyApps | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }).Count -gt 0) {
            $kaanSelection = @{ Preset = $null; Config = $null; Apps = @($OnlyApps) }
        }

        $kaanInvalidArgument = $null
        $kaanPresetName = $null
        $kaanAppKeys = New-Object System.Collections.Generic.List[string]
        if ($null -ne $kaanSelection) {
            if (-not [string]::IsNullOrWhiteSpace($kaanSelection.Preset)) {
                $kaanPresetProperty = $null
                if ($null -ne $sync.configs.preset) {
                    $kaanPresetProperty = $sync.configs.preset.PSObject.Properties[([string]$kaanSelection.Preset).Trim()]
                }
                if ($null -eq $kaanPresetProperty) {
                    $kaanPresetNames = if ($null -ne $sync.configs.preset) { @($sync.configs.preset.PSObject.Properties.Name) -join ", " } else { "(preset.json yuklenmedi)" }
                    $kaanInvalidArgument = "There is no preset called '$($kaanSelection.Preset)'. Gecerli hazir ayarlar: $kaanPresetNames"
                } else {
                    $kaanPresetName = $kaanPresetProperty.Name
                }
            }

            # -OnlyApps arrives as one "a,b" string through powershell -File, so commas are split
            # here. A token may be the catalog key (with or without WPFInstall) or a winget id.
            $kaanAppTokens = @($kaanSelection.Apps | ForEach-Object { ([string]$_).Split(",") } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
            if ($null -eq $kaanInvalidArgument -and $kaanAppTokens.Count -gt 0) {
                $kaanAppLookup = New-Object "System.Collections.Generic.Dictionary[string,string]" ([StringComparer]::OrdinalIgnoreCase)
                foreach ($kaanAppEntry in $sync.configs.applicationsHashtable.GetEnumerator()) {
                    $kaanAppLookup[$kaanAppEntry.Key] = $kaanAppEntry.Key
                    $kaanAppLookup[$kaanAppEntry.Key.Substring("WPFInstall".Length)] = $kaanAppEntry.Key
                }
                foreach ($kaanAppEntry in $sync.configs.applicationsHashtable.GetEnumerator()) {
                    $kaanWingetId = [string]$kaanAppEntry.Value.winget
                    if (-not [string]::IsNullOrWhiteSpace($kaanWingetId) -and -not $kaanAppLookup.ContainsKey($kaanWingetId)) {
                        $kaanAppLookup[$kaanWingetId] = $kaanAppEntry.Key
                    }
                }
                $kaanUnknownApps = New-Object System.Collections.Generic.List[string]
                foreach ($kaanAppToken in $kaanAppTokens) {
                    if ($kaanAppLookup.ContainsKey($kaanAppToken)) {
                        if (-not $kaanAppKeys.Contains($kaanAppLookup[$kaanAppToken])) {
                            $kaanAppKeys.Add($kaanAppLookup[$kaanAppToken])
                        }
                    } else {
                        $kaanUnknownApps.Add($kaanAppToken)
                    }
                }
                if ($kaanUnknownApps.Count -gt 0) {
                    $kaanInvalidArgument = "Katalogda olmayan uygulama(lar): $($kaanUnknownApps -join ', ')"
                }
            }
        }

        if ($null -ne $kaanInvalidArgument) {
            Write-Host "[KaanUtil] $kaanInvalidArgument" -ForegroundColor Red
            $headlessCode = 4
        } else {
            Initialize-WinUtilRunspacePool | Out-Null

            if ($null -ne $kaanSelection) {
                if ($kaanPresetName) {
                    Write-WinUtilLog -Component "AutoRun" -Message "Applying preset '$kaanPresetName'."
                    # SkipUnknown so a retired entry in a preset is named and stepped over rather than
                    # ending a headless run that has nobody to read the error
                    $skipped = @(Update-WinUtilSelections -flatJson $sync.configs.preset.$kaanPresetName -SkipUnknown)
                    if ($skipped.Count -gt 0) {
                        Write-WinUtilLog -Level "WARN" -Component "AutoRun" -Message "Preset '$kaanPresetName' names $($skipped.Count) entr(y/ies) this version does not have: $($skipped -join ', ')"
                    }
                }

                # Both may be given: the preset sets a baseline and the config adds to it
                if (-not [string]::IsNullOrWhiteSpace($kaanSelection.Config)) {
                    Write-WinUtilLog -Component "AutoRun" -Message "Importing selections from '$($kaanSelection.Config)'."
                    Invoke-WPFImpex -type "import" -Config $kaanSelection.Config -Merge:([bool]$kaanPresetName) -ThrowOnError
                }

                if ($kaanAppKeys.Count -gt 0) {
                    Write-WinUtilLog -Component "AutoRun" -Message "Selecting $($kaanAppKeys.Count) app(s): $($kaanAppKeys -join ', ')"
                    [void](Update-WinUtilSelections -flatJson $kaanAppKeys.ToArray())
                }

                if (-not [string]::IsNullOrWhiteSpace($kaanSelection.ExportConfig)) {
                    $hasAnySelected = $false
                    foreach ($listName in @('selectedApps', 'selectedTweaks', 'selectedToggles', 'selectedFeatures', 'selectedAppx', 'selectedCrysisTweaks', 'selectedCrysisConfigs')) {
                        if ($sync[$listName] -and @($sync[$listName]).Count -gt 0) {
                            $hasAnySelected = $true
                            break
                        }
                    }
                    if (-not $hasAnySelected -and $null -ne $sync.configs.preset.Standard) {
                        Write-WinUtilLog -Component "AutoRun" -Message "No preset specified with -ExportConfig; populating with 'Standard' preset."
                        [void](Update-WinUtilSelections -flatJson $sync.configs.preset.Standard -SkipUnknown)
                    }
                    if ($kaanDryRun) {
                        Write-WinUtilLog -Component "AutoRun" -Message "[DryRun] Selections would be exported to '$($kaanSelection.ExportConfig)'; no file was written."
                        $headlessCode = 0
                    } else {
                        Write-WinUtilLog -Component "AutoRun" -Message "Exporting selections to '$($kaanSelection.ExportConfig)'."
                        Invoke-WPFImpex -type "export" -Config $kaanSelection.ExportConfig -ThrowOnError
                        if ([string]::IsNullOrWhiteSpace($kaanSelection.Preset) -and [string]::IsNullOrWhiteSpace($kaanSelection.Config) -and $kaanAppKeys.Count -eq 0) {
                            $headlessCode = 0
                        }
                    }
                }

                if ($null -eq $headlessCode) {
                    if ($kaanDryRun) {
                        # The selection lists are only data; nothing below this line runs in DryRun
                        $kaanPlanned = 0
                        Write-Host "`n[DryRun] Secilenler uygulanmayacak. Plan:" -ForegroundColor Yellow
                        foreach ($kaanListName in @("selectedTweaks", "selectedToggles", "selectedFeatures", "selectedApps", "selectedAppx", "selectedCrysisTweaks", "selectedCrysisConfigs")) {
                            $kaanListItems = @($sync[$kaanListName])
                            if ($kaanListItems.Count -gt 0) {
                                $kaanPlanned += $kaanListItems.Count
                                Write-Host ("  {0} ({1}): {2}" -f $kaanListName, $kaanListItems.Count, ($kaanListItems -join ", "))
                            }
                        }
                        Write-WinUtilLog -Component "AutoRun" -Message "[DryRun] $kaanPlanned item(s) would be applied; nothing was changed."
                        $headlessCode = if ($kaanPlanned -gt 0) { 0 } else { 2 }
                    } else {
                        $summary = Invoke-WinUtilAutoRun
                        $headlessCode = Write-WinUtilAutoRunSummary -Summary $summary
                    }
                }
            } else {
                switch ($kaanRunMode) {
                    "ApplyAll" {
                        $headlessCode = & $kaanExitCodeFromResult @(Invoke-KaanApplyAll -DryRun:$kaanDryRun)
                    }
                    "Undo" {
                        $headlessCode = & $kaanExitCodeFromResult @(Invoke-KaanUndoAll -DryRun:$kaanDryRun)
                    }
                    "Action" {
                        Write-WinUtilLog -Component "Action" -Message "Fast path '$Action' starting$(if ($kaanDryRun) { ' (DryRun)' })."
                        switch -Exact ($Action) {
                            "CpuParking" {
                                $headlessCode = & $kaanExitCodeFromResult @(Disable-KaanCpuParking -DryRun:$kaanDryRun)
                            }
                            "MemoryPurge" {
                                $headlessCode = & $kaanExitCodeFromResult @(Invoke-KaanMemoryPurge -DryRun:$kaanDryRun)
                            }
                            "UpdateDNS" {
                                $headlessCode = & $kaanExitCodeFromResult @(Set-KaanNextDnsDoH -Provider "NextDNS" -DoHPolicy 2 -SaveState -DryRun:$kaanDryRun)
                            }
                            "DPIBypass" {
                                $headlessCode = & $kaanExitCodeFromResult @(Install-KaanGoodbyeDpi -DryRun:$kaanDryRun)
                            }
                            { $_ -in @("KaanSuite", "CrysisDaye") } {
                                $headlessCode = & $kaanExitCodeFromResult @(Invoke-KaanCrysisDayiBatch -DryRun:$kaanDryRun)
                            }
                            { $_ -in @("KaanSuiteUndo", "CrysisDayeUndo") } {
                                $headlessCode = & $kaanExitCodeFromResult @(Undo-KaanCrysisDayiBatch -DryRun:$kaanDryRun)
                            }
                            "RestorePoint" {
                                $headlessCode = & $kaanExitCodeFromResult @(Invoke-KaanRestorePoint -DryRun:$kaanDryRun)
                            }
                            "DiagReport" {
                                $kaanReportPath = @(Export-KaanDiagnosticsReport -DryRun:$kaanDryRun | Where-Object { $_ -is [string] -and -not [string]::IsNullOrWhiteSpace($_) }) | Select-Object -Last 1
                                if (-not $kaanReportPath) {
                                    $headlessCode = 1
                                } elseif ($kaanDryRun) {
                                    # Nothing was written; the path is only where it would go
                                    Write-Host "[DryRun] Rapor yazilmadi; planlanan yol: $kaanReportPath" -ForegroundColor Yellow
                                    $headlessCode = 0
                                } elseif (Test-Path -LiteralPath $kaanReportPath -PathType Leaf) {
                                    Write-Host "Rapor: $kaanReportPath" -ForegroundColor Green
                                    $headlessCode = 0
                                } else {
                                    Write-Host "Rapor dosyasi olusmadi: $kaanReportPath" -ForegroundColor Red
                                    $headlessCode = 1
                                }
                            }
                            "InstallApps" {
                                # The interactive catalog; -OnlyApps runs above as a selection instead
                                Show-KaanAppsMenu
                                $headlessCode = 0
                            }
                            default {
                                Write-Host "[KaanUtil] Bilinmeyen hizli eylem: '$Action'" -ForegroundColor Red
                                $headlessCode = 4
                            }
                        }
                    }
                }
            }
        }
    } catch {
        Write-WinUtilErrorRecord -ErrorRecord $_ -Component "AutoRun" -Context "Headless run"
        Write-Host "KaanUtil islemi tamamlayamadi: $($_.Exception.Message)" -ForegroundColor Red
        $headlessCode = 1
    } finally {
        if ($null -eq $headlessCode) {
            $headlessCode = 1
        }
        Close-WinUtilRunspacePool
        [System.GC]::Collect()
        try { Stop-Transcript -ErrorAction SilentlyContinue | Out-Null } catch { $null = $_ }
    }

    # An isolated elevated child and an explicit file launch own their process. The documented
    # in-memory invocation runs inside the caller's terminal and must return without closing it.
    if ($env:WINUTIL_HEADLESS_CHILD -eq "1" -or $script:WinUtilIsFileProcess) {
        # The elevated child (started by scripts/start.ps1 from a non-elevated shell) has its own
        # console, which closes on exit: the findings, the score or the error would be gone before
        # anyone read them, and the parent only receives the exit code. -Unattended, a
        # -NonInteractive host and redirected input never wait.
        if ($env:WINUTIL_HEADLESS_CHILD -eq "1" -and -not $sync.Unattended -and [Environment]::UserInteractive) {
            $kaanCanWaitForKey = -not (@([Environment]::GetCommandLineArgs() | Where-Object {
                ([string]$_).StartsWith("-non", [StringComparison]::OrdinalIgnoreCase)
            }).Count -gt 0)
            try {
                if ([Console]::IsInputRedirected) { $kaanCanWaitForKey = $false }
            } catch {
                $kaanCanWaitForKey = $false
            }
            if ($kaanCanWaitForKey) {
                Write-Host ""
                Write-Host "Sonuc kodu: $headlessCode. Gunluk: $($sync.transcriptPath)" -ForegroundColor DarkGray
                Write-Host "Pencereyi kapatmak icin bir tusa basin..." -ForegroundColor Cyan
                try {
                    [void]$Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
                } catch {
                    Write-Verbose "No key could be read: $($_.Exception.Message)"
                }
            }
        }
        exit $headlessCode
    }
    $global:LASTEXITCODE = $headlessCode
    return $headlessCode
}

#===========================================================================
# Console dashboard (-Terminal / -TUI)
#===========================================================================

if ($kaanRunMode -eq "Terminal") {
    $terminalCode = 0
    try {
        Initialize-WinUtilRunspacePool | Out-Null
        Show-KaanMainMenu
    } catch {
        Write-WinUtilErrorRecord -ErrorRecord $_ -Component "Terminal" -Context "Console dashboard"
        Write-Host "Konsol panosu hata ile kapandi: $($_.Exception.Message)" -ForegroundColor Red
        $terminalCode = 1
    } finally {
        Close-WinUtilRunspacePool
        [System.GC]::Collect()
        try { Stop-Transcript -ErrorAction SilentlyContinue | Out-Null } catch { $null = $_ }
    }

    $global:LASTEXITCODE = $terminalCode
    if ($script:WinUtilIsFileProcess) { exit $terminalCode }
    return $terminalCode
}

#===========================================================================
# Start the interface on its own thread and manage it from here
#===========================================================================
#
# The main thread stays out of the window's way. It creates the dedicated STA runspace the
# interface lives on, waits for that window to close, and reports anything the interface
# thread failed with. Work started from the interface goes to the worker pool through
# Start-WinUtilJob, so neither the window nor this thread is ever blocked by it.

# Start tab resolution: if explicitly launched with -Offline ($PARAM_OFFLINE), open on Tweaks tab (WPFTab2BT).
# Otherwise, default immediately to Install tab (WPFTab1BT) without stalling UI initialization.
$sync.StartTab = if ($sync.Offline) { "WPFTab2BT" } else { "WPFTab1BT" }

$sync.UIRunspace = $null
$uiShell = $null
$uiFailed = $false
try {
    $sync.UIRunspace = [runspacefactory]::CreateRunspace($Host, (New-WinUtilSessionState))
    $sync.UIRunspace.ApartmentState = "STA"
    $sync.UIRunspace.ThreadOptions = "ReuseThread"
    $sync.UIRunspace.Open()

    $uiShell = [powershell]::Create()
    $uiShell.Runspace = $sync.UIRunspace
    # Windows PowerShell 5.1 gives a runspace the host's culture, so the pin from start.ps1 is
    # repeated on the interface thread
    [void]$uiShell.AddScript({
        [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
        [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
        Start-WinUtilUserInterface
    })

    # Start parallel 32x32 app icon decode concurrently with XAML parse & window creation
    if (Get-Command -Name 'Start-KaanAppIconPreload' -ErrorAction SilentlyContinue) {
        Start-KaanAppIconPreload
    }

    Write-WinUtilLog -Component "UI" -Message "Starting the interface thread."
    $uiHandle = $uiShell.BeginInvoke()

    # Decoupled Startup Connectivity Probe:
    # Uses a slim InitialSessionState (only $sync + 3 helpers) instead of cloning all 600+ functions.
    if (-not $sync.Offline) {
        $probeRunspace = $null
        $probeShell = $null
        try {
            $probeState = [System.Management.Automation.Runspaces.InitialSessionState]::CreateDefault()
            $probeState.Variables.Add([System.Management.Automation.Runspaces.SessionStateVariableEntry]::new("sync", $sync, $null))
            foreach ($fnName in @('Test-KaanInternetConnection', 'Write-WinUtilLog', 'Invoke-WPFUIThread', 'Test-WinUtilUIAlive', 'Get-WinUtilUIDispatchFallbackBridge', 'Test-WinUtilDispatcherShutdownException')) {
                $fnInfo = Get-Item -LiteralPath "Function:\$fnName" -ErrorAction SilentlyContinue
                if ($null -ne $fnInfo) {
                    $probeState.Commands.Add([System.Management.Automation.Runspaces.SessionStateFunctionEntry]::new($fnInfo.Name, $fnInfo.Definition))
                }
            }
            $probeRunspace = [runspacefactory]::CreateRunspace($probeState)
            $probeRunspace.ApartmentState = "MTA"
            $probeRunspace.ThreadOptions = "ReuseThread"
            $probeRunspace.Open()

            $probeShell = [powershell]::Create()
            $probeShell.Runspace = $probeRunspace
            [void]$probeShell.AddScript({
                [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
                [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
                $isConnected = Test-KaanInternetConnection -TimeoutMilliseconds 3000
                if (-not $isConnected) {
                    $sync.Offline = $true
                    $sync.OfflineSource = "Probe"
                    $sync.OfflineProbeAt = [datetime]::Now
                    Write-WinUtilLog -Level "WARN" -Component "Network" -Message "Internet baglantisi bulunamadi; yerel ozellikler calisir, indirme gerektirenler hata verir."
                    if (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) {
                        Invoke-WPFUIThread -Async -ScriptBlock {
                            if ($sync.WPFOfflineBanner) {
                                $sync.WPFOfflineBanner.Visibility = [System.Windows.Visibility]::Visible
                            }
                        }
                    }
                }
            })
            $probeHandle = $probeShell.BeginInvoke()
            Register-WinUtilRunspaceCleanup -PowerShell $probeShell -Handle $probeHandle -Runspace $probeRunspace
            $probeShell = $null
            $probeRunspace = $null
        } catch {
            Write-WinUtilLog -Level "WARN" -Component "Network" -Message "Startup connectivity probe skipped: $($_.Exception.Message)"
        } finally {
            if ($probeShell -is [System.IDisposable]) { $probeShell.Dispose() }
            if ($probeRunspace -is [System.IDisposable]) { $probeRunspace.Dispose() }
        }
    }

    # This thread has nothing to do but wait, so it pays for the overlay render rather than
    # leaving it to the thread that is building the window
    Start-WinUtilAssetRendering | Out-Null

    $uiHandle.AsyncWaitHandle.WaitOne() | Out-Null

    try {
        $uiShell.EndInvoke($uiHandle) | Out-Null
    } catch {
        $uiFailed = $true
        Write-WinUtilErrorRecord -ErrorRecord $_ -Component "UI" -Context "Interface thread stopped"
    }

    foreach ($uiWarning in $uiShell.Streams.Warning) {
        Write-WinUtilLog -Level "WARN" -Component "UI" -Message $uiWarning.Message
    }

    foreach ($uiError in $uiShell.Streams.Error) {
        Write-WinUtilErrorRecord -ErrorRecord $uiError -Component "UI" -Context "Interface thread"
    }
} finally {
    if ($uiShell -is [System.IDisposable]) { $uiShell.Dispose() }
    if ($sync.UIRunspace -is [System.IDisposable]) { $sync.UIRunspace.Dispose() }
    if ($sync.ContainsKey('UIRunspace')) { $sync.Remove("UIRunspace") }
}

# The window may have been closed over a job that the user chose to let finish. It is still on
# the worker pool, so the pool cannot be closed until it is done.
Wait-WinUtilRemainingWork

# A source ISO verified for step 3 stays mounted while the window is open; nothing else dismounts
# it once the window is gone
Dismount-WinUtilTrackedISO

Close-WinUtilRunspacePool
[System.GC]::Collect()

Write-Host "Gule gule!" -ForegroundColor Cyan
try { Stop-Transcript -ErrorAction SilentlyContinue | Out-Null } catch { $null = $_ }

if ($uiFailed) {
    $global:LASTEXITCODE = 1
    if ($script:WinUtilIsFileProcess) { exit 1 }
    return 1
}

# Native tools run from the window leave their own exit codes behind; the run itself succeeded
$global:LASTEXITCODE = 0
