function Set-KaanNetworkAdapterPolicy {
    <#
    .SYNOPSIS
        NIC guc tasarrufu veya RSS ayarini adaptor bazinda, geri alinabilir sekilde uygular.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [Parameter(Mandatory)]
        [ValidateSet("PowerSaving", "LowLatencyRss")]
        [string]$Mode,
        [switch]$Undo,
        [switch]$DryRun,
        [ValidateNotNullOrEmpty()]
        [string]$StatePath = "$env:ProgramData\KaanToolbox\state\network-adapter-policy.json"
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $statePath = $StatePath
    $state = @{ PowerSaving = @(); LowLatencyRss = @() }

    function Test-KaanPhysicalAdapterCandidate {
        param([Parameter(Mandatory)]$Adapter)

        $name = [string]$Adapter.Name
        if ([string]::IsNullOrWhiteSpace($name) -or [string]$Adapter.Status -ne "Up") { return $false }

        $hardwareProperty = $Adapter.PSObject.Properties["HardwareInterface"]
        if ($hardwareProperty -and $null -ne $hardwareProperty.Value) {
            try {
                if (-not [Convert]::ToBoolean($hardwareProperty.Value)) { return $false }
            } catch { return $false }
        }

        $virtualProperty = $Adapter.PSObject.Properties["Virtual"]
        if ($virtualProperty -and $null -ne $virtualProperty.Value) {
            try {
                if ([Convert]::ToBoolean($virtualProperty.Value)) { return $false }
            } catch { return $false }
        }

        # CultureInvariant: tr-TR'de -notmatch buyuk harfli tunel adlarini ('WINTUN') dislayamiyordu.
        $identity = "$name $([string]$Adapter.InterfaceDescription)"
        return -not [regex]::IsMatch($identity, '(npcap|loopback|hyper-v|vethernet|\bvirtual\b|virtualbox|vmware|tap(?:-|_|\s)?windows|wireguard|wintun|\bvpn\b|container|\bwsl\b)', 'IgnoreCase, CultureInvariant')
    }

    function Get-KaanAdapterRssCapability {
        param([Parameter(Mandatory)][string]$AdapterName)

        try {
            $rssItems = @(Get-NetAdapterRss -Name $AdapterName -ErrorAction Stop)
        } catch {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "RSS desteklenmiyor veya sorgulanamiyor; adaptor atlandi ($AdapterName): $($_.Exception.Message)"
            return $null
        }

        $rss = @($rssItems | Where-Object { $null -ne $_ }) | Select-Object -First 1
        if ($null -eq $rss -or $null -eq $rss.PSObject.Properties["Enabled"]) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "RSS yetenek nesnesi bulunamadi; adaptor atlandi: $AdapterName"
            return $null
        }
        return $rss
    }

    # The undo writes adapter settings from this record with admin rights
    if (-not (Test-KaanStateFileUsable -Path $statePath -Component "Network")) { return $false }
    if (Test-Path -LiteralPath $statePath -PathType Leaf) {
        try {
            $savedState = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop
            $state.PowerSaving = @($savedState.PowerSaving)
            $state.LowLatencyRss = @($savedState.LowLatencyRss)
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC geri alma kaydi okunamadi: $($_.Exception.Message)"
            return $false
        }
    }

    function Save-KaanNetworkStateFile {
        param([hashtable]$Value)
        if (-not (Initialize-KaanStateDirectory -Path $statePath -Component "Network")) {
            throw "NIC geri alma klasoru guvenli sekilde hazirlanamadi."
        }
        $json = [ordered]@{
            Version = 1
            UpdatedAt = (Get-Date).ToString("o")
            PowerSaving = @($Value.PowerSaving)
            LowLatencyRss = @($Value.LowLatencyRss)
        } | ConvertTo-Json -Depth 10
        $temp = "$statePath.tmp.$([Guid]::NewGuid().ToString('N'))"
        $swap = "$statePath.swap.$([Guid]::NewGuid().ToString('N')).bak"
        try {
            [IO.File]::WriteAllText($temp, $json, (New-Object Text.UTF8Encoding($true)))
            if (Test-Path -LiteralPath $statePath -PathType Leaf) { [IO.File]::Replace($temp, $statePath, $swap, $true) }
            else { Move-Item -LiteralPath $temp -Destination $statePath }
        } finally {
            Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
            Remove-Item -LiteralPath $swap -Force -ErrorAction SilentlyContinue
        }
    }

    if ($Undo) {
        $records = @($state[$Mode])
        if ($records.Count -eq 0) {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "$Mode icin KaanUtil geri alma kaydi bulunamadi; adaptor ayarlari degistirilmedi."
            return $false
        }
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $($records.Count) adaptorun $Mode ayari geri yuklenecek."
            return $true
        }

        if ($Mode -eq "LowLatencyRss") {
            $remainingRecords = [Collections.Generic.List[object]]::new()
            $restoredCount = 0
            $skippedCount = 0
            $failedCount = 0

            foreach ($record in $records) {
                $recordName = [string]$record.Name
                if ([string]::IsNullOrWhiteSpace($recordName)) {
                    $failedCount++
                    $remainingRecords.Add($record)
                    Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "RSS geri alma kaydinda adaptor adi gecersiz; kayit korundu."
                    continue
                }

                $rss = Get-KaanAdapterRssCapability -AdapterName $recordName
                if ($null -eq $rss) {
                    $skippedCount++
                    $remainingRecords.Add($record)
                    continue
                }

                try {
                    $targetEnabled = [bool]$record.Enabled
                    if ([bool]$rss.Enabled -ne $targetEnabled) {
                        if ($targetEnabled) { Enable-NetAdapterRss -Name $recordName -NoRestart -Confirm:$false -ErrorAction Stop }
                        else { Disable-NetAdapterRss -Name $recordName -NoRestart -Confirm:$false -ErrorAction Stop }

                        $verified = Get-KaanAdapterRssCapability -AdapterName $recordName
                        if ($null -eq $verified -or [bool]$verified.Enabled -ne $targetEnabled) {
                            throw "RSS geri alma sonucu dogrulanamadi."
                        }
                    }
                    $restoredCount++
                    Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "RSS onceki durumuna donduruldu: $recordName"
                } catch {
                    $failedCount++
                    $remainingRecords.Add($record)
                    Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "RSS ayari geri alinamadi ($recordName): $($_.Exception.Message)"
                }
            }

            if ($restoredCount -gt 0) {
                $state.LowLatencyRss = $remainingRecords.ToArray()
                try {
                    if ($state.PowerSaving.Count -eq 0 -and $state.LowLatencyRss.Count -eq 0) {
                        Remove-Item -LiteralPath $statePath -Force -ErrorAction Stop
                    } else {
                        Save-KaanNetworkStateFile -Value $state
                    }
                } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "RSS geri alma kaydi guncellenemedi: $($_.Exception.Message)"
                    return $false
                }
                Write-KaanUiLog -Level $(if ($failedCount -eq 0) { "SUCCESS" } else { "WARN" }) -Component "Network" -Message "RSS geri alma tamamlandi: $restoredCount basarili, $skippedCount atlandi, $failedCount hatali."
                return ($failedCount -eq 0)
            }

            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "RSS geri alma uygulanamadi: uygun adaptor yok; $skippedCount kayit atlandi, $failedCount kayit hatali."
            return $false
        }

        $success = $true
        foreach ($record in $records) {
            try {
                if ($record.PowerManagement) {
                    $pm = Get-NetAdapterPowerManagement -Name $record.Name -ErrorAction Stop
                    $setParameters = @{ InputObject = $pm; NoRestart = $true; Confirm = $false; ErrorAction = "Stop" }
                    foreach ($propertyName in @("SelectiveSuspend", "DeviceSleepOnDisconnect")) {
                        $savedProperty = $record.PowerManagement.PSObject.Properties[$propertyName]
                        if ($savedProperty -and $null -ne $savedProperty.Value) { $setParameters[$propertyName] = [string]$savedProperty.Value }
                    }
                    if ($setParameters.Count -gt 4) { Set-NetAdapterPowerManagement @setParameters }
                }
                foreach ($advanced in @($record.Advanced)) {
                    $advVals = @($advanced.RegistryValue | Where-Object { $null -ne $_ })
                    if ($advVals.Count -gt 0) {
                        Set-NetAdapterAdvancedProperty -Name $record.Name -RegistryKeyword $advanced.RegistryKeyword -RegistryValue $advVals -NoRestart -Confirm:$false -ErrorAction Stop
                    }
                }
            } catch {
                $success = $false
                Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC ayari geri alinamadi ($($record.Name)): $($_.Exception.Message)"
            }
        }
        if ($success) {
            $state[$Mode] = @()
            if ($state.PowerSaving.Count -eq 0 -and $state.LowLatencyRss.Count -eq 0) { Remove-Item -LiteralPath $statePath -Force -ErrorAction SilentlyContinue }
            else {
                try {
                    Save-KaanNetworkStateFile -Value $state
                } catch {
                    $success = $false
                    Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC geri alma kaydi guncellenemedi: $($_.Exception.Message)"
                }
            }
            if ($success) {
                Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "$Mode NIC ayarlari onceki durumuna donduruldu."
            }
        }
        return $success
    }

    try {
        $discoveredAdapters = @(Get-NetAdapter -Physical -ErrorAction Stop | Where-Object Status -eq "Up")
    } catch {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] Fiziksel ag adaptorleri salt okunur sorgulanamadi; opsiyonel NIC adimi degisiklik yapmadan atlandi: $($_.Exception.Message)"
            return $true
        }
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "Fiziksel ag adaptorleri sorgulanamadi: $($_.Exception.Message)"
        return $false
    }

    $adapters = [Collections.Generic.List[object]]::new()
    $filteredCount = 0
    foreach ($adapter in $discoveredAdapters) {
        if (Test-KaanPhysicalAdapterCandidate -Adapter $adapter) {
            $adapters.Add($adapter)
        } else {
            $filteredCount++
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Sanal, loopback veya fiziksel olmayan adaptor atlandi: $([string]$adapter.Name)"
        }
    }

    if ($adapters.Count -eq 0) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] Erisilebilir etkin fiziksel ag adaptoru yok; istege bagli NIC adimi degisiklik yapmadan atlandi."
            return $true
        }
        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Etkin fiziksel ag adaptoru bulunamadi."
        return $false
    }

    $records = [Collections.Generic.List[object]]::new()
    $appliedCount = 0

    if ($Mode -eq "LowLatencyRss") {
        $rssCandidates = [Collections.Generic.List[object]]::new()
        $rssSkippedCount = $filteredCount
        foreach ($adapter in $adapters) {
            $rss = Get-KaanAdapterRssCapability -AdapterName ([string]$adapter.Name)
            if ($null -eq $rss) {
                $rssSkippedCount++
                continue
            }
            $rssCandidates.Add([pscustomobject]@{
                Name = [string]$adapter.Name
                Enabled = [bool]$rss.Enabled
            })
        }

        if ($rssCandidates.Count -eq 0) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "RSS destekleyen etkin fiziksel adaptor bulunamadi; opsiyonel RSS adimi degisiklik yapmadan atlandi ($rssSkippedCount adaptor)."
            return $true
        }

        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $($rssCandidates.Count) RSS uyumlu adaptorde etkinlestirme dogrulanacak; $rssSkippedCount adaptor atlandi."
            return $true
        }

        $existingRecords = @($state.LowLatencyRss)
        $snapshotChanged = $false
        foreach ($candidate in $rssCandidates) {
            if ($candidate.Enabled) { continue }
            $knownRecord = @($existingRecords | Where-Object { [string]::Equals([string]$_.Name, [string]$candidate.Name, [System.StringComparison]::OrdinalIgnoreCase) }) | Select-Object -First 1
            if ($null -eq $knownRecord) {
                $existingRecords += [pscustomobject]@{ Name = $candidate.Name; Enabled = $false }
                $snapshotChanged = $true
            }
        }

        if ($snapshotChanged) {
            $state.LowLatencyRss = $existingRecords
            try {
                Save-KaanNetworkStateFile -Value $state
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "RSS degisikligi oncesi geri alma kaydi yazilamadi; hicbir adaptor degistirilmedi: $($_.Exception.Message)"
                return $false
            }
        }

        $failedCount = 0
        foreach ($candidate in $rssCandidates) {
            try {
                if (-not $candidate.Enabled) {
                    Enable-NetAdapterRss -Name $candidate.Name -NoRestart -Confirm:$false -ErrorAction Stop
                    $verified = Get-KaanAdapterRssCapability -AdapterName $candidate.Name
                    if ($null -eq $verified -or -not [bool]$verified.Enabled) {
                        throw "RSS etkinlestirme sonucu dogrulanamadi."
                    }
                    Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "RSS etkinlestirildi: $($candidate.Name)"
                } else {
                    Write-KaanUiLog -Level "INFO" -Component "Network" -Message "RSS zaten etkin: $($candidate.Name)"
                }
                $appliedCount++
            } catch {
                $failedCount++
                Write-KaanUiLog -Level "WARN" -Component "Network" -Message "RSS etkinlestirilemedi; diger adaptorlerle devam ediliyor ($($candidate.Name)): $($_.Exception.Message)"
            }
        }

        if ($appliedCount -gt 0 -and $failedCount -eq 0) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "RSS politikasi tamamlandi: $appliedCount uygun adaptor basarili, $rssSkippedCount adaptor atlandi, $failedCount adaptor hatali."
            return $true
        }

        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "RSS politikasi hicbir uygun adaptorde uygulanamadi; $rssSkippedCount adaptor atlandi, $failedCount adaptor hatali."
        return $false
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $($adapters.Count) etkin fiziksel adaptorde $Mode uygulanacak."
        return $true
    }

    # $failedCount yalnizca LowLatencyRss dalinda baslatiliyor ve o dal buraya
    # ulasmadan donuyor; PowerSaving yolunda acikca sifirlanmalidir.
    $failedCount = 0

    # ---- 1. AsAMA: yalniz OKU, hicbir sey degistirme -------------------------
    # Geri alma guvenligi: geri alma kaydi diske yazilmadan sisteme DOKUNULMAZ. Onceki surum
    # her adaptoru okuyup ANINDA degistiriyor, kaydi ise dongu BITTIKTEN SONRA
    # yaziyordu; Save-KaanNetworkStateFile basarisiz olursa (disk dolu, yetki, gecersiz
    # yol) veya surec dongu ortasinda olursa adaptorler DEGISMIS ama geri alma
    # kaydi HIC OLUSMAMIS oluyordu. Kardes fonksiyon Set-KaanNicLatencyTuning
    # zaten dogru sirayi kullaniyor; burada da ayni sozlesme uygulaniyor.
    $plan = New-Object System.Collections.Generic.List[object]
    foreach ($adapter in $adapters) {
        try {
            $pm = Get-NetAdapterPowerManagement -Name $adapter.Name -ErrorAction SilentlyContinue
            $advanced = @(Get-NetAdapterAdvancedProperty -Name $adapter.Name -AllProperties -ErrorAction SilentlyContinue |
                Where-Object { $_.RegistryKeyword -in @("*EEE", "EnableGreenEthernet", "PowerSaveMode") })

            $plan.Add([pscustomobject]@{ Adapter = $adapter; PowerManagement = $pm; Advanced = $advanced })

            # Every later run still changes every up adapter, so an adapter the record does not
            # list yet (Ethernet plugged in after the first run) is added; a listed one keeps
            # its first, original values.
            $alreadyRecorded = @($state[$Mode] | Where-Object { $null -ne $_ -and [string]::Equals([string]$_.Name, [string]$adapter.Name, [System.StringComparison]::OrdinalIgnoreCase) }).Count -gt 0
            if (-not $alreadyRecorded) {
                $records.Add([pscustomobject]@{
                    Name = $adapter.Name
                    PowerManagement = if ($pm) { [pscustomobject]@{ SelectiveSuspend = $pm.SelectiveSuspend; DeviceSleepOnDisconnect = $pm.DeviceSleepOnDisconnect } } else { $null }
                    Advanced = @($advanced | ForEach-Object { [pscustomobject]@{ RegistryKeyword = $_.RegistryKeyword; RegistryValue = @($_.RegistryValue | Where-Object { $null -ne $_ }) } })
                })
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "NIC durumu okunamadi ($($adapter.Name)): $($_.Exception.Message)"
        }
    }

    # ---- 2. AsAMA: kaydi DISKE yaz; yazilamazsa HICBIR SEY degistirme --------
    if ($records.Count -gt 0) {
        try {
            $state[$Mode] = @(@($state[$Mode] | Where-Object { $null -ne $_ }) + $records.ToArray())
            Save-KaanNetworkStateFile -Value $state
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "NIC geri alma kaydi yazilamadi; hicbir adaptor degistirilmedi: $($_.Exception.Message)"
            return $false
        }
    }

    # ---- 3. AsAMA: kayit guvende, simdi uygula -------------------------------
    foreach ($item in $plan) {
        try {
            $pm = $item.PowerManagement
            if ($pm) {
                $setParameters = @{ InputObject = $pm; NoRestart = $true; Confirm = $false; ErrorAction = "Stop" }
                if ($pm.PSObject.Properties["SelectiveSuspend"] -and [string]$pm.SelectiveSuspend -ne "Unsupported") { $setParameters["SelectiveSuspend"] = "Disabled" }
                if ($pm.PSObject.Properties["DeviceSleepOnDisconnect"] -and [string]$pm.DeviceSleepOnDisconnect -ne "Unsupported") { $setParameters["DeviceSleepOnDisconnect"] = "Disabled" }
                if ($setParameters.Count -gt 4) { Set-NetAdapterPowerManagement @setParameters }
            }
            foreach ($property in $item.Advanced) {
                # ErrorAction Stop: onceki surum SilentlyContinue kullanip yine de
                # $appliedCount++ yapiyordu, yani basarisiz yazma "uygulandi" sayiliyordu.
                Set-NetAdapterAdvancedProperty -InputObject $property -RegistryValue 0 -NoRestart -Confirm:$false -ErrorAction Stop
            }
            $appliedCount++
        } catch {
            $failedCount++
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "NIC ayari uygulanamadi ($($item.Adapter.Name)): $($_.Exception.Message)"
        }
    }

    if ($appliedCount -eq 0 -and $failedCount -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "$Mode NIC politikasi hicbir adaptorde uygulanamadi ($failedCount hata)."
        return $false
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "$Mode NIC politikasi tamamlandi: $appliedCount adaptor basarili, $failedCount adaptor hatali."
    return $true
}
