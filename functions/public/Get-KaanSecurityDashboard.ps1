function Get-KaanSecurityDashboard {
    <#
    .SYNOPSIS
        Uç nokta güvenlik durumunu (Secure Boot, TPM, VBS, HVCI, Credential Guard, LSA, ASR ve DoH) analiz eder ve puanlar.
    .OUTPUTS
        [pscustomobject] Kapsamlı güvenlik gösterge tablosu ve puanı (0-100)
    #>
    [CmdletBinding()]
    param()

    $secureBoot = $false
    try { $secureBoot = [bool](Confirm-SecureBootUEFI -ErrorAction Stop) } catch { Write-KaanUiLog -Level "WARN" -Component "Security" -Message "Secure Boot durumu okunamadi: $($_.Exception.Message)" }

    $tpmReady = $false
    try {
        $tpm = Get-Tpm -ErrorAction SilentlyContinue
        $tpmReady = ($tpm -and $tpm.TpmPresent -and $tpm.TpmReady)
    } catch { Write-KaanUiLog -Level "WARN" -Component "Security" -Message "TPM durumu okunamadi: $($_.Exception.Message)" }

    $vbsRunning = $false
    $hvciRunning = $false
    $credGuardRunning = $false
    try {
        $deviceGuard = Get-KaanCachedCimInstance -Namespace 'root\Microsoft\Windows\DeviceGuard' -ClassName 'Win32_DeviceGuard' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($deviceGuard) {
            $vbsRunning = ($deviceGuard.VirtualizationBasedSecurityStatus -eq 2)
            $runningServices = @($deviceGuard.SecurityServicesRunning | ForEach-Object { [int]$_ })
            $credGuardRunning = ($runningServices -contains 1)
            $hvciRunning = ($runningServices -contains 2)
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "Security" -Message "VBS/HVCI durumu okunamadi: $($_.Exception.Message)" }

    $lsaPpl = $false
    try {
        $lsaReg = Get-ItemProperty -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" -Name "RunAsPPL" -ErrorAction SilentlyContinue
        $lsaPpl = ($lsaReg -and $lsaReg.RunAsPPL -ge 1)
    } catch { Write-KaanUiLog -Level "WARN" -Component "Security" -Message "LSA RunAsPPL durumu okunamadi: $($_.Exception.Message)" }

    # ASR: KURAL SAYISI DEGIL, EYLEM SAYILIR.
    #
    # Onceki surum AttackSurfaceReductionRules_Ids.Count kullaniyordu. O liste
    # bir kuralin YAPILANDIRILMIS oldugunu soyler, ETKIN oldugunu DEGIL:
    #   Action 0 = Devre disi     (koruma YOK, ama Ids listesinde DURUR)
    #   Action 1 = Blok           (gercek koruma)
    #   Action 2 = Denetim/Audit  (yalnizca loglar, ENGELLEMEZ)
    #   Action 6 = Uyar/Warn      (kullanici gecebilir - kismi koruma)
    # Yani kullanici tum kurallari Devre Disi yapsa bile skor "19 aktif kural"
    # gorup 15 puan veriyordu. Bu, guvenlik panosunun yanlis guven vermesi
    # demektir - depodaki en agir plasebo sinifi.
    #
    # Update-KaanLiveTelemetry.ps1:64 DOGRU deseni zaten kullaniyordu
    # (Actions | Where { $_ -eq 1 }); pano ve menu kullanmiyordu.
    $asrEnabledCount = 0   # yalnizca Blok (1)
    $asrWarnCount    = 0   # Uyar (6) - kismi
    $asrAuditCount   = 0   # Denetim (2) - koruma yok
    $asrConfigured   = 0   # yapilandirilmis toplam
    try {
        $mpPref = Get-MpPreference -ErrorAction SilentlyContinue
        if ($mpPref -and $mpPref.AttackSurfaceReductionRules_Ids) {
            $asrActions      = @($mpPref.AttackSurfaceReductionRules_Actions)
            $asrConfigured   = @($mpPref.AttackSurfaceReductionRules_Ids).Count
            $asrEnabledCount = @($asrActions | Where-Object { [int]$_ -eq 1 }).Count
            $asrWarnCount    = @($asrActions | Where-Object { [int]$_ -eq 6 }).Count
            $asrAuditCount   = @($asrActions | Where-Object { [int]$_ -eq 2 }).Count
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "Security" -Message "ASR kural sayisi okunamadi: $($_.Exception.Message)" }

    $dohActive = $false
    try {
        $dohPolicy = (Get-ItemProperty -Path "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Name "DoHPolicy" -ErrorAction SilentlyContinue).DoHPolicy
        if ($null -ne $dohPolicy -and [int]$dohPolicy -ge 2) { $dohActive = $true }
        elseif ([string]$dohPolicy -ne '1') {
            # Windows 11 ships Cloudflare, Google and Quad9 DoH registrations (AutoUpgrade off), so
            # "any registration exists" was always true. DoH is in use only when a DNS server an
            # interface is configured with has a registration that upgrades to DoH.
            $configuredDns = @(Get-DnsClientServerAddress -ErrorAction SilentlyContinue | ForEach-Object { $_.ServerAddresses } | Where-Object { $_ } | ForEach-Object { [string]$_ })
            $upgradedDns = @(Get-DnsClientDohServerAddress -ErrorAction SilentlyContinue | Where-Object { $_.AutoUpgrade -eq $true -and $configuredDns -contains [string]$_.ServerAddress })
            if ($upgradedDns.Count -gt 0) { $dohActive = $true }
        }
    } catch { Write-KaanUiLog -Level "WARN" -Component "Security" -Message "DoH durumu okunamadi: $($_.Exception.Message)" }

    # Güvenlik Puanı Hesaplama (100 Üzerinden)
    $score = 0
    if ($secureBoot) { $score += 15 }
    if ($tpmReady) { $score += 15 }
    if ($vbsRunning) { $score += 15 }
    if ($hvciRunning) { $score += 15 }
    if ($lsaPpl -or $credGuardRunning) { $score += 15 }
    if ($asrEnabledCount -ge 6) { $score += 15 } elseif ($asrEnabledCount -gt 0) { $score += 8 }
    if ($dohActive) { $score += 10 }

    return [pscustomobject]@{
        SecurityScore       = $score
        SecureBoot          = $secureBoot
        TpmReady            = $tpmReady
        VbsRunning          = $vbsRunning
        HvciRunning         = $hvciRunning
        CredentialGuard     = $credGuardRunning
        LsaProtection       = $lsaPpl
        AsrRulesActiveCount = $asrEnabledCount   # yalnizca Blok (Action=1)
        AsrRulesWarnCount   = $asrWarnCount      # Uyar (Action=6) - kullanici gecebilir
        AsrRulesAuditCount  = $asrAuditCount     # Denetim (Action=2) - engellemez
        AsrRulesConfigured  = $asrConfigured     # yapilandirilmis toplam (etkin DEGIL)
        DoHActive           = $dohActive
        EvaluatedAt         = Get-Date
    }
}
