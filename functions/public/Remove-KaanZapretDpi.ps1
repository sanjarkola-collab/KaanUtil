function Remove-KaanZapretDpi {
    <#
    .SYNOPSIS
        Zapret Windows hizmetlerini (ZapretDPI_KaanSuite ve eski ZapretDPI) durdurur ve siler.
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
    $zapCfg = if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.zapret) { $sync.configs.zapret.Service } else { $null }
    $primarySvc = if ($zapCfg -and $zapCfg.name) { [string]$zapCfg.name } else { "ZapretDPI_KaanSuite" }
    $installDir = if ($zapCfg -and $zapCfg.installDir) { [string]$zapCfg.installDir } else { "$env:ProgramData\KaanToolbox\Zapret" }
    $serviceNames = @($primarySvc, "ZapretDPI") | Select-Object -Unique

    Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret DPI servisi durduruluyor ve kaldiriliyor (DryRun=$isDryRun)..."

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "[DryRun] $($serviceNames -join ', ') servisleri durdurulup silinecek."
        return $true
    }

    $scExe = Join-Path $env:SystemRoot "System32\sc.exe"
    $allOk = $true
    foreach ($svcName in $serviceNames) {
        try {
            Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
        } catch {
            Write-Verbose "$svcName durdurulamadi: $($_.Exception.Message)"
        }
        $scSonuc = Invoke-KaanNativeTool -FilePath $scExe `
                                         -Arguments @('delete', $svcName) `
                                         -Component "ZapretDPI" `
                                         -What "Zapret servisini kaldirma ($svcName)"
        if (-not ($scSonuc.Success -or $scSonuc.ExitCode -eq 1060)) {
            $allOk = $false
            Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message ("$svcName silinirken sc.exe kodu: {0}" -f $scSonuc.ExitCode)
        }
    }

    Get-Process -Name "winws" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

    if (-not $KeepBinaries -and (Test-Path -LiteralPath $installDir)) {
        try {
            Remove-Item -LiteralPath $installDir -Recurse -Force -ErrorAction SilentlyContinue
            Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret dosyalari temizlendi."
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "ZapretDPI" -Message "Dizin temizleme: $($_.Exception.Message)"
        }
    }

    if ($allOk) {
        Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message "Zapret servisleri kaldirildi."
    }
    return $allOk
}
