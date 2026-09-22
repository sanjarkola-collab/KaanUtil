function Invoke-KaanRestorePoint {
    <#
    .SYNOPSIS
        Creates a Windows System Restore Point with automated 24-hour throttling override.
    .PARAMETER Description
        Description tag for the restore point.
    .PARAMETER DryRun
        If specified, simulates the action.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([PSCustomObject])]
    param(
        [string]$Description = "KaanUtil_RestorePoint",
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "RestorePoint" -Message "Sistem Geri Yukleme Noktasi baslatiliyor: $Description"

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "RestorePoint" -Message "[DryRun] Sistem Geri Yukleme Noktasi olusturulacak: $Description"
        return New-KaanResult -Success $true -Changed $false -Message "[DryRun] Geri yukleme noktasi simule edildi: $Description"
    }

    try {
        $systemDrive = if ([string]::IsNullOrWhiteSpace($env:SystemDrive)) { "C:" } else { $env:SystemDrive }
        
        # Ensure System Protection is enabled on SystemDrive
        try {
            Enable-ComputerRestore -Drive "$systemDrive\" -ErrorAction SilentlyContinue
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "RestorePoint" -Message "Enable-ComputerRestore uyarisi: $($_.Exception.Message)"
        }

        # 24 saatlik kisitlamayi GECICI olarak kaldir.
        #
        # ONCEKI SURUMDE IKI SIZINTI VARDI, IKISI DE KODDAN OKUNARAK DOGRULANDI:
        #
        #  R-01  Deger ONCEDEN YOKSA kalici olarak 0'da birakiliyordu.
        #        $oldFreq = $null (deger yok) -> 0 yazilir -> geri alma kosulu
        #        'if ($null -ne $oldFreq)' FALSE -> deger 0 olarak KALIR.
        #        Varsayilan Windows kurulumunda bu deger YOKTUR, yani bu NADIR
        #        degil TIPIK yoldur: KaanUtil bir kez geri yukleme noktasi
        #        olusturunca sistemin 24 saatlik kisitlamasi KALICI olarak
        #        kapaniyordu (her tetikte yeni nokta -> sessiz disk tuketimi).
        #
        #  R-02  Checkpoint-Computer -ErrorAction Stop firlattiginda geri alma
        #        satirina HIC ULASILMIYORDU (catch blogu da geri almiyordu).
        #        Yani hata durumunda kisitlama yine acik kaliyordu.
        #
        # Cozum: 'finally' ile garanti geri alma + deger onceden YOKSA SILME.
        $srRegPath = "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore"
        $freqExisted = $false
        $oldFreq = $null
        $freqOverridden = $false
        try {
            if (Test-Path $srRegPath) {
                $prop = Get-ItemProperty -Path $srRegPath -Name "SystemRestorePointCreationFrequency" -ErrorAction SilentlyContinue
                if ($null -ne $prop -and $null -ne $prop.SystemRestorePointCreationFrequency) {
                    $freqExisted = $true
                    $oldFreq = $prop.SystemRestorePointCreationFrequency
                }
                Set-ItemProperty -Path $srRegPath -Name "SystemRestorePointCreationFrequency" -Value 0 -Type DWord -Force -ErrorAction Stop
                $freqOverridden = $true
            }
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "RestorePoint" -Message "Geri yukleme siklik kaydi yapilandirilamadi: $($_.Exception.Message)"
        }

        try {
            Checkpoint-Computer -Description $Description -RestorePointType "MODIFY_SETTINGS" -ErrorAction Stop
        }
        finally {
            # Checkpoint basarili da olsa HATA da verse sistem ayari eski haline
            # DONER. Bu blok 'return'/'throw' yollarinin hepsinde calisir.
            if ($freqOverridden) {
                if ($freqExisted) {
                    Set-ItemProperty -Path $srRegPath -Name "SystemRestorePointCreationFrequency" -Value ([int]$oldFreq) -Type DWord -Force -ErrorAction SilentlyContinue
                } else {
                    # Deger BIZDEN ONCE YOKTU: geri koymak degil, SILMEK dogrudur.
                    Remove-ItemProperty -Path $srRegPath -Name "SystemRestorePointCreationFrequency" -Force -ErrorAction SilentlyContinue
                }
            }
        }

        Write-KaanUiLog -Level "SUCCESS" -Component "RestorePoint" -Message "Sistem Geri Yukleme Noktasi basariyla olusturuldu: $Description"
        return New-KaanResult -Success $true -Changed $true -Message "Geri yukleme noktasi olusturuldu: $Description"
    } catch {
        $errMsg = "Geri yukleme noktasi olusturulamadi: $($_.Exception.Message)"
        Write-KaanUiLog -Level "WARN" -Component "RestorePoint" -Message $errMsg
        return New-KaanResult -Success $false -Changed $false -Message $errMsg
    }
}
