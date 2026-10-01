function Set-KaanTimerResolutionBcd {
    <#
    .SYNOPSIS
        Timer Resolution ve BCD saat ayarlarini - donanim ve surum guvenligiyle - uygular.
    .DESCRIPTION
        Bu surumde duzeltilen bulgular:

        K-06  $isLaptop hesaplaniyor ama HIC OKUNMUYORDU. disabledynamictick
              dizustunde kosulsuz uygulaniyor, pil omrunu ve paket C-state
              gecislerini bozuyordu. Artik Test-KaanIsMobileChassis kapisi var
              ve zorlamak icin acik -ForceOnBattery gerekiyor.

        K-07  bcdedit cikis kodlari hic okunmuyor, ardindan kosulsuz SUCCESS
              basiliyordu. Artik her cagri Invoke-KaanNativeTool uzerinden
              $LASTEXITCODE kontrolluyle yapiliyor.

        Kural 1  Degisiklikten once BCD durumu yedeklenmiyordu. Artik
              'bcdedit /enum {current}' ciktisi zaman damgali dosyaya yaziliyor.

        Kural 4  GlobalTimerResolutionRequests, Windows 10 kernellerinde
              BULUNMAYAN bir semboldur (PC-Tuning: IDA + kernel karsilastirmasi).
              Win10'da yazmak plasebodur; artik surum kapisi var.

        Undo  Dokunulan her ogenin onceki durumu (var/yok ve deger) degisiklikten
              once TimerBcdState_*.json'a yazilir; Restore-KaanTimerResolutionBcd
              onu birebir geri yukler. Kayit yazilamazsa hicbir sey degismez.
    .NOTES
        disabledynamictick icin bu depolarda olculmus bir frametime/DPC kazanci
        YOK; Atlas gibi olgun projeler bu ayara hic dokunmuyor. Bu yuzden
        varsayilan olarak KAPALI birakildi ve yalniz -EnableDynamicTickTweak ile
        acilir.
    #>
    [CmdletBinding()]
    param(
        [switch]$OptimizeBcd,
        [switch]$EnableDynamicTickTweak,
        [switch]$ForceOnBattery,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "Timer Resolution ve BCD optimizasyonu basliyor..."

    $overallSuccess = $true
    $bcdExe = Join-Path $env:SystemRoot "System32\bcdedit.exe"
    $kernelPath = "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel"

    $backupDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "backups" } else { "$env:ProgramData\KaanToolbox\backups" }
    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

    # Birebir geri alma: dokunulacak her ogenin ONCEKI durumu, hicbir sey
    # degismeden once TimerBcdState_*.json'a yazilir. Onceki surum
    # useplatformclock'u SILIYOR ve geri alma onu hic geri getirmiyordu;
    # geri alma ayrica uygulamanin dokunmadigi disabledynamictick /
    # useplatformtick degerlerini de kosulsuz siliyordu.
    $undoItems = New-Object System.Collections.Generic.List[object]
    $applyTimerResolution = Test-KaanTimerResolutionSupported
    $applyDynamicTick = $false
    $deletePlatformClock = $false

    if ($applyTimerResolution) {
        $currentTimer = Get-ItemProperty -LiteralPath $kernelPath -Name "GlobalTimerResolutionRequests" -ErrorAction SilentlyContinue
        $undoItems.Add([pscustomobject]@{
            Kind    = "Registry"
            Path    = $kernelPath
            Name    = "GlobalTimerResolutionRequests"
            Present = ($null -ne $currentTimer)
            Value   = if ($null -ne $currentTimer) { $currentTimer.GlobalTimerResolutionRequests } else { $null }
        })
    }

    # ---------- BCD durumunu oku ve plani cikar ----------
    if ($OptimizeBcd) {
        if (-not (Test-Path -LiteralPath $bcdExe -PathType Leaf)) {
            Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "bcdedit.exe bulunamadi: $bcdExe"
            return $false
        }

        $enum = Get-KaanBcdEnumText -BcdExe $bcdExe
        $enumText = ""
        if ($enum.Success) {
            $enumText = $enum.Text
        } elseif (-not $isDryRun) {
            Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "BCD durumu okunamadi (cikis kodu $($enum.ExitCode)). Yedek alinamadigi icin hicbir degisiklik yapilmadi."
            return $false
        } else {
            Write-KaanUiLog -Level "WARN" -Component "BCD" -Message "[DryRun] BCD durumu okunamadi (cikis kodu $($enum.ExitCode)); plan okunamayan durumla gosteriliyor."
        }

        # Degisiklikten ONCE okunabilir durum yedegi (Kural 1)
        if (-not $isDryRun) {
            try {
                if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -Path $backupDir -ItemType Directory -Force | Out-Null }
                $bcdBackup = Join-Path $backupDir "BcdState_$timestamp.txt"
                $enumText | Set-Content -LiteralPath $bcdBackup -Encoding UTF8 -ErrorAction Stop
                Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "BCD durumu yedeklendi: $bcdBackup"
            } catch {
                Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "BCD yedegi alinamadi: $($_.Exception.Message). Degisiklik yapilmadi."
                return $false
            }
        } else {
            Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "[DryRun] BCD durumu $backupDir altina yedeklenecek."
        }

        # disabledynamictick - dizustu korumasi (K-06)
        if ($EnableDynamicTickTweak) {
            $isMobile = Test-KaanIsMobileChassis
            if ($isMobile -and -not $ForceOnBattery) {
                Write-KaanUiLog -Level "WARN" -Component "BCD" -Message "Dizustu/tablet sasi algilandi: 'disabledynamictick' ATLANDI (pil omru ve C-state korumasi). Zorlamak icin -ForceOnBattery kullan."
            } else {
                $tickItems = @(
                    Get-KaanBcdElementValue -EnumText $enumText -Name 'disabledynamictick'
                    Get-KaanBcdElementValue -EnumText $enumText -Name 'useplatformtick'
                )
                $unknown = @($tickItems | Where-Object { $_.Present -and $null -eq $_.Value })
                if ($unknown.Count -gt 0) {
                    $unknownNames = ($unknown | ForEach-Object { $_.Name }) -join ', '
                    Write-KaanUiLog -Level "WARN" -Component "BCD" -Message "'$unknownNames' taninmayan bir degerde; birebir geri yazilamayacagi icin dinamik tick ayari ATLANDI."
                } else {
                    foreach ($tick in $tickItems) {
                        $undoItems.Add([pscustomobject]@{ Kind = "Bcd"; Path = $null; Name = $tick.Name; Present = $tick.Present; Value = $tick.Value })
                    }
                    $applyDynamicTick = $true
                }
            }
        } else {
            Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "'disabledynamictick' varsayilan olarak uygulanmiyor - bu depolarda olculmus bir kazanci yok. Istersen -EnableDynamicTickTweak ile ac."
        }

        # useplatformclock
        # Windows varsayilani zaten "tanimsiz" (= kapali). Deger hic yoksa 'no' yazmak
        # gereksiz bir BCD girdisi olusturur; dogru olan degeri SILMEKTIR.
        $platformClock = Get-KaanBcdElementValue -EnumText $enumText -Name 'useplatformclock'
        if (-not $platformClock.Present) {
            Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "'useplatformclock' zaten tanimli degil (Windows varsayilani) - dokunulmadi."
        } elseif ($null -eq $platformClock.Value) {
            Write-KaanUiLog -Level "WARN" -Component "BCD" -Message "'useplatformclock' taninmayan bir degerde; birebir geri yazilamayacagi icin SILINMEDI."
        } else {
            $undoItems.Add([pscustomobject]@{ Kind = "Bcd"; Path = $null; Name = 'useplatformclock'; Present = $true; Value = $platformClock.Value })
            $deletePlatformClock = $true
        }
    }

    # ---------- Geri alma kaydi: yazilamazsa hicbir sey degismez ----------
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "Kernel" -Message "[DryRun] Timer/BCD geri alma kaydi $backupDir altina yazilacak ($($undoItems.Count) oge)."
    } elseif (-not (Save-KaanTimerBcdUndoState -BackupDirectory $backupDir -Items $undoItems.ToArray() -Timestamp $timestamp)) {
        Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "Geri alma kaydi yazilamadigi icin Timer/BCD degisiklikleri IPTAL edildi."
        return $false
    }

    # ---------- 1. Global Timer Resolution (yalniz Windows 11+) ----------
    if ($applyTimerResolution) {
        $regResult = Set-KaanRegistry -Path $kernelPath -Name "GlobalTimerResolutionRequests" -Type "DWord" -Value 1 -DryRun:$isDryRun
        if ($regResult) {
            Write-KaanUiLog -Level "SUCCESS" -Component "Kernel" -Message "GlobalTimerResolutionRequests = 1 (0.5 ms hassasiyet destegi) ayarlandi."
        } else {
            $overallSuccess = $false
            Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "GlobalTimerResolutionRequests yazilamadi."
        }
    } else {
        Write-KaanUiLog -Level "WARN" -Component "Kernel" -Message "Bu Windows surumunde GlobalTimerResolutionRequests kernel sembolu YOK (Win11/Server 2022+ gerekir). Ayar ATLANDI - plasebo yazmiyoruz."
    }

    # ---------- 2. BCD ----------
    if (-not $OptimizeBcd) {
        Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "BCD optimizasyonu istenmedi (-OptimizeBcd verilmedi); atlandi."
        return $overallSuccess
    }

    if ($applyDynamicTick) {
        $res = Invoke-KaanNativeTool -FilePath $bcdExe -Arguments @('/set', 'disabledynamictick', 'yes') `
                                     -Component "BCD" -What "bcdedit /set disabledynamictick yes" -DryRun:$isDryRun
        if (-not $res.Success) { $overallSuccess = $false }

        # useplatformtick, disabledynamictick'in TAMAMLAYICISIDIR: dinamik tick
        # kapatildiginda cekirdek sabit periyotlu platform tick'ine dayanir.
        # NOT: Bu, asagida SILINEN 'useplatformclock' ile AYNI SEY DEGILDIR -
        # o, saat KAYNAGINI HPET'e zorlar ve modern donanimda gecikmeyi artirir.
        # Ayni kapiya (-EnableDynamicTickTweak) ve ayni dizustu korumasina baglidir.
        $res = Invoke-KaanNativeTool -FilePath $bcdExe -Arguments @('/set', 'useplatformtick', 'yes') `
                                     -Component "BCD" -What "bcdedit /set useplatformtick yes" -DryRun:$isDryRun
        if (-not $res.Success) { $overallSuccess = $false }
    }

    if ($deletePlatformClock) {
        $res = Invoke-KaanNativeTool -FilePath $bcdExe -Arguments @('/deletevalue', 'useplatformclock') `
                                     -Component "BCD" -What "bcdedit /deletevalue useplatformclock (HPET zorlamasi kaldiriliyor)" -DryRun:$isDryRun
        if (-not $res.Success) { $overallSuccess = $false }
    }

    if ($overallSuccess) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Kernel" -Message "Timer/BCD adimlari tamamlandi. Degisikliklerin etkin olmasi icin yeniden baslatma gerekir."
    } else {
        Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "Timer/BCD adimlarinin bir kismi BASARISIZ oldu; ayrintilar yukaridaki gunlukte."
    }
    return $overallSuccess
}
