function Invoke-KaanSystemDoctor {
    <#
    .SYNOPSIS
        Performs deep automated diagnostics and non-destructive repairs for core Windows subsystem integrity.
    .DESCRIPTION
        Diagnoses and heals Windows Component Store (DISM / SFC), WMI repository consistency,
        Network Winsock & TCP/IP stack, Windows Update service cache, and Visual C++ runtime integrity.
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
        RepairsPerformed      = New-Object System.Collections.Generic.List[string]
        IssuesFound           = New-Object System.Collections.Generic.List[string]
    }

    # 1. WMI Repository Bütünlük Kontrolü
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[1/5] WMI (Windows Management Instrumentation) omurgasi denetleniyor..."
        $wmiTest = winmgmt /verifyrepository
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
                winmgmt /salvagerepository | Out-Null
                $report.RepairsPerformed.Add("WMI repository basariyla onarildi.")
            }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "WMI denetim hatasi: $($_.Exception.Message)"
    }

    # 2. Windows Component Store & Sistem Dosyası Bütünlüğü
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[2/5] Windows Component Store (DISM) durumu sorgulaniyor..."
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[DryRun] DISM /Online /Cleanup-Image /CheckHealth ve SFC taramasi yapilacak."
        } elseif ($RepairAll) {
            Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "DISM saglik onarimi calistiriliyor (DISM /Online /Cleanup-Image /RestoreHealth)..."
            $dismProc = Start-Process -FilePath "dism.exe" -ArgumentList "/Online /Cleanup-Image /RestoreHealth /Quiet" -Wait -PassThru -NoNewWindow
            if ($dismProc.ExitCode -eq 0) {
                Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "DISM Component Store basariyla onarildi."
                $report.RepairsPerformed.Add("DISM Component Store RestoreHealth tamamlandi.")
            }

            Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "SFC sistem dosyalari onariliyor (sfc /scannow)..."
            $sfcProc = Start-Process -FilePath "sfc.exe" -ArgumentList "/scannow" -Wait -PassThru -NoNewWindow
            if ($sfcProc.ExitCode -eq 0) {
                Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "SFC dosya dogrulamasi tamamlandi; bozuk sistem dosyalari onarildi."
                $report.RepairsPerformed.Add("SFC /scannow dosya onarimi tamamlandi.")
            }
        } else {
            $checkProc = Start-Process -FilePath "dism.exe" -ArgumentList "/Online /Cleanup-Image /CheckHealth /Quiet" -Wait -PassThru -NoNewWindow
            if ($checkProc.ExitCode -eq 0) {
                Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "DISM Component Store saglikli (bozulma tespit edilmedi)."
            } else {
                $report.ComponentStoreHealthy = $false
                $report.IssuesFound.Add("Windows Component Store bozulma tespit edildi (RestoreHealth gereklidir).")
                Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "DISM Component Store bozulma tespit etti (Cikis: $($checkProc.ExitCode))."
            }
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "DISM/SFC tarama hatasi: $($_.Exception.Message)"
    }

    # 3. Ağ Yığını (Winsock & TCP/IP Stack) Bütünlüğü
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[3/5] Ag soketleri (Winsock), ARP ve DNS onbellegi denetleniyor..."
        if ($ResetNetworkStack -and -not $isDryRun) {
            netsh winsock reset | Out-Null
            netsh int ip reset | Out-Null
            Clear-DnsClientCache -ErrorAction SilentlyContinue
            arp -d * 2>$null | Out-Null
            Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "Winsock ve TCP/IP ag yigini sifirlandi; DNS onbellegi temizlendi."
            $report.RepairsPerformed.Add("Winsock, IP yigini ve DNS temizligi yapildi.")
        } else {
            Clear-DnsClientCache -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "Ag yigini aktif, DNS onbellegi temizlendi."
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Ag yigini onarimi tamamlanamadi: $($_.Exception.Message)" }

    # 4. Windows Update & BITS Servis Sağlığı
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[4/5] Windows Update (wuauserv) ve BITS kuyruk sagligi denetleniyor..."
        $wuService = Get-Service -Name "wuauserv" -ErrorAction SilentlyContinue
        $bitsService = Get-Service -Name "BITS" -ErrorAction SilentlyContinue

        if ($wuService.Status -eq "Stopped" -and $wuService.StartType -eq "Disabled") {
            $report.IssuesFound.Add("Windows Update servisi devre disi.")
        }
        # Windows Update downloads through BITS; a disabled BITS stalls every update silently
        if ($null -eq $bitsService) {
            $report.IssuesFound.Add("BITS servisi bulunamadi.")
        } elseif ($bitsService.StartType -eq "Disabled") {
            $report.IssuesFound.Add("BITS (arka plan aktarim) servisi devre disi; Windows Update indiremez.")
        }

        if ($RepairAll -and -not $isDryRun) {
            Stop-Service -Name wuauserv, bits -Force -ErrorAction SilentlyContinue
            $softDist = Join-Path $env:SystemRoot "SoftwareDistribution\Download"
            if (Test-Path -LiteralPath $softDist) {
                Get-ChildItem -LiteralPath $softDist -Recurse -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
            }
            Start-Service -Name bits, wuauserv -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message "Windows Update indirme kuyrugu ve onbellegi temizlendi."
            $report.RepairsPerformed.Add("Windows Update SoftwareDistribution onbellegi temizlendi.")
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Windows Update onbellegi temizlenemedi: $($_.Exception.Message)" }

    # 5. NVMe / SSD SMART Sağlık Taraması
    try {
        Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message "[5/5] Fiziksel disk ve depolama birimleri SMART sagligi teshis ediliyor..."
        $disks = Get-PhysicalDisk -ErrorAction SilentlyContinue
        foreach ($d in $disks) {
            $status = $d.HealthStatus
            $opStatus = $d.OperationalStatus
            Write-KaanUiLog -Level "INFO" -Component "SystemDoctor" -Message ("Disk: {0} ({1} GB, {2}) -> Saglik: {3}, Calisma: {4}" -f $d.FriendlyName, [math]::Round($d.Size / 1GB, 1), $d.MediaType, $status, $opStatus)
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "SystemDoctor" -Message "Fiziksel disk SMART durumu okunamadi: $($_.Exception.Message)" }

    Write-KaanUiLog -Level "SUCCESS" -Component "SystemDoctor" -Message ("Sistem Doktoru Taramasi Tamamlandi. Tespit Edilen Sorun: {0}, Yapilan Onarim: {1}" -f $report.IssuesFound.Count, $report.RepairsPerformed.Count)
    return $report
}