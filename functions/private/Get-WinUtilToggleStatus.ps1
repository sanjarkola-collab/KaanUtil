Function Get-WinUtilToggleStatus {
    param(
        $ToggleSwitch,
        [switch]$BypassCache,
        [switch]$StopOnReadError
    )

    $ToggleSwitchReg = $sync.configs.tweaks.$ToggleSwitch.registry

    if (-not $BypassCache) {
        if ($null -eq $sync.ToggleStatusCache) {
            $sync.ToggleStatusCache = @{}
        }

        if ($sync.ToggleStatusCache.ContainsKey($ToggleSwitch)) {
            return [bool]$sync.ToggleStatusCache[$ToggleSwitch]
        }

        # Read ahead on a worker thread (Start-WinUtilToggleStatusPrefetch). Taken once and moved
        # into the cache, so a state the cache dropped is never served from it a second time.
        $prefetch = $sync.ToggleStatusPrefetch
        if ($null -ne $prefetch -and $prefetch.ContainsKey($ToggleSwitch)) {
            $prefetched = [bool]$prefetch[$ToggleSwitch]
            $prefetch.Remove($ToggleSwitch)
            $sync.ToggleStatusCache[$ToggleSwitch] = $prefetched
            return $prefetched
        }
    }

    $readErrorAction = if ($StopOnReadError) { "Stop" } else { "Continue" }

    if ([string]::Equals([string]$ToggleSwitch, 'WPFToggleHideSettingsHome', [System.StringComparison]::OrdinalIgnoreCase)) {
        $isHomeHidden = $false
        if (Get-Command -Name 'Test-KaanSettingsPageHidden' -ErrorAction SilentlyContinue) {
            $isHomeHidden = Test-KaanSettingsPageHidden -Page 'home' -StopOnReadError:$StopOnReadError
        } else {
            $activePolicy = $null
            foreach ($spPath in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer')) {
                if (Test-Path -LiteralPath $spPath -ErrorAction $readErrorAction) {
                    $spProps = Get-ItemProperty -LiteralPath $spPath -ErrorAction $readErrorAction
                    if ($null -ne $spProps -and $null -ne $spProps.PSObject.Properties['SettingsPageVisibility']) {
                        $cand = [string]$spProps.PSObject.Properties['SettingsPageVisibility'].Value
                        if (-not [string]::IsNullOrWhiteSpace($cand)) {
                            $t = $cand.Trim()
                            if ($t.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase) -or
                                $t.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
                                $activePolicy = $t
                                break
                            }
                        }
                    }
                }
            }
            if ($null -ne $activePolicy) {
                if ($activePolicy.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    foreach ($part in ($activePolicy.Substring(5) -split ';')) {
                        if ([string]::Equals($part.Trim(), 'home', [System.StringComparison]::OrdinalIgnoreCase)) {
                            $isHomeHidden = $true
                            break
                        }
                    }
                } elseif ($activePolicy.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $isHomeHidden = $true
                    foreach ($part in ($activePolicy.Substring(9) -split ';')) {
                        if ([string]::Equals($part.Trim(), 'home', [System.StringComparison]::OrdinalIgnoreCase)) {
                            $isHomeHidden = $false
                            break
                        }
                    }
                }
            }
        }
        $toggleResult = (-not $isHomeHidden)
        if (-not $BypassCache) {
            $sync.ToggleStatusCache[$ToggleSwitch] = $toggleResult
        }
        return $toggleResult
    }

    $tpCmd = Get-Command -Name 'Test-Path' -ErrorAction SilentlyContinue
    $gipCmd = Get-Command -Name 'Get-ItemProperty' -ErrorAction SilentlyContinue
    $useDirectReg = ($null -ne $tpCmd -and $tpCmd.CommandType -eq 'Cmdlet') -and
                    ($null -ne $gipCmd -and $gipCmd.CommandType -eq 'Cmdlet')

    if (-not $useDirectReg -and -not (Get-PSDrive -Name HKU -ErrorAction SilentlyContinue)) {
        New-PSDrive -PSProvider Registry -Name HKU -Root HKEY_USERS -ErrorAction $readErrorAction | Out-Null
    }

    foreach ($regentry in $ToggleSwitchReg) {
        $regstate = $null
        if ($useDirectReg) {
            $rawPath = [string]$regentry.Path
            $hive = $null
            $subPath = $null
            if ($rawPath.StartsWith('HKLM:\', [System.StringComparison]::OrdinalIgnoreCase)) {
                $hive = [Microsoft.Win32.Registry]::LocalMachine
                $subPath = $rawPath.Substring(6)
            } elseif ($rawPath.StartsWith('HKCU:\', [System.StringComparison]::OrdinalIgnoreCase)) {
                $hive = [Microsoft.Win32.Registry]::CurrentUser
                $subPath = $rawPath.Substring(6)
            } elseif ($rawPath.StartsWith('HKU:\', [System.StringComparison]::OrdinalIgnoreCase)) {
                $hive = [Microsoft.Win32.Registry]::Users
                $subPath = $rawPath.Substring(5)
            } elseif ($rawPath.StartsWith('HKCR:\', [System.StringComparison]::OrdinalIgnoreCase)) {
                $hive = [Microsoft.Win32.Registry]::ClassesRoot
                $subPath = $rawPath.Substring(6)
            }
            if ($null -ne $hive) {
                $regKey = $null
                try {
                    $regKey = $hive.OpenSubKey($subPath, $false)
                    if ($null -ne $regKey) {
                        $regstate = $regKey.GetValue([string]$regentry.Name, $null)
                    }
                } catch {
                    if ($StopOnReadError) { throw }
                    $regstate = $null
                } finally {
                    if ($null -ne $regKey) { $regKey.Close() }
                }
            }
        } else {
            if (Test-Path $regentry.Path -ErrorAction $readErrorAction) {
                $regstate = (Get-ItemProperty -Path $regentry.Path -ErrorAction $readErrorAction).$($regentry.Name)
            }
        }

        if ($null -eq $regstate) {
            switch ([string]$regentry.DefaultState) {
                "true"  { $regstate = $regentry.Value }
                "false" { $regstate = $regentry.OriginalValue }
            }
        }

        if ($regstate -ne $regentry.Value) {
            if (-not $BypassCache) {
                $sync.ToggleStatusCache[$ToggleSwitch] = $false
            }
            return $false
        }
    }

    if (-not $BypassCache) {
        $sync.ToggleStatusCache[$ToggleSwitch] = $true
    }
    return $true
}
