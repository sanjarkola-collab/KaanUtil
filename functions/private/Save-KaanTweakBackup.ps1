function Resolve-KaanTweakBackupDir {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [string]$BackupDir = ""
    )

    if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        return (Get-KaanUnifiedBackupRoot -BackupDirectory $BackupDir)
    }

    if (-not [string]::IsNullOrWhiteSpace($BackupDir)) {
        return $BackupDir
    }

    $localAppData = $env:LocalAppData
    $defaultWinUtilDir = if (-not [string]::IsNullOrWhiteSpace($localAppData)) {
        Join-Path $localAppData 'winutil'
    } else {
        $null
    }
    $syncWinUtilDir = if ($null -ne $sync -and $sync.winutildir) { [string]$sync.winutildir } else { $null }
    if (-not [string]::IsNullOrWhiteSpace($syncWinUtilDir)) {
        if (($syncWinUtilDir -like '*TestDrive*') -or ([string]::IsNullOrWhiteSpace($defaultWinUtilDir)) -or ($syncWinUtilDir.TrimEnd('\') -ne $defaultWinUtilDir.TrimEnd('\'))) {
            return (Join-Path $syncWinUtilDir 'backups')
        }
    }

    if (-not [string]::IsNullOrWhiteSpace($localAppData)) {
        $sysLocal = [Environment]::GetFolderPath('LocalApplicationData')
        if (($localAppData -like '*TestDrive*') -or (-not [string]::IsNullOrWhiteSpace($sysLocal) -and $localAppData.TrimEnd('\') -ne $sysLocal.TrimEnd('\'))) {
            return (Join-Path $localAppData 'winutil\backups')
        }
    }

    if (Get-Command -Name 'Get-KaanBackupRoot' -ErrorAction SilentlyContinue) {
        $root = Get-KaanBackupRoot
        if (-not [string]::IsNullOrWhiteSpace($root)) {
            return $root
        }
    }

    return (Join-Path $env:ProgramData 'KaanToolbox\backups')
}

function Get-KaanLiveRegistrySnapshot {
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter(Mandatory = $true)]
        [string]$Name,

        [string]$DeclaredType = 'DWord'
    )

    $defaultKind = if ([string]::IsNullOrWhiteSpace($DeclaredType)) { 'DWord' } else { $DeclaredType }
    $existed = $false
    $originalValue = '__ABSENT__'
    $originalKind = $defaultKind
    $probedByClr = $false

    try {
        $hiveMatch = [regex]::Match($Path, '^(?:Microsoft\.PowerShell\.Core\\Registry::)?(?<hive>HKLM|HKCU|HKCR|HKU|HKEY_LOCAL_MACHINE|HKEY_CURRENT_USER|HKEY_CLASSES_ROOT|HKEY_USERS)(?::\\|\\)(?<subKey>.+)$', ([System.Text.RegularExpressions.RegexOptions]::IgnoreCase -bor [System.Text.RegularExpressions.RegexOptions]::CultureInvariant))
        if ($hiveMatch.Success) {
            $hiveToken = $hiveMatch.Groups['hive'].Value.ToUpperInvariant()
            $subKeyPath = $hiveMatch.Groups['subKey'].Value
            $regHive = switch ($hiveToken) {
                'HKLM' { [Microsoft.Win32.RegistryHive]::LocalMachine }
                'HKEY_LOCAL_MACHINE' { [Microsoft.Win32.RegistryHive]::LocalMachine }
                'HKCU' { [Microsoft.Win32.RegistryHive]::CurrentUser }
                'HKEY_CURRENT_USER' { [Microsoft.Win32.RegistryHive]::CurrentUser }
                'HKCR' { [Microsoft.Win32.RegistryHive]::ClassesRoot }
                'HKEY_CLASSES_ROOT' { [Microsoft.Win32.RegistryHive]::ClassesRoot }
                'HKU' { [Microsoft.Win32.RegistryHive]::Users }
                'HKEY_USERS' { [Microsoft.Win32.RegistryHive]::Users }
                default { $null }
            }

            if ($null -ne $regHive) {
                $regView = if ([Environment]::Is64BitOperatingSystem) { [Microsoft.Win32.RegistryView]::Registry64 } else { [Microsoft.Win32.RegistryView]::Default }
                $baseKey = $null
                $subKey = $null
                try {
                    $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey($regHive, $regView)
                    $subKey = $baseKey.OpenSubKey($subKeyPath, $false)
                    if ($null -ne $subKey) {
                        $valueNames = @($subKey.GetValueNames())
                        $isDefault = [string]::Equals($Name, '(Default)', [System.StringComparison]::OrdinalIgnoreCase) -or [string]::IsNullOrEmpty($Name)
                        $lookupName = if ($isDefault) { '' } else { $Name }
                        $hasValue = @($valueNames | Where-Object { [string]::Equals([string]$_, $lookupName, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
                        if ($hasValue) {
                            $probedByClr = $true
                            $existed = $true
                            $kindObj = $subKey.GetValueKind($lookupName)
                            $originalKind = [string]$kindObj
                            $rawVal = $subKey.GetValue($lookupName, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                            if ($originalKind -eq 'Binary' -or $rawVal -is [byte[]]) {
                                $originalKind = 'Binary'
                                $originalValue = [Convert]::ToBase64String([byte[]]$rawVal)
                            } elseif ($originalKind -eq 'MultiString' -or $rawVal -is [string[]]) {
                                $originalKind = 'MultiString'
                                $originalValue = @($rawVal | ForEach-Object { [string]$_ })
                            } else {
                                $originalValue = $rawVal
                            }
                        }
                    }
                } finally {
                    if ($null -ne $subKey) { $subKey.Dispose() }
                    if ($null -ne $baseKey) { $baseKey.Dispose() }
                }
            }
        }
    } catch {
        Write-Verbose "Registry OpenBaseKey fallback ($Path\$Name): $($_.Exception.Message)"
    }

    if (-not $probedByClr) {
        try {
            if (Test-Path -LiteralPath $Path) {
                $props = Get-ItemProperty -LiteralPath $Path -ErrorAction SilentlyContinue
                if ($null -ne $props -and $null -ne $props.PSObject.Properties[$Name]) {
                    $rawVal = $props.PSObject.Properties[$Name].Value
                    $existed = $true
                    if ($rawVal -is [byte[]]) {
                        $originalKind = 'Binary'
                        $originalValue = [Convert]::ToBase64String([byte[]]$rawVal)
                    } elseif ($rawVal -is [string[]]) {
                        $originalKind = 'MultiString'
                        $originalValue = @($rawVal | ForEach-Object { [string]$_ })
                    } else {
                        $originalValue = $rawVal
                    }
                }
            }
        } catch {
            $existed = $false
            $originalValue = '__ABSENT__'
        }
    }

    return [pscustomobject]@{
        Path          = $Path
        Name          = $Name
        Existed       = $existed
        OriginalValue = $originalValue
        OriginalKind  = $originalKind
    }
}

function ConvertTo-KaanRegExportContent {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [object[]]$Steps
    )

    $regSteps = @($Steps | Where-Object {
        $null -ne $_ -and
        [string]$_.Type -eq 'Registry' -and
        -not [string]::IsNullOrWhiteSpace([string]$_.Path) -and
        -not [string]::IsNullOrWhiteSpace([string]$_.Name)
    })

    if ($regSteps.Count -eq 0) {
        return $null
    }

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add('Windows Registry Editor Version 5.00')
    $lines.Add('')

    $keyOrder = [System.Collections.Generic.List[string]]::new()
    $grouped = @{}
    foreach ($step in $regSteps) {
        $rawPath = [string]$step.Path
        $regPath = $rawPath -replace '^(?:Microsoft\.PowerShell\.Core\\Registry::)?', ''
        $regPath = $regPath -replace '^HKLM:\\?', 'HKEY_LOCAL_MACHINE\'
        $regPath = $regPath -replace '^HKCU:\\?', 'HKEY_CURRENT_USER\'
        $regPath = $regPath -replace '^HKCR:\\?', 'HKEY_CLASSES_ROOT\'
        $regPath = $regPath -replace '^HKU:\\?', 'HKEY_USERS\'
        $regPath = $regPath.TrimEnd('\')
        if (-not $grouped.ContainsKey($regPath)) {
            $grouped[$regPath] = [System.Collections.Generic.List[object]]::new()
            $keyOrder.Add($regPath)
        }
        $grouped[$regPath].Add($step)
    }

    foreach ($regKey in $keyOrder) {
        $lines.Add("[$regKey]")
        foreach ($step in $grouped[$regKey]) {
            $valName = [string]$step.Name
            $lhs = if ([string]::Equals($valName, '(Default)', [System.StringComparison]::OrdinalIgnoreCase)) {
                '@'
            } else {
                $escapedName = $valName.Replace('\', '\\').Replace('"', '\"')
                "`"$escapedName`""
            }

            $isAbsent = ($null -ne $step.PSObject.Properties['Existed'] -and $step.Existed -eq $false) -or ([string]$step.OriginalValue -eq '__ABSENT__')
            if ($isAbsent) {
                $lines.Add("$lhs=-")
                continue
            }

            $kind = if ($step.OriginalKind) { [string]$step.OriginalKind } else { 'DWord' }
            switch ($kind) {
                'DWord' {
                    $num = 0L
                    if ([int64]::TryParse([string]$step.OriginalValue, [ref]$num)) {
                        $u32 = [uint32]($num -band 0xFFFFFFFFL)
                        $lines.Add(("{0}=dword:{1:x8}" -f $lhs, $u32))
                    } else {
                        $lines.Add("$lhs=-")
                    }
                }
                'QWord' {
                    $num = 0L
                    if ([int64]::TryParse([string]$step.OriginalValue, [ref]$num)) {
                        $bytes = [BitConverter]::GetBytes($num)
                        $hex = ($bytes | ForEach-Object { '{0:x2}' -f $_ }) -join ','
                        $lines.Add("$lhs=hex(b):$hex")
                    } else {
                        $lines.Add("$lhs=-")
                    }
                }
                'String' {
                    $escapedVal = ([string]$step.OriginalValue).Replace('\', '\\').Replace('"', '\"')
                    $lines.Add("$lhs=`"$escapedVal`"")
                }
                'ExpandString' {
                    $bytes = [System.Text.Encoding]::Unicode.GetBytes(([string]$step.OriginalValue) + "`0")
                    $hex = ($bytes | ForEach-Object { '{0:x2}' -f $_ }) -join ','
                    $lines.Add("$lhs=hex(2):$hex")
                }
                'MultiString' {
                    $items = @($step.OriginalValue | ForEach-Object { [string]$_ })
                    $joined = ($items -join "`0") + "`0`0"
                    $bytes = [System.Text.Encoding]::Unicode.GetBytes($joined)
                    $hex = ($bytes | ForEach-Object { '{0:x2}' -f $_ }) -join ','
                    $lines.Add("$lhs=hex(7):$hex")
                }
                'Binary' {
                    $bytes = if ($step.OriginalValue -is [byte[]]) {
                        [byte[]]$step.OriginalValue
                    } elseif ($step.OriginalValue -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$step.OriginalValue)) {
                        [Convert]::FromBase64String([string]$step.OriginalValue)
                    } else {
                        [byte[]]@()
                    }
                    $hex = ($bytes | ForEach-Object { '{0:x2}' -f $_ }) -join ','
                    $lines.Add("$lhs=hex:$hex")
                }
                default {
                    $escapedVal = ([string]$step.OriginalValue).Replace('\', '\\').Replace('"', '\"')
                    $lines.Add("$lhs=`"$escapedVal`"")
                }
            }
        }
        $lines.Add('')
    }

    return ($lines -join "`r`n")
}

function Start-KaanRevertTransaction {
    <#
    .SYNOPSIS
        Basarili geri alma icin atomik snapshot-on-write geri alma islemi baslatir.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [string]$Name = "TweakRun",
        [string]$BackupDir = "",
        [switch]$CreateRestorePoint,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    $tx = [pscustomobject]@{
        Id                 = [guid]::NewGuid().ToString('N')
        Name               = $Name
        BackupDir          = (Resolve-KaanTweakBackupDir -BackupDir $BackupDir)
        Steps              = [System.Collections.Generic.List[object]]::new()
        SeenTargets        = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        TweakKeys          = [System.Collections.Generic.List[string]]::new()
        CreateRestorePoint = [bool]$CreateRestorePoint
        DryRun             = [bool]$isDryRun
    }

    if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary])) {
        $sync['KaanActiveRevertTx'] = $tx
    } else {
        $script:KaanActiveRevertTx = $tx
    }
    return $tx
}

function Add-KaanRevertStep {
    <#
    .SYNOPSIS
        Etkin geri alma islemine mutasyon oncesi canli durum adimi ekler (ilk yakalama kazanir).
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [string]$TweakKey = "",

        [Parameter(Mandatory = $true)]
        [ValidateSet('Registry', 'Service', 'ScheduledTask', 'PowerPlan', 'Command')]
        [string]$Type,

        [string]$Path = "",
        [string]$Name = "",
        [string]$Target = "",
        [string]$OriginalKind = "DWord",
        $OriginalValue = $null,
        [Nullable[bool]]$Existed = $null,
        [string]$OriginalStartType = "",
        [string]$OriginalState = "",
        $Transaction = $null
    )

    $tx = if ($null -ne $Transaction) {
        $Transaction
    } elseif ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanActiveRevertTx']) {
        $sync['KaanActiveRevertTx']
    } else {
        $script:KaanActiveRevertTx
    }

    if ($null -eq $tx) { return $false }

    $resolvedTarget = if (-not [string]::IsNullOrWhiteSpace($Target)) {
        $Target
    } elseif ($Type -eq 'Registry' -and -not [string]::IsNullOrWhiteSpace($Path)) {
        "$Path\$Name"
    } elseif (-not [string]::IsNullOrWhiteSpace($Name)) {
        $Name
    } else {
        $Path
    }

    $dedupKey = "$Type|$Path|$Name|$resolvedTarget"
    if (-not $tx.SeenTargets.Add($dedupKey)) {
        return $false
    }

    if (-not [string]::IsNullOrWhiteSpace($TweakKey) -and -not ($tx.TweakKeys -contains $TweakKey)) {
        $tx.TweakKeys.Add($TweakKey)
    }

    $stepExisted = if ($null -ne $Existed) { [bool]$Existed } else { $true }
    $stepOrigVal = $OriginalValue
    $stepOrigKind = $OriginalKind
    $stepStartType = $OriginalStartType
    $stepState = $OriginalState

    if ($Type -eq 'Registry' -and $null -eq $OriginalValue -and $null -eq $Existed) {
        $snap = Get-KaanLiveRegistrySnapshot -Path $Path -Name $Name -DeclaredType $OriginalKind
        $stepExisted = $snap.Existed
        $stepOrigVal = $snap.OriginalValue
        $stepOrigKind = $snap.OriginalKind
    } elseif ($Type -eq 'Service' -and [string]::IsNullOrWhiteSpace($OriginalStartType)) {
        try {
            $svcObj = Get-Service -Name $Name -ErrorAction SilentlyContinue
            if ($null -ne $svcObj) {
                $stepExisted = $true
                $stepStartType = [string]$svcObj.StartType
                if (($PSVersionTable.PSVersion.Major -lt 7) -and ($stepStartType -eq 'Automatic')) {
                    $svcReg = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
                    if (Test-Path -LiteralPath $svcReg) {
                        $delayedProp = Get-ItemProperty -LiteralPath $svcReg -Name 'DelayedAutoStart' -ErrorAction SilentlyContinue
                        if ($null -ne $delayedProp -and [int]$delayedProp.DelayedAutoStart -eq 1) {
                            $stepStartType = 'AutomaticDelayedStart'
                        }
                    }
                }
            } else {
                $stepExisted = $false
                $stepStartType = $null
            }
        } catch {
            $stepExisted = $false
            $stepStartType = $null
        }
    } elseif ($Type -eq 'ScheduledTask' -and [string]::IsNullOrWhiteSpace($OriginalState)) {
        try {
            if (Get-Command -Name 'Get-ScheduledTask' -ErrorAction SilentlyContinue) {
                $taskName = if (-not [string]::IsNullOrWhiteSpace($Name)) { Split-Path $Name -Leaf } else { "" }
                $taskPath = if (-not [string]::IsNullOrWhiteSpace($Path)) {
                    $Path
                } elseif (-not [string]::IsNullOrWhiteSpace($Name)) {
                    $p = Split-Path $Name -Parent
                    if ([string]::IsNullOrWhiteSpace($p)) { "\" } else { $p }
                } else { "\" }
                if (-not $taskPath.EndsWith("\")) { $taskPath += "\" }
                $taskObj = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue
                if ($null -ne $taskObj) {
                    $stepExisted = $true
                    $stepState = [string]$taskObj.State
                } else {
                    $stepExisted = $false
                    $stepState = $null
                }
            }
        } catch {
            $stepExisted = $false
            $stepState = $null
        }
    }

    $step = [pscustomobject]@{
        Index             = $tx.Steps.Count
        TweakKey          = $TweakKey
        Type              = $Type
        Target            = $resolvedTarget
        Path              = $Path
        Name              = $Name
        OriginalValue     = $stepOrigVal
        OriginalKind      = $stepOrigKind
        Existed           = $stepExisted
        OriginalStartType = $stepStartType
        OriginalState     = $stepState
    }
    $tx.Steps.Add($step)
    return $true
}

function Complete-KaanRevertTransaction {
    <#
    .SYNOPSIS
        Etkin geri alma islemini sonlandirir ve yakalanan adimlari atomik olarak yedekler.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        $Transaction = $null,
        [switch]$Cancel,
        [switch]$DryRun
    )

    $tx = if ($null -ne $Transaction) {
        $Transaction
    } elseif ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanActiveRevertTx']) {
        $sync['KaanActiveRevertTx']
    } else {
        $script:KaanActiveRevertTx
    }

    if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanActiveRevertTx']) {
        $sync.Remove('KaanActiveRevertTx')
    }
    $script:KaanActiveRevertTx = $null

    if ($null -eq $tx) {
        return [pscustomobject]@{ Success = $true; Path = $null; EntryCount = 0; Skipped = $true; DryRun = [bool]$DryRun }
    }

    $isDryRun = $DryRun -or $tx.DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    if ($Cancel -or $tx.Steps.Count -eq 0) {
        return [pscustomobject]@{ Success = $true; Path = $null; EntryCount = 0; Skipped = $true; DryRun = [bool]$isDryRun }
    }

    return (Save-KaanTweakBackup -TweakKeys @($tx.TweakKeys) -BackupDir $tx.BackupDir -Steps @($tx.Steps) -CreateRestorePoint:$tx.CreateRestorePoint -DryRun:$isDryRun)
}

function Save-KaanTweakBackup {
    <#
    .SYNOPSIS
        Captures live Registry values, Service startup types, ScheduledTasks, and explicit revert steps before applying tweaks.
    .DESCRIPTION
        Records current live values (with OriginalKind, Existed, and '__ABSENT__' when absent)
        into a SHA-256 integrity-protected v2 JSON ledger (with LIFO Steps[] ordering) and companion .reg export.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Position = 0)]
        [string[]]$TweakKeys = @(),

        [string]$BackupDir = "",

        [object[]]$Steps = @(),

        [switch]$CreateRestorePoint,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    $resolvedBackupDir = Resolve-KaanTweakBackupDir -BackupDir $BackupDir

    $tweaksConfig = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.tweaks) {
        $sync.configs.tweaks
    } else {
        $null
    }
    $crysisConfig = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.crysistweaks) {
        $sync.configs.crysistweaks
    } else {
        $null
    }

    $explicitSteps = @($Steps | Where-Object { $null -ne $_ })
    if ($null -eq $tweaksConfig -and $null -eq $crysisConfig -and $explicitSteps.Count -eq 0) {
        return [PSCustomObject]@{
            Success       = $false
            Path          = $null
            RegExportPath = $null
            Sha256        = $null
            EntryCount    = 0
            DryRun        = [bool]$isDryRun
        }
    }

    $stepList = [System.Collections.Generic.List[object]]::new()
    $registrySnapshots = [System.Collections.Generic.List[object]]::new()
    $serviceSnapshots = [System.Collections.Generic.List[object]]::new()
    $taskSnapshots = [System.Collections.Generic.List[object]]::new()
    $seenReg = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenSvc = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $seenTask = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($key in @($TweakKeys)) {
        if ([string]::IsNullOrWhiteSpace($key)) { continue }
        $entry = $null
        if ($null -ne $tweaksConfig) { $entry = $tweaksConfig.$key }
        if ($null -eq $entry -and $null -ne $crysisConfig) {
            $crysisProp = $crysisConfig.PSObject.Properties[$key]
            if ($null -ne $crysisProp) { $entry = $crysisProp.Value }
        }
        if ($null -eq $entry) { continue }

        foreach ($reg in @($entry.registry)) {
            if ($null -eq $reg -or [string]::IsNullOrWhiteSpace([string]$reg.Path) -or [string]::IsNullOrWhiteSpace([string]$reg.Name)) {
                continue
            }
            $regId = "$($reg.Path)|$($reg.Name)"
            if (-not $seenReg.Add($regId)) { continue }

            $declaredType = if ($reg.Type) { [string]$reg.Type } else { 'DWord' }
            $snap = Get-KaanLiveRegistrySnapshot -Path ([string]$reg.Path) -Name ([string]$reg.Name) -DeclaredType $declaredType

            $stepObj = [pscustomobject]@{
                Index             = $stepList.Count
                TweakKey          = $key
                Type              = 'Registry'
                Target            = "$($snap.Path)\$($snap.Name)"
                Path              = $snap.Path
                Name              = $snap.Name
                OriginalValue     = $snap.OriginalValue
                OriginalKind      = $snap.OriginalKind
                Existed           = $snap.Existed
                OriginalStartType = $null
                OriginalState     = $null
            }
            $stepList.Add($stepObj)
            $registrySnapshots.Add([pscustomobject]@{
                TweakKey     = $key
                Path         = $snap.Path
                Name         = $snap.Name
                Type         = $snap.OriginalKind
                OriginalKind = $snap.OriginalKind
                Existed      = $snap.Existed
                Value        = $snap.OriginalValue
            })
        }

        foreach ($svc in @($entry.service)) {
            if ($null -eq $svc -or [string]::IsNullOrWhiteSpace([string]$svc.Name)) { continue }
            $svcName = [string]$svc.Name
            if (-not $seenSvc.Add($svcName)) { continue }

            $currentStartType = $null
            $svcExisted = $false
            try {
                $svcObj = Get-Service -Name $svcName -ErrorAction SilentlyContinue
                if ($null -ne $svcObj) {
                    $svcExisted = $true
                    $currentStartType = [string]$svcObj.StartType
                    if (($PSVersionTable.PSVersion.Major -lt 7) -and ($currentStartType -eq 'Automatic')) {
                        $svcReg = "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName"
                        if (Test-Path -LiteralPath $svcReg) {
                            $delayedProp = Get-ItemProperty -LiteralPath $svcReg -Name 'DelayedAutoStart' -ErrorAction SilentlyContinue
                            if ($null -ne $delayedProp -and [int]$delayedProp.DelayedAutoStart -eq 1) {
                                $currentStartType = 'AutomaticDelayedStart'
                            }
                        }
                    }
                }
            } catch {
                $currentStartType = $null
            }

            $stepObj = [pscustomobject]@{
                Index             = $stepList.Count
                TweakKey          = $key
                Type              = 'Service'
                Target            = $svcName
                Path              = $null
                Name              = $svcName
                OriginalValue     = $currentStartType
                OriginalKind      = $null
                Existed           = $svcExisted
                OriginalStartType = $currentStartType
                OriginalState     = $null
            }
            $stepList.Add($stepObj)
            $serviceSnapshots.Add([pscustomobject]@{
                TweakKey  = $key
                Name      = $svcName
                StartType = $currentStartType
            })
        }

        foreach ($taskItem in @($entry.ScheduledTask)) {
            if ($null -eq $taskItem -or [string]::IsNullOrWhiteSpace([string]$taskItem.Name)) { continue }
            $taskFull = [string]$taskItem.Name
            if (-not $seenTask.Add($taskFull)) { continue }

            $taskState = $null
            $taskExisted = $false
            $taskName = Split-Path $taskFull -Leaf
            $taskPath = Split-Path $taskFull -Parent
            if ([string]::IsNullOrWhiteSpace($taskPath)) { $taskPath = "\" }
            if (-not $taskPath.EndsWith("\")) { $taskPath += "\" }
            try {
                if (Get-Command -Name 'Get-ScheduledTask' -ErrorAction SilentlyContinue) {
                    $taskObj = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue
                    if ($null -ne $taskObj) {
                        $taskExisted = $true
                        $taskState = [string]$taskObj.State
                    }
                }
            } catch {
                $taskState = $null
            }

            $stepObj = [pscustomobject]@{
                Index             = $stepList.Count
                TweakKey          = $key
                Type              = 'ScheduledTask'
                Target            = $taskFull
                Path              = $taskPath
                Name              = $taskName
                OriginalValue     = $taskState
                OriginalKind      = $null
                Existed           = $taskExisted
                OriginalStartType = $null
                OriginalState     = $taskState
            }
            $stepList.Add($stepObj)
            $taskSnapshots.Add([pscustomobject]@{
                TweakKey = $key
                Path     = $taskPath
                Name     = $taskName
                State    = $taskState
            })
        }
    }

    foreach ($ext in $explicitSteps) {
        $extType = if ($ext.PSObject.Properties['Type'] -and -not [string]::IsNullOrWhiteSpace([string]$ext.Type)) { [string]$ext.Type } else { 'Registry' }
        $extKey = if ($ext.PSObject.Properties['TweakKey']) { [string]$ext.TweakKey } else { '' }
        $extPath = if ($ext.PSObject.Properties['Path']) { [string]$ext.Path } else { '' }
        $extName = if ($ext.PSObject.Properties['Name']) { [string]$ext.Name } else { '' }
        $extTarget = if ($ext.PSObject.Properties['Target'] -and -not [string]::IsNullOrWhiteSpace([string]$ext.Target)) {
            [string]$ext.Target
        } elseif ($extType -eq 'Registry' -and -not [string]::IsNullOrWhiteSpace($extPath)) {
            "$extPath\$extName"
        } else {
            $extName
        }

        if ($extType -eq 'Registry') {
            $regId = "$extPath|$extName"
            if (-not $seenReg.Add($regId)) { continue }
        } elseif ($extType -eq 'Service') {
            if (-not $seenSvc.Add($extName)) { continue }
        }

        $extOrigVal = if ($ext.PSObject.Properties['OriginalValue']) { $ext.OriginalValue } elseif ($ext.PSObject.Properties['Value']) { $ext.Value } else { $null }
        $extOrigKind = if ($ext.PSObject.Properties['OriginalKind'] -and -not [string]::IsNullOrWhiteSpace([string]$ext.OriginalKind)) {
            [string]$ext.OriginalKind
        } elseif ($ext.PSObject.Properties['Type'] -and $extType -eq 'Registry') {
            'DWord'
        } else {
            $null
        }
        $extExisted = if ($ext.PSObject.Properties['Existed'] -and $null -ne $ext.Existed) {
            [bool]$ext.Existed
        } else {
            ([string]$extOrigVal -ne '__ABSENT__')
        }
        $extStartType = if ($ext.PSObject.Properties['OriginalStartType']) { [string]$ext.OriginalStartType } elseif ($ext.PSObject.Properties['StartType']) { [string]$ext.StartType } else { $null }
        $extState = if ($ext.PSObject.Properties['OriginalState']) { [string]$ext.OriginalState } elseif ($ext.PSObject.Properties['State']) { [string]$ext.State } else { $null }
        $stepIdx = if ($ext.PSObject.Properties['Index'] -and $null -ne $ext.Index) { [int]$ext.Index } else { $stepList.Count }

        $stepList.Add([pscustomobject]@{
            Index             = $stepIdx
            TweakKey          = $extKey
            Type              = $extType
            Target            = $extTarget
            Path              = $extPath
            Name              = $extName
            OriginalValue     = $extOrigVal
            OriginalKind      = $extOrigKind
            Existed           = $extExisted
            OriginalStartType = $extStartType
            OriginalState     = $extState
        })

        if ($extType -eq 'Registry') {
            $registrySnapshots.Add([pscustomobject]@{
                TweakKey     = $extKey
                Path         = $extPath
                Name         = $extName
                Type         = if ($extOrigKind) { $extOrigKind } else { 'DWord' }
                OriginalKind = if ($extOrigKind) { $extOrigKind } else { 'DWord' }
                Existed      = $extExisted
                Value        = $extOrigVal
            })
        } elseif ($extType -eq 'Service') {
            $serviceSnapshots.Add([pscustomobject]@{
                TweakKey  = $extKey
                Name      = $extName
                StartType = $extStartType
            })
        } elseif ($extType -eq 'ScheduledTask') {
            $taskSnapshots.Add([pscustomobject]@{
                TweakKey = $extKey
                Path     = $extPath
                Name     = $extName
                State    = $extState
            })
        }
    }

    $entryCount = $stepList.Count
    if ($entryCount -eq 0) {
        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Component "Backup" -Message "Yedeklenecek kayit defteri veya servis girisi yok; bos yedek dosyasi olusturulmadi."
        }
        return [PSCustomObject]@{
            Success       = $true
            Path          = $null
            RegExportPath = $null
            Sha256        = $null
            EntryCount    = 0
            DryRun        = [bool]$isDryRun
            Skipped       = $true
        }
    }

    if ($CreateRestorePoint -and -not $isDryRun -and (Get-Command -Name 'Invoke-KaanRestorePoint' -ErrorAction SilentlyContinue)) {
        try {
            $null = Invoke-KaanRestorePoint -Description "KaanUtil Tweak Backup"
        } catch {
            if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
                Write-WinUtilLog -Level "WARN" -Component "Backup" -Message "Geri yukleme noktasi olusturulamadi: $($_.Exception.Message)"
            }
        }
    }

    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss_fff'
    $backupPath = Join-Path $resolvedBackupDir "TweakBackup_$stamp.json"
    if (-not $isDryRun -and (Test-Path -LiteralPath $backupPath)) {
        $suffix = [guid]::NewGuid().ToString('N').Substring(0, 6)
        $backupPath = Join-Path $resolvedBackupDir "TweakBackup_${stamp}_$suffix.json"
    }

    $stateObj = [ordered]@{
        TimestampUtc   = [DateTime]::UtcNow.ToString('o')
        TweakKeys      = @($TweakKeys)
        Steps          = $stepList.ToArray()
        Registry       = $registrySnapshots.ToArray()
        Services       = $serviceSnapshots.ToArray()
        ScheduledTasks = $taskSnapshots.ToArray()
    }

    $stateJson = $stateObj | ConvertTo-Json -Depth 10 -Compress
    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($stateJson))
        $sha256Hex = [BitConverter]::ToString($hashBytes).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha256.Dispose()
    }

    if ($isDryRun) {
        if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
            Write-WinUtilLog -Component "Backup" -Message "[DryRun] TweakBackup olusturulacakti ($entryCount oge): $backupPath"
        }
        return [PSCustomObject]@{
            Success       = $true
            Path          = $backupPath
            RegExportPath = $null
            Sha256        = $sha256Hex
            EntryCount    = $entryCount
            DryRun        = $true
        }
    }

    if (-not (Test-Path -LiteralPath $resolvedBackupDir -PathType Container)) {
        New-Item -ItemType Directory -Path $resolvedBackupDir -Force | Out-Null
    }

    $envelope = [ordered]@{
        Format    = 'KaanUtil-TweakBackup-v2'
        Sha256    = $sha256Hex
        StateJson = $stateJson
    }
    $envelopeText = $envelope | ConvertTo-Json -Depth 4
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)

    if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
        Write-KaanAtomicTextFile -Path $backupPath -Content $envelopeText -Encoding $utf8NoBom
    } else {
        $guid8 = [guid]::NewGuid().ToString('N').Substring(0, 8)
        $tmpPath = "$backupPath.tmp.$PID.$guid8"
        try {
            [System.IO.File]::WriteAllText($tmpPath, $envelopeText, $utf8NoBom)
            if ([System.IO.File]::Exists($backupPath)) {
                [System.IO.File]::Replace($tmpPath, $backupPath, [NullString]::Value, $true)
            } else {
                [System.IO.File]::Move($tmpPath, $backupPath)
            }
        } finally {
            if ([System.IO.File]::Exists($tmpPath)) {
                [System.IO.File]::Delete($tmpPath)
            }
        }
    }

    $regExportPath = $null
    $regExportContent = ConvertTo-KaanRegExportContent -Steps @($stepList)
    if (-not [string]::IsNullOrWhiteSpace($regExportContent)) {
        $regExportPath = [System.IO.Path]::ChangeExtension($backupPath, '.reg')
        $utf16LeBom = [System.Text.UnicodeEncoding]::new($false, $true)
        if (Get-Command -Name 'Write-KaanAtomicTextFile' -ErrorAction SilentlyContinue) {
            Write-KaanAtomicTextFile -Path $regExportPath -Content $regExportContent -Encoding $utf16LeBom
        } else {
            $guid8Reg = [guid]::NewGuid().ToString('N').Substring(0, 8)
            $tmpReg = "$regExportPath.tmp.$PID.$guid8Reg"
            try {
                [System.IO.File]::WriteAllText($tmpReg, $regExportContent, $utf16LeBom)
                if ([System.IO.File]::Exists($regExportPath)) {
                    [System.IO.File]::Replace($tmpReg, $regExportPath, [NullString]::Value, $true)
                } else {
                    [System.IO.File]::Move($tmpReg, $regExportPath)
                }
            } finally {
                if ([System.IO.File]::Exists($tmpReg)) {
                    [System.IO.File]::Delete($tmpReg)
                }
            }
        }
    }

    # Keep the 20 newest backups; older ones are of no use for a one-click restore
    try {
        $expired = @(Get-ChildItem -LiteralPath $resolvedBackupDir -Filter 'TweakBackup_*.json' -File |
            Sort-Object LastWriteTimeUtc -Descending |
            Select-Object -Skip 20)
        foreach ($oldFile in $expired) {
            Remove-Item -LiteralPath $oldFile.FullName -Force -ErrorAction SilentlyContinue
            $oldReg = [System.IO.Path]::ChangeExtension($oldFile.FullName, '.reg')
            if (Test-Path -LiteralPath $oldReg -PathType Leaf) {
                Remove-Item -LiteralPath $oldReg -Force -ErrorAction SilentlyContinue
            }
        }
    } catch {
        Write-Verbose "Backup pruning skipped: $($_.Exception.Message)"
    }

    if (Get-Command -Name 'Write-WinUtilLog' -ErrorAction SilentlyContinue) {
        Write-WinUtilLog -Component "Backup" -Message "Tweak backup saved ($entryCount entries, SHA-256: $sha256Hex): $backupPath"
    }

    return [PSCustomObject]@{
        Success       = $true
        Path          = $backupPath
        RegExportPath = $regExportPath
        Sha256        = $sha256Hex
        EntryCount    = $entryCount
        DryRun        = $false
    }
}

function Restore-KaanTweakBackup {
    <#
    .SYNOPSIS
        Verifies SHA-256 integrity and restores Registry values, Services, and ScheduledTasks in LIFO order.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$BackupPath,

        [string]$BackupDir = "",

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    $resolvedBackupDir = Resolve-KaanTweakBackupDir -BackupDir $BackupDir

    if ([string]::IsNullOrWhiteSpace($BackupPath)) {
        $latest = $null
        $searchedDirs = [System.Collections.Generic.List[string]]::new()
        if (-not [string]::IsNullOrWhiteSpace($resolvedBackupDir)) { $searchedDirs.Add($resolvedBackupDir) }
        $legacyDir = if (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue) {
            Get-KaanLegacyBackupRoot
        } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            Join-Path $env:LocalAppData 'winutil\backups'
        } else {
            $null
        }
        if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and -not ($searchedDirs -contains $legacyDir)) {
            $searchedDirs.Add($legacyDir)
        }
        if (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
            $envLegacyDir = Join-Path $env:LocalAppData 'winutil\backups'
            if (-not ($searchedDirs -contains $envLegacyDir)) {
                $searchedDirs.Add($envLegacyDir)
            }
        }

        $existingDir = $null
        foreach ($dirCandidate in $searchedDirs) {
            if (-not (Test-Path -LiteralPath $dirCandidate -PathType Container)) { continue }
            if ($null -eq $existingDir) { $existingDir = $dirCandidate }
            $latest = Get-ChildItem -LiteralPath $dirCandidate -Filter 'TweakBackup_*.json' -File |
                Sort-Object LastWriteTimeUtc -Descending |
                Select-Object -First 1
            if ($null -ne $latest) { break }
        }

        if ($null -eq $existingDir) {
            throw "Backup directory not found: $resolvedBackupDir"
        }
        if ($null -eq $latest) {
            throw "No TweakBackup_*.json files found in $resolvedBackupDir"
        }
        $BackupPath = $latest.FullName
    }

    if (-not (Test-Path -LiteralPath $BackupPath -PathType Leaf)) {
        throw "Backup file not found: $BackupPath"
    }

    $rawText = [System.IO.File]::ReadAllText($BackupPath, [System.Text.UTF8Encoding]::new($false))
    $envelope = $rawText | ConvertFrom-Json -ErrorAction Stop

    if ([string]::IsNullOrWhiteSpace([string]$envelope.StateJson) -or [string]::IsNullOrWhiteSpace([string]$envelope.Sha256)) {
        throw "Invalid tweak backup format: missing StateJson or Sha256."
    }

    $sha256 = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hashBytes = $sha256.ComputeHash([System.Text.Encoding]::UTF8.GetBytes([string]$envelope.StateJson))
        $computedHex = [BitConverter]::ToString($hashBytes).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha256.Dispose()
    }

    if (-not [string]::Equals($computedHex, [string]$envelope.Sha256, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Backup integrity check failed (SHA-256 mismatch) for '$BackupPath'."
    }

    $state = ([string]$envelope.StateJson) | ConvertFrom-Json -ErrorAction Stop
    $restoredRegistry = 0
    $restoredServices = 0
    $restoredTasks = 0
    $restoredOther = 0
    $errors = [System.Collections.Generic.List[string]]::new()

    $restoreRegistryStep = {
        param($RegPath, $RegName, $OrigValue, $OrigKind, [bool]$ExistedFlag)
        if (-not $ExistedFlag -or [string]$OrigValue -eq '__ABSENT__') {
            if (Test-Path -LiteralPath $RegPath) {
                if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters([string]$RegName) -and (Get-Command -Name 'Remove-KaanRegistryValueLiteral' -ErrorAction SilentlyContinue)) {
                    Remove-KaanRegistryValueLiteral -Path $RegPath -Name $RegName
                } else {
                    $props = Get-ItemProperty -LiteralPath $RegPath -ErrorAction SilentlyContinue
                    if ($null -ne $props -and $null -ne $props.PSObject.Properties[$RegName]) {
                        Remove-ItemProperty -LiteralPath $RegPath -Name $RegName -ErrorAction Stop
                    }
                }
            }
            return
        }

        $kind = if ([string]::IsNullOrWhiteSpace([string]$OrigKind)) { 'DWord' } else { [string]$OrigKind }
        $writeVal = $OrigValue
        if ($kind -eq 'Binary') {
            if ($writeVal -is [string]) {
                $writeVal = [Convert]::FromBase64String($writeVal)
            }
            if (-not (Test-Path -LiteralPath $RegPath)) {
                New-Item -Path $RegPath -Force | Out-Null
            }
            Set-ItemProperty -LiteralPath $RegPath -Name $RegName -Type Binary -Value ([byte[]]$writeVal) -Force -ErrorAction Stop
            return
        }
        if ($kind -eq 'MultiString') {
            $writeVal = [string[]]@($writeVal | ForEach-Object { [string]$_ })
        } elseif ($kind -eq 'DWord' -and $null -ne $writeVal) {
            $dw64 = [int64]$writeVal
            if ($dw64 -gt [int32]::MaxValue -and $dw64 -le [uint32]::MaxValue) {
                $writeVal = [System.BitConverter]::ToInt32([System.BitConverter]::GetBytes([uint32]$dw64), 0)
            } else {
                $writeVal = $dw64
            }
        } elseif ($kind -eq 'QWord' -and $null -ne $writeVal) {
            $writeVal = [int64]$writeVal
        }

        if ((Get-Command -Name 'Set-WinUtilRegistry' -ErrorAction SilentlyContinue) -and $kind -ne 'MultiString') {
            Set-WinUtilRegistry -Name $RegName -Path $RegPath -Type $kind -Value $writeVal
        } else {
            if (-not (Test-Path -LiteralPath $RegPath)) {
                New-Item -Path $RegPath -Force | Out-Null
            }
            Set-ItemProperty -LiteralPath $RegPath -Name $RegName -Type $kind -Value $writeVal -Force -ErrorAction Stop
        }
    }

    $restoreServiceStep = {
        param($SvcName, $StartType)
        if ([string]::IsNullOrWhiteSpace([string]$StartType)) { return $false }
        if (Get-Command -Name 'Set-WinUtilService' -ErrorAction SilentlyContinue) {
            Set-WinUtilService -Name $SvcName -StartupType $StartType
        } elseif (($PSVersionTable.PSVersion.Major -lt 7) -and ($StartType -eq 'AutomaticDelayedStart')) {
            Set-Service -Name $SvcName -StartupType Automatic -ErrorAction Stop
            $svcRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$SvcName"
            if (Test-Path -LiteralPath $svcRegPath) {
                Set-ItemProperty -LiteralPath $svcRegPath -Name 'DelayedAutoStart' -Type DWord -Value 1 -Force -ErrorAction Stop
            } else {
                sc.exe config $SvcName start= delayed-auto | Out-Null
                if ($LASTEXITCODE -ne 0) {
                    throw "sc.exe config failed with exit code $LASTEXITCODE"
                }
            }
        } else {
            Set-Service -Name $SvcName -StartupType $StartType -ErrorAction Stop
            if (($PSVersionTable.PSVersion.Major -lt 7) -and ($StartType -eq 'Automatic')) {
                $svcRegPath = "HKLM:\SYSTEM\CurrentControlSet\Services\$SvcName"
                if (Test-Path -LiteralPath $svcRegPath) {
                    Set-ItemProperty -LiteralPath $svcRegPath -Name 'DelayedAutoStart' -Type DWord -Value 0 -Force -ErrorAction SilentlyContinue
                }
            }
        }
        return $true
    }

    $hasSteps = ($null -ne $state.PSObject.Properties['Steps'] -and @($state.Steps).Count -gt 0)
    if ($hasSteps) {
        $orderedSteps = @($state.Steps | Sort-Object { [int]$_.Index } -Descending)
        foreach ($step in $orderedSteps) {
            if ($null -eq $step) { continue }
            $stepType = [string]$step.Type
            switch ($stepType) {
                'Registry' {
                    if ($null -eq $step.OriginalValue -and ($null -eq $step.PSObject.Properties['Existed'] -or $step.Existed -ne $false)) { continue }
                    if ($isDryRun) {
                        $restoredRegistry++
                        continue
                    }
                    try {
                        $existedVal = if ($null -ne $step.PSObject.Properties['Existed'] -and $null -ne $step.Existed) { [bool]$step.Existed } else { ([string]$step.OriginalValue -ne '__ABSENT__') }
                        & $restoreRegistryStep $step.Path $step.Name $step.OriginalValue $step.OriginalKind $existedVal
                        $restoredRegistry++
                    } catch {
                        $errors.Add("Registry $($step.Path)\$($step.Name): $($_.Exception.Message)")
                    }
                }
                'Service' {
                    $st = if ($step.PSObject.Properties['OriginalStartType'] -and -not [string]::IsNullOrWhiteSpace([string]$step.OriginalStartType)) {
                        [string]$step.OriginalStartType
                    } else {
                        [string]$step.OriginalValue
                    }
                    if ([string]::IsNullOrWhiteSpace($st)) { continue }
                    if ($isDryRun) {
                        $restoredServices++
                        continue
                    }
                    try {
                        if (& $restoreServiceStep $step.Name $st) { $restoredServices++ }
                    } catch {
                        $errors.Add("Service $($step.Name): $($_.Exception.Message)")
                    }
                }
                'ScheduledTask' {
                    $taskState = if ($step.PSObject.Properties['OriginalState'] -and -not [string]::IsNullOrWhiteSpace([string]$step.OriginalState)) {
                        [string]$step.OriginalState
                    } else {
                        [string]$step.OriginalValue
                    }
                    if ([string]::IsNullOrWhiteSpace($taskState)) { continue }
                    if ($isDryRun) {
                        $restoredTasks++
                        continue
                    }
                    try {
                        $tPath = if ($step.Path) { [string]$step.Path } else { "\" }
                        if (-not $tPath.EndsWith("\")) { $tPath += "\" }
                        if ($taskState -eq 'Disabled') {
                            Disable-ScheduledTask -TaskName ([string]$step.Name) -TaskPath $tPath -ErrorAction Stop | Out-Null
                        } else {
                            Enable-ScheduledTask -TaskName ([string]$step.Name) -TaskPath $tPath -ErrorAction Stop | Out-Null
                        }
                        $restoredTasks++
                    } catch {
                        $errors.Add("ScheduledTask $($step.Path)$($step.Name): $($_.Exception.Message)")
                    }
                }
                'PowerPlan' {
                    if ([string]::IsNullOrWhiteSpace([string]$step.OriginalValue)) { continue }
                    if ($isDryRun) {
                        $restoredOther++
                        continue
                    }
                    try {
                        $powercfgExe = Join-Path $env:SystemRoot 'System32\powercfg.exe'
                        $origPlan = [string]$step.OriginalValue
                        if (Test-Path -LiteralPath $origPlan -PathType Leaf) {
                            $impOut = & $powercfgExe -import $origPlan 2>&1 | Out-String
                            if ($LASTEXITCODE -ne 0) { throw "powercfg -import failed: $impOut" }
                            $guidMatch = [regex]::Match($impOut, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
                            if ($guidMatch.Success) {
                                & $powercfgExe -setactive $guidMatch.Value | Out-Null
                            }
                        } else {
                            & $powercfgExe -setactive $origPlan | Out-Null
                            if ($LASTEXITCODE -ne 0) { throw "powercfg -setactive $origPlan failed ($LASTEXITCODE)" }
                        }
                        $restoredOther++
                    } catch {
                        $errors.Add("PowerPlan $($step.Target): $($_.Exception.Message)")
                    }
                }
                'Command' {
                    if ([string]::IsNullOrWhiteSpace([string]$step.OriginalValue)) { continue }
                    if ($isDryRun) {
                        $restoredOther++
                        continue
                    }
                    try {
                        $sb = [scriptblock]::Create([string]$step.OriginalValue)
                        & $sb | Out-Null
                        $restoredOther++
                    } catch {
                        $errors.Add("Command $($step.Target): $($_.Exception.Message)")
                    }
                }
            }
        }
    } else {
        # Legacy v1: reverse Services then Registry for LIFO behavior
        $svcList = @($state.Services)
        if ($svcList.Count -gt 1) { [array]::Reverse($svcList) }
        foreach ($svc in $svcList) {
            if ($null -eq $svc -or [string]::IsNullOrWhiteSpace([string]$svc.StartType)) { continue }
            if ($isDryRun) {
                $restoredServices++
                continue
            }
            try {
                if (& $restoreServiceStep $svc.Name $svc.StartType) { $restoredServices++ }
            } catch {
                $errors.Add("Service $($svc.Name): $($_.Exception.Message)")
            }
        }

        $regList = @($state.Registry)
        if ($regList.Count -gt 1) { [array]::Reverse($regList) }
        foreach ($reg in $regList) {
            if ($null -eq $reg -or $null -eq $reg.Value) { continue }
            if ($isDryRun) {
                $restoredRegistry++
                continue
            }
            try {
                $regKind = if ($reg.PSObject.Properties['OriginalKind'] -and $reg.OriginalKind) { [string]$reg.OriginalKind } else { [string]$reg.Type }
                $existedVal = if ($reg.PSObject.Properties['Existed'] -and $null -ne $reg.Existed) { [bool]$reg.Existed } else { ([string]$reg.Value -ne '__ABSENT__') }
                & $restoreRegistryStep $reg.Path $reg.Name $reg.Value $regKind $existedVal
                $restoredRegistry++
            } catch {
                $errors.Add("Registry $($reg.Path)\$($reg.Name): $($_.Exception.Message)")
            }
        }
    }

    return [PSCustomObject]@{
        Success          = ($errors.Count -eq 0)
        RestoredRegistry = $restoredRegistry
        RestoredServices = $restoredServices
        RestoredTasks    = $restoredTasks
        RestoredOther    = $restoredOther
        Errors           = $errors.ToArray()
        BackupPath       = $BackupPath
        DryRun           = [bool]$isDryRun
    }
}
