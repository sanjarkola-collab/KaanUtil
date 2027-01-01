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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [string]$BackupPath,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Power" -Message "CPU guc plani geri yukleniyor..."

    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($sync -and $sync.winutildir) {
        Join-Path $sync.winutildir "backups"
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData "winutil\backups"
    } else {
        "$env:ProgramData\KaanToolbox\backups"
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
        @{ Name = 'CPINCREASETIME'; Guid = '2ddd5a84-5a71-437e-912a-db0b8c788732'; Value = 3 },
        @{ Name = 'CPDECREASETIME'; Guid = 'dfd10d17-d5eb-45dd-877a-9a34ddd15c82'; Value = 10 },
        @{ Name = 'HETEROPOLICY'; Guid = '7f2f5cfa-f10c-4823-b5e1-e93ae85f46b5'; Value = 0 },
        @{ Name = 'HeteroThreadSchedulingPolicy'; Guid = '93b8b6dc-0698-4d1c-9ee4-0644e900c85d'; Value = 0 },
        @{ Name = 'HeteroShortThreadSchedulingPolicy'; Guid = 'bae08b81-2d5e-4688-ad6a-13243356654b'; Value = 0 }
    )

    # ---------- 1. Yedekten geri yukleme (tercih edilen yol) ----------
    $targetPow = $BackupPath
    # Kullanici -BackupPath ile kendi dosyasini verdiyse onu emekliye AYIRMAYIZ.
    $autoSelected = $false
    if ([string]::IsNullOrWhiteSpace($targetPow)) {
        $useTrusted = ($null -ne (Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue)) -and ($null -ne (Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue))
        $originalPow = if ($useTrusted) {
            Get-KaanTrustedBackupFile -Filter 'PowerScheme_*.pow' -Component 'Power'
        } elseif (Test-Path -LiteralPath $backupDir) {
            Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'PowerScheme_*.pow'
        } else { $null }
        if (-not $originalPow -and -not $useTrusted -and (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue)) {
            $legacyDir = Get-KaanLegacyBackupRoot
            if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and $legacyDir -ne $backupDir -and (Test-Path -LiteralPath $legacyDir)) {
                $originalPow = Get-KaanOriginalBackupFile -BackupDirectory $legacyDir -Filter 'PowerScheme_*.pow'
            }
        }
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
                    $useAttrRestore = ($null -ne (Get-Command -Name 'Restore-KaanPolicyBundle' -ErrorAction SilentlyContinue)) -and
                                      ($null -ne (Get-Command -Name 'Get-KaanTrustedBackupFile' -ErrorAction SilentlyContinue)) -and
                                      ($null -ne (Get-Command -Name 'Test-KaanTrustedStateFile' -ErrorAction SilentlyContinue))
                    if ($useAttrRestore -and $null -ne (Get-KaanTrustedBackupFile -Filter 'Policy_CpuParkingAttributes_*.json' -Component 'Power')) {
                        $attrDefaults = @($defaults | ForEach-Object { @{ Path = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$SUB_PROCESSOR\$($_.Guid)"; Name = 'Attributes'; Type = 'DWord'; Value = 1 } })
                        $null = Restore-KaanPolicyBundle -BundleName 'CpuParkingAttributes' -Values $attrDefaults -Defaults $attrDefaults -Component 'Power' -DryRun:$isDryRun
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

    # ---------- 2. Varsayilana donus (tum performans siniflari ve zamanlama) ----------
    $regBase = "HKLM:\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\$SUB_PROCESSOR"
    $failed = 0
    foreach ($setting in $defaults) {
        $path = Join-Path $regBase $setting.Guid
        if (-not (Test-Path -LiteralPath $path) -and -not $isDryRun) { continue }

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
