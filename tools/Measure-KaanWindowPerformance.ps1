<#
.SYNOPSIS
    Measures how the real KaanUtil window holds up while tabs are switched and the app list renders.
.DESCRIPTION
    Builds output\KaanUtil.ps1 (unless -SkipCompile), writes a copy of it with a measuring driver
    into -OutputDirectory (never into the repository) and opens that copy with -DryRun, once per
    scenario and PowerShell edition. The copy skips the elevation relaunch; -DryRun keeps every
    action from changing the system. The driver runs on the window's own dispatcher, so the window
    really opens for the duration of each run (about half a minute, plus up to
    -RenderTimeoutSeconds while Install waits for the app list).

    A 40 ms Input-priority timer measures how long the UI thread stalls between ticks; a separate
    runspace samples the process's TCP connections to port 443 twice a second.

    Scenarios:
      Install    Leaves Uygulamalar while the app list renders, returns, then switches
                 Uygulamalar/Optimizasyon 60 times, then settles for 3 s and for as long as the app
                 list is still rendering (at most -RenderTimeoutSeconds). Reports idle timers armed
                 while the tab was hidden, HTTPS remotes, how long the render was waited for, and
                 cards that show a product logo or a drawn glyph.
      TabStress  Posts Click events on random tab buttons (-Clicks at -IntervalMs) with search-box
                 edits. Reports click durations, tab build states and pending activations.
      InstallSearch
                 Types -SearchText into the search box right after start, while the app list is
                 still rendering, and waits until it has rendered. Reports how often and how long
                 Find-AppsByNameOrDescription ran, and checks the result: the number of visible
                 cards must equal the number of apps the search text matches. Not part of All.

    Both scenarios also record memory: the managed heap ([GC]::GetTotalMemory, no forced collection),
    the process working set and the GC collection counts, once just before the switches (Install) or
    clicks (TabStress) start and once after the settle phase. The result carries BaselineMemoryMB,
    FinalMemoryMB, BaselineWorkingSetMB, FinalWorkingSetMB, DeltaWorkingSetMB and the collections
    that ran in between as Gen0CollectionCount, Gen1CollectionCount and Gen2CollectionCount. These
    are reported, not judged: no limit fails a run on them.

    Install also reports CategoryItems, RealizedCategories (category panels loaded in the live
    visual tree: fewer than CategoryItems once the list virtualizes) and CategoryOverflowPx (how
    far the widest one runs past the viewport; 0 means none).

    Each run returns one object; the script exits 1 when a run breaks a limit.
.PARAMETER Scenario
    Install, TabStress, InstallSearch or All (default: Install and TabStress).
.PARAMETER Edition
    Desktop (Windows PowerShell 5.1), Core (PowerShell 7) or Both (default).
.PARAMETER MaxStallMs
    Longest allowed gap between two ticks of the 40 ms measuring timer.
.PARAMETER MaxHttpsRemotes
    Most distinct port-443 remote addresses the window may open during a run.
.PARAMETER MaxHiddenIdleTimers
    Install: most Invoke-WinUtilWhenIdle timers armed while Uygulamalar is hidden.
.PARAMETER RenderTimeoutSeconds
    Install: how long after the 60 switches the run waits for the app list to finish rendering
    before it reports InstallRendered=false. The wait is reported as RenderWaitMs.
.PARAMETER SearchText
    InstallSearch: the text typed into the search box (default 'e', which matches most apps).
.PARAMETER Clicks
    TabStress: number of tab clicks.
.PARAMETER IntervalMs
    TabStress: milliseconds between clicks.
.PARAMETER TimeoutSeconds
    A run that has not closed by then is stopped and reported as failed.
.PARAMETER OutputDirectory
    Where the measuring copy, the console logs and the JSON results go.
.PARAMETER SkipCompile
    Use the existing output\KaanUtil.ps1 as it is.
.EXAMPLE
    pwsh -NoProfile -File .\tools\Measure-KaanWindowPerformance.ps1 -Scenario Install -Edition Desktop
#>
[CmdletBinding()]
param(
    [ValidateSet('Install', 'TabStress', 'InstallSearch', 'All')]
    [string]$Scenario = 'All',
    [ValidateSet('Desktop', 'Core', 'Both')]
    [string]$Edition = 'Both',
    [ValidateRange(100, 60000)]
    [int]$MaxStallMs = 2000,
    [ValidateRange(0, 1000)]
    [int]$MaxHttpsRemotes = 0,
    [ValidateRange(0, 1000)]
    [int]$MaxHiddenIdleTimers = 3,
    [ValidateRange(0, 1800)]
    [int]$RenderTimeoutSeconds = 60,
    [ValidateNotNullOrEmpty()]
    [string]$SearchText = 'e',
    [ValidateRange(1, 5000)]
    [int]$Clicks = 220,
    [ValidateRange(10, 5000)]
    [int]$IntervalMs = 35,
    [ValidateRange(30, 3600)]
    [int]$TimeoutSeconds = 240,
    [string]$OutputDirectory = (Join-Path ([IO.Path]::GetTempPath()) 'KaanUtilPerf'),
    [switch]$SkipCompile
)

$ErrorActionPreference = 'Stop'
$null = $MaxStallMs, $MaxHttpsRemotes, $MaxHiddenIdleTimers
$root = Split-Path -Parent $PSScriptRoot
$compiled = Join-Path $root 'output\KaanUtil.ps1'

# Runs inside the window's process, defined at the elevation gate and started just before
# ShowDialog. Settings arrive in KAAN_PERF_* environment variables, never as script text.
$driver = @'
function Start-WinUtilPerfDriver {
    $sync.PerfState = @{
        Scenario = $env:KAAN_PERF_SCENARIO; Phase = 'start'; Started = [datetime]::Now
        PhaseUntil = [datetime]::Now.AddMilliseconds(300); LastTick = $null; MaxGapMs = 0.0
        LongGaps = [System.Collections.Generic.List[string]]::new(); Stop = $false
        Remote443 = [System.Collections.Generic.HashSet[string]]::new()
        WhenIdle = 0; WhenIdleHidden = 0; Switches = 0; RenderedAt = $null; HiddenRendered = $false
        RenderTimeout = [int]$env:KAAN_PERF_RENDER_TIMEOUT; SettleStarted = $null; RenderDeadline = $null; RenderWaitMs = -1
        Clicks = 0; MaxClicks = [int]$env:KAAN_PERF_CLICKS; Random = [System.Random]::new(1516)
        Buttons = @(1, 2, 3, 4, 7, 8); FirstClickAt = $null; ClickMs = [System.Collections.Generic.List[double]]::new()
        OrigWhenIdle = ${function:Invoke-WinUtilWhenIdle}
        MemoryBefore = $null; MemoryAfter = $null
        InTick = $false; ClickStack = [System.Collections.Generic.List[string]]::new()
        TimerRestarts = 0; TimerStalls = [System.Collections.Generic.List[string]]::new(); TickErrors = [System.Collections.Generic.List[string]]::new()
    }

    function global:Invoke-WinUtilWhenIdle {
        param([scriptblock]$Callback, $Argument, [int]$DelayMilliseconds = 150)
        $sync.PerfState.WhenIdle++
        if ($sync.PerfState.Phase -eq 'hidden') { $sync.PerfState.WhenIdleHidden++ }
        & $sync.PerfState.OrigWhenIdle -Callback $Callback -Argument $Argument -DelayMilliseconds $DelayMilliseconds
    }

    $timer = New-Object System.Windows.Threading.DispatcherTimer([System.Windows.Threading.DispatcherPriority]::Input, $sync.Form.Dispatcher)
    $timer.Interval = [timespan]::FromMilliseconds($(if ($sync.PerfState.Scenario -eq 'TabStress') { [int]$env:KAAN_PERF_INTERVAL } else { 40 }))
    # InstallSearch: count and time every search pass over the app list. Same param block as the
    # original, forwarded with @PSBoundParameters
    $sync.PerfState.SearchCalls = 0; $sync.PerfState.SearchMs = 0.0; $sync.PerfState.SearchMaxMs = 0.0
    $findApps = Get-Item -LiteralPath 'function:Find-AppsByNameOrDescription' -ErrorAction SilentlyContinue
    if ($findApps -and $sync.PerfState.Scenario -eq 'InstallSearch') {
        $sync.PerfState.OrigFindApps = $findApps.ScriptBlock
        $fnAst = $findApps.ScriptBlock.Ast
        if ($fnAst -is [System.Management.Automation.Language.FunctionDefinitionAst]) { $fnAst = $fnAst.Body }
        if ($fnAst.ParamBlock) {
            $proxyBody = @(
                $fnAst.ParamBlock.Extent.Text
                '$__p = $sync.PerfState'
                '$__clock = [System.Diagnostics.Stopwatch]::StartNew()'
                'try { & $__p.OrigFindApps @PSBoundParameters }'
                'finally { $__ms = $__clock.Elapsed.TotalMilliseconds; $__p.SearchCalls++; $__p.SearchMs += $__ms; if ($__ms -gt $__p.SearchMaxMs) { $__p.SearchMaxMs = $__ms } }'
            ) -join "`r`n"
        } else {
            $proxyBody = @(
                '$__p = $sync.PerfState'
                '$__clock = [System.Diagnostics.Stopwatch]::StartNew()'
                'try { & $__p.OrigFindApps @args }'
                'finally { $__ms = $__clock.Elapsed.TotalMilliseconds; $__p.SearchCalls++; $__p.SearchMs += $__ms; if ($__ms -gt $__p.SearchMaxMs) { $__p.SearchMaxMs = $__ms } }'
            ) -join "`r`n"
        }
        $proxy = [scriptblock]::Create($proxyBody)
        Set-Item -LiteralPath 'function:script:Find-AppsByNameOrDescription' -Value $proxy
        Set-Item -LiteralPath 'function:global:Find-AppsByNameOrDescription' -Value $proxy
    }
    # Managed heap without a forced collection, working set, and the collections so far per generation
    $sync.PerfState.Snapshot = {
        [ordered]@{
            Managed = [System.GC]::GetTotalMemory($false)
            WorkingSet = [System.Diagnostics.Process]::GetCurrentProcess().WorkingSet64
            Gen0 = [System.GC]::CollectionCount(0); Gen1 = [System.GC]::CollectionCount(1); Gen2 = [System.GC]::CollectionCount(2)
        }
    }
    # A DispatcherTimer re-arms only once its tick returns normally, so the tick body runs inside a
    # wrapper that records whether a tick is still on the stack when the watchdog below looks
    $sync.PerfState.Tick = {
        param($eventSender)
        $st = $sync.PerfState
        $now = [datetime]::Now
        if ($null -ne $st.LastTick) {
            $gap = ($now - $st.LastTick).TotalMilliseconds
            if ($gap -gt $st.MaxGapMs) { $st.MaxGapMs = $gap }
            if ($gap -gt 400) { $st.LongGaps.Add(('{0} {1:HH:mm:ss.fff} {2} ms' -f $st.Phase, $now, [int]$gap)) }
        }
        $st.LastTick = $now
        if ($null -eq $st.RenderedAt -and $sync.InstallAppEntriesRendered -eq $true) { $st.RenderedAt = $now }

        # Posted, not raised in the tick: a timer re-arms only after its tick returns, while real
        # mouse input keeps arriving inside a yielding build's nested frames
        $click = {
            param($n)
            $button = $sync["WPFTab${n}BT"]
            if (-not $button -or -not $button.IsEnabled) { return }
            $null = $sync.Form.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Input,
                [System.Windows.Threading.DispatcherOperationCallback]{
                    param($b)
                    $sync.PerfState.ClickStack.Add([string]$b.Name)
                    $clock = [System.Diagnostics.Stopwatch]::StartNew()
                    try {
                        $b.RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent))
                    } finally {
                        $sync.PerfState.ClickMs.Add($clock.Elapsed.TotalMilliseconds)
                        $sync.PerfState.ClickStack.RemoveAt($sync.PerfState.ClickStack.Count - 1)
                    }
                    $null
                }, $button)
        }

        if ($st.Phase -ne 'report') {
            if ($st.Scenario -eq 'InstallSearch') {
                if ($now -lt $st.PhaseUntil) { return }
                switch ($st.Phase) {
                    'start' {
                        $st.MemoryBefore = & $st.Snapshot
                        $sync.SearchBar.Text = $env:KAAN_PERF_SEARCH
                        $st.Phase = 'searching'; $st.RenderDeadline = $now.AddSeconds($st.RenderTimeout)
                        return
                    }
                    'searching' {
                        if ($sync.InstallAppEntriesRendered -ne $true -and $now -lt $st.RenderDeadline) { return }
                        $st.Phase = 'settle'; $st.PhaseUntil = $now.AddSeconds(2)
                        return
                    }
                }
            } elseif ($st.Scenario -eq 'TabStress') {
                if ($st.Phase -eq 'start') { $st.Phase = 'click'; $st.FirstClickAt = $now; $st.MemoryBefore = & $st.Snapshot }
                if ($st.Phase -eq 'click') {
                    & $click $st.Buttons[$st.Random.Next($st.Buttons.Count)]
                    if ($st.Random.Next(4) -eq 0 -and $null -ne $sync.SearchBar) {
                        $sync.SearchBar.Text = @('dns', '', 'tele', 'x', 'guc')[$st.Random.Next(5)]
                    }
                    $st.Clicks++
                    if ($st.Clicks -ge $st.MaxClicks) { $st.Phase = 'settle'; $st.PhaseUntil = $now.AddSeconds(8) }
                    return
                }
            } else {
                if ($now -lt $st.PhaseUntil -and $st.Phase -ne 'switch') { return }
                switch ($st.Phase) {
                    'start'  { & $click 2; $st.Phase = 'hidden'; $st.PhaseUntil = $now.AddSeconds(6); return }
                    'hidden' { $st.HiddenRendered = [bool]$sync.InstallAppEntriesRendered; & $click 1; $st.Phase = 'shown'; $st.PhaseUntil = $now.AddSeconds(8); return }
                    'shown'  { $st.Phase = 'switch'; $st.MemoryBefore = & $st.Snapshot; return }
                    'switch' {
                        & $click $(if ($st.Switches % 2 -eq 0) { 2 } else { 1 })
                        $st.Switches++
                        if ($st.Switches -ge 60) {
                            $st.Phase = 'settle'; $st.SettleStarted = $now
                            $st.PhaseUntil = $now.AddSeconds(3); $st.RenderDeadline = $now.AddSeconds($st.RenderTimeout)
                        }
                        return
                    }
                    # On a loaded machine the list can still be rendering here; the run waits for it
                    # instead of reporting a render that the fixed timeline merely did not reach
                    'settle' {
                        $rendered = $sync.InstallAppEntriesRendered -eq $true
                        if (-not $rendered -and $now -lt $st.RenderDeadline) { return }
                        $doneAt = if ($rendered -and $null -ne $st.RenderedAt) { $st.RenderedAt } else { $now }
                        $st.RenderWaitMs = [int][math]::Max(0, ($doneAt - $st.SettleStarted).TotalMilliseconds)
                    }
                }
            }
            if ($now -lt $st.PhaseUntil) { return }
            $st.Phase = 'report'
        }

        ([System.Windows.Threading.DispatcherTimer]$eventSender).Stop()
        $st.Stop = $true
        $st.MemoryAfter = & $st.Snapshot
        try {
            $result = [ordered]@{
                Scenario = $st.Scenario
                UIUnhandledErrors = [int]$sync.UIUnhandledErrors
                MaxTickGapMs = [int]$st.MaxGapMs
                LongGaps = @($st.LongGaps)
                Https443Remotes = @($st.Remote443).Count
                DriverTimerRestarts = $st.TimerRestarts
                DriverTimerStalls = @($st.TimerStalls)
                DriverTickErrors = @($st.TickErrors)
                SessionSeconds = [int]([datetime]::Now - $st.Started).TotalSeconds
            }
            if ($st.MemoryBefore -and $st.MemoryAfter) {
                $mb = { param($bytes) [math]::Round($bytes / 1MB, 1) }
                $result.BaselineMemoryMB = & $mb $st.MemoryBefore.Managed
                $result.FinalMemoryMB = & $mb $st.MemoryAfter.Managed
                $result.BaselineWorkingSetMB = & $mb $st.MemoryBefore.WorkingSet
                $result.FinalWorkingSetMB = & $mb $st.MemoryAfter.WorkingSet
                $result.DeltaWorkingSetMB = & $mb ($st.MemoryAfter.WorkingSet - $st.MemoryBefore.WorkingSet)
                $result.Gen0CollectionCount = $st.MemoryAfter.Gen0 - $st.MemoryBefore.Gen0
                $result.Gen1CollectionCount = $st.MemoryAfter.Gen1 - $st.MemoryBefore.Gen1
                $result.Gen2CollectionCount = $st.MemoryAfter.Gen2 - $st.MemoryBefore.Gen2
            }
            if ($st.Scenario -eq 'InstallSearch') {
                $result.SearchText = [string]$env:KAAN_PERF_SEARCH
                $result.InstallRendered = [bool]$sync.InstallAppEntriesRendered
                $result.RenderedAfterStartMs = if ($st.RenderedAt) { [int]($st.RenderedAt - $st.Started).TotalMilliseconds } else { -1 }
                $result.SearchCalls = $st.SearchCalls
                $result.SearchTotalMs = [int]$st.SearchMs
                $result.SearchMaxMs = [int]$st.SearchMaxMs
                # What the list shows against what the text matches, worked out separately from the
                # same folded fields (name, description, key) the search uses
                $separator = [string][char]0x1F
                $pattern = [System.Management.Automation.WildcardPattern]::new('*' + [System.Management.Automation.WildcardPattern]::Escape((ConvertTo-WinUtilSearchKey $env:KAAN_PERF_SEARCH)) + '*', [System.Management.Automation.WildcardOptions]'IgnoreCase, CultureInvariant')
                $expected = 0; $visible = 0
                foreach ($key in @($sync.configs.applicationsHashtable.Keys)) {
                    $app = $sync.configs.applicationsHashtable[$key]
                    if ($pattern.IsMatch((ConvertTo-WinUtilSearchKey ("{0}$separator{1}$separator{2}" -f $app.Content, $app.Description, $key)))) { $expected++ }
                    $box = $sync[$key]
                    if ($box -is [System.Windows.Controls.CheckBox] -and $box.Parent -and $box.Parent.Parent -and $box.Parent.Parent.Visibility -eq [System.Windows.Visibility]::Visible) { $visible++ }
                }
                $result.ExpectedMatches = $expected
                $result.VisibleMatches = $visible
            } elseif ($st.Scenario -eq 'TabStress') {
                $sorted = @($st.ClickMs | Sort-Object)
                $notReady = @(); if ($sync.TabBuildState) { $notReady = @($sync.TabBuildState.Keys | Where-Object { [string]$sync.TabBuildState[$_] -ne 'Ready' }) }
                $result.Clicks = $st.Clicks
                $result.CurrentTab = [string]$sync.currentTab
                # Joined: an empty array survives ConvertTo-Json as {} on Windows PowerShell 5.1
                $result.NotReadyTabs = @($notReady) -join ','
                $result.PendingActivations = if ($sync.TabActivationPending) { @($sync.TabActivationPending.Keys) -join ',' } else { '' }
                $result.WarmupQueueLeft = if ($sync.TabWarmupQueue) { [int]$sync.TabWarmupQueue.Count } else { 0 }
                $result.FirstClickAfterShowMs = [int]($st.FirstClickAt - $st.Started).TotalMilliseconds
                $result.ClickMsMedian = if ($sorted.Count) { [math]::Round($sorted[[int]($sorted.Count / 2)], 1) } else { 0 }
                $result.ClickMsMax = if ($sorted.Count) { [math]::Round($sorted[-1], 1) } else { 0 }
            } else {
                # A card whose content is not the usual panel counts as neither logo nor glyph
                $leading = foreach ($key in @($sync.Keys | Where-Object { $_ -like 'WPFInstall*' -and $sync[$_] -is [System.Windows.Controls.CheckBox] })) {
                    try { $sync[$key].Content.Children[0].Children[0] } catch { $null }
                }
                $result.InstallRendered = [bool]$sync.InstallAppEntriesRendered
                $result.RenderedAfterStartMs = if ($st.RenderedAt) { [int]($st.RenderedAt - $st.Started).TotalMilliseconds } else { -1 }
                $result.RenderWaitMs = $st.RenderWaitMs
                $result.RenderTimeoutSeconds = $st.RenderTimeout
                $result.RenderedWhileHidden = [bool]$st.HiddenRendered
                $result.WhenIdleTimersWhileHidden = $st.WhenIdleHidden
                $result.WhenIdleTimersTotal = $st.WhenIdle
                $result.ProductIconCards = @($leading | Where-Object { $_ -is [System.Windows.Controls.Image] }).Count
                $result.GlyphCards = @($leading | Where-Object { $_ -is [System.Windows.Controls.Border] }).Count
                $result.Switches = $st.Switches
                # Virtualization: how many category containers are in the visual tree at all, and
                # how far the widest one reaches past the viewport (0 = no horizontal overflow)
                if ($sync.ItemsControl) {
                    # Panels, whether the items are the panels or { Category; Panel } records
                    $items = if (Get-Command -Name Get-WinUtilInstallCategoryPanel -ErrorAction SilentlyContinue) { @(Get-WinUtilInstallCategoryPanel) } else { @($sync.ItemsControl.Items) }
                    $result.CategoryItems = $items.Count
                    # IsLoaded, not a visual parent: a container the panel cleaned up keeps its content
                    $result.RealizedCategories = @($items | Where-Object { $_.IsLoaded }).Count
                    # The list's own ScrollViewer: in the ItemsControl's template if it has one, else
                    # the nearest one around it (an outer one further up would give the wrong width)
                    $viewer = $null
                    if ([System.Windows.Media.VisualTreeHelper]::GetChildrenCount($sync.ItemsControl) -gt 0) {
                        $root = [System.Windows.Media.VisualTreeHelper]::GetChild($sync.ItemsControl, 0)
                        if ($root -is [System.Windows.Controls.ScrollViewer]) { $viewer = $root }
                    }
                    if (-not $viewer) {
                        $node = [System.Windows.Media.VisualTreeHelper]::GetParent($sync.ItemsControl)
                        while ($node -and -not ($node -is [System.Windows.Controls.ScrollViewer])) { $node = [System.Windows.Media.VisualTreeHelper]::GetParent($node) }
                        $viewer = $node
                    }
                    $widest = ($items | Where-Object { $_.IsLoaded } | ForEach-Object { $_.ActualWidth } | Measure-Object -Maximum).Maximum
                    $result.CategoryOverflowPx = if ($viewer -and $widest) { [int][math]::Max(0, $widest - $viewer.ViewportWidth) } else { -1 }
                }
            }
        } catch {
            $result = [ordered]@{ Scenario = $st.Scenario; DriverError = [string]$_ }
        } finally {
            $sync.ForceClose = $true
        }
        $result | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $env:KAAN_PERF_OUT -Encoding UTF8
        # Posted: the window's closing work runs after this tick has returned
        $null = $sync.Form.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [Action]{ $sync.Form.Close() })
    }
    $timer.Add_Tick({
        param($eventSender)
        $sync.PerfState.InTick = $true
        try { & $sync.PerfState.Tick $eventSender }
        catch { $sync.PerfState.TickErrors.Add(('{0} {1}' -f $sync.PerfState.Phase, $_.Exception.Message)) }
        finally { $sync.PerfState.InTick = $false }
    })

    # Off the interface thread: Get-NetTCPConnection is a CIM query of about half a second and, run
    # in the tick, it would be the stall being measured. The same loop is a watchdog for the timer
    # itself: when no tick has run for 5 s it notes the driver's state and re-arms the timer with
    # plain .NET delegates (a script block posted from here would need this runspace's thread).
    $sync.PerfState.Timer = $timer
    $stopTimer = [Delegate]::CreateDelegate([Action], $timer, 'Stop')
    $startTimer = [Delegate]::CreateDelegate([Action], $timer, 'Start')
    $sampler = [powershell]::Create()
    $null = $sampler.AddScript({
        param($ProcessId, $Remotes, $State, $Sync, $StopTimer, $StartTimer)
        $nextLook = [datetime]::Now
        while (-not $State.Stop) {
            foreach ($c in @(Get-NetTCPConnection -OwningProcess $ProcessId -RemotePort 443 -ErrorAction SilentlyContinue)) {
                [System.Threading.Monitor]::Enter($Remotes)
                try { [void]$Remotes.Add([string]$c.RemoteAddress) } finally { [System.Threading.Monitor]::Exit($Remotes) }
            }
            $now = [datetime]::Now
            if ($State.LastTick -and $now -ge $nextLook -and ($now - $State.LastTick).TotalSeconds -gt 5 -and -not $State.Stop) {
                $clickCount = 0
                $stackSnap = ''
                [System.Threading.Monitor]::Enter($State.ClickStack)
                try { $stackSnap = (@($State.ClickStack) -join '>') } finally { [System.Threading.Monitor]::Exit($State.ClickStack) }
                [System.Threading.Monitor]::Enter($State.ClickMs)
                try { $clickCount = $State.ClickMs.Count } finally { [System.Threading.Monitor]::Exit($State.ClickMs) }
                $stallMsg = '{0:HH:mm:ss.fff} phase={1} inTick={2} enabled={3} clicks={4} stack={5} tab={6}' -f $now, $State.Phase, $State.InTick, $State.Timer.IsEnabled, $clickCount, $stackSnap, $Sync.currentTab
                [System.Threading.Monitor]::Enter($State.TimerStalls)
                try { $State.TimerStalls.Add($stallMsg) } finally { [System.Threading.Monitor]::Exit($State.TimerStalls) }
                $State.TimerRestarts++
                try {
                    if ($Sync.Form -and $Sync.Form.Dispatcher -and -not $Sync.Form.Dispatcher.HasShutdownStarted) {
                        $null = $Sync.Form.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Send, $StopTimer)
                        $null = $Sync.Form.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Send, $StartTimer)
                    }
                } catch { $null = $_ }
                $nextLook = $now.AddSeconds(5)
            }
            Start-Sleep -Milliseconds 500
        }
    }).AddArgument($PID).AddArgument($sync.PerfState.Remote443).AddArgument($sync.PerfState).AddArgument($sync).AddArgument($stopTimer).AddArgument($startTimer)
    $sync.PerfState.Sampler = $sampler
    $sync.PerfState.SamplerHandle = $sampler.BeginInvoke()
    $sync.Form.Add_Closed({
        try {
            $sync.PerfState.Stop = $true
            if ($sync.PerfState.Sampler -is [System.IDisposable]) {
                try { $sync.PerfState.Sampler.Stop() } catch { $null = $_ }
                $sync.PerfState.Sampler.Dispose()
                $sync.PerfState.Sampler = $null
            }
        } catch { $null = $_ }
    })
    $timer.Start()
}

'@

function Get-KaanPerfHost {
    param([string]$Name)
    if ($Name -eq 'Desktop') {
        return Join-Path ([Environment]::SystemDirectory) 'WindowsPowerShell\v1.0\powershell.exe'
    }
    $pwsh = Get-Command -Name 'pwsh.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($pwsh) { return $pwsh.Source }
    return $null
}

function Test-KaanPerfResult {
    param($Result)
    $failures = [System.Collections.Generic.List[string]]::new()
    if ($Result.DriverError) { $failures.Add("driver: $($Result.DriverError)") }
    if ([int]$Result.UIUnhandledErrors -gt 0) { $failures.Add("$($Result.UIUnhandledErrors) unhandled UI error(s)") }
    if ([int]$Result.MaxTickGapMs -gt $MaxStallMs) { $failures.Add("UI stalled $($Result.MaxTickGapMs) ms (limit $MaxStallMs)") }
    if ([int]$Result.DriverTimerRestarts -gt 0) { $failures.Add("measuring timer stalled $($Result.DriverTimerRestarts) time(s): $(@($Result.DriverTimerStalls) -join ' | ')") }
    if ([int]$Result.Https443Remotes -gt $MaxHttpsRemotes) { $failures.Add("$($Result.Https443Remotes) HTTPS remote(s) (limit $MaxHttpsRemotes)") }
    if ($Result.Scenario -eq 'InstallSearch') {
        if (-not $Result.InstallRendered) { $failures.Add('app list never finished rendering') }
        if ([int]$Result.VisibleMatches -ne [int]$Result.ExpectedMatches) { $failures.Add("search shows $($Result.VisibleMatches) apps, '$($Result.SearchText)' matches $($Result.ExpectedMatches)") }
    }
    if ($Result.Scenario -eq 'Install') {
        if (-not $Result.InstallRendered) {
            $waited = if ($null -ne $Result.RenderWaitMs) { " (waited $($Result.RenderWaitMs) ms after the switches, limit $($Result.RenderTimeoutSeconds) s)" } else { '' }
            $failures.Add("app list never finished rendering$waited")
        }
        if ([int]$Result.WhenIdleTimersWhileHidden -gt $MaxHiddenIdleTimers) { $failures.Add("$($Result.WhenIdleTimersWhileHidden) idle timers while hidden (limit $MaxHiddenIdleTimers)") }
    }
    if ($Result.Scenario -eq 'TabStress') {
        if ([string]$Result.NotReadyTabs) { $failures.Add("tabs not ready: $($Result.NotReadyTabs)") }
        if ([string]$Result.PendingActivations) { $failures.Add("pending activations: $($Result.PendingActivations)") }
    }
    return , $failures.ToArray()
}

if (-not $SkipCompile) {
    Write-Host '[Perf] output\KaanUtil.ps1 derleniyor...' -ForegroundColor Cyan
    $global:LASTEXITCODE = 0
    & (Join-Path $root 'Compile.ps1') | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Compile.ps1 basarisiz oldu ($LASTEXITCODE)." }
}
if (-not (Test-Path -LiteralPath $compiled -PathType Leaf)) { throw "output\KaanUtil.ps1 yok; -SkipCompile olmadan calistirin." }
# Install's fixed timeline takes about half a minute after the window opens; a process timeout
# shorter than that plus the render wait would kill the run before it can report
if ($Scenario -ne 'TabStress' -and $TimeoutSeconds -lt $RenderTimeoutSeconds + 90) {
    throw "-TimeoutSeconds ($TimeoutSeconds) en az -RenderTimeoutSeconds + 90 ($($RenderTimeoutSeconds + 90)) olmali."
}

$null = New-Item -ItemType Directory -Path $OutputDirectory -Force
$source = [IO.File]::ReadAllText($compiled)
$gate = 'if (!([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {'
$show = '    $sync["Form"].ShowDialog() | Out-Null'
foreach ($anchor in @($gate, $show)) {
    $count = ([regex]::Matches($source, [regex]::Escape($anchor))).Count
    if ($count -ne 1) { throw "Olcum kopyasi kurulamadi: '$($anchor.Trim())' derlenmis betikte $count kez var (1 bekleniyordu)." }
}
$harnessText = $source.Replace($gate, $driver.Replace("`r`n", "`n").Replace("`n", "`r`n") + "if (`$false) { # perf harness: elevation relaunch skipped, run with -DryRun`r`n")
$harnessText = $harnessText.Replace($show, "    if (`$env:KAAN_PERF_OUT) { Start-WinUtilPerfDriver }`r`n" + $show)
$harness = Join-Path $OutputDirectory 'KaanUtil.perf.ps1'
[IO.File]::WriteAllText($harness, $harnessText, [Text.UTF8Encoding]::new($true))

$scenarios = if ($Scenario -eq 'All') { @('Install', 'TabStress') } else { @($Scenario) }
$editions = if ($Edition -eq 'Both') { @('Desktop', 'Core') } else { @($Edition) }
$results = [System.Collections.Generic.List[object]]::new()
$savedEnv = @{}
foreach ($name in @('KAAN_PERF_OUT', 'KAAN_PERF_SCENARIO', 'KAAN_PERF_CLICKS', 'KAAN_PERF_INTERVAL', 'KAAN_PERF_RENDER_TIMEOUT', 'KAAN_PERF_SEARCH')) { $savedEnv[$name] = [Environment]::GetEnvironmentVariable($name) }

try {
    foreach ($editionName in $editions) {
        $exe = Get-KaanPerfHost -Name $editionName
        if (-not $exe -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) {
            Write-Warning "$editionName PowerShell bulunamadi; atlaniyor."
            continue
        }
        foreach ($scenarioName in $scenarios) {
            $outFile = Join-Path $OutputDirectory ("{0}-{1}.json" -f $scenarioName, $editionName)
            $logFile = Join-Path $OutputDirectory ("{0}-{1}.log" -f $scenarioName, $editionName)
            if (Test-Path -LiteralPath $outFile) { Remove-Item -LiteralPath $outFile -Force }
            $env:KAAN_PERF_OUT = $outFile
            $env:KAAN_PERF_SCENARIO = $scenarioName
            $env:KAAN_PERF_SEARCH = $SearchText
            $env:KAAN_PERF_CLICKS = [string]$Clicks
            $env:KAAN_PERF_INTERVAL = [string]$IntervalMs
            $env:KAAN_PERF_RENDER_TIMEOUT = [string]$RenderTimeoutSeconds

            Write-Host ("[Perf] {0} / {1} calisiyor..." -f $scenarioName, $editionName) -ForegroundColor Cyan
            $arguments = @('-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $harness), '-DryRun')
            $process = $null
            $timedOut = $false
            try {
                $process = Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory $root -NoNewWindow -PassThru `
                    -RedirectStandardOutput $logFile -RedirectStandardError "$logFile.err"
                $timedOut = -not $process.WaitForExit($TimeoutSeconds * 1000)
                if ($timedOut) { Stop-Process -Id $process.Id -Force -ErrorAction SilentlyContinue }
            } finally {
                if ($process -is [System.IDisposable]) { $process.Dispose() }
            }

            $result = if (Test-Path -LiteralPath $outFile) {
                Get-Content -LiteralPath $outFile -Raw | ConvertFrom-Json
            } else {
                [pscustomobject]@{ Scenario = $scenarioName; DriverError = $(if ($timedOut) { "no result within $TimeoutSeconds s" } else { "window closed without a result, see $logFile" }) }
            }
            $failures = Test-KaanPerfResult -Result $result
            $result | Add-Member -NotePropertyName Edition -NotePropertyValue $editionName -Force
            $result | Add-Member -NotePropertyName Passed -NotePropertyValue ($failures.Count -eq 0) -Force
            $result | Add-Member -NotePropertyName Failures -NotePropertyValue $failures -Force
            $results.Add($result)

            $color = if ($result.Passed) { 'Green' } else { 'Red' }
            $renderNote = if ($scenarioName -eq 'Install' -and $null -ne $result.RenderWaitMs) { "  renderWait=$($result.RenderWaitMs) ms" } else { '' }
            if ($scenarioName -eq 'InstallSearch' -and $null -ne $result.SearchCalls) {
                $renderNote += "  search={0}x {1} ms (max {2})  matches={3}/{4}" -f $result.SearchCalls, $result.SearchTotalMs, $result.SearchMaxMs, $result.VisibleMatches, $result.ExpectedMatches
            }
            if ($null -ne $result.DeltaWorkingSetMB) {
                $renderNote += "  ws={0}->{1} MB ({2})  heap={3} MB  gc={4}/{5}/{6}" -f $result.BaselineWorkingSetMB, $result.FinalWorkingSetMB, ('{0:+0.#;-0.#;0}' -f [double]$result.DeltaWorkingSetMB), $result.FinalMemoryMB, $result.Gen0CollectionCount, $result.Gen1CollectionCount, $result.Gen2CollectionCount
            }
            Write-Host ("[Perf] {0} / {1}: {2}  maxStall={3} ms  https={4}{5}" -f $scenarioName, $editionName, $(if ($result.Passed) { 'GECTI' } else { 'KALDI' }), $result.MaxTickGapMs, $result.Https443Remotes, $renderNote) -ForegroundColor $color
            foreach ($failure in $failures) { Write-Host "         - $failure" -ForegroundColor Red }
        }
    }
} finally {
    foreach ($name in $savedEnv.Keys) { [Environment]::SetEnvironmentVariable($name, $savedEnv[$name]) }
}

$results
if (@($results | Where-Object { -not $_.Passed }).Count -or $results.Count -eq 0) { exit 1 }
exit 0
