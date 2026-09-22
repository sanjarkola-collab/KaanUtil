function Restore-KaanTimerResolutionBcd {
    <#
    .SYNOPSIS
        Timer Resolution ve BCD ayarlarini Windows varsayilanlarina dondurur.
    .DESCRIPTION
        Bu surumde duzeltilenler:

        K-07  bcdedit cikis kodlari okunmuyordu; geri alma basarisiz olsa da
              "varsayilana donduruldu" yaziliyordu. Artik her adim dogrulanir.

        'disabledynamictick no' yerine DEGERI SILMEK dogrudur: Windows varsayilani
        "tanimsiz"dir, "no" degil. Deger birakmak BCD'de gereksiz bir girdi olur.
        Ayni sey useplatformclock icin de gecerli.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Timer Resolution ve BCD ayarlari geri aliniyor..."

    $overallSuccess = $true
    $bcdExe = Join-Path $env:SystemRoot "System32\bcdedit.exe"

    # ---------- 1. GlobalTimerResolutionRequests kaldir ----------
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "[DryRun] GlobalTimerResolutionRequests kaldirilacak."
    } else {
        try {
            $kernelPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel"
            $existing = Get-ItemProperty -Path $kernelPath -Name "GlobalTimerResolutionRequests" -ErrorAction SilentlyContinue
            if ($null -ne $existing) {
                Remove-ItemProperty -Path $kernelPath -Name "GlobalTimerResolutionRequests" -ErrorAction Stop
                Write-KaanUiLog -Level "SUCCESS" -Component "Kernel" -Message "GlobalTimerResolutionRequests kaldirildi."
            } else {
                Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "GlobalTimerResolutionRequests zaten tanimli degil."
            }
        } catch {
            $overallSuccess = $false
            Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "GlobalTimerResolutionRequests kaldirilamadi: $($_.Exception.Message)"
        }
    }

    # ---------- 2. BCD degerlerini SIL (varsayilan = tanimsiz) ----------
    if (-not (Test-Path -LiteralPath $bcdExe -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "bcdedit.exe bulunamadi: $bcdExe"
        return $false
    }

    $currentBcd = ""
    if (-not $isDryRun) {
        $global:LASTEXITCODE = 0
        $currentBcd = & $bcdExe /enum "{current}" 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) {
            Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "BCD okunamadi (cikis kodu $LASTEXITCODE); yonetici yetkisi gerekiyor olabilir."
            return $false
        }
    }

    foreach ($valueName in @('disabledynamictick', 'useplatformtick', 'useplatformclock')) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "[DryRun] bcdedit /deletevalue $valueName"
            continue
        }
        if ($currentBcd -match $valueName) {
            $res = Invoke-KaanNativeTool -FilePath $bcdExe -Arguments @('/deletevalue', $valueName) `
                                         -Component "BCD" -What "bcdedit /deletevalue $valueName"
            if (-not $res.Success) { $overallSuccess = $false }
        } else {
            Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "'$valueName' zaten tanimli degil - dokunulmadi."
        }
    }

    if ($overallSuccess) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Kernel" -Message "Timer/BCD ayarlari Windows varsayilanlarina donduruldu. Yeniden baslatma gerekir."
    } else {
        Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "Geri alma adimlarinin bir kismi BASARISIZ oldu."
    }
    return $overallSuccess
}
