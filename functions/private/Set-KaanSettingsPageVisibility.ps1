function Set-KaanSettingsPageVisibility {
    <#
    .SYNOPSIS
        Manages Windows SettingsPageVisibility policy tokens safely (hide: / showonly:).
    .DESCRIPTION
        Parses and merges semicolon-separated tokens in SettingsPageVisibility using
        OrdinalIgnoreCase matching. Never writes the invalid 'show:' verb, removes the
        SettingsPageVisibility property when the hide list becomes empty, and cleans up
        legacy HKCU 'show:home' entries when managing 'home'.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Page,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Hide', 'Show')]
        [string]$Action,

        [ValidateSet('HKLM', 'HKCU')]
        [string]$Scope = 'HKLM',

        [switch]$DryRun
    )

    $normalizedPage = $Page.Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($normalizedPage)) {
        return $false
    }

    $syncState = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    $isDryRun = [bool]$DryRun -or ($null -ne $syncState -and ($syncState -is [System.Collections.IDictionary]) -and $syncState.Contains('DryRun') -and $syncState['DryRun'] -eq $true)
    $logCmd = Get-Command -Name 'Write-KaanUiLog' -ErrorAction SilentlyContinue

    $targetPath = if ($Scope -eq 'HKLM') {
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer'
    } else {
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
    }
    $valueName = 'SettingsPageVisibility'

    $hkcuHandled = $false
    if ($Scope -eq 'HKLM') {
        $hkcuPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
        $hkcuProps = Get-ItemProperty -LiteralPath $hkcuPath -ErrorAction SilentlyContinue
        $hkcuRaw = if ($null -ne $hkcuProps -and $null -ne $hkcuProps.PSObject.Properties[$valueName]) {
            [string]$hkcuProps.PSObject.Properties[$valueName].Value
        } else {
            ''
        }
        $hkcuTrimmed = $hkcuRaw.Trim()

        # Clean up legacy invalid HKCU "show:home" when managing 'home' on HKLM
        if ([string]::Equals($normalizedPage, 'home', [System.StringComparison]::OrdinalIgnoreCase) -and
            -not [string]::IsNullOrWhiteSpace($hkcuTrimmed) -and
            $hkcuTrimmed.StartsWith('show:', [System.StringComparison]::OrdinalIgnoreCase)) {
            $hkcuHandled = $true
            if ($isDryRun) {
                if ($logCmd) {
                    & $logCmd -Level 'INFO' -Component 'SettingsVisibility' -Message "[DRY-RUN] Legacy HKCU SettingsPageVisibility ('$hkcuRaw') will be removed."
                }
            } else {
                Remove-ItemProperty -LiteralPath $hkcuPath -Name $valueName -Force -ErrorAction SilentlyContinue
                if ($logCmd) {
                    & $logCmd -Level 'INFO' -Component 'SettingsVisibility' -Message "Removed legacy invalid HKCU SettingsPageVisibility ('$hkcuRaw')."
                }
            }
        } elseif ($Action -eq 'Show' -and
            -not [string]::IsNullOrWhiteSpace($hkcuTrimmed) -and
            $hkcuTrimmed.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase)) {
            # Symmetrically strip $normalizedPage from HKCU hide: list when un-hiding via HKLM scope
            $hkcuTokens = [System.Collections.Generic.List[string]]::new()
            $hkcuSeen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $hkcuFound = $false
            foreach ($part in ($hkcuTrimmed.Substring(5) -split ';')) {
                $t = $part.Trim().ToLowerInvariant()
                if (-not [string]::IsNullOrWhiteSpace($t)) {
                    if ([string]::Equals($t, $normalizedPage, [System.StringComparison]::OrdinalIgnoreCase)) {
                        $hkcuFound = $true
                    } elseif ($hkcuSeen.Add($t)) {
                        $hkcuTokens.Add($t)
                    }
                }
            }
            if ($hkcuFound) {
                $hkcuHandled = $true
                if ($hkcuTokens.Count -eq 0) {
                    if ($isDryRun) {
                        if ($logCmd) {
                            & $logCmd -Level 'INFO' -Component 'SettingsVisibility' -Message "[DRY-RUN] SettingsPageVisibility ($hkcuPath): remove property (page '$normalizedPage' -> Show)."
                        }
                    } else {
                        Remove-ItemProperty -LiteralPath $hkcuPath -Name $valueName -Force -ErrorAction SilentlyContinue
                        if ($logCmd) {
                            & $logCmd -Level 'SUCCESS' -Component 'SettingsVisibility' -Message "Removed $hkcuPath\$valueName (Settings page '$normalizedPage' shown)."
                        }
                    }
                } else {
                    $hkcuNewValue = 'hide:' + ($hkcuTokens -join ';')
                    if ($isDryRun) {
                        if ($logCmd) {
                            & $logCmd -Level 'INFO' -Component 'SettingsVisibility' -Message "[DRY-RUN] SettingsPageVisibility ($hkcuPath): '$hkcuTrimmed' -> '$hkcuNewValue'."
                        }
                    } else {
                        Set-ItemProperty -LiteralPath $hkcuPath -Name $valueName -Type String -Value $hkcuNewValue -Force -ErrorAction Stop
                        if ($logCmd) {
                            & $logCmd -Level 'SUCCESS' -Component 'SettingsVisibility' -Message "Updated ${hkcuPath}\${valueName} = '$hkcuNewValue'."
                        }
                    }
                }
            }
        }
    }

    $props = Get-ItemProperty -LiteralPath $targetPath -ErrorAction SilentlyContinue
    $rawValue = if ($null -ne $props -and $null -ne $props.PSObject.Properties[$valueName]) {
        [string]$props.PSObject.Properties[$valueName].Value
    } else {
        ''
    }
    $trimmed = $rawValue.Trim()

    $mode = 'none'
    $tokens = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    if ($trimmed.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase)) {
        $mode = 'hide'
        foreach ($part in ($trimmed.Substring(5) -split ';')) {
            $t = $part.Trim().ToLowerInvariant()
            if (-not [string]::IsNullOrWhiteSpace($t) -and $seen.Add($t)) {
                $tokens.Add($t)
            }
        }
    } elseif ($trimmed.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
        $mode = 'showonly'
        foreach ($part in ($trimmed.Substring(9) -split ';')) {
            $t = $part.Trim().ToLowerInvariant()
            if (-not [string]::IsNullOrWhiteSpace($t) -and $seen.Add($t)) {
                $tokens.Add($t)
            }
        }
    }

    $operation = 'None'
    $newValue = $null

    if ($mode -eq 'showonly') {
        if ($Action -eq 'Hide') {
            $remaining = [System.Collections.Generic.List[string]]::new()
            foreach ($t in $tokens) {
                if (-not [string]::Equals($t, $normalizedPage, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $remaining.Add($t)
                }
            }
            if ($remaining.Count -eq 0) {
                if ($logCmd) {
                    & $logCmd -Level 'WARN' -Component 'SettingsVisibility' -Message "SettingsPageVisibility showonly list cannot be empty; keeping current policy to avoid hiding all Settings pages."
                }
                return $true
            }
            $operation = 'Set'
            $newValue = 'showonly:' + ($remaining -join ';')
        } else {
            if ($seen.Add($normalizedPage)) {
                $tokens.Add($normalizedPage)
            }
            $operation = 'Set'
            $newValue = 'showonly:' + ($tokens -join ';')
        }
    } else {
        if ($Action -eq 'Hide') {
            if ($seen.Add($normalizedPage)) {
                $tokens.Add($normalizedPage)
            }
            $operation = 'Set'
            $newValue = 'hide:' + ($tokens -join ';')
        } else {
            $remaining = [System.Collections.Generic.List[string]]::new()
            foreach ($t in $tokens) {
                if (-not [string]::Equals($t, $normalizedPage, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $remaining.Add($t)
                }
            }
            if ($remaining.Count -eq 0) {
                if (-not [string]::IsNullOrWhiteSpace($trimmed)) {
                    $operation = 'Remove'
                }
            } else {
                $operation = 'Set'
                $newValue = 'hide:' + ($remaining -join ';')
            }
        }
    }

    if ($operation -eq 'None') {
        if ($isDryRun -and $logCmd -and -not $hkcuHandled) {
            & $logCmd -Level 'INFO' -Component 'SettingsVisibility' -Message "[DRY-RUN] SettingsPageVisibility ($targetPath): no change needed for $Action '$normalizedPage'."
        }
        return $true
    }

    if ($isDryRun) {
        if ($logCmd) {
            if ($operation -eq 'Remove') {
                & $logCmd -Level 'INFO' -Component 'SettingsVisibility' -Message "[DRY-RUN] SettingsPageVisibility ($targetPath): remove property (page '$normalizedPage' -> $Action)."
            } else {
                & $logCmd -Level 'INFO' -Component 'SettingsVisibility' -Message "[DRY-RUN] SettingsPageVisibility ($targetPath): '$trimmed' -> '$newValue'."
            }
        }
        return $true
    }

    if ($operation -eq 'Remove') {
        Remove-ItemProperty -LiteralPath $targetPath -Name $valueName -Force -ErrorAction Stop
        if ($logCmd) {
            & $logCmd -Level 'SUCCESS' -Component 'SettingsVisibility' -Message "Removed $targetPath\$valueName (Settings page '$normalizedPage' shown)."
        }
    } else {
        if (-not (Test-Path -LiteralPath $targetPath)) {
            $null = New-Item -Path $targetPath -Force -ErrorAction Stop
        }
        Set-ItemProperty -LiteralPath $targetPath -Name $valueName -Type String -Value $newValue -Force -ErrorAction Stop
        if ($logCmd) {
            & $logCmd -Level 'SUCCESS' -Component 'SettingsVisibility' -Message "Updated ${targetPath}\${valueName} = '$newValue'."
        }
    }

    return $true
}

function Test-KaanSettingsPageHidden {
    <#
    .SYNOPSIS
        Returns $true if the specified Windows Settings page is hidden by SettingsPageVisibility.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Page,

        [switch]$StopOnReadError
    )

    $normalizedPage = $Page.Trim().ToLowerInvariant()
    if ([string]::IsNullOrWhiteSpace($normalizedPage)) {
        return $false
    }

    $readErrorAction = if ($StopOnReadError) { 'Stop' } else { 'SilentlyContinue' }
    $valueName = 'SettingsPageVisibility'

    $readPolicyValue = {
        param([string]$Path)
        if (-not (Test-Path -LiteralPath $Path -ErrorAction $readErrorAction)) {
            return $null
        }
        $props = Get-ItemProperty -LiteralPath $Path -ErrorAction $readErrorAction
        if ($null -ne $props -and $null -ne $props.PSObject.Properties[$valueName]) {
            return [string]$props.PSObject.Properties[$valueName].Value
        }
        return $null
    }

    $activePolicy = $null
    $hklmVal = & $readPolicyValue 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer'
    if (-not [string]::IsNullOrWhiteSpace($hklmVal)) {
        $t = $hklmVal.Trim()
        if ($t.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase) -or
            $t.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
            $activePolicy = $t
        }
    }

    if ($null -eq $activePolicy) {
        $hkcuVal = & $readPolicyValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
        if (-not [string]::IsNullOrWhiteSpace($hkcuVal)) {
            $t = $hkcuVal.Trim()
            if ($t.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase) -or
                $t.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
                $activePolicy = $t
            }
        }
    }

    if ($null -eq $activePolicy) {
        return $false
    }

    if ($activePolicy.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase)) {
        foreach ($part in ($activePolicy.Substring(5) -split ';')) {
            if ([string]::Equals($part.Trim(), $normalizedPage, [System.StringComparison]::OrdinalIgnoreCase)) {
                return $true
            }
        }
        return $false
    }

    if ($activePolicy.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
        foreach ($part in ($activePolicy.Substring(9) -split ';')) {
            if ([string]::Equals($part.Trim(), $normalizedPage, [System.StringComparison]::OrdinalIgnoreCase)) {
                return $false
            }
        }
        return $true
    }

    return $false
}
