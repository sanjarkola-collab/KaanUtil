function ConvertTo-KaanPolicyKey {
    <#
    .SYNOPSIS
        One key for a registry value however its path is spelled (HKLM:\, Registry::, PSPath).
    #>
    param([string]$Path, [string]$Name)

    $p = [string]$Path -replace '^Microsoft\.PowerShell\.Core\\Registry::', '' -replace '^Registry::', ''
    $p = $p -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM:\' -replace '^HKEY_CURRENT_USER\\', 'HKCU:\'
    $p = $p -replace '^HKEY_USERS\\(S-1-5-21-[^\\]+)\\', 'HKCU:\' -replace '^HKU:\\(S-1-5-21-[^\\]+)\\', 'HKCU:\'
    $p = $p -replace '^HKEY_USERS\\', 'HKU:\'
    return ("{0}|{1}" -f $p.TrimEnd('\'), $Name).ToUpperInvariant()
}

function Get-KaanPolicyLedger {
    <#
    .SYNOPSIS
        Every value another live policy bundle backup records: key -> Bundle, Previous.
    .DESCRIPTION
        Several bundles write the same values: TurnOffWindowsCopilot (Copilot, RecallShield,
        AiDebloat), DisableClickToDo, SystemResponsiveness and Win32PrioritySeparation (the MMCSS
        and priority bundles). Each backup is first-wins for its own bundle only, so the second
        bundle applied recorded the first one's tweak as its original, and undoing them in the
        order they were applied wrote the tweak back. The oldest record of a value is its original.

        Only trusted backups in the hardened root count; a retired one (.restored) does not. Age is
        the timestamp in the file name: a backup rewritten later (a value appended, an original
        handed over) keeps its place.
    .OUTPUTS
        [hashtable] keyed by ConvertTo-KaanPolicyKey: Bundle, Previous, Stamp, File
    #>
    param(
        [Parameter(Mandatory)][string]$ExcludeBundle,
        [string]$Component = "Policy"
    )

    $ledger = @{}
    try {
        $root = Get-KaanBackupRoot
        if ([string]::IsNullOrWhiteSpace($root) -or -not (Test-Path -LiteralPath $root -PathType Container)) { return $ledger }
        if ([bool]((Get-Item -LiteralPath $root -Force -ErrorAction Stop).Attributes -band [System.IO.FileAttributes]::ReparsePoint)) { return $ledger }

        $files = foreach ($file in @(Get-ChildItem -LiteralPath $root -Filter 'Policy_*.json' -File -ErrorAction SilentlyContinue)) {
            $match = [regex]::Match($file.Name, '^Policy_(?<name>.+)_(?<stamp>\d{8}_\d{6}(?:_\d{3})?)\.json$')
            if (-not $match.Success -or [string]::Equals($match.Groups['name'].Value, $ExcludeBundle, [StringComparison]::OrdinalIgnoreCase)) { continue }
            [pscustomobject]@{ File = $file; Bundle = $match.Groups['name'].Value; Stamp = $match.Groups['stamp'].Value }
        }
        foreach ($candidate in @($files | Sort-Object Stamp, { $_.File.LastWriteTimeUtc })) {
            if (-not (Test-KaanTrustedStateFile -Path $candidate.File.FullName)) { continue }
            try {
                $parsed = Get-Content -LiteralPath $candidate.File.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            } catch {
                continue
            }
            foreach ($entry in @($parsed)) {
                if ($null -eq $entry -or [string]::IsNullOrWhiteSpace([string]$entry.Name)) { continue }
                $key = ConvertTo-KaanPolicyKey -Path $entry.Path -Name $entry.Name
                if (-not $ledger.ContainsKey($key)) {
                    $ledger[$key] = [pscustomobject]@{ Bundle = $candidate.Bundle; Previous = $entry.Previous; Stamp = $candidate.Stamp; File = $candidate.File }
                }
            }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component $Component -Message "Diger demetlerin yedekleri okunamadi; ortak degerler bu demetin kendi kaydiyla islenecek: $($_.Exception.Message)"
    }
    return $ledger
}

function Set-KaanPolicyBundle {
    <#
    .SYNOPSIS
        Bir kayit defteri degeri demetini, ONCEKI DURUMU YEDEKLEYEREK uygular.
    .DESCRIPTION
        %100 Durumsal Geri Alma icin ortak altyapi. Her demet
        C:\ProgramData\KaanToolbox\backups\Policy_<Ad>_<zaman>.json altina
        ONCEKI degerleriyle yazilir; deger hic yoksa '__ABSENT__' isaretlenir,
        boylece geri alma sifira degil GERCEK ORIJINAL duruma doner.
    .PARAMETER Values
        @{ Path=...; Name=...; Type=...; Value=... } nesnelerinden olusan dizi.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)][string]$BundleName,
        [Parameter(Mandatory = $true)][object[]]$Values,
        [string]$Component = "Policy",
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess($BundleName, "Kayit defteri politika demetini uygula")) {
        return $false
    }
    $snapshot  = New-Object System.Collections.Generic.List[object]
    # Values another live bundle already backed up: their true original is in that backup
    $ledger = if ($isDryRun) { @{} } else { Get-KaanPolicyLedger -ExcludeBundle $BundleName -Component $Component }

    foreach ($item in $Values) {
        $existing = '__ABSENT__'
        $readPath = [string]$item.Path
        if ($readPath -match '^(HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command -Name 'Resolve-KaanRegistryTarget' -ErrorAction SilentlyContinue)) {
            $resolvedRead = Resolve-KaanRegistryTarget -Path $readPath
            if ($resolvedRead -and $resolvedRead.Ok -and -not [string]::IsNullOrWhiteSpace($resolvedRead.ResolvedPath)) {
                $readPath = $resolvedRead.ResolvedPath
            }
        }
        try {
            if (Test-Path -LiteralPath $readPath) {
                $rawReadOk = $false
                if ([string]$item.Type -eq 'ExpandString') {
                    $hiveM = [regex]::Match($readPath, '^(?:Microsoft\.PowerShell\.Core\\Registry::|Registry::)?(?:(?<hive>HKLM|HKCU|HKEY_LOCAL_MACHINE|HKEY_CURRENT_USER):?\\|HKEY_USERS\\(?<sid>[^\\]+)\\|HKU:\\(?<sid2>[^\\]+)\\)(?<subKey>.+)$', 'IgnoreCase, CultureInvariant')
                    if ($hiveM.Success) {
                        $baseHive = if ($hiveM.Groups['sid'].Success -or $hiveM.Groups['sid2'].Success) {
                            [Microsoft.Win32.Registry]::Users
                        } elseif ($hiveM.Groups['hive'].Value -match '^(HKLM|HKEY_LOCAL_MACHINE)$') {
                            [Microsoft.Win32.Registry]::LocalMachine
                        } else {
                            [Microsoft.Win32.Registry]::CurrentUser
                        }
                        $subP = if ($hiveM.Groups['sid'].Success) { $hiveM.Groups['sid'].Value + '\' + $hiveM.Groups['subKey'].Value }
                                elseif ($hiveM.Groups['sid2'].Success) { $hiveM.Groups['sid2'].Value + '\' + $hiveM.Groups['subKey'].Value }
                                else { $hiveM.Groups['subKey'].Value }
                        $rk = $baseHive.OpenSubKey($subP, $false)
                        if ($null -ne $rk) {
                            try {
                                $rawVal = $rk.GetValue([string]$item.Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
                                if ($null -ne $rawVal) { $existing = $rawVal }
                                $rawReadOk = $true
                            } finally { $rk.Dispose() }
                        }
                    }
                }
                if (-not $rawReadOk) {
                    $prop = Get-ItemProperty -LiteralPath $readPath -Name $item.Name -ErrorAction SilentlyContinue
                    if ($null -ne $prop -and $null -ne $prop.PSObject.Properties[$item.Name] -and $null -ne $prop.$($item.Name)) { $existing = $prop.$($item.Name) }
                }
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component $Component -Message "Onceki deger okunamadi ($readPath\$($item.Name)): $($_.Exception.Message)"
        }
        # The value read now may be another bundle's tweak (TurnOffWindowsCopilot after Copilot,
        # SystemResponsiveness after the gaming MMCSS bundle); recorded as the original, undo would
        # write the tweak back
        $owner = $ledger[(ConvertTo-KaanPolicyKey -Path $item.Path -Name $item.Name)]
        if ($null -ne $owner) {
            $existing = $owner.Previous
            Write-KaanUiLog -Level "INFO" -Component $Component -Message "$($item.Path)\$($item.Name): gercek orijinal '$($owner.Bundle)' demetinin yedeginden alindi."
        }
        $snapshot.Add([pscustomobject]@{
            Path = $item.Path; Name = $item.Name; Type = $item.Type; Previous = $existing
        })
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component $Component -Message "[DryRun] $BundleName -> $($Values.Count) kayit defteri degeri yazilacak, onceki durum yedeklenecek."
        foreach ($item in $Values) {
            Write-KaanUiLog -Level "INFO" -Component $Component -Message ("[DryRun]   {0}\{1} = {2}" -f $item.Path, $item.Name, $item.Value)
        }
        return $true
    }

    try {
        # KRITIK: Ayni demet IKINCI kez uygulanirsa, o anda okunan
        # "onceki" degerler ARTIK BIZIM YAZDIGIMIZ degerlerdir. Yeni bir yedek
        # yazmak, gercek Windows orijinalini iceren ilk yedegin uzerine daha
        # yeni bir dosya koyar; Restore en yeniyi sectigi icin geri alma
        # DEGISTIRILMIS degeri yukler ve sessizce NO-OP'a doner.
        # Bu yuzden: ilk yedek KAZANIR, sonraki uygulamalar yedegi tazelemez.
        # Yedek yonetici haklariyla geri yuklenir: yalniz sertlestirilmis kokte yazilir ve
        # sahibi guvenilir olani okunur (Get-KaanTrustedBackupFile / Save-KaanTrustedBackupFile).
        $existingBackup = Get-KaanTrustedBackupFile -Filter ("Policy_{0}_*.json" -f $BundleName) -Component $Component
        $exactBakRx = '^Policy_' + [regex]::Escape($BundleName) + '_\d{8}_\d{6}(?:_\d{3})?\.json$'
        if ($existingBackup -and $existingBackup.Name -notmatch $exactBakRx) {
            $existingBackup = $null
            $searchRoots = @((Get-KaanBackupRoot), (Get-KaanLegacyBackupRoot)) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            foreach ($sRoot in $searchRoots) {
                if (-not (Test-Path -LiteralPath $sRoot -PathType Container)) { continue }
                $exactHit = @(Get-ChildItem -LiteralPath $sRoot -Filter ("Policy_{0}_*.json" -f $BundleName) -File -ErrorAction SilentlyContinue |
                    Where-Object { $_.Name -match $exactBakRx } | Sort-Object LastWriteTime) |
                    Where-Object { Test-KaanTrustedStateFile -Path $_.FullName } | Select-Object -First 1
                if ($exactHit) { $existingBackup = $exactHit; break }
            }
        }
        $createdNewBackup = $false
        $backupPath = $null

        if ($existingBackup) {
            # Kayitli degerlere dokunulmaz; ama bu uygulamada ilk kez yazilan bir deger (orn. yeni
            # bir adaptorun arayuz GUID'i) yedege eklenir, yoksa yazilir ama hic geri alinmazdi.
            $parsed = Get-Content -LiteralPath $existingBackup.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            $saved = @($parsed | Where-Object { $null -ne $_ })
            $savedKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            foreach ($entry in $saved) { [void]$savedKeys.Add((ConvertTo-KaanPolicyKey -Path ([string]$entry.Path) -Name ([string]$entry.Name))) }
            $missing = @($snapshot | Where-Object { -not $savedKeys.Contains((ConvertTo-KaanPolicyKey -Path ([string]$_.Path) -Name ([string]$_.Name))) })
            if ($missing.Count -gt 0) {
                $backupPath = Save-KaanTrustedBackupFile -Name $existingBackup.Name -Content (ConvertTo-Json -InputObject @($saved + $missing) -Depth 4) -Replaces $existingBackup -Component $Component
                Write-KaanUiLog -Level "INFO" -Component $Component -Message "Orijinal durum yedegi korunuyor; ilk kez yazilan $($missing.Count) deger eklendi: $backupPath"
            } else {
                Write-KaanUiLog -Level "INFO" -Component $Component -Message "Orijinal durum yedegi korunuyor: $($existingBackup.Name)"
            }
        } else {
            $backupName = "Policy_{0}_{1}.json" -f $BundleName, (Get-Date -Format 'yyyyMMdd_HHmmss_fff')
            $backupPath = Save-KaanTrustedBackupFile -Name $backupName -Content (ConvertTo-Json -InputObject $snapshot.ToArray() -Depth 4) -Component $Component
            $createdNewBackup = $true
            Write-KaanUiLog -Level "INFO" -Component $Component -Message "Onceki durum yedeklendi: $backupPath"
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Yedek alinamadi, degisiklik IPTAL edildi: $($_.Exception.Message)"
        return $false
    }

    $failed = 0
    foreach ($item in $Values) {
        $result = Set-KaanRegistry -Path $item.Path -Name $item.Name -Type $item.Type -Value $item.Value -DryRun:$false
        if (-not $result) { $failed++ }
    }

    if ($failed -gt 0) {
        if ($createdNewBackup -and $failed -eq $Values.Count -and -not [string]::IsNullOrWhiteSpace($backupPath)) {
            $null = Set-KaanBackupFileRestored -Path $backupPath -Component $Component
        }
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message ("{0}: {1} deger yazilamadi ({2} denendi)." -f $BundleName, $failed, $Values.Count)
        return $false
    }
    Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message "$BundleName uygulandi ($($Values.Count) deger)."
    return $true
}

function Restore-KaanPolicyBundle {
    <#
    .SYNOPSIS
        Set-KaanPolicyBundle ile alinan en son yedegi geri yukler.
    .DESCRIPTION
        Deger degisiklikten once YOKSA ('__ABSENT__') tamamen SILINIR - sifira
        cekilmez. Yedek bulunamazsa saglanan varsayilanlara doner.

        Yedek yonetici haklariyla geri yazilir. Yalniz demetin kendi tanimindaki (-Values ve
        -Defaults) Path|Name ciftleri, tanimdaki Type ile geri yuklenir; tanimda olmayan kayit
        atlanir. Tanim verilmezse yalniz sertlestirilmis kokteki yedek kullanilir: eski
        %LocalAppData% konumundaki dosyanin icerigini standart kullanici degistirebilir.
    .PARAMETER Values
        Demetin deger listesi (Set-KaanPolicyBundle'a verilen). Path yerine PathPattern (duzenli
        ifade) tasiyan bir oge, adaptor/aygit basina degisen anahtarlari tanimlar.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [Parameter(Mandatory = $true)][string]$BundleName,
        [object[]]$Values,
        [object[]]$Defaults,
        [string]$Component = "Policy",
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    # EN ESKI yedek = gercek orijinal. Uygulama tarafi "ilk yedek kazanir"
    # kuralini uyguladigi icin normalde tek dosya olur; ancak bir geri yukleme
    # sonrasi yeni bir uygulama yapilirsa IKI dosya bulunur ve '-Descending'
    # o durumda BIZIM YAZDIGIMIZ durumu geri yukleyip sessizce NO-OP olurdu.
    # Sahibi guvenilmeyen (standart kullanicinin biraktigi) dosya secilmez.
    $backup = Get-KaanTrustedBackupFile -Filter ("Policy_{0}_*.json" -f $BundleName) -Component $Component
    $exactRestoreRx = '^Policy_' + [regex]::Escape($BundleName) + '_\d{8}_\d{6}(?:_\d{3})?\.json$'
    if ($backup -and $backup.Name -notmatch $exactRestoreRx) {
        $backup = $null
        $searchRoots = @((Get-KaanBackupRoot), (Get-KaanLegacyBackupRoot)) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        foreach ($sRoot in $searchRoots) {
            if (-not (Test-Path -LiteralPath $sRoot -PathType Container)) { continue }
            $exactHit = @(Get-ChildItem -LiteralPath $sRoot -Filter ("Policy_{0}_*.json" -f $BundleName) -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match $exactRestoreRx } | Sort-Object LastWriteTime) |
                Where-Object { Test-KaanTrustedStateFile -Path $_.FullName } | Select-Object -First 1
            if ($exactHit) { $backup = $exactHit; break }
        }
    }

    if ($isDryRun) {
        $src = if ($backup) { $backup.Name } else { "varsayilan degerler" }
        Write-KaanUiLog -Level "INFO" -Component $Component -Message "[DryRun] $BundleName geri alinacak (kaynak: $src)."
        return $true
    }

    $entries = @()
    if ($backup) {
        try {
            # Windows PowerShell 5.1'de ConvertFrom-Json bir JSON dizisini TEK nesne
            # olarak yayar; @(... | ConvertFrom-Json) tek elemanli bir dizi olur ve
            # birden cok degerli her demetin geri alinmasi basarisiz olurdu.
            # Once degiskene atamak diziyi 5.1 ve 7'de ayni sekilde acar.
            $parsed = Get-Content -LiteralPath $backup.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
            $entries = @($parsed)
            Write-KaanUiLog -Level "INFO" -Component $Component -Message "Yedekten geri yukleniyor: $($backup.Name)"
        } catch {
            Write-KaanUiLog -Level "WARN" -Component $Component -Message "Yedek okunamadi ($($_.Exception.Message)); varsayilanlara donulecek."
        }

        $definition = @(@($Values) + @($Defaults) | Where-Object { $null -ne $_ })
        if ($definition.Count -gt 0) {
            # 'Registry::HKEY_LOCAL_MACHINE\...' (PSPath) ile 'HKLM:\...' ayni anahtardir
            $normalize = {
                param([string]$Path)
                $p = [string]$Path -replace '^Microsoft\.PowerShell\.Core\\Registry::', '' -replace '^Registry::', ''
                $p = $p -replace '^HKEY_LOCAL_MACHINE\\', 'HKLM:\' -replace '^HKEY_CURRENT_USER\\', 'HKCU:\'
                $p = $p -replace '^HKEY_USERS\\(S-1-5-21-[^\\]+)\\', 'HKCU:\' -replace '^HKU:\\(S-1-5-21-[^\\]+)\\', 'HKCU:\'
                $p = $p -replace '^HKEY_USERS\\', 'HKU:\'
                $p.TrimEnd('\')
            }
            $kept = New-Object System.Collections.Generic.List[object]
            foreach ($entry in $entries) {
                $entryPath = & $normalize ([string]$entry.Path)
                $match = $null
                foreach ($allowed in $definition) {
                    if (-not [string]::Equals([string]$allowed.Name, [string]$entry.Name, [StringComparison]::OrdinalIgnoreCase)) { continue }
                    $pattern = if ($allowed -is [hashtable]) { $allowed['PathPattern'] } elseif ($allowed.PSObject.Properties['PathPattern']) { $allowed.PathPattern } else { $null }
                    $isMatch = if (-not [string]::IsNullOrWhiteSpace([string]$pattern)) {
                        [regex]::IsMatch($entryPath, [string]$pattern, 'IgnoreCase, CultureInvariant')
                    } else {
                        [string]::Equals($entryPath, (& $normalize ([string]$allowed.Path)), [StringComparison]::OrdinalIgnoreCase)
                    }
                    if ($isMatch) { $match = $allowed; break }
                }
                if ($null -eq $match) {
                    Write-KaanUiLog -Level "WARN" -Component $Component -Message "Demet taniminda olmayan yedek kaydi atlandi: $($entry.Path)\$($entry.Name)"
                    continue
                }
                $kept.Add([pscustomobject]@{ Path = [string]$entry.Path; Name = [string]$entry.Name; Type = [string]$match.Type; Previous = $entry.Previous })
            }
            $entries = $kept.ToArray()
        } elseif ($entries.Count -gt 0) {
            $hardenedRoot = [System.IO.Path]::GetFullPath((Get-KaanBackupRoot)).TrimEnd('\')
            if (-not [string]::Equals($backup.DirectoryName.TrimEnd('\'), $hardenedRoot, [StringComparison]::OrdinalIgnoreCase)) {
                Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$BundleName icin demet tanimi yok ve yedek standart kullanicinin yazabildigi eski konumda ($($backup.FullName)); guvenlik icin geri yuklenmedi, hicbir sey degistirilmedi."
                return $false
            }
        }
    }
    if ($entries.Count -eq 0) {
        if (-not $Defaults) {
            Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$BundleName icin ne yedek ne varsayilan var; geri alma yapilamadi."
            return $false
        }
        $entries = $Defaults | ForEach-Object { [pscustomobject]@{ Path = $_.Path; Name = $_.Name; Type = $_.Type; Previous = $_.Value } }
        Write-KaanUiLog -Level "INFO" -Component $Component -Message "Yedek yok; Windows varsayilanlarina donuluyor."
    }

    # A value another applied bundle still writes stays as it is: restoring it here undid that
    # bundle (Copilot undo switching RecallShield's TurnOffWindowsCopilot back off). That bundle's
    # backup carries the original on; when ours is the older record it gets our original, since a
    # backup taken before the ledger recorded our tweak as its original.
    $ledger = Get-KaanPolicyLedger -ExcludeBundle $BundleName -Component $Component
    $ownStamp = if ($backup) { [regex]::Match($backup.Name, '_(\d{8}_\d{6}(?:_\d{3})?)\.json$').Groups[1].Value } else { '' }
    $ownTicks = if ($backup) { $backup.LastWriteTimeUtc.Ticks } else { [long]::MaxValue }
    $handover = @{}
    $failed = 0
    foreach ($entry in $entries) {
        $owner = $ledger[(ConvertTo-KaanPolicyKey -Path $entry.Path -Name $entry.Name)]
        if ($null -ne $owner) {
            $ownNormStamp = if ($ownStamp.Length -eq 15) { $ownStamp + '_000' } else { $ownStamp }
            $ownerNormStamp = if ($owner.Stamp.Length -eq 15) { $owner.Stamp + '_000' } else { $owner.Stamp }
            $stampCmp = [string]::CompareOrdinal($ownNormStamp, $ownerNormStamp)
            $isOlder = ($stampCmp -lt 0) -or ($stampCmp -eq 0 -and $ownTicks -le $owner.File.LastWriteTimeUtc.Ticks)
            if ($ownStamp -and $isOlder) {
                if (-not $handover.ContainsKey($owner.File.FullName)) { $handover[$owner.File.FullName] = @{ File = $owner.File; Values = @{} } }
                $handover[$owner.File.FullName].Values[(ConvertTo-KaanPolicyKey -Path $entry.Path -Name $entry.Name)] = $entry.Previous
            }
            Write-KaanUiLog -Level "INFO" -Component $Component -Message "$($entry.Path)\$($entry.Name): '$($owner.Bundle)' hala uygulanmis; deger onun geri alinmasina birakildi."
            continue
        }
        try {
            $restorePath = [string]$entry.Path
            if ($restorePath -match '^(HKCU:|HKEY_CURRENT_USER\\)' -and (Get-Command -Name 'Resolve-KaanRegistryTarget' -ErrorAction SilentlyContinue)) {
                $resolvedRestore = Resolve-KaanRegistryTarget -Path $restorePath
                if ($resolvedRestore -and $resolvedRestore.Ok -and -not [string]::IsNullOrWhiteSpace($resolvedRestore.ResolvedPath)) {
                    $restorePath = $resolvedRestore.ResolvedPath
                }
            }
            if ([string]$entry.Previous -eq '__ABSENT__') {
                if ([System.Management.Automation.WildcardPattern]::ContainsWildcardCharacters([string]$entry.Name)) {
                    $rmLitRes = Remove-KaanRegistryValueLiteral -Path $restorePath -Name $entry.Name
                    if ($rmLitRes -is [bool] -and -not $rmLitRes) { $failed++ }
                    continue
                }
                $present = (Test-Path -LiteralPath $restorePath) -and
                    $null -ne (Get-ItemProperty -LiteralPath $restorePath -Name $entry.Name -ErrorAction SilentlyContinue)
                if ($present) {
                    Remove-ItemProperty -LiteralPath $restorePath -Name $entry.Name -Force -ErrorAction Stop
                }
            } else {
                $restoreVal = $entry.Previous
                if ([string]$entry.Type -eq 'Binary') {
                    if ($restoreVal -is [string]) {
                        $restoreVal = [Convert]::FromBase64String($restoreVal)
                    } else {
                        $restoreVal = [byte[]]@($restoreVal | ForEach-Object { [byte]$_ })
                    }
                } elseif ([string]$entry.Type -eq 'MultiString') {
                    $restoreVal = [string[]]@($restoreVal | ForEach-Object { [string]$_ })
                }
                $result = Set-KaanRegistry -Path $restorePath -Name $entry.Name -Type $entry.Type -Value $restoreVal -DryRun:$false
                if (-not $result) { $failed++ }
            }
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Geri alinamadi ($($entry.Path)\$($entry.Name)): $($_.Exception.Message)"
        }
    }

    # Handed over before our backup is retired: if the write fails, ours keeps the original
    foreach ($target in $handover.Values) {
        try {
            $parsedTarget = Get-Content -LiteralPath $target.File.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            $targetEntries = @($parsedTarget | Where-Object { $null -ne $_ })
            foreach ($targetEntry in $targetEntries) {
                $targetKey = ConvertTo-KaanPolicyKey -Path $targetEntry.Path -Name $targetEntry.Name
                if ($target.Values.ContainsKey($targetKey)) { $targetEntry.Previous = $target.Values[$targetKey] }
            }
            [void](Save-KaanTrustedBackupFile -Name $target.File.Name -Content (ConvertTo-Json -InputObject $targetEntries -Depth 4) -Replaces $target.File -Component $Component)
            Write-KaanUiLog -Level "INFO" -Component $Component -Message "$($target.Values.Count) degerin orijinali $($target.File.Name) yedegine devredildi."
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component $Component -Message "Orijinal deger $($target.File.Name) yedegine devredilemedi: $($_.Exception.Message)"
        }
    }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component $Component -Message "$BundleName geri alinirken $failed deger basarisiz."
        return $false
    }

    # Yedek TUKETILDI. Emekliye ayrilmazsa Set-KaanPolicyBundle "zaten yedek var"
    # diyerek bir daha asla taze orijinal durum yakalayamaz; ayni demet yeniden
    # uygulanip geri alindiginda bu bayat yedek yuklenirdi.
    if ($backup) {
        if (Get-Command -Name 'Set-KaanBackupFileRestored' -ErrorAction SilentlyContinue) {
            $null = Set-KaanBackupFileRestored -Path $backup.FullName -Component $Component
        } else {
            try {
                $retiredDest = $backup.FullName + '.restored'
                if (Test-Path -LiteralPath $retiredDest) { Remove-Item -LiteralPath $retiredDest -Force -ErrorAction Stop }
                Move-Item -LiteralPath $backup.FullName -Destination $retiredDest -Force -ErrorAction Stop
            } catch {
                Write-KaanUiLog -Level "WARN" -Component $Component -Message "Kullanilan yedek emekliye ayrilamadi ($($backup.Name)): $($_.Exception.Message)"
            }
        }
    }

    Write-KaanUiLog -Level "SUCCESS" -Component $Component -Message "$BundleName geri alindi ($($entries.Count) deger)."
    return $true
}

function Get-KaanBackupRoot {
    <#
    .SYNOPSIS
        Yedek dizinini dondurur (C:\ProgramData\KaanToolbox\backups).
    .DESCRIPTION
        Bu yedekler yonetici haklariyla geri yuklenir (kayit defteri yolu ve degeri, SDDL, RSS),
        bu yuzden standart kullanicinin yazabildigi %LocalAppData%\winutil altinda tutulmaz.
        Yazmadan once Set-KaanSecureDirectory ile sertlestirilir (Save-KaanTrustedBackupFile);
        okumalar Get-KaanTrustedBackupFile'dan gecer. Eski yedekler: Get-KaanLegacyBackupRoot.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param()
    return "$env:ProgramData\KaanToolbox\backups"
}
