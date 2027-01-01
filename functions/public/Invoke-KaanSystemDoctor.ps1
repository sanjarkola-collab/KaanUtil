function Invoke-KaanSystemDoctor {
    <#
    .SYNOPSIS
        Performs deep automated diagnostics and non-destructive repairs for core Windows subsystem integrity.
    .DESCRIPTION
        Diagnoses and heals Windows Component Store (DISM / SFC), WMI repository consistency,
        Network Winsock & TCP/IP stack, Windows Update service cache, and physical disk SMART health.
        Runs safely with full logging and zero data loss.
    .PARAMETER RepairAll
        If specified, automatically applies safe repairs for identified subsystem faults.
    .PARAMETER DryRun
        Simulates the diagnostic and repair workflow without modifying system state.
    #>
    [CmdletBinding()]
    param(
        [switch]$RepairAll,
        [switch]$ResetNetworkStack,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "=== KAANUTIL DERIN SISTEM TESHIS VE ONARIM DOKTORU BASLATILIYOR ==="

    $report = [pscustomobject]@{
        ComponentStoreHealthy = $true
        WmiRepositoryHealthy  = $true
        NetworkStackHealthy   = $true
        WindowsUpdateHealthy  = $true
        DiskHealth            = "Normal"
        RebootRequired        = $false
        RebootReasons         = New-Object System.Collections.Generic.List[string]
        UwfProtected          = $false
        FirmwareMode          = "Unknown"
        SecureBootEnabled     = $null
        SfcDeferred           = $false
        RepairsPerformed      = New-Object System.Collections.Generic.List[string]
        IssuesFound           = New-Object System.Collections.Generic.List[string]
    }

    $winmgmtExe = if (Get-Command -Name 'winmgmt' -CommandType Function -ErrorAction SilentlyContinue) {
        'winmgmt'
    } else {
        Join-Path $env:SystemRoot 'System32\wbem\WinMgmt.exe'
    }
    $dismExe = Join-Path $env:SystemRoot 'System32\dism.exe'
    $dismStartFile = 'dism.exe'
    $sfcStartFile = 'sfc.exe'

    # 1. WMI Repository Bütünlük Kontrolü
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[1/5] WMI (Windows Management Instrumentation) omurgasi denetleniyor..."
        $wmiTest = & $winmgmtExe /verifyrepository
        # CultureInvariant: tr-TR'de 'consistent' -match 'CONSISTENT' False doner (I/ı); saglikli
        # depo "tutarsiz" sayiliyordu. \bconsistent: "is inconsistent" saglikli sayilmasin. \u0131 = 'ı'.
        if ([regex]::IsMatch(($wmiTest -join "`n"), '\bconsistent|tutarl[\u0131i]', 'IgnoreCase, CultureInvariant')) {
            Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "WMI omurgasi saglikli ve tutarli."
        } else {
            $report.WmiRepositoryHealthy = $false
            $report.IssuesFound.Add("WMI veri tabani tutarsiz veya bozulmus.")
            Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "WMI veri tabaninda tutarsizlik tespit edildi: $wmiTest"

            if ($RepairAll -and -not $isDryRun) {
                Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "WMI omurgasi onariliyor (winmgmt /salvagerepository)..."
                $global:LASTEXITCODE = 0
                $null = & $winmgmtExe /salvagerepository
                $salvageExit = $LASTEXITCODE
                $wmiVerifyAfter = & $winmgmtExe /verifyrepository
                $verifyOk = ($salvageExit -eq 0) -and [regex]::IsMatch(($wmiVerifyAfter -join "`n"), '\bconsistent|tutarl[\u0131i]', 'IgnoreCase, CultureInvariant')
                if ($verifyOk) {
                    $report.WmiRepositoryHealthy = $true
                    $report.RepairsPerformed.Add("WMI repository basariyla onarildi.")
                    Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "WMI omurgasi onarildi ve yeniden dogrulandi."
                } else {
                    $report.WmiRepositoryHealthy = $false
                    $report.IssuesFound.Add("WMI repository onarimi basarisiz oldu veya dogrulama tutarsiz kaldi (Cikis: $salvageExit).")
                    Write-KaanUiLog -Level "ERROR" -Component "SystemDoctor" -Message "WMI omurgasi onarilamadi (Cikis: $salvageExit): $wmiVerifyAfter"
                }
            }
        }
    } catch {
        $report.WmiRepositoryHealthy = $false
        $report.IssuesFound.Add("WMI denetim hatasi: $($_.Exception.Message)")
        Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "WMI denetim hatasi: $($_.Exception.Message)"
    }

    # 2. Windows Component Store & Sistem Dosyası Bütünlüğü
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[2/5] Windows Component Store (DISM) durumu sorgulaniyor..."
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[DryRun] DISM /Online /Cleanup-Image /CheckHealth ve SFC taramasi yapilacak."
        } elseif ($RepairAll) {
            $isOffline = ($null -ne $sync -and $sync.Offline -eq $true)
            if ($isOffline) {
                Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Cevrimdisi kip: DISM /RestoreHealth cevrimici kaynak gerektirebilecegi icin atlandi; yalnizca SFC calistiriliyor."
            } else {
                Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "DISM saglik onarimi calistiriliyor (DISM /Online /Cleanup-Image /RestoreHealth)..."
                $dismProc = $null
                try {
                    $dismProc = Start-Process -FilePath $dismStartFile -ArgumentList @('/Online', '/Cleanup-Image', '/RestoreHealth', '/Quiet') -Wait -PassThru -NoNewWindow
                    if ($dismProc.ExitCode -eq 0) {
                        Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "DISM Component Store basariyla onarildi."
                        $report.RepairsPerformed.Add("DISM Component Store RestoreHealth tamamlandi.")
                    } elseif ($dismProc.ExitCode -eq 3010) {
                        $report.RebootRequired = $true
                        $report.SfcDeferred = $true
                        $report.RebootReasons.Add("DISM /RestoreHealth (3010)")
                        Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "DISM onarimi tamamlandi; yeniden baslatma bekleniyor (Cikis: 3010). Bekleyen CBS islemleri nedeniyle SFC taramasi yeniden baslatma sonrasina ertelendi."
                        $report.RepairsPerformed.Add("DISM Component Store RestoreHealth tamamlandi (yeniden baslatma gerekli; SFC ertelendi).")
                    } else {
                        $report.ComponentStoreHealthy = $false
                        $report.IssuesFound.Add("DISM Component Store RestoreHealth basarisiz oldu (Cikis: $($dismProc.ExitCode)).")
                        Write-KaanUiLog -Level "ERROR" -Component "SystemDoctor" -Message "DISM /RestoreHealth basarisiz oldu (Cikis: $($dismProc.ExitCode))."
                    }
                } finally {
                    if ($dismProc -is [System.IDisposable]) { $dismProc.Dispose() }
                }
            }

            if ($report.SfcDeferred) {
                Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "SFC /scannow, bilgisayar yeniden baslatildiktan sonra calistirilmak uzere atlandi."
            } else {
                Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "SFC sistem dosyalari onariliyor (sfc /scannow)..."
                $sfcProc = $null
                try {
                    $sfcProc = Start-Process -FilePath $sfcStartFile -ArgumentList @('/scannow') -Wait -PassThru -NoNewWindow
                    if ($sfcProc.ExitCode -eq 0) {
                        Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "SFC dosya dogrulamasi tamamlandi; bozuk sistem dosyalari onarildi."
                        $report.RepairsPerformed.Add("SFC /scannow dosya onarimi tamamlandi.")
                    } else {
                        $report.ComponentStoreHealthy = $false
                        $report.IssuesFound.Add("SFC /scannow tamamlanamadi veya onarilamayan dosyalar buldu (Cikis: $($sfcProc.ExitCode)).")
                        Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "SFC cikis kodu: $($sfcProc.ExitCode)"
                    }
                } finally {
                    if ($sfcProc -is [System.IDisposable]) { $sfcProc.Dispose() }
                }
            }
        } else {
            $checkOut = ''
            $checkExit = -1
            if (Get-Command -Name 'Invoke-KaanNativeTool' -ErrorAction SilentlyContinue) {
                $dismRes = Invoke-KaanNativeTool -FilePath $dismExe -Arguments @('/Online', '/Cleanup-Image', '/CheckHealth') -Component 'SystemDoctor' -What 'DISM CheckHealth'
                $checkOut = [string]$dismRes.Output
                $checkExit = if ($dismRes.PSObject.Properties['ExitCode']) { [int]$dismRes.ExitCode } elseif ($dismRes.Success) { 0 } else { 1 }
            } else {
                $global:LASTEXITCODE = 0
                $checkOut = (& $dismExe /Online /Cleanup-Image /CheckHealth | Out-String)
                $checkExit = $LASTEXITCODE
            }
            $hasStoreCorruption = [regex]::IsMatch($checkOut, 'repairable|corrupt|onar[\u0131i]labilir|bozulma', 'IgnoreCase, CultureInvariant') -and -not [regex]::IsMatch($checkOut, 'no component store corruption|bozulma alg[\u0131i]lanmad[\u0131i]|bozulma tespit edilmedi', 'IgnoreCase, CultureInvariant')
            if ($checkExit -eq 0 -and -not $hasStoreCorruption) {
                Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "DISM Component Store saglikli (bozulma tespit edilmedi)."
            } else {
                $report.ComponentStoreHealthy = $false
                $report.IssuesFound.Add("Windows Component Store bozulma tespit edildi (RestoreHealth gereklidir).")
                Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "DISM Component Store bozulma tespit etti (Cikis: $checkExit)."
            }
        }
    } catch {
        $report.ComponentStoreHealthy = $false
        $report.IssuesFound.Add("DISM/SFC tarama hatasi: $($_.Exception.Message)")
        Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "DISM/SFC tarama hatasi: $($_.Exception.Message)"
    }

    # 3. Ağ Yığını (Winsock & TCP/IP Stack) Bütünlüğü
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[3/5] Ag soketleri (Winsock), ARP ve DNS istemci sagligi denetleniyor..."
        $dnsClientSvc = Get-Service -Name "Dnscache" -ErrorAction SilentlyContinue
        if ($dnsClientSvc -and ($dnsClientSvc.StartType -eq "Disabled" -or $dnsClientSvc.Status -ne "Running")) {
            $report.NetworkStackHealthy = $false
            $report.IssuesFound.Add("DNS Istemcisi (Dnscache) servisi sagliksiz (Durum=$($dnsClientSvc.Status), Baslangic=$($dnsClientSvc.StartType)).")
        }

        if ($ResetNetworkStack -and $isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[DryRun] Winsock, IP yigini ve DNS onbellegi sifirlanacak."
        } elseif ($ResetNetworkStack) {
            $netshExe = Join-Path $env:SystemRoot 'System32\netsh.exe'
            $arpExe = Join-Path $env:SystemRoot 'System32\arp.exe'
            & $netshExe winsock reset | Out-Null
            $winsockExit = $LASTEXITCODE
            & $netshExe int ip reset | Out-Null
            $ipExit = $LASTEXITCODE
            Clear-DnsClientCache -ErrorAction SilentlyContinue
            if ($winsockExit -ne 0 -or $ipExit -ne 0) {
                $report.NetworkStackHealthy = $false
                $report.IssuesFound.Add("Ag yigini sifirlama kismen basarisiz oldu (winsock=$winsockExit, ip=$ipExit).")
                Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Winsock/IP sifirlama cikis kodlari: winsock=$winsockExit, ip=$ipExit."
            } else {
                if (Get-Command -Name 'Invoke-KaanNativeTool' -ErrorAction SilentlyContinue) {
                    $null = Invoke-KaanNativeTool -FilePath $arpExe -Arguments @('-d', '*') -Component 'SystemDoctor' -What 'ARP onbellegi temizligi'
                } else {
                    $prevEap = $ErrorActionPreference
                    $ErrorActionPreference = 'Continue'
                    try { $null = & $arpExe -d * } finally { $ErrorActionPreference = $prevEap }
                }
                $report.RebootRequired = $true
                if (-not $report.RebootReasons.Contains('Winsock/TCP-IP reset')) { $report.RebootReasons.Add('Winsock/TCP-IP reset') }
                Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "Winsock ve TCP/IP ag yigini sifirlandi; DNS ve ARP onbellegi temizlendi."
                $report.RepairsPerformed.Add("Winsock, IP yigini, ARP ve DNS temizligi yapildi (yeniden baslatma onerilir).")
            }
        } elseif ($report.NetworkStackHealthy) {
            Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "Ag yigini salt okunur denetimi saglikli."
        } else {
            Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Ag yigini denetiminde sorun tespit edildi."
        }
    } catch {
        $report.NetworkStackHealthy = $false
        Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Ag yigini denetimi/onarimi tamamlanamadi: $($_.Exception.Message)"
    }

    # 4. Windows Update & BITS Servis Sağlığı
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[4/5] Windows Update (wuauserv) ve BITS kuyruk sagligi denetleniyor..."
        $wuService = Get-Service -Name "wuauserv" -ErrorAction SilentlyContinue
        $bitsService = Get-Service -Name "BITS" -ErrorAction SilentlyContinue

        if ($null -eq $wuService) {
            $report.WindowsUpdateHealthy = $false
            $report.IssuesFound.Add("Windows Update (wuauserv) servisi bulunamadi.")
        } elseif ($wuService.StartType -eq "Disabled") {
            $report.WindowsUpdateHealthy = $false
            $report.IssuesFound.Add("Windows Update servisi devre disi.")
        }
        # Windows Update downloads through BITS; a disabled BITS stalls every update silently
        if ($null -eq $bitsService) {
            $report.WindowsUpdateHealthy = $false
            $report.IssuesFound.Add("BITS servisi bulunamadi.")
        } elseif ($bitsService.StartType -eq "Disabled") {
            $report.WindowsUpdateHealthy = $false
            $report.IssuesFound.Add("BITS (arka plan aktarim) servisi devre disi; Windows Update indiremez.")
        }
        # Sophia-Script-for-Windows inspired read-only checks for CryptSvc & UsoSvc
        foreach ($extraWuSvc in @('CryptSvc', 'UsoSvc')) {
            $svcObj = Get-Service -Name $extraWuSvc -ErrorAction SilentlyContinue
            if ($null -ne $svcObj -and $svcObj.StartType -eq "Disabled") {
                $report.WindowsUpdateHealthy = $false
                $report.IssuesFound.Add("$extraWuSvc servisi devre disi; Windows Update imzalama/orkestrasyon islemleri etkilenebilir.")
            }
        }

        if ($RepairAll -and -not $isDryRun) {
            Stop-Service -Name wuauserv, bits -Force -ErrorAction SilentlyContinue
            $softDist = Join-Path $env:SystemRoot "SoftwareDistribution\Download"
            if (Test-Path -LiteralPath $softDist) {
                Get-ChildItem -LiteralPath $softDist -Recurse -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            }
            if ($bitsService -and $bitsService.StartType -eq "Disabled") {
                Set-Service -Name "BITS" -StartupType Manual -ErrorAction SilentlyContinue
            }
            if ($wuService -and $wuService.StartType -eq "Disabled") {
                Set-Service -Name "wuauserv" -StartupType Manual -ErrorAction SilentlyContinue
            }
            foreach ($extraWuSvc in @('CryptSvc', 'UsoSvc')) {
                $extraBefore = Get-Service -Name $extraWuSvc -ErrorAction SilentlyContinue
                if ($null -ne $extraBefore -and $extraBefore.StartType -eq "Disabled") {
                    Set-Service -Name $extraWuSvc -StartupType Manual -ErrorAction SilentlyContinue
                }
            }
            Start-Service -Name bits, wuauserv, CryptSvc, UsoSvc -ErrorAction SilentlyContinue
            $wuAfter = Get-Service -Name "wuauserv" -ErrorAction SilentlyContinue
            $bitsAfter = Get-Service -Name "BITS" -ErrorAction SilentlyContinue
            $cryptAfter = Get-Service -Name "CryptSvc" -ErrorAction SilentlyContinue
            $usoAfter = Get-Service -Name "UsoSvc" -ErrorAction SilentlyContinue
            $report.WindowsUpdateHealthy = (
                $null -ne $wuAfter -and $wuAfter.StartType -ne "Disabled" -and
                $null -ne $bitsAfter -and $bitsAfter.StartType -ne "Disabled" -and
                ($null -eq $cryptAfter -or $cryptAfter.StartType -ne "Disabled") -and
                ($null -eq $usoAfter -or $usoAfter.StartType -ne "Disabled")
            )
            if ($report.WindowsUpdateHealthy) {
                Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "Windows Update indirme kuyrugu ve onbellegi temizlendi."
                $report.RepairsPerformed.Add("Windows Update SoftwareDistribution onbellegi temizlendi.")
            } else {
                Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Windows Update/BITS onarimi sonrasi servisler hala sagliksiz."
                $report.IssuesFound.Add("Windows Update/BITS onarim sonrasi devre disi veya eksik kaldi.")
            }
        }
    } catch {
        $report.WindowsUpdateHealthy = $false
        Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Windows Update onbellegi temizlenemedi: $($_.Exception.Message)"
    }

    # 5. NVMe / SSD SMART Sağlık Taraması
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[5/5] Fiziksel disk ve depolama birimleri SMART sagligi teshis ediliyor..."
        $disks = @(Get-PhysicalDisk -ErrorAction SilentlyContinue)
        foreach ($d in $disks) {
            $status = [string]$d.HealthStatus
            $opStatus = [string]$d.OperationalStatus
            if ($status -eq 'Unhealthy') {
                $report.DiskHealth = "Kritik (Unhealthy)"
                $report.IssuesFound.Add("Disk saglik hatasi ($($d.FriendlyName)): HealthStatus=$status, OperationalStatus=$opStatus")
            } elseif (-not [string]::IsNullOrWhiteSpace($status) -and $status -ne 'Healthy') {
                if ($report.DiskHealth -eq "Normal") { $report.DiskHealth = "Uyari ($status)" }
                $report.IssuesFound.Add("Disk saglik uyarisi ($($d.FriendlyName)): HealthStatus=$status, OperationalStatus=$opStatus")
            }
            Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message ("Disk: {0} ({1} GB, {2}) -> Saglik: {3}, Calisma: {4}" -f $d.FriendlyName, [math]::Round($d.Size / 1GB, 1), $d.MediaType, $status, $opStatus)
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Fiziksel disk SMART durumu okunamadi: $($_.Exception.Message)" }

    # 6. Bekleyen Yeniden Baslatma & Birlesik Yazma Filtresi (UWF) Salt Okunur Denetimi
    try {
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') {
            $report.RebootRequired = $true
            $report.RebootReasons.Add('Component Based Servicing (CBS)')
        }
        if (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') {
            $report.RebootRequired = $true
            $report.RebootReasons.Add('Windows Update')
        }
        $smProps = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue
        if ($null -ne $smProps -and $null -ne $smProps.PSObject.Properties['PendingFileRenameOperations'] -and @($smProps.PendingFileRenameOperations | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) }).Count -gt 0) {
            $report.RebootRequired = $true
            $report.RebootReasons.Add('PendingFileRenameOperations')
        }
        $uwfProps = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\uwfvol' -Name 'Start' -ErrorAction SilentlyContinue
        if ($null -ne $uwfProps -and $null -ne $uwfProps.PSObject.Properties['Start'] -and ([int]$uwfProps.Start -in @(0, 1))) {
            $report.UwfProtected = $true
            $report.IssuesFound.Add("Unified Write Filter (UWF) aktif; yeniden baslatma sonrasi disk degisiklikleri silinebilir.")
            Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "UWF (uwfvol) aktif tespit edildi: sistem surucusu degisiklikleri yeniden baslatmada sifirlanabilir."
        }
        if ($report.RebootReasons.Count -gt 0) {
            Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message ("Bekleyen yeniden baslatma nedenleri: " + ($report.RebootReasons -join ', '))
        }
        # Read-only Firmware Mode (UEFI/Legacy) & SecureBoot status (MIT farag2/Sophia-Script-for-Windows)
        $sbProps = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State' -Name 'UEFISecureBootEnabled' -ErrorAction SilentlyContinue
        if ($null -ne $sbProps -and $null -ne $sbProps.PSObject.Properties['UEFISecureBootEnabled']) {
            $report.FirmwareMode = 'UEFI'
            $report.SecureBootEnabled = ([int]$sbProps.UEFISecureBootEnabled -eq 1)
        } else {
            $fwProps = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control' -Name 'PEFirmwareType' -ErrorAction SilentlyContinue
            if ($null -ne $fwProps -and $null -ne $fwProps.PSObject.Properties['PEFirmwareType']) {
                $report.FirmwareMode = switch ([int]$fwProps.PEFirmwareType) {
                    2       { 'UEFI' }
                    1       { 'Legacy' }
                    default { 'Unknown' }
                }
            }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Bekleyen yeniden baslatma/UWF denetimi okunamadi: $($_.Exception.Message)" }

    Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message ("Sistem Doktoru Taramasi Tamamlandi. Tespit Edilen Sorun: {0}, Yapilan Onarim: {1}" -f $report.IssuesFound.Count, $report.RepairsPerformed.Count)
    return $report
}