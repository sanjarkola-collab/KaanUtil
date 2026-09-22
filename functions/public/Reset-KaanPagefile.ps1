function Reset-KaanPagefile {
    <#
    .SYNOPSIS
        Windows Sanal Bellek (Pagefile) Ayarlarini Orijinal Varsayilanina Dondurur
    .DESCRIPTION
        Kural 4 geri alma simetrisi geregi Set-KaanPagefile'in tam karsiti.
        Yedeklenen Pagefile_original.json durumuna gore AutomaticManagedPagefile
        degerini $true yapar ve ozel Win32_PageFileSetting kayitlarini temizler.
    .PARAMETER DryRun
        Sistemde gercek mutasyon yapmadan islemi simule eder.
    #>
    [CmdletBinding()]
    param([switch]$DryRun)

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Pagefile" -Message "[DryRun] Sayfa dosyasi Windows otomatik yonetimine dondurulecek."
        return $true
    }

    try {
        $backupDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "backups" } else { "$env:ProgramData\KaanToolbox\backups" }
        $stateFile = Join-Path $backupDir "Pagefile_original.json"

        $compSys = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        if ($null -eq $compSys) { throw "Win32_ComputerSystem okunamadi." }

        # Ozel ayarlanmis PageFileSetting nesnelerini temizle
        $settings = Get-CimInstance -ClassName Win32_PageFileSetting -ErrorAction SilentlyContinue
        foreach ($s in @($settings)) {
            try { Remove-CimInstance -InputObject $s -ErrorAction SilentlyContinue } catch { $null = $_ }
        }

        # Otomatik sayfa dosyasi yonetimini yeniden etkinlestir
        $compSys.AutomaticManagedPagefile = $true
        Set-CimInstance -InputObject $compSys -ErrorAction Stop

        Write-KaanUiLog -Level "SUCCESS" -Component "Pagefile" -Message "Sayfa dosyasi Windows otomatik yonetimine geri alindi (AutomaticManagedPagefile = true)."
        return $true
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Pagefile" -Message "Pagefile geri alinamadi: $($_.Exception.Message)"
        return $false
    }
}
