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

        Birebir geri alma: Set-KaanTimerResolutionBcd'nin yazdigi
        TimerBcdState_*.json varsa YALNIZ oradaki ogeler, kaydedilen onceki
        durumlarina dondurulur (onceden var olan useplatformclock geri yazilir,
        uygulamanin dokunmadigi degerlere dokunulmaz) ve kayit '.restored'
        olarak emekliye ayrilir. Kayit yoksa (eski surumle uygulanmis) yukaridaki
        varsayilanlara donus uygulanir; kayit zaten geri yuklenmisse hicbir sey
        yapilmaz.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Timer Resolution ve BCD ayarlari geri aliniyor..."

    $overallSuccess = $true
    $bcdExe = Join-Path $env:SystemRoot "System32\bcdedit.exe"
    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($sync -and $sync.winutildir) {
        Join-Path $sync.winutildir "backups"
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData "winutil\backups"
    } else {
        "$env:ProgramData\KaanToolbox\backups"
    }

    # ---------- Birebir geri alma (TimerBcdState_*.json) ----------
    $stateFile = Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'TimerBcdState_*.json'
    if (-not $stateFile -and (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue)) {
        $legacyDir = Get-KaanLegacyBackupRoot
        if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and $legacyDir -ne $backupDir) {
            $stateFile = Get-KaanOriginalBackupFile -BackupDirectory $legacyDir -Filter 'TimerBcdState_*.json'
        }
    }
    if ($stateFile) {
        if ((Get-Command -Name 'Test-KaanStateFileUsable' -ErrorAction SilentlyContinue) -and -not (Test-KaanStateFileUsable -Path $stateFile.FullName -Component 'Kernel')) {
            Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "Timer/BCD geri alma kaydinin sahibi guvenilir degil; yuklenmedi: $($stateFile.FullName)"
            return $false
        }
        $items = New-Object System.Collections.Generic.List[object]
        try {
            # foreach ile acilir: 5.1'de ConvertFrom-Json diziyi TEK nesne olarak yayar.
            foreach ($item in (Get-Content -LiteralPath $stateFile.FullName -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction Stop)) {
                if ($null -ne $item) { $items.Add($item) }
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "Timer/BCD geri alma kaydi okunamadi ($($stateFile.FullName)): $($_.Exception.Message)"
            return $false
        }
        Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Kayitli onceki durum geri yukleniyor: $($stateFile.FullName)"

        foreach ($item in @($items | Where-Object { $_.Kind -eq "Registry" })) {
            $value = if ($item.Present) { $item.Value } else { "<RemoveEntry>" }
            if (-not (Set-KaanRegistry -Path ([string]$item.Path) -Name ([string]$item.Name) -Type "DWord" -Value $value -DryRun:$isDryRun)) {
                $overallSuccess = $false
            }
        }

        $bcdItems = @($items | Where-Object { $_.Kind -eq "Bcd" })
        if ($bcdItems.Count -gt 0) {
            if (-not (Test-Path -LiteralPath $bcdExe -PathType Leaf)) {
                Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "bcdedit.exe bulunamadi: $bcdExe"
                return $false
            }
            $enumText = ""
            if (-not $isDryRun) {
                $enum = Get-KaanBcdEnumText -BcdExe $bcdExe
                if (-not $enum.Success) {
                    Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "BCD okunamadi (cikis kodu $($enum.ExitCode)); yonetici yetkisi gerekiyor olabilir."
                    return $false
                }
                $enumText = $enum.Text
            }
            foreach ($item in $bcdItems) {
                $name = [string]$item.Name
                if ($item.Present) {
                    $previous = ([string]$item.Value).ToLowerInvariant()
                    $res = Invoke-KaanNativeTool -FilePath $bcdExe -Arguments @('/set', $name, $previous) `
                                                 -Component "BCD" -What "bcdedit /set $name $previous (onceki deger)" -DryRun:$isDryRun
                    if (-not $res.Success) { $overallSuccess = $false }
                } elseif ($isDryRun -or (Get-KaanBcdElementValue -EnumText $enumText -Name $name).Present) {
                    $res = Invoke-KaanNativeTool -FilePath $bcdExe -Arguments @('/deletevalue', $name) `
                                                 -Component "BCD" -What "bcdedit /deletevalue $name (onceden tanimsizdi)" -DryRun:$isDryRun
                    if (-not $res.Success) { $overallSuccess = $false }
                } else {
                    Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "'$name' zaten tanimli degil - dokunulmadi."
                }
            }
        }

        if ($overallSuccess) {
            if (-not $isDryRun) { Set-KaanBackupFileRestored -Path $stateFile.FullName -Component "Kernel" | Out-Null }
            Write-KaanUiLog -Level "SUCCESS" -Component "Kernel" -Message "Timer/BCD ayarlari onceki durumuna donduruldu. Yeniden baslatma gerekir."
        } else {
            Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "Geri alma adimlarinin bir kismi BASARISIZ oldu; kayit korunuyor, tekrar denenebilir."
        }
        return $overallSuccess
    }

    $restoredState = @(Get-ChildItem -LiteralPath $backupDir -Filter 'TimerBcdState_*.json.restored' -File -ErrorAction SilentlyContinue)
    if ($restoredState.Count -gt 0) {
        Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Timer/BCD ayarlari zaten onceki durumuna dondurulmus; degisiklik yapilmadi."
        return $true
    }
    Write-KaanUiLog -Level "WARN" -Component "Kernel" -Message "Birebir geri alma kaydi yok (eski surumle uygulanmis olabilir); Windows varsayilanlarina donduruluyor."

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
        $prevEap = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $global:LASTEXITCODE = 0
            $currentBcd = & $bcdExe /enum "{current}" 2>&1 | Out-String
            $bcdRc = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEap
        }
        if ($bcdRc -ne 0) {
            Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "BCD okunamadi (cikis kodu $bcdRc); yonetici yetkisi gerekiyor olabilir."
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

function Test-KaanTimerBcdRecord {
    <#
    .SYNOPSIS
        Says whether KaanUtil holds an unrestored TimerBcdState record (Set-KaanTimerResolutionBcd).
    .DESCRIPTION
        Without a record Restore-KaanTimerResolutionBcd resets the values to Windows defaults. A
        batch undo uses this to leave BCD settings alone that KaanUtil never recorded, so values
        the user set by hand are not erased.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    $backupDir = if (Get-Command -Name 'Get-KaanUnifiedBackupRoot' -ErrorAction SilentlyContinue) {
        Get-KaanUnifiedBackupRoot
    } elseif ($sync -and $sync.winutildir) {
        Join-Path $sync.winutildir "backups"
    } elseif (-not [string]::IsNullOrWhiteSpace($env:LocalAppData)) {
        Join-Path $env:LocalAppData "winutil\backups"
    } else {
        "$env:ProgramData\KaanToolbox\backups"
    }
    $found = [bool](Get-KaanOriginalBackupFile -BackupDirectory $backupDir -Filter 'TimerBcdState_*.json')
    if (-not $found -and (Get-Command -Name 'Get-KaanLegacyBackupRoot' -ErrorAction SilentlyContinue)) {
        $legacyDir = Get-KaanLegacyBackupRoot
        if (-not [string]::IsNullOrWhiteSpace($legacyDir) -and $legacyDir -ne $backupDir) {
            $found = [bool](Get-KaanOriginalBackupFile -BackupDirectory $legacyDir -Filter 'TimerBcdState_*.json')
        }
    }
    return $found
}
