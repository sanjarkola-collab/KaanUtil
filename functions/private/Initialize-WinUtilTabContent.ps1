function Initialize-WinUtilTabContent {
    param(
        [Parameter(Mandatory = $true)]
        [string]$TabName,

        # Build in batches, letting the interface answer in between. Used by the warmup, which
        # nobody is waiting on, and by Invoke-WPFTab for a tab clicked before the warmup built it.
        # A click let in between batches finds the tab Building and leaves its panels alone.
        [switch]$Yield
    )

    if ($null -eq $sync.InitializedTabs) {
        $sync.InitializedTabs = @{}
    }
    # NotStarted (no entry) -> Building -> Ready. InitializedTabs stays the claim; the state tells
    # a click let in by a yielding build that the tab it claimed is not finished yet
    if ($null -eq $sync.TabBuildState) {
        $sync.TabBuildState = @{}
    }

    if ($sync.InitializedTabs[$TabName]) {
        return
    }

    # Claimed before building, not after: a yielding build lets a click through, and that click
    # would otherwise start building the same tab a second time.
    $sync.InitializedTabs[$TabName] = $true
    $sync.TabBuildState[$TabName] = 'Building'

    try {
        switch ($TabName) {
            "Install" {
                Measure-WinUtilStep -Scope "UI" -Name "Install tab: category area" -ScriptBlock {
                    Initialize-WPFUI -targetGridName "appscategory"
                }
                # About 0.4 s each and built at startup: input is answered between the two
                # instead of after both
                if ($Yield -and (Test-WinUtilUIAlive)) {
                    Invoke-KaanUiYield
                    if (-not (Test-WinUtilUIAlive)) {
                        return
                    }
                }
                Measure-WinUtilStep -Scope "UI" -Name "Install tab: app area" -ScriptBlock {
                    Initialize-WPFUI -targetGridName "appspanel"
                }
                Initialize-WinUtilInstallTabControls
            }
            "Tweaks" {
                Invoke-WPFUIElements -configVariable $sync.configs.tweaks -targetGridName "tweakspanel" -columncount 2 -Yield:$Yield
            }
            "Config" {
                Invoke-WPFUIElements -configVariable $sync.configs.feature -targetGridName "featurespanel" -columncount 2 -Yield:$Yield -SortByOrder
            }
            "AppX" {
                Invoke-WPFUIElements -configVariable $sync.configs.appx -targetGridName "appxpanel" -columncount 2 -Yield:$Yield
            }
            "Win11ISO" {
                if (Test-WinUtilUIAlive) {
                    $sync.Form.Dispatcher.BeginInvoke([System.Windows.Threading.DispatcherPriority]::Background, [action]{ Invoke-WinUtilISOCheckExistingWork }) | Out-Null
                }
            }
            { $_ -in @("KaanConfig", "CrysisConfig") } {
                $cfgPanel = if ($null -ne $sync.Form -and $null -ne $sync.Form.FindName("kaanconfigpanel")) { "kaanconfigpanel" } else { "crysisconfigpanel" }
                Invoke-WPFUIElements -configVariable $sync.configs.crysisconfig -targetGridName $cfgPanel -columncount 2 -Yield:$Yield -SortByOrder
            }
            { $_ -in @("KaanTweaks", "CrysisTweaks") } {
                $twkPanel = if ($null -ne $sync.Form -and $null -ne $sync.Form.FindName("kaantweakspanel")) { "kaantweakspanel" } else { "crysistweakspanel" }
                Invoke-WPFUIElements -configVariable $sync.configs.crysistweaks -targetGridName $twkPanel -columncount 2 -Yield:$Yield -SortByOrder
            }
        }
        # Controls built just now start unchecked, so anything already chosen by an import or a
        # preset has to be applied to them once they exist
        Reset-WPFCheckBoxes -doToggles $true
    } catch {
        # A half built tab must be allowed to rebuild rather than staying empty forever
        $sync.InitializedTabs[$TabName] = $false
        $sync.TabBuildState.Remove($TabName)
        throw
    }
    $sync.TabBuildState[$TabName] = 'Ready'
}
