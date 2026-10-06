function Remove-KaanGoodbyeDpi {
    <#
    .SYNOPSIS
        GoodbyeDPI servisini ve WinDivert surucusunu TAMAMEN kaldirir.
    .DESCRIPTION
        Bulgu K-09 duzeltmesi. Onceki surum WinDivert'i yalnizca DURDURUYOR,
        SILMIYORDU; bu yuzden .sys dosyasi kilitli kaliyor ve bir sonraki
        kurulum "WinDivert bulunamadi" hatasi veriyordu. Ayrica resmi paketten
        kalan stok "GoodbyeDPI" servisi hic dikkate alinmiyordu; iki servis ayni
        anda ayni surucuye tutunmaya calisiyordu.

        Resmi service_remove.cmd ile birebir ayni alti adim uygulanir.
    #>
    [CmdletBinding()]
    param(
        [switch]$KeepBinaries,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $svcCfg      = if ($null -ne $sync -and $sync.configs -and $sync.configs.goodbyedpi) { $sync.configs.goodbyedpi.Service } else { $null }
    $serviceName = if ($svcCfg -and $svcCfg.name) { [string]$svcCfg.name } else { "GoodbyeDPI_KaanSuite" }
    $installDir  = if ($svcCfg -and $svcCfg.installDir) { [string]$svcCfg.installDir } else { "$env:ProgramData\KaanToolbox\GoodbyeDPI" }

    # Kendi servisimiz + resmi paketin stok servisi + iki WinDivert surumu
    $targets = @($serviceName, 'GoodbyeDPI', 'WinDivert', 'WinDivert14')

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message ("[DryRun] Durdurulup silinecek servisler: {0}" -f ($targets -join ', '))
        return $true
    }

    $scExe = Join-Path $env:SystemRoot "System32\sc.exe"
    $anyRemoved = $false
    # A service that is still registered is a failed removal; it was only logged and the call
    # still reported success, so 'DPI Servisini Durdur ve Kaldir' could not tell the user
    $anyFailed = $false

    foreach ($name in $targets) {
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($null -eq $svc) { continue }

        try {
            if ($svc.Status -ne 'Stopped') {
                Stop-Service -Name $name -Force -ErrorAction SilentlyContinue
                $svc.WaitForStatus('Stopped', [TimeSpan]::FromSeconds(10))
            }
        } catch {
            Write-KaanUiLog -Level "DEBUG" -Component "GoodbyeDPI" -Message "'$name' durdurulamadi: $($_.Exception.Message)"
        }

        # PowerShell 7'de Remove-Service var; 5.1'de yok -> sc.exe delete'e dus.
        $deleted = $false
        if (Get-Command Remove-Service -ErrorAction SilentlyContinue) {
            try {
                Remove-Service -Name $name -ErrorAction Stop
                $deleted = $true
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "GoodbyeDPI" -Message "Remove-Service basarisiz ($name): $($_.Exception.Message)"
            }
        }
        if (-not $deleted) {
            $res = Invoke-KaanElevatedProcess -FilePath $scExe -ArgumentList "delete `"$name`"" -TimeoutSeconds 15
            $deleted = ($res -and $res.ExitCode -eq 0)
        }

        if ($deleted) {
            $anyRemoved = $true
            Write-KaanUiLog -Level "SUCCESS" -Component "GoodbyeDPI" -Message "Servis silindi: $name"
        } else {
            $anyFailed = $true
            Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "Servis silinemedi: $name (yeniden baslatma gerekebilir)"
        }
    }

    if (-not $KeepBinaries -and (Test-Path -LiteralPath $installDir)) {
        try {
            Remove-Item -LiteralPath $installDir -Recurse -Force -ErrorAction Stop
            Write-KaanUiLog -Level "SUCCESS" -Component "GoodbyeDPI" -Message "Kurulum dizini temizlendi: $installDir"
        } catch {
            Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "Kurulum dizini silinemedi (dosya kilitli olabilir): $($_.Exception.Message)"
        }
    }

    if (-not $anyRemoved -and -not $anyFailed) {
        Write-KaanUiLog -Level "INFO" -Component "GoodbyeDPI" -Message "Kaldirilacak GoodbyeDPI/WinDivert servisi bulunamadi."
    }
    return (-not $anyFailed)
}
