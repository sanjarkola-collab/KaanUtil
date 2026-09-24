function Get-KaanDeclarativeTweakConfig {
    <#
    .SYNOPSIS
        Bir tweak anahtarinin bildirimsel yapilandirmasini dondurur.
    .DESCRIPTION
        Yalniz crysistweaks.json aranir. tweaks.json girdileri InvokeScript/UndoScript de
        tasir ve bu motor betik calistirmaz; onlari Invoke-KaanTweak / Invoke-WinUtilTweaks
        uygular. Aksi halde bir tweaks.json anahtari bu yoldan yalniz registry/servis kismiyla
        (betiksiz) uygulanip basarili sayilirdi. Bulunamazsa $null doner.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string]$TweakKey
    )

    if ([string]::IsNullOrWhiteSpace($TweakKey)) { return $null }
    if ($null -eq $sync -or $null -eq $sync.configs) { return $null }

    if ($TweakKey.StartsWith('_', [System.StringComparison]::Ordinal)) { return $null }
    $config = $sync.configs.crysistweaks
    if ($null -eq $config) { return $null }
    $property = $config.PSObject.Properties[$TweakKey]
    if ($property) { return $property.Value }

    return $null
}

function Test-KaanDeclarativeTweak {
    <#
    .SYNOPSIS
        Bir tweak'in TAMAMEN bildirimsel (JSON ile tanimli) olup olmadigini soyler.
    .DESCRIPTION
        Bildirimsel tweak, etkisini yalniz JSON'daki registry / service /
        ScheduledTask / appx alanlarindan alan tweaktir. Boyle bir tweak icin
        Invoke-KaanCrysisTweak switch'ine el yazimi bir dal EKLENMEZ; motor
        yapilandirmayi dogrudan uygular.
    .OUTPUTS
        [bool]
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string]$TweakKey
    )

    if ([string]::IsNullOrWhiteSpace($TweakKey)) { return $false }
    $config = Get-KaanDeclarativeTweakConfig -TweakKey $TweakKey
    if ($null -eq $config) { return $false }

    foreach ($field in @('registry', 'service', 'ScheduledTask', 'appx')) {
        $property = $config.PSObject.Properties[$field]
        if ($property -and @($property.Value).Count -gt 0) { return $true }
    }

    return $false
}

function Invoke-KaanDeclarativeTweak {
    <#
    .SYNOPSIS
        Tamamen bildirimsel bir tweak'in tum registry/service/task etkilerini uygular veya geri alir.
    .DESCRIPTION
        Switch dali YAZMADAN yeni tweak eklemeyi saglayan evrensel yururcuk motoru:
          - registry: "OriginalValue" alani yazilir. "<RemoveEntry>" degeri "bu
            deger Windows varsayilaninda YOKTUR, sil" anlamina gelir.
          - service:  "OriginalType" alani uygulanir.
          - ScheduledTask: "OriginalState" alani uygulanir.
          - appx: geri alinamaz; yalniz uygulama yonunde calisir ve geri alma
            istendiginde uyari birakilir.

        Tum yazmalar DryRun'a saygi duyan Set-KaanRegistry / Set-KaanService
        uzerinden yapilir; boylece simulasyon kipinde hicbir sey degismez.
    .OUTPUTS
        [bool] Tum adimlar basariliysa $true.
    #>
    [CmdletBinding()]
    param(
        [AllowEmptyString()]
        [AllowNull()]
        [string]$TweakKey,
        [switch]$Undo,
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)
    if ([string]::IsNullOrWhiteSpace($TweakKey)) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Gecersiz veya bos TweakKey saglandi."
        return $false
    }
    $config = Get-KaanDeclarativeTweakConfig -TweakKey $TweakKey
    if ($null -eq $config) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Bildirimsel tweak yapilandirmasi bulunamadi: $TweakKey"
        return $false
    }

    $action = if ($Undo) { "Geri aliniyor" } else { "Uygulaniyor" }
    Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "$action (bildirimsel): $TweakKey"

    $failed = 0
    $applied = 0

    # ---- 1. Registry ----
    foreach ($item in @($config.registry)) {
        if ($null -eq $item) { continue }
        $value = if ($Undo) { $item.OriginalValue } else { $item.Value }
        if ($null -eq $value) {
            Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "$TweakKey icin $($item.Path)\$($item.Name) degeri tanimsiz; atlandi."
            continue
        }

        $type = if ([string]::IsNullOrWhiteSpace([string]$item.Type)) { "DWord" } else { [string]$item.Type }
        $result = Set-KaanRegistry -Path ([string]$item.Path) -Name ([string]$item.Name) -Type $type -Value $value -Owner $TweakKey -DryRun:$isDryRun
        if (Test-KaanActionFailed $result) { $failed++ } else { $applied++ }
    }

    # ---- 2. Servisler ----
    foreach ($item in @($config.service)) {
        if ($null -eq $item) { continue }
        $startupType = if ($Undo) { [string]$item.OriginalType } else { [string]$item.StartupType }
        if ([string]::IsNullOrWhiteSpace($startupType)) { continue }

        $result = Set-KaanService -Name ([string]$item.Name) -StartupType $startupType -DryRun:$isDryRun
        # Sistemde olmayan bir servis hata degildir (surum farki); Set-KaanService
        # zaten uyari birakir. Yalnizca gercek yapilandirma hatalari sayilir.
        if (Test-KaanActionFailed $result) {
            if ($null -eq (Get-Service -Name ([string]$item.Name) -ErrorAction SilentlyContinue)) { continue }
            $failed++
        } else {
            $applied++
        }
    }

    # ---- 3. Zamanlanmis gorevler ----
    foreach ($item in @($config.ScheduledTask)) {
        if ($null -eq $item) { continue }
        $state = if ($Undo) { [string]$item.OriginalState } else { [string]$item.State }
        if ([string]::IsNullOrWhiteSpace($state)) { continue }

        if ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Zamanlanmis gorev: $($item.Name) -> $state"
            $applied++
            continue
        }

        try {
            $taskName = Split-Path ([string]$item.Name) -Leaf
            $taskPath = Split-Path ([string]$item.Name) -Parent
            if ([string]::IsNullOrWhiteSpace($taskPath)) { $taskPath = "\" }
            if (-not $taskPath.EndsWith("\")) { $taskPath += "\" }

            $task = Get-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction SilentlyContinue
            if ($null -eq $task) {
                Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "Zamanlanmis gorev bulunamadi, atlandi: $($item.Name)"
                continue
            }

            if ($state -eq "Disabled") { Disable-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction Stop | Out-Null }
            else { Enable-ScheduledTask -TaskName $taskName -TaskPath $taskPath -ErrorAction Stop | Out-Null }

            Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "Zamanlanmis gorev: $($item.Name) -> $state"
            $applied++
        } catch {
            Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "Zamanlanmis gorev degistirilemedi ($($item.Name)): $($_.Exception.Message)"
            $failed++
        }
    }

    # ---- 4. AppX (yalniz uygulama yonu) ----
    $appxList = @($config.appx | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
    if ($appxList.Count -gt 0) {
        if ($Undo) {
            Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "$TweakKey ile kaldirilan $($appxList.Count) AppX paketi otomatik geri yuklenemez; Microsoft Store uzerinden kurulabilir."
            # Uyari, geri almanin BASARISIZLIGI degil dogru sonucudur. Sayaci
            # artirmazsak yalniz-appx bir tweak'in geri alinmasi asagida
            # "islem bulunamadi" ile $false doner ve arayuz sahte hata gosterir.
            $applied++
        } elseif ($isDryRun) {
            Write-KaanUiLog -Level "INFO" -Component "Tweaks" -Message "[DryRun] Kaldirilacak AppX paketleri: $($appxList -join ', ')"
            $applied++
        } else {
            # Kaldirma sonucu denetlenir: kosulsuz sayac artisi, hicbir paket kaldirilmasa da
            # basari bildiriyordu. Yardimcinin cikti akisindaki son oge onun hukmudur.
            $appxFailed = 0
            foreach ($package in $appxList) {
                $appxResult = Remove-WinUtilAPPX -Name $package
                if (@($appxResult)[-1] -ne $true) { $appxFailed++ }
            }
            Remove-WinUtilProvisionedAPPX -PackageList $appxList | Out-Null
            if ($appxFailed -gt 0) {
                Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey icin $appxFailed AppX paketi kaldirilamadi."
                $failed++
            } else {
                $applied++
            }
        }
    }

    if ($applied -eq 0 -and $failed -eq 0) {
        Write-KaanUiLog -Level "WARN" -Component "Tweaks" -Message "$TweakKey icin uygulanacak bildirimsel islem bulunamadi."
        return $false
    }

    if ($failed -gt 0) {
        Write-KaanUiLog -Level "ERROR" -Component "Tweaks" -Message "$TweakKey tamamlanamadi: $failed islem basarisiz, $applied islem tamam."
        return $false
    }

    Write-KaanUiLog -Level "SUCCESS" -Component "Tweaks" -Message "$TweakKey tamamlandi ($applied islem)."
    return $true
}
