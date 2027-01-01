function Optimize-KaanNetworkLatency {
    <#
    .SYNOPSIS
        Ağ kartı güç tasarrufunu devre dışı bırakır, TCP gecikmesini düşürür, RSS, MMCSS ve GPU önceliğini oyunlar için optimize eder.
    .DESCRIPTION
        NicholasBly/Windows-11-Latency-Optimization ve CrysisDaye SecureCore.Network pratikleri ile donanım düzeyinde gecikmeyi düşürür.

        KURAL 1 (PLASEBO YASAK) UYUMU - docs/PLACEBO.md ile hizalandi:
          * NetworkThrottlingIndex = 0xFFFFFFFF YAZILMAZ. Kendi PLACEBO.md'miz bu
            degeri "olculmus sekilde zararli" olarak siniflandiriyor: throttling
            zaten ~10 paket/ms (~15 Mbps) ustunde devreye girer, oyun trafigi o
            esige ulasmaz ve kapatmak NDIS.sys DPC gecikmesini ARTIRIR. Bunun
            yerine Windows varsayilani olan 10 kullanilir (Set-KaanGamingLatency
            ile ayni deger).
          * SystemResponsiveness = 0 YAZILMAZ. Set-KaanGamingLatency,
            Set-KaanAudioLatencyTuning ve Invoke-KaanWindowsPolish'in tamami 10
            yaziyordu; burada 0 yazmak ayni anahtar icin ucuncu bir deger uretip
            hangi fonksiyonun son calistigina bagli belirsiz sistem durumu
            olusturuyordu. Tek deger: 10.

        GERI ALMA UYUMU:
          Tum registry yazmalari Set-KaanPolicyBundle uzerinden yapilir; onceki
          durum yedeklenir ve -Undo ile GERCEK orijinal degere donulur. Deger
          onceden yoksa geri almada silinir, sifirlanmaz.
    .PARAMETER Undo
        Uygulanan MMCSS, TCP ve NIC ayarlarini orijinal durumlarina geri dondurur.
    .OUTPUTS
        [bool] Her iki yonde de tum adimlar basariliysa $true. Ortalama ping (ms) gunluge yazilir.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DisableNicPowerSaving,
        [switch]$EnableRss,
        [switch]$OptimizeMmmssGaming,
        [switch]$Undo,
        [switch]$DryRun
    )

    $doDisableNicPowerSaving = if ($PSBoundParameters.ContainsKey('DisableNicPowerSaving')) { [bool]$DisableNicPowerSaving } else { $true }
    $doEnableRss = if ($PSBoundParameters.ContainsKey('EnableRss')) { [bool]$EnableRss } else { $true }
    $doOptimizeMmmssGaming = if ($PSBoundParameters.ContainsKey('OptimizeMmmssGaming')) { [bool]$OptimizeMmmssGaming } else { $true }
    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $mmcssBundle = "NetworkLatency_MMCSS"
    $tcpBundle   = "NetworkLatency_TcpInterfaces"
    $nicBundle   = "NetworkLatency_NicPower"

    $profilePath = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile'
    $mmcssValues = @(
        @{ Path = $profilePath; Name = 'SystemResponsiveness';   Type = 'DWord'; Value = 10 },
        # Win32PrioritySeparation = 0x26 (38): kisa kuantum + degisken + on plan
        # artisi 2. Yaygin paylasilan 0x24 (36) YANLISTIR: PsPrioritySeparation
        # alanini 0 yapar ve on plan artisini tamamen SIFIRLAR.
        # Kaynak: Atlas win32-priority-separation.yml, PC-Tuning bitmask tablosu.
        @{ Path = 'HKLM:\SYSTEM\CurrentControlSet\Control\PriorityControl'; Name = 'Win32PrioritySeparation'; Type = 'DWord'; Value = 38 }
    )

    # =========================================================================
    #  GERI ALMA
    # =========================================================================
    if ($Undo) {
        Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Ağ gecikmesi optimizasyonu geri alınıyor..."
        $allOk = $true
        # Each bundle restores only the values it writes; the TCP and NIC keys are per adapter
        $tcpPattern = '^HKLM:\\SYSTEM\\CurrentControlSet\\Services\\Tcpip\\Parameters\\Interfaces\\\{[0-9A-Fa-f-]{36}\}$'
        $nicPattern = '^HKLM:\\SYSTEM\\CurrentControlSet\\Control\\Class\\\{4d36e972-e325-11ce-bfc1-08002be10318\}\\\d{4}$'
        $bundleDefinitions = @{
            $mmcssBundle = $mmcssValues
            $tcpBundle   = @(foreach ($n in @('TcpAckFrequency', 'TCPNoDelay', 'TcpDelAckTicks')) { @{ PathPattern = $tcpPattern; Name = $n; Type = 'DWord' } })
            $nicBundle   = @(foreach ($n in @('*EEE', 'EnableGreenEthernet', 'PowerSaveMode')) { @{ PathPattern = $nicPattern; Name = $n; Type = 'String' } })
        }
        foreach ($bundle in @($tcpBundle, $nicBundle)) {
            $restored = Restore-KaanPolicyBundle -BundleName $bundle -Values $bundleDefinitions[$bundle] -Component "Network" -DryRun:$isDryRun
            if ($restored -is [bool] -and -not $restored) { $allOk = $false }
        }
        $hasMmcssResp = [bool](Get-Command Set-KaanMmcssResponsiveness -ErrorAction SilentlyContinue)
        $hasFgPrio    = [bool](Get-Command Set-KaanForegroundPriority -ErrorAction SilentlyContinue)
        if ($hasMmcssResp -and $hasFgPrio) {
            if (Test-KaanActionFailed (Set-KaanMmcssResponsiveness -Undo -DryRun:$isDryRun)) { $allOk = $false }
            if (Test-KaanActionFailed (Set-KaanForegroundPriority -Undo -DryRun:$isDryRun)) { $allOk = $false }
        } else {
            if (Get-Command Restore-KaanPolicyBundle -ErrorAction SilentlyContinue) {
                $restoredMmcss = Restore-KaanPolicyBundle -BundleName $mmcssBundle -Values $mmcssValues -Component "Network" -DryRun:$isDryRun
                if ($restoredMmcss -is [bool] -and -not $restoredMmcss) { $allOk = $false }
            }
        }
        if (-not (Restore-KaanMmcssTuning -DryRun:$isDryRun)) { $allOk = $false }
        foreach ($subUndo in @('Set-KaanTcpGlobalTuning', 'Set-KaanTcpCongestionProvider', 'Set-KaanNicLatencyTuning')) {
            if (Get-Command $subUndo -ErrorAction SilentlyContinue) {
                if (Test-KaanActionFailed (& $subUndo -Undo -DryRun:$isDryRun)) { $allOk = $false }
            }
        }

        # RSS de geri alinir. Onceki surumde bu ADIM YOKTU: uygulama tarafi
        # Set-NetAdapterRss ile taban islemciyi CPU 2'ye tasiyor, geri alma
        # yalnizca kayit defteri demetlerini donduruyordu.
        if (Get-Command Set-NetAdapterRss -ErrorAction SilentlyContinue) {
            $rssBackup = Get-KaanTrustedBackupFile -Filter 'NetworkRss_*.json' -Component "Network"
            if ($rssBackup) {
                try {
                    # Assigned before it is wrapped: Windows PowerShell 5.1 emits a JSON array as one
                    # object, so @(... | ConvertFrom-Json) held a single item for two adapters
                    $parsedRss = Get-Content -LiteralPath $rssBackup.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                    $rssState = @($parsedRss)
                    # Each adapter is restored on its own, so one that is gone does not stop the
                    # rest. The backup is retired only when all of them were restored: retiring it
                    # after a failure lost the original values for good.
                    $rssFailed = 0
                    foreach ($entry in $rssState) {
                        if ($isDryRun) {
                            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $($entry.Name): RSS Enabled=$($entry.Enabled), TabanIslemci=$($entry.BaseProcessorNumber) olarak geri yuklenecek."
                            continue
                        }
                        $rssArgs = @{ Name = $entry.Name; Enabled = [bool]$entry.Enabled; NoRestart = $true; ErrorAction = 'Stop' }
                        if ([bool]$entry.Enabled -and $null -ne $entry.BaseProcessorNumber) { $rssArgs['BaseProcessorNumber'] = [int]$entry.BaseProcessorNumber }
                        try {
                            Set-NetAdapterRss @rssArgs
                        } catch {
                            $rssFailed++
                            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "RSS geri yuklenemedi ($($entry.Name)): $($_.Exception.Message)"
                        }
                    }
                    if (-not $isDryRun) {
                        if ($rssFailed -eq 0) {
                            Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "RSS ayarlari yedekten geri yuklendi ($($rssState.Count) adaptor)."
                            Set-KaanBackupFileRestored -Path $rssBackup.FullName -Component "Network" | Out-Null
                        } else {
                            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "$rssFailed adaptorde RSS geri yuklenemedi; yedek korunuyor: $($rssBackup.FullName)"
                            $allOk = $false
                        }
                    }
                } catch {
                    Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "RSS geri yuklenemedi: $($_.Exception.Message)"
                    $allOk = $false
                }
            } else {
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message "RSS yedegi yok; RSS ayarlarina dokunulmadi."
            }
        }

        if ($allOk) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Ağ gecikmesi ayarları geri alındı."
        } else {
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Bazı ağ ayarları geri alınamadı; ayrıntı için günlüğe bakın."
        }
        return $allOk
    }

    Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Ağ gecikmesi, ping ve oyun/MMCSS optimizasyonu başlatılıyor..."
    # Every sub-step reports failure as $false or a result object instead of throwing; they used to
    # go to Out-Null and the run always ended "tamamlandı" with the average ping as its result
    $failedSteps = [System.Collections.Generic.List[string]]::new()

    # =========================================================================
    #  1. TCP Nagle / gecikmeli ACK  -  ARAYUZ BASINA
    # =========================================================================
    # TcpAckFrequency, TCPNoDelay ve TcpDelAckTicks ARAYUZE OZEL degerlerdir:
    # TCP/IP yigini bunlari yalnizca
    #   ...\Tcpip\Parameters\Interfaces\{arayuz-GUID}
    # altindan okur. Global ...\Tcpip\Parameters altina yazmak SESSIZCE ETKISIZDIR
    # (bu dosyanin onceki surumu tam olarak bunu yapiyordu: "Nagle iptali"
    # raporlaniyor ama hicbir sey degismiyordu).
    $tcpValues = @()
    try {
        $activeAdapters = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
        foreach ($adapter in $activeAdapters) {
            $guid = [string]$adapter.InterfaceGuid
            if ([string]::IsNullOrWhiteSpace($guid)) { continue }
            $ifPath = "HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces\$guid"
            $tcpValues += @{ Path = $ifPath; Name = 'TcpAckFrequency'; Type = 'DWord'; Value = 1 }
            $tcpValues += @{ Path = $ifPath; Name = 'TCPNoDelay';      Type = 'DWord'; Value = 1 }
            $tcpValues += @{ Path = $ifPath; Name = 'TcpDelAckTicks';  Type = 'DWord'; Value = 0 }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Ağ arayüzleri okunamadı: $($_.Exception.Message)"
    }

    if ($tcpValues.Count -gt 0) {
        if (Test-KaanActionFailed (Set-KaanPolicyBundle -BundleName $tcpBundle -Values $tcpValues -Component "Network" -DryRun:$isDryRun)) {
            $failedSteps.Add("Nagle/gecikmeli ACK")
        } else {
            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Nagle/gecikmeli ACK ayarı $($tcpValues.Count / 3) etkin arayüze uygulandı. Not: yalnızca TCP'yi etkiler; UDP tabanlı oyunlarda ping'i düşürmez."
        }
    } else {
        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Etkin fiziksel ağ arayüzü bulunamadı; TCP gecikme ayarı atlandı."
    }

    # =========================================================================
    #  2. MMCSS & On Plan Onceligi (Set-KaanMmcssResponsiveness / Set-KaanForegroundPriority)
    # =========================================================================
    $hasMmcssResp = [bool](Get-Command Set-KaanMmcssResponsiveness -ErrorAction SilentlyContinue)
    $hasFgPrio    = [bool](Get-Command Set-KaanForegroundPriority -ErrorAction SilentlyContinue)
    if ($hasMmcssResp -and $hasFgPrio) {
        if (Test-KaanActionFailed (Set-KaanMmcssResponsiveness -DryRun:$isDryRun)) {
            $failedSteps.Add("MMCSS")
        }
        if (Test-KaanActionFailed (Set-KaanForegroundPriority -DryRun:$isDryRun)) {
            $failedSteps.Add("Win32PrioritySeparation")
        }
    } else {
        if (Test-KaanActionFailed (Set-KaanPolicyBundle -BundleName $mmcssBundle -Values $mmcssValues -Component "Network" -DryRun:$isDryRun)) {
            $failedSteps.Add("MMCSS")
        }
    }
    # Games gorev profilinin tek sahibi Set-KaanMmcssTuning
    if ($doOptimizeMmmssGaming) {
        if (Test-KaanActionFailed (Set-KaanMmcssTuning -DryRun:$isDryRun)) {
            $failedSteps.Add("MMCSS oyun profili")
        } else {
            Write-KaanUiLog -Level "INFO" -Component "Gaming" -Message "MMCSS Oyun ve GPU zamanlama önceliği 'High' olarak yapılandırıldı."
        }
    }

    # =========================================================================
    #  3. RSS  (acik tutulur - PLACEBO.md: RSS kapatmak DPC'leri tek CPU'ya yigar)
    # =========================================================================
    if ($doEnableRss -and (Get-Command Set-NetAdapterRss -ErrorAction SilentlyContinue)) {
        try {
            # PLACEBO.md / PC-Tuning + GamingPCSetup: RSS ACIK kalir ve taban islemci
            # CPU 2'ye tasinir. RSS'i KAPATMAK tum NDIS DPC'lerini tek CPU'ya (genelde
            # CPU 0) yigar; CPU 0 ayrica saat kesmesi ve cogu ISR'yi tasidigi icin
            # bu, gecikmeyi DUSURMEZ yukseltir.
            $logicalCores = [Environment]::ProcessorCount
            # 2 cekirdekli bir makinede BaseProcessorNumber = 2 gecersizdir; boyle
            # sistemlerde taban islemciye dokunulmaz (uydurma deger yazilmaz).
            $useBaseProcessor = ($logicalCores -ge 4)

            $physicalNics = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })

            # RSS DURUMU YEDEKLENIR.
            # Bu blok Set-NetAdapterRss ile ADAPTOR AYARI degistiriyor ama
            # yedegini ALMIYORDU; -Undo dali yalnizca uc kayit defteri demetini
            # geri yukluyor, RSS'e HIC dokunmuyordu. Yani "geri alindi" denen
            # islemden sonra taban islemci CPU 2'de KALIYORDU.
            # Demet yedekleri kayit defteri icindir; RSS cmdlet tabanli oldugu
            # icin kendi JSON yedegini alir. "Ilk yedek kazanir" sozlesmesi
            # burada da gecerlidir (Get-KaanTrustedBackupFile).
            if (-not $isDryRun -and @($physicalNics).Count -gt 0) {
                try {
                    $existingRss = Get-KaanTrustedBackupFile -Filter 'NetworkRss_*.json' -Component "Network"
                    if ($existingRss) {
                        Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Orijinal RSS yedegi korunuyor (yenisi ALINMADI): $($existingRss.Name)"
                    } else {
                        $rssState = @()
                        foreach ($nic in $physicalNics) {
                            $rss = Get-NetAdapterRss -Name $nic.Name -ErrorAction SilentlyContinue
                            if ($rss) {
                                $rssState += [pscustomobject]@{
                                    Name                 = $nic.Name
                                    Enabled              = [bool]$rss.Enabled
                                    BaseProcessorNumber  = $rss.BaseProcessorNumber
                                }
                            }
                        }
                        if ($rssState.Count -gt 0) {
                            $rssPath = Save-KaanTrustedBackupFile -Name ("NetworkRss_{0}.json" -f (Get-Date -Format 'yyyyMMdd_HHmmss')) -Content (ConvertTo-Json -InputObject @($rssState) -Depth 4) -Component "Network"
                            Write-KaanUiLog -Level "INFO" -Component "Network" -Message "RSS durumu yedeklendi: $rssPath"
                        }
                    }
                } catch {
                    # Yedek alinamazsa RSS'e DOKUNMA.
                    Write-KaanUiLog -Level "ERROR" -Component "Network" -Message "RSS yedegi alinamadi; RSS ayari IPTAL edildi (geri alinamaz degisiklik yapilmaz): $($_.Exception.Message)"
                    $physicalNics = @()
                }
            }

            foreach ($nic in $physicalNics) {
                if ($isDryRun) {
                    $planned = if ($useBaseProcessor) { "RSS etkinleştirilecek, taban işlemci = 2" } else { "RSS etkinleştirilecek (taban işlemci atlandı: $logicalCores çekirdek)" }
                    Write-KaanUiLog -Level "INFO" -Component "Network" -Message "[DryRun] $($nic.Name): $planned"
                    continue
                }

                # -NoRestart: aksi halde her adaptor aninda yeniden baslar ve
                # kullanicinin ag baglantisi (indirme, oyun, uzak oturum) kopar.
                try {
                    if ($useBaseProcessor) {
                        Set-NetAdapterRss -Name $nic.Name -Enabled $true -BaseProcessorNumber 2 -NoRestart -ErrorAction Stop
                    } else {
                        Set-NetAdapterRss -Name $nic.Name -Enabled $true -NoRestart -ErrorAction Stop
                    }
                } catch {
                    $failedSteps.Add("RSS ($($nic.Name))")
                    Write-KaanUiLog -Level "WARN" -Component "Network" -Message "RSS ayarlanamadi ($($nic.Name)): $($_.Exception.Message)"
                }
            }

            if (-not $isDryRun) {
                $baseNote = if ($useBaseProcessor) { "taban işlemci = CPU 2" } else { "taban işlemci atlandı ($logicalCores mantıksal çekirdek)" }
                Write-KaanUiLog -Level "INFO" -Component "Network" -Message "RSS açık tutuldu; $baseNote."
            }
        } catch {
            $failedSteps.Add("RSS")
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "RSS etkinlestirme basarisiz: $($_.Exception.Message)"
        }
    }

    # 3b. Kuresel TCP ayarlari (Zero-Ping matrisi madde 7) - kendi geri alma kaydini yazar.
    if (Get-Command Set-KaanTcpGlobalTuning -ErrorAction SilentlyContinue) {
        if (Test-KaanActionFailed (Set-KaanTcpGlobalTuning -DryRun:$isDryRun)) { $failedSteps.Add("TCP kuresel") }
    }

    # 3b-2. Tikaniklik denetim saglayicisini CUBIC'e sabitle - kendi geri alma
    # kaydini yazar. Ayri fonksiyondur cunku supplemental sablon uzerinden
    # yonetilir, 'netsh int tcp set global' ile degil.
    if (Get-Command Set-KaanTcpCongestionProvider -ErrorAction SilentlyContinue) {
        if (Test-KaanActionFailed (Set-KaanTcpCongestionProvider -DryRun:$isDryRun)) { $failedSteps.Add("TCP tikaniklik denetimi") }
    }

    # 3c. NIC kesme moderasyonu / oncelik-VLAN etiketi (Zero-Ping matrisi madde 8).
    if (Get-Command Set-KaanNicLatencyTuning -ErrorAction SilentlyContinue) {
        if (Test-KaanActionFailed (Set-KaanNicLatencyTuning -DryRun:$isDryRun)) { $failedSteps.Add("NIC gecikme") }
    }

    # =========================================================================
    #  4. NIC guc yonetimi  (YALNIZ gercek ag kartlari)
    # =========================================================================
    if ($doDisableNicPowerSaving) {
        Write-KaanUiLog -Level "INFO" -Component "Network" -Message "NIC Güç Tasarrufu (Energy Efficient Ethernet) devre dışı bırakılıyor..."
        try {
            $classKey = "HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}"
            if (Test-Path $classKey) {
                # Sinif anahtari altinda "Properties" gibi NIC OLMAYAN alt anahtarlar
                # ve sistemde bulunmayan/sanal adaptor kayitlari da vardir. Onceki
                # surum HEPSINE korlemesine yaziyordu. Yalniz KURULU FIZIKSEL
                # adaptorlerin kayitlarina yaziyoruz.
                $physicalIds = @()
                try {
                    $physicalIds = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | ForEach-Object { [string]$_.InterfaceGuid })
                } catch { $physicalIds = @() }

                $nicPowerValues = @()
                foreach ($sub in @(Get-ChildItem $classKey -ErrorAction SilentlyContinue)) {
                    $instanceId = $null
                    try { $instanceId = (Get-ItemProperty -LiteralPath $sub.PSPath -Name 'NetCfgInstanceId' -ErrorAction SilentlyContinue).NetCfgInstanceId } catch { $instanceId = $null }
                    if ([string]::IsNullOrWhiteSpace($instanceId)) { continue }
                    if ($physicalIds.Count -eq 0 -or $instanceId -notin $physicalIds) { continue }

                    foreach ($keyword in @('*EEE', 'EnableGreenEthernet', 'PowerSaveMode')) {
                        $nicPowerValues += @{ Path = [string]$sub.PSPath; Name = $keyword; Type = 'String'; Value = '0' }
                    }
                }

                if ($nicPowerValues.Count -gt 0) {
                    # NOT: *FlowControl bilerek KAPATILMIYOR. Akis denetimini kapatmak
                    # yuksek hizli baglantilarda tampon tasmasinda paket KAYBINA ve
                    # TCP yeniden iletimine yol acar; bu, dusuk ping hedefiyle celisir.
                    if (Test-KaanActionFailed (Set-KaanPolicyBundle -BundleName $nicBundle -Values $nicPowerValues -Component "Network" -DryRun:$isDryRun)) {
                        $failedSteps.Add("NIC guc tasarrufu")
                    }
                } else {
                    Write-KaanUiLog -Level "INFO" -Component "Network" -Message "Güç tasarrufu anahtarı bulunan fiziksel ağ kartı yok; adım atlandı."
                }
            }
        } catch {
            $failedSteps.Add("NIC guc tasarrufu")
            Write-KaanUiLog -Level "WARN" -Component "Network" -Message "NIC guc tasarrufu kapatilamadi: $($_.Exception.Message)"
        }
    }

    # =========================================================================
    #  5. Ping ve jitter olcumu
    # =========================================================================
    $testHosts = @("1.1.1.1", "8.8.8.8", "45.90.28.0")
    $pingResults = @()
    if (-not $isDryRun) {
        foreach ($th in $testHosts) {
            $ping = $null
            try {
                $ping = New-Object System.Net.NetworkInformation.Ping
                $reply = $ping.Send($th, 1000)
                if ($reply.Status -eq "Success") {
                    $pingResults += $reply.RoundtripTime
                }
            } catch {
                Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Ping olcumu basarisiz ($th): $($_.Exception.Message)"
            } finally {
                if ($ping -is [System.IDisposable]) { $ping.Dispose() }
            }
        }
    }

    $avgPing = if ($pingResults.Count -gt 0) { [Math]::Round(($pingResults | Measure-Object -Average).Average, 1) } else { 0 }
    if ($failedSteps.Count -gt 0) {
        Write-KaanUiLog -Level "WARN" -Component "Network" -Message "Ağ ve Oyun optimizasyonu eksik tamamlandı; başarısız adımlar: $($failedSteps -join ', '). Ortalama Ping: $avgPing ms"
        return $false
    }
    Write-KaanUiLog -Level "SUCCESS" -Component "Network" -Message "Ağ ve Oyun optimizasyonu tamamlandı! Ortalama Ping: $avgPing ms"

    # The ping is in the log line above; the result is whether every step went through
    return $true
}
