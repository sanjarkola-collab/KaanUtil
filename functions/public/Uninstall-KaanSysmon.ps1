function Uninstall-KaanSysmon {
    <#
    .SYNOPSIS
        Sysmon servisini ve sürücüsünü sistemden kaldırır.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Sysmon kaldırma işlemi başlatılıyor..."

    $status = Get-KaanSysmonStatus
    if (-not $status.Installed) {
        Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "Sysmon zaten sistemde kurulu değil."
        return $true
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Sysmon" -Message "[DryRun] Sysmon servisi ve sürücüsü kaldırılacak."
        return $true
    }

    $toolsDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "tools" } else { "$env:ProgramData\KaanToolbox\tools" }
    $sysmonExePath = Join-Path $toolsDir "Sysmon64.exe"

    if (-not (Test-Path -LiteralPath $sysmonExePath)) {
        $existingSysmon = Get-Command "Sysmon64.exe", "Sysmon.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($existingSysmon) { $sysmonExePath = $existingSysmon.Source }
    }

    if ($sysmonExePath -and (Test-Path -LiteralPath $sysmonExePath)) {
        $sig = $null
        try {
            $sig = Get-AuthenticodeSignature -LiteralPath $sysmonExePath -ErrorAction Stop
        } catch {
            $sig = $null
        }
        $isMicrosoftSigned = $false
        if ($null -ne $sig -and $sig.Status -eq 'Valid' -and $null -ne $sig.SignerCertificate) {
            $organization = $null
            if ($sig.SignerCertificate.SubjectName) {
                $dn = $sig.SignerCertificate.SubjectName.Decode([System.Security.Cryptography.X509Certificates.X500DistinguishedNameFlags]::UseNewLines)
                foreach ($rdn in ($dn -split "`r?`n")) {
                    if ($rdn.StartsWith('O=', [StringComparison]::OrdinalIgnoreCase)) {
                        $organization = $rdn.Substring(2).Trim().Trim('"')
                    }
                }
            }
            if ([string]::Equals($organization, 'Microsoft Corporation', [StringComparison]::OrdinalIgnoreCase) -or
                ([string]::IsNullOrWhiteSpace($organization) -and [string]$sig.SignerCertificate.Subject -match '(?:^|,\s*)O=("?)Microsoft Corporation\1(?:,|$)')) {
                $isMicrosoftSigned = $true
            }
        }

        if (-not $isMicrosoftSigned) {
            Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "Sysmon ikilisinin Microsoft imzasi dogrulanamadi; dogrudan calistirilmadi, sc.exe yedek yoluna geciliyor: $sysmonExePath"
        } else {
            try {
                $p = Start-Process -FilePath $sysmonExePath -ArgumentList @('-accepteula', '-u') -Wait -NoNewWindow -PassThru
                if ($p.ExitCode -eq 0) {
                    Write-KaanUiLog -Level "SUCCESS" -Component "Sysmon" -Message "Sysmon başarıyla sistemden kaldırıldı."
                    return $true
                }
            } catch { Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "Sysmon kaldirma islemi basarisiz: $($_.Exception.Message)" }
        }
    }

    # Alternatif: servis ve surucu sc.exe ile silinir. Sysmon64.exe servisi "Sysmon64" adiyla
    # kurar (32 bit surum "Sysmon"; Get-KaanSysmonStatus ikisini de okur), surucu SysmonDrv'dir.
    # Onceki yol yalniz "Sysmon"u durdurup siliyor, surucuyu kayitli birakiyor ve sc.exe ne
    # derse desin "silindi" diyordu. Yalniz var olanlara dokunulur; 1072 (silinmek uzere
    # isaretli) yeniden baslatmadan sonra tamamlanir.
    $scExe = Join-Path $env:SystemRoot "System32\sc.exe"
    $targets = [System.Collections.Generic.List[string]]::new()
    foreach ($serviceName in @('Sysmon64', 'Sysmon')) {
        $service = Get-Service -Name $serviceName -ErrorAction SilentlyContinue
        if ($service) {
            Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
            $targets.Add($serviceName)
        }
    }
    $driver = Get-CimInstance -ClassName Win32_SystemDriver -Filter "Name='SysmonDrv'" -ErrorAction SilentlyContinue
    if ($driver) {
        if ([string]$driver.State -eq 'Running') {
            $null = Invoke-KaanNativeTool -FilePath $scExe -Arguments @('stop', 'SysmonDrv') -Component "Sysmon" -What "Sysmon surucusunu durdurma (SysmonDrv)"
        }
        $targets.Add('SysmonDrv')
    }

    $remaining = [System.Collections.Generic.List[string]]::new()
    foreach ($name in $targets) {
        $deleted = Invoke-KaanNativeTool -FilePath $scExe -Arguments @('delete', $name) -Component "Sysmon" -What "Sysmon kaydini silme ($name)"
        if ($null -ne $deleted -and $deleted.ExitCode -eq 1072) {
            Write-KaanUiLog -Level "WARN" -Component "Sysmon" -Message "$name silinmek uzere isaretli; yeniden baslatmadan sonra kaldirilir."
        } elseif ($null -eq $deleted -or -not $deleted.Success) {
            $remaining.Add(("{0} (kod {1})" -f $name, $(if ($null -ne $deleted) { $deleted.ExitCode } else { 'yok' })))
        }
    }

    if ($remaining.Count -eq 0) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Sysmon" -Message ("Sysmon kaldirildi: {0}" -f ($targets -join ', '))
        return $true
    }
    Write-KaanUiLog -Level "ERROR" -Component "Sysmon" -Message ("Sysmon tam kaldirilamadi: {0}" -f ($remaining -join ', '))
    return $false
}
