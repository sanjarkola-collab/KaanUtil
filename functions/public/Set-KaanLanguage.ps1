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
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [ValidateSet('tr-TR', 'en-US')]
        [string]$Language = 'tr-TR',
        [switch]$DryRun
    )

    $isDryRun = $DryRun -or ($null -ne $sync -and $sync.DryRun -eq $true)

    $localeData = $null

    # 1. Derlenmis pakete gomulu sozluk (Compile.ps1 -> $sync.configs.locales.<dil>)
    if ($null -ne $sync -and $null -ne $sync.configs -and $null -ne $sync.configs.locales) {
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
            } catch {
                Write-KaanUiLog -Level "DEBUG" -Component "i18n" -Message "Dil dosyasi ayristirilamadi ($locPath): $($_.Exception.Message)"
            }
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

    Set-Variable -Name 'KaanCurrentLanguage' -Scope Global -Value ($Language)
    if ($null -ne $sync) {
        $sync.Language = $Language
        $sync.Locale = $localeData
    }

    Write-KaanUiLog -Level "INFO" -Component "i18n" -Message "Arayuz dili degistirildi: $($localeData.name) ($Language)"

    # KAPSAM DURUSTLUGU: bu fonksiyonun tek erisilebilir cagrisi TUI menusundeki
    # "L" secenegidir (scripts\main.ps1) ve orada WPF penceresi HENUZ YOKTUR.
    # Gercek etki, yukarida yazilan $sync.Language / $sync.Locale degerleridir -
    # arayuz daha sonra olusturuldugunda bunlari okur. Acik pencerede metin
    # cevirisi yapilmaz; buradaki eski blok yalnizca XAML'de olmayan iki dugmeye
    # (Crysis "Tumunu Uygula/Geri Al") yaziyordu ve hic calismiyordu.
    return $true
}
