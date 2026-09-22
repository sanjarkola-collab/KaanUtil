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

    $backupDir = if ($sync -and $sync.winutildir) { Join-Path $sync.winutildir "backups" } else { "$env:ProgramData\KaanToolbox\backups" }
    $timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

    # ---------- 1. Global Timer Resolution (yalniz Windows 11+) ----------
    if (Test-KaanTimerResolutionSupported) {
        $regResult = Set-KaanRegistry -Path "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" `
                                      -Name "GlobalTimerResolutionRequests" -Type "DWord" -Value 1 -DryRun:$isDryRun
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

    if (-not (Test-Path -LiteralPath $bcdExe -PathType Leaf)) {
        Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "bcdedit.exe bulunamadi: $bcdExe"
        return $false
    }

    # 2a. Degisiklikten ONCE durum yedegi (Kural 1)
    if (-not $isDryRun) {
        try {
            if (-not (Test-Path -LiteralPath $backupDir)) { New-Item -Path $backupDir -ItemType Directory -Force | Out-Null }
            $bcdBackup = Join-Path $backupDir "BcdState_$timestamp.txt"
            $global:LASTEXITCODE = 0
            $enumOutput = & $bcdExe /enum "{current}" 2>&1
            if ($LASTEXITCODE -eq 0) {
                $enumOutput | Set-Content -LiteralPath $bcdBackup -Encoding UTF8
                Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "BCD durumu yedeklendi: $bcdBackup"
            } else {
                Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "BCD durumu okunamadi (cikis kodu $LASTEXITCODE). Yedek alinamadigi icin BCD degisiklikleri IPTAL edildi."
                return $false
            }
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "BCD" -Message "BCD yedegi alinamadi: $($_.Exception.Message). Degisiklik yapilmadi."
            return $false
        }
    } else {
        Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "[DryRun] BCD durumu $backupDir altina yedeklenecek."
    }

    # 2b. disabledynamictick - dizustu korumasi (K-06)
    if ($EnableDynamicTickTweak) {
        $isMobile = Test-KaanIsMobileChassis
        if ($isMobile -and -not $ForceOnBattery) {
            Write-KaanUiLog -Level "WARN" -Component "BCD" -Message "Dizustu/tablet sasi algilandi: 'disabledynamictick' ATLANDI (pil omru ve C-state korumasi). Zorlamak icin -ForceOnBattery kullan."
        } else {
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
    } else {
        Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "'disabledynamictick' varsayilan olarak uygulanmiyor - bu depolarda olculmus bir kazanci yok. Istersen -EnableDynamicTickTweak ile ac."
    }

    # 2c. useplatformclock
    # Windows varsayilani zaten "tanimsiz" (= kapali). Deger hic yoksa 'no' yazmak
    # gereksiz bir BCD girdisi olusturur; dogru olan degeri SILMEKTIR.
    $global:LASTEXITCODE = 0
    $currentBcd = & $bcdExe /enum "{current}" 2>&1 | Out-String
    if ($currentBcd -match 'useplatformclock') {
        $res = Invoke-KaanNativeTool -FilePath $bcdExe -Arguments @('/deletevalue', 'useplatformclock') `
                                     -Component "BCD" -What "bcdedit /deletevalue useplatformclock (HPET zorlamasi kaldiriliyor)" -DryRun:$isDryRun
        if (-not $res.Success) { $overallSuccess = $false }
    } else {
        Write-KaanUiLog -Level "INFO" -Component "BCD" -Message "'useplatformclock' zaten tanimli degil (Windows varsayilani) - dokunulmadi."
    }

    if ($overallSuccess) {
        Write-KaanUiLog -Level "SUCCESS" -Component "Kernel" -Message "Timer/BCD adimlari tamamlandi. Degisikliklerin etkin olmasi icin yeniden baslatma gerekir."
    } else {
        Write-KaanUiLog -Level "ERROR" -Component "Kernel" -Message "Timer/BCD adimlarinin bir kismi BASARISIZ oldu; ayrintilar yukaridaki gunlukte."
    }
    return $overallSuccess
}
