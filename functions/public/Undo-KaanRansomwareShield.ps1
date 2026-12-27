function Undo-KaanRansomwareShield {
    <#
    .SYNOPSIS
        Ransomware kalkan tercihlerini kalkan uygulanmadan onceki degerlerine dondurur.
    .DESCRIPTION
        Invoke-KaanRansomwareShield'in kaydettigi ozgun degerleri geri yazar ve
        CFA izin listesine yalnizca KaanUtil'in ekledigi yollari kaldirir.
        Kalkandan once zaten acik olan Denetimli Klasor Erisimi veya Ag Korumasi
        acik kalir.

        Kayit yoksa (kalkan bu surumden once uygulandiysa ya da hic
        uygulanmadiysa) hicbir Defender ayarina dokunulmaz ve $false doner:
        ozgun durumu bilinmeyen bir guvenlik ozelligini kapatmak koruma kaybidir.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak islemleri simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "Ransomware koruma ayarlari onceki durumuna donduruluyor..."

    $state = Read-KaanRansomwareShieldState
    if ($null -eq $state) {
        Write-KaanUiLog -Level "WARN" -Component "RansomShield" -Message "Fidye kalkani icin onceki durum kaydi yok; Defender ayarlarina dokunulmadi. Kalkan eski bir surumle uygulandiysa ayarlari Windows Guvenligi > Virus ve tehdit korumasi ekranindan kapatin."
        return $false
    }

    $failed = 0
    foreach ($name in (Get-KaanRansomwareShieldTarget).Keys) {
        $original = $state.Original.$name
        if ($null -eq $original) { continue }
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "[DryRun] $name onceki degerine ($original) dondurulecek."
            continue
        }
        $parameters = @{ $name = [int]$original; ErrorAction = 'Stop' }
        try {
            Set-MpPreference @parameters
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "$name geri alinamadi: $($_.Exception.Message)"
        }
    }

    foreach ($application in @($state.AddedApplications)) {
        if (-not $application) { continue }
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "RansomShield" -Message "[DryRun] CFA izin listesinden kaldirilacak: $application"
            continue
        }
        try {
            Remove-MpPreference -ControlledFolderAccessAllowedApplications $application -ErrorAction Stop
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "CFA izin listesinden kaldirilamadi ($application): $($_.Exception.Message)"
        }
    }

    if ($isDryRun) { return $true }

    if ($failed -gt 0) {
        # Kayit silinmez: kullanici geri almayi yeniden deneyebilir.
        Write-KaanUiLog -Level "ERROR" -Component "RansomShield" -Message "Fidye kalkani EKSIK geri alindi: $failed islem basarisiz. Geri alma kaydi korundu."
        return $false
    }

    Remove-Item -LiteralPath (Get-KaanRansomwareShieldStatePath) -Force -ErrorAction SilentlyContinue
    Write-KaanUiLog -Level "SUCCESS" -Component "RansomShield" -Message "Ransomware ayarlari kalkan oncesi degerlerine donduruldu."
    return $true
}
