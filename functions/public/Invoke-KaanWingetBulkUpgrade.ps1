function Invoke-KaanWingetBulkUpgrade {
    <#
    .SYNOPSIS
        Bilgisayarda kurulu tum eski uygulamalari Windows Package Manager (Winget) uzerinden tek tikla ve sessizce gunceller.
    .PARAMETER DryRun
        Guncelleme yapmadan guncellenebilir paketleri listeler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "WingetBulk" -Message "=== WINGET TOPLU UYGULAMA GUNCELLEYICI BASLATILIYOR ==="

    # -------------------------------------------------------------------------
    # WINGET COZUMU: PATH DEGIL, IMZALI TAM YOL
    #
    # Onceki surum winget.exe'yi PATH uzerinden coquyordu
    # (Get-Command "winget.exe" + Start-Process -FilePath "winget.exe").
    # Bu fonksiyon YUKSELTILMIS calisiyor: PATH'inde once gelen sahte bir
    # winget.exe yonetici haklariyla yurutulurdu. Depodaki diger tum winget
    # cagrilari Get-KaanTrustedWingetPath kullaniyor; bu yardimci
    #   - yolu Microsoft.DesktopAppInstaller paketinden cozer,
    #   - Program Files\WindowsApps altinda oldugunu dogrular,
    #   - Authenticode imzasinin Valid ve yayincinin Microsoft oldugunu denetler.
    # Burada o kural atlanmisti.
    $wingetPath = $null
    if (Get-Command Get-KaanTrustedWingetPath -ErrorAction SilentlyContinue) {
        $wingetPath = Get-KaanTrustedWingetPath
    }
    if ([string]::IsNullOrWhiteSpace($wingetPath)) {
        Write-KaanUiLog -Level "ERROR" -Component "WingetBulk" -Message "Imzali winget.exe bulunamadi (Microsoft.DesktopAppInstaller). Guvenlik geregi PATH'teki winget CALISTIRILMAZ; islem iptal edildi."
        return $false
    }

    $wingetArguments = @(
        'upgrade', '--all', '--include-unknown',
        '--accept-package-agreements', '--accept-source-agreements', '--silent', '--disable-interactivity'
    )

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "WingetBulk" -Message "[DryRun] $wingetPath $($wingetArguments -join ' ')"
        return $true
    }

    try {
        Write-KaanUiLog -Level "INFO" -Component "WingetBulk" -Message "Guncellenebilir programlar taranıyor ve yukleniyor (arka planda calisiyor)..."

        # MUTEX: winget kaynak katalogunu SQLite uzerinde tutar ve es zamanli
        # yazmayi desteklemez. Tek tek kurulum yolu (Install-WinUtilProgramWinget)
        # Invoke-KaanWingetLocked ile serilestiriliyor; TOPLU guncelleme ayni
        # kilidi HIC almiyordu. Kullanici Kur sekmesinde paket kurarken
        # "Tumunu Guncelle"ye basarsa iki winget ornegi 0x8a15000f / 0x80071a90
        # kilit hatalariyla carpisiyordu.
        # Yardimci YOKSA islem ENGELLENMEZ: kilitsiz davranisa dusulur
        # (Install-WinUtilProgramWinget ile ayni sozlesme).
        $result = if (Get-Command Invoke-KaanWingetLocked -ErrorAction SilentlyContinue) {
            Invoke-KaanWingetLocked -WingetPath $wingetPath -Arguments $wingetArguments
        } else {
            $fallback = Start-Process -FilePath $wingetPath -ArgumentList $wingetArguments -NoNewWindow -Wait -PassThru
            [pscustomobject]@{ Success = ($fallback.ExitCode -eq 0); ExitCode = $fallback.ExitCode }
        }

        # CIKIS KODU ARTIK SONUCU BELIRLIYOR.
        # Onceki surumde sifir olmayan cikis kodu yalnizca INFO seviyesinde
        # loglanip yine de $true donuluyordu: hicbir sey guncellenmese bile
        # arayuz "basariyla yukseltildi" diyordu.
        # 0     = tamam
        # 0x8A150014 (-1978335212) = guncellenecek paket YOK -> basarisizlik DEGIL
        if ($null -eq $result -or $null -eq $result.PSObject.Properties['ExitCode'] -or $null -eq $result.ExitCode) {
            Write-KaanUiLog -Level "ERROR" -Component "WingetBulk" -Message "Winget toplu guncelleme cikis kodu alinamadi; basarisiz sayildi."
            return $false
        }
        $exitCode = [int]$result.ExitCode
        if ($exitCode -eq 0) {
            Write-KaanUiLog -Level "SUCCESS" -Component "WingetBulk" -Message "Tum uygulamalar basariyla en guncel surumlerine yukseltildi!"
            return $true
        }
        if ($exitCode -eq -1978335212) {
            Write-KaanUiLog -Level "SUCCESS" -Component "WingetBulk" -Message "Guncellenecek paket bulunamadi; sistem zaten guncel."
            return $true
        }
        Write-KaanUiLog -Level "ERROR" -Component "WingetBulk" -Message "Winget toplu guncelleme BASARISIZ (cikis kodu: $exitCode). Paketlerin bir kismi veya tamami guncellenmemis olabilir."
        return $false
    } catch {
        Write-KaanUiLog -Level "ERROR" -Component "WingetBulk" -Message "Winget guncelleme hatasi: $($_.Exception.Message)"
        return $false
    }
}
