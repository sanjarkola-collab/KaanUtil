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
            $svcObj = Get-Service -Name $svcName -ErrorAction SilentlyContinue
            if ($null -ne $svcObj -and $svcObj.Status -ne 'Stopped') {
                Stop-Service -Name $svcName -Force -ErrorAction SilentlyContinue
                try {
                    $svcObj.WaitForStatus([System.ServiceProcess.ServiceControllerStatus]::Stopped, [TimeSpan]::FromSeconds(8))
                } catch {
                    Write-Verbose "$svcName stop wait: $($_.Exception.Message)"
                }
            }
        } catch {
            Write-Verbose "$svcName durdurulamadi: $($_.Exception.Message)"
        }
        $scSonuc = Invoke-KaanNativeTool -FilePath $scExe `
                                         -Arguments @('delete', $svcName) `
                                         -Component "ZapretDPI" `
                                         -What "Zapret servisini kaldirma ($svcName)"
        if (-not ($scSonuc.Success -or $scSonuc.ExitCode -in @(1060, 1072))) {
            $allOk = $false
            Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message ("$svcName silinirken sc.exe kodu: {0}" -f $scSonuc.ExitCode)
        }
    }

    Get-Process -Name "winws" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    if (Get-Command -Name 'Wait-KaanWinDivertStopped' -ErrorAction SilentlyContinue) {
        Wait-KaanWinDivertStopped -TimeoutSeconds 8 -DeleteDriverService | Out-Null
    }

    if (-not $KeepBinaries -and (Test-Path -LiteralPath $installDir)) {
        try {
            Remove-Item -LiteralPath $installDir -Recurse -Force -ErrorAction Stop
            Write-KaanUiLog -Level "INFO" -Component "ZapretDPI" -Message "Zapret dosyalari temizlendi."
        } catch {
            $allOk = $false
            Write-KaanUiLog -Level "WARN" -Component "ZapretDPI" -Message "Dizin temizlenemedi ($installDir): $($_.Exception.Message)"
        }
    }

    if ($allOk) {
        Write-KaanUiLog -Level "SUCCESS" -Component "ZapretDPI" -Message "Zapret servisleri kaldirildi."
    }
    return $allOk
}
