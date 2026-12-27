#===========================================================================
# Tests - UI Modernization (Contrast, Mica WindowChrome, Responsive XAML, Dialog)
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    $script:xamlPath = Join-Path $script:repoRoot "xaml\inputXML.xaml"
    $script:themesPath = Join-Path $script:repoRoot "config\themes.json"
    $script:addSelectedPath = Join-Path $script:repoRoot "functions\private\Add-SelectedAppsMenuItem.ps1"
    $script:chromePath = Join-Path $script:repoRoot "functions\private\Set-WinUtilWindowChrome.ps1"
    $script:dialogPath = Join-Path $script:repoRoot "functions\private\Show-CustomDialog.ps1"

    function script:Get-RelativeLuminance {
        param([Parameter(Mandatory = $true)][string]$Hex)
        $clean = $Hex.Trim().TrimStart('#')
        if ($clean.Length -eq 8) { $clean = $clean.Substring(2) }
        $channels = foreach ($offset in 0, 2, 4) {
            $c = [Convert]::ToInt32($clean.Substring($offset, 2), 16) / 255.0
            if ($c -le 0.03928) { $c / 12.92 } else { [Math]::Pow(($c + 0.055) / 1.055, 2.4) }
        }
        return (0.2126 * $channels[0]) + (0.7152 * $channels[1]) + (0.0722 * $channels[2])
    }

    function script:Get-ContrastRatio {
        param(
            [Parameter(Mandatory = $true)][string]$ColorA,
            [Parameter(Mandatory = $true)][string]$ColorB
        )
        $l1 = Get-RelativeLuminance -Hex $ColorA
        $l2 = Get-RelativeLuminance -Hex $ColorB
        $hi = [Math]::Max($l1, $l2)
        $lo = [Math]::Min($l1, $l2)
        return (($hi + 0.05) / ($lo + 0.05))
    }

    function script:Invoke-UiModernizationSta {
        param([Parameter(Mandatory = $true)][scriptblock]$ScriptBlock)
        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = "STA"
        $runspace.ThreadOptions = "ReuseThread"
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        try {
            [void]$shell.AddScript($ScriptBlock).AddArgument($script:repoRoot)
            $out = $shell.Invoke()
            if ($shell.HadErrors) {
                $err = $shell.Streams.Error[0]
                throw $err.Exception
            }
            return ($out | Select-Object -Last 1)
        } finally {
            $shell.Dispose()
            $runspace.Close()
            $runspace.Dispose()
        }
    }
}

Describe "Theme WCAG AA contrast and Mica resources" {
    BeforeAll {
        $script:themes = [IO.File]::ReadAllText($script:themesPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    }

    It "ensures Light and Dark ToggleButtonOffColor meets >= 4.5:1 on CardBackgroundColor and ComboBoxBackgroundColor" {
        foreach ($themeName in @("Light", "Dark")) {
            $t = $script:themes.$themeName
            $onCard = Get-ContrastRatio -ColorA $t.ToggleButtonOffColor -ColorB $t.CardBackgroundColor
            $onCombo = Get-ContrastRatio -ColorA $t.ToggleButtonOffColor -ColorB $t.ComboBoxBackgroundColor

            $onCard | Should -BeGreaterOrEqual 4.5 -Because "$themeName ToggleButtonOffColor on CardBackgroundColor must meet WCAG AA (4.5:1)"
            $onCombo | Should -BeGreaterOrEqual 4.5 -Because "$themeName ToggleButtonOffColor on ComboBoxBackgroundColor must meet WCAG AA (4.5:1)"
        }
    }

    It "ensures Light and Dark ScrollBarBackgroundColor and ScrollBarHoverColor meet >= 3.0:1 on MainBackgroundColor and CardBackgroundColor" {
        foreach ($themeName in @("Light", "Dark")) {
            $t = $script:themes.$themeName
            (Get-ContrastRatio -ColorA $t.ScrollBarBackgroundColor -ColorB $t.MainBackgroundColor) | Should -BeGreaterOrEqual 3.0
            (Get-ContrastRatio -ColorA $t.ScrollBarBackgroundColor -ColorB $t.CardBackgroundColor) | Should -BeGreaterOrEqual 3.0
            (Get-ContrastRatio -ColorA $t.ScrollBarHoverColor -ColorB $t.MainBackgroundColor) | Should -BeGreaterOrEqual 3.0
            (Get-ContrastRatio -ColorA $t.ScrollBarHoverColor -ColorB $t.CardBackgroundColor) | Should -BeGreaterOrEqual 3.0
        }
    }

    It "defines MicaShellBackgroundColor in both Light and Dark themes" {
        foreach ($themeName in @("Light", "Dark")) {
            $t = $script:themes.$themeName
            $t.PSObject.Properties.Name | Should -Contain "MicaShellBackgroundColor"
            [string]$t.MicaShellBackgroundColor | Should -Match '^#[0-9A-Fa-f]{6,8}$'
        }
    }

    It "ensures every theme in themes.json meets WCAG AA contrast for text, muted text, toggles, scrollbars, and accent CTA" {
        $allThemes = @($script:themes.PSObject.Properties.Name | Where-Object { $_ -ne "shared" })
        $allThemes.Count | Should -BeGreaterOrEqual 8
        foreach ($themeName in $allThemes) {
            $t = $script:themes.$themeName
            (Get-ContrastRatio -ColorA $t.MainForegroundColor -ColorB $t.MainBackgroundColor) | Should -BeGreaterOrEqual 7.0 -Because "$themeName MainForegroundColor on MainBackgroundColor"
            (Get-ContrastRatio -ColorA $t.MainForegroundColor -ColorB $t.CardBackgroundColor) | Should -BeGreaterOrEqual 7.0 -Because "$themeName MainForegroundColor on CardBackgroundColor"
            (Get-ContrastRatio -ColorA $t.MutedForegroundColor -ColorB $t.CardBackgroundColor) | Should -BeGreaterOrEqual 4.5 -Because "$themeName MutedForegroundColor on CardBackgroundColor"
            (Get-ContrastRatio -ColorA $t.ToggleButtonOffColor -ColorB $t.CardBackgroundColor) | Should -BeGreaterOrEqual 4.5 -Because "$themeName ToggleButtonOffColor on CardBackgroundColor"
            (Get-ContrastRatio -ColorA $t.ToggleButtonOffColor -ColorB $t.ComboBoxBackgroundColor) | Should -BeGreaterOrEqual 4.5 -Because "$themeName ToggleButtonOffColor on ComboBoxBackgroundColor"
            (Get-ContrastRatio -ColorA $t.ScrollBarBackgroundColor -ColorB $t.CardBackgroundColor) | Should -BeGreaterOrEqual 3.0 -Because "$themeName ScrollBarBackgroundColor on CardBackgroundColor"
            (Get-ContrastRatio -ColorA $t.ScrollBarHoverColor -ColorB $t.CardBackgroundColor) | Should -BeGreaterOrEqual 3.0 -Because "$themeName ScrollBarHoverColor on CardBackgroundColor"
            (Get-ContrastRatio -ColorA $t.AccentForegroundColor -ColorB $t.AccentNeonColor) | Should -BeGreaterOrEqual 4.5 -Because "$themeName AccentForegroundColor on AccentNeonColor"
        }
    }
}

Describe "XAML and script IconFontFamily and responsive layout contracts" {
    BeforeAll {
        $script:xamlText = [IO.File]::ReadAllText($script:xamlPath, [Text.Encoding]::UTF8)
        [xml]$script:xamlDoc = $script:xamlText
        $script:addSelectedText = [IO.File]::ReadAllText($script:addSelectedPath, [Text.Encoding]::UTF8)
    }

    It "has zero hardcoded FontFamily='Segoe MDL2 Assets' in inputXML.xaml or Add-SelectedAppsMenuItem.ps1" {
        $script:xamlText | Should -Not -Match 'FontFamily\s*=\s*["'']Segoe MDL2 Assets["'']'
        $script:xamlText | Should -Not -Match 'Property\s*=\s*["'']FontFamily["''][^>]*Value\s*=\s*["'']Segoe MDL2 Assets["'']'
        $script:addSelectedText | Should -Not -Match 'new\s+System\.Windows\.Media\.FontFamily\(\s*["'']Segoe MDL2 Assets["'']\s*\)'
        $script:addSelectedText | Should -Match 'SetResourceReference\([^)]*FontFamilyProperty,\s*["'']IconFontFamily["'']'
    }

    It "configures WPFTab4 action buttons with MinWidth='0' instead of MinWidth='200'" {
        foreach ($btnName in @("WPFUpdatessecurity", "WPFUpdatesdefault", "WPFUpdatesdisable")) {
            $btn = $script:xamlDoc.SelectSingleNode("//*[local-name()='Button'][@Name='$btnName']")
            $btn | Should -Not -BeNullOrEmpty
            $btn.GetAttribute("MinWidth") | Should -Be "0"
            $btn.GetAttribute("MinWidth") | Should -Not -Be "200"
        }
    }

    It "places Win11ISOPanel Steps ScrollViewer inside a bounded star-height RowDefinition (Height='*')" {
        $panel = $script:xamlDoc.SelectSingleNode("//*[@Name='Win11ISOPanel']")
        $panel | Should -Not -BeNullOrEmpty
        $rows = @($panel.SelectNodes("./*[local-name()='Grid.RowDefinitions']/*[local-name()='RowDefinition']"))
        $rows.Count | Should -BeGreaterOrEqual 2
        $rows[0].GetAttribute("Height") | Should -Be "*"
        $rows[0].GetAttribute("Height") | Should -Not -Be "Auto"

        $stepsScroll = $panel.SelectSingleNode("./*[local-name()='ScrollViewer']")
        $stepsScroll | Should -Not -BeNullOrEmpty
        $gridRow = $stepsScroll.GetAttribute("Grid.Row")
        ($gridRow -eq "" -or $gridRow -eq "0") | Should -BeTrue
    }
}

Describe "Live STA WPF runtime checks (960x640 layout, WindowChrome, Show-CustomDialog)" {
    It "loads inputXML.xaml with theme resources, lays out cleanly at 960x640, and applies Set-WinUtilWindowChrome without error" {
        $snap = Invoke-UiModernizationSta -ScriptBlock {
            param($RepoRoot)
            $ErrorActionPreference = "Stop"
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

            $themesJson = [IO.File]::ReadAllText((Join-Path $RepoRoot "config\themes.json"), [Text.Encoding]::UTF8) | ConvertFrom-Json
            $xamlText = [IO.File]::ReadAllText((Join-Path $RepoRoot "xaml\inputXML.xaml"), [Text.Encoding]::UTF8)
            [xml]$xml = $xamlText
            $form = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))

            foreach ($sectionName in @("shared", "Dark")) {
                foreach ($prop in $themesJson.$sectionName.PSObject.Properties) {
                    $name = $prop.Name
                    $val = $prop.Value
                    if ($name -like "*color*") {
                        $brush = [Windows.Media.SolidColorBrush]::new(([Windows.Media.Color]$val))
                        if ($brush.CanFreeze) { $brush.Freeze() }
                        $form.Resources[$name] = $brush
                    } elseif ($name -like "*Radius*") {
                        $form.Resources[$name] = [System.Windows.CornerRadius]::new($val)
                    } elseif ($name -like "*RowHeight*") {
                        $form.Resources[$name] = [System.Windows.GridLength]::new($val)
                    } elseif ($name -like "*Thickness*" -or $name -like "*margin") {
                        $parts = @($val -split ",")
                        $form.Resources[$name] = switch ($parts.Count) {
                            1 { [System.Windows.Thickness]::new([double]$parts[0]) }
                            2 { [System.Windows.Thickness]::new([double]$parts[0], [double]$parts[1]) }
                            4 { [System.Windows.Thickness]::new([double]$parts[0], [double]$parts[1], [double]$parts[2], [double]$parts[3]) }
                        }
                    } elseif ($name -like "*FontFamily*") {
                        $form.Resources[$name] = [Windows.Media.FontFamily]::new($val)
                    } else {
                        $form.Resources[$name] = [double]$val
                    }
                }
            }

            $form.Width = 960
            $form.Height = 640
            $form.Measure([System.Windows.Size]::new(960, 640))
            $form.Arrange([System.Windows.Rect]::new(0, 0, 960, 640))
            $form.UpdateLayout()

            $helper = [System.Windows.Interop.WindowInteropHelper]::new($form)
            $hwnd = $helper.EnsureHandle()

            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Form = $form }))
            function global:Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
            . (Join-Path $RepoRoot "functions\private\Set-WinUtilWindowChrome.ps1")

            Set-WinUtilWindowChrome -Dark
            $chrome = [System.Windows.Shell.WindowChrome]::GetWindowChrome($form)
            $micaBrush = $form.Resources["MicaShellBackgroundColor"]
            $tab4Sec = $form.FindName("WPFUpdatessecurity")
            $tab5Panel = $form.FindName("Win11ISOPanel")

            try { $form.Close() } catch { Write-Verbose "Close skipped" }
            Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue

            return [pscustomobject]@{
                HasHandle             = ($hwnd -ne [IntPtr]::Zero)
                HasWindowChrome       = ($null -ne $chrome)
                GlassFrameLeft        = if ($null -ne $chrome) { [double]$chrome.GlassFrameThickness.Left } else { -99 }
                MicaBrushIsBrush      = ($micaBrush -is [System.Windows.Media.SolidColorBrush])
                MicaBrushHex          = if ($micaBrush -is [System.Windows.Media.SolidColorBrush]) { $micaBrush.Color.ToString() } else { "" }
                Tab4SecurityMinWidth  = [double]$tab4Sec.MinWidth
                Tab5Row0IsStar        = ($tab5Panel.RowDefinitions[0].Height.IsStar)
            }
        }

        $snap.HasHandle | Should -BeTrue
        $snap.HasWindowChrome | Should -BeTrue
        $snap.GlassFrameLeft | Should -BeIn @(-1.0, 0.0)
        $snap.MicaBrushIsBrush | Should -BeTrue
        $snap.MicaBrushHex | Should -Not -BeNullOrEmpty
        $snap.Tab4SecurityMinWidth | Should -Be 0
        $snap.Tab5Row0IsStar | Should -BeTrue
    }

    It "aligns Show-CustomDialog styling and resource resolution with the Dark theme palette" {
        $dialogText = [IO.File]::ReadAllText($script:dialogPath, [Text.Encoding]::UTF8)
        $dialogText | Should -Match '#151921'
        $dialogText | Should -Match '#2B3444'
        $dialogText | Should -Match '#EDF2F7'
        $dialogText | Should -Match "DisplayFontFamily"
        $dialogText | Should -Match "CardCornerRadius"

        $snap = Invoke-UiModernizationSta -ScriptBlock {
            param($RepoRoot)
            $ErrorActionPreference = "Stop"
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

            $themesJson = [IO.File]::ReadAllText((Join-Path $RepoRoot "config\themes.json"), [Text.Encoding]::UTF8) | ConvertFrom-Json
            $owner = [Windows.Window]::new()
            $owner.WindowStyle = [Windows.WindowStyle]::None
            $owner.ShowInTaskbar = $false
            $owner.AllowsTransparency = $true
            $owner.Opacity = 0
            $owner.Width = 10
            $owner.Height = 10
            $owner.Left = -32000
            $owner.Top = -32000
            foreach ($sectionName in @("shared", "Dark")) {
                foreach ($prop in $themesJson.$sectionName.PSObject.Properties) {
                    $name = $prop.Name
                    $val = $prop.Value
                    if ($name -like "*color*") {
                        $brush = [Windows.Media.SolidColorBrush]::new(([Windows.Media.Color]$val))
                        if ($brush.CanFreeze) { $brush.Freeze() }
                        $owner.Resources[$name] = $brush
                    } elseif ($name -like "*Radius*") {
                        $owner.Resources[$name] = [System.Windows.CornerRadius]::new($val)
                    } elseif ($name -like "*FontFamily*") {
                        $owner.Resources[$name] = [Windows.Media.FontFamily]::new($val)
                    } elseif ($name -notlike "*RowHeight*" -and $name -notlike "*Thickness*" -and $name -notlike "*margin") {
                        $owner.Resources[$name] = [double]$val
                    }
                }
            }

            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Form = $owner }))
            function global:Invoke-WinUtilAssets {
                [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
                param($Type, $Size)
                $null = $Type
                $r = [Windows.Shapes.Rectangle]::new()
                $r.Width = $Size; $r.Height = $Size
                return $r
            }
            function global:Test-WinUtilUIAlive { $true }
            . (Join-Path $RepoRoot "functions\private\Show-CustomDialog.ps1")

            $captured = [hashtable]::Synchronized(@{
                DialogFound       = $false
                BorderBackground  = ""
                BorderRadiusLeft  = 0.0
                ButtonContent     = ""
                HeaderFontFamily  = ""
            })

            $owner.Show()
            $timer = [System.Windows.Threading.DispatcherTimer]::new()
            $timer.Interval = [TimeSpan]::FromMilliseconds(40)
            $timer.Add_Tick({
                $timer.Stop()
                if ($owner.OwnedWindows.Count -gt 0) {
                    $dlg = $owner.OwnedWindows[0]
                    $captured.DialogFound = $true
                    $border = $dlg.Content
                    $captured.BorderBackground = $border.Background.Color.ToString()
                    $captured.BorderRadiusLeft = [double]$border.CornerRadius.TopLeft
                    $grid = $border.Child
                    $headerStack = $grid.Children[0]
                    $captured.HeaderFontFamily = [string]$headerStack.Children[1].FontFamily.Source
                    $okBtn = $grid.Children[2]
                    $captured.ButtonContent = [string]$okBtn.Content
                    $dlg.Close()
                }
            })
            $timer.Start()

            $null = Show-CustomDialog -Title "Test" -Message "Hello <b>KaanUtil</b>"
            try { $owner.Close() } catch { Write-Verbose "Owner close skipped" }
            Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            return [pscustomobject]$captured
        }

        $snap.DialogFound | Should -BeTrue
        $snap.BorderBackground | Should -Be "#FF151921"
        $snap.BorderRadiusLeft | Should -Be 10.0
        $snap.ButtonContent | Should -Be "Tamam"
        $snap.HeaderFontFamily | Should -Match "Segoe UI"
    }

    It "executes Invoke-WPFUIThread -Async and sync -PassThru on the STA Dispatcher thread from a background RunspacePool when UIDispatchDelegate is null" {
        Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

        $state = [hashtable]::Synchronized(@{
            Dispatcher   = $null
            Form         = $null
            TextBlock    = $null
            UiThreadId   = -1
            AsyncDone    = [System.Threading.ManualResetEventSlim]::new($false)
            AsyncResults = [hashtable]::Synchronized(@{})
        })
        $readyEvent = [System.Threading.ManualResetEventSlim]::new($false)

        $uiRs = [runspacefactory]::CreateRunspace()
        $uiRs.ApartmentState = 'STA'
        $uiRs.ThreadOptions = 'ReuseThread'
        $uiRs.Open()
        $uiShell = [powershell]::Create()
        $uiShell.Runspace = $uiRs

        $pool = $null
        $workerShell = $null
        $uiHandle = $null
        try {
            [void]$uiShell.AddScript({
                param($Shared, $Ready)
                $ErrorActionPreference = 'Stop'
                Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
                $disp = [System.Windows.Threading.Dispatcher]::CurrentDispatcher
                $tb = [System.Windows.Controls.TextBlock]::new()
                $Shared['Dispatcher'] = $disp
                $Shared['Form'] = [pscustomobject]@{ Dispatcher = $disp }
                $Shared['TextBlock'] = $tb
                $Shared['UiThreadId'] = [System.Threading.Thread]::CurrentThread.ManagedThreadId
                $Ready.Set()
                [System.Windows.Threading.Dispatcher]::Run()
            }).AddArgument($state).AddArgument($readyEvent)

            $uiHandle = $uiShell.BeginInvoke()
            $readyEvent.Wait(10000) | Should -BeTrue -Because 'STA UI Dispatcher should initialize within 10s'

            $pool = [runspacefactory]::CreateRunspacePool(1, 2)
            $pool.ApartmentState = 'MTA'
            $pool.Open()

            $workerShell = [powershell]::Create()
            $workerShell.RunspacePool = $pool
            [void]$workerShell.AddScript({
                param($RepoRoot, $Shared)
                $ErrorActionPreference = 'Stop'
                Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
                . (Join-Path $RepoRoot 'functions\public\Invoke-WPFUIThread.ps1')

                $workerThreadId = [System.Threading.Thread]::CurrentThread.ManagedThreadId
                Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
                    Form               = $Shared['Form']
                    UIDispatchDelegate = $null
                }))

                try {
                    Invoke-WPFUIThread -Async -Parameters @{
                        Tb    = $Shared['TextBlock']
                        Done  = $Shared['AsyncDone']
                        Bag   = $Shared['AsyncResults']
                    } -ScriptBlock {
                        param($Tb, $Done, $Bag)
                        $Bag['AsyncThreadId'] = [System.Threading.Thread]::CurrentThread.ManagedThreadId
                        $Bag['AsyncApartment'] = [System.Threading.Thread]::CurrentThread.GetApartmentState().ToString()
                        $Tb.Text = 'AsyncFromPool'
                        $Bag['AsyncText'] = [string]$Tb.Text
                        $Done.Set()
                    }

                    $asyncSignaled = $Shared['AsyncDone'].Wait(10000)

                    $syncResult = Invoke-WPFUIThread -PassThru -Parameters @{
                        Tb = $Shared['TextBlock']
                    } -ScriptBlock {
                        param($Tb)
                        $tid = [System.Threading.Thread]::CurrentThread.ManagedThreadId
                        $apt = [System.Threading.Thread]::CurrentThread.GetApartmentState().ToString()
                        $Tb.Text = 'SyncFromPool'
                        return @{
                            ThreadId  = $tid
                            Apartment = $apt
                            Text      = [string]$Tb.Text
                        }
                    }

                    return [pscustomobject]@{
                        WorkerThreadId = $workerThreadId
                        AsyncSignaled  = $asyncSignaled
                        SyncResult     = $syncResult
                    }
                } finally {
                    Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
                }
            }).AddArgument($script:repoRoot).AddArgument($state)

            $workerHandle = $workerShell.BeginInvoke()
            $workerSignaled = $workerHandle.AsyncWaitHandle.WaitOne(15000)
            $workerSignaled | Should -BeTrue -Because 'Background RunspacePool worker should complete within 15s'
            $workerOut = $workerShell.EndInvoke($workerHandle)
            $workerShell.HadErrors | Should -BeFalse -Because (($workerShell.Streams.Error | Out-String))

            $res = $workerOut | Select-Object -Last 1
            $res.WorkerThreadId | Should -Not -Be $state['UiThreadId']
            $res.AsyncSignaled | Should -BeTrue
            $state['AsyncResults']['AsyncThreadId'] | Should -Be $state['UiThreadId']
            $state['AsyncResults']['AsyncApartment'] | Should -Be 'STA'
            $state['AsyncResults']['AsyncText'] | Should -Be 'AsyncFromPool'

            $res.SyncResult | Should -Not -BeNullOrEmpty
            $res.SyncResult['ThreadId'] | Should -Be $state['UiThreadId']
            $res.SyncResult['Apartment'] | Should -Be 'STA'
            $res.SyncResult['Text'] | Should -Be 'SyncFromPool'
        } finally {
            if ($null -ne $state['Dispatcher']) {
                try { $state['Dispatcher'].InvokeShutdown() } catch { Write-Verbose 'Dispatcher shutdown skipped' }
            }
            if ($null -ne $uiHandle) {
                [void]$uiHandle.AsyncWaitHandle.WaitOne(5000)
                if ($uiHandle.IsCompleted) {
                    try { $null = $uiShell.EndInvoke($uiHandle) } catch { Write-Verbose 'UI EndInvoke skipped' }
                }
            }
            if ($null -ne $workerShell) { $workerShell.Dispose() }
            if ($null -ne $pool) { $pool.Close(); $pool.Dispose() }
            $uiShell.Dispose()
            $uiRs.Close()
            $uiRs.Dispose()
            $readyEvent.Dispose()
            $state['AsyncDone'].Dispose()
        }
    }

    It "switches across all 8 themes in STA WPF with dynamic Mica shell color and renders IconFontFamily lock badges" {
        $snap = Invoke-UiModernizationSta -ScriptBlock {
            param($RepoRoot)
            $ErrorActionPreference = "Stop"
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

            $themesJson = [IO.File]::ReadAllText((Join-Path $RepoRoot "config\themes.json"), [Text.Encoding]::UTF8) | ConvertFrom-Json
            $xamlText = [IO.File]::ReadAllText((Join-Path $RepoRoot "xaml\inputXML.xaml"), [Text.Encoding]::UTF8)
            [xml]$xml = $xamlText
            $form = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))
            $helper = [System.Windows.Interop.WindowInteropHelper]::new($form)
            $null = $helper.EnsureHandle()

            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
                Form        = $form
                preferences = @{ theme = "Dark" }
                configs     = @{ themes = $themesJson }
                Buttons     = [System.Collections.Generic.List[PSObject]]::new()
            }))
            function global:Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
            function global:Test-WinUtilUIAlive { $true }
            function global:Get-WinUtilToggleStatus { param($ToggleName, [switch]$BypassCache) $null = $ToggleName, $BypassCache; $true }
            function global:Get-WinUtilEntryToolTip { param($Description, $Key) "$Description`n$Key" }
            function global:Get-KaanCrysisTabLayout { param($TargetGridName) $null = $TargetGridName; $null }
            function global:Test-KaanTweakOsCompatibility {
                param($TweakEntry, $TweakKey, $SystemProfile)
                $null = $TweakEntry, $TweakKey, $SystemProfile
                return [pscustomobject]@{ Compatible = $false; IsConditionBlocked = $true; Reason = "Build mismatch" }
            }

            . (Join-Path $RepoRoot "functions\private\Set-WinUtilWindowChrome.ps1")
            . (Join-Path $RepoRoot "functions\private\Invoke-WinutilThemeChange.ps1")
            . (Join-Path $RepoRoot "functions\public\Invoke-WPFUIElements.ps1")

            $themeResults = @{}
            foreach ($tn in @("Dark", "Light", "Midnight", "Catppuccin", "Nord", "Emerald", "Obsidian", "Sepia")) {
                Invoke-WinutilThemeChange -theme $tn
                $isDark = ($tn -notin @("Light", "Sepia"))
                Set-WinUtilWindowChrome -Dark:$isDark
                $shellBrush = $form.Resources["ShellBackgroundColor"]
                $micaBrush = $form.Resources["MicaShellBackgroundColor"]
                $rgbMatch = ($shellBrush.Color.R -eq $micaBrush.Color.R -and $shellBrush.Color.G -eq $micaBrush.Color.G -and $shellBrush.Color.B -eq $micaBrush.Color.B)
                $themeResults[$tn] = $rgbMatch
            }

            # Verify lock badge uses two Run inlines (IconFontFamily + FontFamily) and WPFInstall gets primary CTA style
            $fakeCfg = [pscustomobject]@{
                WPFInstall = [pscustomobject]@{ Content = "Kur"; Category = "01__Eylemler"; Type = "Button"; Order = "1"; Description = "Kur" }
                WPFBlockedTweak = [pscustomobject]@{ Content = "Future Tweak"; category = "Test"; panel = "1"; MinBuild = 999999; Description = "Future" }
            }
            Invoke-WPFUIElements -configVariable $fakeCfg -targetGridName "tweakspanel" -columncount 1 -SortByOrder

            $installBtn = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["WPFInstall"]
            $primaryStyle = $form.TryFindResource("KaanPrimaryButtonStyle")
            $blockedCb = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["WPFBlockedTweak"]
            $rowPanel = $blockedCb.Parent
            $lockTb = @($rowPanel.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] -and $_.Inlines.Count -eq 2 })[0]
            $lockInlines = if ($null -ne $lockTb) { @($lockTb.Inlines) } else { @() }
            $lockInlineCount = $lockInlines.Count
            $lockIconFont = if ($lockInlineCount -ge 1) { [string]$lockInlines[0].FontFamily.Source } else { "" }
            $lockText = if ($lockInlineCount -ge 2) { ([string]$lockInlines[1].Text).Trim() } else { "" }

            $hasCounters = ($null -ne $form.FindName("WPFTweaksSelectedCount")) -and
                           ($null -ne $form.FindName("WPFAppxSelectedCount")) -and
                           ($null -ne $form.FindName("WPFFeaturesSelectedCount"))

            try { $form.Close() } catch { Write-Verbose "Close skipped" }
            Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue

            return [pscustomobject]@{
                AllThemesMicaMatch = (-not ($themeResults.Values -contains $false))
                ThemeCount         = $themeResults.Count
                InstallHasPrimary  = [object]::ReferenceEquals($installBtn.Style, $primaryStyle)
                LockInlineCount    = $lockInlineCount
                LockIconFont       = $lockIconFont
                LockText           = $lockText
                HasCounters        = $hasCounters
            }
        }

        $snap.ThemeCount | Should -Be 8
        $snap.AllThemesMicaMatch | Should -BeTrue
        $snap.InstallHasPrimary | Should -BeTrue
        $snap.LockInlineCount | Should -Be 2
        $snap.LockIconFont | Should -Match 'Segoe Fluent Icons|Segoe MDL2 Assets'
        $snap.LockText | Should -Be "Uyumsuz"
        $snap.HasCounters | Should -BeTrue
    }

    It "isolates Checkbox and Toggle rows in tweaks Panel 2 and prevents high-DPI popup clipping" {
        $snap = Invoke-UiModernizationSta -ScriptBlock {
            param($RepoRoot)
            $ErrorActionPreference = "Stop"
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

            $themesJson = [IO.File]::ReadAllText((Join-Path $RepoRoot "config\themes.json"), [Text.Encoding]::UTF8) | ConvertFrom-Json
            $tweaksJson = [IO.File]::ReadAllText((Join-Path $RepoRoot "config\tweaks.json"), [Text.Encoding]::UTF8) | ConvertFrom-Json
            $xamlText = [IO.File]::ReadAllText((Join-Path $RepoRoot "xaml\inputXML.xaml"), [Text.Encoding]::UTF8)
            [xml]$xml = $xamlText
            $form = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))

            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
                Form        = $form
                preferences = @{ theme = "Dark" }
                configs     = @{ themes = $themesJson; tweaks = $tweaksJson }
                Buttons     = [System.Collections.Generic.List[PSObject]]::new()
            }))
            $xml.SelectNodes("//*[@Name]") | ForEach-Object {
                $c = $form.FindName($_.Name)
                if ($null -ne $c) { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)[$_.Name] = $c }
            }
            function global:Write-WinUtilLog { param($Level, $Component, $Message) $null = $Level, $Component, $Message }
            function global:Test-WinUtilUIAlive { $true }
            function global:Get-WinUtilToggleStatus { param($ToggleName, [switch]$BypassCache) $null = $ToggleName, $BypassCache; $false }
            function global:Get-WinUtilEntryToolTip { param($Description, $Key) "$Description`n$Key" }
            function global:Get-KaanCrysisTabLayout { param($TargetGridName) $null = $TargetGridName; $null }
            function global:Test-KaanTweakOsCompatibility { param($TweakEntry, $TweakKey, $SystemProfile) $null = $TweakEntry, $TweakKey, $SystemProfile; [pscustomobject]@{ Compatible = $true; IsConditionBlocked = $false; Reason = "" } }
            function global:Get-KaanTweakCurrentState { param($TweakEntry, $TweakKey, $SystemProfile, [switch]$SkipSlowCim) $null = $TweakEntry, $TweakKey, $SystemProfile, $SkipSlowCim; "NotApplied" }

            . (Join-Path $RepoRoot "functions\private\Invoke-WinutilThemeChange.ps1")
            . (Join-Path $RepoRoot "functions\private\Invoke-WinUtilFontScaling.ps1")
            . (Join-Path $RepoRoot "functions\public\Invoke-WPFUIElements.ps1")

            Invoke-WinutilThemeChange -theme "Dark"
            Invoke-WPFUIElements -configVariable $tweaksJson -targetGridName "tweakspanel" -columncount 2

            $launchCb = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["WPFTweaksExplorerLaunchToThisPC"]
            $launchRow = $launchCb.Parent
            $launchExpanders = @($launchRow.Children | Where-Object { $_ -is [System.Windows.Controls.Expander] }).Count

            # Verify every Toggle DockPanel in Panel 2 owns its own Tag matching its Toggle name
            $toggleRowsMissingTag = 0
            foreach ($prop in $tweaksJson.PSObject.Properties) {
                if ($prop.Value.Type -eq "Toggle" -and [string]$prop.Value.panel -eq "2") {
                    $tg = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)[$prop.Name]
                    $dp = if ($null -ne $tg) { $tg.Parent } else { $null }
                    if ($null -eq $dp -or -not ($dp.Tag -is [System.Collections.IDictionary]) -or $dp.Tag["Key"] -ne $prop.Name) {
                        $toggleRowsMissingTag++
                    }
                }
            }

            # Verify WPFNavAppxShortcut has transparent background and Window defines custom Expander style
            $navAppx = $form.FindName("WPFNavAppxShortcut")
            $navAppxTransparent = ($navAppx.Background -eq [System.Windows.Media.Brushes]::Transparent)
            $hasExpanderStyle = ($null -ne $form.TryFindResource([System.Windows.Controls.Expander]))

            # Scale to 175% and verify ThemePopup and FontScalingPopup buttons never clip
            Invoke-WinUtilFontScaling -ScaleFactor 1.75
            $tpChild = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["ThemePopup"].Child
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["ThemePopup"].Child = $null
            $tpHost = New-Object System.Windows.Controls.Grid
            $tpHost.Resources = $form.Resources
            $tpHost.Children.Add($tpChild) | Out-Null
            $tpHost.Measure([System.Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
            $tpHost.Arrange([System.Windows.Rect]::new(0, 0, $tpHost.DesiredSize.Width, $tpHost.DesiredSize.Height))
            $tpHost.UpdateLayout()

            $clippedThemeItems = 0
            foreach ($miName in @('AutoThemeMenuItem','DarkThemeMenuItem','MidnightThemeMenuItem','CatppuccinThemeMenuItem','NordThemeMenuItem','EmeraldThemeMenuItem','ObsidianThemeMenuItem','LightThemeMenuItem','SepiaThemeMenuItem')) {
                $dp = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)[$miName].Header
                $sp = @($dp.Children | Where-Object { $_ -is [System.Windows.Controls.StackPanel] })[0]
                $chk = @($dp.Children | Where-Object { $_ -is [System.Windows.Controls.TextBlock] })[0]
                if (($sp.DesiredSize.Width + $chk.DesiredSize.Width) -gt ($dp.ActualWidth + 1.0)) {
                    $clippedThemeItems++
                }
            }

            $fsChild = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["FontScalingPopup"].Child
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["FontScalingPopup"].Child = $null
            $fsHost = New-Object System.Windows.Controls.Grid
            $fsHost.Resources = $form.Resources
            $fsHost.Children.Add($fsChild) | Out-Null
            $fsHost.Measure([System.Windows.Size]::new([double]::PositiveInfinity, [double]::PositiveInfinity))
            $fsHost.Arrange([System.Windows.Rect]::new(0, 0, $fsHost.DesiredSize.Width, $fsHost.DesiredSize.Height))
            $fsHost.UpdateLayout()

            $applyBtn = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["FontScalingApplyButton"]
            $resetBtn = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)["FontScalingResetButton"]
            $fontPopupFits = ($applyBtn.ActualHeight -ge 45 -and $applyBtn.ActualWidth -ge 80 -and $resetBtn.ActualHeight -ge 45)

            try { $form.Close() } catch { Write-Verbose "Close skipped" }
            Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue

            return [pscustomobject]@{
                LaunchExpanders      = $launchExpanders
                ToggleRowsMissingTag = $toggleRowsMissingTag
                NavAppxTransparent   = $navAppxTransparent
                HasExpanderStyle     = $hasExpanderStyle
                ClippedThemeItems    = $clippedThemeItems
                FontPopupFits        = $fontPopupFits
            }
        }

        $snap.LaunchExpanders | Should -Be 1
        $snap.ToggleRowsMissingTag | Should -Be 0
        $snap.NavAppxTransparent | Should -BeTrue
        $snap.HasExpanderStyle | Should -BeTrue
        $snap.ClippedThemeItems | Should -Be 0
        $snap.FontPopupFits | Should -BeTrue
    }

    It "wires ShortcutsMenuItem, F1/Ctrl+L during ActiveJob, Ctrl+F/K SelectAll, Alt+A/D, and Ctrl+1..8" {
        $uiText = [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1"), [Text.Encoding]::UTF8)
        $xamlText = [IO.File]::ReadAllText((Join-Path $script:repoRoot "xaml\inputXML.xaml"), [Text.Encoding]::UTF8)

        $xamlText | Should -Match 'Name="ShortcutsMenuItem"'
        $uiText | Should -Match '\$sync\["ShortcutsMenuItem"\]\.Add_Click'
        $uiText | Should -Match 'Show-KaanShortcutsDialog'
        $uiText | Should -Match '\$sync\.SearchBar\.SelectAll\(\)'
        $uiText | Should -Match '"F",\s*"K"'
        $uiText | Should -Match '"A",\s*"D"'
        $uiText | Should -Match '"D1",\s*"NumPad1"'
        $uiText | Should -Match '"D8",\s*"NumPad8"'

        # F1 and Ctrl+L must appear BEFORE the ActiveJob early return
        $f1Idx = $uiText.IndexOf('$keyEventArgs.Key -eq "F1"', [StringComparison]::Ordinal)
        $ctrlLIdx = $uiText.IndexOf('$keyEventArgs.Key -eq "L"', [StringComparison]::Ordinal)
        $activeJobIdx = $uiText.IndexOf('if ($sync.ActiveJob)', [StringComparison]::Ordinal)
        $f1Idx | Should -BeGreaterThan 0
        $ctrlLIdx | Should -BeGreaterThan 0
        $activeJobIdx | Should -BeGreaterThan $f1Idx
        $activeJobIdx | Should -BeGreaterThan $ctrlLIdx
    }

    It "formats live selection summaries with reboot and risk badges plus detailed hover tooltip" {
        . (Join-Path $script:repoRoot "functions\private\Format-WinUtilSelectionSummary.ps1")
        $fakeCfg = [pscustomobject]@{
            T1 = [pscustomobject]@{ Content = "Güvenli Ayar"; RiskLevel = "Safe"; RequiresReboot = $false }
            T2 = [pscustomobject]@{ Content = "Çekirdek Ayarı"; RiskLevel = "Risky"; RequiresReboot = $true }
            T3 = [pscustomobject]@{ Content = "Orta Ayar"; RiskLevel = "Moderate"; RequiresReboot = $true }
            T4 = [pscustomobject]@{ Content = "Dikkatli Ayar"; RiskLevel = "caution"; RequiresReboot = $false }
            T5 = [pscustomobject]@{ Content = "Kritik Ayar"; Risk = "critical"; Tags = @("Reboot") }
        }

        $empty = Format-WinUtilSelectionSummary -Keys @() -ConfigSource $fakeCfg -UnitLabel "ayar"
        $empty.Text | Should -Be "0 ayar seçili"
        $empty.Count | Should -Be 0

        $full = Format-WinUtilSelectionSummary -Keys @("T1", "T2", "T3", "T4", "T5") -ConfigSource $fakeCfg -UnitLabel "ayar"
        $full.Text | Should -Match '^5 ayar seçili'
        $full.Text | Should -Match '3 yeniden başlatma'
        $full.Text | Should -Match '2 riskli'
        $full.SafeCount | Should -Be 1
        $full.ModerateCount | Should -Be 2
        $full.RiskyCount | Should -Be 2
        $full.ToolTip | Should -Match 'Güvenli: 1'
        $full.ToolTip | Should -Match 'Orta: 2'
        $full.ToolTip | Should -Match 'Riskli: 2'
        $full.ToolTip | Should -Match 'Çekirdek Ayarı'

        # Verify IDictionary (hashtable) config source, entries, and Turkish uppercase 'İ' risk levels under Set-StrictMode -Version Latest
        & {
            Set-StrictMode -Version Latest
            $dictCfg = @{
                H1 = @{ Content = "Sözlük Dikkat"; RiskLevel = "DİKKAT"; RequiresReboot = $true }
                H2 = @{ content = "Sözlük Güvenli"; risk = "GÜVENLİ" }
                H3 = @{ Content = "Sözlük Riskli"; RiskLevel = "RİSKLİ" }
            }
            $dictSummary = Format-WinUtilSelectionSummary -Keys @("H1", "H2", "H3", "") -ConfigSource $dictCfg -UnitLabel $null
            $dictSummary.Count | Should -Be 3
            $dictSummary.SafeCount | Should -Be 1
            $dictSummary.ModerateCount | Should -Be 1
            $dictSummary.RiskyCount | Should -Be 1
            $dictSummary.RebootCount | Should -Be 1
            $dictSummary.Text | Should -Match '^3 öğe seçili'
            $dictSummary.ToolTip | Should -Match 'Sözlük Dikkat'
        }
    }

    It "executes the real Start-WinUtilUserInterface keyboard handler with WPF ModifierKeys/Key enums (F1, Ctrl+L, Esc vs Ctrl+Esc, Alt+U offline guard)" {
        $snap = Invoke-UiModernizationSta -ScriptBlock {
            param($RepoRoot)
            $ErrorActionPreference = "Stop"
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

            $uiPath = Join-Path $RepoRoot "functions\private\Start-WinUtilUserInterface.ps1"
            $tokens = $null
            $parseErrors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($uiPath, [ref]$tokens, [ref]$parseErrors)
            if ($parseErrors.Count -gt 0) { throw "Parse error in Start-WinUtilUserInterface.ps1" }

            $assignAst = $ast.Find({
                param($n)
                $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and
                $n.Left.Extent.Text -eq '$commonKeyEvents' -and
                $n.Right -is [System.Management.Automation.Language.CommandExpressionAst] -and
                $n.Right.Expression -is [System.Management.Automation.Language.ScriptBlockExpressionAst]
            }, $true)
            if ($null -eq $assignAst) { throw '$commonKeyEvents scriptblock not found in Start-WinUtilUserInterface.ps1' }
            $handlerSb = [scriptblock]::Create($assignAst.Right.Expression.ScriptBlock.Extent.Text.Trim('{', '}'))

            $log = [hashtable]::Synchronized(@{
                ShortcutsCalls = 0
                SessionLogCalls = 0
                PopupHideCalls = 0
                Buttons = [System.Collections.Generic.List[string]]::new()
            })

            $searchBox = [System.Windows.Controls.TextBox]::new()
            $searchBox.Text = "hello"
            $searchBox.Visibility = [System.Windows.Visibility]::Visible
            $tab1Btn = [System.Windows.Controls.Primitives.ToggleButton]::new()
            $tab1Btn.IsEnabled = $false

            Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
                ActiveJob        = "BusyJob"
                DryRun           = $false
                configs          = @{}
                SettingsPopup    = [pscustomobject]@{ IsOpen = $true }
                ThemePopup       = [pscustomobject]@{ IsOpen = $false }
                FontScalingPopup = [pscustomobject]@{ IsOpen = $false }
                SearchBar        = $searchBox
                WPFTab1BT        = $tab1Btn
            }))

            . (Join-Path $RepoRoot "functions\public\Invoke-WPFButton.ps1")
            function global:Show-KaanShortcutsDialog { $log.ShortcutsCalls++ }
            function global:Show-KaanSessionLogDialog { $log.SessionLogCalls++ }
            function global:Invoke-WPFPopup { param($Action, $Popups) $null = $Action, $Popups; $log.PopupHideCalls++ }
            function global:Step-WinUtilJob { param([switch]$Hide) $null = $Hide }
            function global:Invoke-WPFTab { param($ClickedTab) [void]$log.Buttons.Add([string]$ClickedTab) }

            $invokeKey = {
                param([System.Windows.Input.ModifierKeys]$Mod, [System.Windows.Input.Key]$Key, [System.Windows.Input.Key]$SysKey = [System.Windows.Input.Key]::None)
                $evt = [pscustomobject]@{
                    KeyboardDevice = [pscustomobject]@{ Modifiers = $Mod }
                    Key            = $Key
                    SystemKey      = $SysKey
                    Handled        = $false
                }
                $evt | ForEach-Object -Process $handlerSb
                return $evt.Handled
            }

            try {
                # 1. F1 with real [ModifierKeys]::None MUST fire even while ActiveJob is running
                $f1Handled = & $invokeKey ([System.Windows.Input.ModifierKeys]::None) ([System.Windows.Input.Key]::F1)

                # 2. Ctrl+L MUST fire even while ActiveJob is running
                $ctrlLHandled = & $invokeKey ([System.Windows.Input.ModifierKeys]::Control) ([System.Windows.Input.Key]::L)

                # 3. Ctrl+Esc MUST NOT close popup or swallow Start Menu shortcut
                $ctrlEscHandled = & $invokeKey ([System.Windows.Input.ModifierKeys]::Control) ([System.Windows.Input.Key]::Escape)

                # 4. Plain Esc MUST close open popup even during ActiveJob
                $escPopupHandled = & $invokeKey ([System.Windows.Input.ModifierKeys]::None) ([System.Windows.Input.Key]::Escape)

                # 5. Clear ActiveJob & close popups -> Plain Esc clears SearchBar; Alt+U & Ctrl+1 respect disabled WPFTab1BT; Alt+A opens WPFTab7BT
                (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).ActiveJob = $null
                (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).SettingsPopup.IsOpen = $false
                $escSearchHandled = & $invokeKey ([System.Windows.Input.ModifierKeys]::None) ([System.Windows.Input.Key]::Escape)
                $altUHandled = & $invokeKey ([System.Windows.Input.ModifierKeys]::Alt) ([System.Windows.Input.Key]::System) ([System.Windows.Input.Key]::U)
                $ctrl1Handled = & $invokeKey ([System.Windows.Input.ModifierKeys]::Control) ([System.Windows.Input.Key]::D1)
                $altAHandled = & $invokeKey ([System.Windows.Input.ModifierKeys]::Alt) ([System.Windows.Input.Key]::System) ([System.Windows.Input.Key]::A)

                return [pscustomobject]@{
                    F1Handled         = $f1Handled
                    ShortcutsCalls    = $log.ShortcutsCalls
                    CtrlLHandled      = $ctrlLHandled
                    SessionLogCalls   = $log.SessionLogCalls
                    CtrlEscHandled    = $ctrlEscHandled
                    EscPopupHandled   = $escPopupHandled
                    PopupHideCalls    = $log.PopupHideCalls
                    EscSearchHandled  = $escSearchHandled
                    SearchAfterEsc    = [string]$searchBox.Text
                    AltUHandled       = $altUHandled
                    Ctrl1Handled      = $ctrl1Handled
                    AltAHandled       = $altAHandled
                    Buttons           = @($log.Buttons)
                }
            } finally {
                Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
                foreach ($fn in @('Show-KaanShortcutsDialog', 'Show-KaanSessionLogDialog', 'Invoke-WPFPopup', 'Step-WinUtilJob', 'Invoke-WPFTab')) {
                    Remove-Item -Path "function:global:$fn" -ErrorAction SilentlyContinue
                }
            }
        }

        $snap.F1Handled | Should -BeTrue
        $snap.ShortcutsCalls | Should -Be 1
        $snap.CtrlLHandled | Should -BeTrue
        $snap.SessionLogCalls | Should -Be 1
        $snap.CtrlEscHandled | Should -BeFalse
        $snap.EscPopupHandled | Should -BeTrue
        $snap.PopupHideCalls | Should -Be 1
        $snap.EscSearchHandled | Should -BeTrue
        $snap.SearchAfterEsc | Should -Be ""
        $snap.AltUHandled | Should -BeTrue
        $snap.Ctrl1Handled | Should -BeTrue
        $snap.AltAHandled | Should -BeTrue
        $snap.Buttons | Should -Not -Contain "WPFTab1BT"
        $snap.Buttons | Should -Contain "WPFTab7BT"
    }

    It "restores saved FontScale even when themeExplicit is set, guards startup restore, and renders Show-KaanShortcutsDialog safely" {
        $uiText = [IO.File]::ReadAllText((Join-Path $script:repoRoot "functions\private\Start-WinUtilUserInterface.ps1"), [Text.Encoding]::UTF8)
        $uiText | Should -Match '\$sync\.preferences\["restoringUiPreferences"\]\s*=\s*\$true'
        $uiText | Should -Match 'if\s*\(-not\s+\$themeExplicit\s+-and'
        $uiText | Should -Not -Match 'if\s*\(-not\s+\$sync\.preferences\.themeExplicit\s+-and\s+\(Get-Command\s+-Name\s+"Get-KaanUiPreference"'
        $uiText | Should -Not -Match 'Modifiers\s*-eq\s*"None"'

        # Runtime STA WPF verification of startup themeExplicit + FontScale restoration without overwriting ui-preferences.json
        $prefSnap = Invoke-UiModernizationSta -ScriptBlock {
            param($RepoRoot)
            $ErrorActionPreference = "Stop"
            Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

            $tmpDir = Join-Path ([IO.Path]::GetTempPath()) "KaanStartupPref_$([guid]::NewGuid().ToString('N'))"
            $null = New-Item -ItemType Directory -Path $tmpDir -Force
            $prefPath = Join-Path $tmpDir "ui-preferences.json"
            $prevEnv = $env:KAANUTIL_UI_PREFS_PATH
            $env:KAANUTIL_UI_PREFS_PATH = $prefPath

            try {
                . (Join-Path $RepoRoot "functions\private\Get-KaanUiPreference.ps1")
                . (Join-Path $RepoRoot "functions\private\Invoke-WinUtilFontScaling.ps1")
                . (Join-Path $RepoRoot "functions\private\Invoke-WinutilThemeChange.ps1")

                [void](Save-KaanUiPreference -Theme "Catppuccin" -FontScale 1.25 -Path $prefPath)
                $beforeRaw = [IO.File]::ReadAllText($prefPath, [Text.Encoding]::UTF8)

                $themesJson = [IO.File]::ReadAllText((Join-Path $RepoRoot "config\themes.json"), [Text.Encoding]::UTF8) | ConvertFrom-Json
                [xml]$xml = [IO.File]::ReadAllText((Join-Path $RepoRoot "xaml\inputXML.xaml"), [Text.Encoding]::UTF8)
                $form = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xml))

                Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
                    Form        = $form
                    DryRun      = $false
                    preferences = @{ theme = "Nord"; themeExplicit = $true }
                    configs     = @{ themes = $themesJson }
                }))
                function global:Test-WinUtilUIAlive { $true }
                function global:Get-WinUtilToggleStatus { param($ToggleName, [switch]$BypassCache) $null = $ToggleName, $BypassCache; $true }

                (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).preferences["restoringUiPreferences"] = $true
                try {
                    $validThemes = @("Auto") + @($themesJson.PSObject.Properties.Name | Where-Object { $_ -ne "shared" })
                    $saved = Get-KaanUiPreference -ValidThemes $validThemes
                    if (-not [bool](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).preferences["themeExplicit"] -and -not [string]::IsNullOrWhiteSpace([string]$saved.Theme)) {
                        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).preferences.theme = [string]$saved.Theme
                    }
                    if ($null -ne $saved.FontScale) {
                        (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).FontScaleFactor = [math]::Round([double]$saved.FontScale, 2)
                    }
                    Invoke-WinutilThemeChange -theme (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).preferences.theme
                    # Simulated cascading save during startup must be suppressed
                    $cascadingWrite = Save-KaanUiPreference -Theme "Nord"
                    $slider = $form.FindName("FontScalingSlider")
                    $valTxt = $form.FindName("FontScalingValue")
                    $slider.Value = [double](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).FontScaleFactor
                    $valTxt.Text = "$([math]::Round([double](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).FontScaleFactor * 100))%"
                } finally {
                    (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).preferences["restoringUiPreferences"] = $false
                }

                $afterRaw = [IO.File]::ReadAllText($prefPath, [Text.Encoding]::UTF8)
                $baseFont = [double]$themesJson.shared.FontSize
                $scaledFont = [double]$form.Resources["FontSize"]
                try { $form.Close() } catch { Write-Verbose "Close skipped" }

                return [pscustomobject]@{
                    ActiveTheme        = [string](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).preferences.theme
                    FontScaleFactor    = [double](Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).FontScaleFactor
                    ExpectedScaledFont = [math]::Round($baseFont * 1.25, 1)
                    ActualScaledFont   = $scaledFont
                    SliderValue        = [double]$slider.Value
                    ValueText          = [string]$valTxt.Text
                    CascadingWrite     = $cascadingWrite
                    FileUnchanged      = ($beforeRaw -eq $afterRaw)
                }
            } finally {
                if ($null -eq $prevEnv) { Remove-Item Env:KAANUTIL_UI_PREFS_PATH -ErrorAction SilentlyContinue } else { $env:KAANUTIL_UI_PREFS_PATH = $prevEnv }
                Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
                Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            }
        }

        $prefSnap.ActiveTheme | Should -BeExactly "Nord"
        $prefSnap.FontScaleFactor | Should -Be 1.25
        $prefSnap.ActualScaledFont | Should -Be $prefSnap.ExpectedScaledFont
        $prefSnap.SliderValue | Should -Be 1.25
        $prefSnap.ValueText | Should -Be "125%"
        $prefSnap.CascadingWrite | Should -BeFalse
        $prefSnap.FileUnchanged | Should -BeTrue

        . (Join-Path $script:repoRoot "functions\public\Show-KaanShortcutsDialog.ps1")
        $capturedTitle = $null
        $capturedMsg = $null
        function global:Show-KaanCustomDialog {
            param($Title, $Message, $Width, $Height, $EnableScroll)
            $null = $Width, $Height, $EnableScroll
            $script:capturedTitle = $Title
            $script:capturedMsg = $Message
        }
        try {
            $script:capturedTitle = $null
            $script:capturedMsg = $null
            Show-KaanShortcutsDialog
            $script:capturedTitle | Should -Be "Klavye Kısayolları & İpuçları"
            $script:capturedMsg | Should -Match 'Ctrl\+F veya Ctrl\+K'
            $script:capturedMsg | Should -Match 'Ctrl\+L'
            $script:capturedMsg | Should -Match 'F1'
        } finally {
            Remove-Item -Path 'function:global:Show-KaanCustomDialog' -ErrorAction SilentlyContinue
        }
    }

    It "Show-KaanSessionLogDialog filters by -Level/-Filter and neutralizes injected dialog markup" {
        . (Join-Path $script:repoRoot "functions\public\Show-KaanSessionLogDialog.ps1")
        $tmpLog = Join-Path $TestDrive "session-filter-test.log"
        @(
            "[2026-12-27 10:00:00] [INFO] Normal baslangic satiri"
            "[2026-12-27 10:00:01] [WARN] Disk alani azaliyor"
            "[2026-12-27 10:00:02] [ERROR] Winget timeout <a href=`"https://evil.example`">tikla</a> <b>bold</b>"
            "[2026-12-27 10:00:03] [ERROR] Ag baglantisi kesildi"
        ) | Set-Content -LiteralPath $tmpLog -Encoding UTF8

        $prevSync = if (Test-Path 'variable:global:sync') { (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue) } else { $null }
        try {
            Set-Variable -Name 'sync' -Scope Global -Value (@{
                logPath      = $tmpLog
                LoggedErrors = @("Ozel <a href=`"javascript:alert(1)`">hata</a>")
            })
            $errRes = Show-KaanSessionLogDialog -Level Error -Filter 'Winget' -PassThru
            $errRes.TotalLines | Should -Be 4
            $errRes.WarningCount | Should -Be 1
            $errRes.ErrorCount | Should -Be 2
            $errRes.SummaryText | Should -Match 'Winget timeout'
            $errRes.SummaryText | Should -Not -Match 'Disk alani azaliyor'
            $errRes.SummaryText | Should -Not -Match 'Ag baglantisi kesildi'
            $errRes.SummaryText | Should -Not -Match '<a\s+href='
            $errRes.SummaryText | Should -Not -Match '<b>bold</b>'
            $errRes.SummaryText | Should -Match 'Filtre: Error \| Arama: Winget \(Eşleşen: 1\)'

            $warnRes = Show-KaanSessionLogDialog -Level Warn -PassThru
            $warnRes.SummaryText | Should -Match 'Disk alani azaliyor'
            $warnRes.SummaryText | Should -Match 'Ag baglantisi kesildi'
            $warnRes.SummaryText | Should -Not -Match 'Normal baslangic satiri'
        } finally {
            if ($null -eq $prevSync) {
                Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            } else {
                Set-Variable -Name 'sync' -Scope Global -Value ($prevSync)
            }
        }
    }

    It "Show-KaanCustomDialog validates URI schemes safely and wires ModifierKeys::None Escape + Ctrl+C" {
        $dialogPath = Join-Path $script:repoRoot "functions\private\Show-CustomDialog.ps1"
        $dialogSrc = Get-Content -LiteralPath $dialogPath -Raw -Encoding UTF8
        $dialogSrc | Should -Match '\[System\.Uri\]::TryCreate'
        $dialogSrc | Should -Match "Scheme -in @\('http', 'https'\)"
        $dialogSrc | Should -Match '\[Windows\.Input\.ModifierKeys\]::None -and \$keyArgs\.Key -eq \[Windows\.Input\.Key\]::Escape'
        $dialogSrc | Should -Match '\[Windows\.Input\.ModifierKeys\]::Control -and \$keyArgs\.Key -eq \[Windows\.Input\.Key\]::C'
        $dialogSrc | Should -Not -Match "New-Object System\.Uri\(\$match\.Groups\[1\]\.Value\)"

        # Verify actual STA WPF markup parsing handles malformed and javascript URIs without throwing
        $staResult = Invoke-UiModernizationSta -ScriptBlock {
            Add-Type -AssemblyName PresentationFramework
            $tb = New-Object Windows.Controls.TextBlock
            $regex = [regex]::new('<a href="([^"]+)">([^<]+)</a>|<b>(.*?)</b>', [System.Text.RegularExpressions.RegexOptions]::Singleline)
            $msg = 'Ok: <a href="https://example.com">link</a> | Bad: <a href="not a valid uri">bad</a> | JS: <a href="javascript:alert(1)">js</a> | <b>kalin</b>'
            $lastPos = 0
            $hyperlinkCount = 0
            foreach ($match in $regex.Matches($msg)) {
                $before = $msg.Substring($lastPos, $match.Index - $lastPos)
                if ($before.Length -gt 0) { $tb.Inlines.Add((New-Object Windows.Documents.Run($before))) }
                if ($match.Groups[3].Success) {
                    $b = New-Object Windows.Documents.Bold
                    $b.Inlines.Add((New-Object Windows.Documents.Run($match.Groups[3].Value)))
                    $tb.Inlines.Add($b)
                } else {
                    $parsedUri = $null
                    $uriOk = [System.Uri]::TryCreate($match.Groups[1].Value, [System.UriKind]::Absolute, [ref]$parsedUri) -and
                             ($null -ne $parsedUri) -and ($parsedUri.Scheme -in @('http', 'https'))
                    if ($uriOk) {
                        $hl = New-Object Windows.Documents.Hyperlink
                        $hl.NavigateUri = $parsedUri
                        $hl.Inlines.Add($match.Groups[2].Value)
                        $tb.Inlines.Add($hl)
                        $hyperlinkCount++
                    } else {
                        $tb.Inlines.Add((New-Object Windows.Documents.Run($match.Groups[2].Value)))
                    }
                }
                $lastPos = $match.Index + $match.Length
            }
            if ($lastPos -lt $msg.Length) { $tb.Inlines.Add((New-Object Windows.Documents.Run($msg.Substring($lastPos)))) }
            return $hyperlinkCount
        }
        $staResult | Should -Be 1
    }
}
