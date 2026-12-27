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
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("HKCU:\Software\Classes", "Windows 11 klasik sag tik menusu ve yonetici PowerShell kisayolu uygula")) {
        return $false
    }
    Write-KaanUiLog -Level "INFO" -Component "ContextMenu" -Message "Gelismiş sag tik baglam menusu araclari uygulaniyor (DryRun=$isDryRun)..."

    # BASARISIZLIK ARTIK SAYILIYOR.
    # Onceki surumde her yazma try/catch icinde WARN'a dusuyor, ardindan
    # KOSULSUZ 'return $true' calisiyordu: iki blok da basarisiz olsa
    # (orn. HKCR: surucusu tanimli degil, ya da yetki yok) cagiran "uygulandi"
    # cevabini aliyordu. Bu fonksiyon Invoke-KaanTweak ve onayar yollarindan
    # cagriliyor; oradaki basarisizlik ozetleri bu yuzden HEP BOS kaliyordu.
    $failed = 0

    # 1. Windows 11 Klasik Sağ Tık Menüsü (86ca1aa0 + 25H2/26H2 51668040 geçici çözümü)
    $w11ClassicKey = "HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32"
    $workaroundRoot = "HKCU:\Software\Classes\CLSID\{51668040-5e31-4023-bbe3-149163bd80f1}"
    $workaroundServer = "$workaroundRoot\InprocServer32"
    $markerName = "KaanClassicContextMenu"
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ContextMenu" -Message "[DryRun] $w11ClassicKey ve $workaroundServer anahtarlari olusturulacak (Klasik Sag Tik Menusu)."
    } else {
        try {
            if (-not (Test-Path -LiteralPath $w11ClassicKey)) {
                New-Item -Path $w11ClassicKey -ItemType Directory -Force | Out-Null
            }
            # -ErrorAction SilentlyContinue sonucu YUTUYORDU; artik Stop ile
            # catch'e dusuyor ve sayaca yansiyor.
            Set-ItemProperty -LiteralPath $w11ClassicKey -Name "(Default)" -Value "" -Type String -Force -ErrorAction Stop

            $workaroundExists = Test-Path -LiteralPath $workaroundRoot
            $markerProps = if ($workaroundExists) { Get-ItemProperty -LiteralPath $workaroundRoot -Name $markerName -ErrorAction SilentlyContinue } else { $null }
            $ownsWorkaround = ($null -ne $markerProps -and $null -ne $markerProps.PSObject.Properties[$markerName] -and $markerProps.$markerName -eq 1)
            if (-not $workaroundExists) {
                New-Item -Path $workaroundRoot -ItemType Directory -Force -ErrorAction Stop | Out-Null
                Set-ItemProperty -LiteralPath $workaroundRoot -Name $markerName -Value 1 -Type DWord -Force -ErrorAction Stop
                $ownsWorkaround = $true
            }
            if ($ownsWorkaround) {
                if (-not (Test-Path -LiteralPath $workaroundServer)) {
                    New-Item -Path $workaroundServer -ItemType Directory -Force -ErrorAction Stop | Out-Null
                }
                Set-ItemProperty -LiteralPath $workaroundServer -Name "(Default)" -Value "" -Type String -Force -ErrorAction Stop
            }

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
    [CmdletBinding(SupportsShouldProcess = $true)]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Public API or test contract function name kept for backward compatibility.')]
    param(
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if (-not $isDryRun -and -not $PSCmdlet.ShouldProcess("HKCU:\Software\Classes", "Windows 11 klasik sag tik menusu ve yonetici PowerShell kisayolunu geri al")) {
        return $false
    }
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

    $workaroundRoot = "HKCU:\Software\Classes\CLSID\{51668040-5e31-4023-bbe3-149163bd80f1}"
    $markerName = "KaanClassicContextMenu"
    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "ContextMenu" -Message "[DryRun] $workaroundRoot (yalnizca KaanUtil tarafindan eklendiyse) kaldirilacak."
    } elseif (Test-Path -LiteralPath $workaroundRoot) {
        $markerProps = Get-ItemProperty -LiteralPath $workaroundRoot -Name $markerName -ErrorAction SilentlyContinue
        $ownsWorkaround = ($null -ne $markerProps -and $null -ne $markerProps.PSObject.Properties[$markerName] -and $markerProps.$markerName -eq 1)
        if ($ownsWorkaround) {
            $canRemoveWorkaround = $true
            try {
                $wkItem = Get-Item -LiteralPath $workaroundRoot -ErrorAction SilentlyContinue
                if ($null -ne $wkItem) {
                    $extraSubKeys = @($wkItem.GetSubKeyNames() | Where-Object { $_ -ne 'InprocServer32' })
                    if ($wkItem.ValueCount -gt 1 -or $extraSubKeys.Count -gt 0) {
                        $canRemoveWorkaround = $false
                        Write-KaanUiLog -Level "WARN" -Component "ContextMenu" -Message "$workaroundRoot anahtarinda ucuncu taraf ek degerler bulundugu icin dokunulmadi."
                    }
                }
            } catch {
                $canRemoveWorkaround = $true
            }
            if ($canRemoveWorkaround) {
                Microsoft.PowerShell.Management\Remove-Item -LiteralPath $workaroundRoot -Recurse -Force -ErrorAction SilentlyContinue
                if (Test-Path -LiteralPath $workaroundRoot) {
                    $undoFailed++
                    Write-KaanUiLog -Level "ERROR" -Component "ContextMenu" -Message "Anahtar kaldirilamadi (yetki veya kilit): $workaroundRoot"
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
