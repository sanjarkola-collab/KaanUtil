function Restore-KaanSystemSnapshotV2 {
    <#
    .SYNOPSIS
        Kapsamli sistem snapshot'indan tum yapilandirma ayarlarini geri yukler.
    .DESCRIPTION
        New-KaanSystemSnapshot ile alinan JSON snapshot dosyasini okur, SHA-256
        butunluk dogrulamasi yapar ve asagidaki ayarlari geri yukler:
        - Registry anahtarlari (Win32PrioritySeparation, MMCSS, Nagle, NetworkThrottling vb.)
        - BCD ayarlari (useplatformclock, disabledynamictick, tscsyncpolicy)
        - Ag adaptoru gelismis ozellikleri (RSS, RSC, EEE, Interrupt Moderation, Flow Control)
        - Servis durumlari (SysMain, DiagTrack, WSearch, dmwappushservice, CDPUserSvc)
        - Aktif guc plani
        - QoS politikalari (KaanQoS-*)
        Snapshot alinirken var olmayan ('__ABSENT__') kayit degerleri silinir; snapshot'ta
        olmayan KaanQoS-* politikalari kaldirilir. Eski snapshot'lardaki bos (null) degerlere
        dokunulmaz.
        Uygulama oncesi degisiklik ozeti (diff) gosterir.
    .PARAMETER SnapshotPath
        Geri yuklenecek snapshot JSON dosya yolu. Verilmezse en son snapshot'i
        $env:ProgramData\KaanToolbox\Snapshots\ dizininden otomatik bulur.
    .PARAMETER DryRun
        Degisiklikleri uygulamaz, sadece diff ozetini gosterir.
    .OUTPUTS
        [PSCustomObject] New-KaanResult uyumlu sonuc nesnesi.
    .EXAMPLE
        Restore-KaanSystemSnapshotV2
        Restore-KaanSystemSnapshotV2 -SnapshotPath "C:\Backup\Snapshot_20260917.json"
        Restore-KaanSystemSnapshotV2 -DryRun
        Restore-KaanSystemSnapshotV2 -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([PSCustomObject])]
    param(
        [Parameter(Position = 0)]
        [string]$SnapshotPath,

        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $changesApplied = 0
    $changesFailed  = 0
    $changesSkipped = 0

    # =========================================================================
    #  SNAPSHOT DOSYASI BUL
    # =========================================================================
    if ([string]::IsNullOrWhiteSpace($SnapshotPath)) {
        $snapshotDir = Join-Path $env:ProgramData 'KaanToolbox\Snapshots'
        if (Test-Path -LiteralPath $snapshotDir) {
            $latest = Get-ChildItem -LiteralPath $snapshotDir -Filter 'Snapshot_*.json' -File -ErrorAction SilentlyContinue |
                Sort-Object -Property LastWriteTime -Descending |
                Select-Object -First 1
            if ($latest) {
                $SnapshotPath = $latest.FullName
                Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "En son snapshot bulundu: $SnapshotPath"
            }
        }
    }

    if ([string]::IsNullOrWhiteSpace($SnapshotPath) -or -not (Test-Path -LiteralPath $SnapshotPath -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Snapshot dosyasi bulunamadi: $SnapshotPath"
        return New-KaanResult -Success $false -Changed $false -Message "Snapshot dosyasi bulunamadi."
    }

    if (-not $PSCmdlet.ShouldProcess($SnapshotPath, "Restore system configuration from KaanUtil snapshot")) {
        return New-KaanResult -Success $true -Changed $false -Message "ShouldProcess tarafindan atlandi."
    }

    # =========================================================================
    #  SNAPSHOT OKU VE SHA-256 DOGRULA
    # =========================================================================
    try {
        $rawText = [System.IO.File]::ReadAllText($SnapshotPath, [System.Text.Encoding]::UTF8)
        # SHA-256 butunluk kontrolu; durum yalniz dogrulanan metinden gelir
        $document = Read-KaanSnapshotDocument -Text $rawText -LegacyDepth 8
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Snapshot dosyasi okunamadi: $($_.Exception.Message)"
        return New-KaanResult -Success $false -Changed $false -Message "Snapshot dosyasi okunamadi."
    }

    if ($document.Reason -eq 'format') {
        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Gecersiz snapshot formati (Header veya State eksik)."
        return New-KaanResult -Success $false -Changed $false -Message "Gecersiz snapshot formati."
    }

    if (-not $document.Valid) {
        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "GUVENLIK UYARISI: SHA-256 UYUSMUYOR! Beklenen: $($document.Expected) | Hesaplanan: $($document.Computed)"
        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Snapshot dosyasi kurcalanmis olabilir. Islem DURDURULDU."
        if ($document.Legacy) {
            Write-KaanUiLog -Level "WARN" -Component "SnapshotRestoreV2" -Message "Bu snapshot eski bicimde; yalniz onu alan PowerShell surumu dogrulayabilir. Windows PowerShell 5.1 ile alindiysa powershell.exe, PowerShell 7 ile alindiysa pwsh icinde deneyin."
        }
        return New-KaanResult -Success $false -Changed $false -Message "SHA-256 butunluk dogrulama hatasi."
    }
    $computedHash = $document.Computed

    Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "SHA-256 Butunlugu Dogrulandi: $computedHash"

    $state = $document.State
    $diffSummary = [System.Collections.Generic.List[string]]::new()

    # =========================================================================
    #  YARDIMCI FONKSIYONLAR
    # =========================================================================
    function Read-KaanRegValueLocal {
        param([string]$Path, [string]$Name)
        try {
            $val = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop
            return $val.$Name
        } catch {
            return $null
        }
    }

    function Set-KaanRegValueSafe {
        [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
        param(
            [string]$Path,
            [string]$Name,
            [object]$Value,
            [string]$Type = 'DWord'
        )
        try {
            # '__ABSENT__': the value did not exist when the snapshot was taken, so it is removed
            if ([string]$Value -eq '__ABSENT__') {
                if (Test-Path -LiteralPath $Path) {
                    Remove-ItemProperty -LiteralPath $Path -Name $Name -Force -ErrorAction Stop
                }
                return $true
            }
            if (-not (Test-Path -LiteralPath $Path)) {
                New-Item -Path $Path -Force -ErrorAction Stop | Out-Null
            }
            Set-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -Type $Type -Force -ErrorAction Stop
            return $true
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Registry yazma hatasi ($Path\$Name): $($_.Exception.Message)"
            return $false
        }
    }

    # Snapshots taken before '__ABSENT__' existed hold $null for a missing value; callers skip those
    function Test-KaanRegValueMatch {
        param($Current, $Snapshot)
        if ([string]$Snapshot -eq '__ABSENT__') { return $null -eq $Current }
        return "$Current" -eq "$Snapshot"
    }

    # =========================================================================
    #  DIFF OZETI HAZIRLAMA
    # =========================================================================
    Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "Degisiklik ozeti (diff) hazirlaniyor..."

    # --- 1. Registry diff ---
    if ($state.RegistryKeys) {
        $regMap = @(
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'; Name = 'Win32PrioritySeparation'; SnapValue = $state.RegistryKeys.Win32PrioritySeparation },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'; Name = 'SystemResponsiveness'; SnapValue = $state.RegistryKeys.MMCSS_SystemResponsiveness },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'; Name = 'GPU Priority'; SnapValue = $state.RegistryKeys.MMCSS_Games_GpuPriority },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'; Name = 'Priority'; SnapValue = $state.RegistryKeys.MMCSS_Games_Priority },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'; Name = 'Scheduling Category'; SnapValue = $state.RegistryKeys.MMCSS_Games_SchedulingCategory },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'; Name = 'SFIO Priority'; SnapValue = $state.RegistryKeys.MMCSS_Games_SFIOPriority },
            @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'; Name = 'NetworkThrottlingIndex'; SnapValue = $state.RegistryKeys.NetworkThrottlingIndex },
            @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'; Name = 'LargeSystemCache'; SnapValue = $state.RegistryKeys.LargeSystemCache }
        )

        foreach ($entry in $regMap) {
            if ($null -eq $entry.SnapValue) { continue }
            $current = Read-KaanRegValueLocal -Path $entry.Path -Name $entry.Name
            if (-not (Test-KaanRegValueMatch -Current $current -Snapshot $entry.SnapValue)) {
                $diffSummary.Add("  [REG] $($entry.Name): $current -> $($entry.SnapValue)")
            }
        }

        # Nagle values count too: a restore where only they differ must not end as "nothing to do"
        foreach ($iface in @($state.RegistryKeys.NagleInterfaces)) {
            if ($null -eq $iface) { continue }
            $ifPath = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$($iface.InterfaceGuid)"
            foreach ($valueName in @('TcpAckFrequency', 'TCPNoDelay')) {
                if ($null -eq $iface.$valueName) { continue }
                $current = Read-KaanRegValueLocal -Path $ifPath -Name $valueName
                if (-not (Test-KaanRegValueMatch -Current $current -Snapshot $iface.$valueName)) {
                    $diffSummary.Add("  [REG] Nagle $valueName ($($iface.InterfaceGuid)): $current -> $($iface.$valueName)")
                }
            }
        }
    }

    # --- 2. Service diff ---
    if ($state.ServiceStates) {
        $svcNames = @('SysMain', 'DiagTrack', 'WSearch', 'dmwappushservice', 'CDPUserSvc')
        foreach ($svcName in $svcNames) {
            $snapSvc = $state.ServiceStates.$svcName
            if ($null -eq $snapSvc) { continue }
            $currentStart = (Read-KaanRegValueLocal -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName" -Name 'Start')
            if ($null -ne $snapSvc.StartType -and "$currentStart" -ne "$($snapSvc.StartType)") {
                $diffSummary.Add("  [SVC] $svcName StartType: $currentStart -> $($snapSvc.StartType)")
            }
        }
    }

    # --- 3. Power plan diff ---
    if ($state.PowerPlan -and $state.PowerPlan.ActiveGuid) {
        try {
            $currentPwr = & (Join-Path $env:SystemRoot 'System32\powercfg.exe') '/getactivescheme' 2>&1 | Out-String
            if ($currentPwr -match ':\s*([0-9a-fA-F\-]{36})') {
                $currentGuid = $Matches[1]
                if ($currentGuid -ne $state.PowerPlan.ActiveGuid) {
                    $diffSummary.Add("  [PWR] Aktif Plan: $currentGuid -> $($state.PowerPlan.ActiveGuid) ($($state.PowerPlan.ActiveName))")
                }
            }
        } catch {
            # Only the preview diff; the restore itself sets the plan further down
            Write-Verbose "Aktif guc plani okunamadi: $($_.Exception.Message)"
        }
    }

    # --- 4. BCD diff (sadece bilgilendirme; BCD mevcut degerleri okumak yetki gerektirir) ---
    if ($state.BcdSettings -and $state.BcdSettings.BcdReadable) {
        foreach ($bcdKey in @('UseplatformClock', 'DisableDynamicTick', 'TscSyncPolicy')) {
            $snapVal = $state.BcdSettings.$bcdKey
            if ($null -ne $snapVal) {
                $diffSummary.Add("  [BCD] $bcdKey -> Snapshot degeri: '$snapVal'")
            }
        }
    }

    # --- 5. QoS diff ---
    # An empty list is a recorded "no KaanQoS-* policy"; $null (old or unreadable) leaves QoS alone
    if ($null -ne $state.QosPolicies) {
        $snapshotQosNames = @($state.QosPolicies | ForEach-Object { [string]$_.Name })
        foreach ($pol in $state.QosPolicies) {
            $existing = Get-NetQosPolicy -Name $pol.Name -ErrorAction SilentlyContinue
            if (-not $existing) {
                $diffSummary.Add("  [QoS] $($pol.Name): EKSIK -> yeniden olusturulacak (DSCP $($pol.DSCPValue))")
            }
        }
        foreach ($livePolicy in @(Get-NetQosPolicy -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'KaanQoS-*' -and $snapshotQosNames -notcontains [string]$_.Name })) {
            $diffSummary.Add("  [QoS] $($livePolicy.Name): snapshot'ta yok -> kaldirilacak")
        }
    }

    # --- 6. NIC adapter diff ---
    # Same test as the restore below: a property is listed only when its adapter is there, its live
    # value can be read and its RegistryValue differs. Listing every recorded property made a snapshot
    # taken a minute earlier report changes, and "nothing to do" could never be reached.
    if ($state.NetworkAdapterProps -and $state.NetworkAdapterProps.Count -gt 0) {
        foreach ($adapterSnap in $state.NetworkAdapterProps) {
            try {
                if (-not (Get-NetAdapter -Name $adapterSnap.AdapterName -ErrorAction SilentlyContinue)) { continue }
                foreach ($propSnap in $adapterSnap.Properties) {
                    $currentProp = Get-NetAdapterAdvancedProperty -Name $adapterSnap.AdapterName -RegistryKeyword $propSnap.RegistryKeyword -ErrorAction SilentlyContinue
                    if ($currentProp -and (@($currentProp.RegistryValue) -join ',') -ne (@($propSnap.RegistryValue) -join ',')) {
                        $diffSummary.Add("  [NIC] $($adapterSnap.AdapterName)/$($propSnap.DisplayName): '$($currentProp.DisplayValue)' -> '$($propSnap.DisplayValue)'")
                    }
                }
            } catch {
                # Only the preview diff; the restore reads the adapter again and reports a failure itself
                Write-Verbose "Ag adaptoru okunamadi ($($adapterSnap.AdapterName)): $($_.Exception.Message)"
            }
        }
    }

    # =========================================================================
    #  DIFF GORUNTULE
    # =========================================================================
    if ($diffSummary.Count -eq 0) {
        Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "Hicbir degisiklik gerekmiyor - sistem zaten snapshot durumunda."
        return New-KaanResult -Success $true -Changed $false -Message "Sistem zaten snapshot durumunda."
    }

    Write-Host ""
    Write-Host "  ===== DEGISIKLIK OZETI (DIFF) =====" -ForegroundColor Cyan
    foreach ($line in $diffSummary) {
        Write-Host $line -ForegroundColor Yellow
    }
    Write-Host "  ====================================" -ForegroundColor Cyan
    Write-Host "  Toplam degisiklik: $($diffSummary.Count)" -ForegroundColor White
    Write-Host ""

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "[DryRun] Yukaridaki degisiklikler uygulanmayacak."
        return New-KaanResult -Success $true -Changed $false -Message "[DryRun] $($diffSummary.Count) degisiklik tespit edildi, uygulanmadi."
    }

    Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "Geri yukleme baslatiliyor ($($diffSummary.Count) degisiklik)..."

    # =========================================================================
    #  1. REGISTRY GERI YUKLEME
    # =========================================================================
    if ($state.RegistryKeys) {
        Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "Registry anahtarlari geri yukleniyor..."

        foreach ($entry in $regMap) {
            if ($null -eq $entry.SnapValue) {
                $changesSkipped++
                continue
            }
            $current = Read-KaanRegValueLocal -Path $entry.Path -Name $entry.Name
            if (-not (Test-KaanRegValueMatch -Current $current -Snapshot $entry.SnapValue)) {
                # Scheduling Category string, digerleri DWord
                $regType = if ($entry.Name -eq 'Scheduling Category' -or $entry.Name -eq 'SFIO Priority') { 'String' } else { 'DWord' }
                $ok = Set-KaanRegValueSafe -Path $entry.Path -Name $entry.Name -Value $entry.SnapValue -Type $regType
                if ($ok) {
                    $changesApplied++
                    Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "Registry: $($entry.Name) = $($entry.SnapValue)"
                } else {
                    $changesFailed++
                }
            }
        }

        # Nagle arayuz ayarlari
        if ($state.RegistryKeys.NagleInterfaces) {
            foreach ($iface in @($state.RegistryKeys.NagleInterfaces)) {
                $parsedIfGuid = [guid]::Empty
                if ($null -eq $iface -or [string]::IsNullOrWhiteSpace([string]$iface.InterfaceGuid) -or -not [guid]::TryParse([string]$iface.InterfaceGuid, [ref]$parsedIfGuid) -or $parsedIfGuid -eq [guid]::Empty) {
                    continue
                }
                $ifGuidNorm = $parsedIfGuid.ToString('B').ToUpperInvariant()
                $ifPath = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$ifGuidNorm"
                if ($null -ne $iface.TcpAckFrequency) {
                    $current = Read-KaanRegValueLocal -Path $ifPath -Name 'TcpAckFrequency'
                    if (-not (Test-KaanRegValueMatch -Current $current -Snapshot $iface.TcpAckFrequency)) {
                        $ok = Set-KaanRegValueSafe -Path $ifPath -Name 'TcpAckFrequency' -Value $iface.TcpAckFrequency
                        if ($ok) { $changesApplied++ } else { $changesFailed++ }
                        Write-KaanUiLog -Level $(if($ok){"SUCCESS"}else{"ERROR"}) -Component "SnapshotRestoreV2" -Message "Nagle TcpAckFrequency ($($iface.InterfaceGuid)): $($iface.TcpAckFrequency)"
                    }
                }
                if ($null -ne $iface.TCPNoDelay) {
                    $current = Read-KaanRegValueLocal -Path $ifPath -Name 'TCPNoDelay'
                    if (-not (Test-KaanRegValueMatch -Current $current -Snapshot $iface.TCPNoDelay)) {
                        $ok = Set-KaanRegValueSafe -Path $ifPath -Name 'TCPNoDelay' -Value $iface.TCPNoDelay
                        if ($ok) { $changesApplied++ } else { $changesFailed++ }
                        Write-KaanUiLog -Level $(if($ok){"SUCCESS"}else{"ERROR"}) -Component "SnapshotRestoreV2" -Message "Nagle TCPNoDelay ($($iface.InterfaceGuid)): $($iface.TCPNoDelay)"
                    }
                }
            }
        }
    }

    # =========================================================================
    #  2. BCD GERI YUKLEME
    # =========================================================================
    if ($state.BcdSettings -and $state.BcdSettings.BcdReadable) {
        Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "BCD ayarlari geri yukleniyor..."
        $bcdExe = Join-Path $env:SystemRoot 'System32\bcdedit.exe'

        if (Test-Path -LiteralPath $bcdExe) {
            $bcdEntries = @(
                @{ Value = 'useplatformclock';   Snap = $state.BcdSettings.UseplatformClock },
                @{ Value = 'disabledynamictick'; Snap = $state.BcdSettings.DisableDynamicTick },
                @{ Value = 'tscsyncpolicy';      Snap = $state.BcdSettings.TscSyncPolicy }
            )

            foreach ($entry in $bcdEntries) {
                if ($null -eq $entry.Snap) {
                    Write-KaanUiLog -Level "WARN" -Component "SnapshotRestoreV2" -Message "BCD '$($entry.Value)' snapshot'ta okunamamis; DOKUNULMADI."
                    $changesSkipped++
                    continue
                }

                if ($entry.Snap -eq '') {
                    # Ayar yoktu - sil
                    $bcdOutput = & $bcdExe /deletevalue $entry.Value 2>&1
                    $bcdCode = $LASTEXITCODE
                    if ($bcdCode -eq 0) {
                        $changesApplied++
                        Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "BCD '$($entry.Value)' silindi (snapshot'ta yoktu)."
                    } else {
                        # Element not found = zaten yok, hata degil (EN/TR)
                        if ([regex]::IsMatch(($bcdOutput | Out-String), 'not found|element|bulunamad|eleman', 'IgnoreCase, CultureInvariant')) {
                            $changesSkipped++
                            Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "BCD '$($entry.Value)' zaten mevcut degil."
                        } else {
                            $changesFailed++
                            Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "BCD '$($entry.Value)' silinemedi (cikis $bcdCode): $(($bcdOutput | Out-String).Trim())"
                        }
                    }
                } elseif ([regex]::IsMatch([string]$entry.Snap, '\b(yes|evet)\b', 'IgnoreCase, CultureInvariant')) {
                    $bcdOutput = & $bcdExe /set $entry.Value yes 2>&1
                    if ($LASTEXITCODE -eq 0) { $changesApplied++ } else { $changesFailed++ }
                    Write-KaanUiLog -Level $(if($LASTEXITCODE -eq 0){"SUCCESS"}else{"ERROR"}) -Component "SnapshotRestoreV2" -Message "BCD '$($entry.Value)' = yes"
                } elseif ([regex]::IsMatch([string]$entry.Snap, '\b(no|hay[i\u0131]r)\b', 'IgnoreCase, CultureInvariant')) {
                    $bcdOutput = & $bcdExe /set $entry.Value no 2>&1
                    if ($LASTEXITCODE -eq 0) { $changesApplied++ } else { $changesFailed++ }
                    Write-KaanUiLog -Level $(if($LASTEXITCODE -eq 0){"SUCCESS"}else{"ERROR"}) -Component "SnapshotRestoreV2" -Message "BCD '$($entry.Value)' = no"
                } elseif ($entry.Value -eq 'tscsyncpolicy' -and $entry.Snap -match '\s+(\S+)\s*$') {
                    # tscsyncpolicy: default, legacy, enhanced
                    $tscVal = $Matches[1]
                    $bcdOutput = & $bcdExe /set tscsyncpolicy $tscVal 2>&1
                    if ($LASTEXITCODE -eq 0) { $changesApplied++ } else { $changesFailed++ }
                    Write-KaanUiLog -Level $(if($LASTEXITCODE -eq 0){"SUCCESS"}else{"ERROR"}) -Component "SnapshotRestoreV2" -Message "BCD 'tscsyncpolicy' = $tscVal"
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "SnapshotRestoreV2" -Message "BCD '$($entry.Value)' bilinmeyen deger formati: '$($entry.Snap)' - ATLANDI."
                    $changesSkipped++
                }
            }
        }
    }

    # =========================================================================
    #  3. AG ADAPTORU GELISMIS OZELLIKLERI GERI YUKLEME
    # =========================================================================
    if ($state.NetworkAdapterProps -and $state.NetworkAdapterProps.Count -gt 0) {
        Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "Ag adaptoru ozellikleri geri yukleniyor..."

        foreach ($adapterSnap in $state.NetworkAdapterProps) {
            $adapterName = $adapterSnap.AdapterName
            $liveAdapter = Get-NetAdapter -Name $adapterName -ErrorAction SilentlyContinue
            if (-not $liveAdapter) {
                Write-KaanUiLog -Level "WARN" -Component "SnapshotRestoreV2" -Message "Adaptor bulunamadi: $adapterName - ATLANDI."
                $changesSkipped++
                continue
            }

            foreach ($propSnap in $adapterSnap.Properties) {
                try {
                    $currentProp = Get-NetAdapterAdvancedProperty -Name $adapterName -RegistryKeyword $propSnap.RegistryKeyword -ErrorAction SilentlyContinue
                    if ($currentProp) {
                        $currentVal = @($currentProp.RegistryValue) -join ','
                        $snapVal = @($propSnap.RegistryValue) -join ','
                        if ($currentVal -ne $snapVal) {
                            Set-NetAdapterAdvancedProperty -Name $adapterName -RegistryKeyword $propSnap.RegistryKeyword -RegistryValue $propSnap.RegistryValue -ErrorAction Stop
                            $changesApplied++
                            Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "NIC $adapterName/$($propSnap.DisplayName): $currentVal -> $snapVal"
                        }
                    } else {
                        $changesSkipped++
                    }
                } catch {
                    $changesFailed++
                    Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "NIC ozellik geri yukleme hatasi ($adapterName/$($propSnap.DisplayName)): $($_.Exception.Message)"
                }
            }
        }
    }

    # =========================================================================
    #  4. SERVIS DURUMLARI GERI YUKLEME
    # =========================================================================
    if ($state.ServiceStates) {
        Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "Servis durumlari geri yukleniyor..."

        $svcNames = @('SysMain', 'DiagTrack', 'WSearch', 'dmwappushservice', 'CDPUserSvc')
        foreach ($svcName in $svcNames) {
            $snapSvc = $state.ServiceStates.$svcName
            if ($null -eq $snapSvc -or $null -eq $snapSvc.StartType) {
                $changesSkipped++
                continue
            }

            try {
                $currentStart = (Read-KaanRegValueLocal -Path "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName" -Name 'Start')
                if ("$currentStart" -ne "$($snapSvc.StartType)") {
                    Set-ItemProperty -LiteralPath "HKLM:\SYSTEM\CurrentControlSet\Services\$svcName" -Name 'Start' -Value $snapSvc.StartType -Type DWord -Force -ErrorAction Stop
                    $changesApplied++
                    Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "Servis $svcName StartType: $currentStart -> $($snapSvc.StartType)"
                }
            } catch {
                $changesFailed++
                Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Servis $svcName geri yukleme hatasi: $($_.Exception.Message)"
            }
        }
    }

    # =========================================================================
    #  5. GUC PLANI GERI YUKLEME
    # =========================================================================
    if ($state.PowerPlan -and $state.PowerPlan.ActiveGuid) {
        Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "Guc plani geri yukleniyor..."
        try {
            $currentPwr = & (Join-Path $env:SystemRoot 'System32\powercfg.exe') '/getactivescheme' 2>&1 | Out-String
            $currentGuid = $null
            if ($currentPwr -match ':\s*([0-9a-fA-F\-]{36})') { $currentGuid = $Matches[1] }

            if ($currentGuid -ne $state.PowerPlan.ActiveGuid) {
                & (Join-Path $env:SystemRoot 'System32\powercfg.exe') '/setactive' $state.PowerPlan.ActiveGuid 2>&1 | Out-Null
                if ($LASTEXITCODE -eq 0) {
                    $changesApplied++
                    Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "Guc plani degistirildi: $($state.PowerPlan.ActiveName) ($($state.PowerPlan.ActiveGuid))"
                } else {
                    $changesFailed++
                    Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Guc plani degistirilemedi (GUID: $($state.PowerPlan.ActiveGuid))."
                }
            }
        } catch {
            $changesFailed++
            Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Guc plani geri yukleme hatasi: $($_.Exception.Message)"
        }
    }

    # =========================================================================
    #  6. QoS POLITIKALARI GERI YUKLEME
    # =========================================================================
    # Also with an empty list: KaanQoS-* policies created after the snapshot are removed
    if ($null -ne $state.QosPolicies) {
        Write-KaanUiLog -Level "INFO" -Component "SnapshotRestoreV2" -Message "QoS politikalari geri yukleniyor..."

        # Once mevcut KaanQoS-* politikalarini temizle
        foreach ($livePolicy in @(Get-NetQosPolicy -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'KaanQoS-*' })) {
            try {
                Remove-NetQosPolicy -Name $livePolicy.Name -Confirm:$false -ErrorAction Stop
                # One the snapshot does not list was created after it; its removal is the change
                if ($snapshotQosNames -notcontains [string]$livePolicy.Name) {
                    if (Get-NetQosPolicy -Name $livePolicy.Name -ErrorAction SilentlyContinue) {
                        $changesFailed++
                        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "QoS politikasi kaldirilamadi (snapshot'ta yoktu): $($livePolicy.Name)"
                    } else {
                        $changesApplied++
                        Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "QoS politikasi kaldirildi (snapshot'ta yoktu): $($livePolicy.Name)"
                    }
                }
            } catch {
                $changesFailed++
                Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "KaanQoS ilkesi kaldirilamadi ($($livePolicy.Name)): $($_.Exception.Message)"
            }
        }

        foreach ($pol in $state.QosPolicies) {
            try {
                $qosParams = @{
                    Name         = $pol.Name
                    DSCPValue    = $pol.DSCPValue
                    NetworkProfile = if ($pol.NetworkProfile) { $pol.NetworkProfile } else { 'All' }
                }
                if ($pol.AppPathNameMatchCondition) {
                    $qosParams['AppPathNameMatchCondition'] = $pol.AppPathNameMatchCondition
                }
                if ($pol.IPProtocolMatchCondition -and $pol.IPProtocolMatchCondition -ne 'None') {
                    $qosParams['IPProtocolMatchCondition'] = $pol.IPProtocolMatchCondition
                }

                New-NetQosPolicy @qosParams -ErrorAction Stop | Out-Null
                $changesApplied++
                Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "QoS politikasi olusturuldu: $($pol.Name) (DSCP $($pol.DSCPValue))"
            } catch {
                $changesFailed++
                Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "QoS politikasi olusturulamadi ($($pol.Name)): $($_.Exception.Message)"
            }
        }
    }

    # =========================================================================
    #  SONUC RAPORU
    # =========================================================================
    Write-Host ""
    Write-Host "  ===== GERI YUKLEME SONUCU =====" -ForegroundColor Cyan
    Write-Host "  Uygulanan  : $changesApplied" -ForegroundColor Green
    Write-Host "  Basarisiz  : $changesFailed" -ForegroundColor $(if ($changesFailed -gt 0) { 'Red' } else { 'Green' })
    Write-Host "  Atlanan    : $changesSkipped" -ForegroundColor Yellow
    Write-Host "  Snapshot   : $SnapshotPath" -ForegroundColor Gray
    Write-Host "  ================================" -ForegroundColor Cyan
    Write-Host ""

    if ($changesFailed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "SnapshotRestoreV2" -Message "Snapshot KISMEN geri yuklendi: $changesApplied uygulandi, $changesFailed basarisiz, $changesSkipped atlandi."
        return New-KaanResult -Success $false -Changed ($changesApplied -gt 0) -Message "Snapshot kismen geri yuklendi; $changesFailed ayar uygulanamadi."
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "SnapshotRestoreV2" -Message "Snapshot basariyla geri yuklendi: $changesApplied degisiklik uygulandi."
    return New-KaanResult -Success $true -Changed ($changesApplied -gt 0) -Message "Snapshot basariyla geri yuklendi ($changesApplied degisiklik)."
}
