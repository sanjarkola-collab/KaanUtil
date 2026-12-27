function Start-WinUtilToggleStatusPrefetch {
    <#
        .SYNOPSIS
            Reads the live state of every toggle on a worker thread, before the Tweaks tab needs it

        .DESCRIPTION
            Building the Tweaks tab reads each toggle's registry values on the interface thread:
            24 toggles and 35 values took 0.45-0.8 s there, the first one up to 150 ms. The reads
            themselves are slow, not PowerShell (the .NET registry API was no faster), so they are
            moved off the thread instead.

            The worker uses the same Get-WinUtilToggleStatus with -BypassCache, so it neither reads
            nor writes the interface's cache, and publishes the finished table with one assignment
            to $sync.ToggleStatusPrefetch. Get-WinUtilToggleStatus takes each value from it once and
            moves it into its cache. A value is never served twice: a toggle whose cached state its
            Checked/Unchecked handler dropped is read from the registry again. When the tab is
            built before the worker is done, the reads simply happen on the interface thread, as
            they always did.

            It starts once no tab is being built. Run beside the first tab's build, the worker made
            that build slower in some measured starts on a busy machine; the Tweaks warm-up starts
            about three seconds after the first build, the reads take 0.5-1.4 s. While a tab builds
            it looks again 250 ms later, at most 40 times; it runs at most once, and not at all
            once the Tweaks tab exists.

        .PARAMETER AfterTabBuilds
            Wait until no tab is being built (the start-up call). Without it the worker starts now.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$AfterTabBuilds
    )

    if ($null -eq $sync -or $null -eq $sync.configs -or $null -eq $sync.configs.tweaks) {
        return
    }
    if ($sync.ToggleStatusPrefetchStarted -or ($sync.InitializedTabs -and $sync.InitializedTabs['Tweaks'])) {
        return
    }
    if ($AfterTabBuilds -and $sync.TabBuildState -and (@($sync.TabBuildState.Values) -contains 'Building')) {
        $sync.ToggleStatusPrefetchWaits = [int]$sync.ToggleStatusPrefetchWaits + 1
        if ($sync.ToggleStatusPrefetchWaits -le 40) {
            Invoke-WinUtilWhenIdle -DelayMilliseconds 250 -Callback { Start-WinUtilToggleStatusPrefetch -AfterTabBuilds }
        }
        return
    }

    $toggleKeys = @(foreach ($property in $sync.configs.tweaks.PSObject.Properties) {
        if ($property.Value -is [pscustomobject] -and [string]$property.Value.Type -eq 'Toggle' -and $property.Value.registry) {
            $property.Name
        }
    })
    $tweakKeys = @(foreach ($property in $sync.configs.tweaks.PSObject.Properties) {
        if (-not $property.Name.StartsWith('_', [System.StringComparison]::Ordinal) -and $property.Value -is [pscustomobject]) {
            $property.Name
        }
    })
    if ($toggleKeys.Count -eq 0 -and $tweakKeys.Count -eq 0) {
        return
    }
    $sync.ToggleStatusPrefetchStarted = $true

    $prefetchHandle = $null
    try {
        $prefetchHandle = Invoke-WPFRunspace -ParameterList @(
            ('ToggleKeys', $toggleKeys),
            ('TweakKeys', $tweakKeys)
        ) -ScriptBlock {
            param([string[]]$ToggleKeys, [string[]]$TweakKeys)
            [System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
            [System.Threading.Thread]::CurrentThread.CurrentUICulture = [System.Globalization.CultureInfo]::InvariantCulture
            # Below normal priority, so on a busy machine the interface thread gets the processor
            # first. Pool threads are reused: restored after.
            $thread = [System.Threading.Thread]::CurrentThread
            $priority = $thread.Priority
            $thread.Priority = [System.Threading.ThreadPriority]::BelowNormal
            try {
                $sysProfile = $null
                if (Test-Path -LiteralPath 'Function:\Get-KaanSystemProfile') {
                    try {
                        $sysProfile = Get-KaanSystemProfile
                        if ($null -ne $sysProfile -and (Get-Command -Name 'Invoke-WPFUIThread' -ErrorAction SilentlyContinue) -and (Test-WinUtilUIAlive)) {
                            Invoke-WPFUIThread -Async -ScriptBlock {
                                if (Test-WinUtilUIAlive -and (Get-Command -Name 'Update-WinUtilStatusBar' -ErrorAction SilentlyContinue)) {
                                    Update-WinUtilStatusBar
                                }
                            }
                        }
                    } catch { Write-Verbose $_.Exception.Message }
                }
                $states = @{}
                foreach ($toggleKey in $ToggleKeys) {
                    # A value that cannot be read is left out; the interface reads that toggle itself
                    try {
                        $states[$toggleKey] = [bool](Get-WinUtilToggleStatus $toggleKey -BypassCache)
                    } catch {
                        Write-KaanUiLog -Level DEBUG -Component "Prefetch" -Message "Suppressed error: $($_.Exception.Message)"
                    }
                }

                if (Test-Path -LiteralPath 'Function:\Get-KaanTweakCurrentState') {
                    $tweakStates = @{}
                    foreach ($tweakKey in $TweakKeys) {
                        try {
                            $tweakEntry = $sync.configs.tweaks.$tweakKey
                            if ($null -ne $tweakEntry) {
                                $tweakStates[$tweakKey] = Get-KaanTweakCurrentState -TweakEntry $tweakEntry -TweakKey $tweakKey -SystemProfile $sysProfile -SkipSlowCim
                            }
                        } catch {
                            Write-KaanUiLog -Level DEBUG -Component "Prefetch" -Message "Tweak state prefetch error ($tweakKey): $($_.Exception.Message)"
                        }
                    }
                    $states['__TweakCurrentStates'] = [hashtable]::Synchronized($tweakStates)
                }
                $sync.ToggleStatusPrefetch = [hashtable]::Synchronized($states)
            } finally {
                if ($null -eq $sync.ToggleStatusPrefetch) {
                    $sync.ToggleStatusPrefetch = [hashtable]::Synchronized(@{})
                }
                $thread.Priority = $priority
            }
        }
    } catch {
        Write-KaanUiLog -Level DEBUG -Component "Prefetch" -Message "Prefetch scheduling failed: $($_.Exception.Message)"
        $prefetchHandle = $null
    }

    if ($null -eq $prefetchHandle -and $null -eq $sync.ToggleStatusPrefetch) {
        $sync.ToggleStatusPrefetch = [hashtable]::Synchronized(@{})
    }
}
