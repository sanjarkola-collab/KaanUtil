#===========================================================================
# Tests - background queues wait for a hidden tab without a timer
#===========================================================================
# The app list renders through a queue that draws into the Install tab. While another tab was
# shown, every step deferred through a new 150 ms DispatcherTimer, about 24 000 a hour for as
# long as the user stayed elsewhere. The queue now parks and is resumed when its tab is selected.

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Start-WinUtilBackgroundQueue.ps1")
    . (Join-Path $script:repoRoot "functions\private\Test-WinUtilDeferBackgroundWork.ps1")
    function Write-WinUtilErrorRecord { param($ErrorRecord, $Component, $Context) $null = $ErrorRecord, $Component, $Context  }
    $script:previousSync = (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue)
}

AfterAll { Set-Variable -Name 'sync' -Scope Global -Value ($script:previousSync) }

Describe "Background queue on a hidden tab" {
    BeforeEach {
        $script:ran = [System.Collections.Generic.List[object]]::new()
        $queue = [System.Collections.Queue]::new()
        foreach ($item in 1..3) { $queue.Enqueue($item) }
        Set-Variable -Name 'sync' -Scope Global -Value ([hashtable]::Synchronized(@{
            currentTab = 'Tweaks'
            BackgroundQueues = [hashtable]::Synchronized(@{
                    InstallAppRender = @{ Queue = $queue; Step = { param($Item) $script:ran.Add($Item) }; OnComplete = $null; RequiresTab = 'Install'; DeferWhile = $null }
                })
        }))
        Mock Invoke-WinUtilWhenIdle { }
        Mock Request-WinUtilBackgroundQueueStep { }
    }

    It "parks instead of starting a timer while its tab is hidden" {
        Invoke-WinUtilBackgroundQueueStep -Name 'InstallAppRender'

        $sync.BackgroundQueues['InstallAppRender'].Parked | Should -BeTrue
        $script:ran.Count | Should -Be 0
        Should -Invoke Invoke-WinUtilWhenIdle -Times 0 -Exactly
        Should -Invoke Request-WinUtilBackgroundQueueStep -Times 0 -Exactly
    }

    It "is resumed once when its tab is selected, and left alone for another tab" {
        Invoke-WinUtilBackgroundQueueStep -Name 'InstallAppRender'

        Resume-WinUtilBackgroundQueue -Tab 'CrysisConfig'
        Should -Invoke Request-WinUtilBackgroundQueueStep -Times 0 -Exactly

        $sync.currentTab = 'Install'
        Resume-WinUtilBackgroundQueue -Tab 'Install'
        Resume-WinUtilBackgroundQueue -Tab 'Install'

        Should -Invoke Request-WinUtilBackgroundQueueStep -Times 1 -Exactly -ParameterFilter { $Name -eq 'InstallAppRender' }
        $sync.BackgroundQueues['InstallAppRender'].Parked | Should -BeFalse
    }

    It "runs its items once its tab is shown" {
        $sync.currentTab = 'Install'

        Invoke-WinUtilBackgroundQueueStep -Name 'InstallAppRender'

        $script:ran | Should -Be @(1)
        Should -Invoke Request-WinUtilBackgroundQueueStep -Times 1 -Exactly
    }

    It "still waits with a short timer while the user is busy on its own tab" {
        $sync.currentTab = 'Install'
        $sync.LastInputAt = [datetime]::Now

        Invoke-WinUtilBackgroundQueueStep -Name 'InstallAppRender'

        Should -Invoke Invoke-WinUtilWhenIdle -Times 1 -Exactly
        $sync.BackgroundQueues['InstallAppRender'].Parked | Should -Not -BeTrue
        $script:ran.Count | Should -Be 0
    }

    It "is resumed by Invoke-WPFTab when a tab is selected" {
        $tab = Get-Content -LiteralPath (Join-Path $script:repoRoot 'functions\public\Invoke-WPFTab.ps1') -Raw
        $resume = $tab.IndexOf('Resume-WinUtilBackgroundQueue -Tab $sync.currentTab')
        $resume | Should -BeGreaterThan 0
        $resume | Should -BeGreaterThan $tab.IndexOf('$sync.currentTab = $sync.WPFTabNav.Items[$tabNumber].Header')
    }
}
