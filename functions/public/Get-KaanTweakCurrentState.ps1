function Get-KaanTweakCurrentState {
    <#
    .SYNOPSIS
        Salt-okunur tarama (Scan-First) ile bir tweak girdisinin mevcut sistem durumunu dondurur.
    .DESCRIPTION
        Once Test-KaanTweakOsCompatibility ile uyumluluk kontrolu yapar ('Blocked').
        Bildirimsel registry/service hedefi olmayan betik veya el yapimi girdiler icin
        'Unknown' dondurur. Tum bildirimsel hedefler eslesiyorsa 'Applied', en az biri
        eslesmiyorsa veya ust anahtar yoksa 'NotApplied' dondurur. Hicbir yazma yapmaz.
    .PARAMETER TweakEntry
        config/tweaks.json veya crysistweaks.json icindeki tweak nesnesi.
    .PARAMETER TweakKey
        Opsiyonel tweak anahtar adi. TweakEntry verilmezse $sync.configs altindan cozulur.
    .PARAMETER SystemProfile
        Opsiyonel Get-KaanSystemProfile nesnesi; verilmezse otomatik cozulur.
    .OUTPUTS
        [string] 'Applied' | 'NotApplied' | 'Blocked' | 'Unknown'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Position = 0)]
        $TweakEntry = $null,

        [string]$TweakKey = "",

        [PSObject]$SystemProfile = $null,

        [switch]$SkipSlowCim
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

    $entry = $TweakEntry
    $syncState = if (Test-Path -LiteralPath 'variable:sync' -ErrorAction SilentlyContinue) { $sync } else { $null }
    $syncConfigs = & $getProp $syncState 'configs'
    if ($null -eq $entry -and -not [string]::IsNullOrWhiteSpace($TweakKey) -and $null -ne $syncConfigs) {
        foreach ($cfgName in @('tweaks', 'crysistweaks', 'crysisconfig')) {
            $cfg = & $getProp $syncConfigs $cfgName
            if ($null -ne $cfg) {
                $candidate = & $getProp $cfg $TweakKey
                if ($null -ne $candidate) {
                    $entry = $candidate
                    break
                }
            }
        }
    }

    if ($null -eq $entry) {
        return 'Unknown'
    }

    $resolvedProfile = $SystemProfile
    if ($null -eq $resolvedProfile -and (Test-Path -LiteralPath 'Function:\Get-KaanSystemProfile')) {
        try {
            $resolvedProfile = Get-KaanSystemProfile
        } catch {
            $resolvedProfile = $null
        }
    }

    if (Test-Path -LiteralPath 'Function:\Test-KaanTweakOsCompatibility') {
        try {
            $compat = Test-KaanTweakOsCompatibility -TweakEntry $entry -TweakKey $TweakKey -SystemProfile $resolvedProfile
            if ($null -ne $compat) {
                $isBlocked = if ($null -ne $compat.PSObject.Properties['IsConditionBlocked']) {
                    [bool]$compat.IsConditionBlocked
                } elseif ($null -ne $compat.PSObject.Properties['IsCompatible']) {
                    (-not [bool]$compat.IsCompatible)
                } elseif ($null -ne $compat.PSObject.Properties['Compatible']) {
                    (-not [bool]$compat.Compatible)
                } else {
                    $false
                }
                if ($isBlocked) {
                    return 'Blocked'
                }
            }
        } catch {
            Write-Verbose "Uyumluluk kontrolu hatasi ($TweakKey): $($_.Exception.Message)"
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($TweakKey) -and (Test-Path -LiteralPath 'Function:\Get-KaanCrysisHandWrittenKey')) {
        try {
            $handWritten = Get-KaanCrysisHandWrittenKey
            if ($null -ne $handWritten -and $handWritten.Contains($TweakKey)) {
                $rawRegs = @(& $getProp $entry 'registry' | Where-Object { $null -ne $_ -and $null -eq (& $getProp $_ 'Values') })
                $rawSvcs = @(& $getProp $entry 'service' | Where-Object { $null -ne $_ })
                if ($rawRegs.Count -eq 0 -and $rawSvcs.Count -eq 0) {
                    return 'Unknown'
                }
            }
        } catch {
            Write-Verbose $_.Exception.Message
        }
    }

    $regItems = @(& $getProp $entry 'registry' | Where-Object { $null -ne $_ -and $null -eq (& $getProp $_ 'Values') })
    $svcItems = @(& $getProp $entry 'service' | Where-Object { $null -ne $_ -and -not [string]::IsNullOrWhiteSpace([string](& $getProp $_ 'Name')) })

    if ($regItems.Count -eq 0 -and $svcItems.Count -eq 0) {
        $invokeText = (@(& $getProp $entry 'InvokeScript') -join "`n")
        $techTarget = [string](& $getProp $entry 'TechnicalTarget')
        $contentText = [string](& $getProp $entry 'Content')
        $regexOpts = [System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant

        $isSpecialHome = [string]::Equals($TweakKey, 'WPFToggleHideSettingsHome', [System.StringComparison]::OrdinalIgnoreCase) -or
            ([regex]::IsMatch($invokeText, "Set-KaanSettingsPageVisibility\b[^\r\n]*-Page\s+['""]?home['""]?", $regexOpts)) -or
            ([regex]::IsMatch($techTarget, 'SettingsPageVisibility\s*:\s*hide:home', $regexOpts)) -or
            ([string]::Equals($contentText.Trim(), "Ayarlar Ana Sayfas$([char]0x0131)", [System.StringComparison]::OrdinalIgnoreCase))

        $isSpecialAi = [string]::Equals($TweakKey, 'WPFTweaksWindowsAI', [System.StringComparison]::OrdinalIgnoreCase) -or
            ([regex]::IsMatch($invokeText, "Set-KaanSettingsPageVisibility\b[^\r\n]*-Page\s+['""]?aicomponents['""]?", $regexOpts)) -or
            ([regex]::IsMatch($techTarget, 'SettingsPageVisibility\s*\+\s*CoreAI', $regexOpts)) -or
            ([regex]::IsMatch($contentText.Trim(), '^Windows\s+AI\b', $regexOpts))
        if ($isSpecialHome -or $isSpecialAi) {
            $testPageHidden = {
                param([string]$PageName)
                if (Test-Path -LiteralPath 'Function:\Test-KaanSettingsPageHidden') {
                    return [bool](Test-KaanSettingsPageHidden -Page $PageName)
                }
                $targetPage = $PageName.Trim().ToLowerInvariant()
                $activePolicy = $null
                foreach ($spPath in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer', 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer')) {
                    if (Test-Path -LiteralPath $spPath) {
                        $spProps = Get-ItemProperty -LiteralPath $spPath -ErrorAction SilentlyContinue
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
                if ($null -eq $activePolicy) { return $false }
                if ($activePolicy.StartsWith('hide:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    foreach ($part in ($activePolicy.Substring(5) -split ';')) {
                        if ([string]::Equals($part.Trim(), $targetPage, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
                    }
                    return $false
                }
                if ($activePolicy.StartsWith('showonly:', [System.StringComparison]::OrdinalIgnoreCase)) {
                    foreach ($part in ($activePolicy.Substring(9) -split ';')) {
                        if ([string]::Equals($part.Trim(), $targetPage, [System.StringComparison]::OrdinalIgnoreCase)) { return $false }
                    }
                    return $true
                }
                return $false
            }

            if ($isSpecialHome) {
                $isHomeHidden = & $testPageHidden 'home'
                if (-not $isHomeHidden) { return 'Applied' }
                return 'NotApplied'
            }

            if ($isSpecialAi) {
                $isAiHidden = & $testPageHidden 'aicomponents'
                if (-not $isAiHidden) { return 'NotApplied' }

                # Verify WSAIFabricSvc if present on this build
                $svcKey = $null
                try {
                    $svcKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Services\WSAIFabricSvc', $false)
                    if ($null -ne $svcKey) {
                        $startVal = $svcKey.GetValue('Start', $null)
                        if ($null -ne $startVal -and ([int]$startVal -notin @(3, 4))) {
                            return 'NotApplied'
                        }
                    }
                } catch {
                    Write-Verbose $_.Exception.Message
                } finally {
                    if ($null -ne $svcKey) { $svcKey.Close() }
                }

                # Verify Recall optional feature if present and queryable (avoid loading Dism module via Get-Command unless mocked as a Function)
                $hasMockedFeatCmd = $false
                if (Test-Path -LiteralPath 'Function:\Get-WindowsOptionalFeature') {
                    $featCmd = Get-Command -Name 'Get-WindowsOptionalFeature' -CommandType Function -ErrorAction SilentlyContinue
                    $hasMockedFeatCmd = ($null -ne $featCmd -and -not [string]::Equals([string]$featCmd.Source, 'Dism', [System.StringComparison]::OrdinalIgnoreCase) -and -not [string]::Equals([string]$featCmd.ModuleName, 'Dism', [System.StringComparison]::OrdinalIgnoreCase))
                }
                if ($hasMockedFeatCmd) {
                    try {
                        $recallFeat = Get-WindowsOptionalFeature -Online -FeatureName 'Recall' -ErrorAction SilentlyContinue
                        if ($null -ne $recallFeat -and $null -ne $recallFeat.PSObject.Properties['State'] -and [string]$recallFeat.State -in @('Enabled', 'EnablePending')) {
                            return 'NotApplied'
                        }
                    } catch {
                        Write-Verbose $_.Exception.Message
                    }
                } else {
                    # Fast CBS OptionalFeatures registry probe first (avoids 3-4s Win32_OptionalFeature CIM scan on UI thread)
                    $cbsRecallChecked = $false
                    $cbsKey = $null
                    try {
                        $cbsKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\Notifications\OptionalFeatures\Recall', $false)
                        if ($null -ne $cbsKey) {
                            $selVal = $cbsKey.GetValue('Selection', $null)
                            if ($null -ne $selVal) {
                                $cbsRecallChecked = $true
                                if ([int]$selVal -eq 1) {
                                    return 'NotApplied'
                                }
                            }
                        }
                    } catch {
                        Write-Verbose $_.Exception.Message
                    } finally {
                        if ($null -ne $cbsKey) { $cbsKey.Close() }
                    }
                    if (-not $cbsRecallChecked) {
                        $recallPolicyKey = $null
                        try {
                            $recallPolicyKey = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Policies\Microsoft\Windows\WindowsAI', $false)
                            if ($null -ne $recallPolicyKey) {
                                $allowRec = $recallPolicyKey.GetValue('AllowRecallEnablement', $null)
                                if ($null -ne $allowRec -and [int]$allowRec -eq 0) {
                                    $cbsRecallChecked = $true
                                }
                            }
                        } catch {
                            Write-Verbose $_.Exception.Message
                        } finally {
                            if ($null -ne $recallPolicyKey) { $recallPolicyKey.Close() }
                        }
                    }
                    if (-not $SkipSlowCim -and -not $cbsRecallChecked -and (Get-Command -Name 'Get-CimInstance' -CommandType Cmdlet,Function -ErrorAction SilentlyContinue)) {
                        try {
                            $recallCim = Get-CimInstance -ClassName 'Win32_OptionalFeature' -Filter "Name='Recall'" -ErrorAction SilentlyContinue
                            foreach ($rc in @($recallCim)) {
                                if ($null -ne $rc -and $null -ne $rc.PSObject.Properties['InstallState'] -and $null -ne $rc.InstallState -and ([int]$rc.InstallState -eq 1)) {
                                    return 'NotApplied'
                                }
                            }
                        } catch {
                            Write-Verbose $_.Exception.Message
                        }
                    }
                }

                return 'Applied'
            }
        }
        return 'Unknown'
    }

    $profileOs = & $getProp $resolvedProfile 'OS'
    $editionCategory = if ($null -ne $profileOs) {
        [string](& $getProp $profileOs 'EditionCategory')
    } elseif ($null -ne $resolvedProfile) {
        [string](& $getProp $resolvedProfile 'EditionCategory')
    } else {
        ''
    }

    $parseNumeric = {
        param($RawVal, [bool]$AsQWord, [ref]$OutUInt64)
        if ($null -eq $RawVal) { return $false }

        if ($RawVal -is [uint64]) {
            if (-not $AsQWord -and [uint64]$RawVal -gt [uint64][uint32]::MaxValue) { return $false }
            $OutUInt64.Value = [uint64]$RawVal
            return $true
        }
        if ($RawVal -is [uint32]) {
            $OutUInt64.Value = [uint64][uint32]$RawVal
            return $true
        }
        if ($RawVal -is [int]) {
            $i32 = [int32]$RawVal
            if ($AsQWord) {
                $OutUInt64.Value = [System.BitConverter]::ToUInt64([System.BitConverter]::GetBytes([int64]$i32), 0)
            } else {
                $OutUInt64.Value = [uint64][System.BitConverter]::ToUInt32([System.BitConverter]::GetBytes($i32), 0)
            }
            return $true
        }
        if ($RawVal -is [long]) {
            $i64 = [int64]$RawVal
            if ($AsQWord) {
                $OutUInt64.Value = [System.BitConverter]::ToUInt64([System.BitConverter]::GetBytes($i64), 0)
                return $true
            }
            if ($i64 -ge [int64][int32]::MinValue -and $i64 -le [int64][uint32]::MaxValue) {
                if ($i64 -lt 0) {
                    $OutUInt64.Value = [uint64][System.BitConverter]::ToUInt32([System.BitConverter]::GetBytes([int32]$i64), 0)
                } else {
                    $OutUInt64.Value = [uint64]$i64
                }
                return $true
            }
            return $false
        }

        $str = if ($RawVal -is [decimal]) {
            ([decimal]$RawVal).ToString([System.Globalization.CultureInfo]::InvariantCulture)
        } else {
            [string]$RawVal
        }
        if ([string]::IsNullOrWhiteSpace($str)) { return $false }
        $str = $str.Trim()
        $inv = [System.Globalization.CultureInfo]::InvariantCulture

        if ($str.StartsWith('0x', [System.StringComparison]::OrdinalIgnoreCase)) {
            $hexPart = $str.Substring(2)
            if ([string]::IsNullOrWhiteSpace($hexPart)) { return $false }
            if ($AsQWord) {
                $parsedHexU64 = [uint64]0
                if ([uint64]::TryParse($hexPart, [System.Globalization.NumberStyles]::HexNumber, $inv, [ref]$parsedHexU64)) {
                    $OutUInt64.Value = $parsedHexU64
                    return $true
                }
                return $false
            }
            $parsedHexU32 = [uint32]0
            if ([uint32]::TryParse($hexPart, [System.Globalization.NumberStyles]::HexNumber, $inv, [ref]$parsedHexU32)) {
                $OutUInt64.Value = [uint64]$parsedHexU32
                return $true
            }
            return $false
        }

        if ($AsQWord) {
            $parsedU64 = [uint64]0
            if ([uint64]::TryParse($str, [System.Globalization.NumberStyles]::Integer, $inv, [ref]$parsedU64)) {
                $OutUInt64.Value = $parsedU64
                return $true
            }
            $parsedI64 = [int64]0
            if ([int64]::TryParse($str, [System.Globalization.NumberStyles]::Integer, $inv, [ref]$parsedI64)) {
                $OutUInt64.Value = [System.BitConverter]::ToUInt64([System.BitConverter]::GetBytes($parsedI64), 0)
                return $true
            }
            return $false
        }

        $parsedU32 = [uint32]0
        if ([uint32]::TryParse($str, [System.Globalization.NumberStyles]::Integer, $inv, [ref]$parsedU32)) {
            $OutUInt64.Value = [uint64]$parsedU32
            return $true
        }
        $parsedI32 = [int32]0
        if ([int32]::TryParse($str, [System.Globalization.NumberStyles]::Integer, $inv, [ref]$parsedI32)) {
            $OutUInt64.Value = [uint64][System.BitConverter]::ToUInt32([System.BitConverter]::GetBytes($parsedI32), 0)
            return $true
        }
        return $false
    }

    $probeRegistry = {
        param([string]$Path, [string]$Name, $Expected, [string]$DefaultState, [string]$ExpectedType = '')

        if ($Path -match '^(?:Microsoft\.PowerShell\.Core\\Registry::|Registry::)?(?:HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command -Name 'Resolve-KaanRegistryTarget' -ErrorAction SilentlyContinue)) {
            $rt = Resolve-KaanRegistryTarget -Path $Path
            if ($rt -and $rt.Ok -and -not [string]::IsNullOrWhiteSpace($rt.ResolvedPath)) {
                $Path = $rt.ResolvedPath
            }
        }
        $pathMatch = [regex]::Match([string]$Path, '^(?:Microsoft\.PowerShell\.Core\\Registry::|Registry::)?(HKLM|HKEY_LOCAL_MACHINE|HKCU|HKEY_CURRENT_USER|HKU|HKEY_USERS|HKCR|HKEY_CLASSES_ROOT):?\\(.+)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
        if (-not $pathMatch.Success) {
            return $null
        }
        $hive = $pathMatch.Groups[1].Value.ToUpperInvariant()
        $baseKey = switch ($hive) {
            { $_ -eq 'HKLM' -or $_ -eq 'HKEY_LOCAL_MACHINE' } { [Microsoft.Win32.Registry]::LocalMachine; break }
            { $_ -eq 'HKCU' -or $_ -eq 'HKEY_CURRENT_USER' } { [Microsoft.Win32.Registry]::CurrentUser; break }
            { $_ -eq 'HKU' -or $_ -eq 'HKEY_USERS' } { [Microsoft.Win32.Registry]::Users; break }
            { $_ -eq 'HKCR' -or $_ -eq 'HKEY_CLASSES_ROOT' } { [Microsoft.Win32.Registry]::ClassesRoot; break }
            default { $null }
        }
        if ($null -eq $baseKey) { return $null }

        $isRemoval = ([string]$Expected -eq '<RemoveEntry>')
        $lookupName = if ([string]::Equals([string]$Name, '(Default)', [System.StringComparison]::OrdinalIgnoreCase) -or [string]::IsNullOrEmpty([string]$Name)) { '' } else { [string]$Name }

        $key = $null
        try {
            $key = $baseKey.OpenSubKey($pathMatch.Groups[2].Value, $false)
            if ($null -eq $key) {
                if ($isRemoval) { return $true }
                if ([string]::Equals($DefaultState, 'true', [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
                return $false
            }

            $present = $false
            foreach ($vn in $key.GetValueNames()) {
                if ([string]::Equals([string]$vn, $lookupName, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $present = $true
                    break
                }
            }

            if ($isRemoval) {
                return (-not $present)
            }
            if (-not $present) {
                if ([string]::Equals($DefaultState, 'true', [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
                return $false
            }

            $actual = $key.GetValue($lookupName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($null -eq $actual) {
                return $false
            }

            $valueKind = $null
            try {
                $valueKind = $key.GetValueKind($lookupName)
            } catch {
                $valueKind = $null
            }

            if ($actual -is [int] -or $actual -is [long] -or $actual -is [uint32] -or $actual -is [uint64] -or
                $valueKind -eq [Microsoft.Win32.RegistryValueKind]::DWord -or
                $valueKind -eq [Microsoft.Win32.RegistryValueKind]::QWord) {
                $isQWordKind = ($valueKind -eq [Microsoft.Win32.RegistryValueKind]::QWord) -or ($actual -is [long]) -or ($actual -is [uint64])
                $expectedIsQWord = [string]::Equals($ExpectedType, 'QWord', [System.StringComparison]::OrdinalIgnoreCase)
                $expectedIsDWord = [string]::Equals($ExpectedType, 'DWord', [System.StringComparison]::OrdinalIgnoreCase)

                $actualNum = [uint64]0
                if ($actual -is [uint64]) {
                    $actualNum = [uint64]$actual
                } elseif ($actual -is [long]) {
                    $actualNum = [System.BitConverter]::ToUInt64([System.BitConverter]::GetBytes([int64]$actual), 0)
                } elseif ($actual -is [uint32]) {
                    $actualNum = [uint64][uint32]$actual
                } elseif ($actual -is [int]) {
                    $actualNum = [uint64][System.BitConverter]::ToUInt32([System.BitConverter]::GetBytes([int32]$actual), 0)
                } else {
                    if (-not (& $parseNumeric $actual $isQWordKind ([ref]$actualNum))) {
                        return $false
                    }
                }

                $useQWordExpected = if ($expectedIsQWord) {
                    $true
                } elseif ($expectedIsDWord) {
                    $false
                } else {
                    $isQWordKind
                }

                $expectedNum = [uint64]0
                if (& $parseNumeric $Expected $useQWordExpected ([ref]$expectedNum)) {
                    return ($actualNum -eq $expectedNum)
                }
                return $false
            }

            if ($actual -is [string]) {
                return [string]::Equals($actual, [string]$Expected, [System.StringComparison]::Ordinal)
            }

            if ($actual -is [string[]]) {
                $expectedArr = if ($Expected -is [System.Array]) { [string[]]$Expected } else { @([string]$Expected) }
                return ([string]::Equals(($actual -join "`0"), ($expectedArr -join "`0"), [System.StringComparison]::Ordinal))
            }

            if ($actual -is [byte[]]) {
                $actualHex = [System.BitConverter]::ToString($actual).Replace('-', '')
                $expectedHex = ([string]$Expected) -replace '[^0-9A-Fa-f]', ''
                return [string]::Equals($actualHex, $expectedHex, [System.StringComparison]::OrdinalIgnoreCase)
            }

            return [string]::Equals([string]$actual, [string]$Expected, [System.StringComparison]::Ordinal)
        } catch {
            return $null
        } finally {
            if ($null -ne $key) {
                $key.Close()
            }
        }
    }

    $probeService = {
        param([string]$Name, [string]$StartupType)
        if ([string]::IsNullOrWhiteSpace($Name) -or [string]::IsNullOrWhiteSpace($StartupType)) {
            return $null
        }

        $key = $null
        $regKeyExists = $false
        $actualStart = $null
        try {
            $key = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey("SYSTEM\CurrentControlSet\Services\$Name", $false)
            if ($null -ne $key) {
                $regKeyExists = $true
                $startVal = $key.GetValue('Start', $null)
                $delayedVal = $key.GetValue('DelayedAutostart', 0)
                if ($null -ne $startVal) {
                    $actualStart = switch ([int]$startVal) {
                        0 { 'Boot' }
                        1 { 'System' }
                        2 { if ([int]$delayedVal -eq 1) { 'AutomaticDelayedStart' } else { 'Automatic' } }
                        3 { 'Manual' }
                        4 { 'Disabled' }
                        default { $null }
                    }
                }
            }
        } catch {
            $actualStart = $null
        } finally {
            if ($null -ne $key) {
                $key.Close()
            }
        }

        if ($null -eq $actualStart) {
            $svcCmd = Get-Command -Name 'Get-Service' -ErrorAction SilentlyContinue
            $hasMockedGetService = ($null -ne $svcCmd -and $svcCmd.CommandType -ne 'Cmdlet')
            if (-not $regKeyExists -and -not $hasMockedGetService) {
                return $false
            }
            try {
                $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
                if ($null -ne $svc) {
                    $actualStart = [string]$svc.StartType
                } else {
                    return $false
                }
            } catch {
                return $null
            }
        }

        return [string]::Equals($actualStart, $StartupType, [System.StringComparison]::OrdinalIgnoreCase)
    }

    $checkedCount = 0
    $allMatched = $true

    foreach ($reg in $regItems) {
        $regPath = [string](& $getProp $reg 'Path')
        $regName = [string](& $getProp $reg 'Name')
        $regVal = & $getProp $reg 'Value'
        $regType = [string](& $getProp $reg 'Type')
        $defState = [string](& $getProp $reg 'DefaultState')

        if ([string]::Equals($regName, 'AllowTelemetry', [System.StringComparison]::OrdinalIgnoreCase) -and [string]$regVal -eq '0') {
            if ($editionCategory -in @('Home', 'Pro')) {
                $regVal = '1'
            }
        }

        $res = & $probeRegistry $regPath $regName $regVal $defState $regType
        if ($null -eq $res) {
            return 'Unknown'
        }
        $checkedCount++
        if (-not $res) {
            $allMatched = $false
        }
    }

    foreach ($svc in $svcItems) {
        $svcName = [string](& $getProp $svc 'Name')
        $svcStart = [string](& $getProp $svc 'StartupType')
        $res = & $probeService $svcName $svcStart
        if ($null -eq $res) {
            return 'Unknown'
        }
        $checkedCount++
        if (-not $res) {
            $allMatched = $false
        }
    }

    if ($checkedCount -eq 0) {
        return 'Unknown'
    }
    if ($allMatched) {
        return 'Applied'
    }
    return 'NotApplied'
}
