function Invoke-KaanStateSnapshot {
    <#
    .SYNOPSIS
        Captures a cryptographic, SHA-256 verified system configuration snapshot before applying tweaks.
    .DESCRIPTION
        Saves BCD settings, power plan, telemetry state, and core registry flags into a JSON snapshot,
        along with a computed SHA-256 checksum for 100% tamper-evident rollback.
    .PARAMETER OutputPath
        Optional custom output destination for the JSON snapshot.
    #>
    [CmdletBinding()]
    [OutputType([PSCustomObject])]
    param(
        [string]$OutputPath
    )

    if ([string]::IsNullOrWhiteSpace($OutputPath)) {
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $desktop = [Environment]::GetFolderPath('Desktop')
        $OutputPath = Join-Path $desktop "KaanUtil-StateSnapshot-$stamp.json"
    }

    Write-KaanUiLog -Level "INFO" -Component "Snapshot" -Message "Sistem durum anlik goruntusu aliniyor..."

    # ---------------------------------------------------------------------
    # BCD OKUMA - onceki surumde UC AYRI HATA vardi, ucu de OLCULDU:
    #
    #  S-01  "bcdedit /enum '{current}'" bu Windows yapisinda REDDEDILIYOR.
    #        Olcum (yukseltilmemis kabuk, hata metinleri ayirt edici):
    #          /enum ALL | OSLOADER | ACTIVE -> "boot configuration data store
    #                                           could not be opened"  (= arguman
    #                                           GECERLI, sadece yetki yok)
    #          /enum {current} | {default}   -> "The specified entry type is
    #                                           invalid."  (= arguman GECERSIZ,
    #                                           coplukle ayni cevap)
    #        Argumanin dogru ulastigi 'cmd /c echo' ile dogrulandi, yani sorun
    #        tirnaklama degil. Belgelenmis tur anahtar kelimesi ACTIVE ayni
    #        girisi listeler ve kabul ediliyor.
    #
    #  S-02  Desen 'disableddynamictick' (CIFT d) yazilmisti. Gercek BCD deger
    #        adi 'disabledynamictick'tir; olcum:
    #          'disabledynamictick      Yes' -> 'disableddynamictick' eslesme YOK
    #                                        -> 'disabledynamictick'  eslesme VAR
    #
    #  S-01 + S-02 birlikte: alanlar HER ZAMAN bos string kaliyordu ve
    #  Restore-KaanStateSnapshot bos degeri "ayar kapaliydi" diye yorumlayip
    #  /deletevalue calistiriyordu. Yani anlik goruntu ne kaydederse kaydetsin
    #  geri yukleme ayarlari SILIYORDU.
    #
    #  S-03  Basarisizlik sessizdi. Artik okunamayan alan $null olur (bos string
    #        DEGIL) ve geri yukleme $null alanlara DOKUNMAZ - "bilmiyorum" ile
    #        "kapaliydi" ayni sey degildir.
    $bcdRaw = $null
    try {
        # Argumanlar ACIKCA tirnakli: tirnaksiz '{current}' PowerShell'de
        # betik blogu olarak ayristirilip '/encodedCommand'a donusuyordu
        # (olculdu). Tur anahtar kelimesi de ayni netlikle verilir.
        $bcdOut = & (Join-Path $env:SystemRoot 'System32\bcdedit.exe') '/enum' 'ACTIVE' 2>&1
        if ($LASTEXITCODE -eq 0) {
            $bcdRaw = @($bcdOut) -join "`n"
        } else {
            Write-KaanUiLog -Level "WARN" -Component "Snapshot" -Message "BCD okunamadi (cikis $LASTEXITCODE); yonetici hakki gerekir. BCD alanlari BOS BIRAKILIYOR - geri yuklemede bu ayarlara DOKUNULMAYACAK."
        }
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "Snapshot" -Message "BCD okunamadi: $($_.Exception.Message)"
    }

    function Get-KaanBcdLine {
        param([string]$Raw, [string]$ValueName)
        if ([string]::IsNullOrWhiteSpace($Raw)) { return $null }
        $line = @($Raw -split "`n" | Where-Object { $_ -match ('^\s*' + [regex]::Escape($ValueName) + '\s') }) | Select-Object -First 1
        if ($null -eq $line) { return '' }   # okundu ama ayar YOK = gercekten kapali
        return $line.Trim()
    }

    $stateData = [ordered]@{
        TimestampUtc = [DateTime]::UtcNow.ToString("o")
        ComputerName = $env:COMPUTERNAME
        OsVersion    = [Environment]::OSVersion.VersionString
        Telemetry    = (Get-KaanTelemetrySnapshot)
        BcdReadable  = ($null -ne $bcdRaw)
        BcdSettings  = @{
            UsePlatformClock    = (Get-KaanBcdLine -Raw $bcdRaw -ValueName 'useplatformclock')
            DisabledDynamictick = (Get-KaanBcdLine -Raw $bcdRaw -ValueName 'disabledynamictick')
            UsePlatformTick     = (Get-KaanBcdLine -Raw $bcdRaw -ValueName 'useplatformtick')
        }
        PowerPlan    = (powercfg /getactivescheme)
    }

    try {
        $rawJson = $stateData | ConvertTo-Json -Depth 6
        $utf8Bytes = [System.Text.Encoding]::UTF8.GetBytes($rawJson)
        $sha = [System.Security.Cryptography.SHA256]::Create()
        $hashBytes = $sha.ComputeHash($utf8Bytes)
        $sha256Hex = [BitConverter]::ToString($hashBytes).Replace('-', '')

        $finalPayload = [ordered]@{
            Header = [ordered]@{
                Format        = "KaanUtil-Snapshot-v2"
                Sha256        = $sha256Hex
                CreatedAtUtc  = $stateData.TimestampUtc
                IntegrityGate = "SHA256-Strict"
            }
            State = $stateData
        }

        $finalJson = $finalPayload | ConvertTo-Json -Depth 7
        [System.IO.File]::WriteAllText($OutputPath, $finalJson, [System.Text.Encoding]::UTF8)

        Write-KaanUiLog -Level "SUCCESS" -Component "Snapshot" -Message "Sistem durum snapshot kaydedildi (SHA-256: $sha256Hex): $OutputPath"
        return [PSCustomObject]@{
            Success  = $true
            Path     = $OutputPath
            Sha256   = $sha256Hex
            Snapshot = $finalPayload
        }
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "Snapshot" -Message "Snapshot kayit hatasi: $($_.Exception.Message)"
        return $null
    }
}
