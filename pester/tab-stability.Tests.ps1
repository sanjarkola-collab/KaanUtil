#===========================================================================
# Tests - tab switching while tabs are still being built
#===========================================================================
# A tab built in slices (the warmup, a Crysis tab) pumps the dispatcher between slices, so a
# click runs inside the build. Before the build states, a click on the tab being built found it
# "initialized" and filtered, counted and refreshed its half-made panels, and the warmup started
# with the first frame and held the thread while the user first clicked around. The renderer is
# replaced by a fake whose "slices" run the clicks queued for them, as PushFrame would.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Measure-WinUtilStep.ps1")
    . (Join-Path $script:repoRoot "functions\private\Start-WinUtilBackgroundQueue.ps1")
    . (Join-Path $script:repoRoot "functions\private\Start-WinUtilTabWarmup.ps1")
    . (Join-Path $script:repoRoot "functions\private\Initialize-WinUtilTabContent.ps1")
    . (Join-Path $script:repoRoot "functions\public\Invoke-WPFTab.ps1")
    . (Join-Path $script:repoRoot "functions\private\Register-WinUtilDispatcherCrashShield.ps1")

    function Test-WinUtilUIAlive { $false }
    function Write-WinUtilLog { param($Message, $Level, $Component, [switch]$Detail) $null = $Message, $Level, $Component, $Detail }
    function Write-WinUtilErrorRecord { param($ErrorRecord, $Component, $Context, [switch]$DetailOnly) $null = $ErrorRecord, $Component, $Context, $DetailOnly }
    function Initialize-WPFUI { param($targetGridName) $null = $targetGridName }
    function Initialize-WinUtilInstallTabControls { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param() }
    function Reset-WPFCheckBoxes { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([bool]$doToggles) $null = $doToggles }
    function Invoke-WPFUIElements { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param($configVariable, [string]$targetGridName, [int]$columncount, [switch]$Yield, [switch]$SortByOrder) $null = $configVariable, $targetGridName, $columncount, $Yield, $SortByOrder }
    function Find-TweaksByNameOrDescription { param([string]$SearchString) $null = $SearchString }
    function Find-AppsByNameOrDescription { param([string]$SearchString, $Categories) $null = $SearchString, $Categories }
    function Update-KaanCrysisStatusBadges { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([string]$TabName) $null = $TabName }
    function Update-KaanDriverStatusPanel { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] param([switch]$Force) $null = $Force }
    function Update-KaanNetworkCardBadges { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([switch]$Synchronous) $null = $Synchronous }
    function Update-KaanAtlasStatusBadges { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')] [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param([switch]$Synchronous) $null = $Synchronous }
    function Get-WinUtilVariables { [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')] param($Type) $null = $Type; $script:tabNames | ForEach-Object { "WPFTab$($script:tabNames.IndexOf($_) + 1)BT" } }

    $script:tabNames = [System.Collections.Generic.List[string]]@('Install', 'Tweaks', 'Config', 'Updates', 'Win11ISO', 'AppX', 'KaanConfig', 'KaanTweaks')
    $script:gridOf = @{
        tweakspanel = 'Tweaks'; featurespanel = 'Config'; appxpanel = 'AppX'
        kaanconfigpanel = 'KaanConfig'; kaantweakspanel = 'KaanTweaks'
        crysisconfigpanel = 'KaanConfig'; crysistweakspanel = 'KaanTweaks'
    }

    function New-TabTestSync {
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param()
        $s = [hashtable]::Synchronized(@{
            configs = @{ tweaks = 1; feature = 1; appx = 1; crysisconfig = 1; crysistweaks = 1 }
            SearchBar = [pscustomobject]@{ Text = 'dns'; Visibility = 'Visible'; Parent = $null }
            SearchBarClearButton = [pscustomobject]@{ Visibility = 'Collapsed' }
            WPFTabNav = [pscustomobject]@{ Items = @($script:tabNames | ForEach-Object { [pscustomobject]@{ Header = $_; IsSelected = $false } }) }
        })
        for ($i = 1; $i -le $script:tabNames.Count; $i++) {
            $s["WPFTab${i}BT"] = [pscustomobject]@{ IsChecked = $false }
        }
        $s
    }

    # Records what ran against which tab and in what build state
    function Add-TabEvent {
        param([string]$Kind, [string]$Tab)
        $state = if ($null -ne $sync.TabBuildState) { $sync.TabBuildState[$Tab] } else { $null }
        $script:events.Add([pscustomobject]@{ Seq = $script:events.Count; Kind = $Kind; Tab = $Tab; State = $state })
    }

    function Invoke-TabClick {
        param([string]$Tab)
        $script:events.Add([pscustomobject]@{ Seq = $script:events.Count; Kind = 'click'; Tab = $Tab; State = $null })
        Invoke-WPFTab ("WPFTab{0}BT" -f ($script:tabNames.IndexOf($Tab) + 1))
    }
}

Describe "Tab build states" {
    BeforeEach {
        $script:sync = New-TabTestSync
        $script:events = [System.Collections.Generic.List[object]]::new()
        $script:sliceInput = [System.Collections.Generic.Queue[string]]::new()
        Mock Invoke-WPFUIElements {
            $tab = $script:gridOf[$targetGridName]
            Add-TabEvent -Kind 'build' -Tab $tab
            if ($Yield) {
                # Each slice lets the input queued for it run, as Dispatcher.PushFrame does
                for ($slice = 0; $slice -lt 3 -and $script:sliceInput.Count -gt 0; $slice++) {
                    Invoke-TabClick -Tab $script:sliceInput.Dequeue()
                }
            }
        }
        Mock Find-TweaksByNameOrDescription { Add-TabEvent -Kind 'filter' -Tab $sync.currentTab }
        Mock Find-AppsByNameOrDescription { Add-TabEvent -Kind 'filter' -Tab $sync.currentTab }
        Mock Update-KaanCrysisStatusBadges { Add-TabEvent -Kind 'badges' -Tab $TabName }
        Mock Update-KaanDriverStatusPanel { Add-TabEvent -Kind 'panel' -Tab 'Config' }
        Mock Update-KaanNetworkCardBadges { Add-TabEvent -Kind 'panel' -Tab 'KaanConfig' }
        Mock Update-KaanAtlasStatusBadges { Add-TabEvent -Kind 'panel' -Tab 'KaanTweaks' }
    }

    It "is Building during the build and Ready only once it is complete" {
        Mock Reset-WPFCheckBoxes { $script:stateAtReset = $sync.TabBuildState['Tweaks'] }

        Initialize-WinUtilTabContent -TabName 'Tweaks' -Yield

        $script:events[0].State | Should -Be 'Building'
        $script:stateAtReset | Should -Be 'Building'
        $script:sync.TabBuildState['Tweaks'] | Should -Be 'Ready'
    }

    It "returns a failed build to not started, so the next click builds it again" {
        Mock Invoke-WPFUIElements { throw 'boom' }

        { Initialize-WinUtilTabContent -TabName 'Tweaks' } | Should -Throw 'boom'

        $script:sync.InitializedTabs['Tweaks'] | Should -BeFalse
        $script:sync.TabBuildState.ContainsKey('Tweaks') | Should -BeFalse
    }

    It "does not filter a tab clicked while the warmup is building it, and filters it once built" {
        $script:sync.currentTab = 'Install'
        $script:sync.InitializedTabs = @{ Install = $true }
        $script:sliceInput.Enqueue('Tweaks')

        Start-WinUtilTabWarmup

        $filters = @($script:events | Where-Object { $_.Kind -eq 'filter' -and $_.Tab -eq 'Tweaks' })
        $filters.Count | Should -Be 1
        $filters[0].State | Should -Be 'Ready'
        $script:sync.TabActivationPending.Count | Should -Be 0
    }

    It "reads no driver or security panel on a KaanConfig tab that is still being built" {
        $script:sync.currentTab = 'Install'
        $script:sync.InitializedTabs = @{ Install = $true }
        # The warmup reaches KaanConfig fourth; the click lands in its first slice
        Mock Invoke-WPFUIElements {
            $tab = $script:gridOf[$targetGridName]
            Add-TabEvent -Kind 'build' -Tab $tab
            if ($Yield -and $tab -eq 'KaanConfig') { Invoke-TabClick -Tab 'KaanConfig' }
        }

        Start-WinUtilTabWarmup

        $panelReads = @($script:events | Where-Object { $_.Kind -in 'panel', 'badges' })
        $panelReads.Count | Should -BeGreaterThan 0
        @($panelReads | Where-Object { $_.State -ne 'Ready' }).Count | Should -Be 0
    }

    It "activates an advanced tab once when it is clicked again while its own click builds it" {
        $script:sync.currentTab = 'Install'
        $script:sync.InitializedTabs = @{ Install = $true }
        $script:sliceInput.Enqueue('KaanTweaks')

        Invoke-TabClick -Tab 'KaanTweaks'

        @($script:events | Where-Object { $_.Kind -eq 'build' }).Count | Should -Be 1
        $script:sync.TabBuildState['KaanTweaks'] | Should -Be 'Ready'
        $script:sync.TabActivationPending.Count | Should -Be 0
    }

    It "drops the request of a tab clicked again during its build once the user has moved on" {
        $script:sync.currentTab = 'Install'
        $script:sync.InitializedTabs = @{ Install = $true; Config = $true }
        $script:sync.TabBuildState = @{ Install = 'Ready'; Config = 'Ready' }
        $script:sliceInput.Enqueue('KaanConfig')
        $script:sliceInput.Enqueue('Config')

        Invoke-TabClick -Tab 'KaanConfig'

        $script:sync.currentTab | Should -Be 'Config'
        $script:sync.TabActivationPending.Count | Should -Be 0
        # The user is on Config: CrysisConfig's panels are not read for a tab no longer shown
        @($script:events | Where-Object { $_.Kind -eq 'panel' -and $_.Tab -eq 'KaanConfig' }).Count | Should -Be 0
    }

    It "builds a tab clicked before the warmup in slices, so input is answered during the build" {
        $script:sync.currentTab = 'Install'
        $script:sync.InitializedTabs = @{ Install = $true }

        Invoke-TabClick -Tab 'Tweaks'

        Should -Invoke Invoke-WPFUIElements -Times 1 -Exactly -ParameterFilter { $targetGridName -eq 'tweakspanel' -and $Yield }
    }

    It "survives 300 rapid tab switches during startup without touching a half-built tab" {
        $random = [System.Random]::new(26101516)
        $script:sync.currentTab = 'Install'
        $script:sync.InitializedTabs = @{ Install = $true }
        $script:sync.TabBuildState = @{ Install = 'Ready' }
        for ($i = 0; $i -lt 200; $i++) {
            $script:sliceInput.Enqueue($script:tabNames[$random.Next($script:tabNames.Count)])
        }

        # Clicks before the warmup starts, clicks inside the warmup's slices, clicks after it
        for ($i = 0; $i -lt 50; $i++) {
            Invoke-TabClick -Tab $script:tabNames[$random.Next($script:tabNames.Count)]
        }
        { Start-WinUtilTabWarmup } | Should -Not -Throw
        while ($script:sliceInput.Count -gt 0) {
            Invoke-TabClick -Tab $script:sliceInput.Dequeue()
        }
        for ($i = 0; $i -lt 50; $i++) {
            Invoke-TabClick -Tab $script:tabNames[$random.Next($script:tabNames.Count)]
        }

        # Nothing read a tab while it was being built
        @($script:events | Where-Object { $_.Kind -in 'filter', 'badges', 'panel' -and $_.State -eq 'Building' }).Count | Should -Be 0
        # Each tab was built exactly once and ended Ready
        foreach ($tab in $script:gridOf.Values) {
            @($script:events | Where-Object { $_.Kind -eq 'build' -and $_.Tab -eq $tab }).Count | Should -Be 1 -Because $tab
            $script:sync.TabBuildState[$tab] | Should -Be 'Ready' -Because $tab
        }
        # No activation is left waiting, and the tab shown last was activated after its last click
        $script:sync.TabActivationPending.Count | Should -Be 0
        $finalTab = $script:sync.currentTab
        $lastClick = @($script:events | Where-Object { $_.Kind -eq 'click' -and $_.Tab -eq $finalTab })[-1].Seq
        if ($finalTab -in 'Install', 'Tweaks', 'AppX') {
            @($script:events | Where-Object { $_.Kind -eq 'filter' -and $_.Tab -eq $finalTab -and $_.Seq -gt $lastClick }).Count | Should -BeGreaterThan 0
        }
    }

    It "keeps the search bar step safe without a search bar parent or clear button" {
        $script:sync.currentTab = 'Install'
        $script:sync.InitializedTabs = @{ Install = $true; Config = $true; Updates = $true }
        $script:sync.TabBuildState = @{ Install = 'Ready'; Config = 'Ready'; Updates = 'Ready' }
        $script:sync.SearchBarClearButton = $null

        { Invoke-TabClick -Tab 'Config' } | Should -Not -Throw
        $script:sync.SearchBar.Visibility | Should -Be 'Visible'

        { Invoke-TabClick -Tab 'Updates' } | Should -Not -Throw
        $script:sync.SearchBar.Visibility | Should -Be 'Collapsed'

        $script:sync.SearchBar = $null
        { Invoke-TabClick -Tab 'Tweaks' } | Should -Not -Throw
    }
}

Describe "Startup warmup timing" {
    It "waits while a tab the user clicked is still being built, but not on its own build" {
        $script:sync = New-TabTestSync
        $script:sync.InitializedTabs = @{ Install = $true }
        Mock Start-WinUtilBackgroundQueue { $script:deferWhile = $DeferWhile }

        Start-WinUtilTabWarmup

        $script:deferWhile | Should -Not -BeNullOrEmpty
        $script:sync.TabBuildState = @{ Install = 'Ready'; Tweaks = 'Ready' }
        (& $script:deferWhile) | Should -BeFalse
        $script:sync.TabBuildState['CrysisTweaks'] = 'Building'
        (& $script:deferWhile) | Should -BeTrue
    }

    It "runs the rest of startup when the start tab fails to build" {
        $ui = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1") -Raw -Encoding UTF8
        $ui | Should -Match 'try \{ Invoke-WPFTab "WPFTab1BT" -Yield \} catch \{ Write-WinUtilErrorRecord'
        $ui | Should -Match 'try \{ Invoke-WPFTab "WPFTab2BT" -Yield \} catch \{ Write-WinUtilErrorRecord'
    }

    It "starts the warmup 1.5 s after the first frame instead of with it" {
        $ui = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1") -Raw -Encoding UTF8
        $ui | Should -Match 'Invoke-WinUtilWhenIdle -DelayMilliseconds 1500 -Callback \{ Start-WinUtilTabWarmup \}'
        $ui | Should -Not -Match 'BeginInvoke\([^\r\n]*Start-WinUtilTabWarmup'
    }

    It "holds typed searches back while the shown tab is being built" {
        $ui = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1") -Raw -Encoding UTF8
        $ui | Should -Match '(?s)\$searchBarTimer\.add_Tick\(\{\s*\$searchBarTimer\.Stop\(\).{0,300}Test-WinUtilTabBuilding -TabName \$sync\.currentTab'
    }
}

Describe "Dispatcher crash shield" {
    BeforeAll {
        Add-Type -AssemblyName WindowsBase
    }

    BeforeEach {
        $script:sync = [hashtable]::Synchronized(@{})
        Mock Write-WinUtilErrorRecord { }
    }

    It "logs an exception no handler caught and marks it handled" {
        $failure = [pscustomobject]@{ Exception = [System.InvalidOperationException]::new('Collection was modified'); Handled = $false }

        Invoke-WinUtilDispatcherCrashShield -Failure $failure

        $failure.Handled | Should -BeTrue
        $script:sync.UIUnhandledErrors | Should -Be 1
        Should -Invoke Write-WinUtilErrorRecord -Times 1 -Exactly -ParameterFilter { $Component -eq 'UI' -and $ErrorRecord.Exception.Message -eq 'Collection was modified' }
    }

    It "logs the message of a PowerShell error thrown by a handler" {
        try { throw 'handler failed' } catch { $thrown = $_ }
        $failure = [pscustomobject]@{ Exception = $thrown.Exception; Handled = $false }

        Invoke-WinUtilDispatcherCrashShield -Failure $failure

        $failure.Handled | Should -BeTrue
        Should -Invoke Write-WinUtilErrorRecord -Times 1 -Exactly -ParameterFilter { $ErrorRecord.Exception.Message -eq 'handler failed' }
    }

    It "still marks the exception handled when the log itself fails" {
        Mock Write-WinUtilErrorRecord { throw 'log locked' }
        Mock Write-Host { }
        $failure = [pscustomobject]@{ Exception = [System.Exception]::new('x'); Handled = $false }

        { Invoke-WinUtilDispatcherCrashShield -Failure $failure } | Should -Not -Throw
        $failure.Handled | Should -BeTrue
    }

    It "stops logging after 50 failures but keeps handling them" {
        $script:sync.UIUnhandledErrors = 50
        $failure = [pscustomobject]@{ Exception = [System.Exception]::new('again'); Handled = $false }

        Invoke-WinUtilDispatcherCrashShield -Failure $failure

        $failure.Handled | Should -BeTrue
        Should -Invoke Write-WinUtilErrorRecord -Times 0 -Exactly
    }

    It "keeps a real dispatcher running after a handler throws" {
        $dispatcher = [System.Windows.Threading.Dispatcher]::CurrentDispatcher
        $handler = [System.Windows.Threading.DispatcherUnhandledExceptionEventHandler]{
            param($eventSender, $failure)
            $null = $eventSender
            Invoke-WinUtilDispatcherCrashShield -Failure $failure
        }
        $dispatcher.add_UnhandledException($handler)
        try {
            $frame = [System.Windows.Threading.DispatcherFrame]::new()
            $null = $dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Normal, [action]{ throw [System.InvalidOperationException]::new('handler failed') })
            $null = $dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background,
                [System.Windows.Threading.DispatcherOperationCallback]{ param($f) $f.Continue = $false; $null }, $frame)

            { [System.Windows.Threading.Dispatcher]::PushFrame($frame) } | Should -Not -Throw
            $script:sync.UIUnhandledErrors | Should -Be 1
            Should -Invoke Write-WinUtilErrorRecord -Times 1 -Exactly -ParameterFilter { $ErrorRecord.Exception.Message -like '*handler failed*' }
        } finally {
            $dispatcher.remove_UnhandledException($handler)
        }
    }

    It "is registered on the window's dispatcher before any handler can run" {
        $ui = Get-Content -LiteralPath (Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1") -Raw -Encoding UTF8
        $ui | Should -Match 'Register-WinUtilDispatcherCrashShield -Dispatcher \$sync\.Form\.Dispatcher'
        $ui.IndexOf('Register-WinUtilDispatcherCrashShield') | Should -BeLessThan $ui.IndexOf('Add_Loaded')
    }
}

Describe "Sidebar state on the AppX sub-page" {
    # AppX has no sidebar button of its own: it is opened from Optimizasyon ("Magaza Uygulamalarini
    # Kaldir") and left with "Optimizasyona Geri Don". Selecting it unchecked every nav button.
    BeforeEach {
        $script:sync = New-TabTestSync
        $script:sync.Remove('WPFTab6BT')
        $script:events = [System.Collections.Generic.List[object]]::new()
        Mock Get-WinUtilVariables { 1..5 | ForEach-Object { "WPFTab${_}BT" } }
        Mock Invoke-WPFUIElements { }
    }

    It "keeps Bakım & Araçlar (WPFTab3BT) lit while AppX is shown" {
        Invoke-TabClick -Tab 'Config'
        Invoke-TabClick -Tab 'AppX'

        $script:sync.currentTab | Should -Be 'AppX'
        $script:sync.WPFTabNav.Items[5].IsSelected | Should -BeTrue
        $script:sync.WPFTab3BT.IsChecked | Should -BeTrue
        @(1, 2, 4, 5 | Where-Object { $script:sync["WPFTab${_}BT"].IsChecked }) | Should -BeNullOrEmpty
    }

    It "moves the light on when another tab is chosen from AppX" {
        Invoke-TabClick -Tab 'AppX'
        Invoke-TabClick -Tab 'Install'

        $script:sync.WPFTab1BT.IsChecked | Should -BeTrue
        $script:sync.WPFTab3BT.IsChecked | Should -BeFalse
    }

    It "is reached from the Tweaks tab button that the XAML really has" {
        $xaml = Get-Content -LiteralPath (Join-Path $script:repoRoot "xaml\inputXML.xaml") -Raw -Encoding UTF8
        $xaml | Should -Not -Match 'Name="WPFTab6BT"'
        $xaml | Should -Match 'Name="WPFTab2BT"'
    }
}
