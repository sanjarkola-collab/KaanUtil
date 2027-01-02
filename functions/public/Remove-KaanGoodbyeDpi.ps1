function Wait-KaanWinDivertStopped {
    <#
    .SYNOPSIS
        Stops orphan goodbyedpi processes, waits for WinDivert/WinDivert14 to exit StopPending,
        and deletes the WinDivert kernel driver services cleanly.
    #>
    [CmdletBinding()]
    param(
        [int]$TimeoutSeconds = 8,
        [switch]$DeleteDriverService
    )

    try {
        Get-Process -Name 'goodbyedpi', 'winws' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "GoodbyeDPI" -Message "DPI sureci sonlandirilamadi: $($_.Exception.Message)"
    }

    $scExe = Join-Path $env:SystemRoot "System32\sc.exe"
    $deadline = [DateTime]::UtcNow.AddSeconds([math]::Max($TimeoutSeconds, 1))
    $allClean = $true

    foreach ($drvName in @('WinDivert', 'WinDivert14')) {
        $svc = Get-Service -Name $drvName -ErrorAction SilentlyContinue
        if ($null -eq $svc) { continue }

        if ($svc.Status -ne 'Stopped') {
            try {
                Stop-Service -Name $drvName -Force -ErrorAction SilentlyContinue
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "GoodbyeDPI" -Message "'$drvName' durdurma istegi hatasi: $($_.Exception.Message)"
            }
            while ([DateTime]::UtcNow -lt $deadline) {
                $svc = Get-Service -Name $drvName -ErrorAction SilentlyContinue
                if ($null -eq $svc -or $svc.Status -eq 'Stopped') { break }
                Start-Sleep -Milliseconds 150
            }
            $svc = Get-Service -Name $drvName -ErrorAction SilentlyContinue
            if ($null -ne $svc -and $svc.Status -ne 'Stopped') {
                $allClean = $false
                Write-KaanUiLog -Level "WARN" -Component "GoodbyeDPI" -Message "'$drvName' surucusu ${TimeoutSeconds}s icinde durmadi (durum: $($svc.Status))."
            }
        }

        if ($DeleteDriverService) {
            $deleted = $false
            if (Get-Command Invoke-KaanElevatedProcess -ErrorAction SilentlyContinue) {
                $res = Invoke-KaanElevatedProcess -FilePath $scExe -ArgumentList "delete `"$drvName`"" -TimeoutSeconds 15
                $exitCode = if ($res) { [int]$res.ExitCode } else { -1 }
            } else {
                & $scExe delete $drvName 2>&1 | Out-Null
                $exitCode = $LASTEXITCODE
            }

            if ($exitCode -eq 0 -or $exitCode -eq 1060) {
                $deleted = $true
            } elseif ($exitCode -eq 1072) {
                while ([DateTime]::UtcNow -lt $deadline) {
                    if ($null -eq (Get-Service -Name $drvName -ErrorAction SilentlyContinue)) {
                        $deleted = $true
                        break
                    }
                    Start-Sleep -Milliseconds 150
                }
            }

            if (-not $deleted) {
                $allClean = $false
            }
        }
    }

    return $allClean
}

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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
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

    try {
        Get-Process -Name 'goodbyedpi', 'winws' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    } catch {
        Write-KaanUiLog -Level "DEBUG" -Component "GoodbyeDPI" -Message "DPI sureci sonlandirilamadi: $($_.Exception.Message)"
    }

    foreach ($name in $targets) {
        $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
        if ($null -eq $svc) { continue }

        try {
            if ($svc.Status -ne 'Stopped') {
                Stop-Service -Name $name -Force -ErrorAction SilentlyContinue
                $deadline = [DateTime]::UtcNow.AddSeconds(8)
                while ([DateTime]::UtcNow -lt $deadline) {
                    $cur = Get-Service -Name $name -ErrorAction SilentlyContinue
                    if ($null -eq $cur -or $cur.Status -eq 'Stopped') { break }
                    Start-Sleep -Milliseconds 150
                }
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
            if (Get-Command -Name 'Invoke-KaanElevatedProcess' -ErrorAction SilentlyContinue) {
                $res = Invoke-KaanElevatedProcess -FilePath $scExe -ArgumentList "delete `"$name`"" -TimeoutSeconds 15
                $exitCode = if ($res) { [int]$res.ExitCode } else { -1 }
            } else {
                $global:LASTEXITCODE = 0
                & $scExe delete $name | Out-Null
                $exitCode = [int]$LASTEXITCODE
            }
            if ($exitCode -eq 0 -or $exitCode -eq 1060) {
                $deleted = $true
            } elseif ($exitCode -eq 1072) {
                $delDeadline = [DateTime]::UtcNow.AddSeconds(8)
                while ([DateTime]::UtcNow -lt $delDeadline) {
                    if ($null -eq (Get-Service -Name $name -ErrorAction SilentlyContinue)) {
                        $deleted = $true
                        break
                    }
                    Start-Sleep -Milliseconds 150
                }
            }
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
