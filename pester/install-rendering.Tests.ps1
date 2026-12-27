#===========================================================================
# Tests - Install tab rendering

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
}

Describe "Install app rendering startup contract" {






    It "drains queued app batches on the WPF dispatcher without timer scope errors" {
        Add-Type -AssemblyName WindowsBase
        function global:Test-WinUtilUIAlive { $null -ne $sync.Form -and $null -ne $sync.Form.Dispatcher }
        . (Join-Path $script:repoRoot "functions\private\Start-WinUtilBackgroundQueue.ps1")
        . (Join-Path $script:repoRoot "functions\private\Start-WinUtilInstallAppRendering.ps1")

        $previousSync = Get-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
        $previousInitializeAppEntry = Get-Item -Path Function:\Initialize-InstallAppEntry -ErrorAction SilentlyContinue
        $previousSearch = Get-Item -Path Function:\Find-AppsByNameOrDescription -ErrorAction SilentlyContinue
        $errorCountBefore = $global:Error.Count

        try {
            Set-Variable -Name 'sync' -Scope Global -Value ([Hashtable]::Synchronized(@{}))
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).currentTab = "Install"
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).SearchBar = [pscustomobject]@{ Text = "" }
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).Form = [pscustomobject]@{ Dispatcher = [System.Windows.Threading.Dispatcher]::CurrentDispatcher }
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).InstallAppRenderQueue = [System.Collections.Queue]::new()

            $renderedApps = [System.Collections.Generic.List[string]]::new()

            function global:Initialize-InstallAppEntry {
                param($TargetElement, $AppKey); $null = $TargetElement;
                $renderedApps.Add($AppKey)
                return "entry:$AppKey"
            }


            function global:Test-WinUtilDeferBackgroundWork { param($RequiresTab); $null = $RequiresTab;  $false }
            function global:Invoke-WinUtilWhenIdle { param($Callback, $DelayMilliseconds) $null = $Callback, $DelayMilliseconds  }

            function global:Find-AppsByNameOrDescription {
                param($SearchString, $Category); $null = $SearchString, $Category;
                throw "Search should not run for an empty search box in this test."
            }

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).InstallAppRenderQueue.Enqueue([pscustomobject]@{ TargetElement = [pscustomobject]@{}; AppKeys = @("AppA", "AppB") })
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).InstallAppRenderQueue.Enqueue([pscustomobject]@{ TargetElement = [pscustomobject]@{}; AppKeys = @("AppC") })

            $frame = New-Object System.Windows.Threading.DispatcherFrame
            $timeout = [System.Diagnostics.Stopwatch]::StartNew()
            Start-WinUtilInstallAppRendering

            $closeTimer = New-Object System.Windows.Threading.DispatcherTimer
            $closeTimer.Interval = [TimeSpan]::FromMilliseconds(25)
            $closeTimer.Add_Tick({
                param($eventSender)
                $timer = [System.Windows.Threading.DispatcherTimer]$eventSender

                if ((Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).InstallAppEntriesRendered -or $timeout.Elapsed.TotalSeconds -gt 5) {
                    $timer.Stop()
                    $frame.Continue = $false
                }
            })
            $closeTimer.Start()

            [System.Windows.Threading.Dispatcher]::PushFrame($frame)

            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).InstallAppEntriesRendered | Should -BeTrue
            (Get-Variable -Name 'sync' -Scope Global -ValueOnly -ErrorAction SilentlyContinue).InstallAppRenderQueue.Count | Should -Be 0
            @($renderedApps) | Should -Be @("AppA", "AppB", "AppC")
            $global:Error.Count | Should -Be $errorCountBefore
            (Get-Content (Join-Path $script:repoRoot "functions\private\Start-WinUtilInstallAppRendering.ps1") -Raw) |
                Should -Not -Match 'Measure-WinUtilStep'
        } finally {
            if ($previousSync) {
                Set-Variable -Name sync -Value $previousSync.Value -Scope Global
            } else {
                Remove-Variable -Name sync -Scope Global -ErrorAction SilentlyContinue
            }

            foreach ($functionBackup in @(
                    @{ Name = "Initialize-InstallAppEntry"; Backup = $previousInitializeAppEntry },
                    @{ Name = "Find-AppsByNameOrDescription"; Backup = $previousSearch }
                )) {
                if ($functionBackup.Backup) {
                    Set-Item -Path "Function:\$($functionBackup.Name)" -Value $functionBackup.Backup.ScriptBlock
                } else {
                    Remove-Item -Path "Function:\$($functionBackup.Name)" -ErrorAction SilentlyContinue
                }
            }
        }
    }








}
