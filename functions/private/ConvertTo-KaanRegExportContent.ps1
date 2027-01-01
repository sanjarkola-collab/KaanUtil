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

    if ($Path -match '^(HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command -Name 'Resolve-KaanRegistryTarget' -ErrorAction SilentlyContinue)) {
        $resolvedSnap = Resolve-KaanRegistryTarget -Path $Path
        if ($resolvedSnap -and $resolvedSnap.Ok -and -not [string]::IsNullOrWhiteSpace($resolvedSnap.ResolvedPath)) {
            $Path = $resolvedSnap.ResolvedPath
        }
    }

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
                    } elseif ($rawVal -is [int32] -or $rawVal -is [uint32]) {
                        $originalKind = 'DWord'
                        $originalValue = $rawVal
                    } elseif ($rawVal -is [int64] -or $rawVal -is [uint64]) {
                        $originalKind = 'QWord'
                        $originalValue = $rawVal
                    } elseif ($rawVal -is [string]) {
                        $originalKind = if ($defaultKind -eq 'ExpandString') { 'ExpandString' } else { 'String' }
                        $originalValue = $rawVal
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
