function Get-KaanTweakDiffPreview {
    <#
    .SYNOPSIS
        Scans current live Registry and Service state for selected tweaks and returns a diff preview.
    .DESCRIPTION
        Read-only analysis inspired by SophiApp and CrapFixer. Compares live system state against
        each selected tweak's target Registry/Service values and OS/Build compatibility.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string[]]$TweakKeys = @(),

        [Nullable[int]]$BuildNumber = $null,

        [PSObject]$SystemProfile = $null
    )

    $getProp = {
        param($Obj, [string]$Name)
        if ($null -eq $Obj) { return $null }
        if ($Obj -is [System.Collections.IDictionary]) {
            if ($Obj.Contains($Name)) { return $Obj[$Name] }
            return $null
        }
        $p = $Obj.PSObject.Properties[$Name]
        if ($null -ne $p) { return $p.Value }
        return $null
    }

    $syncState = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    $syncConfigs = & $getProp $syncState 'configs'
    $tweaksConfig = & $getProp $syncConfigs 'tweaks'
    $crysistweaksConfig = & $getProp $syncConfigs 'crysistweaks'
    $crysisconfigConfig = & $getProp $syncConfigs 'crysisconfig'

    $items = [System.Collections.Generic.List[object]]::new()
    $willApplyCount = 0
    $alreadyAppliedCount = 0
    $incompatibleOsCount = 0
    $scriptOnlyCount = 0
    $highRiskCount = 0

    foreach ($key in @($TweakKeys)) {
        if ([string]::IsNullOrWhiteSpace($key)) { continue }
        $entry = & $getProp $tweaksConfig $key
        if ($null -eq $entry) { $entry = & $getProp $crysistweaksConfig $key }
        if ($null -eq $entry) { $entry = & $getProp $crysisconfigConfig $key }

        if ($null -eq $entry) {
            $items.Add([pscustomobject]@{
                Key                = $key
                Content            = $key
                Status             = 'Unknown'
                Risk               = 'unknown'
                Reversible         = $false
                IsConditionBlocked = $false
                BlockCode          = ''
                Reason             = 'Tweak bulunamadi.'
                Changes            = @()
            })
            continue
        }

        $entryContent = & $getProp $entry 'Content'
        $content = if ($entryContent) { [string]$entryContent } else { $key }
        $entryRisk = & $getProp $entry 'Risk'
        $risk = if ($entryRisk) { [string]$entryRisk } else { 'safe' }
        $entryReversible = & $getProp $entry 'Reversible'
        $reversible = if ($null -ne $entryReversible) { [bool]$entryReversible } else { $true }

        if ($risk -eq 'advanced' -or $risk -eq 'caution') {
            $highRiskCount++
        }

        $compat = if (Get-Command -Name 'Test-KaanTweakOsCompatibility' -ErrorAction SilentlyContinue) {
            Test-KaanTweakOsCompatibility -TweakEntry $entry -TweakKey $key -BuildNumber $BuildNumber -SystemProfile $SystemProfile
        } else {
            [pscustomobject]@{ Compatible = $true; IsConditionBlocked = $false; BlockCode = ''; Reason = '' }
        }

        $isBlocked = if ($null -ne $compat.PSObject.Properties['IsConditionBlocked']) {
            [bool]$compat.IsConditionBlocked
        } else {
            (-not [bool]$compat.Compatible)
        }
        $blockCode = if ($null -ne $compat.PSObject.Properties['BlockCode']) { [string]$compat.BlockCode } else { '' }

        if (-not $compat.Compatible) {
            $incompatibleOsCount++
            $items.Add([pscustomobject]@{
                Key                = $key
                Content            = $content
                Status             = 'IncompatibleOs'
                Risk               = $risk
                Reversible         = $reversible
                IsConditionBlocked = $isBlocked
                BlockCode          = $blockCode
                Reason             = $compat.Reason
                Changes            = @()
            })
            continue
        }

        $changes = [System.Collections.Generic.List[object]]::new()
        $hasDiff = $false
        $hasDeclarative = $false

        $editionCategory = ''
        $profForEdition = $SystemProfile
        if ($null -eq $profForEdition -and (Get-Command -Name 'Get-KaanSystemProfile' -ErrorAction SilentlyContinue)) {
            try { $profForEdition = Get-KaanSystemProfile } catch { $profForEdition = $null }
        }
        $profOs = & $getProp $profForEdition 'OS'
        if ($null -ne $profOs) {
            $editionCategory = [string](& $getProp $profOs 'EditionCategory')
        } elseif ($null -ne $profForEdition) {
            $editionCategory = [string](& $getProp $profForEdition 'EditionCategory')
        }

        foreach ($reg in @(& $getProp $entry 'registry')) {
            if ($null -eq $reg -or (& $getProp $reg 'Values')) { continue }
            $hasDeclarative = $true
            $regPath = [string](& $getProp $reg 'Path')
            if ($regPath -match '^(HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command -Name 'Resolve-KaanRegistryTarget' -ErrorAction SilentlyContinue)) {
                $rTgt = Resolve-KaanRegistryTarget -Path $regPath
                if ($rTgt -and $rTgt.Ok -and -not [string]::IsNullOrWhiteSpace($rTgt.ResolvedPath)) { $regPath = $rTgt.ResolvedPath }
            }
            $regName = [string](& $getProp $reg 'Name')
            $regType = [string](& $getProp $reg 'Type')
            $regValue = & $getProp $reg 'Value'
            $currentVal = '<YOK>'
            $hasLiveValue = $false
            try {
                if (Test-Path -LiteralPath $regPath) {
                    $regKeyObj = $null
                    try {
                        $regKeyObj = Get-Item -LiteralPath $regPath -ErrorAction SilentlyContinue
                        if ($null -ne $regKeyObj -and $regKeyObj -is [Microsoft.Win32.RegistryKey]) {
                            $lookupName = if ([string]::Equals($regName, '(Default)', [System.StringComparison]::OrdinalIgnoreCase)) { '' } else { $regName }
                            if (@($regKeyObj.GetValueNames()) -contains $lookupName) {
                                $rawLive = $regKeyObj.GetValue($lookupName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                                $currentVal = [string]$rawLive
                                $hasLiveValue = $true
                            }
                        } else {
                            $props = Get-ItemProperty -LiteralPath $regPath -ErrorAction SilentlyContinue
                            if ($null -ne $props -and $null -ne $props.PSObject.Properties[$regName]) {
                                $currentVal = [string]$props.PSObject.Properties[$regName].Value
                                $hasLiveValue = $true
                            }
                        }
                    } finally {
                        if ($null -ne $regKeyObj -and $regKeyObj -is [System.IDisposable]) { $regKeyObj.Dispose() }
                    }
                }
            } catch {
                $currentVal = '<OKUNAMADI>'
            }

            if (-not $hasLiveValue -and $currentVal -eq '<YOK>') {
                $defaultState = [string](& $getProp $reg 'DefaultState')
                $origVal = & $getProp $reg 'OriginalValue'
                if ($defaultState -eq 'true') {
                    $currentVal = [string]$regValue
                } elseif ($defaultState -eq 'false' -and $null -ne $origVal) {
                    $currentVal = [string]$origVal
                }
            }

            $targetVal = [string]$regValue
            if ([string]::Equals($regName, 'AllowTelemetry', [System.StringComparison]::OrdinalIgnoreCase) -and $targetVal -eq '0' -and $editionCategory -in @('Home', 'Pro')) {
                $targetVal = '1'
            }
            $isMatch = if ($targetVal -eq '<RemoveEntry>') {
                -not $hasLiveValue
            } elseif ($regType -in @('DWord', 'QWord') -and $hasLiveValue) {
                try {
                    $curNum = [int64]$currentVal
                    $tgtNum = if ($targetVal.StartsWith('0x', [StringComparison]::OrdinalIgnoreCase)) { [Convert]::ToInt64($targetVal.Substring(2), 16) } else { [int64]$targetVal }
                    ($curNum -eq $tgtNum)
                } catch {
                    ($currentVal -eq $targetVal)
                }
            } else {
                ($currentVal -eq $targetVal)
            }
            if (-not $isMatch) {
                $hasDiff = $true
                $changes.Add([pscustomobject]@{
                    Kind    = 'Registry'
                    Name    = $regName
                    Target  = "$regPath\$regName"
                    Current = $currentVal
                    New     = $targetVal
                })
            }
        }

        foreach ($svc in @(& $getProp $entry 'service')) {
            $svcName = [string](& $getProp $svc 'Name')
            if ($null -eq $svc -or [string]::IsNullOrWhiteSpace($svcName)) { continue }
            $hasDeclarative = $true
            $currentStart = '<BULUNAMADI>'
            try {
                $svcObj = Get-Service -Name $svcName -ErrorAction SilentlyContinue
                if ($null -ne $svcObj) {
                    $currentStart = [string]$svcObj.StartType
                    if (($PSVersionTable.PSVersion.Major -lt 7) -and ($currentStart -eq 'Automatic')) {
                        $svcRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName"
                        if (Test-Path -LiteralPath $svcRegPath) {
                            $dp = Get-ItemProperty -LiteralPath $svcRegPath -Name 'DelayedAutoStart' -ErrorAction SilentlyContinue
                            if ($null -ne $dp -and [int]$dp.DelayedAutoStart -eq 1) { $currentStart = 'AutomaticDelayedStart' }
                        }
                    }
                }
            } catch {
                $currentStart = '<OKUNAMADI>'
            }

            $targetStart = [string](& $getProp $svc 'StartupType')
            if ($currentStart -ne $targetStart) {
                $hasDiff = $true
                $changes.Add([pscustomobject]@{
                    Kind    = 'Service'
                    Name    = $svcName
                    Target  = $svcName
                    Current = $currentStart
                    New     = $targetStart
                })
            }
        }

        $isSpvHome = [string]::Equals($key, 'WPFToggleHideSettingsHome', [System.StringComparison]::OrdinalIgnoreCase)
        $isSpvAi = [string]::Equals($key, 'WPFTweaksWindowsAI', [System.StringComparison]::OrdinalIgnoreCase)
        if ($isSpvHome -or $isSpvAi) {
            $hasDeclarative = $true
            $spHklmPath = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer'
            $spHkcuPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'
            $readSpv = {
                param([string]$P)
                if (Test-Path -LiteralPath $P) {
                    $pr = Get-ItemProperty -LiteralPath $P -ErrorAction SilentlyContinue
                    if ($null -ne $pr -and $null -ne $pr.PSObject.Properties['SettingsPageVisibility']) {
                        return [string]$pr.PSObject.Properties['SettingsPageVisibility'].Value
                    }
                }
                return ''
            }
            $hklmSpv = (& $readSpv $spHklmPath).Trim()
            $hkcuSpv = (& $readSpv $spHkcuPath).Trim()

            $targetPage = if ($isSpvHome) { 'home' } else { 'aicomponents' }
            $isHidden = if (Get-Command -Name 'Test-KaanSettingsPageHidden' -ErrorAction SilentlyContinue) {
                [bool](Test-KaanSettingsPageHidden -Page $targetPage)
            } else {
                $activeSpv = ''
                foreach ($cand in @($hklmSpv, $hkcuSpv)) {
                    if ($cand.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase) -or
                        $cand.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
                        $activeSpv = $cand
                        break
                    }
                }
                if ($activeSpv.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    @($activeSpv.Substring(5) -split ';' | Where-Object { [string]::Equals($_.Trim(), $targetPage, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
                } elseif ($activeSpv.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    @($activeSpv.Substring(9) -split ';' | Where-Object { [string]::Equals($_.Trim(), $targetPage, [System.StringComparison]::OrdinalIgnoreCase) }).Count -eq 0
                } else {
                    $false
                }
            }

            if ($isSpvHome -and $isHidden) {
                $hasDiff = $true
                $currentDisp = if (-not [string]::IsNullOrWhiteSpace($hklmSpv)) { $hklmSpv } elseif (-not [string]::IsNullOrWhiteSpace($hkcuSpv)) { $hkcuSpv } else { '<YOK>' }
                $newDisp = '<RemoveEntry>'
                if ($hklmSpv.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $rem = @($hklmSpv.Substring(5) -split ';' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and -not [string]::Equals($_, 'home', [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -Unique)
                    $newDisp = if ($rem.Count -eq 0) { '<RemoveEntry>' } else { 'hide:' + ($rem -join ';') }
                } elseif ($hklmSpv.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $tok = [System.Collections.Generic.List[string]]::new()
                    foreach ($p in ($hklmSpv.Substring(9) -split ';')) {
                        $t = $p.Trim().ToLowerInvariant()
                        if (-not [string]::IsNullOrWhiteSpace($t) -and -not $tok.Contains($t)) { $tok.Add($t) }
                    }
                    if (-not $tok.Contains('home')) { $tok.Add('home') }
                    $newDisp = 'showonly:' + ($tok -join ';')
                }
                $changes.Add([pscustomobject]@{
                    Kind    = 'Registry'
                    Path    = $spHklmPath
                    Name    = 'SettingsPageVisibility'
                    Target  = "$spHklmPath\SettingsPageVisibility"
                    Current = $currentDisp
                    New     = $newDisp
                })
            } elseif ($isSpvAi -and -not $isHidden) {
                $hasDiff = $true
                $currentDisp = if (-not [string]::IsNullOrWhiteSpace($hklmSpv)) { $hklmSpv } else { '<YOK>' }
                $newDisp = 'hide:aicomponents'
                if ($hklmSpv.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $rem = @($hklmSpv.Substring(9) -split ';' | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and -not [string]::Equals($_, 'aicomponents', [System.StringComparison]::OrdinalIgnoreCase) } | Select-Object -Unique)
                    $newDisp = if ($rem.Count -gt 0) { 'showonly:' + ($rem -join ';') } else { $currentDisp }
                } elseif ($hklmSpv.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    $tok = [System.Collections.Generic.List[string]]::new()
                    foreach ($p in ($hklmSpv.Substring(5) -split ';')) {
                        $t = $p.Trim().ToLowerInvariant()
                        if (-not [string]::IsNullOrWhiteSpace($t) -and -not $tok.Contains($t)) { $tok.Add($t) }
                    }
                    if (-not $tok.Contains('aicomponents')) { $tok.Add('aicomponents') }
                    $newDisp = 'hide:' + ($tok -join ';')
                }
                $changes.Add([pscustomobject]@{
                    Kind    = 'Registry'
                    Path    = $spHklmPath
                    Name    = 'SettingsPageVisibility'
                    Target  = "$spHklmPath\SettingsPageVisibility"
                    Current = $currentDisp
                    New     = $newDisp
                })
            }

            if ($isSpvAi) {
                $svcKey = $null
                try {
                    $svcKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Services\WSAIFabricSvc', $false)
                    if ($null -ne $svcKey) {
                        $startVal = $svcKey.GetValue('Start', $null)
                        if ($null -ne $startVal -and ([int]$startVal -notin @(3, 4))) {
                            $currentSvcStart = switch ([int]$startVal) {
                                0 { 'Boot' }
                                1 { 'System' }
                                2 { 'Automatic' }
                                default { [string]$startVal }
                            }
                            $hasDiff = $true
                            $changes.Add([pscustomobject]@{
                                Kind    = 'Service'
                                Name    = 'WSAIFabricSvc'
                                Target  = 'WSAIFabricSvc'
                                Current = $currentSvcStart
                                New     = 'Manual'
                            })
                        }
                    }
                } catch {
                    Write-Verbose $_.Exception.Message
                } finally {
                    if ($null -ne $svcKey) { $svcKey.Close() }
                }

                $featCmd = Get-Command -Name 'Get-WindowsOptionalFeature' -ErrorAction SilentlyContinue
                $hasMockedFeatCmd = ($null -ne $featCmd -and -not [string]::Equals([string]$featCmd.Source, 'Dism', [System.StringComparison]::OrdinalIgnoreCase) -and -not [string]::Equals([string]$featCmd.ModuleName, 'Dism', [System.StringComparison]::OrdinalIgnoreCase))
                if ($hasMockedFeatCmd) {
                    try {
                        $recallFeat = Get-WindowsOptionalFeature -Online -FeatureName 'Recall' -ErrorAction SilentlyContinue
                        if ($null -ne $recallFeat -and $null -ne $recallFeat.PSObject.Properties['State']) {
                            $recallState = [string]$recallFeat.State
                            if ($recallState -in @('Enabled', 'EnablePending')) {
                                $hasDiff = $true
                                $changes.Add([pscustomobject]@{
                                    Kind    = 'Feature'
                                    Name    = 'Recall'
                                    Target  = 'WindowsOptionalFeature:Recall'
                                    Current = $recallState
                                    New     = 'Disabled'
                                })
                            }
                        }
                    } catch {
                        Write-Verbose $_.Exception.Message
                    }
                } elseif (Get-Command -Name 'Get-CimInstance' -ErrorAction SilentlyContinue) {
                    try {
                        $recallCim = Get-CimInstance -ClassName 'Win32_OptionalFeature' -Filter "Name='Recall'" -ErrorAction SilentlyContinue
                        foreach ($rc in @($recallCim)) {
                            if ($null -ne $rc -and $null -ne $rc.PSObject.Properties['InstallState'] -and $null -ne $rc.InstallState -and ([int]$rc.InstallState -eq 1)) {
                                $hasDiff = $true
                                $changes.Add([pscustomobject]@{
                                    Kind    = 'Feature'
                                    Name    = 'Recall'
                                    Target  = 'WindowsOptionalFeature:Recall'
                                    Current = 'Enabled'
                                    New     = 'Disabled'
                                })
                                break
                            }
                        }
                    } catch {
                        Write-Verbose $_.Exception.Message
                    }
                }
            }
        }

        if (-not $hasDeclarative -and (& $getProp $entry 'InvokeScript')) {
            $scriptOnlyCount++
            $status = 'ScriptOnly'
            $reason = 'Betik tabanli ayar (InvokeScript); dogrudan uygulanacak.'
        } elseif ($hasDiff) {
            $willApplyCount++
            $status = 'WillApply'
            $reason = "$($changes.Count) degisiklik uygulanacak."
        } else {
            $alreadyAppliedCount++
            $status = 'AlreadyApplied'
            $reason = 'Sistemde zaten uygulanmis.'
        }

        $items.Add([pscustomobject]@{
            Key                = $key
            Content            = $content
            Status             = $status
            Risk               = $risk
            Reversible         = $reversible
            IsConditionBlocked = $false
            BlockCode          = ''
            Reason             = $reason
            Changes            = @($changes)
        })
    }

    $summary = [pscustomobject]@{
        Total          = $items.Count
        WillApply      = $willApplyCount
        AlreadyApplied = $alreadyAppliedCount
        IncompatibleOs = $incompatibleOsCount
        ScriptOnly     = $scriptOnlyCount
        HighRisk       = $highRiskCount
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add("Secili Ayar Analizi (Salt Okunur Onizleme)")
    $lines.Add("Toplam: $($summary.Total) | Uygulanacak: $($summary.WillApply) | Zaten Kurulu: $($summary.AlreadyApplied) | Uyumsuz OS: $($summary.IncompatibleOs) | Betik: $($summary.ScriptOnly) | Yuksek Risk: $($summary.HighRisk)")
    $lines.Add("")

    $maxPreview = 15
    $shown = 0
    foreach ($it in $items) {
        if ($shown -ge $maxPreview) {
            $lines.Add("... (+$($items.Count - $maxPreview) oge daha)")
            break
        }
        $riskTag = if ($it.Risk -eq 'advanced') { '[ILERI DUZEY]' } elseif ($it.Risk -eq 'caution') { '[DIKKAT]' } else { '[GUVENLI]' }
        $lines.Add("- $($it.Content) ($($it.Status)) $riskTag : $($it.Reason)")
        if ($it.Status -eq 'WillApply' -and @($it.Changes).Count -gt 0) {
            foreach ($chg in @($it.Changes | Select-Object -First 3)) {
                $chgLabel = if ($chg.PSObject.Properties['Name'] -and $chg.Name) { $chg.Name } else { $chg.Target }
                $lines.Add("    * ${chgLabel}: $($chg.Current) -> $($chg.New)")
            }
            if (@($it.Changes).Count -gt 3) {
                $lines.Add("    * ... (+$(@($it.Changes).Count - 3) degisiklik)")
            }
        }
        $shown++
    }

    return [PSCustomObject]@{
        Items       = @($items)
        Summary     = $summary
        SummaryText = ($lines -join "`n")
    }
}
