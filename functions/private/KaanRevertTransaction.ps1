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

    if ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $null -ne $sync['KaanActiveRevertTx'] -and [object]::ReferenceEquals($sync['KaanActiveRevertTx'], $tx)) {
        $sync.Remove('KaanActiveRevertTx')
    }
    if ((Test-Path -LiteralPath 'variable:script:KaanActiveRevertTx') -and [object]::ReferenceEquals($script:KaanActiveRevertTx, $tx)) {
        $script:KaanActiveRevertTx = $null
    }

    if ($null -eq $tx) {
        return [pscustomobject]@{ Success = $true; Path = $null; EntryCount = 0; Skipped = $true; DryRun = [bool]$DryRun }
    }

    $isDryRun = $DryRun -or $tx.DryRun -or ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    if ($Cancel -or $tx.Steps.Count -eq 0) {
        return [pscustomobject]@{ Success = $true; Path = $null; EntryCount = 0; Skipped = $true; DryRun = [bool]$isDryRun }
    }

    return (Save-KaanTweakBackup -TweakKeys @($tx.TweakKeys) -BackupDir $tx.BackupDir -Steps @($tx.Steps) -CreateRestorePoint:$tx.CreateRestorePoint -DryRun:$isDryRun)
}
