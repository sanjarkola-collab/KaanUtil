#===========================================================================
# Tests - Toggle status checks
#===========================================================================

BeforeAll {
    $script:repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
    . (Join-Path $script:repoRoot "functions\private\Get-WinUtilToggleStatus.ps1")
    . (Join-Path $script:repoRoot "functions\private\Start-WinUtilToggleStatusPrefetch.ps1")
}

Describe "Get-WinUtilToggleStatus" {
    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            configs = @{
                tweaks = [pscustomobject]@{
                    WPFToggleExample = [pscustomobject]@{
                        registry = @(
                            [pscustomobject]@{
                                Path = "HKCU:\Software\WinUtilToggle"
                                Name = "Enabled"
                                Value = "1"
                                OriginalValue = "0"
                                DefaultState = "true"
                            }
                        )
                    }
                    WPFToggleDisabledByDefault = [pscustomobject]@{
                        registry = @(
                            [pscustomobject]@{
                                Path = "HKCU:\Software\WinUtilToggle"
                                Name = "Enabled"
                                Value = "1"
                                OriginalValue = "0"
                                DefaultState = "false"
                            }
                        )
                    }
                    # A toggle by Type whose name says WPFTweaks, shaped like the lock screen one
                    WPFTweaksDisableLockscreen = [pscustomobject]@{
                        Type = "Toggle"
                        registry = @(
                            [pscustomobject]@{
                                Path = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization"
                                Name = "NoLockScreen"
                                Value = "1"
                                OriginalValue = "<RemoveEntry>"
                            }
                        )
                    }
                }
            }
        })

        Mock Get-PSDrive { [pscustomobject]@{ Name = "HKU" } } -ParameterFilter { $Name -eq "HKU" }
        Mock New-PSDrive { }
        Mock New-Item { }
        Mock Test-Path { $false }
        Mock Get-ItemProperty { [pscustomobject]@{ Enabled = "1" } }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "does not create missing registry paths while reading toggle state" {
        Get-WinUtilToggleStatus "WPFToggleExample" | Should -BeTrue

        Should -Invoke -CommandName Test-Path -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKCU:\Software\WinUtilToggle"
        }
        Should -Invoke -CommandName New-Item -Times 0 -Exactly
        Should -Invoke -CommandName Get-ItemProperty -Times 0 -Exactly
    }

    It "uses configured false default when the registry path is missing" {
        Get-WinUtilToggleStatus "WPFToggleDisabledByDefault" | Should -BeFalse

        Should -Invoke -CommandName New-Item -Times 0 -Exactly
    }

    It "reads the live state of a toggle declared by Type, whatever its name" {
        # Tab builds leave toggles showing this state, so it has to come from the machine
        Mock Test-Path { $true } -ParameterFilter { $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization" }
        Mock Get-ItemProperty { [pscustomobject]@{ NoLockScreen = 1 } } -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization"
        }

        Get-WinUtilToggleStatus "WPFTweaksDisableLockscreen" | Should -BeTrue

        Should -Invoke -CommandName New-Item -Times 0 -Exactly
    }

    It "reads a removed value as off for a toggle whose original state is <RemoveEntry>" {
        Mock Test-Path { $true } -ParameterFilter { $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization" }
        Mock Get-ItemProperty { [pscustomobject]@{ SomethingElse = 1 } } -ParameterFilter {
            $Path -eq "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Personalization"
        }

        Get-WinUtilToggleStatus "WPFTweaksDisableLockscreen" | Should -BeFalse

        Should -Invoke -CommandName New-Item -Times 0 -Exactly
    }

    It "caches toggle results for repeated checks" {
        Mock Test-Path { $true } -ParameterFilter { $Path -eq "HKCU:\Software\WinUtilToggle" }
        Mock Get-ItemProperty { [pscustomobject]@{ Enabled = "1" } } -ParameterFilter {
            $Path -eq "HKCU:\Software\WinUtilToggle"
        }

        Get-WinUtilToggleStatus "WPFToggleExample" | Should -BeTrue
        Get-WinUtilToggleStatus "WPFToggleExample" | Should -BeTrue

        Should -Invoke -CommandName Test-Path -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKCU:\Software\WinUtilToggle"
        }
        Should -Invoke -CommandName Get-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq "HKCU:\Software\WinUtilToggle"
        }
    }
}

Describe "Toggle states read ahead on a worker" {
    BeforeEach {
        $script:sync = [Hashtable]::Synchronized(@{
            configs = @{
                tweaks = [pscustomobject]@{
                    WPFToggleExample = [pscustomobject]@{
                        Type = "Toggle"
                        registry = @([pscustomobject]@{ Path = "HKCU:\Software\WinUtilToggle"; Name = "Enabled"; Value = "1"; OriginalValue = "0" })
                    }
                    WPFTweaksPlainCheckbox = [pscustomobject]@{
                        registry = @([pscustomobject]@{ Path = "HKCU:\Software\WinUtilOther"; Name = "X"; Value = "1"; OriginalValue = "0" })
                    }
                }
            }
        })
        Mock Get-PSDrive { [pscustomobject]@{ Name = "HKU" } } -ParameterFilter { $Name -eq "HKU" }
        Mock New-PSDrive { }
        Mock Test-Path { $true }
        Mock Get-ItemProperty { [pscustomobject]@{ Enabled = "1" } }
    }

    AfterEach {
        Remove-Variable -Name sync -Scope Script -ErrorAction SilentlyContinue
    }

    It "serves a prefetched state once, then reads the registry again after the cache drops it" {
        $sync.ToggleStatusPrefetch = [hashtable]::Synchronized(@{ WPFToggleExample = $false })

        Get-WinUtilToggleStatus "WPFToggleExample" | Should -BeFalse
        Should -Invoke -CommandName Test-Path -Times 0 -Exactly
        $sync.ToggleStatusPrefetch.ContainsKey("WPFToggleExample") | Should -BeFalse
        $sync.ToggleStatusCache["WPFToggleExample"] | Should -BeFalse

        # What the toggle's Checked/Unchecked handler does after applying or undoing the tweak
        $sync.ToggleStatusCache.Remove("WPFToggleExample")
        Get-WinUtilToggleStatus "WPFToggleExample" | Should -BeTrue
        Should -Invoke -CommandName Test-Path -Times 1 -Exactly
    }

    It "ignores the prefetched state when asked to bypass the cache" {
        $sync.ToggleStatusPrefetch = [hashtable]::Synchronized(@{ WPFToggleExample = $false })

        Get-WinUtilToggleStatus "WPFToggleExample" -BypassCache | Should -BeTrue
        $sync.ToggleStatusPrefetch.ContainsKey("WPFToggleExample") | Should -BeTrue
    }

    It "waits while a tab is being built and asks again shortly, without starting the worker" {
        function Invoke-WPFRunspace { param($ScriptBlock, $ArgumentList, $ParameterList) $null = $ScriptBlock, $ArgumentList, $ParameterList  }
        function Invoke-WinUtilWhenIdle { param([scriptblock]$Callback, $Argument, [int]$DelayMilliseconds) $null = $Callback, $Argument, $DelayMilliseconds  }
        Mock Invoke-WPFRunspace { }
        Mock Invoke-WinUtilWhenIdle { }
        $sync.TabBuildState = @{ Install = 'Building' }

        Start-WinUtilToggleStatusPrefetch -AfterTabBuilds

        Should -Invoke -CommandName Invoke-WPFRunspace -Times 0 -Exactly
        Should -Invoke -CommandName Invoke-WinUtilWhenIdle -Times 1 -Exactly -ParameterFilter { $DelayMilliseconds -eq 250 }
        $sync.ToggleStatusPrefetchStarted | Should -BeNullOrEmpty
    }

    It "stops asking after 40 waits instead of polling for as long as a build lasts" {
        function Invoke-WPFRunspace { param($ScriptBlock, $ArgumentList, $ParameterList) $null = $ScriptBlock, $ArgumentList, $ParameterList  }
        function Invoke-WinUtilWhenIdle { param([scriptblock]$Callback, $Argument, [int]$DelayMilliseconds) $null = $Callback, $Argument, $DelayMilliseconds  }
        Mock Invoke-WPFRunspace { }
        Mock Invoke-WinUtilWhenIdle { }
        $sync.TabBuildState = @{ Install = 'Building' }
        $sync.ToggleStatusPrefetchWaits = 40

        Start-WinUtilToggleStatusPrefetch -AfterTabBuilds

        Should -Invoke -CommandName Invoke-WinUtilWhenIdle -Times 0 -Exactly
        Should -Invoke -CommandName Invoke-WPFRunspace -Times 0 -Exactly
    }

    It "starts once no tab is building, only once, and not at all when the Tweaks tab exists" {
        function Invoke-WPFRunspace { param($ScriptBlock, $ArgumentList, $ParameterList) $null = $ScriptBlock, $ArgumentList, $ParameterList  }
        Mock Invoke-WPFRunspace { }
        $sync.TabBuildState = @{ Install = 'Ready' }

        Start-WinUtilToggleStatusPrefetch -AfterTabBuilds
        Start-WinUtilToggleStatusPrefetch -AfterTabBuilds
        Should -Invoke -CommandName Invoke-WPFRunspace -Times 1 -Exactly

        $sync.ToggleStatusPrefetchStarted = $null
        $sync.InitializedTabs = @{ Tweaks = $true }
        Start-WinUtilToggleStatusPrefetch -AfterTabBuilds
        Should -Invoke -CommandName Invoke-WPFRunspace -Times 1 -Exactly
    }

    It "hands only the toggles to the worker, which publishes states read past the cache" {
        $script:captured = $null
        function Invoke-WPFRunspace { param($ScriptBlock, $ArgumentList, $ParameterList) $null = $ScriptBlock, $ArgumentList, $ParameterList  }
        Mock Invoke-WPFRunspace { $script:captured = @{ ScriptBlock = $ScriptBlock; ParameterList = $ParameterList } }
        Start-WinUtilToggleStatusPrefetch

        $pair = @($script:captured.ParameterList)[0]
        $pair[0] | Should -Be "ToggleKeys"
        @($pair[1]) | Should -Be @("WPFToggleExample")

        # The worker body, run here: it must not touch the interface cache
        Mock Get-WinUtilToggleStatus { $true } -ParameterFilter { $BypassCache }
        & $script:captured.ScriptBlock -ToggleKeys $pair[1]
        Should -Invoke -CommandName Get-WinUtilToggleStatus -Times 1 -Exactly -ParameterFilter { $BypassCache }
        $sync.ToggleStatusPrefetch["WPFToggleExample"] | Should -BeTrue
        $sync.ContainsKey("ToggleStatusCache") | Should -BeFalse
    }
}
