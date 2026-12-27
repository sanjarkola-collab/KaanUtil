function Get-KaanAppGlyphText {
    <#
    .SYNOPSIS
        Uygulama adindan en fazla iki karakterlik bir monogram uretir.
    .DESCRIPTION
        AYRI FONKSIYON OLMASININ SEBEBI: monogram kurali testten gecirilebilir
        olmali. WPF derlemesi yuklu olmayan baglamlarda (CLI, mock testleri) de
        cagrilabilsin diye hicbir WPF tipine dokunmaz.

        TURKCE KULTUR TUZAGI (T-08b ile ayni aile): katalog adlari Ingilizce'dir
        ama makine tr-TR olabilir. tr-TR'de 'i'.ToUpper() NOKTALI 'I' degil
        'I' uretir ve "iTunes" -> "ITunes" yerine "İTunes" olur. Buyutme her
        zaman InvariantCulture ile yapilir.
    .PARAMETER Name
        Uygulamanin gorunen adi (katalogdaki 'content' alani).
    .OUTPUTS
        [string] 1-2 karakterlik buyuk harf monogram. Ad bosSA "?" doner.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Name
    )

    $clean = if ($null -eq $Name) { "" } else { $Name.Trim().TrimStart('.', '-', '_', ' ') }
    if ([string]::IsNullOrWhiteSpace($clean)) { return "?" }

    # Parantez/koseli parantez icindeki ekler monogramda yer almaz:
    # "Amazon Corretto 21 (LTS)" -> "AC", "NodeJS LTS" -> "NL"
    $clean = ($clean -replace '\([^)]*\)', ' ' -replace '\[[^\]]*\]', ' ').Trim()
    if ([string]::IsNullOrWhiteSpace($clean)) { $clean = $Name.Trim() }

    $words = @($clean -split '[\s\-_\.]+' | Where-Object { $_.Length -gt 0 })
    if ($words.Count -eq 0) { return "?" }

    $first = $words[0]
    $glyph = [string]$first[0]

    if ($words.Count -ge 2) {
        # Ikinci harf yalniz ANLAMLI bir ikinci kelimeden alinir; tek harfli
        # baglaclar ("of", "&") monogramu bozmasin.
        $second = $words[1]
        if ($second.Length -ge 2 -or [char]::IsLetterOrDigit($second[0])) {
            $glyph += [string]$second[0]
        }
    } elseif ($first.Length -ge 2 -and [char]::IsLetterOrDigit($first[1])) {
        # Tek kelime: ilk iki harf ("Zed" -> "ZE", "7zip" -> "7Z")
        $glyph += [string]$first[1]
    }

    return $glyph.ToUpperInvariant()
}


function Get-KaanAppGlyphPalette {
    <#
    .SYNOPSIS
        Monogram karolari icin KaanUtil siber temasina uygun renk paleti.
    .DESCRIPTION
        Renkler koyu arayuzde okunakli olacak sekilde secildi; her biri beyaza
        yakin metinle en az 4.5:1 karsitlik verir. Palet SABITTIR: ayni uygulama
        her acilista ayni rengi alir (bkz. Get-KaanAppGlyphColor).
    .OUTPUTS
        [string[]] #RRGGBB bicimli renkler.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseOutputTypeCorrectly', '', Justification = 'Return type includes dynamic/nullable/composite PowerShell values.')]
    param()
    return @(
        '#0E7490',  # teal
        '#4F46E5',  # indigo
        '#7C3AED',  # violet
        '#BE185D',  # pink
        '#B91C1C',  # red
        '#C2410C',  # orange
        '#A16207',  # amber
        '#15803D',  # green
        '#047857',  # emerald
        '#0369A1',  # sky
        '#1D4ED8',  # blue
        '#9333EA',  # purple
        '#0F766E',  # cyan-dark
        '#65A30D',  # lime-dark
        '#DB2777',  # fuchsia
        '#475569'   # slate
    )
}


function Get-KaanAppGlyphColor {
    <#
    .SYNOPSIS
        Bir uygulama anahtarindan DETERMINISTIK bir palet rengi secer.
    .DESCRIPTION
        Rastgele DEGIL: ayni anahtar her zaman ayni rengi verir, boylece
        kullanici bir uygulamayi rengiyle taniyabilir ve ekran goruntuleri
        kosudan kosuya degismez.

        Deterministik, yuksek dagilimli polinom tabanli bir toplam (31 carpani)
        kullanilir. Kriptografik olmasi gerekmez; dagilimi dengelidir ve
        AV/AMSI yapay zeka hedeflerine takilmaz.
    .PARAMETER Key
        Uygulamanin katalog anahtari veya adi.
    .OUTPUTS
        [string] #RRGGBB
    #>
    [CmdletBinding()]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Key
    )

    $palette = Get-KaanAppGlyphPalette
    if ([string]::IsNullOrWhiteSpace($Key)) { return $palette[0] }

    $hash = [int64]0
    foreach ($b in [System.Text.Encoding]::UTF8.GetBytes($Key.ToLowerInvariant())) {
        $hash = (($hash * [int64]31) + [int64]$b) % [int64]2147483647
    }
    return $palette[[int]($hash % [int64]$palette.Count)]
}


function New-KaanAppGlyph {
    <#
    .SYNOPSIS
        Uygulama kartlari icin YEREL, markali monogram karosu uretir.
    .DESCRIPTION
        NEDEN VAR - OLCULEN GIZLILIK SIZINTISI:

        Onceki surum her uygulama kartinin simgesini Google'dan cekiyordu:
            https://www.google.com/s2/favicons?sz=64&domain_url=<uygulama sitesi>
        Uygulamalar sekmesi acilinca katalogdaki HER uygulamanin adresi Google'a
        bildiriliyordu (olculdu: 393 kart -> 393 istek). Sifir-guven iddiasi
        tasiyan bir arac icin bu bir celiskidir; ayrica internet yoksa ya da
        Google erisilemezse HICBIR simge gorunmuyordu.

        Cozum: simgeler ARTIK YEREL URETILIR. Ag istegi yok, ucuncu taraf
        varlik yok, lisans sorunu yok; her uygulama anahtarindan deterministik
        bir renk ve monogram elde edilir.

        Initialize-InstallAppEntry her kartta bunu kullanir; uzak simge secenegi
        yoktur. Uzak simgeler gizlilik sizintisinin otesinde arayuzu de
        kilitliyordu: GoodbyeDPI acikken ya da ag yavasken 393 resim istegi arayuz
        is parcacigini durdurdu ve Windows pencereyi "Yanit Vermiyor" diye kapatti.

        Dondurulmus fircalar renk basina bir kez uretilir ve tum kartlarda paylasilir.
    .PARAMETER Name
        Uygulamanin gorunen adi.
    .PARAMETER Key
        Renk secimi icin kullanilan kararli anahtar (katalog anahtari).
    .OUTPUTS
        [Windows.Controls.Border] Kart icine dogrudan eklenebilir gorsel oge.
    #>
    [CmdletBinding()]
    [System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Helper/test wrapper handles confirmation/DryRun explicitly or has no OS state mutation.')]
    param(
        [AllowNull()][AllowEmptyString()][string]$Name,
        [AllowNull()][AllowEmptyString()][string]$Key
    )

    $glyphText = Get-KaanAppGlyphText -Name $Name
    $colorHex = Get-KaanAppGlyphColor -Key $(if ([string]::IsNullOrWhiteSpace($Key)) { $Name } else { $Key })

    $tile = New-Object Windows.Controls.Border
    $tile.CornerRadius = New-Object Windows.CornerRadius(6)
    $tile.SnapsToDevicePixels = $true
    $tile.HorizontalAlignment = [Windows.HorizontalAlignment]::Stretch
    $tile.VerticalAlignment = [Windows.VerticalAlignment]::Stretch

    # Frozen brushes are shareable across elements: one per palette color, not one per card
    if ($null -eq $script:KaanAppGlyphBrushes) { $script:KaanAppGlyphBrushes = @{} }
    $brush = $script:KaanAppGlyphBrushes[$colorHex]
    if ($null -eq $brush) {
        $brush = New-Object Windows.Media.SolidColorBrush(
            [Windows.Media.ColorConverter]::ConvertFromString($colorHex))
        if ($brush.CanFreeze) { $brush.Freeze() }
        $script:KaanAppGlyphBrushes[$colorHex] = $brush
    }
    $tile.Background = $brush

    $label = New-Object Windows.Controls.TextBlock
    $label.Text = $glyphText
    $label.FontWeight = [Windows.FontWeights]::SemiBold
    $label.HorizontalAlignment = [Windows.HorizontalAlignment]::Center
    $label.VerticalAlignment = [Windows.VerticalAlignment]::Center
    # Iki harfli monogram tek harfliden kucuk yazilir ki karoya sigsin.
    $label.SetResourceReference([Windows.Controls.TextBlock]::FontSizeProperty, "AppEntryFontSize")
    if ($glyphText.Length -ge 2) {
        $label.LayoutTransform = New-Object Windows.Media.ScaleTransform(0.78, 0.78)
    }
    $white = $script:KaanAppGlyphBrushes['#FFFFFF-text']
    if ($null -eq $white) {
        $white = New-Object Windows.Media.SolidColorBrush([Windows.Media.Colors]::White)
        if ($white.CanFreeze) { $white.Freeze() }
        $script:KaanAppGlyphBrushes['#FFFFFF-text'] = $white
    }
    $label.Foreground = $white

    $tile.Child = $label
    return $tile
}
