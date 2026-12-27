function Remove-KaanZapretDpi {
    <#
    .SYNOPSIS
        Zapret Windows Hizmetini durdurur ve kaydini siler.
    .PARAMETER KeepBinaries
        Servis silindikten sonra ikili dosyalari diskte tutar.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden islemi simule eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [switch]$KeepBinaries,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    $serviceName = "ZapretDPI"
    $installDir = "$env:ProgramData\KaanToolbox\Zapret"

    Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret DPI servisi durduruluyor ve kaldiriliyor (DryRun=$isDryRun)..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "[DryRun] $serviceName servisi durdurulup silinecek."
        return $true
    }

    try {
        Stop-Service -Name $serviceName -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Verbose "$serviceName durdurulamadi: $($_.Exception.Message)"
    }

    # Calisan yetim winws surecleri
    Get-Process -Name "winws" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

    $scExe = Join-Path $env:SystemRoot "System32\sc.exe"
    $scSonuc = Invoke-KaanNativeTool -FilePath $scExe `
                                     -Arguments @('delete', $serviceName) `
                                     -Component "ZapretDPI" `
                                     -What "Zapret servisini kaldirma ($serviceName)"

    if ($scSonuc.Success -or $scSonuc.ExitCode -eq 1060) {
        Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message "Zapret servisi basariyla kaldirildi."
    } else {
        Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message ("Zapret servisi silinirken sc.exe kodu: {0}" -f $scSonuc.ExitCode)
    }

    if (-not $KeepBinaries -and (Test-Path -LiteralPath $installDir)) {
        try {
            Remove-Item -LiteralPath $installDir -Recurse -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret dosyalari temizlendi."
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "ZapretDPI" -Message "Dizin temizleme: $($_.Exception.Message)"
        }
    }

    return $true
}