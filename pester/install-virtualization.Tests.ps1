#===========================================================================
# Tests - Install tab virtualization and category container rendering
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

    function script:Invoke-InstallVirtualizationSta {
        param(
            [Parameter(Mandatory = $true)]
            [int]$Categories,
            [Parameter(Mandatory = $true)]
            [double]$CardHeight,
            [string[]]$CategoryNames
        )

        $runspace = [runspacefactory]::CreateRunspace()
        $runspace.ApartmentState = "STA"
        $runspace.ThreadOptions = "ReuseThread"
        $runspace.Open()
        $shell = [powershell]::Create()
        $shell.Runspace = $runspace
        try {
            [void]$shell.AddScript({
                param($RepoRoot, $CatCount, $Height, $CustomNames)
                $ErrorActionPreference = "Stop"
                Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase

                . (Join-Path $RepoRoot "functions\private\Initialize-InstallAppArea.ps1")
                . (Join-Path $RepoRoot "functions\private\Initialize-InstallCategoryAppList.ps1")
                . (Join-Path $RepoRoot "functions\private\Get-WinUtilInstallCategoryPanel.ps1")
                function global:Start-WinUtilInstallAppRendering { }

                $grid = [System.Windows.Controls.Grid]::new()
                $form = [pscustomobject]@{ Grid = $grid }
                $form | Add-Member -MemberType ScriptMethod -Name FindName -Value { param($name); $null = $name;  $this.Grid }
                Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ Form = $form }))

                $apps = @{}
                $names = if ($null -ne $CustomNames -and $CustomNames.Count -gt 0) {
                    $CustomNames
                } else {
                    0..($CatCount - 1) | ForEach-Object { "Category $_" }
                }
                for ($i = 0; $i -lt $names.Count; $i++) {
                    $apps["app$i"] = [pscustomobject]@{ Category = $names[$i] }
                }

                $sync.ItemsControl = Initialize-InstallAppArea -TargetElement "appspanel"
                Initialize-InstallCategoryAppList -TargetElement $sync.ItemsControl -Apps $apps

                foreach ($panel in @(Get-WinUtilInstallCategoryPanel)) {
                    $card = [System.Windows.Controls.Border]::new()
                    $card.Width = 200
                    $card.Height = $Height
                    [void]$panel.Children[1].Children.Add($card)
                }

                $grid.Measure([System.Windows.Size]::new(600, 500))
                $grid.Arrange([System.Windows.Rect]::new(0, 0, 600, 500))
                $grid.UpdateLayout()

                $panels = @(Get-WinUtilInstallCategoryPanel)
                $viewer = [System.Windows.Media.VisualTreeHelper]::GetChild($sync.ItemsControl, 0)
                $panelSnapshots = @(
                    foreach ($p in $panels) {
                        $parent = [System.Windows.Media.VisualTreeHelper]::GetParent($p)
                        [pscustomobject]@{
                            IsStackPanel = ($p -is [System.Windows.Controls.StackPanel])
                            Tag          = [string]$p.Children[0].Tag
                            ParentType   = if ($null -ne $parent) { $parent.GetType().FullName } else { $null }
                            ActualHeight = [double]$p.ActualHeight
                            ActualWidth  = [double]$p.ActualWidth
                        }
                    }
                )

                $itemsPanel = $sync.ItemsControl.ItemsPanel.LoadContent()
                return [pscustomobject]@{
                    IsVirtualizing     = [System.Windows.Controls.VirtualizingPanel]::GetIsVirtualizing($sync.ItemsControl)
                    VirtualizationMode = [string][System.Windows.Controls.VirtualizingPanel]::GetVirtualizationMode($sync.ItemsControl)
                    ScrollUnit         = [string][System.Windows.Controls.VirtualizingPanel]::GetScrollUnit($sync.ItemsControl)
                    CanContentScroll   = [System.Windows.Controls.ScrollViewer]::GetCanContentScroll($sync.ItemsControl)
                    ItemsPanelType     = $itemsPanel.GetType().FullName
                    ItemCategories     = @($sync.ItemsControl.Items | ForEach-Object Category)
                    ViewerType         = if ($null -ne $viewer) { $viewer.GetType().FullName } else { $null }
                    ViewportWidth      = if ($null -ne $viewer) { [double]$viewer.ViewportWidth } else { 0.0 }
                    Panels             = $panelSnapshots
                }
            }).AddArgument($script:repoRoot).AddArgument($Categories).AddArgument($CardHeight).AddArgument($CategoryNames)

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

Describe "Install app list virtualization" {
    It "configures ItemsControl with a VirtualizingStackPanel in Recycling Pixel scroll mode" {
        $snap = Invoke-InstallVirtualizationSta -Categories 3 -CardHeight 50
        $snap.IsVirtualizing | Should -BeTrue
        $snap.VirtualizationMode | Should -Be "Recycling"
        $snap.ScrollUnit | Should -Be "Pixel"
        $snap.CanContentScroll | Should -BeTrue
        $snap.ItemsPanelType | Should -Be "System.Windows.Controls.VirtualizingStackPanel"
        $snap.ViewerType | Should -Be "System.Windows.Controls.ScrollViewer"
    }

    It "keeps categories in configured order and hands StackPanels out through Get-WinUtilInstallCategoryPanel" {
        $snap = Invoke-InstallVirtualizationSta -Categories 3 -CardHeight 50 -CategoryNames @("Utilities", "Pro Tools", "Browsers")
        $snap.Panels.Count | Should -Be 3
        foreach ($p in $snap.Panels) {
            $p.IsStackPanel | Should -BeTrue
        }
        @($snap.Panels | ForEach-Object Tag) | Should -Be @("Pro Tools", "Browsers", "Utilities")
        @($snap.ItemCategories) | Should -Be @("Pro Tools", "Browsers", "Utilities")
    }

    It "shows the panel itself inside ContentPresenter rather than its ToString text" {
        $snap = Invoke-InstallVirtualizationSta -Categories 3 -CardHeight 120
        $first = $snap.Panels[0]
        $first.ParentType | Should -Be "System.Windows.Controls.ContentPresenter"
        $first.ActualHeight | Should -BeGreaterThan 120
    }

    It "realizes only the categories near the viewport when 10 tall categories exist" {
        $snap = Invoke-InstallVirtualizationSta -Categories 10 -CardHeight 500
        $laidOut = @($snap.Panels | Where-Object { $_.ActualHeight -gt 0 -and $null -ne $_.ParentType }).Count
        $laidOut | Should -BeGreaterThan 0
        $laidOut | Should -BeLessThan 10
    }

    It "never overflows category panels horizontally past ViewportWidth" {
        $snap = Invoke-InstallVirtualizationSta -Categories 2 -CardHeight 50
        foreach ($p in $snap.Panels) {
            $p.ActualWidth | Should -BeLessOrEqual ($snap.ViewportWidth + 0.5)
        }
    }

    It "unwraps both { Category; Panel } records and raw Panel items in Get-WinUtilInstallCategoryPanel" {
        Add-Type -AssemblyName PresentationFramework
        . (Join-Path $script:repoRoot "functions\private\Get-WinUtilInstallCategoryPanel.ps1")

        $rawPanel = [System.Windows.Controls.StackPanel]::new()
        $wrappedPanel = [System.Windows.Controls.StackPanel]::new()
        $record = [pscustomobject]@{ Category = "Test"; Panel = $wrappedPanel }
        $itemsControl = [pscustomobject]@{ Items = @($record, $rawPanel) }
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{ ItemsControl = $itemsControl }))

        try {
            $result = @(Get-WinUtilInstallCategoryPanel)
            $result.Count | Should -Be 2
            $result[0] | Should -Be $wrappedPanel
            $result[1] | Should -Be $rawPanel
        } finally {
            Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
        }
    }
}
