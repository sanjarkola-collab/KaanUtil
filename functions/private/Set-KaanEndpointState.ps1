function Get-KaanEndpointStatePath {
    Join-Path "$env:ProgramData\KaanToolbox\state" "endpoint-hardening.json"
}

function Get-KaanWDigestPath {
    # WDigest kimlik onbellegi ayni Lsa anahtarinda DEGIL ayri bir kovada tutulur:
    # farkli bir kayit defteri yolunda yasar ve LSA geri alma islemi WDigest'i
    # yanlislikla silmemelidir. Dosya duzeyinde bir $script: degiskeni runspace'lere
    # tasinmaz; orada $null olur ve Get-ItemProperty -Path $null LSA korumasini dusururdu.
    "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest"
}

function Test-KaanRiskyExclusionPath {
    # Tek tanim: Invoke-KaanEndpointHardening -ClearRiskyExclusions neyi kaldirir, kayit ve geri
    # ekleme de yalniz onu kabul eder. Whole path segments only: '\Temp' also matched '\Templates',
    # '\Temporary' or a game folder such as 'D:\Games\Tempest'. '\Temp' as a segment also covers
    # AppData\Local\Temp and Windows\Temp. A removed path can be re-added from the record.
    [CmdletBinding()]
    [OutputType([bool])]
    param([string]$Path)

    if ([string]::IsNullOrEmpty($Path)) { return $false }
    foreach ($pattern in @('^[A-Za-z]:\\?$', '(?i)\\Temp(\\|$)', '(?i)\\Downloads(\\|$)')) {
        # CultureInvariant: 5.1 + tr-TR'de 'I:\' -match '^[A-Za-z]:\\?$' False doner (I/ı).
        if ([regex]::IsMatch($Path, $pattern, 'IgnoreCase, CultureInvariant')) { return $true }
    }
    return $false
}

function Test-KaanTrustedStateFile {
    # ProgramData mirasi standart kullaniciya dosya OLUSTURMA hakki verir (bkz.
    # Set-KaanSecureDirectory); sahibi Get-KaanTrustedOwnerSid listesinde olmayan (SYSTEM / Administrators /
    # TrustedInstaller, bolunmus belirtec yoksa gecerli kullanici) ya da bir baglanti noktasi olan kayit
    # dosyasina yonetici haklariyla guvenilmez.
    [CmdletBinding()]
    [OutputType([bool])]
    param([string]$Path)

    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if ([bool]($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { return $false }
        $trustedOwners = @(Get-KaanTrustedOwnerSid)
        $ownerSid = (Get-Acl -LiteralPath $Path -ErrorAction Stop).GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        return ($trustedOwners -contains $ownerSid)
    } catch {
        return $false
    }
}

function Read-KaanEndpointState {
    # Trusted = $false: the file is there but Test-KaanTrustedStateFile refuses it, so every bucket
    # reads back empty. That is not "nothing recorded": callers must neither restore from, rewrite
    # nor delete such a record.
    $state = @{ Asr = @{}; Lsa = @{}; WDigest = @{}; Exclusions = [System.Collections.Generic.List[string]]::new(); Trusted = $true }
    $path = Get-KaanEndpointStatePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $state }

    # Only a trusted file is believed, for every bucket: the undo replays each of them with admin
    # rights (ASR actions, RunAsPPL, WDigest, exclusions), and every elevated rewrite writes them all
    # back with an Administrators owner, which would turn a planted file into one the undo trusts.
    # The owner is checked before the content is trusted; untrusted files over 512 KB are skipped
    # without parsing to prevent memory DoS. Smaller untrusted files are inspected only to emit a
    # warning when they actually contain entries, and every bucket is always returned empty.
    $state.Trusted = ((Test-KaanTrustedStateFile -Path $path) -eq $true)
    if (-not $state.Trusted) {
        $untrustedLen = try { (Get-Item -LiteralPath $path -Force -ErrorAction Stop).Length } catch { -1 }
        if ($untrustedLen -gt 524288) {
            Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Endpoint geri alma kaydi guvenilir degil; kayitli ASR/LSA/WDigest durumu ve Defender muafiyetleri yok sayildi."
            return $state
        }
    }
    $parseFailed = $false
    try {
        $stored = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
        foreach ($property in @($stored.Asr.PSObject.Properties)) { $state.Asr[$property.Name] = $property.Value }
        foreach ($property in @($stored.Lsa.PSObject.Properties)) { $state.Lsa[$property.Name] = $property.Value }
        # WDigest kovasi surum 1 durum dosyalarinda YOKTUR; eski dosyalar
        # okunurken null gelir ve bos kova korunur (ileri/geri uyumluluk).
        if ($null -ne $stored.WDigest) {
            foreach ($property in @($stored.WDigest.PSObject.Properties)) { $state.WDigest[$property.Name] = $property.Value }
        }
        # Exclusions (silinen Defender yol muafiyetleri) da surum 2'ye sonradan eklendi;
        # alan yoksa bos liste kalir. Bos/null ogeler atlanir.
        if ($null -ne $stored.Exclusions) {
            foreach ($item in @($stored.Exclusions | Where-Object { $null -ne $_ -and -not [string]::IsNullOrEmpty([string]$_) })) {
                $state.Exclusions.Add([string]$item)
            }
        }
    } catch {
        $parseFailed = $true
        if ($state.Trusted) {
            Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Endpoint geri alma durumu okunamadi: $($_.Exception.Message)"
        }
    }

    # Emptied after the try: a read that failed half way must not hand back part of an untrusted file
    if (-not $state.Trusted) {
        if ($parseFailed -or ($state.Asr.Count + $state.Lsa.Count + $state.WDigest.Count + $state.Exclusions.Count) -gt 0) {
            Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Endpoint geri alma kaydi guvenilir degil; kayitli ASR/LSA/WDigest durumu ve Defender muafiyetleri yok sayildi."
        }
        $state.Asr = @{}
        $state.Lsa = @{}
        $state.WDigest = @{}
        $state.Exclusions.Clear()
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

    # Kept in a variable: inside $(if ...) an empty list would become $null and a one-item list a
    # bare string, so the file would not always hold an array
    $exclusionList = @()
    if ($State.ContainsKey('Exclusions')) { $exclusionList = @($State.Exclusions) }
    $payload = [ordered]@{
        Version = 2
        UpdatedAt = (Get-Date).ToString("o")
        Asr = $State.Asr
        Lsa = $State.Lsa
        WDigest = $(if ($State.ContainsKey('WDigest')) { $State.WDigest } else { @{} })
        Exclusions = $exclusionList
    } | ConvertTo-Json -Depth 8
    $tempPath = "$path.tmp.$([Guid]::NewGuid().ToString('N'))"
    $swapPath = "$path.swap.$([Guid]::NewGuid().ToString('N')).bak"
    $encoding = New-Object Text.UTF8Encoding($true)

    try {
        [IO.File]::WriteAllText($tempPath, $payload, $encoding)
        # With UAC off (or the built-in Administrator) an elevated process creates files owned by its
        # user SID, which Test-KaanTrustedStateFile would refuse: the owner is set explicitly. Failing
        # to do so does not fail the write; the record is then simply not trusted by the undo.
        try {
            $acl = Get-Acl -LiteralPath $tempPath -ErrorAction Stop
            $acl.SetOwner([System.Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))
            Set-Acl -LiteralPath $tempPath -AclObject $acl -ErrorAction Stop
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Endpoint geri alma kaydinin sahibi Administrators yapilamadi: $($_.Exception.Message)"
        }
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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string[]]$AsrGuids = @(),
        [switch]$IncludeLsa,
        [switch]$IncludeWDigest,
        [string[]]$ExclusionPaths = @()
    )

    # Every bucket of the record is replayed with admin rights by the undo (ASR actions, RunAsPPL,
    # WDigest, exclusions). The state directory inherits the right to create files for standard
    # users, so it is locked down BEFORE anything is read or written; without that the record
    # cannot be trusted, nothing is saved and the caller does not make the change it guards.
    $secured = Set-KaanSecureDirectory -Path (Split-Path -Parent (Get-KaanEndpointStatePath)) -Component "Hardening"
    if ($secured -ne $true) {
        Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Endpoint geri alma kaydi dizini sertlestirilemedi; onceki durum kaydi olusturulmadi."
        return $false
    }

    # A record planted before the lock-down (owner: someone else) must not be read, merged with
    # the new entries and written back by this elevated process: that would make it look trusted.
    # It is set aside, not deleted, and the new record starts empty.
    $existingStatePath = Get-KaanEndpointStatePath
    if ((Test-Path -LiteralPath $existingStatePath -PathType Leaf) -and -not (Test-KaanTrustedStateFile -Path $existingStatePath)) {
        $asideName = "{0}.untrusted-{1}" -f (Split-Path -Leaf $existingStatePath), (Get-Date -Format 'yyyyMMddHHmmss')
        try {
            Rename-Item -LiteralPath $existingStatePath -NewName $asideName -ErrorAction Stop
            Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Guvenilmeyen endpoint geri alma kaydi kenara alindi: $asideName"
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Guvenilmeyen endpoint geri alma kaydi kenara alinamadi; onceki durum kaydi olusturulmadi: $($_.Exception.Message)"
            return $false
        }
    }

    $state = Read-KaanEndpointState
    # Still untrusted (the file came back, or the owner check failed this time): it reads back empty,
    # and writing the new entries over it would silently drop whatever it holds
    if (-not $state.Trusted) {
        Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Endpoint geri alma kaydi guvenilir degil; onceki durum kaydi olusturulmadi."
        return $false
    }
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
        $wdProperties = Get-ItemProperty -Path (Get-KaanWDigestPath) -ErrorAction SilentlyContinue
        foreach ($name in @("UseLogonCredential")) {
            if ($state.WDigest.ContainsKey($name)) { continue }
            $property = if ($wdProperties) { $wdProperties.PSObject.Properties[$name] } else { $null }
            $state.WDigest[$name] = [ordered]@{
                Exists = ($null -ne $property)
                Value = if ($property) { $property.Value } else { $null }
            }
        }
    }

    # Kaldirilacak Defender yol muafiyetleri: ilk kayit korunur, ayni yol (buyuk/kucuk harf
    # duyarsiz) ikinci kez eklenmez.
    foreach ($exclusionPath in $ExclusionPaths) {
        # Only what the cleanup itself removes is recorded (Test-KaanRiskyExclusionPath)
        if (-not (Test-KaanRiskyExclusionPath -Path $exclusionPath)) { continue }
        $alreadySaved = $false
        foreach ($saved in $state.Exclusions) {
            if ([string]::Equals($saved, $exclusionPath, [StringComparison]::OrdinalIgnoreCase)) {
                $alreadySaved = $true
                break
            }
        }
        if (-not $alreadySaved) { $state.Exclusions.Add($exclusionPath) }
    }

    Write-KaanEndpointState -State $state
    return $true
}

function Restore-KaanEndpointState {
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string[]]$AsrGuids = @(),
        [switch]$IncludeLsa,
        [switch]$IncludeWDigest,
        [switch]$IncludeExclusions,
        [switch]$DryRun
    )

    # Every bucket is replayed with admin rights on what the record says (Set/Remove-MpPreference,
    # RunAsPPL, WDigest, Add-MpPreference). The directory is locked down BEFORE the record is read,
    # so the file cannot be swapped after Read-KaanEndpointState has checked its owner.
    $directorySecured = $true
    if (-not $DryRun) {
        $directorySecured = ((Set-KaanSecureDirectory -Path (Split-Path -Parent (Get-KaanEndpointStatePath)) -Component "Hardening") -eq $true)
    }

    $state = Read-KaanEndpointState
    # An untrusted record reads back empty. That is not "nothing recorded" (which would report the
    # exclusions as restored and delete the file once every bucket is empty): it is a failure, also
    # in DryRun, and the record is left exactly as found. Writing it back from this elevated process
    # would give a planted file an Administrators owner, and the next undo would believe it.
    if (-not $directorySecured -or -not $state.Trusted) {
        Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Endpoint geri alma kaydi guvenilir degil (sahip/dizin); ASR/LSA/WDigest ve Defender muafiyetleri geri alinmadi."
        return $false
    }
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
                Add-MpPreference -AttackSurfaceReductionRules_Ids @($guid) -AttackSurfaceReductionRules_Actions @([int]$saved.Action) -ErrorAction Stop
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
                } elseif ($null -ne (Get-ItemProperty -Path $lsaPath -Name $name -ErrorAction SilentlyContinue)) {
                    # Stop: a failed removal used to drop the record with the value still in place
                    Remove-ItemProperty -Path $lsaPath -Name $name -Force -ErrorAction Stop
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
                    Set-ItemProperty -Path (Get-KaanWDigestPath) -Name $name -Type DWord -Value ([int]$saved.Value) -Force -ErrorAction Stop
                } elseif ($null -ne (Get-ItemProperty -Path (Get-KaanWDigestPath) -Name $name -ErrorAction SilentlyContinue)) {
                    Remove-ItemProperty -Path (Get-KaanWDigestPath) -Name $name -Force -ErrorAction Stop
                }
                $state.WDigest.Remove($name)
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "WDigest geri alinamadi ($name): $($_.Exception.Message)"
                $success = $false
            }
        }
    }

    if ($IncludeExclusions) {
        # An untrusted record never gets here (see above), so an empty list really is nothing recorded
        if ($state.Exclusions.Count -eq 0) {
            Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "Geri getirilecek kayitli Defender muafiyeti yok."
        } elseif ($DryRun) {
            foreach ($exclusionPath in @($state.Exclusions)) {
                # The preview shows the set a real restore would re-add
                if (Test-KaanRiskyExclusionPath -Path $exclusionPath) {
                    Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "[DryRun] Defender muafiyeti geri eklenecek: $exclusionPath"
                } else {
                    Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "[DryRun] Beklenmeyen muafiyet kaydi atlanacak: $exclusionPath"
                }
            }
        } else {
            Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Kaldirilan riskli Defender muafiyetleri geri ekleniyor; bu klasorler yeniden taranmayacak."
            foreach ($exclusionPath in @($state.Exclusions)) {
                # The cleanup only ever records drive roots and Temp / Downloads folders
                if (-not (Test-KaanRiskyExclusionPath -Path $exclusionPath)) {
                    Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Beklenmeyen muafiyet kaydi atlandi: $exclusionPath"
                    $null = $state.Exclusions.Remove($exclusionPath)
                    continue
                }
                try {
                    Add-MpPreference -ExclusionPath $exclusionPath -ErrorAction Stop
                    $null = $state.Exclusions.Remove($exclusionPath)
                } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Defender muafiyeti geri eklenemedi ($exclusionPath): $($_.Exception.Message)"
                    $success = $false
                }
            }
        }
    }

    if (-not $DryRun) {
        if ($state.Asr.Count -eq 0 -and $state.Lsa.Count -eq 0 -and $state.WDigest.Count -eq 0 -and $state.Exclusions.Count -eq 0) {
            Remove-Item -LiteralPath (Get-KaanEndpointStatePath) -Force -ErrorAction SilentlyContinue
        } else {
            Write-KaanEndpointState -State $state
        }
    }
    return $success
}
function Set-KaanEndpointState {
    <#
    .SYNOPSIS
        Primary entrypoint and manager for endpoint hardening state persistence and restoration.
    .DESCRIPTION
        Saves or restores the pre-change endpoint security configuration across Attack Surface
        Reduction (ASR) rules, Local Security Authority (LSA) protection, WDigest credentials,
        and Microsoft Defender exclusions.
        Delegates to Save-KaanEndpointState and Restore-KaanEndpointState.
    .PARAMETER Action
        Operation to execute: 'Save', 'Restore', 'Read', or 'Path'. Default is determined by parameters:
        'Restore' if -Restore/-Undo is passed, otherwise 'Save'.
    .PARAMETER AsrGuids
        ASR rule GUIDs to record or restore.
    .PARAMETER IncludeLsa
        Whether LSA protection state (RunAsPPL, RunAsPPLBoot) is included.
    .PARAMETER IncludeWDigest
        Whether WDigest credential caching state (UseLogonCredential) is included.
    .PARAMETER ExclusionPaths
        Defender exclusion paths to record for subsequent safe restoration.
    .PARAMETER IncludeExclusions
        Whether previously removed Defender exclusions should be restored.
    .PARAMETER Restore
        Switch specifying state restoration instead of saving.
    .PARAMETER Undo
        Alias for -Restore.
    .PARAMETER DryRun
        Simulates state saving or restoration without modifying system state or files.
    .OUTPUTS
        [bool] or [hashtable] depending on action.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Returns bool or hashtable depending on Action.')]
    param(
        [ValidateSet('Save', 'Restore', 'Read', 'Path')]
        [string]$Action,

        [string[]]$AsrGuids = @(),
        [switch]$IncludeLsa,
        [switch]$IncludeWDigest,
        [string[]]$ExclusionPaths = @(),
        [switch]$IncludeExclusions,
        [switch]$Restore,
        [switch]$Undo,
        [switch]$DryRun
    )

    if ($Action -eq 'Path') {
        return (Get-KaanEndpointStatePath)
    }
    if ($Action -eq 'Read') {
        return (Read-KaanEndpointState)
    }

    $syncDryRun = ($null -ne $sync -and ($sync -is [System.Collections.IDictionary]) -and $sync['DryRun'] -eq $true)
    $isDryRun = [bool]$DryRun -or $syncDryRun

    $isRestore = $Restore -or $Undo -or ($Action -eq 'Restore')
    if ($isRestore) {
        return (Restore-KaanEndpointState `
            -AsrGuids $AsrGuids `
            -IncludeLsa:$IncludeLsa `
            -IncludeWDigest:$IncludeWDigest `
            -IncludeExclusions:$IncludeExclusions `
            -DryRun:$isDryRun)
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Hardening" -Message "[DryRun] Endpoint durumu kaydedilecek (dosya yazilmadi)."
        return $true
    }

    return (Save-KaanEndpointState `
        -AsrGuids $AsrGuids `
        -IncludeLsa:$IncludeLsa `
        -IncludeWDigest:$IncludeWDigest `
        -ExclusionPaths $ExclusionPaths)
}
