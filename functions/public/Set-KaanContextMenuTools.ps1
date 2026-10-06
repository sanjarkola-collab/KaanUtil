function Set-KaanContextMenuTools {
    <#
    .SYNOPSIS
        Windows 11'e klasik tam sag tik menusunu geri getirir ve kullanisli gelistirici sag tik kisayollari ekler.
    .DESCRIPTION
        1. Windows 11 Klasik Sag Tik Menusu: Shift+F10 veya 'Daha fazla secenek' gerekmeden tum menuyu aninda acar.
        2. Yonetici PowerShell ile Buradan Ac: Klasorlere sag tiklandiginda yonetici terminali acma secenegi ekler.
    .PARAMETER DryRun
        Sistem durumunu degistirmeden yapilacak kayit defteri degisikliklerini simule eder.
    .OUTPUTS
        [bool] Tum adimlar uygulanabildiyse $true, aksi halde $false.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "ContextMenu" -Message "Gelismiş sag tik baglam menusu araclari uygulaniyor (DryRun=$isDryRun)..."

    # BASARISIZLIK ARTIK SAYILIYOR.
    # Onceki surumde her yazma try/catch icinde WARN'a dusuyor, ardindan
    # KOSULSUZ 'return $true' calisiyordu: iki blok da basarisiz olsa
    # (orn. HKCR: surucusu tanimli degil, ya da yetki yok) cagiran "uygulandi"
    # cevabini aliyordu. Bu fonksiyon Invoke-KaanTweak ve onayar yollarindan
    # cagriliyor; oradaki basarisizlik ozetleri bu yuzden HEP BOS kaliyordu.
    $failed = 0

    # 1. Windows 11 Klasik Sağ Tık Menüsü
    $w11ClassicKey = "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32"
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ContextMenu" -Message "[DryRun] $w11ClassicKey anahtari olusturulacak (Klasik Sag Tik Menusu)."
    } else {
        try {
            if (-not (Test-Path -LiteralPath $w11ClassicKey)) {
                New-Item -Path $w11ClassicKey -ItemType Directory -Force | Out-Null
            }
            # -ErrorAction SilentlyContinue sonucu YUTUYORDU; artik Stop ile
            # catch'e dusuyor ve sayaca yansiyor.
            Set-ItemProperty -LiteralPath $w11ClassicKey -Name "(Default)" -Value "" -Type String -Force -ErrorAction Stop
            Write-KaanUiLog -Level "SUCCESS" -Component "ContextMenu" -Message "Windows 11 Klasik Sag Tik Menusu etkinlestirildi (Explorer yeniden baslatildiginda aktif olur)."
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "ContextMenu" -Message "Windows 11 klasik sag tik menusu anahtari yazilamadi: $($_.Exception.Message)"
        }
    }

    # 2. Yönetici PowerShell ile Buradan Başlat
    # Komut satirinda %V YOKTUR. Eski komut "-Command Set-Location -LiteralPath '%V'" idi: adinda
    # ' gecen bir klasor (or. a'; calc; ') tek tirnakli sabitten cikip kod calistiriyordu ve
    # pencere yonetici olarak da acilmiyordu. Simdi sabit bir -EncodedCommand calisir: Explorer
    # arka plan fiilini tiklanan klasorde baslatir; betik yolu calisma dizininden okur, ' isaretini
    # ikileyerek sabite cevirir ve pencereyi Start-Process -Verb RunAs ile yonetici olarak acar.
    $psAdminKey = "HKCU:\Software\Classes\Directory\Background\shell\KaanOpenPsAdmin"
    $psAdminCmd = "HKCU:\Software\Classes\Directory\Background\shell\KaanOpenPsAdmin\command"
    # Bu betigi KaanUtil CALISTIRMAZ; kayit defterine yazilir ve kullanici sag tikladiginda
    # Explorer calistirir. Yonetici penceresi acmak menu girdisinin isidir (job-routing
    # testindeki "kendi konsoluna is devretme" yasagi KaanUtil'in kendi islerine yoneliktir).
    $elevateScript = @'
$here = (Get-Location).ProviderPath
$inner = "Set-Location -LiteralPath '" + $here.Replace("'", "''") + "'"
$shell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
Start-Process -FilePath $shell -Verb RunAs -ArgumentList @('-NoExit', '-EncodedCommand', [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($inner)))
'@
    $psAdminCommandLine = 'powershell.exe -NoProfile -WindowStyle Hidden -EncodedCommand ' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($elevateScript))
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ContextMenu" -Message "[DryRun] 'Yonetici PowerShell ile Buradan Ac' menusu eklenecek."
    } else {
        try {
            if (-not (Test-Path -LiteralPath $psAdminCmd)) {
                New-Item -Path $psAdminCmd -ItemType Directory -Force | Out-Null
            }
            Set-ItemProperty -LiteralPath $psAdminKey -Name "(Default)" -Value "Yonetici PowerShell ile Buradan Ac" -Force -ErrorAction Stop | Out-Null
            Set-ItemProperty -LiteralPath $psAdminKey -Name "Icon" -Value "powershell.exe" -Force -ErrorAction Stop | Out-Null
            Set-ItemProperty -LiteralPath $psAdminKey -Name "HasLUAShield" -Value "" -Force -ErrorAction Stop | Out-Null
            Set-ItemProperty -LiteralPath $psAdminCmd -Name "(Default)" -Value $psAdminCommandLine -Force -ErrorAction Stop | Out-Null
            Write-KaanUiLog -Level "SUCCESS" -Component "ContextMenu" -Message "'Yonetici PowerShell ile Buradan Ac' sag tik secenegi eklendi."
        } catch {
            $failed++
            Write-KaanUiLog -Level "ERROR" -Component "ContextMenu" -Message "Yonetici PowerShell sag tik girdisi olusturulamadi: $($_.Exception.Message)"
        }
    }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "ContextMenu" -Message "Sag tik araclarinin $failed adimi uygulanamadi."
        return $false
    }
    return $true
}

function Undo-KaanContextMenuTools {
    <#
    .SYNOPSIS
        Sag tik menusune eklenen ozel araclari ve klasik menu kaydini kaldirarak varsayilana dondurur.
    .OUTPUTS
        [bool] Tum anahtarlar kaldirilabildiyse $true, aksi halde $false.
    #>
    [CmdletBinding()]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    Write-KaanUiLog -Level "INFO" -Component "ContextMenu" -Message "Sag tik menusu ayarlari varsayilana donduruluyor..."

    # Silme sonucu de KOSULSUZ basari bildiriyordu (bkz. Set- tarafindaki not).
    $undoFailed = 0

    $keysToRemove = @(
        "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}",
        "HKCU:\Software\Classes\Directory\Background\shell\KaanOpenPsAdmin"
    )

    foreach ($k in $keysToRemove) {
        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "ContextMenu" -Message "[DryRun] $k kaldirilacak."
        } else {
            if (Test-Path -LiteralPath $k) {
                # '-ErrorAction SilentlyContinue' sonucu YUTUYOR; bu yuzden
                # silinip silinmedigi ARDINDAN dogrulanir. Aksi halde
                # "varsayilana donduruldu" mesaji yalan olabiliyordu.
                Microsoft.PowerShell.Management\Remove-Item -LiteralPath $k -Recurse -Force -ErrorAction SilentlyContinue
                if (Test-Path -LiteralPath $k) {
                    $undoFailed++
                    Write-KaanUiLog -Level "ERROR" -Component "ContextMenu" -Message "Anahtar kaldirilamadi (yetki veya kilit): $k"
                }
            }
        }
    }

    if ($undoFailed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "ContextMenu" -Message "Sag tik menusu geri alinamadi; $undoFailed anahtar hala duruyor."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "ContextMenu" -Message "Sag tik menusu varsayilana donduruldu."
    return $true
}
