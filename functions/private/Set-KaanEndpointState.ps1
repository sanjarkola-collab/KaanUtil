function Get-KaanEndpointStatePath {
    Join-Path "$env:ProgramData\KaanToolbox\state" "endpoint-hardening.json"
}

# WDigest kimlik onbellegi ayni Lsa anahtarinda DEGIL ayri bir kovada tutulur:
# farkli bir kayit defteri yolunda yasar ve LSA geri alma islemi WDigest'i
# yanlislikla silmemelidir.
$script:KaanWDigestPath = "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest"

function Read-KaanEndpointState {
    $state = @{ Asr = @{}; Lsa = @{}; WDigest = @{} }
    $path = Get-KaanEndpointStatePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $state }

    try {
        $stored = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        foreach ($property in @($stored.Asr.PSObject.Properties)) { $state.Asr[$property.Name] = $property.Value }
        foreach ($property in @($stored.Lsa.PSObject.Properties)) { $state.Lsa[$property.Name] = $property.Value }
        # WDigest kovasi surum 1 durum dosyalarinda YOKTUR; eski dosyalar
        # okunurken null gelir ve bos kova korunur (ileri/geri uyumluluk).
        if ($null -ne $stored.WDigest) {
            foreach ($property in @($stored.WDigest.PSObject.Properties)) { $state.WDigest[$property.Name] = $property.Value }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Endpoint geri alma durumu okunamadi: $($_.Exception.Message)"
    }
    return $state
}

function Write-KaanEndpointState {
    param([Parameter(Mandatory)][hashtable]$State)

    $path = Get-KaanEndpointStatePath
    $directory = Split-Path -Parent $path
    if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
        New-Item -Path $directory -ItemType Directory -Force | Out-Null
    }

    $payload = [ordered]@{
        Version = 2
        UpdatedAt = (Get-Date).ToString("o")
        Asr = $State.Asr
        Lsa = $State.Lsa
        WDigest = $(if ($State.ContainsKey('WDigest')) { $State.WDigest } else { @{} })
    } | ConvertTo-Json -Depth 8
    $tempPath = "$path.tmp.$([Guid]::NewGuid().ToString('N'))"
    $swapPath = "$path.swap.$([Guid]::NewGuid().ToString('N')).bak"
    $encoding = New-Object Text.UTF8Encoding($true)

    try {
        [IO.File]::WriteAllText($tempPath, $payload, $encoding)
        if (Test-Path -LiteralPath $path -PathType Leaf) {
            [IO.File]::Replace($tempPath, $path, $swapPath, $true)
        } else {
            Move-Item -LiteralPath $tempPath -Destination $path
        }
    } finally {
        Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $swapPath -Force -ErrorAction SilentlyContinue
    }
}

function Save-KaanEndpointState {
    [CmdletBinding()]
    param(
        [string[]]$AsrGuids = @(),
        [switch]$IncludeLsa,
        [switch]$IncludeWDigest
    )

    $state = Read-KaanEndpointState
    if ($AsrGuids.Count -gt 0) {
        $preference = Get-MpPreference -ErrorAction Stop
        $existingIds = @($preference.AttackSurfaceReductionRules_Ids)
        $existingActions = @($preference.AttackSurfaceReductionRules_Actions)
        foreach ($guid in @($AsrGuids | Select-Object -Unique)) {
            if ($state.Asr.ContainsKey($guid)) { continue }
            $foundIndex = -1
            for ($index = 0; $index -lt $existingIds.Count; $index++) {
                if ([string]::Equals([string]$existingIds[$index], $guid, [StringComparison]::OrdinalIgnoreCase)) {
                    $foundIndex = $index
                    break
                }
            }
            $state.Asr[$guid] = [ordered]@{
                Exists = ($foundIndex -ge 0)
                Action = if ($foundIndex -ge 0 -and $foundIndex -lt $existingActions.Count) { [int]$existingActions[$foundIndex] } else { $null }
            }
        }
    }

    if ($IncludeLsa) {
        $lsaPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa"
        $lsaProperties = Get-ItemProperty -Path $lsaPath -ErrorAction SilentlyContinue
        foreach ($name in @("RunAsPPL", "RunAsPPLBoot")) {
            if ($state.Lsa.ContainsKey($name)) { continue }
            $property = if ($lsaProperties) { $lsaProperties.PSObject.Properties[$name] } else { $null }
            $state.Lsa[$name] = [ordered]@{
                Exists = ($null -ne $property)
                Value = if ($property) { $property.Value } else { $null }
            }
        }
    }

    if ($IncludeWDigest) {
        $wdProperties = Get-ItemProperty -Path $script:KaanWDigestPath -ErrorAction SilentlyContinue
        foreach ($name in @("UseLogonCredential")) {
            if ($state.WDigest.ContainsKey($name)) { continue }
            $property = if ($wdProperties) { $wdProperties.PSObject.Properties[$name] } else { $null }
            $state.WDigest[$name] = [ordered]@{
                Exists = ($null -ne $property)
                Value = if ($property) { $property.Value } else { $null }
            }
        }
    }

    Write-KaanEndpointState -State $state
    return $true
}

function Restore-KaanEndpointState {
    [CmdletBinding()]
    param(
        [string[]]$AsrGuids = @(),
        [switch]$IncludeLsa,
        [switch]$IncludeWDigest,
        [switch]$DryRun
    )

    $state = Read-KaanEndpointState
    $success = $true

    foreach ($guid in @($AsrGuids | Select-Object -Unique)) {
        if (-not $state.Asr.ContainsKey($guid)) {
            Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "ASR icin onceki durum kaydi yok; degistirilmedi: $guid"
            $success = $false
            continue
        }
        $saved = $state.Asr[$guid]
        if ($DryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "[DryRun] ASR onceki durumuna dondurulecek: $guid"
            continue
        }
        try {
            if ([bool]$saved.Exists) {
                Set-MpPreference -AttackSurfaceReductionRules_Ids @($guid) -AttackSurfaceReductionRules_Actions @([int]$saved.Action) -ErrorAction Stop
            } else {
                Remove-MpPreference -AttackSurfaceReductionRules_Ids @($guid) -ErrorAction Stop
            }
            $state.Asr.Remove($guid)
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "ASR geri alinamadi ($guid): $($_.Exception.Message)"
            $success = $false
        }
    }

    if ($IncludeLsa) {
        $lsaPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa"
        foreach ($name in @("RunAsPPL", "RunAsPPLBoot")) {
            if (-not $state.Lsa.ContainsKey($name)) {
                Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "LSA icin onceki durum kaydi yok; degistirilmedi: $name"
                $success = $false
                continue
            }
            $saved = $state.Lsa[$name]
            if ($DryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "[DryRun] LSA onceki durumuna dondurulecek: $name"
                continue
            }
            try {
                if ([bool]$saved.Exists) {
                    Set-ItemProperty -Path $lsaPath -Name $name -Type DWord -Value ([int]$saved.Value) -Force -ErrorAction Stop
                } else {
                    Remove-ItemProperty -Path $lsaPath -Name $name -Force -ErrorAction SilentlyContinue
                }
                $state.Lsa.Remove($name)
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "LSA geri alinamadi ($name): $($_.Exception.Message)"
                $success = $false
            }
        }
    }

    if ($IncludeWDigest) {
        foreach ($name in @("UseLogonCredential")) {
            if (-not $state.WDigest.ContainsKey($name)) {
                Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "WDigest icin onceki durum kaydi yok; degistirilmedi: $name"
                $success = $false
                continue
            }
            $saved = $state.WDigest[$name]
            if ($DryRun) {
                Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "[DryRun] WDigest onceki durumuna dondurulecek: $name"
                continue
            }
            try {
                if ([bool]$saved.Exists) {
                    Set-ItemProperty -Path $script:KaanWDigestPath -Name $name -Type DWord -Value ([int]$saved.Value) -Force -ErrorAction Stop
                } else {
                    Remove-ItemProperty -Path $script:KaanWDigestPath -Name $name -Force -ErrorAction SilentlyContinue
                }
                $state.WDigest.Remove($name)
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "WDigest geri alinamadi ($name): $($_.Exception.Message)"
                $success = $false
            }
        }
    }

    if (-not $DryRun) {
        if ($state.Asr.Count -eq 0 -and $state.Lsa.Count -eq 0 -and $state.WDigest.Count -eq 0) {
            Remove-Item -LiteralPath (Get-KaanEndpointStatePath) -Force -ErrorAction SilentlyContinue
        } else {
            Write-KaanEndpointState -State $state
        }
    }
    return $success
}
