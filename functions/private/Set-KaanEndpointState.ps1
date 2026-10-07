function Get-KaanEndpointStatePath {
    Join-Path "$env:ProgramData\KaanToolbox\state" "endpoint-hardening.json"
}

# WDigest kimlik onbellegi ayni Lsa anahtarinda DEGIL ayri bir kovada tutulur:
# farkli bir kayit defteri yolunda yasar ve LSA geri alma islemi WDigest'i
# yanlislikla silmemelidir.
$script:KaanWDigestPath = "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest"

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
    # Set-KaanSecureDirectory); sahibi SYSTEM / Administrators / TrustedInstaller olmayan ya da
    # bir baglanti noktasi olan kayit dosyasina yonetici haklariyla guvenilmez.
    [CmdletBinding()]
    [OutputType([bool])]
    param([string]$Path)

    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        if ([bool]($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { return $false }
        $trustedOwners = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464')
        $ownerSid = (Get-Acl -LiteralPath $Path -ErrorAction Stop).GetOwner([System.Security.Principal.SecurityIdentifier]).Value
        return ($trustedOwners -contains $ownerSid)
    } catch {
        return $false
    }
}

function Read-KaanEndpointState {
    $state = @{ Asr = @{}; Lsa = @{}; WDigest = @{}; Exclusions = [System.Collections.Generic.List[string]]::new() }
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
        # Exclusions (silinen Defender yol muafiyetleri) da surum 2'ye sonradan eklendi;
        # alan yoksa bos liste kalir. Bos/null ogeler atlanir.
        # Only a trusted file's exclusions are believed: every elevated rewrite (ASR / LSA Save and
        # Restore included) writes this list back, and that would turn a planted file into one the
        # undo trusts. Asr / Lsa / WDigest are read as before.
        if ($null -ne $stored.Exclusions) {
            $items = @($stored.Exclusions | Where-Object { $null -ne $_ -and -not [string]::IsNullOrEmpty([string]$_) })
            if ($items.Count -gt 0) {
                if (Test-KaanTrustedStateFile -Path $path) {
                    foreach ($item in $items) { $state.Exclusions.Add([string]$item) }
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Endpoint geri alma kaydi guvenilir degil; kayitli Defender muafiyetleri yok sayildi."
                }
            }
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
    param(
        [string[]]$AsrGuids = @(),
        [switch]$IncludeLsa,
        [switch]$IncludeWDigest,
        [string[]]$ExclusionPaths = @()
    )

    # A recorded exclusion is re-added with admin rights by the undo. The state directory inherits
    # the right to create files for standard users, so it is locked down BEFORE anything is read
    # or written; without that the record cannot be trusted and nothing is removed.
    if (@($ExclusionPaths | Where-Object { Test-KaanRiskyExclusionPath -Path $_ }).Count -gt 0) {
        $secured = Set-KaanSecureDirectory -Path (Split-Path -Parent (Get-KaanEndpointStatePath)) -Component "Hardening"
        if ($secured -ne $true) {
            Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Endpoint geri alma kaydi dizini sertlestirilemedi; Defender muafiyetleri icin kayit olusturulmadi."
            return $false
        }

        # A record planted before the lock-down (owner: someone else) must not be read, merged with
        # the new paths and written back by this elevated process: that would make it look trusted.
        # It is set aside, not deleted, and the new record starts empty.
        $existingStatePath = Get-KaanEndpointStatePath
        if ((Test-Path -LiteralPath $existingStatePath -PathType Leaf) -and -not (Test-KaanTrustedStateFile -Path $existingStatePath)) {
            $asideName = "{0}.untrusted-{1}" -f (Split-Path -Leaf $existingStatePath), (Get-Date -Format 'yyyyMMddHHmmss')
            try {
                Rename-Item -LiteralPath $existingStatePath -NewName $asideName -ErrorAction Stop
                Write-KaanUiLog -Level "WARN" -Component "Hardening" -Message "Guvenilmeyen endpoint geri alma kaydi kenara alindi: $asideName"
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Guvenilmeyen endpoint geri alma kaydi kenara alinamadi; Defender muafiyetleri icin kayit olusturulmadi: $($_.Exception.Message)"
                return $false
            }
        }
    }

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
    param(
        [string[]]$AsrGuids = @(),
        [switch]$IncludeLsa,
        [switch]$IncludeWDigest,
        [switch]$IncludeExclusions,
        [switch]$DryRun
    )

    # Re-adding exclusions runs Add-MpPreference with admin rights on what the record says. The
    # directory is locked down and the file's owner checked BEFORE the record is read (a check
    # after reading would leave a window to swap the file), and only then is the record believed.
    $exclusionsTrusted = $true
    if ($IncludeExclusions -and -not $DryRun) {
        $stateDirectory = Split-Path -Parent (Get-KaanEndpointStatePath)
        $exclusionsTrusted = ((Set-KaanSecureDirectory -Path $stateDirectory -Component "Hardening") -eq $true)
        if ($exclusionsTrusted -and (Test-Path -LiteralPath (Get-KaanEndpointStatePath) -PathType Leaf)) {
            $exclusionsTrusted = ((Test-KaanTrustedStateFile -Path (Get-KaanEndpointStatePath)) -eq $true)
        }
    }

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

    if ($IncludeExclusions) {
        # First: Read-KaanEndpointState returns an empty list for an untrusted file, so asking
        # "is there anything recorded" before this would report success for a record nobody trusts
        if (-not $DryRun -and -not $exclusionsTrusted) {
            Write-KaanUiLog -Level "ERROR" -Component "Hardening" -Message "Endpoint geri alma kaydi guvenilir degil (sahip/dizin); Defender muafiyetleri geri eklenmedi."
            $success = $false
        } elseif ($state.Exclusions.Count -eq 0) {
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

    # An untrusted record is left exactly as found: writing it back from this elevated process would
    # give a planted file an Administrators owner, and the next undo would believe it.
    if (-not $DryRun -and $exclusionsTrusted) {
        if ($state.Asr.Count -eq 0 -and $state.Lsa.Count -eq 0 -and $state.WDigest.Count -eq 0 -and $state.Exclusions.Count -eq 0) {
            Remove-Item -LiteralPath (Get-KaanEndpointStatePath) -Force -ErrorAction SilentlyContinue
        } else {
            Write-KaanEndpointState -State $state
        }
    }
    return $success
}
