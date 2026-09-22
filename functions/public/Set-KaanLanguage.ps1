function Set-KaanLanguage {
    <#
    .SYNOPSIS
        Dynamically changes application UI language between English and Turkish.
    .DESCRIPTION
        Yerel sozlugu yukler ve secili dili paylasilan duruma yazar
        ($sync.Language / $sync.Locale); arayuz sonradan olusturuldugunda bu degeri okur.

        KAPSAM: pencere zaten acikken YALNIZCA CrysisTweaks Uygula/Geri Al
        dugmelerinin metinleri aninda guncellenir. Sekme basliklari, arama
        yer tutuculari ve diger kontroller CALISMA ZAMANINDA CEVRILMEZ.
        (Eski .DESCRIPTION "Tab headers, buttons, placeholders in real-time"
        diyordu; kod bunu hicbir zaman yapmadi.)
    .PARAMETER Language
        The language code to apply: 'en-US' or 'tr-TR'.
    .PARAMETER DryRun
        Simulates language change without modifying UI thread controls.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('tr-TR', 'en-US')]
        [string]$Language = 'tr-TR',
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $localeData = $null

    # 1. Bellek içi derlenmiş yerel sözlük ($sync.locales)
    if ($null -ne $sync -and $null -ne $sync.locales -and $sync.locales.ContainsKey($Language)) {
        $localeData = $sync.locales[$Language]
    } elseif ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.locales) {
        if ($sync.configs.locales.PSObject -and $sync.configs.locales.PSObject.Properties[$Language]) {
            $localeData = $sync.configs.locales.$Language
        }
    }

    # 2. Dosya sisteminden oku (derlenmemiş yerel çalışma kipi)
    if ($null -eq $localeData) {
        $locPath = Join-Path $PSScriptRoot "..\..\config\locales\$Language.json"
        if (-not (Test-Path -LiteralPath $locPath)) {
            $locPath = Join-Path $PSScriptRoot "config\locales\$Language.json"
        }
        if (Test-Path -LiteralPath $locPath) {
            try {
                $localeData = Get-Content -LiteralPath $locPath -Raw -Encoding UTF8 | ConvertFrom-Json
            } catch { $null = $_ }
        }
    }

    if ($null -eq $localeData) {
        Write-KaanUiLog -Level "WARN" -Component "i18n" -Message "Dil dosyasi yuklenemedi: $Language"
        return $false
    }

    if ($isDryRun) {
        Write-KaanUiLog -Level "INFO" -Component "i18n" -Message "[DryRun] Arayuz dili degistirilecek: $($localeData.name) ($Language)"
        return $true
    }

    $global:KaanCurrentLanguage = $Language
    if ($null -ne $sync) {
        $sync.Language = $Language
        $sync.Locale = $localeData
    }

    Write-KaanUiLog -Level "INFO" -Component "i18n" -Message "Arayuz dili degistirildi: $($localeData.name) ($Language)"

    # Arayuz penceresi ACIKSA gorunen metinleri guncelle.
    #
    # KAPSAM DURUSTLUGU: bu fonksiyonun tek erisilebilir cagrisi TUI menusundeki
    # "L" secenegidir (scripts\main.ps1) ve orada WPF penceresi HENUZ YOKTUR;
    # Update-KaanUiDispatch $sync.Form null iken sessizce hicbir sey yapmaz.
    # Gercek etki, yukarida yazilan $sync.Language / $sync.Locale degerleridir -
    # arayuz daha sonra olusturuldugunda bunlari okur.
    #
    # Buradaki eski kod bir de TAMAMEN BOS bir blok iciyordu:
    #     if ($sync.WPFTab1BT) { $tb = ...; if ($tb -and $tb.Inlines) { } }
    # Hicbir sey yapmadigi halde sekme basliklarinin cevrildigi izlenimini
    # veriyordu. Kaldirildi. (Sekme basliklari ARTIK guvenle yerellestirilebilir:
    # Invoke-WPFTab yonlendirmeyi x:Name uzerinden yapiyor, baslik metni uzerinden
    # DEGIL. Ancak bu, yapilmamis bir OZELLIKTIR; yapilmis gibi gosterilmez.)
    Update-KaanUiDispatch ({
        if ($sync.WPFCrysisApplyAll) {
            $btnText = Get-KaanLocaleText -Key "buttons.Apply" -DefaultValue $localeData.buttons.Apply
            if ($btnText) { $sync.WPFCrysisApplyAll.Content = $btnText }
        }
        if ($sync.WPFCrysisUndoAll) {
            $btnText = Get-KaanLocaleText -Key "buttons.Undo" -DefaultValue $localeData.buttons.Undo
            if ($btnText) { $sync.WPFCrysisUndoAll.Content = $btnText }
        }
    }.GetNewClosure())

    return $true
}
