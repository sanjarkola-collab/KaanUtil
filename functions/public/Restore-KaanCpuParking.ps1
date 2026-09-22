function Restore-KaanCpuParking {
    <#
    .SYNOPSIS
        CPU park etme ve EPP ayarlarini yedekten veya Windows varsayilanlarina geri yukler.
    .DESCRIPTION
        Bu surumde duzeltilenler:

        K-07  powercfg cikis kodlari okunmuyordu; geri yukleme basarisiz olsa da
              "basariyla aktif edildi" yaziliyordu. Artik her adim dogrulanir.

        K-08  Varsayilana donus de "CPMINCORES" / "PERFEPP" takma adlariyla
              yapiliyordu ve ikinci performans sinifi (E-core / CCD1) HIC geri
              alinmiyordu. Artik dort GUID'in tamami ham GUID ile sifirlanir.

        Ayrica: 'powercfg -import' tek basina plani ETKINLESTIRMEZ; ardindan
        '-setactive <GUID>' cagrilmalidir. Bu, cpu-parking-disabler deposunun
        README'sinde de acikca uyarilan bir tuzak.
    #>
    [CmdletBinding()]
    param(
        [string]$BackupPath,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Power" -Message "CPU guc plani geri yukleniyor..."

    $backupDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "backups" } else { "$env:ProgramData\KaanToolbox\backups" }

    # Restore the documented Win11 24H2 registry policies written by
    # Disable-KaanCpuParking before touching the power plan. These .reg files are
    # created by Invoke-SetDWordWithBackup using the first-backup-wins contract.
    $registryRestoreFailures = 0
    foreach ($valueName in @('NetworkThrottlingIndex', 'SystemResponsiveness', 'Win32PrioritySeparation')) {
        $restoreOk = Restore-KaanRegistryDwordBackup -Name $valueName -BackupDirectory $backupDir -DryRun:$isDryRun -Component "Power"
        if (-not $restoreOk) { $registryRestoreFailures++ }
    }
    if ($registryRestoreFailures -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "24H2 registry politikasi geri alma adimlarindan $registryRestoreFailures tanesi basarisiz oldu."
        return $false
    }

    $powercfg = Join-Path $env:SystemRoot "System32\powercfg.exe"
    if (-not (Test-Path -LiteralPath $powercfg -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "powercfg.exe bulunamadi: $powercfg"
        return $false
    }

    $SUB_PROCESSOR = '54533251-82be-4824-96c1-47b60b740d00'
    $defaults = @(
        @{ Name = 'CPMINCORES  (sinif 0)'; Guid = '0cc5b647-c1df-4637-891a-dec35c318583'; Value = 5  },
        @{ Name = 'CPMINCORES1 (sinif 1)'; Guid = '0cc5b647-c1df-4637-891a-dec35c318584'; Value = 5  },
        # CPMAXCORES Windows varsayilani 100'dur (yedekten -import basarisiz olursa
        # kullanilan geri dusus degeri).
        @{ Name = 'CPMAXCORES  (sinif 0)'; Guid = 'ea062031-0e34-4ff1-9b6d-eb1059334028'; Value = 100 },
        @{ Name = 'CPMAXCORES1 (sinif 1)'; Guid = 'ea062031-0e34-4ff1-9b6d-eb1059334029'; Value = 100 },
        @{ Name = 'PERFEPP     (sinif 0)'; Guid = '36687f9e-e3a5-4dbf-b1dc-15eb381c6863'; Value = 50 },
        @{ Name = 'PERFEPP1    (sinif 1)'; Guid = '36687f9e-e3a5-4dbf-b1dc-15eb381c6864'; Value = 50 },
        @{ Name = 'HeteroThreadSchedulingPolicy'; Guid = '93b8b6dc-0698-4d1c-9ee4-0644e900c85d'; Value = 0 },
        @{ Name = 'HeteroShortThreadSchedulingPolicy'; Guid = 'ba574449-1689-4351-bc4d-70dd161640ed'; Value = 0 }
    )

    # ---------- 1. Yedekten geri yukleme (tercih edilen yol) ----------
    $targetPow = $BackupPath
    # Kullanici -BackupPath ile kendi dosyasini verdiyse onu emekliye AYIRMAYIZ.
    $autoSelected = $false
    if ([string]::IsNullOrWhiteSpace($targetPow) -and (Test-Path -LiteralPath $backupDir)) {
        # EN ESKI .pow secilir - EN YENI DEGIL. Disable-KaanCpuParking her kosuda
        # yeni bir disa aktarim aliyordu; ikinci kosumda alinan yedek ARTIK
        # PARKLANMA KAPALI plandir. Onu geri yuklemek guc planini eski haline
        # DONDURMEZ (olculdu). Gercek orijinal ILK yedektedir.
        $originalPow = Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'PowerScheme_*.pow'
        if ($originalPow) { $targetPow = $originalPow.FullName; $autoSelected = $true }
    }

    if ($targetPow -and (Test-Path -LiteralPath $targetPow -PathType Leaf)) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Power" -Message "[DryRun] Guc plani yedegi geri yuklenecek ve etkinlestirilecek: $targetPow"
            return $true
        }

        $importRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('-import', $targetPow) `
                                           -Component "Power" -What "powercfg -import (yedekten geri yukleme)"
        if ($importRes.Success) {
            $schemeGuid = [regex]::Match([string]$importRes.Output, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}').Value
            if ($schemeGuid) {
                # -import TEK BASINA plani etkinlestirmez.
                $activateRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('-setactive', $schemeGuid) `
                                                     -Component "Power" -What "powercfg -setactive $schemeGuid"
                if ($activateRes.Success) {
                    Write-KaanUiLog -Level "SUCCESS" -Component "Power" -Message "Yedeklenen guc plani geri yuklendi ve etkinlestirildi: $schemeGuid"

                    # Sistem ARTIK orijinal planda. Yedek oldugu gibi kalirsa
                    # Disable-KaanCpuParking "zaten yedek var" deyip taze
                    # orijinali kacirir. Emekliye ayir. (isDryRun burada zaten
                    # yukarida ele alindi; bu dala DryRun'da girilmez.)
                    if ($autoSelected) {
                        Set-KaanBackupFileRestored -Path $targetPow -Component "Power" | Out-Null
                    }
                    return $true
                }
            } else {
                Write-KaanUiLog -Level "WARN" -Component "Power" -Message "Ice aktarilan planin GUID'i ciktidan okunamadi; varsayilan degerlere donulecek."
            }
        }
        Write-KaanUiLog -Level "WARN" -Component "Power" -Message "Yedekten geri yukleme basarisiz; Windows varsayilan degerlerine donulecek."
    } else {
        Write-KaanUiLog -Level "INFO" -Component "Power" -Message "Kullanilabilir .pow yedegi yok; Windows varsayilan degerlerine donulecek."
    }

    # ---------- 2. Varsayilana donus (dort GUID'in tamami) ----------
    $failed = 0
    foreach ($setting in $defaults) {
        $acRes = Invoke-KaanNativeTool -FilePath $powercfg `
                     -Arguments @('/setacvalueindex', 'SCHEME_CURRENT', $SUB_PROCESSOR, $setting.Guid, [string]$setting.Value) `
                     -Component "Power" -What ("AC varsayilan: {0} -> {1}" -f $setting.Name, $setting.Value) -DryRun:$isDryRun
        if (-not $acRes.Success) { $failed++ }

        $dcRes = Invoke-KaanNativeTool -FilePath $powercfg `
                     -Arguments @('/setdcvalueindex', 'SCHEME_CURRENT', $SUB_PROCESSOR, $setting.Guid, [string]$setting.Value) `
                     -Component "Power" -What ("DC varsayilan: {0} -> {1}" -f $setting.Name, $setting.Value) -DryRun:$isDryRun
        if (-not $dcRes.Success) { $failed++ }
    }

    $activateRes = Invoke-KaanNativeTool -FilePath $powercfg -Arguments @('-setactive', 'SCHEME_CURRENT') `
                                         -Component "Power" -What "powercfg -setactive SCHEME_CURRENT" -DryRun:$isDryRun
    if (-not $activateRes.Success) { $failed++ }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Power" -Message "Varsayilana donus adimlarindan $failed tanesi BASARISIZ oldu."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Power" -Message "CPU guc ayarlari Windows varsayilanlarina donduruldu (dort performans sinifi da dahil)."
    return $true
}
