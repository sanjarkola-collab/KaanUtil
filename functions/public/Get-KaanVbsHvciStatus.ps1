function Get-KaanVbsHvciStatus {
    <#
    .SYNOPSIS
        VBS (Virtualization-Based Security) ve HVCI (Memory Integrity) durumunu sorgular ve renkli HUD tablosu gosterir.
    .DESCRIPTION
        Win32_DeviceGuard CIM sinifi uzerinden VBS ve HVCI yapilandirma/calisma durumunu okur.
        Sonuclari renkli HUD tablosu olarak gosterir:
          - Yesil  : Oyun icin guvenli (VBS/HVCI kapali, dusuk DPC gecikmesi)
          - Sari   : Etkin ama gecikme etkisi var
          - Kirmizi: Kritik gecikme etkisi
        E-Spor veya guvenlik modu onerileri sunar.

        Desteklenen VBS Durumlari:
          0 = Calismiyor, 1 = Etkin (reboot bekliyor), 2 = Calisiyor
        Guvenlik Servisleri:
          1 = Credential Guard, 2 = HVCI (Memory Integrity)
    .PARAMETER Quiet
        Konsol ciktisini bastirir, yalnizca PSCustomObject dondurur.
    .OUTPUTS
        [pscustomobject] VBS/HVCI durum raporu
    .EXAMPLE
        Get-KaanVbsHvciStatus
        # Renkli HUD tablosu gosterir ve durum nesnesini dondurur
    .EXAMPLE
        $status = Get-KaanVbsHvciStatus -Quiet
        if ($status.HvciRunning) { Write-Warning "HVCI aktif - DPC gecikmesi yukselebilir" }
    #>
    [CmdletBinding()]
    param(
        [switch]$Quiet
    )

    # --- Sabitler ---
    $component = "VBS-HVCI"
    $vbsSupported = $false
    $vbsConfigured = $false
    $vbsRunning = $false
    $hvciConfigured = $false
    $hvciRunning = $false
    $credGuardRunning = $false
    $secServicesConfigured = @()
    $secServicesRunning = @()
    $vbsStatusRaw = 0
    $dpcImpact = "Bilinmiyor"

    Write-KaanUiLog -Level "INFO" -Component $component -Message "VBS/HVCI durum sorgusu baslatiliyor..."

    # --- DeviceGuard CIM sorgulama ---
    $deviceGuard = $null
    try {
        $deviceGuard = Get-CimInstance -Namespace "root\Microsoft\Windows\DeviceGuard" `
                                       -ClassName "Win32_DeviceGuard" `
                                       -ErrorAction Stop
    }
    catch {
        Write-KaanUiLog -Level "WARN" -Component $component -Message "Win32_DeviceGuard CIM sinifi okunamadi: $($_.Exception.Message)"
        Write-KaanUiLog -Level "WARN" -Component $component -Message "Bu sistem VBS/DeviceGuard desteklemiyor olabilir."
    }

    if ($deviceGuard) {
        $vbsSupported = $true

        # VBS Yapilandirma durumu (AvailableSecurityProperties varsa destekleniyor)
        $availableProps = @()
        if ($deviceGuard.AvailableSecurityProperties) {
            $availableProps = @($deviceGuard.AvailableSecurityProperties | ForEach-Object { [int]$_ })
        }

        # VBS Durumu: 0=Calismiyor, 1=Etkin(reboot bekliyor), 2=Calisiyor
        $vbsStatusRaw = [int]$deviceGuard.VirtualizationBasedSecurityStatus
        $vbsRunning = ($vbsStatusRaw -eq 2)
        $vbsConfigured = ($vbsStatusRaw -ge 1)

        # Yapilandirilmis guvenlik servisleri
        if ($deviceGuard.SecurityServicesConfigured) {
            $secServicesConfigured = @($deviceGuard.SecurityServicesConfigured | ForEach-Object { [int]$_ })
            $hvciConfigured = ($secServicesConfigured -contains 2)
        }

        # Calisan guvenlik servisleri
        if ($deviceGuard.SecurityServicesRunning) {
            $secServicesRunning = @($deviceGuard.SecurityServicesRunning | ForEach-Object { [int]$_ })
            $hvciRunning = ($secServicesRunning -contains 2)
            $credGuardRunning = ($secServicesRunning -contains 1)
        }
    }
    else {
        # DeviceGuard CIM yoksa registry fallback dene
        try {
            $dgReg = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard" `
                                       -Name "EnableVirtualizationBasedSecurity" `
                                       -ErrorAction SilentlyContinue
            if ($dgReg -and $dgReg.EnableVirtualizationBasedSecurity -ge 1) {
                $vbsSupported = $true
                $vbsConfigured = $true
                Write-KaanUiLog -Level "INFO" -Component $component -Message "Registry uzerinden VBS yapilandirmasi tespit edildi."
            }

            $hvciReg = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" `
                                         -Name "Enabled" `
                                         -ErrorAction SilentlyContinue
            if ($hvciReg -and $hvciReg.Enabled -ge 1) {
                $hvciConfigured = $true
            }
        }
        catch {
            Write-KaanUiLog -Level "WARN" -Component $component -Message "Registry fallback da okunamadi: $($_.Exception.Message)"
        }
    }

    # --- DPC Gecikme Etkisi Hesaplama ---
    if (-not $vbsSupported) {
        $dpcImpact = "Yok (VBS desteklenmiyor)"
    }
    elseif ($hvciRunning -and $vbsRunning) {
        $dpcImpact = "Yuksek (+5-15us) - VBS+HVCI aktif, DPC/ISR gecikmesi artar"
    }
    elseif ($vbsRunning -and -not $hvciRunning) {
        $dpcImpact = "Orta (+2-5us) - VBS aktif, HVCI kapali"
    }
    elseif ($vbsConfigured -and -not $vbsRunning) {
        $dpcImpact = "Dusuk - VBS yapilandirilmis ama calismiyor (reboot gerekebilir)"
    }
    else {
        $dpcImpact = "Yok - VBS/HVCI kapali, minimum gecikme"
    }

    # --- Sonuc Nesnesi ---
    $result = [pscustomobject]@{
        VbsSupported              = $vbsSupported
        VbsConfigured             = $vbsConfigured
        VbsRunning                = $vbsRunning
        VbsStatusRaw              = $vbsStatusRaw
        HvciConfigured            = $hvciConfigured
        HvciRunning               = $hvciRunning
        CredentialGuardRunning    = $credGuardRunning
        SecurityServicesConfigured = $secServicesConfigured
        SecurityServicesRunning   = $secServicesRunning
        DpcLatencyImpact          = $dpcImpact
        EvaluatedAt               = Get-Date
    }

    # --- Renkli HUD Tablosu ---
    if (-not $Quiet) {
        Write-Host ""
        Write-Host "  ╔══════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
        Write-Host "  ║              VBS / HVCI DURUM PANOSU                            ║" -ForegroundColor Cyan
        Write-Host "  ╠══════════════════════════════════════════════════════════════════╣" -ForegroundColor Cyan

        # VBS Destek
        $vbsSupportColor = if ($vbsSupported) { "Yellow" } else { "Green" }
        $vbsSupportText  = if ($vbsSupported) { "Destekleniyor" } else { "Desteklenmiyor" }
        Write-Host "  ║  VBS Destek        : " -ForegroundColor Cyan -NoNewline
        Write-Host ("{0,-42}" -f $vbsSupportText) -ForegroundColor $vbsSupportColor -NoNewline
        Write-Host " ║" -ForegroundColor Cyan

        # VBS Yapilandirma
        $vbsCfgColor = if ($vbsConfigured) { "Yellow" } else { "Green" }
        $vbsCfgText  = if ($vbsConfigured) { "Yapilandirilmis" } else { "Yapilandirilmamis" }
        Write-Host "  ║  VBS Yapilandirma  : " -ForegroundColor Cyan -NoNewline
        Write-Host ("{0,-42}" -f $vbsCfgText) -ForegroundColor $vbsCfgColor -NoNewline
        Write-Host " ║" -ForegroundColor Cyan

        # VBS Calisma
        $vbsRunColor = if ($vbsRunning) { "Red" } else { "Green" }
        $vbsRunText  = if ($vbsRunning) { "CALISIYOR" } else { "Kapali" }
        Write-Host "  ║  VBS Calisma       : " -ForegroundColor Cyan -NoNewline
        Write-Host ("{0,-42}" -f $vbsRunText) -ForegroundColor $vbsRunColor -NoNewline
        Write-Host " ║" -ForegroundColor Cyan

        # HVCI Yapilandirma
        $hvciCfgColor = if ($hvciConfigured) { "Yellow" } else { "Green" }
        $hvciCfgText  = if ($hvciConfigured) { "Yapilandirilmis" } else { "Yapilandirilmamis" }
        Write-Host "  ║  HVCI Yapilandirma : " -ForegroundColor Cyan -NoNewline
        Write-Host ("{0,-42}" -f $hvciCfgText) -ForegroundColor $hvciCfgColor -NoNewline
        Write-Host " ║" -ForegroundColor Cyan

        # HVCI Calisma (Memory Integrity)
        $hvciRunColor = if ($hvciRunning) { "Red" } else { "Green" }
        $hvciRunText  = if ($hvciRunning) { "CALISIYOR (Memory Integrity Aktif)" } else { "Kapali" }
        Write-Host "  ║  HVCI Calisma      : " -ForegroundColor Cyan -NoNewline
        Write-Host ("{0,-42}" -f $hvciRunText) -ForegroundColor $hvciRunColor -NoNewline
        Write-Host " ║" -ForegroundColor Cyan

        # Credential Guard
        $cgColor = if ($credGuardRunning) { "Yellow" } else { "DarkGray" }
        $cgText  = if ($credGuardRunning) { "Aktif" } else { "Kapali" }
        Write-Host "  ║  Credential Guard  : " -ForegroundColor Cyan -NoNewline
        Write-Host ("{0,-42}" -f $cgText) -ForegroundColor $cgColor -NoNewline
        Write-Host " ║" -ForegroundColor Cyan

        # DPC Gecikme Etkisi
        $dpcColor = if ($hvciRunning -and $vbsRunning) { "Red" } elseif ($vbsRunning) { "Yellow" } else { "Green" }
        Write-Host "  ║  DPC Gecikme Etkisi: " -ForegroundColor Cyan -NoNewline
        $dpcDisplayText = if ($dpcImpact.Length -gt 42) { $dpcImpact.Substring(0, 42) } else { $dpcImpact }
        Write-Host ("{0,-42}" -f $dpcDisplayText) -ForegroundColor $dpcColor -NoNewline
        Write-Host " ║" -ForegroundColor Cyan

        Write-Host "  ╠══════════════════════════════════════════════════════════════════╣" -ForegroundColor Cyan

        # --- Oneri ---
        if ($hvciRunning -or $vbsRunning) {
            Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
            Write-Host "ONERI: e-Spor Modu                                            " -ForegroundColor Yellow -NoNewline
            Write-Host " ║" -ForegroundColor Cyan
            Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
            Write-Host "VBS/HVCI kapatilmasi onerilir:                                " -ForegroundColor Yellow -NoNewline
            Write-Host " ║" -ForegroundColor Cyan
            Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
            Write-Host "  bcdedit /set hypervisorlaunchtype off                       " -ForegroundColor White -NoNewline
            Write-Host " ║" -ForegroundColor Cyan
            Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
            Write-Host "  reg add HKLM\...\HypervisorEnforcedCodeIntegrity /v Enabled" -ForegroundColor White -NoNewline
            Write-Host " ║" -ForegroundColor Cyan
            Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
            Write-Host "  /t REG_DWORD /d 0 /f  +  Yeniden baslatma gerekli         " -ForegroundColor White -NoNewline
            Write-Host " ║" -ForegroundColor Cyan
        }
        else {
            Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
            Write-Host "DURUM: Guvenlik Modu                                          " -ForegroundColor Green -NoNewline
            Write-Host " ║" -ForegroundColor Cyan
            if ($vbsSupported) {
                Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
                Write-Host "VBS/HVCI kapali - Dusuk DPC gecikmesi, oyun icin ideal.    " -ForegroundColor Green -NoNewline
                Write-Host " ║" -ForegroundColor Cyan
                Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
                Write-Host "Maksimum koruma icin VBS/HVCI acilabilir (gecikme artar).   " -ForegroundColor DarkGray -NoNewline
                Write-Host " ║" -ForegroundColor Cyan
            }
            else {
                Write-Host "  ║  " -ForegroundColor Cyan -NoNewline
                Write-Host "Sistem VBS desteklemiyor - ek islem gerekmiyor.            " -ForegroundColor DarkGray -NoNewline
                Write-Host " ║" -ForegroundColor Cyan
            }
        }

        Write-Host "  ╚══════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
        Write-Host ""
    }

    # --- Loglama ---
    if ($hvciRunning -or $vbsRunning) {
        Write-KaanUiLog -Level "WARN" -Component $component -Message "e-Spor Modu: VBS/HVCI kapatilmasi onerilir (bcdedit /set hypervisorlaunchtype off)"
    }
    else {
        Write-KaanUiLog -Level "INFO" -Component $component -Message "Guvenlik Modu: VBS/HVCI kapali veya desteklenmiyor, DPC gecikmesi minimum."
    }

    Write-KaanUiLog -Level "INFO" -Component $component -Message ("VBS={0}, HVCI={1}, CredGuard={2}, DPC={3}" -f $vbsRunning, $hvciRunning, $credGuardRunning, $dpcImpact)

    return $result
}
