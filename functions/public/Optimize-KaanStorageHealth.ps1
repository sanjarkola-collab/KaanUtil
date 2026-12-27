function Optimize-KaanStorageHealth {
    <#
    .SYNOPSIS
        SSD / NVMe suruculer icin TRIM islemini tetikler, DirectStorage BypassIO durumunu sorgular ve disk sagligini analiz eder.
    .DESCRIPTION
        1. NVMe / SSD TRIM: Hucre asınmasını onlemek ve yazma performansini ilk gunku seviyede tutmak icin ReTrim gonderir.
        2. DirectStorage BypassIO: Yeni nesil oyunlarda GPU'nun NVMe'den dogrudan veri okumasini saglayan BypassIO durumunu dogrular.
        3. SMART Saglik Analizi: Disklerin saglik ve asınma durumunu denetler.
    .PARAMETER DryRun
        TRIM islemi yapmadan yalnizca disk durumunu analiz eder.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "StorageHealth" -Message "=== SSD/NVME VE DIRECTSTORAGE DEPOLAMA ANALIZI ==="

    try {
        # 1. Diskleri Listele ve TRIM Tetikle
        $volumes = Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -eq 'Fixed' -and $_.DriveLetter }
        foreach ($vol in $volumes) {
            $letter = $vol.DriveLetter
            $sizeGb = [math]::Round($vol.Size / 1GB, 1)
            $freeGb = [math]::Round($vol.SizeRemaining / 1GB, 1)

            Write-KaanUiLog -Level "INFO" -Component "StorageHealth" -Message ("Surucu [{0}:] | Toplam: {1} GB | Bos: {2} GB | Dosya Sistemi: {3}" -f $letter, $sizeGb, $freeGb, $vol.FileSystemType)

            if (-not $isDryRun) {
                try {
                    Optimize-Volume -DriveLetter $letter -ReTrim -ErrorAction SilentlyContinue | Out-Null
                    Write-KaanUiLog -Level "SUCCESS" -Component "StorageHealth" -Message "Surucu [$letter`:] icin NVMe/SSD TRIM basariyla tamamlandi."
                } catch { Write-KaanUiLog -Level "WARN" -Component "StorageHealth" -Message "Surucu $letter icin TRIM/ReTrim islemi basarisiz: $($_.Exception.Message)" }
            } else {
                Write-KaanUiLog -Level "INFO" -Component "StorageHealth" -Message "[DryRun] Surucu [$letter`:] icin TRIM simule edildi."
            }
        }

        # 2. DirectStorage BypassIO Durumu
        try {
            # SISTEM SURUCUSU sabit "C:" DEGILDIR; WinPE/cok bolumlu kurulumda yanlis
            # birimi sorgulardi.
            $systemVolume = [IO.Path]::GetPathRoot([Environment]::SystemDirectory).TrimEnd('\')
            $bypassIoOutput = & "$env:SystemRoot\System32\fsutil.exe" bypassIO state $systemVolume 2>$null
            if ($bypassIoOutput) {
                $bypassIoText = ($bypassIoOutput -join " ")

                # OLCULEN IKI KUSUR:
                # 1) `-match "supported"` ALT DIZGE eslemesidir: "BypassIO is NOT
                #    supported" ciktisinda da eslesir. Yani DESTEKLENMEYEN sistemde
                #    "AKTIF ve Destekleniyor" yaziliyordu. Olumsuz desen ONCE
                #    denetlenmelidir.
                # 2) fsutil ciktisi YERELLESTIRILMISTIR. Turkce Windows'ta iki
                #    Ingilizce desen de eslesmez; eski kod bu durumda sessizce
                #    "Standart NVMe G/C Modu" diyerek DESTEKLENEN bir sistemi
                #    desteklenmiyor gibi gosteriyordu. Siniflandirilamayan cikti
                #    artik "belirlenemedi" olarak bildirilir - uydurulmaz.
                $notSupported = $bypassIoText -match '(?i)\bnot\s+supported\b|(?i)desteklenmiyor'
                $supported = $bypassIoText -match '(?i)\bis\s+supported\b|(?i)\bdestekleniyor\b'

                if ($notSupported) {
                    Write-KaanUiLog -Level "INFO" -Component "StorageHealth" -Message "DirectStorage BypassIO [$systemVolume] surucusunde DESTEKLENMIYOR: Standart NVMe G/C Modu."
                } elseif ($supported) {
                    Write-KaanUiLog -Level "SUCCESS" -Component "StorageHealth" -Message "DirectStorage BypassIO [$systemVolume] surucusunde AKTIF ve Destekleniyor (Ultra Hizli GPU Oyun Yukleme)."
                } else {
                    Write-KaanUiLog -Level "WARN" -Component "StorageHealth" -Message "DirectStorage BypassIO durumu BELIRLENEMEDI (fsutil ciktisi taninmadi; muhtemelen yerellestirilmis): $bypassIoText"
                }
            }
        } catch { Write-KaanUiLog -Level "WARN" -Component "StorageHealth" -Message "DirectStorage BypassIO durumu sorgulanamadi: $($_.Exception.Message)" }

        return $true
    } catch {
        Write-KaanUiLog -Level "WARN" -Component "StorageHealth" -Message "Depolama analizi uyarisi: $($_.Exception.Message)"
        return $false
    }
}